local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
if not (HUD and YUI.IsForever) then return end

local M = {}
HUD.BattlegroundModel = M

local ceil, floor, min, huge = math.ceil, math.floor, math.min, math.huge
-- ID 与设计器点位顺序一致。阵营串仅用于演示开局，实战资源点必须等到观测。
local rules = {
    ab = {
        max = 2000, cap = 61, owners = "AAAHH",
        kinds = { "base", "base", "base", "base", "base" },
        gap = { 12, 9, 6, 3, 1 }, gain = { 10, 10, 10, 10, 30 },
        scenes = { "live", "window", "lead", "behind", "rush", "battle", "turn", "even", "close" },
    },
    ws = {
        max = 3, owners = "AH", kinds = { "flag", "flag" },
        scenes = { "rescue", "duel", "battle", "both", "loose" },
    },
    av = {
        cap = 301, owners = "AAAAAANHHHHHHAH",
        kinds = {
            "tower", "tower", "grave", "tower", "grave", "tower", "grave",
            "tower", "grave", "tower", "grave", "tower", "tower", "grave", "grave",
        },
        scenes = { "front", "battle", "rush", "boss", "late" },
    },
    ds = {
        max = 2000, cap = 60, owners = "AHAHN",
        kinds = { "base", "base", "base", "base", "flag" },
        gap = { 2, 2, 2, 2 }, gain = { 2, 3, 4, 50 },
        scenes = { "swing", "carry", "battle", "drop", "four", "joined" },
    },
}
local commonScenes = { "res", "invite", "ready", "fresh", "end" }
local flagPoints = { 75, 85, 100, 200 }
local timerKinds = { capture = true, flag = true, res = true, start = true, boss = true, invite = true }
local labels = {}
local function Text(key)
    if not labels[key] then
        local full = "bg.model." .. key
        labels[key] = HUD.T and HUD:T(full) or full
    end
    return labels[key]
end

local function IsTeam(team)
    return team == "A" or team == "H"
end

local function Valid(n)
    return type(n) == "number" and n >= 0 and n < huge
end

function M:TeamName(team)
    return Text("team." .. (IsTeam(team) and team or "N"))
end

function M:MapName(map)
    return rules[map] and Text("map." .. map)
end

function M:InfoPhase(s)
    return s.phase == "battle" or (s.map == "ws" and s.phase == "ready" and s.preparing == true
            and s.scoreA == 0 and s.scoreH == 0)
        or (s.phase == "result" and not s.sample and s.map ~= "av")
end

-- 资源战场的目标行可能要等开门后才到。不能仅凭零比分判定准备期。
function M:HideOpeningScore(s)
    return s.phase == "ready" and s.preparing == true and not s.sample and s.ready
        and s.scoreA == 0 and s.scoreH == 0 and ((s.map == "ds" and s.scoreWidget == 7467)
            or (s.map == "ab" and (s.scoreWidget == 7467 or s.scoreWidget == 1893)))
end

-- 已确认的进攻方、失去持旗信号的旗帜均可单独标注未知。归属冲突或数据缺失仍让位。
-- 预测只需核对当前产分的据点，争夺的原归属和截止时间不影响产分。
function M:CanDisplayObjectives(s)
    if not self:InfoPhase(s) then return false end
    for i = 1, #rules[s.map].kinds do
        local p = s.points[i]
        if not p or not p.known or (p.ends and p.ends <= s.now) then return false end
        if p.unknown or p.ownerUnknown or (p.attack and not p.ends) then
            if not ((p.kind == "base" and p.attack) or (p.kind == "flag" and not p.carrier)) then return false end
        end
    end
    return true
end

function M:PointName(map, id)
    return rules[map] and rules[map].kinds[id] and Text("point." .. map .. "." .. id)
end

function M:DefaultScene(map)
    return rules[map] and rules[map].scenes[1]
end

-- 选项只读，共享给同一地图的所有预览。每次 Sample 另建状态。
function M:Scenes(map)
    local rule = rules[map]
    if not rule then return {} end
    if not rule.options then
        local options = {}
        for _, key in ipairs(rule.scenes) do
            options[#options + 1] = { value = key, text = Text("scene." .. map .. "." .. key) }
        end
        for _, key in ipairs(commonScenes) do
            options[#options + 1] = { value = key, text = Text("scene." .. key) }
        end
        rule.options = options
    end
    return rule.options
end

function M:New(map, now, team)
    local rule = rules[map]
    if not rule then return nil end
    now = Valid(now) and now or 0
    local s = {
        map = map, team = IsTeam(team) and team or "N", now = now,
        scoreA = 0, scoreH = 0, max = rule.max, ready = false, phase = "battle", rev = 0,
        points = {}, timers = {}, anchorA = now, anchorH = now,
    }
    for id, kind in ipairs(rule.kinds) do
        local fixed = kind == "flag" or kind == "tower"
        s.points[id] = {
            id = id, name = self:PointName(map, id), kind = kind,
            -- 旗帜和哨塔所属阵营固定，但是否在家、是否已烧毁仍须取证。
            owner = fixed and rule.owners:sub(id, id) or "N", known = false,
            burnt = false, dropped = false, timerKey = (kind == "flag" and "flag:" or "capture:") .. id,
        }
    end
    return s
end

local function Changed(s)
    s.rev = s.rev + 1
    return true
end

local function StableBases(s, team)
    local bases = 0
    for i = 1, 4 do
        local p = s.points[i]
        if not p.known then return end
        if p.owner == team and not p.attack then bases = bases + 1 end
    end
    return bases
end

-- 交旗与常规资源可能在同一跳更新。四点长时间断档时，纯资源也可能累积到相同分数。
function M:IsDeliveryGain(s, team, delta)
    local bases = StableBases(s, team)
    local award = flagPoints[bases]
    if not award then return false end
    local rule = rules.ds
    local gain = rule.gain[bases]
    local elapsed = s.now - (team == "A" and s.anchorA or s.anchorH)
    if elapsed >= rule.gap[bases] * floor(delta / gain) and delta % gain == 0 then return false end
    return delta == award or delta == award + gain
end

-- 单独交旗不重置资源时钟。
local function ScoreAnchor(s, team, delta, anchor)
    if not s.ready then return s.now end
    if delta == 0 then return anchor end
    if s.map == "ds" and delta >= 75 and (s.points[5].carrier == team or s.lostSide == team) then
        if delta == flagPoints[StableBases(s, team)] then return anchor end
    end
    return s.now
end

function M:Score(s, a, h, max)
    if not rules[s.map].max then return false end
    if max == nil then max = s.max end
    if not (Valid(max) and max > 0 and max == floor(max)
        and Valid(a) and a <= max and a == floor(a) and Valid(h) and h <= max and h == floor(h)) then
        if not s.ready then return false end
        s.ready = false
        return Changed(s)
    end
    if s.ready and s.scoreA == a and s.scoreH == h and s.max == max then return false end
    s.anchorA = ScoreAnchor(s, "A", a - s.scoreA, s.anchorA)
    s.anchorH = ScoreAnchor(s, "H", h - s.scoreH, s.anchorH)
    s.scoreA, s.scoreH, s.max, s.ready = a, h, max, true
    return Changed(s)
end

-- 每场只有少数倒计时。按截止时间保持有序，更新复用原记录，nil 截止时间撤销同键。
local function SetTimer(s, key, label, team, ends, duration, kind, point)
    if type(key) ~= "string" or key == "" then return false end
    local timers, old, index = s.timers
    for i = 1, #timers do
        if timers[i].key == key then
            old, index = timers[i], i
            break
        end
    end
    if ends == nil or (Valid(ends) and ends <= s.now) then
        if not old then return false end
        table.remove(timers, index)
        return true
    end
    if not (Valid(ends) and Valid(duration) and duration > 0 and type(label) == "string"
        and label ~= "" and timerKinds[kind] and (point == nil or s.points[point])) then return false end
    team = IsTeam(team) and team or "N"
    if old and old.label == label and old.team == team and old.ends == ends and old.duration == duration
        and old.kind == kind and old.point == point then return false end
    if old then table.remove(timers, index) end
    local t = old or { key = key }
    t.label, t.team, t.ends, t.duration, t.kind, t.point = label, team, ends, duration, kind, point
    local at = #timers + 1
    while at > 1 and timers[at - 1].ends > ends do at = at - 1 end
    table.insert(timers, at, t)
    return true
end

-- 只过滤独立计时的显示和读秒频率。目标图标和到期处理仍用完整计时。
function M:ShowTimer(layout, kind)
    if kind == "capture" then return layout.capture == true end
    return layout[kind] ~= false
end

function M:Timer(s, key, label, team, ends, duration, kind, point)
    if not SetTimer(s, key, label, team, ends, duration, kind, point) then return false end
    return Changed(s)
end

local function ResetClock(s, team)
    if team == "A" then s.anchorA = s.now elseif team == "H" then s.anchorH = s.now end
end

function M:Point(s, id, owner, attack, ends, burnt)
    local p = s.points[id]
    if not p or p.kind == "flag" or p.burnt then return false end
    if (owner ~= nil and owner ~= "N" and not IsTeam(owner))
        or (attack ~= nil and not IsTeam(attack)) or (burnt and p.kind ~= "tower") then return false end
    local known = owner ~= nil
    owner = owner or "N"
    burnt = burnt == true
    if burnt then attack = nil end
    if attack == owner then return false end
    if not attack or not Valid(ends) or ends <= s.now then ends = nil end
    if p.known == known and p.owner == owner and p.attack == attack and p.ends == ends
        and p.burnt == burnt then return false end
    if p.kind == "base" then
        if not p.attack then ResetClock(s, p.owner) end
        if not attack then ResetClock(s, owner) end
    end
    p.known, p.owner, p.attack, p.ends, p.burnt = known, owner, attack, ends, burnt
    p.unknown = attack ~= nil and ends == nil
    SetTimer(s, p.timerKey, p.name, attack, ends, rules[s.map].cap, "capture", id)
    return Changed(s)
end

function M:Flag(s, id, carrier, dropped, ends)
    local p = s.points[id]
    if not p or p.kind ~= "flag" then return false end
    if carrier ~= nil and (not IsTeam(carrier) or carrier == p.owner or dropped) then return false end
    dropped = dropped == true
    if carrier or not Valid(ends) or ends <= s.now then ends = nil end
    if p.known and p.carrier == carrier and p.dropped == dropped and p.ends == ends
        and (not p.unknown or dropped) then return false end
    p.known, p.carrier, p.dropped, p.ends, p.unknown = true, carrier, dropped, ends, false
    local duration = (s.map == "ds" and not dropped) and 24 or 12
    SetTimer(s, p.timerKey, dropped and p.name or Text("timer.flag"), p.owner, ends, duration, "flag", id)
    return Changed(s)
end

-- 实战只撤过期计时，等明确归属、归还或重置信号。模拟结算专走 Advance。
function M:Tick(s, now)
    if not Valid(now) or now < s.now then return false end
    s.now = now
    local timers = s.timers
    if not timers[1] or timers[1].ends > now then return false end
    while timers[1] and timers[1].ends <= now do
        local t = table.remove(timers, 1)
        local p = s.points[t.point]
        if p and p.timerKey == t.key and p.ends == t.ends then
            p.ends, p.unknown = nil, true
        end
    end
    return Changed(s)
end

-- 已确认在争夺的据点双方都不计。完全缺失的据点可能仍在产分，不能当作中立。
local function Bases(s)
    local a, h, complete = 0, 0, true
    for i = 1, #s.points do
        local p = s.points[i]
        if p.kind == "base" and not p.attack then
            if not p.known or p.unknown then complete = false
            elseif p.owner == "A" then a = a + 1
            elseif p.owner == "H" then h = h + 1 end
        end
    end
    return a, h, complete
end

-- 只有旗在手、己方旗在家（战歌）或仍有稳定据点（暗矛）才可交付。
function M:FlagValue(s, id)
    local p = s.points[id]
    if not p or not p.carrier or s.phase ~= "battle" or s.resetAt then return 0 end
    if s.map == "ws" then
        local own = s.points[p.carrier == "A" and 1 or 2]
        if not own.known or own.carrier or own.dropped or own.ends or own.unknown then return 0 end
        return 1
    end
    local a, h = Bases(s)
    return flagPoints[p.carrier == "A" and a or h] or 0
end

-- 资源按整跳结算。跨越争夺截止点时，先结算原有据点，再重置数量变化一方的进度。
local function ScoreUntil(rule, count, score, anchor, at)
    local gap = rule.gap[count]
    if not gap then return score, at end
    local ticks = floor((at - anchor) / gap)
    -- 非整数时钟跨精度边界时，逆向相减可能少算整整一跳。与截止时间同向核对。
    if anchor + (ticks + 1) * gap <= at then ticks = ticks + 1 end
    return score + ticks * rule.gain[count], anchor + ticks * gap
end

local function FinishAt(rule, count, score, anchor, max)
    if not rule.gap[count] then return huge end
    return anchor + ceil((max - score) / rule.gain[count]) * rule.gap[count]
end

-- 实战只从最近一次已知进度推算，不把漏掉的比分更新当成已得分。
local function Anchor(rule, count, anchor, now)
    local gap = rule.gap[count]
    if not gap or now >= anchor + gap then return now end
    return anchor
end

-- 按当前控制数和已到账的比分估算。占领、守回或交旗由新的目标或比分快照触发重算。
local function Forecast(s)
    if not s.ready then return nil, nil, "bg.model.reason.unknown" end
    local rule, max = rules[s.map], s.max
    if s.scoreA >= max or s.scoreH >= max then return nil end
    local a, h, complete = Bases(s)
    if not complete then return nil, nil, "bg.model.reason.unknown" end
    local aa = Anchor(rule, a, s.anchorA, s.now)
    local ah = Anchor(rule, h, s.anchorH, s.now)
    local ta = FinishAt(rule, a, s.scoreA, aa, max)
    local th = FinishAt(rule, h, s.scoreH, ah, max)
    if ta == th then
        if ta == huge then return nil, nil, "bg.model.reason.idle" end
        return nil, nil, "bg.model.reason.tie"
    end
    return ta < th and "A" or "H", ceil(min(ta, th) - s.now)
end

function M:Predict(s)
    if s.phase ~= "battle" or not rules[s.map].gap then return nil end
    if s.predictRev ~= s.rev or s.predictNow ~= s.now then
        s.winner, s.seconds, s.reason = Forecast(s)
        s.predictRev, s.predictNow = s.rev, s.now
    end
    return s.winner, s.seconds, s.reason
end

-- 以下只处理设计样例，不派发事件，也不读取游戏时间。
local function FinishSample(s)
    s.phase, s.scene, s.resetAt = "end", "end", nil
    for i = #s.timers, 1, -1 do s.timers[i] = nil end
    for i = 1, #s.points do
        local p = s.points[i]
        p.attack, p.ends, p.unknown, p.carrier, p.dropped = nil, nil, false, nil, false
    end
    return Changed(s)
end

local function Complete(s, p)
    local burn = p.kind == "tower"
    return M:Point(s, p.id, burn and p.owner or p.attack, nil, nil, burn)
end

local function Deliver(s, p)
    local value = M:FlagValue(s, p.id)
    if value == 0 then return false end
    local team, duration = p.carrier, s.map == "ws" and 12 or 24
    M:Flag(s, p.id, nil, false)
    -- 交旗奖励不改变据点产出的整跳进度。
    if team == "A" then s.scoreA = min(s.max, s.scoreA + value)
    else s.scoreH = min(s.max, s.scoreH + value) end
    if s.scoreA == s.max or s.scoreH == s.max then return FinishSample(s) end
    s.resetAt = s.now + duration
    return M:Timer(s, "flag:reset", Text("timer.flag"), team, s.resetAt, duration, "flag")
end

function M:Simulate(s, id, action)
    if not s.sample or s.phase ~= "battle" then return false end
    local p = s.points[id]
    if not p or p.burnt then return false end
    if p.kind == "flag" then
        if s.resetAt then return false end
        if IsTeam(action) and not p.carrier then return self:Flag(s, id, action, false) end
        if action == "defend" and (p.dropped or p.carrier) then return self:Flag(s, id, nil, false) end
        if action == "drop" and p.carrier then return self:Flag(s, id, nil, true, s.now + 12) end
        if action == "deliver" then return Deliver(s, p) end
    elseif IsTeam(action) and not p.attack and action ~= p.owner then
        return self:Point(s, id, p.owner, action, s.now + rules[s.map].cap)
    elseif p.attack and action == "defend" then
        return self:Point(s, id, p.owner)
    elseif p.attack and action == "complete" then
        if p.ends then return self:Advance(s, p.ends) end
        return Complete(s, p)
    end
    return false
end

local function ExpireSample(s, t)
    if t.kind == "invite" then
        FinishSample(s)
    elseif t.kind == "start" then
        s.phase, s.scene = "battle", "fresh"
        s.startedAt, s.elapsed = s.now, 0
        if s.max then M:Score(s, 0, 0) end
    elseif t.key == "flag:reset" then
        s.resetAt = nil
    else
        local p = s.points[t.point]
        if p and p.timerKey == t.key and p.ends == t.ends then
            if p.attack then Complete(s, p)
            elseif p.dropped then M:Flag(s, p.id, nil, false) end
        end
    end
end

-- 按下一次计时到期或达分分段，一次跨过多轮整跳，不按秒循环。
function M:Advance(s, now)
    if not s.sample or s.phase == "end" or not Valid(now) or now <= s.now then return false end
    if s.max and (s.scoreA >= s.max or s.scoreH >= s.max) then return FinishSample(s) end
    local rule, rev = rules[s.map], s.rev
    while s.now < now and s.phase ~= "end" do
        local t = s.timers[1]
        local at = t and min(t.ends, now) or now
        if s.phase == "battle" and rule.gap and s.ready then
            local a, h = Bases(s)
            at = min(at, FinishAt(rule, a, s.scoreA, s.anchorA, s.max),
                FinishAt(rule, h, s.scoreH, s.anchorH, s.max))
            local sa, sh = s.scoreA, s.scoreH
            s.scoreA, s.anchorA = ScoreUntil(rule, a, sa, s.anchorA, at)
            s.scoreH, s.anchorH = ScoreUntil(rule, h, sh, s.anchorH, at)
            if sa ~= s.scoreA or sh ~= s.scoreH then Changed(s) end
        end
        s.now = at
        if s.startedAt then s.elapsed = at - s.startedAt end
        while s.timers[1] and s.timers[1].ends <= at do
            ExpireSample(s, table.remove(s.timers, 1))
            Changed(s)
        end
        if s.phase == "battle" and s.max and (s.scoreA >= s.max or s.scoreH >= s.max) then
            s.scoreA, s.scoreH = min(s.max, s.scoreA), min(s.max, s.scoreH)
            FinishSample(s)
        end
    end
    return rev ~= s.rev
end

-- 每条争夺依次给出点 ID、进攻方、剩余秒数。缺少剩余时间表示中途加入。
local examples = {
    ab = {
        live = { 1570, 1760, attacks = { { 3, "H", 7 }, { 4, "A", 29 } } },
        window = { 1550, 1650, owners = "AAHHH" },
        lead = { 1510, 1420 },
        behind = { 1470, 1580, owners = "AAHHH" },
        rush = { 1260, 1320, attacks = { { 3, "H", 4 }, { 4, "A", 7 }, { 2, "H", 11 }, { 5, "A", 33 } } },
        battle = { 1260, 1320, attacks = { { 3, "H", 17 }, { 4, "A", 39 } } },
        turn = { 1800, 1890, attacks = { { 4, "A", 5 } } },
        even = { 1380, 1380, owners = "AANHH" },
        close = { 1980, 1970 },
        res = { 1260, 1320, attacks = { { 3, "H", 20 } }, wave = 9 },
    },
    ws = {
        rescue = { 1, 1, blue = true, red = true, drop = 1 },
        duel = { 2, 2, red = true },
        battle = { 1, 1, red = true, deliver = 2 },
        both = { 1, 1, blue = true, red = true },
        loose = { 1, 1, red = true, drop = 2 },
        res = { 1, 1, blue = true, wave = 8 },
    },
    av = {
        front = { attacks = { { 6, "H", 9 }, { 8, "A", 49 }, { 7, "A", 77 }, { 9, "A", 161 } } },
        battle = { attacks = { { 6, "H", 48 }, { 8, "A", 92 }, { 7, "A", 249 } } },
        rush = { attacks = {
            { 6, "H", 3 }, { 7, "H", 6 }, { 8, "A", 11 }, { 5, "H", 18 }, { 9, "A", 28 }, { 10, "A", 55 },
        } },
        boss = { attacks = { { 9, "A", 39 } }, summon = true },
        late = { attacks = { { 6, "H", 4 }, { 8, "A", 10 }, { 5, "H", 17 } } },
        res = { attacks = { { 5, "H", 16 }, { 8, "A", 67 } }, wave = 11 },
    },
    ds = {
        swing = { 1512, 1616, attacks = { { 2, "A", 14 } }, flag = "A" },
        carry = { 1500, 1560, flag = "A" },
        battle = { 1186, 1098, attacks = { { 2, "A", 32 } }, flag = "A", deliver = 5 },
        drop = { 1186, 1098, flag = "H", drop = 5 },
        four = { 1186, 1098, owners = "AAAAN", flag = "A" },
        joined = { 1186, 1098, attacks = { { 2, "A" } } },
        res = { 1186, 1098, flag = "H", wave = 12 },
    },
}

function M:Sample(map, scene, now, team)
    local s = self:New(map, now, team)
    if not s then return nil end
    local rule, data = rules[map], examples[map]
    if not data[scene] and scene ~= "fresh" and scene ~= "invite" and scene ~= "ready" and scene ~= "end" then
        scene = self:DefaultScene(map)
    end
    local sample = data[scene]
    s.sample, s.scene = true, scene
    local owners = sample and sample.owners or rule.owners
    for id = 1, #s.points do
        local p = s.points[id]
        p.known = true
        p.owner = (not sample and p.kind == "base") and "N" or owners:sub(id, id)
    end
    if scene == "invite" or scene == "ready" then
        s.phase = scene
        if scene == "invite" then
            self:Timer(s, "invite", self:MapName(map), s.team, s.now + 85, 85, "invite")
        else
            if map == "ws" then
                s.preparing = true
                self:Score(s, 0, 0)
            end
            self:Timer(s, "start", Text("timer.start"), s.team, s.now + 120, 120, "start")
        end
        return s
    end
    if scene == "end" then
        FinishSample(s)
        return s
    end
    s.elapsed = sample and 430 or 0
    s.startedAt = s.now - s.elapsed
    if rule.max then self:Score(s, sample and sample[1] or 0, sample and sample[2] or 0) end
    if not sample then return s end
    if sample.attacks then
        for _, event in ipairs(sample.attacks) do
            local id, attack, left = event[1], event[2], event[3]
            self:Point(s, id, s.points[id].owner, attack, left and s.now + left)
        end
    end
    if sample.blue then self:Simulate(s, 1, "H") end
    if sample.red then self:Simulate(s, 2, "A") end
    if sample.flag then self:Simulate(s, 5, sample.flag) end
    if sample.drop then self:Simulate(s, sample.drop, "drop") end
    if sample.deliver then self:Simulate(s, sample.deliver, "deliver") end
    if sample.wave then
        self:Timer(s, "res", Text("scene.res"), s.team, s.now + sample.wave, 31.5, "res")
    end
    if sample.summon then
        self:Timer(s, "boss:A", Text("timer.boss.A"), "A", s.now + 600, 600, "boss")
        self:Timer(s, "boss:H", Text("timer.boss.H"), "H", s.now + 600, 600, "boss")
    end
    return s
end
