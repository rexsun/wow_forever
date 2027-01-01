local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local F = HUD and HUD.RaidField
if not F then return end
local API, Timeline, Context = HUD.RaidAPI, HUD.RaidTimeline, HUD.RaidContext

local abs = math.abs
local IGNITE, ROAR, BALL, FLAME = 1298437, 22686, 18392, 18435

local function fits(r, span)
    return (not r.length or abs(r.length - span) <= .12)
        and (not r.finish or abs(r.finish - r.at - span) <= .15)
end

-- 守卫的两秒强化和五秒新星可以同时有多个来源。匿名 61 级还要有空中证据，
-- 未知时长只在原条成功后提示强化期间的承伤，绝不据此启动新星计时。
local function guard(p, r)
    if r.unit == "targettarget" or r.boss or r.level and r.level ~= 61 then return false end
    if r.npc then return r.npc == 267197 end
    if r.guid or r.level ~= 61 or not (p.deep.flying or p.deep.breathSeen) then return false end
    local name = API.Name(r.unit)
    if not name then return true end
    if p.add then
        for _, expected in ipairs(p.add.npcNames) do
            if name == expected then return true end
        end
    end
    return false
end

local function ignite(p, edge, r, now)
    if p.deep.flying == false or not fits(r, 2) or not F.Match(p, r, IGNITE) then return end
    if edge == "start" then
        if not guard(p, r) then return end
        if r.id == IGNITE or r.length and r.finish then
            F.Cue(p, r, IGNITE, now)
        else
            r.ignite = true
        end
    elseif edge == "success" and r.ignite and abs(now - r.at - 2) <= .15 and guard(p, r) then
        F.Cue(p, r, IGNITE, now)
    end
end

-- 首吼仍须明确不显示或法术目标为空。确认落地后靠同源完读和两招互斥区分，
-- 两项都未知也可复查，任一明确有目标则排除。R77 回放只看显示标志。
local function groundCandidate(p, r)
    if not p.legacy77 then
        if r.show or r.spellTarget then return false end
        if p.deep.flying == false or r.spellTarget == false then return true end
    end
    return r.show == false
end

-- 首吼前的三秒带目标火球和后续两秒火息都须同条成功。首发另由原有地面证据校时。
-- 只见停止、恐惧光环或咆哮完读均不补报。
local function completed(p, s, r, now)
    local elapsed, target = now - r.at, r.show
    if not p.legacy77 and r.spellTarget ~= nil then target = r.spellTarget end
    if target and abs(elapsed - 3) <= .15 and fits(r, 3) and F.Match(p, r, BALL) then
        local cast = p.deep.open[r.unit]
        if r.firstBall and cast and cast.bar == r.bar and cast.guid == r.guid and cast.npc == r.npc
            and not (cast.token and r.token and cast.token ~= r.token)
            and (cast.id == BALL or r.id == BALL and cast.checked and cast.targeted) then
            r.firstBall(p, r.unit, r.guid, r.at, now, cast.id == BALL)
        end
        s.ball = r.at
    elseif not groundCandidate(p, r) then
        return
    elseif abs(elapsed - 2) <= .12 and fits(r, 2) and F.Match(p, r, FLAME) then
        if not p.legacy77 and p.deep.flying == nil and not p.deep.breathSeen then return end
        s.flame = r.at
    else
        if abs(elapsed - 1.5) <= .10 and fits(r, 1.5) and F.Match(p, r, ROAR) then
            s.roar = r.at
        end
        return
    end
    if not p.legacy77 then
        -- 匿名只认原单位，换绑时共享入口会清掉 s[unit]。公开身份允许同源换单位。
        s.leadGUID = r.guid
        if not r.guid then s[r.unit] = r.at end
    end
end

local function roarWindow77(d, s, r)
    local at = r.at
    if d.breathAt and at - d.breathAt < 6 or s.roar and at - s.roar < 13 then return false end
    if d.flying == false then
        -- 两种无目标读条交错。上一口已读完、仍在火息冷却内才允许排除下一口。
        return s.flame and at - s.flame >= 2 and at - s.flame < 9.5
    end
    -- 三场末颗火球到首吼开读间隔约 6.2、8.0、9.8 秒。只看紧接的无目标条。
    return d.flying == true and s.ball and at - s.ball >= 5.7 and at - s.ball <= 10.5
end

local function roarWindow(d, s, r)
    local at = r.at
    if d.flying == nil or d.breathAt and at < d.breathAt + 6 then return false end
    local lead = s.flame
    if d.flying then lead = s.ball end
    if not lead or s.leadGUID ~= r.guid or not r.guid and s[r.unit] ~= lead then return false end
    -- 两个冷却都从开读算。只剩吐息在冷却时才可喊防恐。反过来只等两秒条
    -- 成功作下一次依据，双冷却和双可用都不猜。复查跨过边界仍按开读时刻算。
    if s.roar and at ~= s.roar and at < s.roar + 11.8 then return false end
    if not d.flying then return at >= lead + 2 and at < lead + 7 end
    -- 空中换位也会长时间停火。开读和复查分别排除带目标火球。末颗未读完
    -- 只能推迟候选，不能替代上一颗成功的火球，也不能跨深呼吸借用旧球。
    return at >= lead + 5.7 and at <= lead + 10.5
        and (not s.ballStart or s.ballStart <= lead or at >= s.ballStart + 6)
        and (not d.breathAt or d.breathAt < lead)
end

-- 普通 STOP 会先释放机制记录。仅在现场入口仍保留同条时借存已核对的起点，
-- 成功通过原有条号、令牌、来源和停条时限检查后，再交回原来的完读逻辑。
local function stoppedCast(p, r, now)
    local cast = p.deep.open[r.unit]
    if not cast or cast.bar ~= r.bar or cast.at ~= r.at or cast.guid ~= r.guid or cast.npc ~= r.npc
        or cast.token and r.token and cast.token ~= r.token then return end
    local span, id
    if cast.id == BALL and r.firstBall then
        span, id = 3, BALL
    elseif cast.id == IGNITE then
        span, id = 2, IGNITE
    elseif cast.id == FLAME then
        span, id = 2, FLAME
    elseif cast.key == "raid.dragon" and cast.checked and not cast.roarRestart and cast.flight ~= false then
        -- 起飞前的匿名火息不能仅凭条号跨过 STOP，开读还须有可核对的施法令牌。
        if not cast.landing and not cast.targeted and not (cast.token and cast.token == r.token) then return end
        if cast.targeted then span, id = 3, BALL
        elseif cast.landing and abs(now-r.at-1.5) <= .10 then span, id = 1.5, ROAR
        else span, id = 2, FLAME end
    end
    if span and fits(r, span) and F.Match(p, r, id) and abs(now-r.at-span) <= .12 then
        r.dragonStop = cast
    end
end

F[1084] = function(p, s, edge, r, now)
    if not p.deep or not r.bar or r.channel then return end
    if edge == "stop" then
        stoppedCast(p, r, now)
        return
    elseif edge == "success" and r.dragonStop and not p.deep.open[r.unit] and p.deep.flying ~= false then
        p.deep.open[r.unit] = r.dragonStop
    end
    if not r.boss then return ignite(p, edge, r, now) end
    if r.unit == "targettarget" or r.guid and r.npc ~= 10184 then return end
    local d = p.deep
    if edge == "success" then return completed(p, s, r, now) end
    if edge ~= "start" and edge ~= "check" then return end
    if not p.legacy77 and d.flying and (r.show or r.spellTarget or r.id == BALL) then s.ballStart = r.at end
    if not fits(r, 1.5) or not F.Match(p, r, ROAR) then return end
    -- 公开开读即使漏了成功也要挡住后续误判，原条自身的复查仍可继续。
    if not p.legacy77 and (r.id == ROAR or r.name and r.name ~= "") then s.roar = r.at end
    if not groundCandidate(p, r) then return end
    if not p.legacy77 then
        if not roarWindow(d, s, r) then return end
    elseif not roarWindow77(d, s, r) then return end
    if edge == "start" then
        r.roarCheck, r.air, r.breathAt = true, d.flying, d.breathAt
        F.After(p, r, .45)
    elseif r.roarCheck and d.flying == r.air and d.breathAt == r.breathAt
        and now - r.at <= .8 and (not r.finish or r.finish > now + .5) then
        if not p.legacy77 then s.roar = r.at end
        F.Cue(p, r, ROAR, now)
    end
end
