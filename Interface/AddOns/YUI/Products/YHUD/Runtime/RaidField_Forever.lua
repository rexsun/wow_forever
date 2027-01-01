-- 无限服按敌方技能、施法者身份和结束时间均不可读设计。条号只关联同次施法。
local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local F = HUD and HUD.RaidField
if not F or F.Attach then return end
local API, Timeline, Context = HUD.RaidAPI, HUD.RaidTimeline, HUD.RaidContext
local monitor = YUI.Monitor
local start, channel = "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START"
local edges = { UNIT_SPELLCAST_STOP="stop", UNIT_SPELLCAST_SUCCEEDED="success",
    UNIT_SPELLCAST_INTERRUPTED="cancel", UNIT_SPELLCAST_FAILED="cancel",
    UNIT_SPELLCAST_CHANNEL_STOP="endChannel" }
local change = {PLAYER_TARGET_CHANGED="target", PLAYER_FOCUS_CHANGED="focus",
    PLAYER_SOFT_ENEMY_CHANGED="softenemy", NAME_PLATE_UNIT_REMOVED=true}
local function key(unit) return "raid.field." .. unit end

function F.Age(p, now)
    if p.clockOrigin and not p.recovered and now >= p.clockOrigin then return now - p.clockOrigin end
end

function F.Match(p, r, id)
    if r.id and r.id ~= id then return false end
    return not r.name or r.name == "" or p.castNames[r.name] == id
end

function F.Multi(p, now)
    if Timeline.FieldMulti then Timeline:FieldMulti(p, now) end
end

local function drop(p, unit)
    local s = p.field
    local r = s.open[unit]
    if not r then return end
    if r.due then monitor:CancelTask(p, key(unit)) end
    r.stopped, r.due, s.open[unit] = true, nil, nil
end

local function source(p, r)
    if not API.Hostile(r.unit) or API.ConfirmedDead(r.unit) then return false end
    local npc, guid = API.NPC(r.unit)
    if npc ~= r.npc or guid ~= r.guid or API.Level(r.unit) ~= r.level then return false end
    return true
end

-- 一条最多一项复核。正例和冲突的同条回读沿用 I 行，不记录原始名称或受限字段。
local targets = { [3341]=true, [3342]=true, [3346]=true, [3347]=true, [3487]=true, [1084]=true }
local function flag(value)
    return value == true and 2 or value == false and 1 or 0
end

local function observe(p, r, snapshot, can, known)
    r.show, r.power, r.can = API.CastTargetFlag(r.unit), API.CastPower(r.unit), can == true
    local boss = p.boss.boss
    -- 已识别的点名交给原显示路径，避免在明确隐藏目标时额外查询姓名。
    if not p.legacy77 and targets[boss] and (r.boss or r.level == -1)
        and not (r.id and p.targetItems and p.targetItems[r.id])
        and (boss ~= 1084 or not r.id and r.show ~= true) then
        r.spellTarget = API.CastTargetPresent(r.unit)
        if boss == 3341 then r.currentTarget = API.TargetPresent(r.unit) end
    end
    -- 静风需要的是当前目标是否消失，不是法术目标的显示标志。
    local target = r.show
    if p.boss.boss == 3343 then
        target = API.TargetPresent(r.unit)
        r.currentTarget = target
    end
    if snapshot then
        local power = r.power == 0 and 1 or r.power == 1 and 2 or 0
        snapshot[7] = 8 + flag(target) + 3*power + (r.can and 18 or known and 9 or 0)
            + 27*flag(r.spellTarget) + (boss == 3341 and 81*flag(r.currentTarget) or 0)
        if r.can or r.channel or snapshot[2] >= 9 then F.Retain(snapshot, true) end
    end
end

local function check(p, task, now)
    if Context.pull ~= p or p.dead or p.legacyField then return end
    local s, unit = p.field, task:sub(12)
    local r = s.open[unit]
    if not r or not r.due or now < r.due then return end
    r.due = nil
    if r.stopped or not source(p,r) then return drop(p,unit) end
    local snap = Context.capture and F.Capture(r.channel and channel or start, unit, nil, nil, r.bar, nil, true)
    local id, finish, bar, name, length, active, _, can, known = API.Cast(unit, r.channel, F.Read, snap)
    if not active or bar ~= r.bar or id and r.id and id ~= r.id
        or name and r.name and name ~= r.name or finish and finish <= now
        or finish and r.finish and math.abs(finish-r.finish) > .35
        or id and name and p.castNames[name] and p.castNames[name] ~= id then return drop(p, unit) end
    r.id, r.name, r.finish, r.length = id or r.id, name or r.name, finish or r.finish, length or r.length
    if r.finish and r.finish <= now then return drop(p,unit) end
    observe(p, r, snap, can, known)
    s.handle(p, s, "check", r, now)
end
local function wake(p, task, now) HUD:GuardRaidCall(check, p, task, now) end

function F.After(p, r, delay)
    if not r.bar or r.stopped or p.field.open[r.unit] ~= r then return end
    local due = API.Now() + delay
    if r.finish and due >= r.finish then return end
    if monitor:ScheduleTask(p, key(r.unit), due, wake) then r.due = due; return true end
end

function F.Wants(p, unit)
    local boss = p.boss.boss
    if boss == 3344 or unit == "targettarget" then return false end
    if boss == 3341 then
        local age = F.Age(p, API.Now())
        -- 早段只采两组月光印记与星落，原有瀑流、奇点的窗口仍从 48 秒开始。
        if not age or age < 4 or age > 180 then return false end
        if age < 48 and (age > 41 or p.legacy81 or p.legacy77) then return false end
        if p.legacy77 and (age < 58 or age > 74 and age < 135 or age > 147) then return false end
    end
    if boss == 3490 and not p.field.veil then return false end
    if not API.Hostile(unit) or API.ConfirmedDead(unit) then return false end
    return boss == 3488 or boss == 1084 or API.Level(unit) == -1 or unit:sub(1,4) == "boss"
end

function F.Start(p, event, unit, token, id, bar, readID, finish, liveBar, name, length, active, can, snapshot, known)
    local s, now = p.field, API.Now()
    local prior = s.open[unit]
    local ch = event == channel
    if prior and prior.channel == ch and prior.bar == bar and not prior.stopped
        and (not token or not prior.token or token == prior.token) and (not id or id == prior.id)
        and (not readID or readID == prior.id) and liveBar == bar and source(p, prior) then
        return prior.npc, prior.guid, true
    end
    if prior then drop(p, unit) end
    if not active or bar and liveBar ~= bar or not bar and not ch or id and readID and id ~= readID
        or finish and finish <= now then return end
    id = id or readID
    if name and id and p.castNames[name] and p.castNames[name] ~= id then return end
    local npc, guid = API.NPC(unit)
    local level = API.Level(unit)
    local r = {unit=unit, at=now, id=id, name=name, token=token, bar=bar or liveBar, channel=ch,
        npc=npc, guid=guid, level=level, finish=finish, length=length,
        boss=(level == -1 or npc and npc == p.boss.npc) and (not guid or npc == p.boss.npc)}
    s.open[unit] = r
    observe(p, r, snapshot, can, known)
    s.handle(p,s,ch and "channel" or "start",r,now)
    return npc, guid, true
end

function F.End(p, event, unit, token, id, bar, fourth, snapshot)
    local s, edge, now = p.field, edges[event], API.Now()
    local r = s.open[unit]
    if not edge then return drop(p,unit) end
    if bar and r.bar and bar ~= r.bar or token and r.token and token ~= r.token then return end
    -- 普通读条与引导的收尾可能交错。旧类型缺条号时也不能撤掉当前复查。
    if r.channel and (edge == "success" or edge == "stop") then return end
    if edge == "endChannel" and not r.channel then return end
    if not r.bar or bar ~= r.bar or id and r.id and id ~= r.id or not source(p,r)
        or r.stopAt and now-r.stopAt > .35 or now-r.at > 60 then return drop(p,unit) end
    if edge == "endChannel" and not API.IsClearInterrupt(fourth) then edge="cancel" end
    if r.due then monitor:CancelTask(p, key(unit)); r.due = nil end
    if r.stopped and edge == "stop" then return end
    r.stopped, r.id = true, id or r.id
    if edge == "stop" then r.stopAt=now else s.open[unit]=nil end
    if snapshot and (r.can or r.channel or now-r.at >= 2.1) then F.Retain(snapshot,true) end
    s.handle(p,s,edge,r,now)
    return r.npc, r.guid, true
end

-- 已确认笼罩成功才授权三波避让。读条早到时优先发声；定时预警不校时、不认领个人点名。
local offsets = {4.28,10.38,16.48}
local function barrage(p, _, now)
    if Context.pull ~= p or p.dead or p.legacyField or Timeline.pull ~= p then return end
    local s = p.field
    local veil = Timeline.byID[1292989] and Timeline.byID[1292989][1]
    if not s.veil or not veil or veil.phaseAt ~= s.veil or veil.avatarAt or veil.paused then return end
    while s.wave <= 3 do
        local due = s.veil + offsets[s.wave]
        if now < due then
            monitor:ScheduleTask(p, "raid.barrage", due, F.BarrageWake)
            return
        end
        if now-due < 1 and s.called ~= s.wave then F.Cue(p,nil,1305053,now) end
        s.wave = s.wave + 1
    end
    s.veil = nil
end
function F.BarrageWake(p, task, now) HUD:GuardRaidCall(barrage,p,task,now) end

function F.Barrage(p, at)
    local s = p.field
    if s.veil == at then return end
    monitor:CancelTask(p, "raid.barrage")
    s.veil, s.wave, s.called = at, 1, nil
    if at then barrage(p,nil,API.Now()) end
end

F[3490] = function(p,s,edge,r,now)
    if edge == "start" and s.veil and s.wave <= 3 and r.boss and r.show == false
        and math.abs(now - s.veil - offsets[s.wave]) < .6 and F.Match(p,r,1305053)
        and (not r.length or math.abs(r.length-3)<.2) and F.Cue(p,r,1305053,now) then s.called=s.wave end
end

local function changed(p,event,raw,sender,...)
    if Context.pull ~= p then return end
    local s = p.field
    local unit = change[event]
    if unit == true then unit = API.Public(raw) end
    if unit then
        drop(p,unit)
        -- 匿名单位换绑后不能继承上一只的前招或姓名板配对。
        s[unit] = nil
        if s.slamUnit == unit and not s.slamGUID then s.slam = nil end
        if s.snowUnit == unit and not s.snowGUID then s.snow = nil end
        if s.orbUnit == unit and not s.orbGUID then s.orbEnd = nil end
        if s.pulseUnit == unit and not s.pulseGUID then s.pulseAt, s.pulsePair = nil, nil end
        if s.barrierUnit == unit and not s.barrierGuid then s.barrierAt = nil end
        if s.chargedSource == unit then s.chargedAt = nil end
        if s.fireLead and s.fireLead.unit == unit then s.fireLead = nil end
        if s.tetherLead and s.tetherLead.unit == unit then s.tetherLead = nil end
        if s.tetherUnit == unit then s.tether = nil end
        if s.gatePlate == unit then s.gatePlate = nil end
        if s.infusionUnit == unit or s.infusionSource == unit then s.infusionAt = nil end
    elseif not p.dead and not p.legacyField then
        if event == "CHAT_MSG_MONSTER_YELL" then
            if Context.capture then F.Change(event,"player") end
            s.handle(p,s,"yell",{text=API.Public(raw),sender=API.Public(sender)},API.Now())
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            unit = API.Public(raw)
            if unit and unit:match("^nameplate%d+$") and API.Hostile(unit) and not API.ConfirmedDead(unit) then
                local npc,guid = API.NPC(unit)
                if Context.capture and not s.original[event] then F.Change(event,unit) end
                s.handle(p,s,"plate",{unit=unit,npc=npc,guid=guid,level=API.Level(unit),power=API.CastPower(unit)},API.Now())
            end
        end
    end
    local handler = s.original[event]
    if handler then return handler(p,event,raw,sender,...) end
end

function F.Reset(p)
    local s = p.field
    for unit,r in pairs(s.open) do
        if r.due then monitor:CancelTask(p,key(unit)) end
    end
    monitor:CancelTask(p,"raid.barrage")
    p.field = {open={},handle=s.handle,original=s.original}
end

function F.Attach(p,on)
    local boss = p.boss.boss
    if boss == 3344 then p.field = {open={}}; return end
    if not F[boss] then return end
    local s = {open={},handle=F[boss],original={}}
    p.field = s
    for event in pairs(change) do
        local existing = p.raidHandlers[event]
        if existing then
            s.original[event], p.raidHandlers[event] = existing, changed
        else on(p,event,changed) end
    end
    if boss == 3487 then on(p,"CHAT_MSG_MONSTER_YELL",changed) end
    if boss == 3488 then
        local event = "NAME_PLATE_UNIT_ADDED"
        if p.raidHandlers[event] then
            s.original[event], p.raidHandlers[event] = p.raidHandlers[event], changed
        else on(p,event,changed) end
    end
end
