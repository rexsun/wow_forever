-- 12-12 用户「插件增加几个团本组人功能」（截图：组队 → 副本组队，按副本筛选只有 5 人本）：副本组队也能求组 / 组队打团本（HOLD）
--   团本表 = ns.Data.leveling.raids（无限服现有的：海加尔峰 20 人 / 深穴 10 人 / 奥妮克希亚的巢穴 40 人；表里没有的不加），60 级才算适合
--   · 副本表（DC.Dungeons）后面追加团本：{ raid = true, size = 人数, lo = hi = 60 }。追加在最后 = 原来副本的序号不变
--   · 识别频道消息：团本常用叫法（海山 / 海加尔山 / 黑龙 / ony…）；「求团 / 找团」算求组，「开团 / 组团」算招人（只对团本生效）
--   · 求组页「按副本筛选」多一段「团本」（DungeonChat.lua DC.DgMenu 第三个返回值）；行里写「60 级 · 20 人团本」
--   · 组队页选团本：职责数量按 WCL 无限打通团的主流配置预填（10 人 2T 2N 6DPS / 20 人 2T 5N 13DPS / 40 人 4T 10N 26DPS），
--     职责 / 职业数量上限 = 团本人数（_GroupRec 原来封顶 9 / 3）；满员、「现在 N/M」、「15=5」都按团本人数
--   · 集合石：团本不在「地下城」分类，集合石挂不了（LfgListAuto 会说「集合石里没有这个副本」），只发频道
--   开关：设置 → 组队 →「副本组队显示团本」（ns.db.lfgRaids，nil = 开，false = 关；kernel LfgRaidSet.lua 登记，同为 HOLD）
--   ⛔ 别给 DC 表加键（过 2 的幂哈希翻倍），状态都放本文件的局部变量
local _, ns = ...; ns = _G.GearInsightForever or ns
local DC = ns.DungeonChat
if not (DC and DC.Dungeons and DC.Parse) then return end
local L = function(cn, en) return ns.L(cn, en) end

-- 团本常用叫法（认词规则同 DungeonChat.lua 的 ALIAS：英文整词认，中文按子串）
local ALIAS = {
    ["海加尔峰"] = { "海加尔山", "海加尔", "海山", "hyjal" },
    ["深穴"] = { "深穴", "barrow" },
    ["奥妮克希亚的巢穴"] = { "奥妮克希亚", "黑龙", "ony", "onyxia" },
}
-- 职责预填：WCL 无限打通团主流配置（深穴全通 23 团 22 个 2/2/6；海加尔狂野之王主流 2/5/13）；40 人黑龙按用户 12-12 拍板 4 坦 10 奶 26 输出
local ROLE_DEF = { [10] = { tank = 2, heal = 2, dps = 6 }, [20] = { tank = 2, heal = 5, dps = 13 }, [40] = { tank = 4, heal = 10, dps = 26 } }
local RK = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }

local function on() return not (ns.db and ns.db.lfgRaids == false) end

-- ---------- 副本表后面追加团本 ----------
local base = DC.Dungeons
local built, builtOn
function DC.Dungeons()
    local o = on()
    if built and builtOn == o and DC._dungeons == built then return built end
    DC._dungeons = nil
    local out = base()
    if o then
        local src = ns.Data and ns.Data.leveling and ns.Data.leveling.raids or {}
        for _, r in ipairs(src) do
            local size = tonumber(tostring(r.size or ""):match("(%d+)"))
            if r.n and size then
                local keys = { r.n }
                for _, a in ipairs(ALIAS[r.n] or {}) do keys[#keys + 1] = a end
                if r.nEn and r.nEn ~= "" then keys[#keys + 1] = DC.LowerAscii(r.nEn) end
                out[#out + 1] = { n = r.n, en = r.nEn or r.n, lo = 60, hi = 60, keys = keys, raid = true, size = size }
            end
        end
    end
    built, builtOn = out, o
    return out
end
-- 开关变了：下次 DC.Dungeons() 自己重建；面板开着就重画
function ns.LfgRaidsChanged()
    built = nil
    if DC.panel and DC.Render then pcall(DC.Render) end
end

local function raidOf(key)
    for _, d in ipairs(DC.Dungeons()) do if d.raid and d.n == key then return d end end
end

-- 团本只有满级能进（副本照旧「低 2 级以内可以跟着去」）
local fits = DC.FitsLevel
function DC.FitsLevel(d, lv)
    if d and d.raid then return (tonumber(lv) or 0) >= d.lo end
    return fits(d, lv)
end

-- ---------- 识别：「求团 / 找团」= 求组，「开团 / 组团」= 招人（只在认出来是团本时才算）----------
local parse = DC.Parse
local SEEK = { "求团", "找团", "求个团", "进团" }
local MAKE = { "开团", "组团" }   -- 不收「招募」：公会招募广告常带团本名
local function isRaid(p) local d = p and DC.Dungeons()[p.d]; return d and d.raid end
function DC.Parse(msg)
    local p = parse(msg)
    -- 公会招募广告（「XX公会招募 每周海山黑龙」）靠「招」被当成招人：团本只在话里另有「缺 / 来」时才算
    if isRaid(p) and type(msg) == "string" and msg:find("招募", 1, true) and not (msg:find("缺", 1, true) or msg:find("来", 1, true)) then return nil end
    if p or not on() or type(msg) ~= "string" then return p end
    local m, n = msg, 0
    for _, w in ipairs(SEEK) do local k; m, k = m:gsub(w, "求组"); n = n + k end
    for _, w in ipairs(MAKE) do local k; m, k = m:gsub(w, "组人"); n = n + k end
    if n == 0 then return nil end
    p = parse(m)
    if not isRaid(p) then return nil end
    p.text = DC.StripTag(DC.StripCodes(msg))   -- 列表 / 悬停显示原话
    return p
end

-- ---------- 组队页选团本：职责数量预填（只在这个团本还没设过时）----------
local function writeRoles(d, role)
    local r = DC.DB().rec
    r.need = r.need or {}
    local cur = r.need[d.n]
    r.need[d.n] = { class = cur and cur.class or {}, role = role, x = true }
end
local setRec = DC.SetRecDungeon
function DC.SetRecDungeon(i)
    setRec(i)
    local d = DC.RecDungeon()
    if not (d and d.raid) then return end
    local r = DC.DB().rec
    if r.need and r.need[d.n] then return end
    local def = ROLE_DEF[d.size]
    if def then writeRoles(d, { tank = def.tank, heal = def.heal, dps = def.dps }) end
end

-- ---------- _GroupRec 加载后（打开副本组队面板时）：人数 / 数量上限按团本 ----------
local function patchRec()
    if not DC.recReady then return end
    -- 满员 / 「现在 N/M」/ 集合石满员：团本按团本人数
    local gm = DC.GroupMax
    if gm then
        DC.GroupMax = function(d)
            d = d or (DC.RecDungeon and DC.RecDungeon())
            if type(d) == "table" and d.raid then return d.size end
            return gm(d)
        end
    end
    -- _GroupRec 的 SetNeeds 把数量封顶 9：团本写完再按团本人数补回来（点职业图标时也会整表重写职责）
    local sn = DC.SetNeeds
    if sn then
        DC.SetNeeds = function(key, t)
            local ok = sn(key, t)
            local d = raidOf(key or (DC.RecDungeon() or {}).n)
            local cur = ok and d and DC.DB().rec.need and DC.DB().rec.need[d.n]
            if cur and type(t) == "table" then
                for k, v in pairs(type(t.role) == "table" and t.role or {}) do
                    v = tonumber(v)
                    if v and v > 0 and (k == "tank" or k == "heal" or k == "dps") then cur.role[k] = math.min(d.size, math.floor(v)) end
                end
                for c, v in pairs(type(t.class) == "table" and t.class or {}) do
                    v = tonumber(v)
                    if v and v > 0 and cur.class[c] then cur.class[c] = math.min(d.size, math.floor(v)) end
                end
                if DC.panel then pcall(DC.Render) end
            end
            return ok
        end
    end
    -- 「需要」按钮（左键往后 / 右键往前）：副本是 不要 → 要 → 1 → 2 → 3；团本一直数到团本人数
    local sr = DC.StepRole
    if sr then
        DC.StepRole = function(R, dir)
            local d = DC.RecDungeon()
            if not (d and d.raid) or not RK[R] then return sr(R, dir) end
            local seq = { false, true }
            for n = 1, d.size do seq[#seq + 1] = n end
            local s, v, i = DC.NeedSet(), DC.RoleVal(R), 1
            for j, x in ipairs(seq) do if x == v then i = j end end
            v = seq[(i - 1 + dir) % #seq + 1]
            local ro = {}
            for k, x in pairs(s.role) do ro[k] = x end
            ro[RK[R]] = v
            DC.DB().rec.roles[R] = (v ~= false) or nil
            return DC.SetNeeds(nil, { class = s.class, role = ro })
        end
    end
    -- 选副本弹层：团本按钮写「海加尔峰 20人团」（副本照旧「黑石深渊 52-60」）
    local rm = DC.RenderRecMenu
    if rm then
        DC.RenderRecMenu = function(...)
            rm(...)
            local f = DC.panel and DC.panel.rec and rawget(DC.panel.rec, "recPop")
            local btns = f and rawget(f, "_btns")
            if not btns then return end
            local lv = tonumber(DC._clean(UnitLevel and UnitLevel("player"))) or 0
            for i, d in ipairs(DC.Dungeons()) do
                local b = btns[i]
                if d.raid and b then
                    local fit = DC.FitsLevel(d, lv)
                    b:SetText((fit and "|cff33ff99" or "") .. d.n .. " " .. string.format(L("%d人团", "%dp raid"), d.size) .. (fit and "|r" or ""))
                end
            end
        end
    end
end
local load = DC.LoadRec
local patched = false
function DC.LoadRec()
    local ok = load()
    if ok and not patched then patched = true; patchRec() end
    return ok
end
if DC.recReady and not patched then patched = true; patchRec() end   -- 网易DD 合并包：_GroupRec 已经在了
