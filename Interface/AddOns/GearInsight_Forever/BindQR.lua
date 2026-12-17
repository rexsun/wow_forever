-- 10-22 游戏内扫码绑定（无限开服 P0 §2，docs/forever-launch-p0-contract-1022.md）：/gif bind 弹当前角色的二维码
--   内容：https://gearinsight.cn/wow/fv/bind?d=<base64url(JSON{n,rg,gh,cls,lvl,fac,t})>（无填充 =，服务端解码前自己补齐）
--   微信扫 → 网站落地页 / 小程序 pages/forever/fvbind → POST /api/wow/me/fv-chars {via:"qr"}，把角色挂到扫码人的账号
--   字段与 Stats.lua 的 d.bind 记录一致（n = 「名 姓」全名，gh = 16 位 GUID 双哈希）；读不到就现场调 ns.RecordBind
--   ⛔ HOLD：待游戏内 + 小程序端到端验收后才进发行包
local _, ns = ...; ns = _G.GearInsightForever or ns

local BASE = "https://gearinsight.cn/wow/fv/bind?d="

-- 和 Stats.lua 的 hash() 同一算法（那边是局部函数），用来找 d.bind 里当前角色那条
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return string.format("%08x", h)
end

-- ---------- base64url（无填充；纯算术，不依赖 bit 库）----------
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function b64url(s)
    local out, n = {}, #s
    for i = 1, n, 3 do
        local a, b, c = s:byte(i, i + 2)
        local v = a * 65536 + (b or 0) * 256 + (c or 0)
        local k = (c and 4) or (b and 3) or 2
        for j = 1, k do
            local idx = math.floor(v / 2 ^ (6 * (4 - j))) % 64
            out[#out + 1] = B64:sub(idx + 1, idx + 1)
        end
    end
    return table.concat(out)
end
ns.B64Url = b64url

-- ---------- 最小 JSON（固定键序；字符串原样 UTF-8，只转义 " \ 和控制字符）----------
local function jstr(s)
    s = tostring(s or "")
    -- ⛔ 别用 %c：它随 C 库 locale 变，Windows 1252 下会把 0x81/0x8D… 这些汉字的续字节当控制字符转义掉，中文名就坏了
    s = s:gsub('[%z\1-\31"\\]', function(ch)
        if ch == '"' then return '\\"' end
        if ch == "\\" then return "\\\\" end
        return string.format("\\u%04x", ch:byte())
    end)
    return '"' .. s .. '"'
end
local function json(obj, keys)
    local parts = {}
    for _, k in ipairs(keys) do
        local v = obj[k]
        if v ~= nil then
            parts[#parts + 1] = jstr(k) .. ":" .. (type(v) == "number" and string.format("%d", v) or jstr(v))
        end
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

-- 当前角色的 bind 记录：先查 d.bind，没有就现场 RecordBind 一次
function ns.BindRecord()
    local guid = UnitGUID and UnitGUID("player")
    if not guid or ns.Secret(guid) then return nil end
    local key = hash(guid)
    local d = ns.db or {}
    local rec = type(d.bind) == "table" and d.bind[key]
    if not rec and ns.RecordBind then
        local c = (ns.CurrentChar and ns.CurrentChar()) or {}   -- CurrentChar 自己也会顺手 RecordBind
        rec = type(d.bind) == "table" and d.bind[key]
        if not rec then
            pcall(ns.RecordBind, guid, c)
            rec = type(d.bind) == "table" and d.bind[key]
        end
    end
    if not rec or type(rec.n) ~= "string" or rec.n == "" or ns.Secret(rec.n) then return nil end
    return rec
end

-- 拼绑定网址；超长逐步降级：全字段 → 去 t → 去 fac/t → 只留 n/rg/gh/lvl（保证二维码版本 ≤ QR.MAX_VERSION）
local STEPS = {
    { "n", "rg", "gh", "cls", "lvl", "fac", "t" },
    { "n", "rg", "gh", "cls", "lvl", "fac" },
    { "n", "rg", "gh", "cls", "lvl" },
    { "n", "rg", "gh", "lvl" },
}
function ns.BindURL(opt)
    opt = opt or {}
    local rec = ns.BindRecord()
    if not rec then return nil end
    local lvl = UnitLevel and UnitLevel("player")
    if not lvl or ns.Secret(lvl) then lvl = rec.lvl end
    local obj = { n = rec.n, rg = rec.rg or "cn", gh = rec.gh or "", cls = rec.cls or "", lvl = tonumber(lvl) or 0,
        fac = rec.fac or "", t = time and time() or nil }
    local cap = opt.cap or (ns.QR and ns.QR.ByteCapacity(ns.QR.MAX_VERSION, "M")) or 0
    for _, keys in ipairs(STEPS) do
        local url = BASE .. b64url(json(obj, keys))
        if #url <= cap then return url end
    end
    return nil
end

function ns.ShowBindQR()
    local url = ns.BindURL()
    if not url then
        ns.Print(ns.L("读不到角色名，进游戏后再试", "Can't read your character name yet, try again in game"))
        return
    end
    ns.ShowQR(ns.L("绑定角色", "Link character"),
        ns.L("用微信扫一扫，把这个角色挂到你的 GearInsight 账号\n（网站 / 小程序同一个）",
            "Scan with WeChat to link this character to your GearInsight account\n(same account for site and mini program)"),
        url, "M")
end

ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.bind = ns.ShowBindQR
ns.ExtraSlash["绑定"] = ns.ShowBindQR
