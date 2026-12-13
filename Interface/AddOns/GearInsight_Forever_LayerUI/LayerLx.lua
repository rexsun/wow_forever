-- 位面名单（12-01，HOLD）：数据包 GIF_PACK.lx = { [角色名双哈希] = 截止 time() 秒 }，由服务端下发（更新器同步 DataPack.lua）
--   在名单里且没过截止：公会外换层额度不限（LC.Unlimited）· 一轮最多请 5 位帮手（LC.ChainMax）· 求助 R 带 px=1，
--   帮手这边核对名单后把这条求助排在前面（主插件 LayerHop.lua 弹框比较 p.pr，没有 pr 时照旧比 hn）
--   ⛔ 名单里只有哈希，不带角色名；没有数据包 / 没有 lx 字段 = 什么都不变
--   哈希口径（服务端 wow_layer_max.pack_hash 同一算法）：s = "lx1|" .. 全名去 ASCII 空白 .. ASCII 小写；djb(5381,*33) .. (7,*31)，各 8 位 hex
local _, ns = ...; ns = _G.GearInsightForever or ns
local LY, LH, LC = ns.Layer, ns.LayerHop, ns.LayerCredit
if not (LY and LH and LC) then return end
local LX = {}
ns.LayerLx = LX
local function L(cn, en) return ns.L(cn, en) end
local function secret(v) return ns.Secret and ns.Secret(v) end
local function wall() return (time and time()) or 0 end

local function h32(s, seed, mul)
    local v = seed
    for i = 1, #s do v = (v * mul + s:byte(i)) % 4294967296 end
    return string.format("%08x", v)
end
function LX.Key(name)
    if type(name) ~= "string" or name == "" or secret(name) then return nil end
    -- 只动 ASCII：%s / lower() 在部分客户端区域设置下会碰中文的 UTF-8 字节
    local s = (name:gsub("%-.*$", "")):gsub("[ \t\r\n\f\v]", ""):gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)
    if s == "" then return nil end
    s = "lx1|" .. s
    return h32(s, 5381, 33) .. h32(s, 7, 31)
end
local function list()
    local p = rawget(_G, "GIF_PACK")
    return type(p) == "table" and type(p.lx) == "table" and p.lx or nil
end
-- 这个名字在名单里 → 截止秒数；否则 nil
local memo = {}
-- 12-01 用户「打包到插件里，设置个地方可以根据ID来放行」：插件自带名单 ns.LayerLxBuiltin（LayerLxData.lua，data/forever_layer_lx_builtin.json 生成）
--   没装更新器（拿不到数据包）的买家也生效；两份名单取到期晚的
function LX.Until(name)
    local t, b = list(), ns.LayerLxBuiltin
    if not t and type(b) ~= "table" then return nil end
    local k = memo[name]
    if k == nil then k = LX.Key(name) or false; memo[name] = k end
    if not k then return nil end
    local e1, e2 = t and tonumber(t[k]) or 0, type(b) == "table" and tonumber(b[k]) or 0
    local e = e1 > e2 and e1 or e2
    return e > wall() and e or nil
end
function LX.On(name) return LX.Until(name) ~= nil end

-- 自己的全名「名 姓」（同 Stats.lua RecordBind：UnitFullName 第二个返回值不是服务器名 = 姓）
local myName
function LX.MyName()
    if myName then return myName end
    if not UnitFullName then return nil end
    local a, b = UnitFullName("player")
    if type(a) ~= "string" or a == "" or secret(a) or (b and secret(b)) then return nil end
    local norm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
    myName = (b and b ~= "" and b ~= norm) and (a .. " " .. b) or a
    return myName
end
function LX.Self()
    if ns.db and ns.db.layer and ns.db.layer.asOther then return nil end   -- 同 LC.Unlimited 的测试开关
    local n = LX.MyName()
    return n and LX.Until(n) or nil
end

-- ---------- 包住 LayerCredit（只包我们自己的函数表字段）----------
LC._lxUnl0 = LC._lxUnl0 or LC.Unlimited
LC.Unlimited = function() return LX.Self() ~= nil or LC._lxUnl0() end
LC._lxChain0 = LC._lxChain0 or LC.ChainMax
LC.ChainMax = function() if LX.Self() then return 5 end; return LC._lxChain0() end
LC._lxLines0 = LC._lxLines0 or LC.Lines
LC.Lines = function()
    local e = LX.Self()
    if not e or (LY.InGIGuild and LY.InGIGuild() == true) then return LC._lxLines0() end
    return "|cff33ff66" .. string.format(L("公会外换层：不限次数 · 求助优先（到 %s）", "Out-of-guild moves: unlimited - priority (until %s)"), date("%Y-%m-%d", e)) .. "|r",
        string.format(L("你累计帮过别人 %d 次（求助时对方会看到）· 帮别人拉一次照样记一笔", "You've helped others %d times (shown when you ask)"), LC.State().n)
end
-- 12-02 用户「增加优先被组的算法，位面名单优先于 Gearinsight 公会、公会优先于普通用户」：帮手这边给每条求助分档
--   2 = 名单里（px=1 且帮手自己核对过名单）/ 1 = Gearinsight 公会（求助带 gg=1，或从公会频道来且我也在 Gearinsight）/ 0 = 其他
--   弹框：档 * 100000 + 帮过几次 排（正弹着的高档不会被低档顶掉）；自动拉：按档晚一点再拉（LX.LAG 秒），同时来几条求助时高档先被拉走
LX.LAG = { [0] = 1.6, [1] = 0.8, [2] = 0 }
-- 求助 R：自己在名单里 → px=1（帮手那边还要自己核对名单，不只看这个字段）；在 Gearinsight 公会 → gg=1
LY._lxEnc0 = LY._lxEnc0 or LY.Encode
LY.Encode = function(kind, t)
    if kind == "R" and type(t) == "table" then
        if t.px == nil and LX.Self() then t.px = 1 end
        if t.gg == nil and LY.InGIGuild and LY.InGIGuild() == true then t.gg = 1 end
    end
    return LY._lxEnc0(kind, t)
end
-- 帮手：R 里建好弹框记录后会立刻（或延时）调 LH.AutoInvite / LH.ShowPopup，所以先在 tier 里记下档位（公会 + 频道各来一份取高的）
local tier, tierN, lagged = {}, 0, {}
function LX.Tier(n) return tier[n] or 0 end
local R0 = LY.handlers.R
if R0 then
    LY.handlers.R = function(t, s, via, sender)
        if type(t) == "table" and t.n then
            local v = (t.px == "1" and (LX.On(sender) or LX.On(s))) and 2
                or (t.gg == "1" or (via == "guild" and LY.InGIGuild and LY.InGIGuild() == true)) and 1 or 0
            if tierN > 50 then tier, tierN, lagged = {}, 0, {} end
            tier[t.n], tierN = math.max(tier[t.n] or 0, v), tierN + 1
        end
        return R0(t, s, via, sender)
    end
end
LH._lxPop0 = LH._lxPop0 or LH.ShowPopup
LH.ShowPopup = function(n)
    local p = (tier[n] or 0) > 0 and LH.popups and LH.popups[n]   -- 0 档不写 pr，照旧比帮过几次
    if p then p.pr = tier[n] * 100000 + (p.hn or 0) end
    return LH._lxPop0(n)
end
-- 自动拉：每条求助只在第一次进来时按档错开一次（之后「问一次」框里点同意再调进来不再等）；等的这段时间被别人认领 = popups 已清，原函数直接返回
LH._lxAuto0 = LH._lxAuto0 or LH.AutoInvite
LH.AutoInvite = function(n)
    -- 12-13 GI-460：求助者拉过我 / 近 7 天帮过 ≥5 次（LayerCredit.lua LC.High）→ 不再按公会档晚拉，帮人多的先被拉走
    local lag = (LC.High and LC.High(n)) and 0 or LX.LAG[tier[n] or 0] or 0
    if lag > 0 and not lagged[n] and LH.popups and LH.popups[n] and C_Timer and C_Timer.After then
        lagged[n] = true
        C_Timer.After(lag, function() LH.AutoInvite(n) end)
        return false
    end
    lagged[n] = true
    return LH._lxAuto0(n)
end
