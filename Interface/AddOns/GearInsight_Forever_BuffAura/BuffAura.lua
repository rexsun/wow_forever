-- HOLD：BUFF 检查的「光环」两行（11-28 用户截图 BUFF 检查浮窗 +「其实光环加一下提醒」→「光环主要监督是不是每个QS都开了」）
--   按需子插件：_BuffCheck 的 B.Update 看到队里有圣骑士 / 猎人才 LoadAddOn 一次（B.LoadAura）；_BuffCheck 内存只剩 2.5 KB 放不下才单拆（线 BUFFAURA_KB = 30）
--   加载后包住检查器的 B.Members / Compute / Look / RowText / MissText / AskText（检查器自己的逻辑不动；没装这个 = 检查器一模一样）
-- ① 圣骑士光环行 = 每个圣骑士（QS）开没开：「QS 3/3 都开了」（绿）/「QS 2/3 · 张三没开」（红，名字职业色）/「李四?」= 读不到，不算没开；
--    同小队两人开同一种 = 黄字「重复 虔诚」（抗性光环技能说明写「队伍和团队成员」= 全团，不同小队也算重复）；我是圣骑士我没开 = 红字（row.meOff）
--    右边「← 圣光的庇佑:惩罚 张三:没开 李四:虔诚」放不下就截掉，悬停看全（名字 / 光环全名 / 小队号）+ 次要信息：谁不在光环里（不在 30 码 / 没开）
--    判「开了」（qsOf）：我自己看姿态条（0 = 没开）→ 读得到他身上的增益：来源是他自己的光环（他一定在自己光环里；来源读不到的 = 小队里只有他一个圣骑士才算他的），
--    一个都不是他的 = 没开 → 他读不到（保密 / 不在视野）：同小队队员身上来源是他的 → 都不知道 = 「?」。战场同样
-- ② 强击光环行（射击天赋；无限里 30 分钟、全团、技能说明「远程攻击强度」→ only = 只算猎人）：照旧按猎人身上有没有：全有 / 缺 N
-- ③ 名字 / id：开服客户端技能书 services/dashboard/static/data/forever/spellbook.json（1.60.1.70862，DB2），同 _Class 的 AuraRemind.lua AR.LINES、
--    _ClassHunter 的 TrueshotRemind.lua（1299348 等级 2 · 20905 等级 4 · 20906 等级 5；19506 = 天赋等级 1）；无限没有十字军光环 / 圣洁光环
-- ④ 提醒：「你自己没开」照旧交给职业插件（圣骑士 AuraRemind 小条 / 猎人 TrueshotRemind 浮标），这里只把行标红；光环行的 prov 不含我 →
--    检查器的「补 BUFF」不会因为光环行叫我（别的圣骑士没开也不叫我）。右键「队伍里说缺谁」（⛔ 玩家点了才发）= 「没开光环：张三」，「密 XX」= 请他开光环
-- ⑤ 12-04 用户「BUFF检查，如果是QS T的话，帮忙检查 正义之怒开没开」：正义之怒行（无限里是防护天赋 25780，开服技能书）
--    谁算坦克 QS：队伍职责分配了坦克 / 没分配职责时：我自己点了这个天赋、别人这次组队里被看见开过正义之怒；分配了治疗 / 输出的不算
--    每个坦克 QS 开没开：「坦克QS 1/1 都开了」/「坦克QS 0/1 · 张三没开」/ 读不到「张三?」不算没开；
--    我是坦克 QS 没开 = 进 miss + prov 有我 → 检查器「补 BUFF」照常提醒我自己（屏幕上方，不发言）；右键「密 XX」=「能开一下正义之怒吗？」
-- ⛔ 不建框体、不注册事件；每个接口 pcall、保密值不碰
local _, ns = ...; ns = _G.GearInsightForever or ns
local B = ns and ns.BuffCheck
if not B or B.AURA or not B.Match then return end

local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function sec(v) return ns.Secret ~= nil and ns.Secret(v) end
local function ask(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if not ok or v == nil or sec(v) then return nil end
    return v
end
local function short(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or n end
local match, BYID = B.Match, B.BYID
local QS, RED, YEL, GRN, GRY = "|cfff58cba", "|cffff4d40", "|cffffd91a", "|cff73ff73", "|cff9a9a9a"   -- 圣骑士职业色 / 同 B.COLOR

-- ---------- 目录（来源见文件头）----------
local P = { k = "aura", cls = "PALADIN", lv = 1, aura = true, party = true, cn = "光环", en = "Aura",
    sub = {
        { k = "dev", cn = "虔诚", en = "Devotion", ids = { 465, 10290, 643, 10291, 1032, 10292, 10293 } },          -- 虔诚光环 1-7 级
        { k = "ret", cn = "惩罚", en = "Retribution", ids = { 7294, 10298, 10299, 10300, 10301 } },               -- 惩罚光环 1-5 级
        { k = "con", cn = "专注", en = "Concentration", ids = { 19746 } },                                        -- 专注光环
        { k = "sha", raid = true, cn = "暗影抗性", en = "Shadow Res", ids = { 19876, 19895, 19896 } },            -- 暗影抗性光环 1-3 级
        { k = "fro", raid = true, cn = "冰霜抗性", en = "Frost Res", ids = { 19888, 19897, 19898 } },             -- 冰霜抗性光环 1-3 级
        { k = "fir", raid = true, cn = "火焰抗性", en = "Fire Res", ids = { 19891, 19899, 19900 } },              -- 火焰抗性光环 1-3 级
    } }
local H = { k = "ts", cls = "HUNTER", lv = 20, dur = 1800, aura = true, talent = true, only = "HUNTER", cn = "强击光环", en = "Trueshot",
    ids = { 19506, 1299346, 1299348, 20905, 20906 } }   -- 11-29 加 1299346（等级 1）
local F = { k = "rf", cls = "PALADIN", lv = 10, aura = true, cn = "正义之怒", en = "Righteous Fury", ids = { 25780 } }
B.AURA = { P, H, F }
for _, t in ipairs(B.AURA) do
    for _, s in ipairs(t.sub or { t }) do
        local v = { t, t.sub and s or nil }
        for _, id in ipairs(s.ids) do BYID[id] = v end
        if t.sub then s.ids = nil end   -- 各光环的 id 只用来认（BYID）；扔掉省内存（行首图标用 P.ids）
    end
end
P.ids = { 465 }
B.named = nil   -- 检查器下次按名字再认一遍（含光环名）

local M0, C0, LK, RT, MT, AT = B.Members, B.Compute, B.Look, B.RowText, B.MissText, B.AskText
-- 团队里的小队号（光环只罩自己小队）
function B.Members()
    local list = M0()
    for _, m in ipairs(list) do
        local r = type(m.unit) == "string" and m.unit:match("^raid(%d+)$")
        if r then local ok, _, _, g = pcall(GetRaidRosterInfo, tonumber(r)); m.grp = ok and not sec(g) and tonumber(g) or nil end
    end
    return list
end

-- ---------- 算一行（纯函数，离线测试直接喂 members）----------
-- 我开的哪个光环：姿态条（0 = 没开；读不到 = nil）
local function stance()
    local i = ask(GetShapeshiftForm)
    if i == 0 or not i then return i end
    local ok, _, _, _, sid = pcall(GetShapeshiftFormInfo, i)
    return ok and not sec(sid) and tonumber(sid) or nil
end
-- 一个圣骑士开没开 → "on", 光环 | "off" | "?"（规则见文件头 ①）；pa[队员] = { { s = 光环, by = 来源名字 } }（读不到这个人 = nil）
local function qsOf(p, me, mine, pa, prov, members)
    if p == me and mine == 0 then return "off" end
    if p == me and mine and BYID[mine] and BYID[mine][1] == P then return "on", BYID[mine][2] end
    local own, anon = pa[p], nil
    for _, x in ipairs(own or {}) do
        if x.by == p.name then return "on", x.s end
        anon = anon or (not x.by and x)
    end
    if anon then
        local n = 0
        for _, q in ipairs(prov) do if q.grp == p.grp then n = n + 1 end end
        if n == 1 then return "on", anon.s end
    elseif own then return "off" end
    for _, m in ipairs(members) do
        if m ~= p and m.grp == p.grp then
            for _, x in ipairs(pa[m] or {}) do if x.by == p.name then return "on", x.s end end
        end
    end
    return "?"
end
-- → row（同检查器的行：t / prov / miss / soon / far / need）| nil。prov 不含我。
--   圣骑士光环行另有：qs = { { n, g, st, s } } / miss = 没开的圣骑士（不含我）/ meOff / dup / run（右边）/ cover = 谁不在光环里（悬停）
function B.AuraRow(t, members, knows)
    local prov = B.Providers(t, members, knows)
    if not prov[1] then return nil end
    local row, me, pa, cover, txt = { t = t, prov = {}, miss = {}, soon = {}, far = 0, need = 0 }, nil, {}, {}, {}
    for _, m in ipairs(members) do
        local reach, got = not t.party, false
        if m.me then me = m end
        for _, p in ipairs(prov) do if p.grp == m.grp then reach = true end end
        if m.auras then
            pa[m] = {}
            for _, a in ipairs(m.auras) do
                local at, s = match(a)
                if at == t then got = true; pa[m][#pa[m] + 1] = { s = s, by = a.src and ask(UnitName, a.src) or nil } end
            end
        end
        if reach and (not t.only or t.only == m.cls) and m.online ~= false and not m.dead then
            if not t.sub then row.need = row.need + 1 end
            if not m.auras then row.far = row.far + 1
            elseif not got then cover[#cover + 1] = m.name end
        end
    end
    if not t.sub then   -- 强击光环：猎人身上有没有
        row.miss = cover
        for _, p in ipairs(prov) do
            txt[#txt + 1] = short(p.name)
            if p == me then row.meOff = row.need > 0 and me.auras and not pa[me][1] or nil else row.prov[#row.prov + 1] = p.name end
        end
    else
        row.cover, row.qs = cover, {}
        local mine, seen, rest = me and me.cls == t.cls and stance(), {}, {}
        for _, p in ipairs(prov) do
            if not p.dead then
                local st, s = qsOf(p, me, mine, pa, prov, members)
                row.qs[#row.qs + 1] = { n = p.name, g = p.grp, st = st, s = s }
                row.need = row.need + 1
                if p == me then row.meOff = st == "off" or nil
                elseif st == "off" then row.miss[#row.miss + 1] = p.name; row.prov[#row.prov + 1] = p.name
                else rest[#rest + 1] = p.name end
                if s then
                    local k = s.k .. (s.raid and "" or tostring(p.grp))
                    if seen[k] then row.dup = s end
                    seen[k] = true
                end
                txt[#txt + 1] = short(p.name) .. ":" .. (s and L(s.cn, s.en) or st == "off" and L("没开", "off") or "?")
            end
        end
        for _, n in ipairs(rest) do row.prov[#row.prov + 1] = n end   -- 没开的排前面（右键「密 XX」先密他）
    end
    row.run = table.concat(txt, " ")
    if row.need > 0 then return row end
    return nil
end
-- 正义之怒行（规则见文件头 ⑤）→ row | nil
B.rfSeen = {}
function B.RfRow(members, knows)
    local row, rest, txt = { t = F, prov = {}, miss = {}, soon = {}, far = 0, need = 0, qs = {}, cover = {} }, {}, {}
    for _, m in ipairs(members) do
        if m.cls == "PALADIN" and m.online ~= false and not m.dead and (m.lv or 0) >= F.lv then
            local on
            if m.auras then on = false; for _, a in ipairs(m.auras) do if match(a) == F then on = true end end end
            if on then B.rfSeen[m.name] = true end
            local r = m.role or ask(UnitGroupRolesAssigned, m.unit)
            if r == "TANK" or ((r == nil or r == "NONE") and (B.rfSeen[m.name] or (m.me and knows and knows(F)))) then
                local st = on == nil and "?" or on and "on" or "off"
                row.need = row.need + 1
                row.qs[#row.qs + 1] = { n = m.name, st = st }
                if st == "off" then row.miss[#row.miss + 1], row.prov[#row.prov + 1], row.meOff = m.name, m.name, m.me or row.meOff
                else rest[#rest + 1] = m.name; if st == "?" then row.far = row.far + 1 end end
                txt[#txt + 1] = short(m.name) .. ":" .. (st == "on" and L("开了", "on") or st == "off" and L("没开", "off") or "?")
            end
        end
    end
    for _, n in ipairs(rest) do row.prov[#row.prov + 1] = n end
    row.run = table.concat(txt, " ")
    return row.need > 0 and row or nil
end
-- 光环两行插在祝福后面（神圣之灵 / 暗影防护 / 战斗怒吼前面）；面板行建好后补挂一次悬停
local tip
function B.Compute(members, now, knows, own)
    local rows = C0(members, now, knows, own)
    local at = #rows + 1
    for i = #rows, 1, -1 do
        local k = rows[i].t.k
        if k == "spirit" or k == "shadow" or k == "shout" then at = i end
    end
    for _, t in ipairs({ H, P }) do
        local r = B.AuraRow(t, members, knows)
        if r then table.insert(rows, at, r) end
    end
    local rf = B.RfRow(members, knows)
    if rf then table.insert(rows, at, rf) end
    local ui = B.ui
    if ui and ui.rows and ui.rows[1] and not ui.auraTip and not ask(InCombatLockdown) then   -- 检查器建的安全按钮：HookScript 不顶掉原来的脚本
        ui.auraTip = true
        for _, b in ipairs(ui.rows) do
            pcall(b.HookScript, b, "OnEnter", tip)
            pcall(b.HookScript, b, "OnLeave", GameTooltip_Hide)
        end
    end
    return rows
end

-- ---------- 面板 ----------
function B.Look(row)
    if row.meOff then return "miss" end
    local v = LK(row)
    return v == "ok" and row.dup and "soon" or v
end
-- 状态栏：圣骑士光环行「QS 3/3 都开了」/「QS 2/3 · 张三没开」/「李四?」+「· 重复 虔诚」；强击光环行照旧，我没开加「你没开 · 」
function B.RowText(row)
    local full, a, b, who = RT(row)
    if not row.t.aura then return full, a, b, who end
    if row.qs then
        local col = ({ miss = RED, soon = YEL })[B.Look(row)] or GRN
        local on, off, unk = 0, {}, {}
        for _, q in ipairs(row.qs) do
            if q.st == "on" then on = on + 1
            elseif q.st == "off" then off[#off + 1] = QS .. short(q.n) .. "|r" .. col
            else unk[#unk + 1] = short(q.n) .. "?" end
        end
        b = col .. (row.t == F and L("坦克QS ", "Tank ") or "QS ") .. on .. "/" .. #row.qs .. (off[1] and (" · " .. table.concat(off, L("、", ", ")) .. L("没开", " off")) or unk[1] and "" or L(" 都开了", " all on"))
            .. (unk[1] and (" · " .. GRY .. table.concat(unk, " ") .. "|r" .. col) or "")
            .. (row.dup and ("|r" .. YEL .. L(" · 重复 ", " · dup ") .. L(row.dup.cn, row.dup.en)) or "") .. "|r"
    elseif row.meOff then b = b:sub(1, 10) .. L("你没开 · ", "yours off · ") .. b:sub(11) end   -- b 开头是「|cffRRGGBB」10 个字
    who = GRY .. "  ← " .. row.run .. "|r"   -- 放不下就截掉（那一栏不折行），悬停看全
    return a .. "  " .. b .. who, a, b, who
end

-- ---------- 悬停 / 右键喊话：只在玩家动手时用 → 源码字符串，第一次用到才编译（省内存；同 DungeonNav 的做法）----------
--   悬停 = 每个圣骑士（名字 / 光环全名 / 小队号）+ 次要信息：谁不在光环里（不在 30 码 / 没开）、读不到几个
--   右键（⛔ 玩家点了才发）：圣骑士光环行「队伍里说缺谁」= 「没开光环：张三」，「密 XX」= 「能开一下光环吗？」
local UI_SRC = [=[
local B,ns,L,short,QS,MT,AT=...
local function CL(zh,en) return ns.ChatL and ns.ChatL(zh,en) or L(zh,en) end
local U={}
function U.tip(b)
 local row=b and rawget(b,"row")
 if not (row and row.t.aura and GameTooltip and GameTooltip.SetOwner) then return end
 GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
 GameTooltip:AddLine("|cff33ff99GI|r "..B.Name(row.t))
 for _,q in ipairs(row.qs or {}) do
  local right=q.s and L(q.s.cn.."光环",q.s.en.." Aura") or q.st=="on" and L("开了","on") or q.st=="off" and ("|cffff4d40"..L("没开","off").."|r") or L("读不到","unknown")
  GameTooltip:AddDoubleLine(QS..q.n.."|r"..(q.g and string.format(L("（%d 队）"," (group %d)"),q.g) or ""),right,1,1,1,1,1,1)
 end
 local cover=row.cover or row.miss
 if cover[1] then GameTooltip:AddLine(L("不在光环里（不在 30 码 / 没开）：","Not covered (out of 30 yd / off): ")..table.concat(cover,L("、",", ")),0.6,0.6,0.6,true) end
 if row.far>0 then GameTooltip:AddLine(string.format(L("读不到 %d 人","%d unreadable"),row.far),0.6,0.6,0.6) end
 GameTooltip:Show()
end
function U.miss(row)
 if not row.qs then return MT(row) end
 if not row.miss[1] then return nil end
 local n={}
 for i=1,math.min(#row.miss,8) do n[i]=short(row.miss[i]) end
 return (row.t.k=="rf" and CL("没开正义之怒：","Righteous Fury off: ") or CL("没开光环：","Aura off: "))..table.concat(n,CL("、",", "))
end
function U.ask(row)
 if not row.qs then return AT(row) end
 return row.miss[1] and (row.t.k=="rf" and CL("能开一下正义之怒吗？","Could you turn Righteous Fury on?") or CL("能开一下光环吗？","Could you turn your aura on?")) or nil
end
return U
]=]
local U
local function lazy(k, x)
    if not U then
        local ok, v = pcall(loadstring(UI_SRC, "=BuffAuraUI"), B, ns, L, short, QS, MT, AT)
        UI_SRC, U = nil, ok and v or {}
    end
    if U[k] then return U[k](x) end
end
tip = function(b) lazy("tip", b) end
function B.MissText(row) return lazy("miss", row) end
function B.AskText(row) return lazy("ask", row) end

B.aura = true
