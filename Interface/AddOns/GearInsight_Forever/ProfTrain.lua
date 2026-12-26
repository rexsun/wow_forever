-- 专业「每一档去哪学」（12-01 用户「炼金150以后的炼金术在哪里学」「在插件都加上」「所有专业」）
--   专业页多一个子页「去哪学」：选专业 → 初级 1-75 / 中级 75-150 / 高级 150-225 / 大师级 225-300 每一档能去哪学，
--   只列自己阵营能用的（联盟 / 部落 / 中立），当前档绿色、下一档金色；点一行 = 地图上插旗 + 开世界地图（ns.ShowOnMap，有 TomTom 也加）。
--   书 / 任务档（烹饪 / 钓鱼 / 急救的高级、大师级）列卖书的人 / 接任务的人。
--   技能离上限 ≤ 10 点（140/150）：「去哪学」和冲级路线（专业助手）顶上一行都显眼提示「下一档去 XX 学」。
--   数据 ProfTrainData.lua（scripts/gi_forever_prof_trainers.py：攻略站《无限》训练师表 × QuestieDB《无限》× Wowhead《无限》× 经典库 × 游戏内实测）。
--   打开专业训练师窗口时：记下这位训练师教到哪一档、站在哪（本地补《无限》数据，列表里标「你见过」）。
--   ⛔ 在 HOLD（_Prof/_hold.txt）：没在游戏里实测完不进发行包。
local _, ns = ...; ns = _G.GearInsightForever or ns

local T = {}
ns.ProfTrain = T

local function D() return ns.ProfTrainData end
local function P() return ns.Prof end
local GREEN, GOLD, GREY, ORANGE, BLUE = "|cff33ff99", "|cffffd100", "|cff999999", "|cffff8040", "|cff66ccff"
T.NEAR = 10          -- 离上限还差这么多点以内 = 快到上限，显眼提示下一档
T.LIST_MAX = 5       -- 初级 / 中级这种到处都能学的档，只列最近的几位
T.RANGE = { "1-75", "75-150", "150-225", "225-300" }
T.CAP = { 75, 150, 225, 300 }
local TIER_ZH = { "初级", "中级", "高级", "大师级" }
-- 制造专业高级 / 大师级的角色等级：攻略站（Warcraft Tavern）+ B 站 / 抖音 6 位作者都写 20 / 35 级，游戏内还没实测；
--   采集 / 烹饪 / 急救 / 钓鱼的训练师档 Beta 实测不看等级（GetTrainerServiceLevelReq = 0），不写
T.CRAFT = { alchemy = true, blacksmithing = true, enchanting = true, engineering = true, leatherworking = true, tailoring = true }
T.CRAFT_LV = { [3] = 20, [4] = 35 }
function T.LevelNeed(key, t)
    if T.CRAFT[key] then return T.CRAFT_LV[t] end
    return nil
end
local TIER_EN = { "Apprentice", "Journeyman", "Expert", "Artisan" }

function T.TierName(key, t)
    local p = ns.ProfData and ns.ProfData.profs and ns.ProfData.profs[key]
    local tt = p and p.tiers and p.tiers[t]
    if tt then return ns.L(tt.zh, tt.en) end
    return ns.L(TIER_ZH[t] or "?", TIER_EN[t] or "?")
end

function T.MySide()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    if ns.Secret and ns.Secret(f) then f = nil end
    return f == "Horde" and "H" or f == "Alliance" and "A" or nil
end
local function sideOK(sd, my)
    return sd == "N" or not my or sd == my
end

-- 现在在第几档（按技能上限；还没学 = 0）
function T.CurTier(s)
    if not s or not s.r then return 0 end
    local m = tonumber(s.m) or 0
    for i, c in ipairs(T.CAP) do
        if m > 0 and m <= c then return i end
    end
    if m > 300 then return 4 end
    -- 上限读不到：按技能点推
    for i, c in ipairs(T.CAP) do if s.r < c then return i end end
    return 4
end

-- ---------- 距离（同 Trainers.lua：世界坐标、同一块大陆才比） ----------
local wcache = {}
local function world(ui, x, y)
    if not (ui and ui > 0 and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local key = ui .. ":" .. x .. ":" .. y
    local c = wcache[key]
    if c == nil then
        local ok, cont, v = pcall(C_Map.GetWorldPosFromMapPos, ui, CreateVector2D(x / 100, y / 100))
        c = (ok and cont and v and v.x) and { cont, v.x, v.y } or false
        wcache[key] = c
    end
    return c or nil
end
local function playerWorld()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local ok, ui = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or not ui or (ns.Secret and ns.Secret(ui)) then return nil end
    local ok2, p = pcall(C_Map.GetPlayerMapPosition, ui, "player")
    if not ok2 or not p then return nil end
    local x, y = p:GetXY()
    if not x or (x == 0 and y == 0) then return nil end
    return world(ui, x * 100, y * 100), ui
end
function T.Dist(e, pw)
    if not pw or not e.ui or e.ui == 0 then return nil end
    local w = world(e.ui, e.x, e.y)
    if not w or w[1] ~= pw[1] then return nil end
    return math.sqrt((w[2] - pw[2]) ^ 2 + (w[3] - pw[3]) ^ 2)
end

-- ---------- 本地补记：打开专业训练窗口时记下教到哪一档 ----------
local function seenDB()
    ns.db.prof = ns.db.prof or {}
    ns.db.prof.trainSeen = ns.db.prof.trainSeen or {}
    return ns.db.prof.trainSeen
end

-- 一条训练服务名 → (专业键, 档)；「高级炼金术」「Expert Alchemy」「Journeyman Alchemist」都认
function T.ParseService(name, sub)
    if type(name) ~= "string" or (ns.Secret and ns.Secret(name)) then return nil end
    local function try(s)
        for t = 1, 4 do
            for _, pre in ipairs({ TIER_ZH[t], TIER_EN[t] .. " " }) do
                if s:sub(1, #pre) == pre then
                    local rest = s:sub(#pre + 1)
                    local key = P() and P().KeyOf(rest)
                    if not key then
                        -- 英文职称：Alchemist / Blacksmith / Engineer …
                        local map = { Alchemist = "alchemy", Blacksmith = "blacksmithing", Engineer = "engineering", Tailor = "tailoring",
                            Cook = "cooking", Herbalist = "herbalism", Miner = "mining" }
                        key = map[rest]
                    end
                    if key then return key, t end
                end
            end
        end
    end
    local k, t = try(name)
    if not k and type(sub) == "string" and sub ~= "" and not (ns.Secret and ns.Secret(sub)) then
        k, t = try(sub .. " " .. name)
        if not k then k, t = try(sub .. name) end
    end
    return k, t
end

local function scanTrainer()
    if not (IsTradeskillTrainer and IsTradeskillTrainer()) then return end
    if not (GetNumTrainerServices and GetTrainerServiceInfo) then return end
    local npc = UnitName and UnitName("npc")
    if not npc or (ns.Secret and ns.Secret(npc)) then return end
    local ok, n = pcall(GetNumTrainerServices)
    local best = {}
    for i = 1, (ok and tonumber(n) or 0) do
        local ok2, name, sub = pcall(GetTrainerServiceInfo, i)
        if ok2 then
            local k, t = T.ParseService(name, sub)
            if k then best[k] = math.max(best[k] or 0, t) end
        end
    end
    if not next(best) then return end
    local ui, x, y
    if C_Map and C_Map.GetBestMapForUnit then
        local okm, m = pcall(C_Map.GetBestMapForUnit, "player")
        if okm and m then
            local okp, p = pcall(C_Map.GetPlayerMapPosition, m, "player")
            if okp and p then
                local px, py = p:GetXY()
                if px and px > 0 then ui, x, y = m, math.floor(px * 1000 + 0.5) / 10, math.floor(py * 1000 + 0.5) / 10 end
            end
        end
    end
    for k, t in pairs(best) do
        seenDB()[k .. "|" .. npc] = { key = k, tier = t, name = npc, ui = ui, x = x, y = y, side = T.MySide(), at = time and time() or 0 }
    end
end
do
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "TRAINER_SHOW")
    pcall(f.RegisterEvent, f, "TRAINER_UPDATE")
    f:SetScript("OnEvent", function() pcall(scanTrainer) end)
end

-- ---------- 查询 ----------
-- 能教第 t 档的训练师（本阵营 + 中立），按离你远近排：{ {name, en, ui, x, y, sd, sub, subEn, max, flag, d, seen}, ... }
function T.For(key, t, side)
    local d = D()
    side = side or T.MySide()
    local out, byName = {}, {}
    for _, e in ipairs(d and d.t and d.t[key] or {}) do
        if e[1] >= t and sideOK(e[7], side) then
            local r = { name = e[5], en = e[6], ui = e[2], x = e[3], y = e[4], sd = e[7], sub = e[8], subEn = e[9], max = e[1], flag = e[10], id = e[11] }
            out[#out + 1] = r
            byName[r.name] = r; byName[r.en] = r
        end
    end
    -- 你见过的（训练窗口实测）：已在表里的标「你见过」，表里没有的补上
    if ns.db then
        for _, s in pairs(seenDB()) do
            if s.key == key and (s.tier or 0) >= t and (not side or not s.side or s.side == side) then
                local r = byName[s.name]
                if r then
                    r.seen = true
                    if (s.tier or 0) > r.max then r.max = s.tier end
                elseif s.ui then
                    local nr = { name = s.name, en = s.name, ui = s.ui, x = s.x, y = s.y, sd = s.side or "N", sub = "", subEn = "", max = s.tier, flag = 0, seen = true, local_ = true }
                    out[#out + 1] = nr; byName[s.name] = nr
                end
            end
        end
    end
    local pw = playerWorld()
    for _, r in ipairs(out) do r.d = T.Dist(r, pw) end
    -- 排序：能算距离的近的在前 → 主城 → 其余按名字
    local CAP = { [1453] = 1, [1454] = 1, [1455] = 1, [1456] = 1, [1457] = 1, [1458] = 1 }
    table.sort(out, function(a, b)
        if a.d and b.d then return a.d < b.d end
        if a.d or b.d then return a.d ~= nil end
        local ca, cb = CAP[a.ui] and 0 or 1, CAP[b.ui] and 0 or 1
        if ca ~= cb then return ca < cb end
        return (a.name or "") < (b.name or "")
    end)
    return out
end

-- 书 / 任务档：{ kind, zh, en, sk, lv, cost, A, H, teach, … } 或 nil
function T.Special(key, t)
    local d = D()
    return d and d.s and d.s[key] and d.s[key][t] or nil
end

-- 学费：铜, 是否实测
function T.Cost(key, t)
    local c = D() and D().cost and D().cost[key] and D().cost[key][t]
    if not c then return nil end
    return c[1], c[2] == 1
end

local function money(c)
    if not c or c <= 0 then return nil end
    local g, s, b = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. ns.L("金", "g") end
    if s > 0 then out[#out + 1] = s .. ns.L("银", "s") end
    if b > 0 then out[#out + 1] = b .. ns.L("铜", "c") end
    return table.concat(out, " ")
end
T.Money = money

local function zoneName(ui)
    if not ui or ui == 0 then return ns.L("副本里", "in a dungeon") end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(ui)
    return info and info.name or tostring(ui)
end
T.ZoneName = zoneName

function T.Where(r)
    local z = zoneName(r.ui)
    -- 小地名：有客户端中文就按语言出，没有中文只能给英文原名
    local sub
    if r.sub and r.sub ~= "" then sub = ns.L(r.sub, (r.subEn and r.subEn ~= "") and r.subEn or r.sub)
    else sub = r.subEn or "" end
    local s = z .. (sub ~= "" and (" · " .. sub) or "")
    if r.ui and r.ui > 0 then s = s .. string.format(" %.1f, %.1f", r.x or 0, r.y or 0) end
    return s
end

-- 点一行：地图插旗 + 聊天框一行
function T.Pin(r)
    if not r then return false end
    local nm = ns.L(r.name, r.en)
    ns.Print(nm .. "  |cffaaaaaa" .. T.Where(r) .. "|r")
    if (r.ui or 0) > 0 and ns.ShowOnMap then
        local ok = ns.ShowOnMap(r.ui, { { r.x, r.y } }, nm)
        ns.Print(ns.L("已在地图上插旗（小地图边上有箭头指路）", "Waypoint set (follow the arrow on your minimap)"))
        return ok
    end
    if r.ui == 0 then ns.Print(ns.L("这位在副本里，地图上标不了：进副本后按地点找", "Inside a dungeon - no map pin; look for the spot inside")) end
    return false
end
function ns.ProfTrainPin(link) return T.Pin(link and link.pin) end

-- 下一档：{ t, list(最近的在前), sp(书/任务), need, near(快到上限) } 或 nil（已大师级）
function T.Next(key, s)
    local cur = T.CurTier(s)
    local t = cur + 1
    if t > 4 then return nil end
    local sp = T.Special(key, t)
    local list = sp and {} or T.For(key, t)
    local cap = s and tonumber(s.m) or 0
    local near = s and s.r and cap > 0 and (cap - s.r) <= T.NEAR or false
    return { t = t, list = list, sp = sp, near = near, cur = cur }
end

-- 书 / 任务档这一档本阵营该找谁：{ who = {…}, teach = {…} }
local function specialWho(sp, side)
    side = side or T.MySide()
    local lst = side and sp[side] or sp.A or sp.H or {}
    local w = lst[1]
    local who = w and { name = w[4], en = w[5], ui = w[1], x = w[2], y = w[3], sd = side or "N", sub = "", subEn = "", max = 0, flag = w[6] } or nil
    local teach
    for _, e in ipairs(sp.teach or {}) do
        if sideOK(e[6], side) then teach = { name = e[4], en = e[5], ui = e[1], x = e[2], y = e[3], sd = e[6], sub = "", subEn = "", max = 4, flag = 0 }; break end
    end
    return who, teach
end
T.SpecialWho = specialWho

-- 一句话：下一档去哪学（专业助手顶上那一行 / 快到上限提示共用）→ text, pinRow
function T.NextText(key, s)
    local nx = T.Next(key, s)
    if not nx then return nil end
    local tn = T.TierName(key, nx.t)
    if nx.sp then
        local who = specialWho(nx.sp)
        local what = nx.sp.kind == "book" and ns.L("买书「", "buy the book \"") .. ns.L(nx.sp.zh ~= "" and nx.sp.zh or nx.sp.en, nx.sp.en) .. ns.L("」", "\"")
            or ns.L("做任务「", "do the quest \"") .. ns.L(nx.sp.zh ~= "" and nx.sp.zh or nx.sp.en, nx.sp.en) .. ns.L("」", "\"")
        local txt = string.format(ns.L("下一档%s：%s", "Next rank %s: %s"), tn, what)
        if who then txt = txt .. ns.L("，找 ", ", see ") .. ns.L(who.name, who.en) .. "（" .. T.Where(who) .. "）" end
        return txt, who, nx
    end
    local r = nx.list[1]
    if not r then
        return string.format(ns.L("下一档%s：本阵营没有收录到能教的训练师（待实测）", "Next rank %s: no known trainer for your faction (to be checked)"), tn), nil, nx
    end
    local lvn = T.LevelNeed(key, nx.t)
    return string.format(ns.L("下一档%s去 %s 学：%s", "Next rank %s: %s, %s"), tn, ns.L(r.name, r.en), T.Where(r))
        .. (lvn and string.format(ns.L("（还要角色 %d 级，待实测）", " (level %d, unverified)"), lvn) or ""), r, nx
end

-- ---------- 「去哪学」子页 ----------
local function flagNote(r)
    local f = r.flag or 0
    local parts = {}
    if r.seen then parts[#parts + 1] = GREEN .. ns.L("你见过", "visited") .. "|r" end
    if f % 2 == 1 then parts[#parts + 1] = BLUE .. ns.L("《无限》新训练师", "new in Forever") .. "|r" end
    if math.floor(f / 2) % 2 == 1 then parts[#parts + 1] = ORANGE .. ns.L("教到哪档两份资料不一致", "rank sources disagree") .. "|r" end
    if math.floor(f / 4) % 2 == 1 and not r.seen then parts[#parts + 1] = GREY .. ns.L("坐标待核", "coords unverified") .. "|r" end
    if r.local_ then parts[#parts + 1] = GREY .. ns.L("插件本地记下", "recorded locally") .. "|r" end
    return #parts > 0 and ("  " .. table.concat(parts, " ")) or ""
end

local function sideTag(sd)
    return sd == "N" and ns.L("中立", "neutral") or sd == "A" and ns.L("联盟", "Alliance") or sd == "H" and ns.L("部落", "Horde") or ""
end

local function trainerTip(r, key, t)
    local tip = { ns.L(r.name, r.en) .. (r.en ~= r.name and ns.zh and ("  |cff999999" .. r.en .. "|r") or ""),
        T.Where(r),
        string.format(ns.L("最高教到：%s（%s）· %s", "Teaches up to: %s (%s) - %s"), T.TierName(key, r.max), T.RANGE[r.max] or "?", sideTag(r.sd)) }
    if r.d then tip[#tip + 1] = string.format(ns.L("离你约 %d 码", "~%d yd from you"), r.d) end
    local f = r.flag or 0
    if f % 2 == 1 then tip[#tip + 1] = ns.L("经典旧世没有这位：《无限》新加的训练师", "Not in Classic: a trainer added in Forever") end
    if math.floor(f / 2) % 2 == 1 then tip[#tip + 1] = ORANGE .. ns.L("攻略站和经典旧世库写的档位不一致，这里按低的算；打开一次他的训练窗口插件会记下实际的",
        "Guide site and Classic data disagree on the rank; the lower one is used. Open his trainer window once and the addon records it") .. "|r" end
    if math.floor(f / 4) % 2 == 1 then tip[#tip + 1] = GREY .. ns.L("坐标只有一份资料，可能有偏差", "Only one source for the coordinates") .. "|r" end
    if math.floor(f / 8) % 2 == 1 then tip[#tip + 1] = GREY .. ns.L("在副本里，地图上标不了", "Inside a dungeon, can't be pinned") .. "|r" end
    tip[#tip + 1] = "|cff999999" .. ns.L("点一下：地图上插旗并打开世界地图", "Click: pin it on the map and open the world map") .. "|r"
    return tip
end

-- 画一档：ui = PageProf 的 head / item / icon
local function renderTier(ui, key, t, cur, s)
    local tn = T.TierName(key, t)
    local col, mark = GREY, ""
    if t == cur then col, mark = GREEN, ns.L("  （你在这一档）", "  (you are here)")
    elseif t == cur + 1 then col, mark = GOLD, ns.L("  （下一档）", "  (next)")
    elseif t < cur then col = GREY else col = "|cffc8c8c8" end
    local c, real = T.Cost(key, t)
    local tier = ns.ProfData and ns.ProfData.profs[key] and ns.ProfData.profs[key].tiers[t]
    local need = {}
    if tier and (tier.sk or 0) > 0 then need[#need + 1] = string.format(ns.L("技能 %d", "skill %d"), tier.sk) end
    local lvn = T.LevelNeed(key, t)
    if lvn then need[#need + 1] = string.format(ns.L("角色 %d 级（待实测）", "level %d (unverified)"), lvn) end
    local sp = T.Special(key, t)
    if not sp and c and c > 0 then need[#need + 1] = ns.L("学费 ", "fee ") .. money(c) .. (real and "" or ns.L("（经典价）", " (Classic price)")) end
    ui.head(col .. tn .. "  " .. T.RANGE[t] .. "|r" .. (#need > 0 and ("  |cffaaaaaa" .. table.concat(need, " · ") .. "|r") or "") .. col .. mark .. "|r")
    if sp then
        local who, teach = specialWho(sp)
        local nm = ns.L(sp.zh ~= "" and sp.zh or sp.en, sp.en)
        local req = {}
        if (sp.sk or 0) > 0 then req[#req + 1] = string.format(ns.L("技能 %d", "skill %d"), sp.sk) end
        if (sp.lv or 0) > 0 then req[#req + 1] = string.format(ns.L("角色 %d 级", "level %d"), sp.lv) end
        if sp.kind == "book" then
            local title = BLUE .. ns.L("买书：", "Book: ") .. "|r" .. nm .. (sp.cost and sp.cost > 0 and ("  |cffaaaaaa" .. money(sp.cost) .. "|r") or "")
                .. (#req > 0 and ("  |cffaaaaaa" .. ns.L("要", "needs ") .. table.concat(req, ns.L("、", ", ")) .. "|r") or "")
            local sub = who and (ns.L("卖书：", "Sold by: ") .. ns.L(who.name, who.en) .. " · " .. T.Where(who)) or ns.L("卖书的人没收录", "Vendor not recorded")
            local tip = { title, sub, ns.L("训练师只教到中级；高级要买这本书，右键使用学会", "Trainers only teach up to Journeyman; Expert comes from this book"),
                "|cff999999" .. ns.L("点一下：地图上标出卖书的人", "Click: pin the vendor on the map") .. "|r" }
            ui.item("Interface\\Icons\\INV_Misc_Book_11", title, sub, tip, who and { pin = who } or nil)
        else
            local title = BLUE .. ns.L("任务：", "Quest: ") .. "|r" .. nm .. (#req > 0 and ("  |cffaaaaaa" .. ns.L("要", "needs ") .. table.concat(req, ns.L("、", ", ")) .. "|r") or "")
            local sub = (who and (ns.L("接任务：", "Start: ") .. ns.L(who.name, who.en) .. " · " .. T.Where(who)) or "")
                .. (teach and (ns.L("；做完找 ", "; then train with ") .. ns.L(teach.name, teach.en) .. ns.L(" 学", "")) or "")
            local tip = { title, sub }
            if teach then tip[#tip + 1] = ns.L("做完任务找 ", "After the quest, train with ") .. ns.L(teach.name, teach.en) .. " · " .. T.Where(teach) end
            tip[#tip + 1] = ns.L("任务要专业技能够了才会出现（不够时头上没有感叹号）", "The quest only shows up once your skill is high enough")
            if key == "cooking" then tip[#tip + 1] = GREY .. ns.L("主城厨师那里有引路任务，也可以直接去塔纳利斯加基森", "Capital cooks give a breadcrumb; you can also go straight to Gadgetzan") .. "|r" end
            tip[#tip + 1] = "|cff999999" .. ns.L("点一下：地图上标出接任务的人", "Click: pin the quest giver on the map") .. "|r"
            ui.item("Interface\\Icons\\INV_Misc_Note_01", title, sub, tip, who and { pin = who } or nil)
        end
        return
    end
    local list = T.For(key, t)
    if #list == 0 then
        ui.item("Interface\\Icons\\INV_Misc_QuestionMark", ORANGE .. ns.L("本阵营没有收录到能教这一档的训练师", "No known trainer for your faction") .. "|r",
            ns.L("《无限》里在哪待实测；打开训练师窗口插件会记下", "Location in Forever still to be checked; opening a trainer window records it"))
        return
    end
    -- 高级 / 大师级：能教的人少，全列；初级 / 中级：最近的几位
    local max = (t >= 3) and #list or math.min(#list, T.LIST_MAX)
    for i = 1, max do
        local r = list[i]
        local title = (r.max == t and t >= 3 and GOLD or "|cffffffff") .. ns.L(r.name, r.en) .. "|r"
            .. "  |cffaaaaaa" .. zoneName(r.ui) .. "|r" .. (r.sd == "N" and ("  " .. GREY .. ns.L("中立", "neutral") .. "|r") or "")
        local sub = T.Where(r) .. (r.d and string.format(ns.L(" · 约 %d 码", " - ~%d yd"), r.d) or "")
            .. (r.max > t and (GREY .. string.format(ns.L(" · 教到%s", " - up to %s"), T.TierName(key, r.max)) .. "|r") or "") .. flagNote(r)
        ui.item(nil, title, sub, trainerTip(r, key, t), { pin = r })
    end
    if #list > max then
        local rest = {}
        for i = max + 1, #list do rest[#rest + 1] = ns.L(list[i].name, list[i].en) .. " · " .. T.Where(list[i]) end
        local tip = { string.format(ns.L("还有 %d 位能教%s", "%d more trainers teach %s"), #list - max, T.TierName(key, t)) }
        for _, l in ipairs(rest) do tip[#tip + 1] = l end
        ui.item(nil, GREY .. string.format(ns.L("还有 %d 位能教这一档（悬停看全部）", "%d more (hover to see all)"), #list - max) .. "|r", "", tip)
    end
end

function ns.ProfTrainRender(key)
    local ui = ns._ProfUI
    if not (ui and D() and key) then return false end
    local skills = P() and P().Skills() or {}
    local s = skills[key]
    local cur = T.CurTier(s)
    local side = T.MySide()
    ui.head((P() and P().Name(key) or key) .. ns.L(" · 每一档去哪学", " - where to train each rank")
        .. (s and s.r and ("   " .. GREEN .. ns.L("你现在 ", "you: ") .. s.r .. "/" .. (s.m or "?") .. "|r") or "")
        .. "   |cffaaaaaa" .. (side and ns.L("只列", "showing ") .. sideTag(side) .. ns.L("和中立", " + neutral") or "") .. "|r")
    -- 快到上限：最上面一行显眼提示
    if s and s.r then
        local txt, r, nx = T.NextText(key, s)
        if txt and nx and nx.near then
            ui.item("Interface\\Icons\\INV_Misc_Book_11", ORANGE .. string.format(ns.L("快到上限 %d/%d：", "Almost capped %d/%d: "), s.r, s.m or 0) .. "|r" .. txt,
                ns.L("点一下：地图上插旗", "Click: pin it on the map"), { txt, ns.L("点一下：地图上插旗并打开世界地图", "Click: pin it on the map") }, r and { pin = r } or nil)
        end
    elseif not s then
        ui.item("Interface\\Icons\\INV_Misc_QuestionMark", GREY .. ns.L("你还没学这个专业（或读不到）：先找下面「初级」的训练师", "Not learned yet (or unreadable): start with an Apprentice trainer below") .. "|r", "")
    end
    for t = 1, 4 do renderTier(ui, key, t, cur, s) end
    ui.head(GREY .. ns.L("说明", "Notes") .. "|r")
    ui.item(nil, GREY .. ns.L("学高一档：采集 / 烹饪 / 急救的训练师档 Beta 实测只看技能点、不看角色等级", "Higher ranks: gathering / Cooking / First Aid trainer ranks only checked skill in the Beta") .. "|r",
        GREY .. ns.L("制造专业高级要角色 20 级、大师级 35 级：攻略站和多位玩家都这么写，游戏内还没实测", "Crafting Expert needs level 20 and Artisan 35 per guides and players; not yet verified in game") .. "|r",
        { ns.L("数据来源", "Sources"),
          ns.L("训练师和教到哪档：Warcraft Tavern《无限》专业训练师表（", "Trainers and ranks: Warcraft Tavern Forever trainer list (") .. (D().wt or "") .. ns.L("）× 经典旧世库核对", ") checked against Classic data"),
          ns.L("坐标：Wowhead《无限》> QuestieDB《无限》> 攻略站；中文名：Wowhead《无限》简中 / 官方经典译名", "Coordinates: Wowhead Forever > QuestieDB Forever > guide site"),
          ns.L("学费：标「经典价」的是经典旧世数值，《无限》还没实测", "Fees marked 'Classic price' are Classic values, not yet checked in Forever"),
          ns.L("打开任何专业训练师的窗口，插件会记下他实际教到哪一档（列表里标「你见过」）", "Opening a profession trainer records what they actually teach (marked 'visited')") })
    return true
end

-- ---------- 12-03 专业助手里「找训练师」的地方都换成具体的人（用户截图：锻造 225-300「先学 大师级 · 找训练师」没写去哪找；「所有的在哪里学，都标记上来」）----------
--   每段开头的档位行 / 训练师教的配方行 / 钓鱼档位行：副标题写「训练师名（地图 x,y）」，悬停列本阵营可选的几位，点一下插旗（PageProf 的 link.pin / link.trainPin）
--   选人：本阵营 + 中立、离你最近（同大陆优先，T.For 已排好）；读不到位置 = 主城那位；有地图坐标的优先（副本里的标不了旗）
T.PICK_MAX = 4
function T.Pick(key, t)
    local all = T.For(key, t)
    local best
    for _, r in ipairs(all) do if (r.ui or 0) > 0 then best = r; break end end
    best = best or all[1]
    local list = {}
    for i = 1, math.min(#all, T.PICK_MAX) do list[i] = all[i] end
    return best, list, #all
end

-- 「名（地图 x,y）」
function T.Short(r)
    local nm = ns.L(r.name, r.en)
    if (r.ui or 0) == 0 then
        local sub = (r.sub and r.sub ~= "") and ns.L(r.sub, (r.subEn and r.subEn ~= "") and r.subEn or r.sub) or (r.subEn or "")
        return nm .. ns.L("（副本里", " (in a dungeon") .. (sub ~= "" and (" · " .. sub) or "") .. ns.L("）", ")")
    end
    return nm .. string.format(ns.L("（%s %.0f,%.0f）", " (%s %.0f,%.0f)"), zoneName(r.ui), r.x or 0, r.y or 0)
end

-- 配方要几级 → 找教到第几档的训练师（按各专业游戏内实测各档训练师实际教到的上限划分；高档位训练师包含低档位全部配方）
--   12-25 GI-515：原来按 T.CAP {75, 150, 225, 300} 算，锻造 205 秘银罩帽 / 210 秘银重靴错指到奥格/铁炉堡高级训练师（实测只教到 190 钢质头盔），
--   裁缝 205 符文布卷 / 210 符文布腰带、制皮 205 夜色/龟壳、急救 150 丝质绷带等也有同样跨档偏差。
--   口径：每个专业前 3 档「该档训练师必教的最高配方技能」（<= cuts[i] 归第 i 档，超过则需去更高一档训练师）
T.RECIPE_CUT = {
    alchemy        = { 40, 140, 215 },
    blacksmithing  = { 50, 125, 190 },
    enchanting     = { 70, 150, 225 },
    engineering    = { 75, 150, 215 },
    leatherworking = { 45, 130, 200 },
    tailoring      = { 45, 120, 185 },
    cooking        = {  0, 200, 200 },
    firstaid       = {  0, 150, 150 },
}
T.RECIPE_CUT_DEF = { 50, 125, 200 }

function T.RecipeTier(learn, key)
    learn = tonumber(learn) or 1
    local cuts = (key and T.RECIPE_CUT[key]) or T.RECIPE_CUT_DEF
    for i = 1, 3 do if learn <= cuts[i] then return i end end
    return 4
end

-- 一档去哪学：text「名（地图 x,y）」, tip（悬停的几行）, r（插旗用）；数据里没有 = nil（调用方退回原来的「找训练师」）
function T.TierWhere(key, t)
    if not (D() and key and t and t >= 1 and t <= 4) then return nil end
    local tn = T.TierName(key, t)
    local sp = T.Special(key, t)
    if sp then
        local who, teach = specialWho(sp)
        if not who then return nil end
        local tip = { string.format(ns.L("%s（%s）", "%s (%s)"), tn, T.RANGE[t] or "?"),
            (sp.kind == "book" and ns.L("卖书：", "Sold by: ") or ns.L("接任务：", "Quest from: ")) .. ns.L(who.name, who.en) .. " · " .. T.Where(who) }
        if teach then tip[#tip + 1] = ns.L("做完任务找 ", "After the quest, train with ") .. ns.L(teach.name, teach.en) .. " · " .. T.Where(teach) end
        tip[#tip + 1] = "|cff999999" .. ns.L("点一下：地图上插旗", "Click: pin it on the map") .. "|r"
        return T.Short(who), tip, who
    end
    local best, list, n = T.Pick(key, t)
    if not best then return nil end
    local tip = { string.format(ns.L("%s（%s）去哪学", "Where to train %s (%s)"), tn, T.RANGE[t] or "?"),
        string.format(ns.L("本阵营能教的有 %d 位（最近的在前）：", "%d trainers for your faction (nearest first):"), n) }
    for _, r in ipairs(list) do
        tip[#tip + 1] = (r == best and GOLD or "|cffffffff") .. ns.L(r.name, r.en) .. "|r  |cffaaaaaa" .. T.Where(r)
            .. (r.d and string.format(ns.L(" · 约 %d 码", " - ~%d yd"), r.d) or "") .. "|r" .. flagNote(r)
    end
    if n > #list then tip[#tip + 1] = GREY .. string.format(ns.L("还有 %d 位：专业页「去哪学」看全部", "%d more: see the Trainers tab"), n - #list) .. "|r" end
    if n <= 2 then tip[#tip + 1] = ORANGE .. string.format(ns.L("本阵营只有 %d 位能教这一档", "Only %d trainer(s) for your faction teach this rank"), n) .. "|r" end
    local lvn = T.LevelNeed(key, t)
    if lvn then tip[#tip + 1] = ORANGE .. string.format(ns.L("还要角色 %d 级（攻略站和玩家都这么写，待实测）", "Also needs level %d (per guides, unverified)"), lvn) .. "|r" end
    local f = best.flag or 0
    if math.floor(f / 2) % 2 == 1 then tip[#tip + 1] = ORANGE .. ns.L("这位教到哪档两份资料不一致：打开一次他的训练窗口插件会记下实际的", "Sources disagree on his rank; open his trainer window once and the addon records it") .. "|r" end
    if math.floor(f / 4) % 2 == 1 then tip[#tip + 1] = GREY .. ns.L("这位的坐标只有一份资料，可能有偏差", "Only one source for his coordinates") .. "|r" end
    tip[#tip + 1] = "|cff999999" .. ns.L("点一下：地图上插旗（标最近的那位）", "Click: pin the nearest one on the map") .. "|r"
    return T.Short(best), tip, best
end

-- 训练师教的配方：去哪学（同上，按配方要几级找对应档的训练师）
function T.RecipeWhere(key, learn)
    local t = T.RecipeTier(learn, key)
    local txt, tip, r = T.TierWhere(key, t)
    if not txt then return nil end
    if tip then tip[#tip] = "|cff999999" .. string.format(ns.L("至少要找教到%s的训练师学这个配方 · 点一下：地图上插旗", "Requires at least a %s trainer - click: pin it"), T.TierName(key, t)) .. "|r" end
    return txt, tip, r
end
