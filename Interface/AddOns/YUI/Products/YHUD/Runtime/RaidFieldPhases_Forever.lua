local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local F = HUD and HUD.RaidField
if not F then return end
local Timeline = HUD.RaidTimeline

-- 时长只排除矛盾。匿名条须再查原条，不能拿预计结束当成功。
local abs = math.abs
local function fits(r, span)
    return (not r.length or abs(r.length - span) <= .15)
        and (not r.finish or abs(r.finish - r.at - span) <= .2)
end

local function verify(p, edge, r, now, id, span, delay)
    if not r.bar or not F.Match(p, r, id) or not fits(r, span) then return end
    if edge == "start" then
        if r.id then return end
        r.phaseCue = id
        F.After(p, r, delay or .15)
    elseif r.phaseCue == id and now - r.at <= (delay or .15) + .25
        and (not r.finish or r.finish > now + (delay and .2 or .45)) then
        r.phaseCue = nil
        F.Cue(p, r, id, now)
        return true
    end
end

-- 两种一秒半读条都不能用时长区分。尖啸可打断，束缚前摇另有三秒完读。
-- 束缚后的鬼影只接受已确认的同源校准，不能用静默出魂候选扩展行动窗口。
local function hauntWindow(p, r, age)
    if age >= 18.5 and age <= 22.5 then return true end
    local list = Timeline.pull == p and Timeline.byID and Timeline.byID[1269872]
    local clock = list and list[1]
    return clock and clock.anchor == 1270498 and clock.origin and clock.tetherActor
        and (p.legacy77 or clock.tetherActor == (r.guid or r.unit))
        and not clock.paused and not clock.canceled and not clock.hauntAt
        and r.at - clock.origin >= (p.legacy77 and 30 or 30.2) and r.at - clock.origin <= 38
end

local function noTarget(r)
    return r.show ~= true and r.spellTarget ~= true
end

-- 同槽短前摇可直接换引导，也可能先有成功。停止、换人、冲突和三秒束缚不接鬼影。
local function kathris(p, s, edge, r, now)
    local slot = s[r.unit]
    if slot and slot.guid ~= r.guid then
        s[r.unit], slot = nil, nil
    end
    if r.channel and s.tether == r.at and s.tetherUnit == r.unit
        and (edge == "check" or edge == "endChannel" or edge == "cancel") then
        if edge == "cancel" or now-r.at < 29.8 or not F.Match(p,r,1270498) then
            s.tether = nil
        else
            s.tetherReady = true
        end
    end
    if edge == "start" then
        if not slot then
            slot = {guid=r.guid}
            s[r.unit] = slot
        end
        slot.lead = nil
        if r.id == 1269872 then s.hauntAt = now end
        if r.id == 1269546 or r.can and noTarget(r)
            and F.Match(p,r,1269546) and fits(r,2) then
            slot.shriek = now
        elseif not r.can and noTarget(r) and r.bar
            and F.Match(p,r,1269872) and fits(r,1.5) then
            slot.lead = r
        end
    elseif edge == "stop" or edge == "cancel" or edge == "endChannel" then
        if slot then slot.lead = nil end
        if edge == "cancel" and s.hauntAt == r.at then s.hauntAt = nil end
    elseif edge == "success" and slot then
        slot.lead = nil
        if not r.channel and r.bar and not r.can and noTarget(r)
            and abs(now-r.at-1.5) <= .18 and fits(r,1.5) and F.Match(p,r,1269872) then
            slot.lead, r.hauntSuccess = r, true
        elseif noTarget(r) and abs(now-r.at-2) <= .18
            and fits(r,2) and F.Match(p,r,1269546) then
            slot.shriek = now
        end
    elseif edge == "channel" and slot then
        local lead = slot.lead
        slot.lead = nil
        -- 缺结束条号时，共享入口可能直接丢弃旧条。换条须有成功或明确的连续交接。
        if lead and abs(now-lead.at-1.5) <= .22
            and (lead.hauntSuccess or not lead.phaseCue and (lead.bar == r.bar or lead.token and lead.token == r.token))
            and (F.Age(p,lead.at) or 0) >= 18.5 and (not s.hauntAt or lead.at-s.hauntAt >= 41)
            and r.bar and not r.can and noTarget(r)
            and F.Match(p,r,1269872) and fits(r,5) then
            r.hauntLead = lead.at
            F.After(p,r,.12)
        end
    elseif edge == "check" and r.hauntLead and now-r.at <= .4 and not r.can
        and noTarget(r) and fits(r,5) and F.Match(p,r,1269872)
        and (not s.hauntAt or r.hauntLead-s.hauntAt >= 41) then
        s.hauntAt = r.hauntLead
        F.Cue(p,r,1269872,now)
    end
    return slot
end

F[3346] = function(p, s, edge, r, now)
    if not r.boss then return end
    local slot
    if not p.legacy77 then slot = kathris(p,s,edge,r,now) end
    if edge == "success" and not r.channel and r.bar and not r.can and fits(r,3) and (p.legacy77 or noTarget(r))
        and abs(now-r.at-3) <= .18 and F.Match(p,r,1270498) then
        s.tetherLead = r
        return
    elseif edge == "channel" then
        local lead = s.tetherLead
        s.tetherLead = nil
        if lead and lead.unit == r.unit and lead.guid == r.guid and abs(now-lead.at-3) <= .35
            and (p.legacy77 or noTarget(r) and not r.can and fits(r,30)) and F.Match(p,r,1270498) then
            s.tether, s.tetherUnit, s.tetherGuid = now, r.unit, r.guid
            -- 结束条号受限时共享入口只丢条。漏结束仅在原引导仍持续到尾段时允许接续。
            if not p.legacy77 then
                s.tetherReady = nil
                F.After(p,r,29.8)
            end
        end
        return
    elseif edge == "start" then
        s.tetherLead = nil
    end
    if edge ~= "start" and edge ~= "check" or r.channel or r.can then return end
    local age = F.Age(p, r.at)
    if not age then return end
    local fromTether = s.tether and s.tetherUnit == r.unit and s.tetherGuid == r.guid and r.at - s.tether
    local target
    if not p.legacy77 then
        target = r.spellTarget
        if edge == "start" then r.aimed = target end
        if r.aimed ~= nil and r.aimed ~= target then return end
    end
    if not p.legacy77 and fromTether and fromTether < 29.8 then return end
    if not p.legacy77 and not s.tetherReady then fromTether = nil end
    if target == true or target == nil and r.show == true then
        -- 首轮和束缚回场后的两侧都可能出箭。中间的无目标同长条不能替代。
        local since = fromTether or p.tetherAt and r.at - p.tetherAt
        if target == true or age >= 3.5 and age <= 6.5 or age >= 25 and age <= 36
            or since and since >= 29 and since <= 56 then
            verify(p, edge, r, now, 1269404, 1.5)
        end
    elseif r.show == false or target == false and r.show ~= true then
        -- 回场紧接的一条可能是尖啸。首轮迟发还须有同源尖啸在冷却，可能束缚时等引导。
        if not p.legacy77 and s.hauntAt and r.at-s.hauntAt < 41 then return end
        local gap = slot and slot.shriek and r.at-slot.shriek
        if hauntWindow(p,r,age) or fromTether and fromTether >= (p.legacy77 and 30 or 30.2) and fromTether <= 38
            or gap and gap >= 2 and gap < 14.8 and age > 22.5 and age < 28 then
            if verify(p,edge,r,now,1269872,1.5) and not p.legacy77 then s.hauntAt = r.at end
        end
    end
end

local function afterBarrier(s, r, low, high)
    if not s.barrierAt or r.at - s.barrierAt < low or r.at - s.barrierAt > high then return false end
    if s.barrierGuid or r.guid then return s.barrierGuid == r.guid end
    return s.barrierUnit == r.unit
end

-- 印记可能在开读后才丢目标，星落可能重新取得目标。两次都明确为空才走宽窗口。
local function eclipse(p,s,edge,r,now,age,dark)
    if edge == "cancel" or edge == "endChannel" or edge == "stop" then
        if s.flow == r then
            s.flow = nil
            if edge == "endChannel" and now-r.at >= 7 and now-r.at <= 14
                and F.Match(p,r,1288388) then
                s.flowAt = r.at
                if not p.legacy82 and afterBarrier(s,r,2.1,3.3) and fits(r,9) and abs(now-r.at-9) <= .3 then
                    s.moonFlow = r.at
                end
            end
        end
        if s.pullAt == r.at and (edge == "cancel" or now-r.at < 1.8) then s.pullAt = nil end
        if edge == "cancel" then s[r.unit] = now end
        return true
    end
    if edge == "success" then
        if r.id == 1293989 then s.pullAt = r.at end
        -- 借同源壁垒和实际收尾的瀑流排除另一根两秒条。奇点须原条读完，
        -- 无编号时还要在开读、复查两次都没有法术目标和当前目标。
        if not p.legacy82 and s.moonFlow and s.pullAt == r.at and not r.channel and not r.can
            and (r.id == 1293989 or r.doubleEmpty and r.spellTarget == false and r.currentTarget == false)
            and F.Match(p,r,1293989) and fits(r,2) and abs(now-r.at-2) <= .12
            and abs(r.at-s.moonFlow-74.2) <= 1 and afterBarrier(s,r,75,79) then
            s.moonFlow = nil
            Timeline:Phase(p,"moonReturn",1293989,now)
        end
        return false
    end
    if s.pullAt or r.can or r.show == true or r.spellTarget == true or r.currentTarget == true then return true end
    if r.channel then
        if age > 95 or s.flow or s.flowAt or dark and r.at-dark > .5 or s[r.unit] and r.at-s[r.unit] < 1.5 then return true end
        if afterBarrier(s,r,2.1,3.3) and r.show == false then return false end
        -- 漏壁垒、前摇时首条长引导仍可补报，先排掉换条和提前中断。
        if r.bar and (r.show == false or r.spellTarget == false) and F.Match(p,r,1288388)
            and (not r.length or r.length >= 7 and r.length <= 14)
            and (not r.finish or r.finish-r.at >= 7 and r.finish-r.at <= 14) then
            if edge == "channel" then
                F.After(p,r,.12)
            elseif now-r.at <= .4 then
                s.flow = r
                F.Cue(p,r,1288388,now)
            end
        end
        return true
    end
    if dark and r.at-dark < 48 then return true end
    if r.spellTarget ~= false or r.currentTarget ~= false then return r.doubleEmpty end
    if edge == "start" then r.doubleEmpty = true end
    if not r.doubleEmpty then return false end
    if dark then
        if r.at-dark >= 56 and verify(p,edge,r,now,1293989,2,.5) then s.pullAt = r.at end
    elseif age <= 95 then
        verify(p,edge,r,now,1288388,1,.5)
    end
    return true
end

-- 月光之火也读一秒半。只看同一绑定的两组「短读成功、星落完读」，
-- 短读不得落在双火时段。换绑由现场入口清空该单位的记录。
local function moonPair(p,s,edge,r,now)
    if p.legacy81 or p.legacy77 or edge == "stop" or edge == "check" then return end
    local slot = s[r.unit]
    if slot and (slot.guid ~= r.guid or edge == "cancel" or r.channel) then
        s[r.unit], slot = nil, nil
    end
    if not r.bar or r.channel or edge ~= "success" or r.can or not noTarget(r) then return end
    local elapsed, age = now-r.at, now-p.clockOrigin
    if abs(elapsed-1.5) <= .12 and fits(r,1.5) and F.Match(p,r,1271351) then
        if age >= 12 and age <= 16 or age >= 6 and age <= 8 then
            s[r.unit] = {guid=r.guid, first=now}
        elseif slot and slot.star and not slot.second and now > slot.star
            and abs(now-slot.first-22) <= 1.2 then
            slot.second = now
        end
    elseif slot and abs(elapsed-2.5) <= .12 and fits(r,2.5) and F.Match(p,r,1286114) then
        if not slot.star and abs(age-20.3) <= 2.5 and r.at > slot.first then
            slot.star = now
        elseif slot.second and r.at > slot.second and abs(now-slot.star-18.2) <= 1 then
            s[r.unit] = nil
            Timeline:MoonPair(p,slot.first,slot.second,now)
        end
    end
end

-- 壁垒成功约 1.65 秒后开读瀑流，随后换条引导。方向不从开战秒数单独推断。
F[3341] = function(p, s, edge, r, now)
    if not r.boss then return end
    local age = F.Age(p, r.at)
    if not age then return end
    if age < 48 then return moonPair(p,s,edge,r,now) end
    if type(s[r.unit]) == "table" then s[r.unit] = nil end
    -- 仅见引导时，原条可报击退，正常结束后才能作为后续拉人的依据。
    if s.flow and s.flow ~= r and s.flow.stopped then s.flow = nil end
    local dark = p.phaseEvidence and p.phaseEvidence.dark or s.cascadeAt or s.flowAt
    if not p.legacy77 and eclipse(p,s,edge,r,now,age,dark) then return end
    if edge ~= "start" and edge ~= "success" and edge ~= "channel" and edge ~= "check" then return end
    if edge == "success" then
        if r.channel then return end
        if not p.legacy77 and r.spellTarget == true and not r.id then return end
        if r.id == 1271632 or (p.legacy77 or not dark) and age >= 58 and age <= 65 and r.show == false and not r.can
            and abs(now - r.at - 2) <= .15 and fits(r, 2) and F.Match(p, r, 1271632) then
            s.barrierAt, s.barrierGuid, s.barrierUnit = now, r.guid, r.unit
        -- 匿名前摇只能报击退。现行规则等同条引导正常结束，旧回放保留壁垒配对。
        elseif r.id == 1288388 or p.legacy77 and afterBarrier(s, r, 1.1, 2.2) and r.show == false and not r.can
            and abs(now - r.at - 1) <= .15 and fits(r, 1) and F.Match(p, r, 1288388) then
            s.cascadeAt = now
        end
        return
    end
    if r.show ~= false or r.can then return end
    if edge == "channel" then
        if afterBarrier(s, r, 2.1, 3.3) and F.Match(p, r, 1288388)
            and (not r.length or r.length >= 7 and r.length <= 14) then
            if not p.legacy77 then s.flow = r end
            F.Cue(p, r, 1288388, now)
        end
    elseif afterBarrier(s, r, 1.1, 2.2) then
        verify(p, edge, r, now, 1288388, 1)
    elseif age >= 136 and age <= 146 then
        if dark and r.at - dark >= 48 and r.at - dark <= 82 then
            if verify(p,edge,r,now,1293989,2) and not p.legacy77 then s.pullAt = r.at end
        end
    end
end

-- 飓风约 30 秒开读。若已有本场成功，沿用时间轴实测周期和相位，只作否决。
local function windWindow(p,at,age)
    local list = Timeline.pull == p and Timeline.byID and Timeline.byID[1289129]
    local clock = list and list[1]
    if clock and clock.hurricaneSuccess and clock.period and clock.period > 0 then
        local delta = at - clock.hurricaneSuccess + 3
        return (delta + 2) % clock.period <= 5
    end
    if age < 28 then return false end
    return (age-28) % 48.5 <= 7
end

-- 怒气成员的首轮和同槽后续。引导可能迟于开读 1.5 秒，不能算第二轮。
local function healWindow(slot,r,age)
    local last = slot and slot.heal
    if not last then return age <= (r.channel and 24.5 or 23) end
    local elapsed = r.at-last
    return elapsed >= 20 and elapsed <= 27 or elapsed >= 41 and elapsed <= 50
end

-- 法力成员也会读一秒半。原有阳炎术完读链与怒气成员历史分别保存，换绑时一起失效。
local transient = {target=true, focus=true, softenemy=true, targettarget=true}
F[3347] = function(p, s, edge, r, now)
    if edge ~= "start" and edge ~= "check" and edge ~= "success" and edge ~= "cancel"
        and edge ~= "channel" then return end
    local slot = s[r.unit]
    if r.npc and r.npc ~= 250085 or not r.npc and (r.guid or transient[r.unit] or r.level ~= -1 or r.power ~= 0 and r.power ~= 1) then
        s[r.unit] = nil
        return
    end
    if slot and (slot.guid ~= r.guid or slot.power ~= r.power) then
        s[r.unit], slot = nil, nil
        if not p.legacy77 and edge == "check" then return end
    end
    if edge == "cancel" then
        if slot then
            slot.at, slot.known = nil, nil
            if not p.legacy77 then slot.canceled = now end
        end
        return
    end
    if edge == "success" then
        if r.channel or not r.sunStart or abs(now - r.at - 1.5) > .15
            or not F.Match(p, r, 1280669) then return end
        if not slot then
            slot = {guid=r.guid, power=r.power}
            s[r.unit] = slot
        end
        slot.at, slot.known = r.at, r.sunKnown or r.id == 1280669
        return
    end
    local gap = slot and slot.at and r.at - slot.at
    local target
    if not p.legacy77 then target = r.spellTarget end
    if edge == "start" or edge == "channel" then
        if edge == "start" and (target == true or r.show == true or r.id == 1280669)
            and fits(r, 1.5) and F.Match(p, r, 1280669) then
            r.sunStart = true
            r.sunKnown = r.id == 1280669 or gap and gap >= 5.8 and gap <= 7.6
        elseif gap and gap >= 2.2 and gap <= 5.1 then
            r.afterSun = slot.known or r.npc == 250085 or not p.legacy77 and r.power == 1
        end
        if slot then slot.at, slot.known = nil, nil end
    end
    -- 开读时状态可能还不可读。只给符合成员和前招条件的候选一次复查，
    -- 到复查时仍须由原条明确给出可打断，不能用转引导或预计时间代替。
    if (edge == "check" or p.legacy77 or p.legacy81) and r.can ~= true
        or target == true or r.show == true or r.show ~= false and target ~= false then return end
    local age = F.Age(p, r.at)
    if not age or age < 19 then return end
    if not p.legacy77 then
        if not r.npc and windWindow(p,r.at,age) or slot and slot.canceled and r.at-slot.canceled < 2
            or s.lastHeal and r.at-s.lastHeal < 19 then return end
        if edge ~= "check" then
            if not slot then
                slot = {guid=r.guid, power=r.power}
                s[r.unit] = slot
            end
            r.healWindow = (r.power == 1 or r.npc == 250085) and healWindow(slot,r,age)
        elseif not slot then return end
    end
    if r.afterSun or r.healWindow or r.npc == 250085 and age <= 22 then
        -- 引导可能没有普通开读。必须再次验证同条、无目标和仍可打断。
        if r.channel then
            if not r.bar or not F.Match(p,r,1280634) or not p.legacy77 and not fits(r,10) then return end
            if edge == "channel" then F.After(p,r,.12)
            elseif now-r.at <= .4 and (not r.finish or r.finish > now+.45) then
                if not p.legacy77 then slot.heal, s.lastHeal = r.at-1.5, r.at-1.5 end
                F.Cue(p,r,1280634,now)
            end
        elseif edge == "start" and r.id == 1280634 and not r.can and r.bar
            and F.Match(p,r,1280634) and fits(r,1.5) then
            r.phaseCue = 1280634
            F.After(p,r,.15)
        elseif verify(p,edge,r,now,1280634,1.5) and not p.legacy77 then
            slot.heal, s.lastHeal = r.at, r.at
        end
    end
end
