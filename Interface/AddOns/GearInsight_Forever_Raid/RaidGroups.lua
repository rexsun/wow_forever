-- 无限「团本」页签：一键 / 自动调小队（GR，12-10，HOLD）
-- 用户 12-10：「看看有没有接口可以自动的把人调对」→ SetRaidSubgroup / SwapRaidSubgroup
--   · 只在团队里、我是团长或助理、⛔ 脱战时才动；战斗中排队，PLAYER_REGEN_ENABLED 后接着调（只在排队时临时注册这个事件）
--   · 分步调：一次只动一个人，C_Timer.After 0.25 秒后按实际名单（GetRaidRosterInfo）复核再动下一个；目标队满 5 人用 SwapRaidSubgroup 换
--     （优先换「本来就该去我这队」的人，其次换站错队的，最后换名单外的）；同一个人试 3 次没动就跳过；最多 120 步
--   · 规则（GR.Plan，纯函数，离线测试覆盖）：
--       ① 名单里有建议小队（GIRP2 的 grp > 0）就按它（那队满了的按自动排）
--       ② 不在名单里的人放最后一队（从最后一个用到的队往前塞）
--       ③ 其余自动排：每队先给治疗留 1 个座位（治疗够的话）→ 坦克（T 或 slot mt* / ot*）从 1 队起
--          → 近战（战士 / 盗贼 / 增强萨 / 惩戒骑 / 野德）接着往后，每个近战队先放 1 个增强萨（风怒 / 图腾）
--          → 猎人同队（强击光环）→ 法系（法师 / 术士 / 暗牧 / 平衡德 / 元素萨）同队
--          → 治疗：留的座位里，近战队没萨满的先放治疗萨，其余放别的治疗；多的治疗放治疗最少的队
--       职责缺省时：专精（防护 / 神圣 / 戒律 / 恢复…）→ 团队职责 → 按职业估
--   · 小队预览（8 列 × 5）：点人 → 点别的队（空格 / 队名 = 挪过去；点人 = 互换）手动改，「执行调整」才真动；调完在聊天框本地打印结果（⛔ 不发言）
--   ⛔ 只按职责 / 职业分队，不按装等 / 评分 / 任何「分」排（团本招募治理公告）
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
local API = R.API
local L = function(cn, en) return ns.L(cn, en) end
local S = ns.RaidScan
local J = ns.RaidScanRoster

local GR = {}
R.GR = GR
GR.STEP = 0.25
GR.MAX_STEPS = 120
GR.TRIES = 3

-- ---------- 分类 ----------
local ROLE_MAP = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }
local GUESS_HEAL = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true }
local function has(s, w) return s:find(w, 1, true) ~= nil end
-- x = { cls, r, slot, spec, role, mt } → tank / heal / melee / hunter / caster
function GR.Kind(x)
    local slot = tostring(x.slot or ""):lower()
    local spec = tostring(x.spec or "")
    local r = x.r
    if r == "tank" or slot:sub(1, 2) == "mt" or slot:sub(1, 2) == "ot" or x.mt then return "tank" end
    if not r then
        if has(spec, "防护") or has(spec, "守护") then return "tank" end
        if has(spec, "神圣") or has(spec, "戒律") or has(spec, "恢复") then return "heal" end
        r = ROLE_MAP[x.role or ""] or (spec == "" and GUESS_HEAL[x.cls or ""] and "heal") or "dps"
        if r == "tank" then return "tank" end
    end
    if r == "heal" then return "heal" end
    local c = x.cls or ""
    if c == "HUNTER" then return "hunter" end
    if c == "MAGE" or c == "WARLOCK" or c == "PRIEST" then return "caster" end
    if c == "SHAMAN" then return has(spec, "元素") and "caster" or "melee" end
    if c == "DRUID" then return (has(spec, "野性") or has(spec, "猫")) and "melee" or "caster" end
    return "melee"   -- 战士 / 盗贼 / 圣骑士（惩戒）/ 读不到职业
end

-- ---------- 排队（纯函数）----------
-- people = { { key, name, cls, listed, grp, r, slot, spec, role, mt } }；返回 plan（key → 队号）, info（fixed / auto / unl 人数, used 用到几队）
function GR.Plan(people)
    local cnt, plan, hv = {}, {}, {}
    for g = 1, 8 do cnt[g] = 0; hv[g] = { heal = 0, sham = 0, mel = 0, k = {} } end
    local function put(x, g)
        plan[x.key] = g; cnt[g] = cnt[g] + 1
        local h = hv[g]
        if x.k == "heal" then h.heal = h.heal + 1 end
        if x.cls == "SHAMAN" then h.sham = h.sham + 1 end
        if x.k == "tank" or x.k == "melee" then h.mel = h.mel + 1 end
        if x.listed then h.k[x.k] = (h.k[x.k] or 0) + 1 end   -- 名单外的人不吸引同类（别把法系拉进最后一队）
    end
    local function free(g) return 5 - cnt[g] end
    local list = {}
    for _, x in ipairs(people) do if type(x) == "table" and x.key then x.k = GR.Kind(x); list[#list + 1] = x end end
    local G = math.max(1, math.min(8, math.ceil(#list / 5)))
    local info = { fixed = 0, auto = 0, unl = 0, used = G }
    local auto, unl = {}, {}
    for _, x in ipairs(list) do
        local g = tonumber(x.grp) or 0
        if x.listed and g >= 1 and g <= 8 and free(g) > 0 then put(x, g); info.fixed = info.fixed + 1
        elseif x.listed then auto[#auto + 1] = x else unl[#unl + 1] = x end
    end
    -- ② 名单外：从最后一个用到的队往前
    local function anyFree(x, from, to, step)
        for g = from, to, step do if free(g) > 0 then put(x, g); return true end end
        return false
    end
    for _, x in ipairs(unl) do
        if not anyFree(x, G, 1, -1) then anyFree(x, G + 1, 8, 1) end
        info.unl = info.unl + 1
    end
    info.auto = #auto
    local T, M, MS, HU, CA, HS, HL = {}, {}, {}, {}, {}, {}, {}
    for _, x in ipairs(auto) do
        local q = x.k == "tank" and T or x.k == "melee" and (x.cls == "SHAMAN" and MS or M) or x.k == "hunter" and HU or x.k == "caster" and CA
            or (x.cls == "SHAMAN" and HS or HL)
        q[#q + 1] = x
    end
    -- 治疗座位：1..G 里还没治疗的队按顺序每队留 1 个
    local seat, left = {}, #HS + #HL
    for g = 1, G do if left > 0 and hv[g].heal == 0 and free(g) > 0 then seat[g] = true; left = left - 1 end end
    local function room(g) return free(g) - (seat[g] and 1 or 0) end
    local rest = {}
    -- 坦克 / 近战：顺序装，每队先放 1 个增强萨
    local cur = 1
    local function adv() while cur <= G and room(cur) <= 0 do cur = cur + 1 end return cur <= G end
    local function packMel(x)
        while true do
            if not adv() then rest[#rest + 1] = x; return end
            if hv[cur].sham == 0 and #MS > 0 then put(table.remove(MS, 1), cur) else break end
        end
        put(x, cur)
    end
    for _, x in ipairs(T) do packMel(x) end
    for _, x in ipairs(M) do packMel(x) end
    while #MS > 0 do
        local x = table.remove(MS, 1)
        if adv() then put(x, cur) else rest[#rest + 1] = x end
    end
    -- 猎人 / 法系：放进已有同类的队；没有就放空位最多的队（只在 1..G 里挑，挑不到再进 rest）
    local function packSame(x)
        local best, bs
        for g = 1, G do
            if room(g) > 0 then
                local s = (hv[g].k[x.k] or 0) * 10 + room(g) - (hv[g].mel > 0 and 1 or 0)
                if not bs or s > bs then best, bs = g, s end
            end
        end
        if best then put(x, best) else rest[#rest + 1] = x end
    end
    for _, x in ipairs(HU) do packSame(x) end
    for _, x in ipairs(CA) do packSame(x) end
    -- 治疗：座位先（近战队没萨满 → 治疗萨），多的放治疗最少的队
    for g = 1, G do
        if seat[g] then
            seat[g] = nil
            local x
            if hv[g].mel > 0 and hv[g].sham == 0 and #HS > 0 then x = table.remove(HS, 1)
            elseif #HL > 0 then x = table.remove(HL, 1)
            else x = table.remove(HS, 1) end
            if x then put(x, g) end
        end
    end
    local function packHeal(x)
        local best
        for g = 1, G do
            if free(g) > 0 then
                local better = not best or hv[g].heal < hv[best].heal
                if not better and x.cls == "SHAMAN" and hv[g].heal == hv[best].heal then
                    better = (hv[g].mel > 0 and hv[g].sham == 0) and not (hv[best].mel > 0 and hv[best].sham == 0)
                end
                if better then best = g end
            end
        end
        if best then put(x, best) else rest[#rest + 1] = x end
    end
    for _, x in ipairs(HS) do packHeal(x) end
    for _, x in ipairs(HL) do packHeal(x) end
    for _, x in ipairs(rest) do if not anyFree(x, 1, 8, 1) then plan[x.key] = nil end end
    return plan, info
end

-- ---------- 谁在团里 + 名单信息 ----------
-- 在团队里 = 团里的人（名单里的带上建议小队 / 职责 / 专精）；不在团队里 = 名单里正式的人（只能预览）
function GR.People()
    local list = J.Current()
    local idx, first = {}, {}
    for _, p in ipairs(list and list.ppl or {}) do
        if type(p) == "table" and type(p.n) == "string" and p.n ~= "" then
            idx[S.Key(p.n)] = p
            local fk = S.Key(S.First(p.n))
            first[fk] = first[fk] == nil and p or false
        end
    end
    local out = {}
    if API.inRaid() then
        for _, m in ipairs(S.Units()) do
            local p = idx[m.key] or (not m.full:find(" ", 1, true) and first[m.key]) or nil
            out[#out + 1] = { key = m.key, name = m.full, cls = m.cls or (p and p.cls), cur = m.group, index = m.index, listed = p ~= nil,
                grp = p and p.grp or 0, r = p and p.r, slot = p and p.slot, spec = p and p.spec, role = m.role, mt = m.mt }
        end
    else
        for _, p in ipairs(list and list.ppl or {}) do
            if idx[S.Key(p.n or "")] == p and p.st ~= "bench" and #out < 40 then
                out[#out + 1] = { key = S.Key(p.n), name = p.n, cls = p.cls, listed = true, grp = p.grp or 0, r = p.r, slot = p.slot, spec = p.spec }
            end
        end
    end
    return out, list
end

function GR.Rebuild()
    local people, list = GR.People()
    local plan, info = GR.Plan(people)
    local by = {}
    for _, x in ipairs(people) do by[x.key] = x end
    GR.cur = { people = people, plan = plan, info = info, by = by, list = list }
    GR.sel = nil
    return GR.cur
end

-- 预览 / 打印用：队号 → 人（同队里按 坦 → 近战 → 猎人 → 法系 → 治疗 → 名字）
local KORD = { tank = 1, melee = 2, hunter = 3, caster = 4, heal = 5 }
function GR.ByGroup(cur)
    cur = cur or GR.cur
    local by = {}
    for g = 1, 8 do by[g] = {} end
    for _, x in ipairs(cur and cur.people or {}) do
        local g = cur.plan[x.key]
        if g then table.insert(by[g], x) end
    end
    for g = 1, 8 do
        table.sort(by[g], function(a, b)
            if KORD[a.k or ""] ~= KORD[b.k or ""] then return (KORD[a.k or ""] or 9) < (KORD[b.k or ""] or 9) end
            return tostring(a.name) < tostring(b.name)
        end)
    end
    return by
end

-- ---------- 执行 ----------
function GR.CanMove()
    if not API.inRaid() then return false end
    if API.isLeader() then return true end
    local ok, a = pcall(UnitIsGroupAssistant, "player")
    return ok and a and true or false
end
local function waitCombat()
    if GR.waiting then return end
    GR.waiting = true
    R.Print(L("调小队：战斗中不动，脱战后自动接着调", "Groups: in combat, will continue after combat"))
    if not GR.ev then
        GR.ev = CreateFrame("Frame")
        GR.ev:SetScript("OnEvent", function(self)
            pcall(self.UnregisterEvent, self, "PLAYER_REGEN_ENABLED")
            GR.waiting = false
            if C_Timer and C_Timer.After then C_Timer.After(0.5, GR.Step) else GR.Step() end
        end)
    end
    pcall(GR.ev.RegisterEvent, GR.ev, "PLAYER_REGEN_ENABLED")
end
-- 开始调：plan = key → 队号；返回 ok, why（noraid / notlead / combat / busy）
function GR.Apply(plan)
    if not API.inRaid() then return false, "noraid" end
    if not GR.CanMove() then return false, "notlead" end
    GR.job = { plan = plan, tries = {}, skip = {}, steps = 0, moved = 0 }
    if API.inCombat() then waitCombat(); return true, "combat" end
    GR.Step()
    return true
end
function GR.Step()
    local job = GR.job
    if not job then return end
    if API.inCombat() then waitCombat(); return end
    if not GR.CanMove() then GR.job = nil; R.Print(L("调小队：停了（不在团队里 / 不是团长或助理了）", "Groups: stopped (not in raid / not lead)")); return end
    if job.steps >= GR.MAX_STEPS then GR.Finish(); return end
    local units = S.Units()
    local cnt, inG = {}, {}
    for g = 1, 8 do cnt[g] = 0; inG[g] = {} end
    for _, m in ipairs(units) do
        local g = m.group or 1
        if cnt[g] then cnt[g] = cnt[g] + 1; table.insert(inG[g], m) end
    end
    local mv
    for _, m in ipairs(units) do
        local tg = job.plan[m.key]
        if tg and tg ~= m.group and not job.skip[m.key] and m.index then mv = m; break end
    end
    if not mv then GR.Finish(); return end
    local tg = job.plan[mv.key]
    job.tries[mv.key] = (job.tries[mv.key] or 0) + 1
    if job.tries[mv.key] > GR.TRIES then job.skip[mv.key] = true
    elseif cnt[tg] < 5 then
        local ok2, err2 = pcall(SetRaidSubgroup, mv.index, tg)
        if not ok2 then R.Print("|cffff6060" .. L("调小队失败：", "Move failed: ") .. tostring(err2) .. "|r"); job.skip[mv.key] = true
        else job.moved = job.moved + 1 end
    else
        local best, bs
        for _, o in ipairs(inG[tg]) do
            local og = job.plan[o.key]
            local s = (og == mv.group and 3) or (og == nil and 1) or (og ~= tg and 2) or 0
            if s > 0 and o.index and (not bs or s > bs) then best, bs = o, s end
        end
        if best then
            local ok2, err2 = pcall(SwapRaidSubgroup, mv.index, best.index)
            if not ok2 then R.Print("|cffff6060" .. L("换小队失败：", "Swap failed: ") .. tostring(err2) .. "|r"); job.skip[mv.key] = true
            else job.moved = job.moved + 1 end
        else job.skip[mv.key] = true end
    end
    job.steps = job.steps + 1
    if C_Timer and C_Timer.After then C_Timer.After(GR.STEP, GR.Step) end
end
function GR.Finish()
    local job = GR.job
    GR.job = nil
    if not job then return end
    local by = {}
    for g = 1, 8 do by[g] = {} end
    local miss = {}
    for _, m in ipairs(S.Units()) do
        local g = m.group or 1
        if by[g] then table.insert(by[g], m.name) end
        if job.plan[m.key] and job.plan[m.key] ~= g then miss[#miss + 1] = m.name end
    end
    R.Print(string.format(L("调小队完成：动了 %d 步%s", "Groups done: %d moves%s"), job.moved, #miss > 0 and string.format(L("，%d 人没调过去：%s", ", %d not moved: %s"), #miss, S.Join(miss, 8)) or ""))
    for g = 1, 8 do
        if #by[g] > 0 then R.Print(string.format(L("　%d队：%s", "  G%d: %s"), g, table.concat(by[g], L("、", ", ")))) end
    end
    GR.Rebuild()
    pcall(GR.Draw)
end
-- 一键：按名单重新排 + 直接调（全员到齐自动调也走这里）
function GR.Run()
    local cur = GR.Rebuild()
    local ok, why = GR.Apply(cur.plan)
    if not ok then R.Print(why == "notlead" and L("调小队：你不是团长 / 助理", "Groups: not leader / assist") or L("调小队：不在团队里", "Groups: not in a raid")) end
    return ok, why
end

-- ---------- 小队预览 ----------
local f
local function label(x)
    local t = "|cff" .. S.Color(x.cls) .. tostring(x.name) .. "|r"
    if GR.sel == x then t = "|cffffd200>|r" .. t end
    if not x.listed then t = t .. L("|cff999999(外)|r", "|cff999999(x)|r") end
    local g = GR.cur and GR.cur.plan[x.key]
    if x.cur and g and x.cur ~= g then t = t .. "|cff999999←" .. x.cur .. "|r" end
    return t
end
function GR.Click(g, x)
    local cur = GR.cur
    if not cur then return end
    local sel = GR.sel
    if not sel then GR.sel = x; GR.Draw(); return end
    if x == sel then GR.sel = nil; GR.Draw(); return end
    local plan = cur.plan
    local sg = plan[sel.key]
    if x then
        if plan[x.key] == sg then GR.sel = x; GR.Draw(); return end
        plan[x.key], plan[sel.key] = sg, plan[x.key]
    elseif g == sg then GR.sel = nil; GR.Draw(); return
    else
        local n = 0
        for _, y in ipairs(cur.people) do if plan[y.key] == g then n = n + 1 end end
        if n >= 5 then R.Print(L("那队满 5 人了：点那队里的人 = 互换", "That group is full: click a member to swap")); return end
        plan[sel.key] = g
    end
    GR.sel = nil
    GR.Draw()
end
local function build()
    local W = ns.W
    f = W.Panel("GearInsightForeverRaidGroups", UIParent, 924, 236, L("小队预览 · 调小队", "Subgroups"))
    if W.Draggable then W.Draggable(f) end
    f:SetPoint("CENTER", 0, 80); f:SetFrameStrata("DIALOG")
    local b = f.body
    f.info = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.info:SetPoint("TOPLEFT", 0, 0); f.info:SetWidth(896); f.info:SetJustifyH("LEFT")
    f.head, f.cells = {}, {}
    for g = 1, 8 do
        local x = (g - 1) * 112
        local h = R.TextButton(b, "", 108, 18); h:SetPoint("TOPLEFT", x, -18)
        h:SetScript("OnClick", function() GR.Click(g, nil) end)
        f.head[g] = h
        f.cells[g] = {}
        for i = 1, 5 do
            local c = R.TextButton(b, "", 108, 18); c:SetPoint("TOPLEFT", x, -38 - (i - 1) * 19)
            c:SetScript("OnClick", function(self) GR.Click(g, self.x) end)
            R.AI.Tip(c, L("小队预览", "Preview"), function()
                local y = c.x
                if not y then return { L("点这里 = 把选中的人挪到这队", "Click: move the selected player here") } end
                return { tostring(y.name), (y.spec or "") .. " " .. S.ClsName(y.cls) .. (y.slot and ("  " .. y.slot) or ""),
                    y.listed and L("名单里", "Listed") .. ((y.grp or 0) > 0 and string.format(L("，建议 %d 队", ", suggested G%d"), y.grp) or "") or L("不在名单里（排最后）", "Not listed"),
                    y.cur and string.format(L("现在 %d 队", "Now G%d"), y.cur) or "",
                    L("点人 → 点别的队的人互换，或点空格 / 队名挪过去", "Click a player, then another group to move / swap") }
            end)
            f.cells[g][i] = c
        end
    end
    local function btn(text, w, fn)
        local x = ns.Button(b, text, w, 22, fn)
        return x
    end
    f.go = btn(L("执行调整", "Apply"), 110, function()
        local ok, why = GR.Apply(GR.cur and GR.cur.plan or {})
        if not ok then R.Print(why == "notlead" and L("调小队：你不是团长 / 助理", "Groups: not leader / assist") or L("调小队：不在团队里（只能预览）", "Groups: not in a raid (preview only)")) end
    end)
    f.go:SetPoint("BOTTOMRIGHT", 0, 0)
    f.re = btn(L("重新自动排", "Re-plan"), 110, function() GR.Rebuild(); GR.Draw() end)
    f.re:SetPoint("RIGHT", f.go, "LEFT", -6, 0)
    f.close = btn(L("关闭", "Close"), 70, function() f:Hide() end)
    f.close:SetPoint("RIGHT", f.re, "LEFT", -6, 0)
    GR.frame = f
    return f
end
function GR.Draw()
    if not (f and f:IsShown() and GR.cur) then return end
    local by = GR.ByGroup()
    for g = 1, 8 do
        local n = #by[g]
        f.head[g]:SetText(string.format(L("|cffffd200%d队|r (%d)", "|cffffd200G%d|r (%d)"), g, n))
        for i = 1, 5 do
            local c, x = f.cells[g][i], by[g][i]
            c.x = x
            c:SetText(x and label(x) or "|cff555555·|r")
        end
    end
    local cur, i = GR.cur, GR.cur.info
    local t = string.format(L("名单：%s · 按建议小队 %d 人 · 自动排 %d 人 · 名单外 %d 人（排最后）", "List: %s · suggested %d · auto %d · not listed %d"),
        cur.list and tostring(cur.list.title or "") or L("（没有名单）", "(none)"), i.fixed, i.auto, i.unl)
    if not API.inRaid() then t = t .. L(" · |cffffd200不在团队里：只能预览|r", " · |cffffd200not in a raid: preview only|r")
    elseif not GR.CanMove() then t = t .. L(" · |cffff6060你不是团长 / 助理|r", " · |cffff6060not leader / assist|r")
    elseif API.inCombat() then t = t .. L(" · |cffffd200战斗中：点执行会等脱战|r", " · |cffffd200in combat: waits|r") end
    if GR.job then t = t .. L(" · |cff33ff99调整中…|r", " · |cff33ff99applying…|r") end
    f.info:SetText(t)
end
function GR.Open()
    if not f then build() end
    GR.Rebuild()
    f:Show()
    GR.Draw()
    return f
end
