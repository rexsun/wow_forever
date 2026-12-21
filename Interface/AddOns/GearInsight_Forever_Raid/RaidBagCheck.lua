-- 无限「团本」页签：团队背包药剂齐备检查（R.BagChk，12-20）
--   · 团队内静默插件通信（前缀 GIBagChk，C_ChatInfo.SendAddonMessage 到 RAID / PARTY），不占聊天频道、不建 OnUpdate
--   · 团长点「发起检查」广播 Q|<seq>|<raid>|<tier>（10 秒防连点）
--   · 团员收到后（战斗中自动跳过，脱战 0.1~1.4 秒随机错峰防暴雪节流）：
--       优先按需加载 GearInsight_Forever_Supply，用 SP.Rows(..., bagOnlyCount, ..., bufIdx=1 刚好基数, withClass=true)
--       对照当前职业/专精的团本物资（合剂/药剂/食物/武器油/爆发抗性药水 + 9 职业特有消耗材料，仅计背包+弹药栏，不计银行）；
--       若未装 _Supply 则自动降级使用内置核心物资表
--       压缩为全 ASCII 短协议 R|<seq>|<spec>|<ok>/<tot>|<id:have/need,...>|<id:have,...>（≤248 字节，无中文截断风险）静默回传
--   · 团长端按「缺药 → 齐备 → 未回应」汇总展示，明确区分「未装插件/未回应」，绝不误报；「通报缺药」仅在团长手动点击时发送且不含插件名
-- ⛔ 红线：不查装等/评分、不自动发言、不建 OnUpdate、不注册 CLEU
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local R = ns.Raid
if type(R) ~= "table" or R.BagChk then return end
local API = R.API
local S = ns.RaidScan

local BC = {}
R.BagChk = BC
BC.PREFIX = "GIBagChk"
BC.ASK_GAP = 10      -- 秒：团长发起检查最短间隔
BC.REPLY_GAP = 5     -- 秒：团员回应同一检查最短间隔
BC.POST_GAP = 20     -- 秒：手动「通报缺药」防手滑连点
BC.MAX_BYTES = 248

BC.RAIDS = {
    { k = "hyjal",  cn = "海加尔峰", en = "Hyjal" },
    { k = "deeps",  cn = "深穴",     en = "Deeps" },
    { k = "onyxia", cn = "奥妮克希亚", en = "Onyxia" },
}
BC.TIERS = {
    { k = 1, cn = "必备", en = "Core" },
    { k = 2, cn = "标准", en = "Std" },
    { k = 3, cn = "冲榜", en = "Parse" },
}

BC.seq = 0
BC.raid = "hyjal"
BC.tier = 2
BC.askedAt = 0
BC.lastAsk = 0
BC.lastReply = 0
BC.lastPost = 0
BC.results = {}     -- [key] = { key, name, cls, spec, okCnt, totCnt, miss = {{id,have,need}}, have = {{id,have}}, at }

-- 极简内置物资名与兜底表（仅当 GearInsight_Forever_Supply 未加载/缺失时使用，DB2 实核 ID）
local FALLBACK_NAMES = {
    [13510] = { "泰坦合剂", "Flask of the Titans" },
    [13511] = { "精炼智慧合剂", "Flask of Distilled Wisdom" },
    [13512] = { "超级能量合剂", "Flask of Supreme Power" },
    [13452] = { "猫鼬药剂", "Elixir of the Mongoose" },
    [13454] = { "强效奥法药剂", "Greater Arcane Elixir" },
    [12820] = { "冬泉火酒", "Winterfall Firewater" },
    [9206]  = { "强效力量药剂", "Elixir of Greater Strength" },
    [9264]  = { "暗影之力药剂", "Elixir of Shadow Power" },
    [13444] = { "特效法力药水", "Major Mana Potion" },
    [13446] = { "特效治疗药水", "Major Healing Potion" },
    [13442] = { "强效怒气药水", "Mighty Rage Potion" },
    [13455] = { "强效石盾药水", "Greater Stoneshield Potion" },
    [20520] = { "黑暗符文", "Dark Rune" },
    [20747] = { "次级法力之油", "Lesser Mana Oil" },
    [20750] = { "巫师之油", "Wizard Oil" },
    [12404] = { "致密磨刀石", "Dense Sharpening Stone" },
    [13933] = { "炖龙虾", "Lobster Stew" },
    [20452] = { "沙漠肉丸子", "Smoked Desert Dumplings" },
    [249870] = { "先知茶", "Sage's Tea" },
    [250069] = { "黑椒侧腹肉", "Flank au Poivre" },
    [274387] = { "迅捷羽毛箭", "Swiftfeather Arrow" },
    [274388] = { "迅捷打击弹", "Swiftstrike Shot" },
    [18042]  = { "瑟银之箭", "Thorium Headed Arrow" },
    [15997]  = { "瑟银弹", "Thorium Shells" },
    [17030]  = { "十字章", "Ankh" },
    [17026]  = { "野生棘根草", "Wild Thornroot" },
    [17038]  = { "铁木种子", "Ironwood Seed" },
    [17029]  = { "神圣蜡烛", "Sacred Candle" },
    [17020]  = { "魔粉", "Arcane Powder" },
    [21177]  = { "王者印记", "Symbol of Kings" },
    [6265]   = { "灵魂碎片", "Soul Shard" },
    [5140]   = { "闪光粉", "Flash Powder" },
    [8928]   = { "速效毒药 VI", "Instant Poison VI" },
    [14530]  = { "厚符文布绷带", "Heavy Runecloth Bandage" },
}

local FALLBACK_CLASS = {
    WARRIOR = { { id = 13452, per = 2 }, { id = 12820, per = 3 }, { id = 20452, per = 4 }, { id = 14530, per = 10 } },
    ROGUE   = { { id = 13452, per = 2 }, { id = 12820, per = 3 }, { id = 250069, per = 4 }, { id = 5140, per = 10 }, { id = 8928, per = 10 } },
    HUNTER  = { { id = 13511, per = 1, kind = "flask" }, { id = 13452, per = 2 }, { id = 250069, per = 4 }, { id = 13444, per = 5 }, { id = 274387, per = 800, alt = { 274388, 18042, 15997 } } },
    MAGE    = { { id = 13512, per = 1, kind = "flask" }, { id = 13454, per = 2 }, { id = 13933, per = 4 }, { id = 13444, per = 5 }, { id = 17020, per = 20 } },
    WARLOCK = { { id = 13512, per = 1, kind = "flask" }, { id = 13454, per = 2 }, { id = 13933, per = 4 }, { id = 6265, per = 16 } },
    PRIEST  = { { id = 13511, per = 1, kind = "flask", alt = { 13512 } }, { id = 249870, per = 4, alt = { 13933 } }, { id = 13444, per = 5 }, { id = 17029, per = 20 } },
    PALADIN = { { id = 13511, per = 1, kind = "flask", alt = { 13510, 13512 } }, { id = 13444, per = 5 }, { id = 21177, per = 40 } },
    SHAMAN  = { { id = 13511, per = 1, kind = "flask", alt = { 13512 } }, { id = 13444, per = 5 }, { id = 17030, per = 5 } },
    DRUID   = { { id = 13511, per = 1, kind = "flask", alt = { 13510, 13512 } }, { id = 13444, per = 5 }, { id = 17026, per = 20 }, { id = 17038, per = 5 } },
}

local function clock() return (GetTime and GetTime()) or API.now() end
local function secret(v) return (ns.Secret and ns.Secret(v)) or (issecretvalue and issecretvalue(v)) or false end
local function call(f, ...) if type(f) ~= "function" then return nil end local ok, a, b, c = pcall(f, ...); if ok then return a, b, c end end

function BC.RaidName(k)
    for _, r in ipairs(BC.RAIDS) do if r.k == k then return L(r.cn, r.en) end end
    return tostring(k or "")
end
function BC.TierName(t)
    for _, x in ipairs(BC.TIERS) do if x.k == tonumber(t) then return L(x.cn, x.en) end end
    return L("标准", "Std")
end
function BC.ItemName(id)
    id = tonumber(id)
    if not id then return "?" end
    if ns.Supply and ns.Supply.Name then
        local ok, n = pcall(ns.Supply.Name, id)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    local n = (C_Item and C_Item.GetItemNameByID) and call(C_Item.GetItemNameByID, id)
    if type(n) ~= "string" or n == "" or secret(n) then n = call(GetItemInfo, id) end
    if type(n) == "string" and n ~= "" and not secret(n) then return n end
    local fb = FALLBACK_NAMES[id]
    if fb then return L(fb[1], fb[2]) end
    return "#" .. tostring(id)
end

-- 根据当前所在副本自动默认团本（海加尔峰 / 深穴 / 奥妮克希亚）
function BC.DetectRaid()
    local zn = call(GetRealZoneText) or ""
    if type(zn) == "string" and not secret(zn) then
        if zn:find("奥妮克希亚", 1, true) or zn:lower():find("onyxia", 1, true) then return "onyxia" end
        if zn:find("深穴", 1, true) or zn:lower():find("deeps", 1, true) then return "deeps" end
        if zn:find("海加尔", 1, true) or zn:lower():find("hyjal", 1, true) then return "hyjal" end
    end
    return BC.raid or "hyjal"
end

function BC.CycleRaid()
    for i, r in ipairs(BC.RAIDS) do
        if r.k == BC.raid then BC.raid = BC.RAIDS[(i % #BC.RAIDS) + 1].k; return BC.raid end
    end
    BC.raid = BC.RAIDS[1].k
    return BC.raid
end
function BC.CycleTier()
    BC.tier = (BC.tier % 3) + 1
    return BC.tier
end

-- 仅统计背包（含已装备弹药栏，不计银行！）：避免包里没带、放在银行却显示齐备
function BC.BagCount(id)
    id = tonumber(id)
    if not id then return 0 end
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = 0
    if f then
        local v = call(f, id, false, false)
        if not secret(v) then n = tonumber(v) or 0 end
    end
    -- 猎人弹药栏（slot 0）单独补算（若 GetItemCount 未计入弹药栏）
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

-- 检测自己身上是否已经喝了合剂（刚喝完合剂时，比如奥妮克希亚只需 1 瓶，不要误判缺合剂）
local function hasActiveFlask()
    local D = ns.RaidScanData
    if not (D and D.BYID) then return false end
    local byIdx = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if byIdx then
        for i = 1, 40 do
            local a = call(byIdx, "player", i, "HELPFUL")
            if not a then break end
            local sid = a.spellId
            if not secret(sid) and D.BYID[sid] and D.BYID[sid].kind == "flask" then return true end
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local name, _, _, _, _, _, _, _, _, sid = call(UnitBuff, "player", i)
            if not name then break end
            if not secret(sid) and D.BYID[sid] and D.BYID[sid].kind == "flask" then return true end
        end
    end
    return false
end

local function ensureSupply()
    if ns.Supply and ns.Supply.Rows then return ns.Supply end
    if API.inCombat() then return nil end
    local loader = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if loader then pcall(loader, "GearInsight_Forever_Supply") end
    return (ns.Supply and ns.Supply.Rows) and ns.Supply or nil
end

-- 计算我自己的背包物资齐备情况 → { spec, okCnt, totCnt, miss = {{id,have,need}}, have = {{id,have}} }
function BC.BuildMine(raid, tier)
    raid = raid or BC.raid or "hyjal"
    tier = tonumber(tier) or BC.tier or 2
    local _, cls = call(UnitClass, "player")
    cls = (type(cls) == "string" and not secret(cls)) and cls or "WARRIOR"
    local flaskOn = hasActiveFlask()
    local SP = ensureSupply()
    local specCode, specCN = "", ""
    local rows
    if SP then
        local sp = (SP.Spec and SP.Spec(cls)) or (SP.AutoSpec and SP.AutoSpec(cls)) or nil
        specCode = sp or ""
        specCN = (sp and SP.SpecName and SP.SpecName(sp)) or ""
        local okR, built = pcall(SP.Rows, cls, sp, raid, tier, BC.BagCount, function() return nil end, 1, true)
        if okR and type(built) == "table" and #built > 0 then rows = built end
    end
    local miss, have, okCnt, totCnt = {}, {}, 0, 0
    if rows then
        for _, r in ipairs(rows) do
            totCnt = totCnt + 1
            local h = tonumber(r.have) or 0
            local need = tonumber(r.per) or 1
            if r.kind == "flask" and flaskOn then h = h + 1 end
            if h >= need then
                okCnt = okCnt + 1
                have[#have + 1] = { id = r.id, have = h }
            else
                miss[#miss + 1] = { id = r.id, have = h, need = need }
                if h > 0 then have[#have + 1] = { id = r.id, have = h } end
            end
        end
    else
        local fb = FALLBACK_CLASS[cls] or FALLBACK_CLASS.WARRIOR
        for _, def in ipairs(fb) do
            totCnt = totCnt + 1
            local h = BC.BagCount(def.id)
            if def.alt then
                for _, aid in ipairs(def.alt) do h = h + BC.BagCount(aid) end
            end
            if def.kind == "flask" and flaskOn then h = h + 1 end
            local need = def.per or 1
            if h >= need then
                okCnt = okCnt + 1
                have[#have + 1] = { id = def.id, have = h }
            else
                miss[#miss + 1] = { id = def.id, have = h, need = need }
                if h > 0 then have[#have + 1] = { id = def.id, have = h } end
            end
        end
    end
    return { cls = cls, spec = specCode, specCN = specCN, okCnt = okCnt, totCnt = totCnt, miss = miss, have = have }
end

-- 编码为 ≤248 字节纯 ASCII 协议：R|<seq>|<specCode>|<ok>/<tot>|<id:h/n,...>|<id:h,...>
function BC.EncodeReply(seq, mine)
    local spec = tostring(mine.spec or ""):gsub("[|,:/]", "")
    local head = string.format("R|%d|%s|%d/%d|", tonumber(seq) or 0, spec, mine.okCnt or 0, mine.totCnt or 0)
    local mParts, hParts = {}, {}
    local budget = BC.MAX_BYTES - #head - 2
    local used = 0
    for _, m in ipairs(mine.miss or {}) do
        local s = string.format("%d:%d/%d", m.id, m.have, m.need)
        local add = (#mParts > 0 and 1 or 0) + #s
        if used + add <= math.floor(budget * 0.65) or #mParts == 0 then
            mParts[#mParts + 1] = s; used = used + add
        else break end
    end
    local rem = budget - used
    for _, h in ipairs(mine.have or {}) do
        local s = string.format("%d:%d", h.id, h.have)
        local add = (#hParts > 0 and 1 or 0) + #s
        if add <= rem then
            hParts[#hParts + 1] = s; rem = rem - add
        else break end
    end
    return head .. table.concat(mParts, ",") .. "|" .. table.concat(hParts, ",")
end

function BC.DecodeReply(msg)
    if type(msg) ~= "string" then return nil end
    local seq, spec, okC, totC, mStr, hStr = msg:match("^R|(%d+)|([^|]*)|(%d+)/(%d+)|([^|]*)|(.*)$")
    if not seq then return nil end
    local miss, have = {}, {}
    for id, h, n in (mStr or ""):gmatch("(%d+):(%d+)/(%d+)") do
        miss[#miss + 1] = { id = tonumber(id), have = tonumber(h), need = tonumber(n) }
    end
    for id, h in (hStr or ""):gmatch("(%d+):(%d+)") do
        have[#have + 1] = { id = tonumber(id), have = tonumber(h) }
    end
    return {
        seq = tonumber(seq),
        spec = spec ~= "" and spec or nil,
        okCnt = tonumber(okC) or 0,
        totCnt = tonumber(totC) or 0,
        miss = miss,
        have = have,
    }
end

local function sendAddon(msg)
    local ci = C_ChatInfo
    local f = (ci and ci.SendAddonMessage) or SendAddonMessage
    if not f then return false end
    local ch = API.inRaid() and "RAID" or (API.inGroup() and "PARTY" or nil)
    if not ch then return false end
    return (pcall(f, BC.PREFIX, msg, ch))
end

local function refreshUI()
    if S and S.UI and S.UI.IsShown and S.UI.IsShown() and S.UI.view == "bag" and S.UI.Refresh then
        pcall(S.UI.Refresh)
    end
end

-- 团长发起一次全团背包药剂检查（10 秒限流；单人时也能查自己自检）
function BC.Request(raid, tier)
    local now = clock()
    if BC.lastAsk > 0 and now - BC.lastAsk < BC.ASK_GAP then
        local left = math.ceil(BC.ASK_GAP - (now - BC.lastAsk))
        R.Print(string.format(L("查药剂：%d 秒后再发起检查", "Bag check: wait %ds"), left))
        return false, "cd", left
    end
    BC.raid = raid or BC.raid or BC.DetectRaid()
    BC.tier = tonumber(tier) or BC.tier or 2
    BC.seq = (BC.seq or 0) + 1
    BC.lastAsk = now
    BC.askedAt = API.now()
    BC.results = {}
    -- 先记录自己本地的结果（即使单人也能立刻看到）
    local me = API.me()
    if me and me ~= "" then
        local mine = BC.BuildMine(BC.raid, BC.tier)
        local key = S.Key(me)
        BC.results[key] = {
            key = key, name = me, cls = mine.cls, spec = mine.spec,
            okCnt = mine.okCnt, totCnt = mine.totCnt, miss = mine.miss, have = mine.have, at = API.now(),
        }
    end
    if API.inGroup() then
        local q = string.format("Q|%d|%s|%d", BC.seq, BC.raid, BC.tier)
        sendAddon(q)
        R.Print(string.format(L("查药剂：已向团队发送背包药剂检查（%s · %s档，纯插件通信不发言）", "Bag check: queried raid (%s · %s)"),
            BC.RaidName(BC.raid), BC.TierName(BC.tier)))
    else
        R.Print(string.format(L("查药剂：未在团队中，已自检你的背包物资（%s · %s档）", "Bag check: solo self-check (%s · %s)"),
            BC.RaidName(BC.raid), BC.TierName(BC.tier)))
    end
    refreshUI()
    return true, BC.seq
end

-- 团员收到查询后错峰静默回传（战斗中自动跳过）
function BC.Reply(seq, raid, tier)
    if API.inCombat() then return false, "combat" end
    local now = clock()
    if BC.lastReply > 0 and now - BC.lastReply < BC.REPLY_GAP then return false, "cd" end
    BC.lastReply = now
    local mine = BC.BuildMine(raid, tier)
    local payload = BC.EncodeReply(seq, mine)
    return sendAddon(payload), payload
end

function BC.OnAddon(prefix, msg, chan, sender)
    if prefix ~= BC.PREFIX or type(msg) ~= "string" or type(sender) ~= "string" then return false end
    if secret(msg) or secret(sender) then return false end
    local tag = msg:sub(1, 2)
    if tag == "Q|" then
        local seq, raid, tier = msg:match("^Q|(%d+)|([a-z]+)|(%d)$")
        if not seq then return false end
        local me = API.me()
        -- 自己发出的查询已在 Request 里直接算过本地，不重复回发
        if S.Key(sender) == S.Key(me) and tonumber(seq) == BC.seq then return true end
        local delay = 0.1 + (math.random and math.random() * 1.2 or 0.2)
        if C_Timer and C_Timer.After then
            C_Timer.After(delay, function() pcall(BC.Reply, tonumber(seq), raid, tonumber(tier)) end)
        else
            pcall(BC.Reply, tonumber(seq), raid, tonumber(tier))
        end
        return true
    elseif tag == "R|" then
        local dec = BC.DecodeReply(msg)
        if not dec or dec.seq ~= BC.seq then return false end
        local name = R.Short(sender)
        local key = S.Key(name)
        BC.results[key] = {
            key = key, name = name, spec = dec.spec,
            okCnt = dec.okCnt, totCnt = dec.totCnt,
            miss = dec.miss, have = dec.have, at = API.now(),
        }
        refreshUI()
        return true
    end
    return false
end

-- 汇总当前团员列表 + 回应状态：按「缺药 → 齐备 → 未回应」排序
function BC.Report()
    local rows = {}
    local units = API.inGroup() and S.Units() or {}
    local seen = {}
    if #units == 0 then
        local me = API.me()
        local k = me and S.Key(me) or nil
        local r = k and BC.results[k]
        if r then
            rows[1] = { key = k, name = me, cls = r.cls or "WARRIOR", online = true, res = r,
                st = (#r.miss > 0) and "miss" or "ok" }
        end
    else
        for _, u in ipairs(units) do
            local r = BC.results[u.key]
            local st = r and ((#r.miss > 0) and "miss" or "ok") or "none"
            seen[u.key] = true
            rows[#rows + 1] = { key = u.key, name = u.full, cls = u.cls, group = u.group, online = u.online, res = r, st = st }
        end
    end
    local ORD = { miss = 1, ok = 2, none = 3 }
    table.sort(rows, function(a, b)
        if ORD[a.st] ~= ORD[b.st] then return ORD[a.st] < ORD[b.st] end
        if a.st == "miss" and b.st == "miss" and #(a.res.miss) ~= #(b.res.miss) then
            return #(a.res.miss) > #(b.res.miss)
        end
        return tostring(a.name) < tostring(b.name)
    end)
    local okN, missN, noneN = 0, 0, 0
    for _, row in ipairs(rows) do
        if row.st == "ok" then okN = okN + 1
        elseif row.st == "miss" then missN = missN + 1
        else noneN = noneN + 1 end
    end
    return {
        raid = BC.raid, tier = BC.tier, total = #rows,
        responded = okN + missN, ok = okN, miss = missN, none = noneN,
        rows = rows,
    }
end

-- 仅由团长手动点「通报缺药」时发送到团队/小队（绝不带插件名、绝不自动发送）
function BC.PostMissing()
    local now = clock()
    if BC.lastPost > 0 and now - BC.lastPost < BC.POST_GAP then
        local left = math.ceil(BC.POST_GAP - (now - BC.lastPost))
        R.Print(string.format(L("查药剂：%d 秒后再通报", "Bag check: wait %ds to post"), left))
        return false, "cd", left
    end
    local rep = BC.Report()
    if rep.responded == 0 then
        R.Print(L("查药剂：还没有收到检查结果，请先点「发起检查」", "Bag check: click Check first"))
        return false, "empty"
    end
    local parts = {}
    for _, row in ipairs(rep.rows) do
        if row.st == "miss" and row.res and #row.res.miss > 0 then
            local items = {}
            for i = 1, math.min(2, #row.res.miss) do
                local m = row.res.miss[i]
                items[#items + 1] = BC.ItemName(m.id) .. "(" .. m.have .. "/" .. m.need .. ")"
            end
            if #row.res.miss > 2 then items[#items + 1] = L("等", "+") .. #row.res.miss .. L("项", "") end
            parts[#parts + 1] = row.name .. ":" .. table.concat(items, "/")
        end
    end
    local msg
    if #parts == 0 then
        msg = string.format(L("背包药剂检查（%s）：已回应 %d 人全部齐备！", "Bag check (%s): all %d responded are ready!"),
            BC.RaidName(rep.raid), rep.responded)
    else
        msg = string.format(L("背包药剂检查（%s）：齐备 %d，缺药 %d — ", "Bag check (%s): %d ready, %d missing - "),
            BC.RaidName(rep.raid), rep.ok, rep.miss) .. table.concat(parts, "；")
    end
    if #msg > 240 then
        msg = msg:sub(1, 240)
        local i = #msg
        while i > 0 and msg:byte(i) >= 0x80 and msg:byte(i) < 0xC0 do i = i - 1 end
        if i > 0 and msg:byte(i) >= 0xC0 then
            local need = msg:byte(i) >= 0xF0 and 4 or msg:byte(i) >= 0xE0 and 3 or 2
            if #msg - i + 1 < need then msg = msg:sub(1, i - 1) end
        end
    end
    local ch = API.inRaid() and "RAID" or (API.inGroup() and "PARTY" or nil)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if ch and send then
        pcall(send, msg, ch)
        BC.lastPost = now
        return true, msg
    end
    R.Print(msg)
    return true, msg
end

-- 初始化：注册插件消息前缀与监听（不建 OnUpdate）
function BC.Init()
    if BC.inited then return end
    BC.inited = true
    BC.raid = BC.DetectRaid()
    local ci = C_ChatInfo
    if ci and ci.RegisterAddonMessagePrefix then pcall(ci.RegisterAddonMessagePrefix, BC.PREFIX)
    elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, BC.PREFIX) end
    local fr = CreateFrame("Frame")
    BC.frame = fr
    API.regEvents(fr, { "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE" })
    fr:SetScript("OnEvent", function(_, e, a1, a2, a3, a4)
        if e == "CHAT_MSG_ADDON" then
            pcall(BC.OnAddon, a1, a2, a3, a4)
        elseif e == "GROUP_ROSTER_UPDATE" then
            refreshUI()
        end
    end)
end

pcall(BC.Init)
