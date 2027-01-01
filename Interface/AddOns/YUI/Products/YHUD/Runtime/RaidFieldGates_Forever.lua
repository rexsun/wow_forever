local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local F = HUD and HUD.RaidField
if not F then return end
local API, Timeline, Context = HUD.RaidAPI, HUD.RaidTimeline, HUD.RaidContext

local PORTAL, INFUSION = 1295984, 1296695
local abs = math.abs

-- 首领普通条中，挥砍约 1.5 秒、开门约 3 秒、塌方约 4 秒。
-- 未知目标状态要有更窄的实测时长，不能充当明确无目标。
local function gateCast(p, r, now)
    if not r.boss or r.channel or not r.bar or r.show == true then return false end
    local age = F.Age(p, r.at)
    if not age or age < 35 or abs(now - r.at - 3) > (r.show == false and .18 or .1)
        or r.length and abs(r.length - 3) > .15 or r.finish and abs(now - r.finish) > .2 then return false end
    return F.Match(p, r, PORTAL) or F.Match(p, r, 1296468) or F.Match(p, r, 1296469)
        or F.Match(p, r, 1301741) or F.Match(p, r, 1304890) or F.Match(p, r, 1304892)
end

-- 漏成功时，只有无目标三秒条收起后成批出现的新敌人才补报。
-- 第一块仍须在场，避免出入视野、同槽重绑和重复事件自己组成一波。
local function gatePlate(p, s, r, now)
    local gate = s.gate
    if not gate then return end
    if now - s.gateStop > 1.5 or s.open[gate.unit] ~= gate then
        s.gate = nil
        return
    end
    if r.level ~= 61 and r.level ~= 62 or r.npc == p.boss.npc or r.guid and not r.npc
        or API.SameBoss(r.unit) then return end
    local u = s.gatePlate
    if not u or not API.Hostile(u) or API.ConfirmedDead(u) or API.Level(u) ~= s.gateLevel
        or s.gateGuid and select(2, API.NPC(u)) ~= s.gateGuid then
        s.gatePlate, s.gateGuid, s.gateLevel = r.unit, r.guid, r.level
    elseif u ~= r.unit and not (r.guid and r.guid == s.gateGuid) and not API.SameUnit(u, r.unit) then
        s.gate = nil
        F.Cue(p, nil, PORTAL, now)
    end
end

-- 首领获得增益和小怪进入引导可能前后颠倒。只在新增附近匹配，不扫全团或所有姓名板。
local function addChannel(p, s, r)
    if not r.channel or not r.bar or r.stopped or r.boss or r.npc == p.boss.npc or r.guid and not r.npc
        or not r.level or r.level <= 0 or r.unit:match("^boss") or abs(r.at - s.infusionAt) > s.infusionWindow
        or not F.Match(p, r, INFUSION) then return false end
    local source = s.infusionSource
    if source then return source == r.unit or API.SameUnit(source, r.unit) end
    return r.level == 61 or r.level == 62
end

local function infusion(p, s, r, now)
    if not s.infusionAt or now - s.infusionAt > s.infusionWindow or not addChannel(p, s, r) then return end
    -- 来源不公开时留出同帧竞争窗口。复查由框架核对原条、最新技能和可打断状态。
    local previous = s.infusionRead
    if previous and previous ~= r then
        if previous.unit == r.unit or not API.SameUnit(previous.unit, r.unit) then s.infusionAt = nil end
        return
    end
    s.infusionRead = r
    F.After(p, r, .08)
end

-- 漏掉引导开始时只查增益指向的来源，不扫描姓名板。仍走同条复查并等待竞争者。
function F.RecoverInfusion(p, s, unit)
    local prior = s.open[unit]
    if not unit or prior and not prior.stopped or unit:match("^boss") or unit == "targettarget"
        or not API.Hostile(unit) or API.ConfirmedDead(unit) or API.SameBoss(unit) then return end
    local level = API.Level(unit)
    if not level or level <= 0 then return end
    local event = "UNIT_SPELLCAST_CHANNEL_START"
    local snapshot = Context.capture and F.Capture(event, unit, nil, nil, nil, nil, true)
    local id, finish, bar, name, length, active, _, can, known = API.Cast(unit, true, F.Read, snapshot)
    -- 普通停条会留在原槽等待成功。只允许另一条引导接替，不能复活已停的原条。
    if not active or not bar or prior and prior.bar == bar or id and id ~= INFUSION
        or name and name ~= "" and p.castNames[name] ~= INFUSION then return end
    F.Count("fieldInfusionRead")
    F.Start(p, event, unit, nil, nil, bar, id, finish, bar, name, length, active, can, snapshot, known)
end

F[3488] = function(p, s, edge, r, now)
    if edge == "success" or edge == "stop" then
        if s.gate == r then s.gate = nil end
        if not gateCast(p, r, now) then return end
        if edge == "success" then
            s.gate = nil
            F.Cue(p, r, PORTAL, now)
        elseif r.show == false then
            s.gate, s.gateStop, s.gatePlate = r, now, nil
        end
    elseif edge == "cancel" or edge == "endChannel" then
        if r.boss and edge == "cancel" then s.gate = nil end
        if s.infusionRead == r then s.infusionAt, s.infusionRead = nil, nil end
    elseif edge == "plate" then
        gatePlate(p, s, r, now)
    elseif edge == "infusion" then
        s.infusionAt, s.infusionSource, s.infusionRead = now, r.source, nil
        s.infusionUnit = r.unit
        s.infusionWindow = not p.legacy77 and r.source and .85 or .4
        for _, opened in pairs(s.open) do infusion(p, s, opened, now) end
        if not p.legacy77 and not s.infusionRead then F.RecoverInfusion(p, s, r.source) end
    elseif edge == "channel" then
        infusion(p, s, r, now)
    elseif edge == "check" and s.infusionRead == r then
        s.infusionRead = nil
        if s.infusionAt and now - s.infusionAt <= s.infusionWindow + .1 and r.can == true
            and addChannel(p, s, r) and not API.SameBoss(r.unit) then
            F.Count("fieldInfusionPair")
            F.Cue(p, r, INFUSION, now)
        end
        s.infusionAt = nil
    end
end
