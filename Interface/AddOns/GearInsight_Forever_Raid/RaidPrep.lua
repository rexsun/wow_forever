-- 无限「团本」页签：团员 · 开团前一天备战自检（R.Prep，12-20）
--   · 面向团员在开团前 24 小时备战：不依赖站拍卖行，输入 /gi prep（或点团本页「备战」段）随时打开
--   · 五维体检：① 随身包 / 银行 / 还缺三列库存（复用 _Supply 全职业材料 + WCL 消耗品，分 AH / 附近商人 / 职业自备）
--              ② 门任务入场道具（奥妮克希亚 龙火护符 16309）③ 全身耐久度 ④ 普通背包空格（排除箭袋/灵魂袋）⑤ 备战完成度与一键复制群报备
--   · 开团前 24 小时温和提醒（主城休息区登录，每天最多弹 1 次，可一键今日关闭或永久关）
--   · 开团前开银行取货提醒（银行里有、随身包还没带够的物资，打开银行自动列条提示取出，拿完自动消失）
--   · 可选公会静默备战同步（默认关，GIPrep 插件消息到 GUILD，绝不自动发言）
-- ⛔ 红线：不查装等评分、不自动买卖、不自动发聊天、不建 OnUpdate、不注册 CLEU
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local R = ns.Raid
if type(R) ~= "table" or R.Prep then return end
local API = R.API
local S = ns.RaidScan

local P = {}
R.Prep = P
P.PREFIX = "GIPrep"
P.SYNC_GAP = 300       -- 秒：公会备战进度同步最短间隔 5 分钟
P.REMIND_WIN = 24 * 3600
P.BANK_WIN = 24 * 3600

P.RAIDS = {
    { k = "hyjal",  cn = "海加尔峰", en = "Hyjal" },
    { k = "deeps",  cn = "深穴",     en = "Deeps" },
    { k = "onyxia", cn = "奥妮克希亚", en = "Onyxia" },
}
P.TIERS = {
    { k = 1, cn = "必备", en = "Core" },
    { k = 2, cn = "标准", en = "Std" },
    { k = 3, cn = "冲榜", en = "Parse" },
}
P.BUFS = {
    { k = 1, cn = "刚好", en = "Exact" },
    { k = 2, cn = "稳妥", en = "Safe" },
    { k = 3, cn = "屯货", en = "Stock" },
}
P.DAYS = {
    { k = 0, cn = "关闭定时", en = "Off" },
    { k = 1, cn = "周一", en = "Mon" },
    { k = 2, cn = "周二", en = "Tue" },
    { k = 3, cn = "周三", en = "Wed" },
    { k = 4, cn = "周四", en = "Thu" },
    { k = 5, cn = "周五", en = "Fri" },
    { k = 6, cn = "周六", en = "Sat" },
    { k = 7, cn = "周日", en = "Sun" },
}

-- 团本必备入场道具（DB2 实核）
P.KEY_ITEMS = {
    onyxia = { id = 16309, cn = "龙火护符", en = "Drakefire Amulet", eqSlot = 2 },
}

P.guildStatus = {}     -- [key] = { name, raid, ready, total, bankN, dur, at }
P.lastSync = 0
P.bankOpen = false
P._tmp = {}

local function clock() return (GetTime and GetTime()) or API.now() end
local function secret(v) return (ns.Secret and ns.Secret(v)) or (issecretvalue and issecretvalue(v)) or false end
local function call(f, ...) if type(f) ~= "function" then return nil end local ok, a, b, c = pcall(f, ...); if ok then return a, b, c end end

function P.DB()
    local d
    if type(ns.db) == "table" then
        if type(ns.db.raidPrep) ~= "table" then ns.db.raidPrep = {} end
        d = ns.db.raidPrep
    else
        d = P._tmp
    end
    if type(d.remind) ~= "boolean" then d.remind = true end
    if type(d.bankAlert) ~= "boolean" then d.bankAlert = true end
    if type(d.guildSync) ~= "boolean" then d.guildSync = false end
    if type(d.raid) ~= "string" or d.raid == "" then d.raid = "hyjal" end
    if type(d.tier) ~= "number" or d.tier < 1 or d.tier > 3 then d.tier = 2 end
    if type(d.buf) ~= "number" or d.buf < 1 or d.buf > 3 then d.buf = 2 end
    if type(d.sched) ~= "table" then d.sched = { day = 0, hour = 20, min = 0 } end
    return d
end

function P.RaidName(k)
    for _, r in ipairs(P.RAIDS) do if r.k == k then return L(r.cn, r.en) end end
    return tostring(k or "")
end
function P.TierName(t)
    for _, x in ipairs(P.TIERS) do if x.k == tonumber(t) then return L(x.cn, x.en) end end
    return L("标准", "Std")
end
function P.BufName(b)
    for _, x in ipairs(P.BUFS) do if x.k == tonumber(b) then return L(x.cn, x.en) end end
    return L("稳妥", "Safe")
end
function P.DayName(day)
    for _, x in ipairs(P.DAYS) do if x.k == tonumber(day) then return L(x.cn, x.en) end end
    return L("关闭定时", "Off")
end

local function raidFromTitle(title)
    local raw = tostring(title or "")
    local low = raw:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)
    if raw:find("奥妮克希亚", 1, true) or raw:find("黑龙", 1, true) or low:find("onyxia", 1, true) then return "onyxia" end
    if raw:find("深穴", 1, true) or low:find("deeps", 1, true) then return "deeps" end
    if raw:find("海加尔", 1, true) or low:find("hyjal", 1, true) then return "hyjal" end
    return nil
end

local function todayKey()
    if date then
        local ok, s = pcall(date, "%Y-%m-%d", API.now())
        if ok and type(s) == "string" then return s end
    end
    return tostring(math.floor((API.now() or 0) / 86400))
end

-- 计算下一次即将开打的团本：{ raid, title, start, left, src } 或 nil
-- 优先读取排团名单（GIRP2 / GuildInsight 同步包）开打时间，其次读取团员自设的每周定时闹钟
function P.NextRaid()
    local now = API.now()
    local J = ns.RaidScanRoster
    local list = J and select(2, pcall(J.Current)) or nil
    if type(list) == "table" and tonumber(list.start) then
        local st = tonumber(list.start)
        local left = st - now
        if left > -1800 and left <= 48 * 3600 then
            return {
                raid = raidFromTitle(list.title) or P.DB().raid,
                title = (list.title and list.title ~= "") and list.title or P.RaidName(P.DB().raid),
                start = st,
                left = math.max(0, left),
                src = "roster",
            }
        end
    end
    local sc = P.DB().sched
    local targetDay = tonumber(sc and sc.day) or 0
    if targetDay >= 1 and targetDay <= 7 and date then
        local ok, tb = pcall(date, "*t", now)
        if ok and type(tb) == "table" then
            -- Lua wday: 1=周日, 2=周一..7=周六 → 转为 1=周一..7=周日
            local curDay = tb.wday == 1 and 7 or (tb.wday - 1)
            local h, m = tonumber(sc.hour) or 20, tonumber(sc.min) or 0
            local diffDays = (targetDay - curDay) % 7
            local curSec = (tb.hour or 0) * 3600 + (tb.min or 0) * 60 + (tb.sec or 0)
            local tgtSec = h * 3600 + m * 60
            local left = diffDays * 86400 + (tgtSec - curSec)
            if left < -1800 then left = left + 7 * 86400 end
            left = math.max(0, left)
            return {
                raid = P.DB().raid,
                title = string.format("%s %02d:%02d %s", P.DayName(targetDay), h, m, P.RaidName(P.DB().raid)),
                start = now + left,
                left = left,
                src = "sched",
            }
        end
    end
    return nil
end

function P.SetSchedule(day, hour, min)
    local d = P.DB()
    d.sched = { day = tonumber(day) or 0, hour = tonumber(hour) or 20, min = tonumber(min) or 0 }
    return d.sched
end

-- ---------- 物品计数：严格拆分 随身包（含弹药栏） vs 银行 ----------
function P.BagCount(id)
    id = tonumber(id)
    if not id then return 0 end
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = 0
    if f then
        local v = call(f, id, false, false)
        if not secret(v) then n = tonumber(v) or 0 end
    end
    if GetInventoryItemID and GetInventoryItemCount then
        local eq = call(GetInventoryItemID, "player", 0)
        if not secret(eq) and tonumber(eq) == id then
            local c = call(GetInventoryItemCount, "player", 0)
            c = (not secret(c)) and tonumber(c) or 0
            if c > n then n = c end
        end
    end
    return n
end

function P.TotalCount(id)
    id = tonumber(id)
    if not id then return 0 end
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = 0
    if f then
        local v = call(f, id, true, false)
        if not secret(v) then n = tonumber(v) or 0 end
    end
    local bag = P.BagCount(id)
    return math.max(n, bag)
end

local function ensureSupply()
    if ns.Supply and ns.Supply.Rows then return ns.Supply end
    if API.inCombat() then return nil end
    local loader = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if loader then pcall(loader, "GearInsight_Forever_Supply") end
    return (ns.Supply and ns.Supply.Rows) and ns.Supply or nil
end

function P.ItemName(id)
    local SP = ns.Supply
    if SP and SP.Name then
        local ok, n = pcall(SP.Name, id)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    if R.BagChk and R.BagChk.ItemName then return R.BagChk.ItemName(id) end
    return "#" .. tostring(id)
end

-- ---------- 五维体检单项 ----------
-- ② 门任务 / 必备入场道具
function P.CheckKeyItem(raid)
    local def = P.KEY_ITEMS[raid]
    if not def then return nil end
    local eq = GetInventoryItemID and call(GetInventoryItemID, "player", def.eqSlot)
    local equipped = (not secret(eq)) and tonumber(eq) == def.id
    local bag = P.BagCount(def.id)
    local tot = P.TotalCount(def.id)
    local bank = math.max(0, tot - bag)
    local st = (equipped or bag > 0) and "ok" or (bank > 0 and "bank" or "miss")
    return { id = def.id, name = L(def.cn, def.en), st = st, bag = bag + (equipped and 1 or 0), bank = bank }
end

-- ③ 全身装备耐久度（只查 1..18 号装备栏，最低单件百分比）
function P.CheckDurability()
    if not GetInventoryItemDurability then return { minPct = 100, avgPct = 100, st = "ok", items = 0 } end
    local minP, sumC, sumM, cnt = 100, 0, 0, 0
    for slot = 1, 18 do
        local cur, mx = call(GetInventoryItemDurability, slot)
        if not secret(cur) and not secret(mx) and tonumber(mx) and tonumber(mx) > 0 then
            cur, mx = tonumber(cur) or 0, tonumber(mx)
            local pct = math.floor(cur / mx * 100 + 0.5)
            if pct < minP then minP = pct end
            sumC, sumM, cnt = sumC + cur, sumM + mx, cnt + 1
        end
    end
    local avgP = sumM > 0 and math.floor(sumC / sumM * 100 + 0.5) or 100
    local st = minP < 50 and "miss" or (minP < 90 and "warn" or "ok")
    return { minPct = minP, avgPct = avgP, st = st, items = cnt }
end

-- ④ 普通背包剩余空格（自动跳过箭袋 / 弹药袋 / 灵魂袋等 bagType ~= 0 的专用包）
function P.CheckFreeSlots()
    local free, total = 0, 0
    local getFree = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    local getSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    if not getFree then return { free = 16, total = 64, st = "ok" } end
    for b = 0, 4 do
        local n, btype = call(getFree, b)
        if not secret(n) and not secret(btype) and (tonumber(btype) or 0) == 0 then
            free = free + (tonumber(n) or 0)
            if getSlots then
                local tot = call(getSlots, b)
                if not secret(tot) then total = total + (tonumber(tot) or 0) end
            end
        end
    end
    local st = free < 4 and "miss" or (free < 8 and "warn" or "ok")
    return { free = free, total = total, st = st }
end

-- ---------- 综合五维备战评估（纯计算，测试可直接调）----------
function P.Evaluate(raid, tier, buf)
    local d = P.DB()
    raid = raid or d.raid or "hyjal"
    tier = tonumber(tier) or d.tier or 2
    buf = tonumber(buf) or d.buf or 2
    local _, cls = call(UnitClass, "player")
    cls = (type(cls) == "string" and not secret(cls)) and cls or "WARRIOR"
    local SP = ensureSupply()
    local specCode, specCN = "", ""
    local items, ahCost, vendorCost, noPrice = {}, 0, 0, 0
    local readyCnt, bagOkCnt, bankOnlyCnt, missCnt = 0, 0, 0, 0
    local bankPickup = {}

    if SP then
        specCode = (SP.Spec and SP.Spec(cls)) or (SP.AutoSpec and SP.AutoSpec(cls)) or ""
        specCN = (specCode ~= "" and SP.SpecName and SP.SpecName(specCode)) or ""
        local okR, rows = pcall(SP.Rows, cls, specCode, raid, tier, P.TotalCount, SP.Price, buf, true)
        if okR and type(rows) == "table" then
            for _, r in ipairs(rows) do
                local bag = P.BagCount(r.id)
                if type(r.alt) == "table" then
                    for _, aid in ipairs(r.alt) do bag = bag + P.BagCount(aid) end
                end
                local tot = math.max(tonumber(r.have) or 0, bag)
                local bank = math.max(0, tot - bag)
                local need = math.max(1, tonumber(r.per) or 1)
                local miss = math.max(0, need - tot)
                local take = (bag < need and bank > 0) and math.min(need - bag, bank) or 0
                local st
                if bag >= need then
                    st = "ok"; readyCnt = readyCnt + 1; bagOkCnt = bagOkCnt + 1
                elseif tot >= need then
                    st = "bank"; readyCnt = readyCnt + 1; bankOnlyCnt = bankOnlyCnt + 1
                else
                    st = "miss"; missCnt = missCnt + 1
                end
                local bw = r.buyWhere or (r.noAH and "self" or "ah")
                local unitP = (bw == "vendor") and r.vPrice or r.price
                local cost = (miss > 0 and unitP and unitP > 0) and (miss * unitP) or nil
                if miss > 0 then
                    if bw == "vendor" and cost then vendorCost = vendorCost + cost
                    elseif bw == "ah" then
                        if cost then ahCost = ahCost + cost else noPrice = noPrice + 1 end
                    end
                end
                local entry = {
                    id = r.id, name = P.ItemName(r.id), kind = r.kind, buyWhere = bw,
                    vKind = r.vKind, vPrice = r.vPrice, price = r.price, pct = r.pct,
                    need = need, bag = bag, bank = bank, total = tot, miss = miss, take = take,
                    st = st, cost = cost, noteCN = r.noteCN, noteEN = r.noteEN, classMat = r.classMat,
                }
                items[#items + 1] = entry
                if take > 0 then
                    bankPickup[#bankPickup + 1] = { id = r.id, name = entry.name, take = take, bag = bag, bank = bank, need = need }
                end
            end
        end
    elseif R.BagChk then
        local mine = R.BagChk.BuildMine(raid, tier)
        for _, m in ipairs(mine.miss or {}) do
            local tot = P.TotalCount(m.id)
            local bag = m.have or 0
            local bank = math.max(0, tot - bag)
            local miss = math.max(0, (m.need or 1) - tot)
            local take = (bag < m.need and bank > 0) and math.min(m.need - bag, bank) or 0
            local st = tot >= m.need and "bank" or "miss"
            if st == "bank" then readyCnt = readyCnt + 1; bankOnlyCnt = bankOnlyCnt + 1 else missCnt = missCnt + 1 end
            local entry = { id = m.id, name = P.ItemName(m.id), buyWhere = "ah", need = m.need, bag = bag, bank = bank, total = tot, miss = miss, take = take, st = st }
            items[#items + 1] = entry
            if take > 0 then bankPickup[#bankPickup + 1] = { id = m.id, name = entry.name, take = take, bag = bag, bank = bank, need = m.need } end
        end
        for _, h in ipairs(mine.have or {}) do
            local seen = false
            for _, x in ipairs(items) do if x.id == h.id then seen = true; break end end
            if not seen then
                readyCnt = readyCnt + 1; bagOkCnt = bagOkCnt + 1
                items[#items + 1] = { id = h.id, name = P.ItemName(h.id), buyWhere = "ah", need = h.have, bag = h.have, bank = 0, total = h.have, miss = 0, take = 0, st = "ok" }
            end
        end
    end

    local keyItem = P.CheckKeyItem(raid)
    if keyItem and keyItem.st == "bank" then
        bankPickup[#bankPickup + 1] = { id = keyItem.id, name = keyItem.name, take = 1, bag = 0, bank = keyItem.bank, need = 1, isKey = true }
    end
    local dur = P.CheckDurability()
    local slots = P.CheckFreeSlots()
    local money = (GetMoney and not secret(call(GetMoney)) and tonumber(call(GetMoney))) or 0
    local totalCost = ahCost + vendorCost
    local goldShort = totalCost > money
    local totalItems = #items
    local pct = totalItems > 0 and math.floor(readyCnt / totalItems * 100 + 0.5) or 100

    local ev = {
        raid = raid, tier = tier, buf = buf, cls = cls, spec = specCode, specCN = specCN,
        items = items, totalItems = totalItems, readyCnt = readyCnt, bagOkCnt = bagOkCnt,
        bankOnlyCnt = bankOnlyCnt, missCnt = missCnt, pct = pct,
        bankPickup = bankPickup,
        ahCost = ahCost, vendorCost = vendorCost, totalCost = totalCost, noPrice = noPrice,
        money = money, goldShort = goldShort,
        keyItem = keyItem, dur = dur, slots = slots,
        nextRaid = P.NextRaid(),
    }
    P.last = ev
    return ev
end

function P.MoneyText(c)
    c = math.floor(tonumber(c) or 0)
    local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
    if g > 0 and s > 0 then return string.format(L("%d金%d银", "%dg%ds"), g, s) end
    if g > 0 then return string.format(L("%d金", "%dg"), g) end
    return string.format(L("%d银", "%ds"), s)
end

-- 生成不含插件名的简洁群报备文本（供微信 / QQ / 公会群手动复制粘贴）
function P.CopyText(ev)
    ev = ev or P.Evaluate()
    local who = (ev.specCN ~= "" and (ev.specCN .. S.ClsName(ev.cls)) or S.ClsName(ev.cls))
    local missNames = {}
    for _, it in ipairs(ev.items) do
        if it.st == "miss" then
            missNames[#missNames + 1] = it.name .. "×" .. it.miss
        end
    end
    local keyNote = ""
    if ev.keyItem then
        if ev.keyItem.st == "miss" then keyNote = L("，缺", ", missing ") .. ev.keyItem.name
        elseif ev.keyItem.st == "bank" then keyNote = "，" .. ev.keyItem.name .. L("在银行", " in bank") end
    end
    if #missNames == 0 then
        local bk = ev.bankOnlyCnt > 0 and string.format(L("（随身%d/银行待取%d）", " (bag %d/bank %d)"), ev.bagOkCnt, ev.bankOnlyCnt) or ""
        return string.format(L("【%s备战】%s · 物资 %d/%d 全齐%s，耐久 %d%%，空格 %d%s，随时可开！",
            "[%s Prep] %s · Supplies %d/%d ready%s, dur %d%%, %d free slots%s!"),
            P.RaidName(ev.raid), who, ev.readyCnt, ev.totalItems, bk, ev.dur.minPct, ev.slots.free, keyNote)
    end
    local show = {}
    for i = 1, math.min(5, #missNames) do show[i] = missNames[i] end
    local more = #missNames > 5 and string.format(L("等%d项", "+%d"), #missNames) or ""
    return string.format(L("【%s备战】%s · 物资 %d/%d（还缺：%s%s），耐久 %d%%，空格 %d%s",
        "[%s Prep] %s · Supplies %d/%d (need: %s%s), dur %d%%, %d free slots%s"),
        P.RaidName(ev.raid), who, ev.readyCnt, ev.totalItems, table.concat(show, "、"), more, ev.dur.minPct, ev.slots.free, keyNote)
end

-- ---------- 24 小时前温和提醒判定（每天最多 1 次，主城休息区）----------
function P.DismissToday()
    P.DB().dismissDay = todayKey()
    if P.UI and P.UI.HideBanner then pcall(P.UI.HideBanner) end
end

function P.ShouldRemind(ignoreRest)
    local d = P.DB()
    if not d.remind then return false, "off" end
    if d.dismissDay == todayKey() then return false, "dismissed" end
    if API.inCombat() then return false, "combat" end
    if not ignoreRest and IsResting and not select(2, pcall(IsResting)) then return false, "notrest" end
    local nr = P.NextRaid()
    if not nr or nr.left > P.REMIND_WIN then return false, "far" end
    local ev = P.Evaluate(nr.raid, d.tier, d.buf)
    local needAttention = ev.missCnt > 0 or #ev.bankPickup > 0 or (ev.keyItem and ev.keyItem.st ~= "ok") or ev.dur.st ~= "ok"
    if not needAttention then return false, "ready", ev end
    return true, nr, ev
end

-- ---------- 公会静默备战进度同步（可选，默认关，不发聊天）----------
function P.SyncGuild(ev, force)
    if not P.DB().guildSync then return false, "off" end
    if API.inCombat() then return false, "combat" end
    if IsInGuild and not select(2, pcall(IsInGuild)) then return false, "noguild" end
    local now = clock()
    if not force and P.lastSync > 0 and now - P.lastSync < P.SYNC_GAP then return false, "cd" end
    ev = ev or P.last or P.Evaluate()
    local msg = string.format("P|%s|%d/%d|%d|%d", ev.raid, ev.readyCnt, ev.totalItems, #ev.bankPickup, ev.dur.minPct)
    local ci = C_ChatInfo
    local f = (ci and ci.SendAddonMessage) or SendAddonMessage
    if not f then return false, "nosend" end
    P.lastSync = now
    return (pcall(f, P.PREFIX, msg, "GUILD")), msg
end

function P.OnAddon(prefix, msg, chan, sender)
    if prefix ~= P.PREFIX or type(msg) ~= "string" or type(sender) ~= "string" then return false end
    if secret(msg) or secret(sender) then return false end
    local raid, okC, totC, bkN, durP = msg:match("^P|([a-z]+)|(%d+)/(%d+)|(%d+)|(%d+)$")
    if not raid then return false end
    local name = R.Short(sender)
    local key = S.Key(name)
    P.guildStatus[key] = {
        key = key, name = name, raid = raid,
        ready = tonumber(okC) or 0, total = tonumber(totC) or 0,
        bankN = tonumber(bkN) or 0, dur = tonumber(durP) or 100,
        at = API.now(),
    }
    return true
end

function P.GuildReadyCount(raid)
    local n, ready = 0, 0
    local now = API.now()
    for _, x in pairs(P.guildStatus) do
        if now - (x.at or 0) <= 36 * 3600 and (not raid or x.raid == raid) then
            n = n + 1
            if x.total > 0 and x.ready >= x.total then ready = ready + 1 end
        end
    end
    return ready, n
end

-- ---------- 事件初始化（不建 OnUpdate）----------
function P.Init()
    if P.inited then return end
    P.inited = true
    local ci = C_ChatInfo
    if ci and ci.RegisterAddonMessagePrefix then pcall(ci.RegisterAddonMessagePrefix, P.PREFIX)
    elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, P.PREFIX) end
    local fr = CreateFrame("Frame")
    P.frame = fr
    API.regEvents(fr, { "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED", "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD" })
    local bankQueued = false
    local function scheduleBankStrip()
        if not (C_Timer and C_Timer.After) then
            if P.bankOpen and P.DB().bankAlert and P.UI and P.UI.RefreshBankStrip then pcall(P.UI.RefreshBankStrip) end
            return
        end
        if bankQueued then return end
        bankQueued = true
        C_Timer.After(0.1, function()
            bankQueued = false
            if P.bankOpen and P.DB().bankAlert and P.UI and P.UI.RefreshBankStrip then pcall(P.UI.RefreshBankStrip) end
        end)
    end
    fr:SetScript("OnEvent", function(_, e, a1, a2, a3, a4)
        if e == "CHAT_MSG_ADDON" then
            pcall(P.OnAddon, a1, a2, a3, a4)
        elseif e == "BANKFRAME_OPENED" then
            P.bankOpen = true
            scheduleBankStrip()
        elseif e == "BANKFRAME_CLOSED" then
            P.bankOpen = false
            if P.UI and P.UI.HideBankStrip then pcall(P.UI.HideBankStrip) end
        elseif e == "BAG_UPDATE_DELAYED" then
            if P.bankOpen and P.DB().bankAlert then scheduleBankStrip() end
            if P.UI and P.UI.IsShown and P.UI.IsShown() then pcall(P.UI.Refresh) end
        elseif e == "PLAYER_ENTERING_WORLD" then
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    local okR, nr, ev = P.ShouldRemind(false)
                    if okR and P.UI and P.UI.ShowBanner then pcall(P.UI.ShowBanner, nr, ev) end
                end)
            end
        end
    end)
end

pcall(P.Init)
