local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local F = HUD and HUD.RaidField
if not F then return end
local API, Timeline, Context = HUD.RaidAPI, HUD.RaidTimeline, HUD.RaidContext

-- 起止时间均可隐藏。公开的时长、终点只能否定候选，不能单独认招。
local abs = math.abs
local function fits(r, span)
    return (not r.length or abs(r.length - span) <= .17)
        and (not r.finish or abs(r.finish - r.at - span) <= .2)
end

local function same(r, unit, guid)
    return r.unit == unit and r.guid == guid
end

-- 寒嚎。首轮、风暴后和连续猛击分开。风暴结束紧接的重砸不能当作坦克重击。
local function slamWindow(p, s, r)
    local age = F.Age(p, r.at)
    if not age or not fits(r, 1) or not F.Match(p, r, 1302623) then return false end
    if p.deep and p.deep.tossAt and abs(r.at - p.deep.tossAt) < .5 then return false end
    if s.squall then
        local since = r.at - s.squall
        if since < 11.3 then return false end
        if since <= 13.5 and s.fullSquall then return true end
    elseif age >= 6.5 and age <= 10.5 then
        return true
    end
    if not s.slam or not same(r, s.slamUnit, s.slamGUID) then return false end
    local gap = r.at - s.slam
    if gap < 8.8 or gap > 12.2 then return false end
    -- 第二颗雪球可能挤进猛击窗口。时长隐藏时只接已经见到前一颗雪球的安全段。
    return r.length or r.finish or s.snow and r.at - s.snow < 19.5
        and same(r, s.snowUnit, s.snowGUID)
end

F[3491] = function(p, s, edge, r, now)
    if not r.boss then return end
    if edge == "channel" then
        s.slam, s.snow, s.fullSquall = nil, nil, nil
        s.squall = r.at
    elseif edge == "endChannel" then
        s.fullSquall = s.squall == r.at and abs(now - r.at - 10) <= .8 and F.Match(p, r, 1302882)
    elseif edge == "start" and r.bar and slamWindow(p, s, r) then
        r.slam = true
        if not r.id then F.After(p, r, .25) end
    elseif edge == "check" and r.slam and now - r.at <= .5 and slamWindow(p, s, r) then
        F.Cue(p, r, 1302623, now)
    elseif edge == "success" and not r.channel then
        local span = now - r.at
        if (r.slam or r.id == 1302623) and abs(span - 1) <= .15 and fits(r, 1)
            and F.Match(p, r, 1302623) then
            s.slam, s.slamUnit, s.slamGUID = r.at, r.unit, r.guid
        elseif abs(span - 1.5) <= .15 and fits(r, 1.5) and F.Match(p, r, 1302770) then
            s.snow, s.snowUnit, s.snowGUID = r.at, r.unit, r.guid
        end
    end
end

-- 阿梅斯拉克斯。两次脉冲的真实完读锁定本半轮。喷射同样读三秒，不能按长条循环。
local function attuneWindow(p, s, r)
    if not s.pulsePair or not same(r, s.pulseUnit, s.pulseGUID)
        or not fits(r, 3) or not F.Match(p, r, 1304518) then return false end
    local age = F.Age(p, r.at)
    if not age or age < 27 then return false end
    local gap = r.at - s.pulseAt
    if gap < 7 or gap > 14 then return false end
    local phase = Timeline.pull == p and Timeline.deep
    if phase and (phase.third or phase.phase and phase.phase ~= 1305867) then return false end
    local spray = phase and phase[1305127]
    return not (spray and spray.due and abs(r.at + 3 - spray.due) < 4)
end

F[3484] = function(p, s, edge, r, now)
    if not r.boss or r.channel then return end
    if edge == "success" then
        if abs(now - r.at - 1.9) <= .17 and fits(r, 1.9) and F.Match(p, r, 1305867) then
            if s.pulseAt and abs(r.at - s.pulseAt) < .5 then return end
            s.pulsePair = s.pulseAt and same(r, s.pulseUnit, s.pulseGUID)
                and abs(r.at - s.pulseAt - 12.15) <= 1.5
            s.pulseAt, s.pulseUnit, s.pulseGUID = r.at, r.unit, r.guid
        elseif now - r.at >= .75 then
            s.pulsePair = nil
        end
    elseif edge == "start" and r.bar and not r.id and s.attunePair ~= s.pulseAt and attuneWindow(p, s, r)
        and not API.IsOtherTank(r.unit .. "target") then
        -- 时长不可见时让过第三次脉冲，仍给坦克留下约一秒。
        r.attuneDelay = (r.length or r.finish) and .45 or 2.1
        if F.After(p, r, r.attuneDelay) then s.attunePair = s.pulseAt end
    elseif edge == "check" and r.attuneDelay and now - r.at <= 2.35
        and (r.length or r.finish or now - r.at >= 2.05) and attuneWindow(p, s, r) then
        F.Cue(p, r, 1304518, now)
    end
end

local function songEnded(p)
    local list = Timeline.pull == p and Timeline.byID[1295752]
    local orb = list and list[1]
    return orb and (orb.canceled or orb.paused or orb.deadCaster)
end

-- 歌木。喊话正文可能受限，只配对同一窗口内的首领引导结束，允许两种到达顺序。
local function advance(p, s, now)
    local ended = s.cascadeEnd
    if not ended or not s.yellAt then return end
    -- 时停也会先停引导、稍后喊话。只排除紧随的匿名开门，不据此宣布转阶段。
    local delay = s.yellAt - ended
    if not p.legacy77 and delay >= .3 and delay <= .7 then s.portalUntil = s.yellAt + 8 end
    if abs(delay) > .6 then return end
    s.cascadeEnd, s.yellAt = nil, nil
    local age = F.Age(p, ended)
    if not age or age < 38 or songEnded(p) or s.push and ended - s.push < 45
        or s.castAt and now - s.castAt < 4 then return end
    local gap = s.orbEnd and ended - s.orbEnd
    -- 后续必须有组内第二颗的完读。第一颗之后也可能紧接风暴和喊话。
    if gap and gap < 2 then return end
    if (age < 42 or age > 55) and not (s.secondOrb and gap and gap <= 9.5) then return end
    s.push = ended
    F.Cue(p, nil, 1296945, now)
end

local function orbWindow(p, s, r)
    if not fits(r, 3.5) or not F.Match(p, r, 1295752) or songEnded(p) then return false end
    local age = F.Age(p, r.at)
    if age and age < 14.75 then return false end
    local gap = s.orbEnd and r.at + 3.5 - s.orbEnd
    if gap and gap < 16 then return false end
    if not p.legacy77 then
        -- 本体普通读条只有宝珠和五秒开门。显示标志不代表法术有无目标。
        -- 末段或中途恢复要有额外证据，不能把排期本身当作开读。
        if r.spellTarget == false then return false end
        if r.spellTarget or r.length or r.id or r.name and r.name ~= "" then return true end
        -- 中途切到五秒开门也可能恰剩 3.5 秒，只有终点不能消除开门嫌疑。
        if s.portalUntil and r.at <= s.portalUntil then return false end
        if age and age < 120 then return true end
    end
    if not age or r.show ~= true then return false end
    return age <= 22.75 or abs(age - 40.1) <= 3
        or gap and (gap <= 26 or gap >= 31 and gap <= 47)
        or s.push and abs(r.at + 3.5 - s.push - 36.1) <= 4
        or r.length and age < 120
end

F[3487] = function(p, s, edge, r, now)
    if edge == "yell" then
        s.yellAt = now
        advance(p, s, now)
    elseif not r.boss then
        return
    elseif edge == "endChannel" then
        if not F.Match(p, r, 1296945) then return end
        s.cascadeEnd = now
        advance(p, s, now)
    elseif edge == "start" then
        s.castAt = r.at
        if r.bar and not r.id and orbWindow(p, s, r) then
            r.orbCandidate = true
            F.After(p, r, 1.05)
        end
    elseif edge == "check" and r.orbCandidate and now - r.at <= 2 then
        if not orbWindow(p, s, r) then
            -- 同条晚复查出现明文冲突时，匿名成功也不能拿来续排。
            local reads = p.deep and p.deep.orbReads
            local read = reads and reads[r.unit]
            if read and read.bar == r.bar and read.guid == r.guid
                and not (read.token and r.token and read.token ~= r.token)
                and (not F.Match(p, r, 1295752) or not fits(r, 3.5)) then reads[r.unit] = nil end
            return
        end
        r.orbChecked = true
        local group = Timeline:OrbGroup(p, r.at + 3.5)
        -- 只用同一施法者已复核并成功放出的前球补组号，不把估计写回正式时间轴。
        if not group and s.orbEnd and F.Age(p, r.at) and same(r, s.orbUnit, s.orbGUID)
            and not (s.push and s.push > s.orbEnd) then
            local gap = r.at + 3.5 - s.orbEnd
            if gap >= 16 and gap <= 26 then group = 2
            elseif gap >= 31 and gap <= 47 then group = 1 end
        end
        r.orbGroup = group
        F.Cue(p, r, 1295752, now, group or "soak")
    elseif edge == "success" and not r.channel then
        if r.id == 1296945 then
            s.push = now
        elseif (r.orbChecked or r.id == 1295752) and abs(now - r.at - 3.5) <= .17
            and F.Match(p, r, 1295752) then
            if s.orbEnd and abs(now - s.orbEnd) < .5 then return end
            local gap = s.orbEnd and now - s.orbEnd
            s.secondOrb = r.orbGroup == 2 or gap and gap >= 16 and gap <= 26
                and same(r, s.orbUnit, s.orbGUID) and not (s.push and s.push > s.orbEnd)
            s.orbEnd, s.orbUnit, s.orbGUID = now, r.unit, r.guid
        end
    end
end
