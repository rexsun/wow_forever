-- HOLD：12-01 扫码同步角色（用户「扫码直接把人物装备同步过去」「手机号必须有，且经过验证」「必须跟小程序绑定」）
--   「公会 → 找团报名」子页签的「扫码同步角色」按钮 → 弹二维码，微信扫一扫 → 角色（全名「名 姓」）+ 装备（含附魔）+ 专业等级 + 天赋点数
--   同步到扫码人的 GearInsight 账号（网站 wow_fv_qrsync.py：落地页 → 小程序认领；必须已在小程序验证手机号），
--   排团调研页 / 团本报名页直接用，不用再复制粘贴链接。
-- 码的内容（网站 services/dashboard/wow_fv_qrsync.py 文件头有完整说明，两端对拍 scripts/gi_forever_qrsync_test.py）：
--   https://gearinsight.cn/wow/fv/bind?d=<D>&s=<S>
--   D = base64url(JSON{n, rg, gh, cls, lvl, fac, t})（同 /gif bind 的 BindQR.lua）
--   S = 1.<装备>.<专业>.<天赋>.<插件版本>.<校验>：装备 17 格按 SLOTS 顺序「-」连，每格 <物品 base36>[_<附魔 base36>]；
--       专业 <PROFS 下标 base36 一位><等级 base36>[_<上限 base36>]；天赋三系 base36「-」连；版本「.」换「_」；
--       校验 = djb（h*33+字节）% 2^24 的 %06x，算 D .. "." .. S 去掉最后一段
-- 为什么不放整条 GIFP1：2000+ 字符，二维码最大只到 13 版（L 纠错 425 字节）；插件不能联网，也放不了 token。配方不带（量大），要配方照旧「复制角色链接」。
-- ⛔ 只带玩家自己；不联网、不自动发言。放公会子插件（按需加载）：内核内存没余量。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = ns.L

local QS = {}
ns.GuildQRSync = QS

QS.BASE = "https://gearinsight.cn/wow/fv/bind?d="
QS.SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
-- ⛔ 顺序 = 网站 wow_guild_recipes.PROF_KEYS（下标就是码里的专业编号），两端一起改
QS.PROFS = { "alchemy", "blacksmithing", "enchanting", "engineering", "leatherworking", "tailoring", "jewelcrafting", "inscription",
    "mining", "herbalism", "skinning", "cooking", "firstaid", "fishing" }

local function try(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if r[1] then return unpack(r, 2) end
end
local function secret(v) return ns.Secret and ns.Secret(v) or false end

local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n < 0 then n = 0 end
    local s = ""
    repeat
        local d = n % 36
        s = B36:sub(d + 1, d + 1) .. s
        n = math.floor(n / 36)
    until n == 0
    return s
end
QS.B36 = b36

function QS.Checksum(s)
    local h = 5381
    s = tostring(s or "")
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 16777216 end
    return string.format("%06x", h)
end

-- ---------- 身份（同 BindQR.lua / Stats.lua 的 d.bind 记录；BindQR 在资讯子插件且 HOLD，这里自己读）----------
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return string.format("%08x", h)
end

function QS.Record()
    if ns.BindRecord then
        local r = try(ns.BindRecord)
        if r then return r end
    end
    local guid = try(UnitGUID, "player")
    if not guid or secret(guid) then return nil end
    local key = hash(guid)
    local d = ns.db or {}
    local rec = type(d.bind) == "table" and d.bind[key]
    if not rec and ns.RecordBind then
        local c = (ns.CurrentChar and try(ns.CurrentChar)) or {}
        rec = type(d.bind) == "table" and d.bind[key]
        if not rec then
            pcall(ns.RecordBind, guid, c)
            rec = type(d.bind) == "table" and d.bind[key]
        end
    end
    if not rec or type(rec.n) ~= "string" or rec.n == "" or secret(rec.n) then return nil end
    return rec
end

local function jstr(s)
    s = tostring(s or "")
    -- ⛔ 别用 %c（随 C 库 locale 变，会把汉字续字节当控制字符）—— 同 BindQR.lua
    s = s:gsub('[%z\1-\31"\\]', function(ch)
        if ch == '"' then return '\\"' end
        if ch == "\\" then return "\\\\" end
        return string.format("\\u%04x", ch:byte())
    end)
    return '"' .. s .. '"'
end

-- 12-08 扫码绑定：D 段带明文公会名 gn（可选键，老服务端忽略；服务端按它判断在会 + 进花名册）
local function guildName()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return nil end
    local ok, name = pcall(GetGuildInfo, "player")
    if not ok or type(name) ~= "string" or name == "" or secret(name) then return nil end
    return name
end
QS.GuildName = guildName

local function identity(rec, withT, withGn)
    local _, cls = try(UnitClass, "player")
    if type(cls) ~= "string" or secret(cls) then cls = rec.cls or "" end
    local lvl = try(UnitLevel, "player")
    if not lvl or secret(lvl) then lvl = rec.lvl end
    local fac = tostring(rec.fac or ""):sub(1, 1):upper()
    local parts = {
        '"n":' .. jstr(rec.n), '"rg":' .. jstr(rec.rg or "cn"), '"gh":' .. jstr(rec.gh or ""), '"cls":' .. jstr(cls),
        '"lvl":' .. string.format("%d", tonumber(lvl) or 0),
    }
    if fac == "A" or fac == "H" then parts[#parts + 1] = '"fac":' .. jstr(fac) end
    if withT and time then parts[#parts + 1] = '"t":' .. string.format("%d", time()) end
    local gn = withGn and guildName() or nil
    if gn then parts[#parts + 1] = '"gn":' .. jstr(gn) end
    return "{" .. table.concat(parts, ",") .. "}"
end

-- ---------- 装备 / 专业 / 天赋 / 版本 → S 的前五段 ----------
function QS.Gear(g, ge, withEnch)
    local id, en = {}, {}
    for _, x in ipairs(type(g) == "table" and g or {}) do id[tonumber(x[1]) or 0] = tonumber(x[2]) end
    if withEnch then for _, x in ipairs(type(ge) == "table" and ge or {}) do en[tonumber(x[1]) or 0] = tonumber(x[2]) end end
    local toks = {}
    for i, s in ipairs(QS.SLOTS) do
        local v = id[s]
        if v and v > 0 then
            toks[i] = b36(v) .. ((en[s] and en[s] > 0) and ("_" .. b36(en[s])) or "")
        else
            toks[i] = ""
        end
    end
    local n = #QS.SLOTS
    while n > 0 and toks[n] == "" do toks[n] = nil; n = n - 1 end
    return table.concat(toks, "-", 1, n)
end

function QS.Profs(pr, withMax)
    local idx = {}
    for i, k in ipairs(QS.PROFS) do idx[k] = i - 1 end
    local toks, seen = {}, {}
    for _, x in ipairs(type(pr) == "table" and pr or {}) do
        local k, r, m = x[1], tonumber(x[2]), tonumber(x[3])
        if idx[k] and r and not seen[k] then
            seen[k] = true
            toks[#toks + 1] = b36(idx[k]) .. b36(r) .. ((withMax and m and m > 0) and ("_" .. b36(m)) or "")
        end
    end
    return table.concat(toks, "-")
end

local function ptsStr(t)
    local p = type(t) == "table" and t.pts
    if type(p) ~= "table" then return "" end
    local a, b, c = tonumber(p[1]) or 0, tonumber(p[2]) or 0, tonumber(p[3]) or 0
    if a + b + c <= 0 then return "" end
    return b36(a) .. "-" .. b36(b) .. "-" .. b36(c)
end

local function avStr(av)
    av = tostring(av or ""):match("^(%d+[%d%.]*)") or ""
    return (av:gsub("%.$", ""):gsub("%.", "_"))
end

-- 拼网址；超长逐步降级：全带 → 去 t → 专业去上限 → 去版本 → 去天赋 → 去附魔；都放不下 → nil
QS.STEPS = {
    { t = true, max = true, av = true, pts = true, ench = true },
    { t = false, max = true, av = true, pts = true, ench = true },
    { t = false, max = false, av = true, pts = true, ench = true },
    { t = false, max = false, av = false, pts = true, ench = true },
    { t = false, max = false, av = false, pts = false, ench = true },
    { t = false, max = false, av = false, pts = false, ench = false },
    { t = false, max = false, av = false, pts = false, ench = false, nogn = true },   -- 12-08 最后才舍公会名
}

function QS.Build(doc, rec, cap)
    for i, st in ipairs(QS.STEPS) do
        local d = ns.B64url(identity(rec, st.t, not st.nogn))
        local body = table.concat({ "1", QS.Gear(doc.g, doc.ge, st.ench), QS.Profs(doc.pr, st.max),
            st.pts and ptsStr(doc.t) or "", st.av and avStr(doc.av) or "" }, ".")
        local url = QS.BASE .. d .. "&s=" .. body .. "." .. QS.Checksum(d .. "." .. body)
        if #url <= cap then return url, i end
    end
    return nil
end

-- 返回 网址, 纠错级别（"M" 放得下就 M，否则 L）, 降级到第几步；出错返回 nil, 原因
function QS.URL()
    local rec = QS.Record()
    if not rec then return nil, "noname" end
    local R = ns.GuildRaid and ns.GuildRaid.Report and ns.GuildRaid.Report() or ns.Report   -- 12-07「我的升级报告」关着也能用（GuildRaid.lua GR.Report）
    local build = R and R.Build   -- 占位表：读字段时才加载资讯子插件
    if type(build) ~= "function" then return nil, "noreport" end
    local ok, doc = pcall(build)
    if not ok or type(doc) ~= "table" then return nil, tostring(doc) end
    local QR = ns.QR
    if not (QR and QR.ByteCapacity and ns.B64url) then return nil, "noqr" end
    local url, step = QS.Build(doc, rec, QR.ByteCapacity(QR.MAX_VERSION, "L"))
    if not url then return nil, "toolong" end
    local ecl = (#url <= QR.ByteCapacity(QR.MAX_VERSION, "M")) and "M" or "L"
    QS.last = { len = #url, ecl = ecl, step = step, n = type(doc.g) == "table" and #doc.g or 0 }
    return url, ecl, step
end

function QS.Show()
    local url, ecl = QS.URL()
    if not url then
        if ecl == "noname" then
            ns.Print(L("读不到角色名，进游戏后再试", "Can't read your character name yet, try again in game"))
        elseif ecl == "noreport" then
            ns.Print(L("扫码同步要用到资讯模块（GearInsight_Forever_Info）里的角色读取，没能加载上：请重新安装插件。",
                "Scan-to-sync needs GearInsight_Forever_Info, which couldn't be loaded. Please reinstall the addon."))
        else
            ns.Print(L("生成同步二维码出错：", "Couldn't build the sync QR code: ") .. tostring(ecl))
        end
        return nil
    end
    if ns.ShowQR then
        ns.ShowQR(L("扫码绑定角色", "Scan to bind character"),
            L("微信扫一扫，打开 GearInsight 小程序，点「验证手机号并绑定」\n角色、装备、专业一次绑好，公会自动认出你",
                "Scan with WeChat, open the GearInsight mini program and tap \"Verify phone & bind\"\nyour character, gear and professions are bound and your guild recognizes you"),
            url, ecl)
    end
    return url
end
