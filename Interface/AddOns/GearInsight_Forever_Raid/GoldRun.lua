-- 无限「团本」页签：金团账本（12-09，HOLD）—— 记录 + 算账 + 导出串（到网站上传）
-- 用户 12-09：「金团表格上传记录功能，上传的时候进网站勾选说明，知晓并同意，数据供公会自查询和统计数据，不用于任何商业目的」
--   · 一场 = 拍卖成交（物品 + 买家「名 姓」+ 金额）+ 支出（名目 + 金额，如补贴 / 团长工资）+ 分金名单（每人份数，默认全团每人 1 份）
--   · 算账：总收入 = 成交合计；总支出 = 支出合计；每份 = floor((总收入 − 总支出) / 份数合计)；每人 = floor(每份 × 他的份数)；金额单位金，整数（铜 / 银舍去）
--   · 待拍物品：可选从团队拾取消息（CHAT_MSG_LOOT，紫色及以上）自动列出来，⛔ 只列、不定价；团长点一下填进表单
--   · 上传：⛔ 插件不联网、不走更新器 —— 只生成导出串，玩家复制到网站 https://gearinsight.cn/wow/forever/goldrun/upload 粘贴、勾选知晓并同意后提交
--     导出串格式见 docs/forever-goldrun-format.md（网站按它解析，⛔ 一字不差；改格式要先改文档 + 网站 + 版本号 GIGR2）
--   · ⛔ 不在团队频道自动发言：「发到团队」按钮默认关（设置里打开才出），只在玩家点时发结算汇总，文字不带插件名
--   · ⛔ 不打分、不排名、不按花费给人排序：成交按录入顺序、分金名单按录入顺序，不出「谁花得最多」
-- 存档：ns.db.goldRun（GearInsightForeverDB 是账号级存档 → 同账号不同角色当团长记的都在一个列表；每场记团长名 l），最多留 GR.KEEP 场
--   ns.db.goldRun = { on, post, loot（三个设置，内核 RaidStub.lua 常驻），cur = 当前这场的 id, runs = { 场, … 新的在前 } }
--   场 = { id, at（开始时间）, d = "YYYYMMDD", z = 副本 instanceID, zn = 副本名, g = 公会名, r = 服务器, l = 团长「名 姓」,
--          items = { { id = itemID, b = 买家, gold } }, spend = { { n = 名目, gold } }, ppl = { { n = 「名 姓」, s = 份数 } }, pending = { { id, link } } }
--   12-10 从 BGNext 导入的场（GoldRunBGN.lua）多几个键：src = "bgn", srcKey（同一份账再导 = 覆盖）, inc = { { n, gold } }（其他收入）, nfix（分钱人数）
--     ns.db.goldRun.bgn = 设置「允许从 BGNext 导入」（nil = 开）
local _, ns = ...; ns = _G.GearInsightForever or ns
local API = ns.Raid.API
local L = function(a, b) return ns.L(a, b) end
local C = function(a, b) return ns.ChatL and ns.ChatL(a, b) or a end

local GR = {}
ns.GoldRun = GR
GR.KEEP = 20
GR.PENDING_MAX = 40
GR.POST_CD = 10
GR.URL = "https://gearinsight.cn/wow/forever/goldrun/upload"
GR.URL_APP = "https://gearinsight.app/wow/forever/goldrun/upload"
GR.VER = "GIGR1"

local short = ns.Raid.Short
local function pass(ok, ...) if ok then return ... end end
local function call(f, ...) if type(f) ~= "function" then return nil end return pass(pcall(f, ...)) end
local function clean(v) if v == nil or (ns.Secret and ns.Secret(v)) then return nil end return v end

function GR.DB()
    local d = ns.db.goldRun
    if type(d) ~= "table" then d = {}; ns.db.goldRun = d end
    d.runs = type(d.runs) == "table" and d.runs or {}
    return d
end
function GR.On() return GR.DB().on ~= false end
function GR.Opt(k)
    local d = GR.DB()
    if k == "post" then return d.post == true end
    if k == "loot" then return d.loot ~= false end
    if k == "bgn" then return d.bgn ~= false end
    return d[k]
end

-- 金额：「1234」「1,234」「1234g」「1234金」「12.9」→ 整数金（舍去小数）；空 / 负数 / 读不出 → nil
function GR.Gold(v)
    if type(v) == "number" then return v >= 0 and math.floor(v) or nil end
    v = tostring(v or ""):gsub("[,，%s]", ""):gsub("[gG金]$", "")
    local n = tonumber(v)
    if not n or n < 0 then return nil end
    return math.floor(n)
end
-- 份数：0 ~ 99，按 0.5 取整（半份）；读不出 → nil
function GR.Shares(v)
    local n = tonumber(v)
    if not n or n < 0 then return nil end
    n = math.floor(n * 2 + 0.5) / 2
    if n > 99 then n = 99 end
    return n
end
function GR.FmtShares(s)
    s = tonumber(s) or 0
    if s == math.floor(s) then return string.format("%d", s) end
    return (string.format("%.2f", s):gsub("0+$", ""):gsub("%.$", ""))
end

-- ---------- 场次 ----------
function GR.Runs() return GR.DB().runs end
function GR.Find(id) for i, r in ipairs(GR.DB().runs) do if r.id == id then return r, i end end end
function GR.Cur() local d = GR.DB(); return d.cur and GR.Find(d.cur) or nil end
function GR.Select(id) local d = GR.DB(); if GR.Find(id) then d.cur = id end; return GR.Cur() end

-- 队里的人（全名，去服务器）；没组队 = 只有自己
local function groupNames()
    local out, lead = {}, nil
    if API.inRaid() then
        local n = tonumber(clean(call(GetNumGroupMembers))) or 0
        for i = 1, math.min(n, 40) do
            local name, rank = call(GetRaidRosterInfo, i)
            name = clean(name)
            if type(name) == "string" and name ~= "" then
                out[#out + 1] = short(name)
                if clean(rank) == 2 then lead = short(name) end
            end
        end
    elseif API.inGroup() then
        for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
            if u == "player" or clean(call(UnitExists, u)) then
                local n = clean(call(GetUnitName, u, true)) or clean(call(UnitName, u))
                if type(n) == "string" and n ~= "" then
                    out[#out + 1] = short(n)
                    if clean(call(UnitIsGroupLeader, u)) then lead = short(n) end
                end
            end
        end
    end
    if #out == 0 then out[1] = API.me() end
    return out, lead
end
GR.GroupNames = groupNames

function GR.Start()
    local d = GR.DB()
    local zn, it, _, _, _, _, _, iid = call(GetInstanceInfo)
    local names, lead = groupNames()
    local now = API.now()
    local id = now
    while GR.Find(id) do id = id + 1 end
    local run = { id = id, at = now, d = (date or os.date)("%Y%m%d", now),
        z = (it == "raid" or it == "party") and tonumber(clean(iid)) or 0,
        zn = (it == "raid" or it == "party") and clean(zn) or "", g = clean(call(GetGuildInfo, "player")) or "", r = clean(call(GetRealmName)) or "",
        l = lead or API.me(), items = {}, spend = {}, ppl = {}, pending = {} }
    for _, n in ipairs(names) do run.ppl[#run.ppl + 1] = { n = n, s = 1 } end
    table.insert(d.runs, 1, run)
    while #d.runs > GR.KEEP do table.remove(d.runs) end
    d.cur = id
    return run
end

function GR.Delete(id)
    local d = GR.DB()
    local _, i = GR.Find(id)
    if i then table.remove(d.runs, i) end
    if d.cur == id then d.cur = d.runs[1] and d.runs[1].id or nil end
end

-- 刷新人员：队里新来的人补进分金名单（1 份）；已有的不动（改过的份数不丢）；返回补进来几个
function GR.SyncMembers(run)
    run = run or GR.Cur()
    if not run then return 0 end
    local have, added = {}, 0
    for _, p in ipairs(run.ppl) do have[p.n] = true end
    for _, n in ipairs((groupNames())) do
        if not have[n] then run.ppl[#run.ppl + 1] = { n = n, s = 1 }; have[n] = true; added = added + 1 end
    end
    return added
end

-- ---------- 行：成交 / 支出 / 分金 ----------
-- itemID：数字 / 「item:123」/ 物品链接
function GR.ItemID(v)
    if type(v) == "number" then return v > 0 and math.floor(v) or nil end
    v = tostring(v or "")
    local id = tonumber(v:match("item:(%d+)") or v:match("^%s*(%d+)%s*$"))
    return id and id > 0 and id or nil
end
-- 加一行成交（i 给了 = 改第 i 行）；返回行 或 nil, 原因
function GR.SetItem(run, i, item, buyer, gold)
    run = run or GR.Cur()
    if not run then return nil, "norun" end
    local id, g = GR.ItemID(item), GR.Gold(gold)
    buyer = short((tostring(buyer or ""):gsub("^%s+", ""):gsub("%s+$", "")))
    if not id then return nil, "item" end
    if buyer == "" then return nil, "buyer" end
    if not g then return nil, "gold" end
    local row = { id = id, b = buyer, gold = g }
    if i and run.items[i] then run.items[i] = row else run.items[#run.items + 1] = row end
    -- 从待拍里拿的：拍掉一件就从待拍里划掉一件
    for k, p in ipairs(run.pending or {}) do if p.id == id then table.remove(run.pending, k); break end end
    return row
end
function GR.DelItem(run, i) run = run or GR.Cur(); if run and run.items[i] then table.remove(run.items, i); return true end end
function GR.SetSpend(run, i, name, gold)
    run = run or GR.Cur()
    if not run then return nil, "norun" end
    name = (tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    local g = GR.Gold(gold)
    if name == "" then return nil, "name" end
    if not g then return nil, "gold" end
    local row = { n = name, gold = g }
    if i and run.spend[i] then run.spend[i] = row else run.spend[#run.spend + 1] = row end
    return row
end
function GR.DelSpend(run, i) run = run or GR.Cur(); if run and run.spend[i] then table.remove(run.spend, i); return true end end
function GR.SetPerson(run, name, s)
    run = run or GR.Cur()
    if not run then return nil, "norun" end
    name = short((tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")))
    s = GR.Shares(s)
    if name == "" then return nil, "name" end
    if not s then return nil, "shares" end
    for _, p in ipairs(run.ppl) do if p.n == name then p.s = s; return p end end
    local p = { n = name, s = s }
    run.ppl[#run.ppl + 1] = p
    return p
end
function GR.DelPerson(run, i) run = run or GR.Cur(); if run and run.ppl[i] then table.remove(run.ppl, i); return true end end

-- ---------- 算账 ----------
function GR.Calc(run)
    run = run or GR.Cur()
    local r = { t = 0, c = 0, net = 0, n = 0, p = 0, pay = {} }
    if not run then return r end
    for _, x in ipairs(run.items) do r.t = r.t + (tonumber(x.gold) or 0) end
    -- 12-10 从 BGNext 导入的场：杂项 / 罚款里没物品的收入（run.inc）计入总收入；分金名单空着时按它记的分钱人数（run.nfix）算每份
    for _, x in ipairs(run.inc or {}) do r.t = r.t + (tonumber(x.gold) or 0) end
    for _, x in ipairs(run.spend) do r.c = r.c + (tonumber(x.gold) or 0) end
    for _, x in ipairs(run.ppl) do r.n = r.n + (tonumber(x.s) or 0) end
    if #run.ppl == 0 and tonumber(run.nfix) and run.nfix > 0 then r.n = GR.Shares(run.nfix) or 0 end
    r.net = math.max(0, r.t - r.c)
    r.p = r.n > 0 and math.floor(r.net / r.n) or 0
    for _, x in ipairs(run.ppl) do r.pay[#r.pay + 1] = { n = x.n, s = x.s, gold = math.floor(r.p * (tonumber(x.s) or 0)) } end
    return r
end

-- ---------- 导出串（docs/forever-goldrun-format.md）----------
-- 字段里的 % ; ~ | , = 和换行 → %XX（大写十六进制，按 UTF-8 字节；这几个都是单字节）
function GR.Enc(s) return (tostring(s or ""):gsub("[%%;~|,=\r\n]", function(ch) return string.format("%%%02X", ch:byte()) end)) end

-- CRC32（IEEE 802.3，多项式 0xEDB88320，初值 / 末异或 0xFFFFFFFF = zlib.crc32）；纯算术（不依赖 bit 库，两个客户端结果一致）
local CRC
local function bxor(a, b)
    local r, p = 0, 1
    for _ = 1, 32 do
        local x, y = a % 2, b % 2
        if x ~= y then r = r + p end
        a, b, p = (a - x) / 2, (b - y) / 2, p * 2
        if a == 0 and b == 0 then break end
    end
    return r
end
function GR.CRC32(s)
    if not CRC then
        CRC = {}
        for i = 0, 255 do
            local c = i
            for _ = 1, 8 do
                if c % 2 == 1 then c = bxor(math.floor(c / 2), 0xEDB88320) else c = math.floor(c / 2) end
            end
            CRC[i] = c
        end
    end
    local crc = 0xFFFFFFFF
    for i = 1, #s do
        crc = bxor(CRC[bxor(crc % 256, s:byte(i))], math.floor(crc / 256))
    end
    return bxor(crc, 0xFFFFFFFF)
end

function GR.Export(run)
    run = run or GR.Cur()
    if not run then return nil end
    local E, r = GR.Enc, GR.Calc(run)
    local head = { GR.VER, "d=" .. E(run.d), "z=" .. tostring(tonumber(run.z) or 0), "zn=" .. E(run.zn), "g=" .. E(run.g), "r=" .. E(run.r),
        "l=" .. E(run.l), "n=" .. GR.FmtShares(r.n), "t=" .. r.t, "c=" .. r.c, "p=" .. r.p }
    local I, P, S = {}, {}, {}
    for _, x in ipairs(run.items) do I[#I + 1] = tostring(x.id) .. "," .. E(x.b) .. "," .. tostring(x.gold) end
    for _, x in ipairs(r.pay) do P[#P + 1] = E(x.n) .. "," .. GR.FmtShares(x.s) .. "," .. tostring(x.gold) end
    for _, x in ipairs(run.spend) do S[#S + 1] = E(x.n) .. "," .. tostring(x.gold) end
    local body = table.concat(head, ";") .. "~I:" .. table.concat(I, "|") .. "~P:" .. table.concat(P, "|") .. "~S:" .. table.concat(S, "|")
    return body .. "~K:" .. string.format("%08X", GR.CRC32(body))
end

-- ---------- 待拍物品（团队拾取消息；只列，不定价）----------
local function epicLink(msg)
    if type(msg) ~= "string" or (ns.Secret and ns.Secret(msg)) then return nil end
    if not (msg:find("cffa335ee", 1, true) or msg:find("cffff8000", 1, true) or msg:find("IQ4:", 1, true) or msg:find("IQ5:", 1, true)) then return nil end
    local link = msg:match("(|c[^|]*|Hitem:[^|]+|h[^|]*|h|r)") or msg:match("(|Hitem:[^|]+|h[^|]*|h)")
    local id = link and GR.ItemID(link)
    return id, link
end
function GR.OnLoot(msg)
    if not (GR.On() and GR.Opt("loot") and API.inRaid()) then return end
    local run = GR.Cur()
    if not run or (run.at and API.now() - run.at > 12 * 3600) then return end
    local id, link = epicLink(msg)
    if not id then return end
    run.pending = run.pending or {}
    table.insert(run.pending, 1, { id = id, link = link })
    while #run.pending > GR.PENDING_MAX do table.remove(run.pending) end
    if ns.Raid.Page and ns.Raid.Page.Refresh then pcall(ns.Raid.Page.Refresh) end
end

-- ---------- 发到团队（⛔ 默认关；只在点按钮那一下；不带插件名）----------
function GR.PostText(run)
    local r = GR.Calc(run)
    return string.format(C("金团结算：总收入 %d 金，支出 %d 金，共 %s 份，每份 %d 金", "Gold run: income %dg, costs %dg, %s shares, %dg per share"),
        r.t, r.c, GR.FmtShares(r.n), r.p)
end
function GR.Post(run)
    run = run or GR.Cur()
    if not (GR.On() and GR.Opt("post")) then return false, "off" end
    if not run then return false, "norun" end
    if not API.inGroup() then return false, "nogroup" end
    local now = API.now()
    if now - (GR.lastPost or -999) < GR.POST_CD then return false, "cd" end
    local ok = pcall(SendChatMessage, GR.PostText(run), API.inRaid() and "RAID" or "PARTY")
    GR.lastPost = now
    return ok
end

function GR.Init()
    GR.DB()
    local fr = CreateFrame("Frame")
    GR.frame = fr
    API.regEvents(fr, { "CHAT_MSG_LOOT" })
    fr:SetScript("OnEvent", function(_, _, msg) pcall(GR.OnLoot, msg) end)
end
