-- 组队 · 队伍装备需求（BIS 撞装）信标（11-14 用户「在现有组队工具基础上设计一套 BIS 装备和现有装备需求统计冲突功能，
--   就是可以通信看到对方是否和自己的 BIS 部位有冲突，是什么，百分比等」→ 设计稿 docs/forever-bis-conflict-design.md，
--   11-14 用户「都按推荐的来，开工做」：5 条拍板全取推荐值 —— ①提升算冲突（0.5 分，软撞）②BIS 按当前等级 ③份额默认平分 + 「BIS 优先」开关
--   ④招人列表显示撞装（只给信息）⑤「发到队伍」手动一句汇总）
--
-- 本文件在登录就加载的 GearInsight_Forever_Group（信标）：算自己的需求清单、收发 GIFBIS1、存队友快照、算撞装。
--   界面（组队 → 「队伍装备」子页签）在按需加载的 GearInsight_Forever_GroupUI/PartyGear.lua。
--   ⛔ 不在队伍里什么都不算、什么都不发（PlanLoad 也不调）；只有打开页面 / 鼠标指物品时才按需算自己的
--   ⛔ 不往任何聊天里自动说话（网易 DD 整改口径）：全走静默插件消息；只有玩家点「发到队伍」才发一句（BS.PostSummary）
--
-- 协议（前缀 GIFBIS1，单独注册，不动冻结的 GIFQM1；键值式，不认识的字段忽略）：
--   B|v=1|id=<本次登录编号>|g=<序号>|c=<职业>|s=<专精键>|l=<等级>|dv=<插件版本>|d=<副本序号>|o=<1公开/0不公开>|n=<17 槽>|u=<提升件>
--     n：17 槽固定顺序（BS.SLOTS），每槽一个 base36 物品 ID，「.」分隔；已拿到的前面加「*」；这槽没有 BIS 留空
--     u：本副本里对我是提升的件（base36，「.」分隔，最多 10 件）；整条超 250 字节就从 u 尾部截
--   R|id=<本次登录编号>|d=<副本序号>     请求：收到的人 1–4 秒内回一条 B（同一人 15 秒最多回一次）
-- 渠道（设计稿 P0 探针并进代码里自己判）：队里先发 PARTY（团队 RAID）；返回失败 → 记 partyOk=false，之后改为逐个 WHISPER（≤4 人）。
--   另外每 30 秒给「在队里但还没收到过快照」的队友密一个 R（插件密语不进聊天框，对方没装插件什么也看不到）——
--   PARTY 发送返回成功但实际收不到时也能补上。/gi pg probe 打印渠道情况
-- 11-28 1.6.2 解除 HOLD（用户「都加进去」），搬进按需子插件 GearInsight_Forever_BisShare（进队 / 点「队伍装备」才加载，见 _Group/BuffCheckHook.lua）
local _, ns = ...; ns = _G.GearInsightForever or ns
local QM = ns.QM

local BS = {}
ns.BisShare = BS
local PREFIX = "GIFBIS1"
BS.PREFIX = PREFIX
BS.SLOTS = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
    "finger1", "finger2", "trinket1", "trinket2", "main", "off", "ranged" }
local SLOTS = BS.SLOTS
BS.SLOT_NAME = { head = { "头部", "Head" }, neck = { "颈部", "Neck" }, shoulder = { "肩部", "Shoulder" }, back = { "背部", "Back" },
    chest = { "胸部", "Chest" }, wrist = { "手腕", "Wrist" }, hands = { "手", "Hands" }, waist = { "腰部", "Waist" }, legs = { "腿部", "Legs" },
    feet = { "脚", "Feet" }, finger1 = { "手指", "Finger" }, finger2 = { "手指", "Finger" }, trinket1 = { "饰品", "Trinket" },
    trinket2 = { "饰品", "Trinket" }, main = { "主手", "Main hand" }, off = { "副手", "Off hand" }, ranged = { "远程", "Ranged" } }
-- 掉落表 / 职业装备表里的中文部位 → 和身上哪几格比（提升判断用）
local CN_SLOT = { ["头部"] = { "head" }, ["颈部"] = { "neck" }, ["肩部"] = { "shoulder" }, ["背部"] = { "back" }, ["胸部"] = { "chest" },
    ["手腕"] = { "wrist" }, ["手"] = { "hands" }, ["腰部"] = { "waist" }, ["腿部"] = { "legs" }, ["脚"] = { "feet" },
    ["手指"] = { "finger1", "finger2" }, ["饰品"] = { "trinket1", "trinket2" }, ["武器"] = { "main" }, ["副手"] = { "off" }, ["远程"] = { "ranged" } }
BS.CN_SLOT = CN_SLOT
local INV = { head = "HeadSlot", neck = "NeckSlot", shoulder = "ShoulderSlot", back = "BackSlot", chest = "ChestSlot", wrist = "WristSlot",
    hands = "HandsSlot", waist = "WaistSlot", legs = "LegsSlot", feet = "FeetSlot", finger1 = "Finger0Slot", finger2 = "Finger1Slot",
    trinket1 = "Trinket0Slot", trinket2 = "Trinket1Slot", main = "MainHandSlot", off = "SecondaryHandSlot", ranged = "RangedSlot" }

BS.W_BIS, BS.W_UP = 1, 0.5      -- 拍板 ①：BIS 1 分、提升 0.5 分
BS.MAX_UP = 10                  -- u 最多带几件
BS.SEND_GAP = 1.0               -- 秒：本前缀两条消息最短间隔
BS.DEBOUNCE, BS.MIN_GAP = 3, 10 -- 变了 3 秒后发、距上次 ≥ 10 秒
BS.REPLY_GAP = 15               -- 同一人 15 秒最多回一次 R
BS.ASK_GAP = 30                 -- 秒：给没快照的队友补密 R 的轮询间隔（同一人 60 秒最多一次）
BS.EXPIRE = 150                 -- 秒：离队 / 这么久没更新 → 标「过期」
BS.MAX_PEEK = 20                -- 招人 / 求组看过的人最多存几个

local L = function(cn, en) return ns.L(cn, en) end
local function now() return (GetTime and GetTime()) or 0 end
local function short(n) return (type(n) == "string" and (n:match("^([^%-]+)") or n)) or "" end
BS.Short = short

-- ---------- 设置 ----------
function BS.DB()
    ns.db.bis = ns.db.bis or {}
    local b = ns.db.bis
    if b.share == nil then b.share = true end   -- 公开我的需求（默认开）
    if b.tip == nil then b.tip = true end       -- 鼠标提示显示队伍需求
    if b.roll == nil then b.roll = true end     -- 拾取 / 掷骰小标
    if b.recruit == nil then b.recruit = true end   -- 招人列表撞装（拍板 ④：显示）
    b.upPct = tonumber(b.upPct) or 5            -- 提升阈值：5 / 10；0 = 只算 BIS
    b.skip = b.skip or {}                       -- 手动「不需要」的物品 ID
    return b
end
function BS.Set(k, v) BS.DB()[k] = v; BS.Dirty("set") end
function BS.Skipped(id) return id and BS.DB().skip[id] and true or false end
function BS.ToggleSkip(id)
    if not id then return end
    local s = BS.DB().skip
    s[id] = (not s[id]) or nil
    BS.mineAt = nil
    BS.Dirty("skip")
end

-- ---------- 编码 ----------
local DIG = "0123456789abcdefghijklmnopqrstuvwxyz"
function BS.B36(n)
    n = math.floor(tonumber(n) or 0)
    if n <= 0 then return "0" end
    local t = {}
    while n > 0 do
        local r = n % 36
        t[#t + 1] = DIG:sub(r + 1, r + 1)
        n = math.floor(n / 36)
    end
    return string.reverse(table.concat(t))
end
function BS.UnB36(s) return (type(s) == "string" and s ~= "") and tonumber(s, 36) or nil end

-- 键值式（和位面 LY.Encode / Decode 同一种写法，抄一份免得依赖 Layer.lua 的加载顺序）
function BS.Encode(kind, t)
    local parts, keys = { kind }, {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = t[k]
        if v ~= nil and v ~= "" then parts[#parts + 1] = k .. "=" .. tostring(v) end
    end
    return table.concat(parts, "|")
end
function BS.Decode(msg)
    if type(msg) ~= "string" then return nil end
    local kind = msg:match("^(%a)|") or msg:match("^(%a)$")
    if not kind then return nil end
    local t = { kind = kind }
    for k, v in msg:gmatch("|(%w+)=([^|]*)") do t[k] = v end
    return t
end

-- 一份需求快照（自己算的 / 队友发来的同一个样子）：
--   { cls, spec, lv, dv, d, o, bis = { [槽序号] = { id, got } }, up = { id, … } }
function BS.PackB(e, id, g)
    local n = {}
    for i = 1, #SLOTS do
        local v = e.bis and e.bis[i]
        n[i] = v and ((v.got and "*" or "") .. BS.B36(v.id)) or ""
    end
    local t = { v = 1, id = id, g = g, c = e.cls, s = e.spec, l = e.lv, dv = e.dv, d = e.d or 0, o = (e.o == false) and 0 or 1,
        n = (e.o == false) and "" or table.concat(n, ".") }
    local ups = {}
    if e.o ~= false then for i, u in ipairs(e.up or {}) do if i <= BS.MAX_UP then ups[#ups + 1] = BS.B36(u) end end end
    t.u = table.concat(ups, ".")
    local msg = BS.Encode("B", t)
    while #msg > 250 and #ups > 0 do   -- 超了：提升是次要的，从尾部截
        ups[#ups] = nil
        t.u = table.concat(ups, ".")
        msg = BS.Encode("B", t)
    end
    return msg
end
function BS.UnpackB(t)
    if type(t) ~= "table" or t.kind ~= "B" then return nil end
    local e = { cls = t.c, spec = (t.s ~= "" and t.s) or nil, lv = tonumber(t.l), dv = t.dv, d = tonumber(t.d) or 0,
        o = t.o ~= "0", bis = {}, up = {}, id = t.id, g = tonumber(t.g) or 0 }
    if e.o and t.n and t.n ~= "" then
        local i = 0
        for part in (t.n .. "."):gmatch("([^.]*)%.") do
            i = i + 1
            if i > #SLOTS then break end
            local got = part:sub(1, 1) == "*"
            local num = BS.UnB36(got and part:sub(2) or part)
            if num then e.bis[i] = { id = num, got = got } end
        end
    end
    if e.o and t.u and t.u ~= "" then
        for part in t.u:gmatch("[^.]+") do
            local num = BS.UnB36(part)
            if num and #e.up < BS.MAX_UP then e.up[#e.up + 1] = num end
        end
    end
    return e
end

-- ---------- 物品在哪掉（常驻索引 ns.LootIdx，不加载子插件）----------
local function X() return ns.LootIdx or { d = {}, it = {} } end
-- 物品 → 副本序号, 首领序号（野外稀有 / 不在表里 → nil）
function BS.Where(id)
    local c = id and X().it[id]
    if not c or c < 0 then return nil end
    return math.floor(c / 1000), c % 1000
end
function BS.DungeonName(d)
    local x = d and X().d[d]
    return x and L(x[1], x[2] or x[1]) or nil
end
function BS.BossName(d, b)
    local x = d and X().d[d]
    local bb = x and x[3] and x[3][b]
    return bb and L(bb[1], bb[2] or bb[1]) or nil
end
local function sameName(a, x)
    if type(a) ~= "string" or a == "" or not x then return false end
    return a == x[1] or a:lower() == (x[2] or ""):lower()
end
-- 现在所在的副本序号（不在副本 / 不在掉落表里 → 0）
function BS.InstanceD()
    if not (IsInInstance and IsInInstance()) then return 0 end
    local name = GetInstanceInfo and GetInstanceInfo()
    if ns.Secret(name) then return 0 end
    for i, x in ipairs(X().d) do if sameName(name, x) then return i end end
    return 0
end
-- 页面看哪本：手选的（招人页选的副本 / 页面里切的）> 所在副本；0 = 全部
function BS.FocusD()
    if BS.scopeAll then return 0 end
    if (BS.pickD or 0) > 0 then return BS.pickD end
    return BS.InstanceD()
end

-- 掉率（百分数，经典理论值；没有 → nil）：完整掉落表在按需加载的 GearInsight_Forever_Plan，加载过才查得到
local pCache = {}
function BS.DropPct(id)
    if pCache[id] ~= nil then return pCache[id] or nil end
    local d = BS.Where(id)
    local loot = ns.Data and rawget(ns.Data, "loot")
    if not (d and loot and loot.dungeons) then return nil end
    local x = X().d[d]
    local found = false
    for _, dg in ipairs(loot.dungeons) do
        if x and dg.n == x[1] then
            for _, b in ipairs(dg.bosses or {}) do
                for _, it in ipairs(b.items or {}) do
                    if it.id == id and tonumber(it.p) then found = tonumber(it.p); break end
                end
                if found then break end
            end
            break
        end
    end
    pCache[id] = found
    return found or nil
end

function BS.ItemName(id)
    local nm, link, q
    if ns.ItemInfo then nm, link, q = ns.ItemInfo(id) end
    if ns.Secret(nm) then nm = nil end
    if not nm then nm = ns.LootIdx and ns.LootIdx.zh and ns.LootIdx.zh[id] end
    -- 11-28 截图「BIS #226885」：无限新物品客户端常没缓存、也不在掉落索引 → 退 BiS 数据中文名（_Plan 的 BisData，BC.Compute 已加载；ns.BisCuratedName 链：数据名 → 客户端 → 装备池 → 英文）
    if not nm and ns.BisCuratedName then
        local c = ns.BisCuratedName({ id = id })
        if c and c:sub(1, 1) ~= "#" then nm = c end
        local inf = ns.BisItemInfo and ns.BisItemInfo(id)
        if not q and inf and inf.n ~= "" then q = tonumber(inf.q:sub(2)) end
    end
    return nm or ("#" .. tostring(id)), link, q
end

-- ---------- 自己的需求清单 ----------
local function equippedId(key)
    local inv = INV[key]
    if not (inv and GetInventorySlotInfo) then return nil end
    local ok, sid = pcall(GetInventorySlotInfo, inv)
    if not ok or not sid then return nil end
    local v = GetInventoryItemID and GetInventoryItemID("player", sid)
    if ns.Secret(v) then return nil end
    return tonumber(v)
end
local function reqLv(it) return (it.req and it.req > 0) and it.req or (it.min or 0) end

-- 本副本里对我是提升的件：职业装备表里这本掉的、等级够、不是 BIS 缺、SG.Score 比身上同槽高 ≥ 阈值
function BS.Upgrades(cls, spec, lv, d, bisSet)
    local out = {}
    local pct = BS.DB().upPct
    local SG = ns.SpecGear
    if pct <= 0 or (d or 0) <= 0 or not (SG and spec and ns.Data and ns.Data.gear) then return out end
    local seen, cand = {}, {}
    for _, it in ipairs(ns.Data.gear[cls] or {}) do
        local id = it.id
        if id and not seen[id] and not bisSet[id] and not BS.Skipped(id) and reqLv(it) <= lv and BS.Where(id) == d then
            seen[id] = true
            local keys = CN_SLOT[it.slot]
            local sNew = keys and SG.Score(id, it.slot, cls, spec, lv)
            if sNew and sNew > 0 then
                local sOld
                for _, k in ipairs(keys) do
                    local e = equippedId(k)
                    local s = e and (SG.Score(e, it.slot, cls, spec, lv) or 0) or 0
                    if e == id then s = math.huge end   -- 身上就是这件
                    if sOld == nil or s < sOld then sOld = s end
                end
                sOld = sOld or 0
                if sNew > sOld * (1 + pct / 100) + 1e-6 then cand[#cand + 1] = { id = id, gain = sNew - sOld } end
            end
        end
    end
    table.sort(cand, function(a, b) if math.abs(a.gain - b.gain) > 1e-6 then return a.gain > b.gain end return a.id < b.id end)
    for i, c in ipairs(cand) do if i <= BS.MAX_UP then out[#out + 1] = c.id end end
    return out
end

-- 算自己的快照（拍板 ②：BIS 按当前等级 = 和升级规划 / 装备角标同一套，BC.Compute）。结果缓存到下次 Dirty
function BS.Mine(force)
    if BS.mine and not force and BS.mineAt then return BS.mine end
    local BC = ns.BisCorner
    local cls = ns.MyClass and ns.MyClass()
    local lv = (UnitLevel and UnitLevel("player")) or 1
    local e = { cls = cls, lv = lv, dv = ns.AddonVersion and ns.AddonVersion() or "", d = BS.FocusD(), o = BS.DB().share, bis = {}, up = {} }
    if BC and BC.Compute and cls then
        local ok, out, spec = pcall(BC.Compute)
        if ok and type(out) == "table" then
            e.spec = spec
            local bisSet = {}
            for i, key in ipairs(SLOTS) do
                local c = out[key]
                if c and c.it and c.it.id then
                    local got = (c.state == "check" or c.state == "down") or BS.Skipped(c.it.id)
                    e.bis[i] = { id = c.it.id, got = got and true or false }
                    bisSet[c.it.id] = true
                end
            end
            local ok2, ups = pcall(BS.Upgrades, cls, spec, lv, e.d, bisSet)
            if ok2 and type(ups) == "table" then e.up = ups end
        end
    end
    BS.mine, BS.mineAt = e, now()
    return e
end

-- 没装 GI 的人：按职业 + 等级本地推测（默认专精，全当没拿到；标「推测」）
local guessCache = {}
function BS.Guess(cls, lv)
    if not (cls and lv and lv > 0 and ns.PlanBestGearItems) then return nil end
    local k = cls .. ":" .. lv
    if guessCache[k] then return guessCache[k] end
    local ok, best = pcall(ns.PlanBestGearItems, lv, cls)
    if not ok or type(best) ~= "table" then return nil end
    local e = { cls = cls, lv = lv, d = 0, o = true, bis = {}, up = {}, guess = true }
    for i, key in ipairs(SLOTS) do
        local it = best[key]
        if type(it) == "table" and it.id then e.bis[i] = { id = it.id, got = false } end
    end
    guessCache[k] = e
    return e
end

-- ---------- 撞装计算（纯函数，测试直接调）----------
-- 需求表：[物品ID] = { w = 1 | 0.5, bis = true/false, slot = 槽位键 }；d > 0 只留这本掉的
function BS.Needs(e, d)
    local out = {}
    if not e or e.o == false then return out end
    for i, v in pairs(e.bis or {}) do
        if v and v.id and not v.got and (not d or d <= 0 or BS.Where(v.id) == d) then
            out[v.id] = { w = BS.W_BIS, bis = true, slot = SLOTS[i] }
        end
    end
    for _, id in ipairs(e.up or {}) do
        if not out[id] and (not d or d <= 0 or BS.Where(id) == d) then out[id] = { w = BS.W_UP, bis = false } end
    end
    return out
end
local function total(needs) local s = 0; for _, v in pairs(needs) do s = s + v.w end; return s end
BS.Total = total
-- 撞的档：硬撞 = 双方都是 BIS 缺；软撞 = 一方 BIS 一方提升；弱撞 = 双方都只是提升
function BS.Kind(a, b)
    if a.bis and b.bis then return "hard" end
    if a.bis or b.bis then return "soft" end
    return "weak"
end
BS.KIND_NAME = { hard = { "硬撞", "hard" }, soft = { "软撞", "soft" }, weak = { "弱撞", "weak" } }
-- 和某人的撞装率 = Σ(我需求 ∩ 他需求 的我方权重) ÷ Σ(我需求的权重)
function BS.Compare(mine, his)
    local items, w = {}, 0
    for id, a in pairs(mine) do
        local b = his[id]
        if b then
            items[#items + 1] = { id = id, kind = BS.Kind(a, b), me = a, him = b }
            w = w + a.w
        end
    end
    table.sort(items, function(x, y)
        local rx, ry = (x.kind == "hard" and 0 or x.kind == "soft" and 1 or 2), (y.kind == "hard" and 0 or y.kind == "soft" and 1 or 2)
        if rx ~= ry then return rx < ry end
        return x.id < y.id
    end)
    local tot = total(mine)
    return { n = #items, w = w, pct = (tot > 0) and math.floor(w / tot * 100 + 0.5) or 0, items = items }
end
-- 我的份额（拍板 ③：默认人人平分；开了「BIS 优先」→ 我只是提升而有人是 BIS = 0「礼让」）
--   claim = { { bis = true/false }, … } 含我自己在内的所有需求人
function BS.Share(myBis, claim, bisFirst)
    local n, nb = 0, 0
    for _, c in ipairs(claim) do n = n + 1; if c.bis then nb = nb + 1 end end
    if n == 0 then return 0 end
    if bisFirst and nb > 0 then
        if not myBis then return 0 end
        return 1 / nb
    end
    return 1 / n
end
-- 每趟拿到的机会：掉率（百分数）× 份额；没掉率 → nil（只写「1/k 份」，不估）
function BS.Chance(p, share)
    if not p or not share or share <= 0 then return nil end
    return p / 100 * share
end

-- ---------- 队友快照 ----------
BS.mates = {}   -- [短名] = { name, e = 快照, seen, gen, id, via }
BS.peek = {}    -- 招人 / 求组：不在队里的人 [短名] = 同上
BS.myId = (QM and QM.myId) or string.format("%08x", math.random(0, 0x7fffffff))

function BS.InGroup() return (IsInGroup and IsInGroup()) and true or false end
-- 队里其他人：{ { name = 短名, full = 全名, unit = "party1", cls = "ROGUE", lv = 24 }, … }
function BS.Members()
    local out = {}
    if not BS.InGroup() then return out end
    local raid = IsInRaid and IsInRaid()
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    for i = 1, raid and n or math.max(0, n - 1) do
        local u = (raid and "raid" or "party") .. i
        if UnitExists and UnitExists(u) and not (UnitIsUnit and UnitIsUnit(u, "player")) then
            local nm, realm = UnitName(u)
            if nm and not ns.Secret(nm) then
                local _, cls = UnitClass(u)
                local full = (realm and realm ~= "") and (nm .. "-" .. realm) or nm
                out[#out + 1] = { name = nm, full = full, unit = u, cls = cls, lv = UnitLevel and UnitLevel(u) or nil }
            end
        end
    end
    return out
end
local function inGroupNamed(sn)
    for _, m in ipairs(BS.Members()) do if m.name == sn then return true end end
    return false
end

-- 收到 B：按 id 去回声、按 gen 丢旧包
function BS.Store(sender, e, via)
    local sn = short(sender)
    if sn == "" then return nil end
    local grp = inGroupNamed(sn)
    local tbl = grp and BS.mates or BS.peek
    local old = tbl[sn]
    if old and old.id == e.id and (old.gen or 0) >= (e.g or 0) then return old end
    local rec = { name = sn, full = sender, e = e, seen = now(), gen = e.g or 0, id = e.id, via = via }
    tbl[sn] = rec
    if not grp then   -- 招人看过的人：最多留 BS.MAX_PEEK 个，挤掉最旧的
        local cnt, oldest, ok = 0, nil, nil
        for k, v in pairs(BS.peek) do
            cnt = cnt + 1
            if not oldest or v.seen < oldest then oldest, ok = v.seen, k end
        end
        if cnt > BS.MAX_PEEK and ok then BS.peek[ok] = nil end
    end
    if BS.OnChange then pcall(BS.OnChange) end
    return rec
end
function BS.Lookup(sn)
    sn = short(sn)
    return BS.mates[sn] or BS.peek[sn]
end
function BS.Stale(rec)
    return not rec or (now() - (rec.seen or 0)) > BS.EXPIRE
end
-- 离队的人从 mates 挪走（招人页还能看到就放 peek）
function BS.PruneMates()
    local live = {}
    for _, m in ipairs(BS.Members()) do live[m.name] = true end
    for sn, rec in pairs(BS.mates) do
        if not live[sn] then BS.mates[sn] = nil; BS.peek[sn] = rec end
    end
    for sn, rec in pairs(BS.peek) do
        if live[sn] then BS.peek[sn] = nil; BS.mates[sn] = rec end
    end
end

-- ---------- 发送 ----------
local queue = {}
BS.queue = queue
local lastSend, retryAt = 0, 0
BS.stat = { partyCode = nil, partyOkSent = 0, partyFail = 0, partyRecv = 0, whisperSent = 0, whisperRecv = 0, partyOk = nil }
local function rawSend(m)
    local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not fn then return false, "NoApi" end
    if m.c == "WHISPER" and ns.NoteWhisper then ns.NoteWhisper(m.to) end
    local ok, result = pcall(fn, PREFIX, m.t, m.c, m.to)
    local success = Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
    local good = ok and (result == nil or result == true or result == success)
    local name = (not ok) and "Error" or good and "Success" or ((QM and QM.CodeName and QM.CodeName(tonumber(result))) or tostring(result))
    return good, name, result
end
BS._rawSend = rawSend   -- 测试用
local function enqueue(t, c, to)
    for _, m in ipairs(queue) do if m.t == t and m.c == c and m.to == to then return end end   -- 同一条还没发出去：不重复排
    -- 同一渠道同一对象只留最新一条 B（旧快照没发出去就不发了）
    if t:sub(1, 2) == "B|" then
        for i = #queue, 1, -1 do
            local m = queue[i]
            if m.c == c and m.to == to and m.t:sub(1, 2) == "B|" then table.remove(queue, i) end
        end
    end
    queue[#queue + 1] = { t = t, c = c, to = to }
end

local function inPvP()
    if not IsInInstance then return false end
    local ok, a, t = pcall(IsInInstance)
    return ok and a and (t == "pvp" or t == "arena") or false
end
local function online(m) return not UnitIsConnected or not m.unit or UnitIsConnected(m.unit) ~= false end
local function groupChan()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    return (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
end
-- 给全队发一条：PARTY/RAID/INSTANCE_CHAT 能用就一条，不能用就逐个密（12-18 GI-490：战场/竞技场不逐个密 40 陌生人，且跳过离线队友）
local function toGroup(t)
    if inPvP() then return end
    if BS.stat.partyOk == false then
        for _, m in ipairs(BS.Members()) do if online(m) then enqueue(t, "WHISPER", m.full) end end
    else
        enqueue(t, groupChan())
    end
end

local function pump()
    if #queue == 0 then return end
    local t = now()
    if t < retryAt or t - lastSend < BS.SEND_GAP then return end
    local m = queue[1]
    if (m.c == "PARTY" or m.c == "RAID" or m.c == "INSTANCE_CHAT") and (not BS.InGroup() or inPvP()) then table.remove(queue, 1); return end
    local good, name = rawSend(m)
    lastSend = t
    if m.c == "PARTY" or m.c == "RAID" or m.c == "INSTANCE_CHAT" then BS.stat.partyCode = name end
    if good then
        table.remove(queue, 1)
        if m.c == "WHISPER" then BS.stat.whisperSent = BS.stat.whisperSent + 1
        else BS.stat.partyOkSent = BS.stat.partyOkSent + 1 end
        return
    end
    local kind = (QM and QM.FailKind and QM.FailKind(name)) or "other"
    if kind == "throttle" then retryAt = t + 6; return end
    if kind == "lock" then retryAt = t + 20; return end
    table.remove(queue, 1)
    if m.c == "PARTY" or m.c == "RAID" then
        -- 队伍渠道不能用（设计稿 P0 担心的情况）：记下来，这条改成逐个密，以后都密（战场不触发、离线队友跳过）
        BS.stat.partyFail = BS.stat.partyFail + 1
        if BS.stat.partyRecv == 0 then BS.stat.partyOk = false end
        if not inPvP() then
            for _, mm in ipairs(BS.Members()) do if online(mm) then enqueue(m.t, "WHISPER", mm.full) end end
        end
    end
end
BS._pump = pump

BS.gen = 0
function BS.SnapshotMsg()
    local e = BS.Mine()
    return BS.PackB(e, BS.myId, BS.gen)
end
-- 发自己的快照（to = 全名 → 只密他；否则发全队）
function BS.Broadcast(to)
    if not to and not BS.InGroup() then return false end
    BS.gen = BS.gen + 1
    BS.mineAt = nil
    local msg = BS.SnapshotMsg()
    if to then enqueue(msg, "WHISPER", to) else toGroup(msg) end
    BS.lastBroadcast = now()
    return true
end
-- 要别人的快照（to = 全名 → 密他；否则问全队）
BS.askedAt = {}
function BS.Request(to)
    local msg = BS.Encode("R", { id = BS.myId, d = BS.FocusD() })
    if to then
        local sn = short(to)
        if BS.askedAt[sn] and now() - BS.askedAt[sn] < 15 then return false end
        BS.askedAt[sn] = now()
        enqueue(msg, "WHISPER", to)
    elseif BS.InGroup() then
        toGroup(msg)
    else
        return false
    end
    return true
end
BS.repliedAt = {}
local function replyTo(sender, via)
    local sn = short(sender)
    if BS.repliedAt[sn] and now() - BS.repliedAt[sn] < BS.REPLY_GAP then return end
    BS.repliedAt[sn] = now()
    local delay = 1 + math.random() * 3
    local function go()
        if via == "WHISPER" or not BS.InGroup() then BS.Broadcast(sender) else BS.Broadcast() end
    end
    if C_Timer and C_Timer.After then C_Timer.After(delay, go) else go() end
end

-- ---------- 接收 ----------
local function isMe(sender, id)
    if id and id == BS.myId then return true end
    local me = UnitName and UnitName("player")
    return me and short(sender) == me
end
function BS.Handle(sender, text, via)
    if ns.Secret(sender) or ns.Secret(text) then return end
    local t = BS.Decode(text)
    if not t or isMe(sender, t.id) then return end
    if via == "PARTY" or via == "RAID" then BS.stat.partyRecv = BS.stat.partyRecv + 1; BS.stat.partyOk = true
    elseif via == "WHISPER" then BS.stat.whisperRecv = BS.stat.whisperRecv + 1 end
    if t.kind == "B" then
        local e = BS.UnpackB(t)
        if e then BS.Store(sender, e, via) end
    elseif t.kind == "R" then
        replyTo(sender, via)
    end
end

-- ---------- 变化 → 去抖发送 ----------
local dirtyAt
function BS.Dirty(why)
    BS.mineAt = nil
    if BS.OnChange then pcall(BS.OnChange) end
    if not BS.InGroup() then return end
    dirtyAt = now() + BS.DEBOUNCE
end
local askTick = 0
local function tick()
    pump()
    local t = now()
    if dirtyAt and t >= dirtyAt and t - (BS.lastBroadcast or -999) >= BS.MIN_GAP then
        dirtyAt = nil
        BS.Broadcast()
    end
    if t - askTick >= BS.ASK_GAP then
        askTick = t
        if BS.InGroup() then
            BS.PruneMates()
            -- 队里还没收到过快照（或过期）的人：密一个 R（每人 60 秒最多一次）
            for _, m in ipairs(BS.Members()) do
                local rec = BS.mates[m.name]
                if (not rec or BS.Stale(rec)) and not (BS.askedAt[m.name] and t - BS.askedAt[m.name] < 60) then BS.Request(m.full) end
            end
        end
    end
end
BS._tick = tick

-- ---------- 顶部提示 / 鼠标提示 / 掷骰小标（P3，各自有开关）----------
-- 物品 → 队里谁要（含我）：{ { name, cls, bis, me } }，按 BIS 在前
function BS.Claimants(id)
    local out = {}
    local mine = BS.Needs(BS.Mine(), 0)
    if mine[id] then out[#out + 1] = { name = L("你", "You"), cls = ns.MyClass and ns.MyClass(), bis = mine[id].bis, me = true } end
    for _, m in ipairs(BS.Members()) do
        local rec = BS.mates[m.name]
        local e = rec and rec.e
        local guess = false
        if not e then e = BS.Guess(m.cls, m.lv); guess = true end
        local nd = e and BS.Needs(e, 0)[id]
        if nd then out[#out + 1] = { name = m.name, cls = m.cls, bis = nd.bis, guess = guess } end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me and true or false end
        if a.bis ~= b.bis then return a.bis and true or false end
        return (a.name or "") < (b.name or "")
    end)
    return out
end
local function hex(cls)
    local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    if c and c.GenerateHexColor then return c:GenerateHexColor():sub(3) end
    return "e6e0c8"
end
BS.Hex = hex
-- 一行字：「你 BIS · 熊猫不吃竹 BIS · 霜语 提升」
function BS.ClaimText(cl)
    local t = {}
    for _, c in ipairs(cl) do
        t[#t + 1] = "|cff" .. hex(c.cls) .. c.name .. "|r" .. L("：", ": ") .. (c.bis and "|cffff9a3dBIS|r" or L("提升", "upgrade"))   -- 11-14 截图「你 提升」读着别扭 → 「你：提升」
            .. (c.guess and ("|cff8a93a6" .. L("（推测）", " (guess)") .. "|r") or "")
    end
    return table.concat(t, " · ")
end

local bisTip = setmetatable({}, { __mode = "k" })   -- GI-499：弱表记提示和骰子标签，不往暴雪框体写字段
local rollFs = setmetatable({}, { __mode = "k" })
BS._tip, BS._rollFs = bisTip, rollFs
function BS.AddTooltip(tt, id)
    if not id or not BS.DB().tip or not BS.InGroup() or bisTip[tt] == id then return end
    local cl = BS.Claimants(id)
    if #cl == 0 then return end
    bisTip[tt] = id
    tt:AddLine("|cff33ff99GI|r " .. L("队伍需求：", "Party needs: ") .. BS.ClaimText(cl), 1, 0.82, 0.4, true)
    local me
    for _, c in ipairs(cl) do if c.me then me = c end end
    if me then
        local share = BS.Share(me.bis, cl, BS.DB().bisFirst)
        local p = BS.DropPct(id)
        local s = (share > 0) and string.format(L("%d 人要 · 你 1/%d 份", "%d want it - your share 1/%d"), #cl, math.floor(1 / share + 0.5))
            or string.format(L("%d 人要 · 你礼让（BIS 优先）", "%d want it - you yield (BIS first)"), #cl)
        local ch = BS.Chance(p, share)
        if ch then s = s .. string.format(L(" · 每趟约 %d%%（理论）", " - ~%d%%/run (theory)"), math.floor(ch * 100 + 0.5)) end
        tt:AddLine("|cff33ff99GI|r " .. s, 0.8, 0.8, 0.8, true)
    end
    tt:Show()
end
local function hookTooltip()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
            local id = data and data.id
            if not id or ns.Secret(id) then return end
            pcall(BS.AddTooltip, tt, id)
        end)
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt then
            tt:HookScript("OnTooltipCleared", function(self) bisTip[self] = nil end)
            if tt:HasScript("OnTooltipSetItem") and not (TooltipDataProcessor and Enum and Enum.TooltipDataType) then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    if ns.Secret(link) then return end
                    local id = link and tonumber(link:match("item:(%d+)"))
                    pcall(BS.AddTooltip, self, id)
                end)
            end
        end
    end
end

-- 打掉的首领（本副本）：[首领序号] = true；换副本清空
BS.killed = {}
BS.killedD = 0
-- 11-14 用户截图「上方提示不对」：死亡矿井打完基尔尼格，顶上却说「下一个：拉克佐」（第一个首领，早打过了）——
--   为了装新文件完全重启过游戏，打过哪些首领是只存在内存里的，重进全忘了。改成：
--   ① 打过的首领存档（同一个副本 90 分钟内重进照旧认）；② 「下一个」= 刚打掉的那个之后（副本表按路线排），前面的不再提
BS.lastKill = 0
BS.KILL_KEEP = 5400
local function epoch() return (time and time()) or 0 end
function BS.SaveKilled()
    if not ns.db then return end
    local b = {}
    for k, v in pairs(BS.killed) do if v then b[#b + 1] = k end end
    ns.db.bisKilled = { d = BS.killedD, b = b, last = BS.lastKill, at = epoch() }
end
function BS.RestoreKilled(d)
    BS.killed, BS.killedD, BS.lastKill = {}, d, 0
    local sv = ns.db and ns.db.bisKilled
    if d > 0 and type(sv) == "table" and sv.d == d and epoch() - (tonumber(sv.at) or 0) < BS.KILL_KEEP then
        for _, k in ipairs(sv.b or {}) do BS.killed[k] = true end
        BS.lastKill = tonumber(sv.last) or 0
    end
end
-- 下一个还有人要东西的首领：返回 首领序号, { {id, cl}, … }
function BS.NextBoss(d)
    d = d or BS.InstanceD()
    local x = d > 0 and X().d[d]
    if not x then return nil end
    local byBoss = {}
    local want = {}
    local mine = BS.Needs(BS.Mine(), d)
    for id in pairs(mine) do want[id] = true end
    for _, rec in pairs(BS.mates) do for id in pairs(BS.Needs(rec.e, d)) do want[id] = true end end
    for id in pairs(want) do
        local dd, b = BS.Where(id)
        if dd == d and not BS.killed[b] and b > (BS.lastKill or 0) then byBoss[b] = byBoss[b] or {}; table.insert(byBoss[b], id) end
    end
    for b = 1, #x[3] do
        if byBoss[b] then
            local list = {}
            for _, id in ipairs(byBoss[b]) do list[#list + 1] = { id = id, cl = BS.Claimants(id) } end
            table.sort(list, function(a, c) return a.id < c.id end)
            return b, list
        end
    end
    return nil
end
local function onEncounterEnd(encName, success)
    if success ~= 1 and success ~= true then return end
    local d = BS.InstanceD()
    local x = d > 0 and X().d[d]
    if not x then return end
    if BS.killedD ~= d then BS.RestoreKilled(d) end
    for b, bb in ipairs(x[3]) do if sameName(encName, bb) then BS.killed[b] = true; if b > (BS.lastKill or 0) then BS.lastKill = b end end end
    BS.SaveKilled()
    if BS.OnChange then pcall(BS.OnChange) end
end

-- 掷骰框：贴一条只读小标（不替玩家点需求 / 贪婪）；找不到框就只在聊天框给自己看一行
function BS.RollBadge(rollID)
    if not BS.DB().roll or not BS.InGroup() then return end
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    if ns.Secret(link) then return end
    local id = link and tonumber(link:match("item:(%d+)"))
    local cl = id and BS.Claimants(id)
    if not cl or #cl == 0 then return end
    local hard = 0
    for _, c in ipairs(cl) do if c.bis then hard = hard + 1 end end
    local tag = (hard >= 2) and ("|cffff9a3d" .. L("硬撞", "hard") .. "|r ") or ""
    local text = tag .. string.format(L("%d 人要：", "%d want: "), #cl) .. BS.ClaimText(cl)
    local placed = false
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f and f.IsShown and f:IsShown() and rawget(f, "rollID") == rollID then
            local fs = rollFs[f]
            if not fs then
                fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                fs:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 6, -1); fs:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -6, -1)
                fs:SetJustifyH("LEFT")
                rollFs[f] = fs
                if f.HookScript then f:HookScript("OnHide", function(self) if rollFs[self] then rollFs[self]:SetText("") end end) end
            end
            fs:SetText(text)
            placed = true
        end
    end
    if not placed then ns.Print("|cff33ff99GI|r " .. (link or "") .. " " .. text) end
end

-- 招人「来密」列表（拍板 ④：显示，只给信息，不自动拒人）：鼠标指名字时在提示里加几行「和你撞几件」
--   对方装了 GI → 静默密语要他的快照（同一人 15 秒最多一次），回包后下次指上去就是真数；没装 / 还没回 → 按职业 + 等级推测，标「推测」
function BS.DByName(name)
    if type(name) ~= "string" or name == "" then return 0 end
    for i, x in ipairs(X().d) do if sameName(name, x) then return i end end
    return 0
end
function BS.RecruitTip(tt, who, full, cls, lv, dname)
    if not (tt and who) or not BS.DB().recruit then return false end
    local d = BS.DByName(dname)
    local rec = BS.Lookup(who)
    local e, guess = rec and rec.e, false
    if not e then
        if full or who then BS.Request(full or who) end
        e = BS.Guess(cls, tonumber(lv)); guess = true
    end
    if not e then return false end
    local c = BS.Compare(BS.Needs(BS.Mine(), d), BS.Needs(e, d))
    local head = "|cff33ff99GI|r " .. L("撞装", "Overlap") .. ((d > 0) and (L("（", " (") .. (BS.DungeonName(d) or "") .. L("）", ")")) or "") .. L("：", ": ")
    if e.o == false then
        tt:AddLine(head .. L("对方不公开", "private"), 0.6, 0.6, 0.6)
    elseif c.n == 0 then
        tt:AddLine(head .. L("和你不撞", "none") .. (guess and L("（推测）", " (guess)") or ""), 0.6, 0.9, 0.6)
    else
        tt:AddLine(head .. string.format(L("撞 %d 件 · %d%%", "%d items - %d%%"), c.n, c.pct) .. (guess and L("（推测）", " (guess)") or ""), 1, 0.6, 0.24)
        for i, it in ipairs(c.items) do
            if i > 5 then break end
            local kn = BS.KIND_NAME[it.kind]
            tt:AddDoubleLine("  " .. BS.ItemName(it.id), L(kn[1], kn[2]), 0.12, 1, 0, 1, 0.6, 0.24)
        end
    end
    if guess then tt:AddLine(L("  对方没装 GI 或还没回：按职业 + 等级推测", "  No reply yet: guessed from class + level"), 0.55, 0.58, 0.65, true) end
    return true
end

-- 「发到队伍」（拍板 ⑤：手动点才发，带 [Gearinsight插件] 前缀；11-14 用户「所有前缀都变成[Gearinsight插件]」）
-- 11-19 发到队伍：走对外说话语言（ns.ChatL / ns.ChatTag）；副本名按对外语言；物品名对外语言和客户端不一样时用物品链接
--   （没有英文物品名数据；链接点开是对方自己的客户端语言）。超长按整件去掉，别把链接 / 汉字从中间切开
function BS.SummaryText()
    local CL = ns.ChatL
    local d = BS.FocusD()
    local mine = BS.Needs(BS.Mine(), d)
    local names, hot = {}, {}
    local ids = {}
    local useLink = ns.ChatLang() ~= ((ns.clientTw and "tw") or (ns.clientZh and "zh") or "en")
    for id in pairs(mine) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) if mine[a].bis ~= mine[b].bis then return mine[a].bis end return a < b end)
    for _, id in ipairs(ids) do
        local nm, link = BS.ItemName(id)
        if useLink and type(link) == "string" and link:find("|H", 1, true) then nm = link end
        local cl = BS.Claimants(id)
        local others = {}
        for _, c in ipairs(cl) do if not c.me and not c.guess then others[#others + 1] = c.name end end
        if #others > 0 then hot[#hot + 1] = nm .. "(" .. table.concat(others, "/") .. ")" else names[#names + 1] = nm end
    end
    local x = d > 0 and X().d[d]
    local where = x and ns.ChatName(x[1], x[2]) or CL("全部", "all")
    local head = ns.ChatTag() .. " " .. where .. CL(" 我要：", " I need: ") .. (#ids > 0 and "" or CL("无", "none"))
    local function build(more)
        local s = head
        if #names > 0 then s = s .. table.concat(names, CL("、", ", ")) end
        if #hot > 0 then s = s .. (#names > 0 and CL("；", "; ") or "") .. CL("撞：", "shared: ") .. table.concat(hot, CL("、", ", ")) end
        return s .. (more and "..." or "")
    end
    local s, cut = build(), false
    while #s > 250 and (#names + #hot) > 0 do
        if #hot > 0 then table.remove(hot) else table.remove(names) end
        cut = true
        s = build(cut)
    end
    return s
end
function BS.PostSummary()
    if not BS.InGroup() or not SendChatMessage then return false end
    local s = BS.SummaryText()
    pcall(SendChatMessage, s, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    return true
end

-- ---------- 斜杠：/gi pg（打开页面）· /gi pg probe（渠道情况）----------
function BS.ProbeText()
    local s = BS.stat
    local ok = (s.partyOk == true) and L("能用", "works") or (s.partyOk == false) and L("不能用 → 已改逐个密语", "broken -> whispering") or L("还没判出来", "unknown")
    return string.format(L("队伍装备 · 渠道：队伍频道 %s（最近返回 %s，发出 %d / 失败 %d / 收到 %d）· 密语 发出 %d / 收到 %d · 队友快照 %d 人",
        "Party gear - channel: PARTY %s (last %s, sent %d / failed %d / recv %d) - WHISPER sent %d / recv %d - mates %d"),
        ok, tostring(s.partyCode or "-"), s.partyOkSent, s.partyFail, s.partyRecv, s.whisperSent, s.whisperRecv,
        (function() local n = 0; for _ in pairs(BS.mates) do n = n + 1 end; return n end)())
end
local function slash(rest)
    rest = rest or ""
    if rest == "probe" then ns.Print(BS.ProbeText())
    elseif rest == "send" then BS.Broadcast(); ns.Print(L("已发自己的需求快照", "Snapshot sent"))
    else
        if ns.OpenGroupDrawer then ns.OpenGroupDrawer("gear") end
    end
end
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash["pg"] = slash
ns.ExtraSlash["撞装"] = slash
ns.ExtraSlash["队伍装备"] = slash

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
BS._ev = ev
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PREFIX) end
for _, e in ipairs({ "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "ENCOUNTER_END", "START_LOOT_ROLL" }) do
    local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
    if valid then pcall(ev.RegisterEvent, ev, e) end
end
local wasInGroup = false
ev:SetScript("OnEvent", function(_, e, a1, a2, a3, a4, a5)
    if e == "CHAT_MSG_ADDON" then
        if a1 == PREFIX then pcall(BS.Handle, a4, a2, a3) end
    elseif e == "GROUP_ROSTER_UPDATE" then
        local inG = BS.InGroup()
        if inG and not wasInGroup then
            BS.stat.partyOk = nil   -- 新队伍：渠道重新判
            BS.Dirty("join")
            if C_Timer and C_Timer.After then C_Timer.After(2, function() BS.Request() end) else BS.Request() end
        elseif not inG then
            for sn, rec in pairs(BS.mates) do BS.peek[sn] = rec end
            BS.mates = {}
            BS.stat.partyOk = nil
        else
            BS.PruneMates()
            BS.Dirty("roster")   -- 有新人进来：再发一次（距上次 ≥ 10 秒）
        end
        wasInGroup = inG
        if BS.OnChange then pcall(BS.OnChange) end
    elseif e == "ENCOUNTER_END" then
        pcall(onEncounterEnd, a2, a5)   -- ENCOUNTER_END：encounterID, encounterName, difficultyID, groupSize, success
    elseif e == "START_LOOT_ROLL" then
        if C_Timer and C_Timer.After then C_Timer.After(0.2, function() pcall(BS.RollBadge, a1) end) else pcall(BS.RollBadge, a1) end
    elseif e == "PLAYER_ENTERING_WORLD" or e == "ZONE_CHANGED_NEW_AREA" then
        local d = BS.InstanceD()
        if d ~= BS.killedD then BS.RestoreKilled(d) end
        if d ~= (BS.lastD or 0) then
            BS.lastD = d
            BS.Dirty("zone")
        end
        wasInGroup = BS.InGroup()
    else
        BS.Dirty(e)   -- 换装 / 升级 / 换天赋
    end
end)
ev:SetScript("OnUpdate", function() pcall(tick) end)
pcall(hookTooltip)

-- 11-29 用户「这个功能没用，删掉」：屏幕顶部「下一个：… 掉 …」首领前提示整个删了（存档 bis.toast 留着不管）
