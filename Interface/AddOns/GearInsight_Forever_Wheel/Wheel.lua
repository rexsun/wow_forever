-- 12-14 用户「做一个快速吃药桌面转盘」：按住一个键，在鼠标位置（或屏幕中央，设置可选）弹出一圈环形转盘，扇区是包里的消耗品；
--   把鼠标移向某个扇区后松开键 = 使用它，战斗中也要能用。（HOLD：整个子插件不进包，实测后用户说「发版」才解除）
--
-- ① 战斗中可用 = 全走安全模板（受限环境 snippet），插件自己的（不安全）代码在战斗中一律不碰安全框体：
--   · 快捷键按钮 KEY（GIFvWheelKey，SecureActionButtonTemplate，AnyDown + AnyUp）：键位绑的是「CLICK GIFvWheelKey:LeftButton」
--   · 转盘 RING（GIFvWheelRing，SecureHandlerBaseTemplate）WrapScript 了 KEY 的 OnClick（SNIP_KEY）：
--       按下 → 读全屏辅助框 SCREEN（SecureFrameTemplate，铺满 UIParent）的 GetMousePosition()，把转盘 SetPoint 到鼠标处 / 屏幕中央、Show；取消这次点击
--       松开 → 再读一次鼠标，按「离中心的方向」点积选最近的扇区（只用加减乘除，不依赖 math 库），把那一格的 type / item / macrotext 写到 KEY 上、Hide 转盘，
--              放行这次点击 → SecureActionButton 当场用掉物品（KEY 设了 useOnKeyDown = false：松键这一下才执行）
--       鼠标在中心死区里松开 = 取消；读不到鼠标位置（客户端不支持）= 转盘留着，改成点击扇区使用，再按一次键关闭（自动降级）
--   · 扇区按钮 BTN[i]（SecureActionButtonTemplate，type = item / 武器油磨刀石 type = macro「/use 物品」+「/use 16」）：点击也能用，用完 post snippet 收起转盘
--   · 扇区内容 / 位置 / 安全属性只在战斗外重建（PLAYER_REGEN_ENABLED / BAG_UPDATE_DELAYED 节流）；
--     战斗中数量变化只改数字（非安全的字），包里多了新物品 / 用完一种 → 转盘中间提示「脱战后刷新」，脱战自动重建
-- ② 扇区内容：扫背包，GetItemInfoInstant 的 classID / subClassID 判类 + 内置补充表（SUP，治疗石 / 符文 / 法力宝石 / 抗性药水 / 合剂 / 药剂 / 磨刀石…）；
--   每类同种只放效果最好的一种（同 cat + kind 取物品等级最高的）；内圈最多 10 格，超出的进外圈（最多 14 格），再多的不显示
--   顺序：置顶的 → 专精推荐（ns.SupplyRecOrder 接口，团本物资分支提供；没有就跳过）→ 类别默认顺序 → 效果好的在前
-- ③ 存档 ns.db.wheel：on（总开关，默认关；钩子 WheelHook.lua 读写）· pos（"mouse" / "center"）· mode（"hold" 松键使用 / "click" 点击使用）
--   · size（"s" / "m" / "l"）· cats[类别] = false 隐藏这一类 · hide[物品] = true · pin = { 物品号… }（置顶顺序）
-- ⛔ 不照搬任何现有转盘插件（名字 / 外观 / 代码）：这里的 snippet / 布局都是自己写的
-- ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns；不给暴雪全局表重新赋值
local _, ns = ...; ns = _G.GearInsightForever or ns
local W = {}
ns.Wheel = W
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
W.L = L

local function combat() return InCombatLockdown and InCombatLockdown() and true or false end
W.Combat = combat
local function api(tbl, name) local t = rawget(_G, tbl); return (type(t) == "table" and t[name]) or rawget(_G, name) end
local function call(fn, ...) if fn then local r = { pcall(fn, ...) }; if r[1] then return select(2, unpack(r)) end end end

W.KEY = "GIFvWheelKey"
W.BIND_CMD = "CLICK GIFvWheelKey:LeftButton"
W.MAX1, W.MAX2 = 10, 14
W.SIZES = { s = 34, m = 42, l = 52 }

-- ---------- 类别（默认顺序 = 数组顺序）----------
W.CATS = {
    { k = "hs", cn = "治疗石 / 符文", en = "Healthstone / rune" },
    { k = "heal", cn = "治疗药水", en = "Healing potion" },
    { k = "mana", cn = "法力药水", en = "Mana potion" },
    { k = "resist", cn = "抗性药水", en = "Protection potion" },
    { k = "flask", cn = "合剂", en = "Flask" },
    { k = "elixir", cn = "药剂", en = "Elixir" },
    { k = "food", cn = "食物 / 饮料", en = "Food / drink" },
    { k = "bandage", cn = "绷带", en = "Bandage" },
    { k = "scroll", cn = "卷轴", en = "Scroll" },
    { k = "weapon", cn = "武器油 / 磨刀石", en = "Weapon oil / stone" },
    { k = "other", cn = "其他药水", en = "Other potion" },
}
W.ORD = {}
for i, c in ipairs(W.CATS) do W.ORD[c.k] = i; W.CATS[c.k] = c end
function W.CatName(k) local c = W.CATS[k]; return c and L(c.cn, c.en) or tostring(k) end

-- ---------- 内置补充表：物品号[:同种键]（没写同种键：治疗石 / 治疗 / 法力 / 绷带 = 整类只留一种；其余每个物品各算一种）----------
local SUP_SRC = {
    hs = "5512 19004 19005 5511 19006 19007 5509 19008 19009 5510 19010 19011 9421 19012 19013 12662:rune 20520:rune",
    heal = "118 858 4596 929 1710 3928 13446 18839 17348 17349",
    mana = "2455 3385 3827 6149 13443 13444 18841 17351 17352 5514:gem 5513:gem 8007:gem 8008:gem",
    resist = "6049:fire 13457:fire 6050:frost 13456:frost 6052:nature 13458:nature 6048:shadow 13459:shadow 13461:arcane 6051:holy",
    flask = "13510 13511 13512 13513 13506",
    elixir = "2457:agi 3390:agi 8949:agi 9187:agi 13452 9206:str 2454:str 3391:str 5997:def 3389:def 8951:def 13445:def 2458:hp 3825:hp "
        .. "3383:int 9179:int 13447 9155:arc 13454:arc 9264 6373:fp 21546:fp 17708 3382:troll 3388:troll 3826:troll 20004:troll 20007 9224 9088 "
        .. "13453 12820 8410 8411 8412 8423 8424 12450 12451 12455 12457 12459 12460 20079 20080 20081",
    food = "13931 13928 20452 18254 12218 21023 13935 13934 12217 13810 13813 18045 "
        .. "159:drink 1179:drink 1205:drink 1708:drink 1645:drink 8766:drink 2136:drink 2288:drink 3772:drink 5350:drink 8077:drink 8078:drink 8079:drink 18300:drink",
    bandage = "1251 2581 3530 3531 6450 6451 8544 8545 14529 14530",
    weapon = "2862:sharp 2863:sharp 2871:sharp 7964:sharp 12404:sharp 18262:sharp 3239:weight 3240:weight 3241:weight 7965:weight 12643:weight "
        .. "20744:wiz 20746:wiz 20750:wiz 20749:wiz 20745:moil 20747:moil 20748:moil 3824 3829 23122 23123",
    other = "5634:fa 20008:la 3387:li 2459:sw 5631:rage 5633:rage 13442:rage 9030:resto 9172:invis 3823:invis 8529 13462 4623:stone 13455:stone "
        .. "12190:dream 20002:dream 2456:rejuv 9144:rejuv 18253:rejuv 11951 11952",
}
local ONE = { hs = true, heal = true, mana = true, bandage = true }
W.SUP = {}
for cat, s in pairs(SUP_SRC) do
    for id, kind in s:gmatch("(%d+):?(%a*)") do
        W.SUP[tonumber(id)] = kind ~= "" and (cat .. "/" .. kind) or cat   -- 存成字符串（字符串驻留，比每个物品一张小表省内存）
    end
end
SUP_SRC = nil
-- 消耗品（classID 0）的子类 → 类别；0 / 8（通用 / 其他）不在补充表里的不收（任务道具、烟花之类）
local SUBCAT = { [1] = "other", [2] = "elixir", [3] = "flask", [4] = "scroll", [5] = "food", [6] = "weapon", [7] = "bandage" }

local function opt()
    if not ns.db then return {} end
    ns.db.wheel = ns.db.wheel or {}
    return ns.db.wheel
end
W.Opt = opt
function W.On() local o = ns.db and ns.db.wheel; return o ~= nil and o.on == true end

local function instant(id)
    local fn = api("C_Item", "GetItemInfoInstant")
    if not fn then return end
    local _, _, _, _, icon, classID, subID = call(fn, id)
    return icon, classID, subID
end
local function info(id)
    local fn = api("C_Item", "GetItemInfo")
    if not fn then return end
    local name, _, quality, ilvl, minLvl = call(fn, id)
    return name, ilvl, minLvl, quality
end
function W.Count(id) return tonumber((call(api("C_Item", "GetItemCount"), id))) or 0 end
local DRINK = { "喝水", "饮用", "飲用", "Drink" }
local function isDrink(id)
    local s = call(api("C_Item", "GetItemSpell"), id)
    if type(s) ~= "string" then return false end
    for _, w in ipairs(DRINK) do if s:find(w, 1, true) then return true end end
    return false
end

-- 判类：→ 类别, 同种键（nil = 不是要的消耗品）
function W.Classify(id)
    local sup = W.SUP[id]
    if sup then
        local cat, kind = sup:match("^(%a+)/?(%a*)$")
        return cat, kind ~= "" and kind or (ONE[cat] and cat) or ("i" .. id)
    end
    local _, classID, subID = instant(id)
    if classID ~= 0 then return nil end
    local cat = SUBCAT[subID or -1]
    if not cat then return nil end
    if ONE[cat] then return cat, cat end
    if cat == "scroll" then
        local name = info(id)
        if name then return cat, "s" .. name:gsub("%s*[IVX]+$", "") end
    elseif cat == "food" then
        return cat, isDrink(id) and "drink" or "food"
    end
    return cat, "i" .. id
end

-- 专精推荐（团本物资分支的接口，本批不依赖）：ns.SupplyRecOrder() → { 物品号, … }（推荐顺序）或 { [物品号] = 名次 }；没有 / 出错 = nil
function W.RecOrder()
    local fn = ns.SupplyRecOrder
    if type(fn) ~= "function" then return nil end
    local ok, t = pcall(fn)
    if not ok or type(t) ~= "table" then return nil end
    if t[1] ~= nil then
        local m = {}
        for i, id in ipairs(t) do if tonumber(id) and not m[tonumber(id)] then m[tonumber(id)] = i end end
        return m
    end
    return t
end

-- 扫背包：→ 转盘要放的（排好序，每类同种一种），全部候选（管理物品窗口用）
local NEED_INFO = {}
W.needInfo = NEED_INFO
function W.Scan()
    local o = opt()
    local cats, hide = o.cats or {}, o.hide or {}
    local pin = {}
    for i, id in ipairs(o.pin or {}) do pin[id] = pin[id] or i end
    local rec = W.RecOrder() or {}
    local slots, idOf = api("C_Container", "GetContainerNumSlots"), api("C_Container", "GetContainerItemID")
    local seen, all, best = {}, {}, {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for s = 1, tonumber((call(slots, bag))) or 0 do
            local id = tonumber((call(idOf, bag, s)))
            if id and not seen[id] then
                seen[id] = true
                local cat, kind = W.Classify(id)
                if cat then
                    local name, ilvl, minLvl = info(id)
                    if not name then NEED_INFO[id] = true end
                    local c = { id = id, cat = cat, kind = kind, name = name, icon = (instant(id)), count = W.Count(id),
                        rank = (tonumber(ilvl) or 0) * 1000 + (tonumber(minLvl) or 0), pin = pin[id], rec = rec[id],
                        ord = W.ORD[cat] or 99, hidden = hide[id] and true or nil, off = cats[cat] == false or nil }
                    all[#all + 1] = c
                    if not c.hidden and not c.off then
                        local k = cat .. "/" .. kind
                        local b = best[k]
                        -- 置顶的物品一定上（不和同种比）；其余同种取效果最好的（物品等级高的，同级取物品号大的）
                        if c.pin then best["pin/" .. id] = c
                        elseif not b or c.rank > b.rank or (c.rank == b.rank and id > b.id) then best[k] = c end
                    end
                end
            end
        end
    end
    local list = {}
    for _, c in pairs(best) do list[#list + 1] = c end
    W.Sort(list)
    while #list > W.MAX1 + W.MAX2 do table.remove(list) end
    table.sort(all, function(a, b) if a.ord ~= b.ord then return a.ord < b.ord end return a.id < b.id end)
    return list, all
end
function W.Sort(list)
    table.sort(list, function(a, b)
        if (a.pin or 999) ~= (b.pin or 999) then return (a.pin or 999) < (b.pin or 999) end
        if (a.rec or 999) ~= (b.rec or 999) then return (a.rec or 999) < (b.rec or 999) end
        if a.ord ~= b.ord then return a.ord < b.ord end
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.id < b.id
    end)
    return list
end

-- ---------- 受限环境 snippet ----------
-- KEY 的 OnClick 前置（self = KEY，owner = RING；down = 按下 / 松开）。只用 Get/SetAttribute、GetFrameRef、GetMousePosition、IsShown / Show / Hide、ClearAllPoints / SetPoint
W.SNIP_KEY = [=[
local ring = owner
if down then
  if ring:IsShown() then
    if self:GetAttribute("gi-mode") == "click" or ring:GetAttribute("gi-sticky") then
      ring:SetAttribute("gi-sticky", nil)
      ring:Hide()
    end
    return false
  end
  local scr = ring:GetFrameRef("screen")
  local w, h = ring:GetAttribute("gi-sw") or 0, ring:GetAttribute("gi-sh") or 0
  local x, y = w / 2, h / 2
  if self:GetAttribute("gi-pos") ~= "center" then
    local mx, my = scr:GetMousePosition()
    if mx and my then
      x, y = mx * w, my * h
      local half = ring:GetAttribute("gi-half") or 0
      if x < half then x = half elseif x > w - half then x = w - half end
      if y < half then y = half elseif y > h - half then y = h - half end
    end
  end
  ring:SetAttribute("gi-sticky", nil)
  ring:SetAttribute("gi-cx", x)
  ring:SetAttribute("gi-cy", y)
  ring:ClearAllPoints()
  ring:SetPoint("CENTER", scr, "BOTTOMLEFT", x, y)
  ring:Show()
  return false
end
if self:GetAttribute("gi-mode") == "click" or not ring:IsShown() or ring:GetAttribute("gi-sticky") then return false end
local scr = ring:GetFrameRef("screen")
local mx, my = scr:GetMousePosition()
if not (mx and my) then
  ring:SetAttribute("gi-sticky", 1)
  return false
end
local dx = mx * (ring:GetAttribute("gi-sw") or 0) - (ring:GetAttribute("gi-cx") or 0)
local dy = my * (ring:GetAttribute("gi-sh") or 0) - (ring:GetAttribute("gi-cy") or 0)
local d2 = dx * dx + dy * dy
ring:Hide()
local n1, n2 = ring:GetAttribute("gi-n1") or 0, ring:GetAttribute("gi-n2") or 0
if n1 < 1 or d2 < (ring:GetAttribute("gi-dead") or 0) then return false end
local from, to = 1, n1
if n2 > 0 and d2 >= (ring:GetAttribute("gi-split") or 0) then from, to = n1 + 1, n1 + n2 end
local pick, best = nil, nil
for i = from, to do
  local v = dx * (ring:GetAttribute("gi-vx" .. i) or 0) + dy * (ring:GetAttribute("gi-vy" .. i) or 0)
  if best == nil or v > best then pick, best = i, v end
end
if not pick then return false end
self:SetAttribute("type", ring:GetAttribute("gi-t" .. pick))
self:SetAttribute("item", ring:GetAttribute("gi-i" .. pick))
self:SetAttribute("macrotext", ring:GetAttribute("gi-m" .. pick))
ring:SetAttribute("gi-last", pick)
ring:SetAttribute("gi-seq", (ring:GetAttribute("gi-seq") or 0) + 1)
]=]
-- 扇区按钮：点了照常用（放行），之后收起转盘
W.SNIP_BTN_PRE = [=[return nil, "used"]=]
W.SNIP_BTN_POST = [=[owner:SetAttribute("gi-sticky", nil); owner:Hide()]=]
-- 探针（/giwheel probe，战斗外 Execute）：受限环境里能不能读鼠标位置
W.SNIP_PROBE = [=[
local scr = self:GetFrameRef("screen")
local mx, my = scr:GetMousePosition()
self:SetAttribute("gi-probe-mx", mx or -1)
self:SetAttribute("gi-probe-my", my or -1)
self:SetAttribute("gi-probe-ok", 1)
]=]

-- 和 SNIP_KEY 同一套选格算法（非安全的高亮 / 测试用）：dx, dy = 鼠标离转盘中心 → 第几格（nil = 死区 / 没东西）
function W.PickAt(dx, dy)
    local g = W.geo
    if not g or g.n1 < 1 then return nil end
    local d2 = dx * dx + dy * dy
    if d2 < g.dead then return nil end
    local from, to = 1, g.n1
    if g.n2 > 0 and d2 >= g.split then from, to = g.n1 + 1, g.n1 + g.n2 end
    local pick, best
    for i = from, to do
        local v = dx * g.vx[i] + dy * g.vy[i]
        if best == nil or v > best then pick, best = i, v end
    end
    return pick
end

-- ---------- 框体（战斗外建）----------
local function tex(f, layer, path)
    local t = f:CreateTexture(nil, layer)
    if path then t:SetTexture(path) end
    return t
end
local function wrap(header, frame, pre, post)
    if header.WrapScript then return pcall(header.WrapScript, header, frame, "OnClick", pre, post) end
    if SecureHandlerWrapScript then return pcall(SecureHandlerWrapScript, frame, "OnClick", header, pre, post) end
    return false
end
function W.Frames()
    if W.ring then return true end
    if combat() then W.pendInit = true; return false end
    local scr = CreateFrame("Frame", "GIFvWheelScreen", UIParent, "SecureFrameTemplate")
    scr:SetAllPoints(UIParent)
    scr:EnableMouse(false)
    local ring = CreateFrame("Frame", "GIFvWheelRing", UIParent, "SecureHandlerBaseTemplate")
    ring:SetFrameStrata("DIALOG")
    ring:SetSize(200, 200)
    ring:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    ring:EnableMouse(false)
    ring:Hide()
    if ring.SetFrameRef then ring:SetFrameRef("screen", scr) elseif SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(ring, "screen", scr) end
    ring.bg = tex(ring, "BACKGROUND", "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
    ring.bg:SetPoint("CENTER")
    ring.bg:SetVertexColor(0, 0, 0, 0.45)
    ring.hub = tex(ring, "BORDER", "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
    ring.hub:SetPoint("CENTER")
    ring.hub:SetSize(70, 70)
    ring.hub:SetVertexColor(0.08, 0.08, 0.1, 0.85)
    ring.name = ring:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ring.name:SetPoint("CENTER", 0, 6)
    ring.name:SetWidth(120)
    ring.sub = ring:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ring.sub:SetPoint("TOP", ring.name, "BOTTOM", 0, -2)
    ring.sub:SetWidth(130)
    ring.hint = ring:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
    ring.hint:SetPoint("TOP", ring, "BOTTOM", 0, -4)
    W.screen, W.ring = scr, ring

    local key = CreateFrame("Button", W.KEY, UIParent, "SecureActionButtonTemplate")
    key:SetSize(1, 1)
    key:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -10, -10)
    key:EnableMouse(false)
    key:RegisterForClicks("AnyDown", "AnyUp")
    key:SetAttribute("useOnKeyDown", false)
    W.key = key
    W.wrapped = wrap(ring, key, W.SNIP_KEY) and true or false
    key:HookScript("OnClick", function(_, _, down) if not down then W.AfterKeyUp() end end)

    W.btn, W.slot = {}, {}   -- 扇区按钮按需建（Rebuild 用到第几格才建第几格，战斗外）
    ring:HookScript("OnShow", function() W.shownAt = GetTime and GetTime() or 0; W.Counts(); W.Cooldowns() end)
    ring:HookScript("OnUpdate", function(_, el) W.Tick(el) end)
    return true
end

-- 第 i 格扇区按钮（⛔ 只在战斗外建：Rebuild 里调）
function W.Btn(i)
    local b = W.btn[i]
    if b then return b end
    b = CreateFrame("Button", "GIFvWheelBtn" .. i, W.ring, "SecureActionButtonTemplate")
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b.glow = tex(b, "BACKGROUND", "Interface\\Buttons\\UI-ActionButton-Border")
    b.glow:SetBlendMode("ADD")
    b.glow:SetPoint("CENTER")
    b.glow:SetAlpha(0)
    b.icon = tex(b, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 3)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:HookScript("OnEnter", function() W.hover = i end)
    b:HookScript("OnLeave", function() if W.hover == i then W.hover = nil end end)
    wrap(W.ring, b, W.SNIP_BTN_PRE, W.SNIP_BTN_POST)
    W.btn[i] = b
    return b
end

-- ---------- 布局 + 安全属性（⛔ 只在战斗外）----------
local function useAttrs(c)
    if c.cat == "weapon" then return "macro", nil, "/use item:" .. c.id .. "\n/use 16" end
    return "item", "item:" .. c.id, nil
end
W.UseAttrs = useAttrs
function W.Rebuild()
    if not W.Frames() then return false end
    if combat() then W.dirty = true; W.Hint(); return false end
    local o = opt()
    local list = W.Scan()
    W.list = list
    local size = W.SIZES[o.size or "m"] or W.SIZES.m
    local n = #list
    local n1 = math.min(n, W.MAX1)
    local n2 = math.min(n - n1, W.MAX2)
    local r1 = math.max(size * 1.6, (size + 8) / (2 * math.sin(math.pi / math.max(n1, 3))))
    local r2 = r1 + size + 12
    if n2 > 0 then r2 = math.max(r2, (size + 8) / (2 * math.sin(math.pi / math.max(n2, 3)))) end
    local outer = n2 > 0 and r2 or r1
    local half = math.floor(outer + size / 2 + 8)
    local g = { n1 = n1, n2 = n2, r1 = r1, r2 = r2, dead = (r1 * 0.4) ^ 2, split = ((r1 + r2) / 2) ^ 2, vx = {}, vy = {}, half = half }
    W.geo = g
    local ring, key = W.ring, W.key
    ring:SetSize(half * 2, half * 2)
    ring.bg:SetSize(half * 2, half * 2)
    ring.name:SetText(n == 0 and L("包里没有可用的消耗品", "No consumables in your bags") or "")
    ring.sub:SetText("")
    ring:SetAttribute("gi-n1", n1)
    ring:SetAttribute("gi-n2", n2)
    ring:SetAttribute("gi-dead", g.dead)
    ring:SetAttribute("gi-split", g.split)
    ring:SetAttribute("gi-half", half)
    W.ScreenSize()
    key:SetAttribute("gi-pos", o.pos == "center" and "center" or "mouse")
    key:SetAttribute("gi-mode", o.mode == "click" and "click" or "hold")
    for i = 1, math.max(n, #W.btn) do
        local c, b = list[i], W.btn[i]
        if c then
            b = W.Btn(i)
            local a, r
            if i <= n1 then a, r = math.pi / 2 - 2 * math.pi * (i - 1) / n1, r1
            else a, r = math.pi / 2 - 2 * math.pi * (i - n1 - 0.5) / n2, r2 end
            local vx, vy = math.floor(math.cos(a) * 1000 + 0.5), math.floor(math.sin(a) * 1000 + 0.5)
            g.vx[i], g.vy[i] = vx, vy
            b:SetSize(size, size)
            b:ClearAllPoints()
            b:SetPoint("CENTER", ring, "CENTER", math.cos(a) * r, math.sin(a) * r)
            b.glow:SetSize(size * 1.9, size * 1.9)
            local t, item, mt = useAttrs(c)
            b:SetAttribute("type", t)
            b:SetAttribute("item", item)
            b:SetAttribute("macrotext", mt)
            ring:SetAttribute("gi-t" .. i, t)
            ring:SetAttribute("gi-i" .. i, item)
            ring:SetAttribute("gi-m" .. i, mt)
            ring:SetAttribute("gi-vx" .. i, vx)
            ring:SetAttribute("gi-vy" .. i, vy)
            b.icon:SetTexture(c.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            W.slot[i] = c
            b:Show()
        else
            W.slot[i] = nil
            b:Hide()
            ring:SetAttribute("gi-t" .. i, nil)
            ring:SetAttribute("gi-i" .. i, nil)
            ring:SetAttribute("gi-m" .. i, nil)
        end
    end
    W.dirty = nil
    W.Counts()
    W.Cooldowns()
    W.Hint()
    return true
end
function W.ScreenSize()
    if not W.ring or combat() then return end
    W.ring:SetAttribute("gi-sw", UIParent:GetWidth())
    W.ring:SetAttribute("gi-sh", UIParent:GetHeight())
end

-- ---------- 战斗中也能做的（只动字 / 贴图颜色 / 冷却，不碰安全属性）----------
function W.Counts()
    if not W.btn then return end
    for i, b in ipairs(W.btn) do
        local c = W.slot[i]
        if c then
            local n = W.Count(c.id)
            c.count = n
            b.count:SetText(n > 1 and n or (n == 1 and "" or "0"))
            b.icon:SetDesaturated(n < 1)
        end
    end
end
function W.Cooldowns()
    if not W.btn then return end
    local cdFn = api("C_Container", "GetItemCooldown")
    for i, b in ipairs(W.btn) do
        if W.slot[i] and cdFn then
            local s, d, e = call(cdFn, W.slot[i].id)
            if s and d and d > 1.5 and e ~= 0 then b.cd:SetCooldown(s, d) else b.cd:Clear() end
        end
    end
end
-- 背包和转盘上的不一样了（战斗中进包的新物品 / 某种用完）→ 提示脱战后刷新
function W.Stale()
    if not W.list then return false end
    local now = W.Scan()
    if #now ~= #W.list then return true end
    for i, c in ipairs(now) do if c.id ~= W.list[i].id then return true end end
    return false
end
function W.Hint()
    if not W.ring then return end
    W.ring.hint:SetText(W.dirty and L("背包有变化（新物品 / 用完），脱战后自动刷新转盘", "Bags changed - the wheel refreshes after combat") or "")
end

-- 非安全的高亮：按住键时指向哪一格就亮哪一格，中间显示名字 / 数量
function W.Tick(el)
    W.acc = (W.acc or 0) + (el or 0)
    if W.acc < 0.03 then return end
    W.acc = 0
    local ring = W.ring
    if not (ring and W.btn) then return end
    local pick
    if (opt().mode == "click") or ring:GetAttribute("gi-sticky") then
        pick = W.hover
    else
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        local cx, cy = ring:GetCenter()
        if x and cx then pick = W.PickAt(x / s - cx, y / s - cy) end
    end
    if pick == W.lit then return end
    W.lit = pick
    for i, b in ipairs(W.btn) do b.glow:SetAlpha(i == pick and 0.9 or 0) end
    local c = pick and W.slot[pick]
    if c then
        local name = c.name or (info(c.id)) or ("#" .. c.id)
        ring.name:SetText(name)
        ring.sub:SetText(W.CatName(c.cat) .. "  x" .. (c.count or 0))
    elseif W.list and #W.list > 0 then
        ring.name:SetText(opt().mode == "click" and L("点一格使用", "Click one to use") or L("移向一格，松开使用", "Point at one, release to use"))
        ring.sub:SetText(L("中间松开 = 取消", "Release in the middle to cancel"))
    end
end

-- 松键后自检（KEY 的 OnClick 非安全钩子，战斗中也会跑 = 只读属性）：选中了一格但 0.6 秒后物品没少、也没进冷却 → 这台客户端可能只在「按下」时执行，提示改用点击模式（只提示一次）
function W.AfterKeyUp()
    local ring = W.ring
    -- ⛔ 战斗中不许在这里 SetAttribute：用 snippet 自增的 gi-seq 判断「这次松键选中了新的一格」
    local seq = ring and ring:GetAttribute("gi-seq")
    if not seq or seq == W.seenSeq then return end
    W.seenSeq = seq
    local pick = ring:GetAttribute("gi-last")
    local c = W.slot[pick]
    if not c then return end
    local before = W.Count(c.id)
    local cdFn = api("C_Container", "GetItemCooldown")
    local s0 = cdFn and call(cdFn, c.id) or 0
    W.diag = { id = c.id, before = before, s0 = s0 }
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, function()
            local s1 = cdFn and call(cdFn, c.id) or 0
            local used = W.Count(c.id) < before or (s1 or 0) ~= (s0 or 0)
            W.diag.used = used
            if not used and (s0 or 0) == 0 and not W.warned then
                W.warned = true
                if ns.Print then ns.Print(L("吃药转盘：松键选中了一格但没用上。可能是这台客户端的安全按钮只在「按下」时执行——可以在 设置 → 通用 → 快速吃药转盘 改成「按一下弹出、点击使用」，或输入 /giwheel probe 把结果发给我们",
                    "Consumable wheel: released on an item but nothing was used. Try Settings > General > Consumable wheel > click mode, or /giwheel probe")) end
            end
        end)
    end
end

-- ---------- 开关 ----------
function W.Enable()
    W.off = nil
    if combat() then W.pendInit = true; if ns.Print then ns.Print(L("吃药转盘：脱战后生效", "Consumable wheel: active after combat")) end; return end
    W.Rebuild()
end
-- 关掉：收起转盘 + 解除快捷键（不留一个按了没反应的键）；下次登录不再加载
function W.Disable()
    W.off = true
    if combat() then W.pendOff = true; return end
    W.pendOff = nil
    if W.ring then W.ring:Hide() end
    local keys = W.BindKeys and W.BindKeys() or {}
    if #keys > 0 and W.Bind then
        W.Bind(nil)
        if ns.Print then ns.Print(string.format(L("吃药转盘已关闭，快捷键 %s 已解除", "Consumable wheel off, key %s unbound"), table.concat(keys, " / "))) end
    end
end

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
W.ev = ev
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_ENABLED",
    "GET_ITEM_INFO_RECEIVED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local function later()
    if W.queued then return end
    W.queued = true
    local function go() W.queued = nil; if not W.off then W.Rebuild() end end
    if C_Timer and C_Timer.After then C_Timer.After(0.4, go) else go() end
end
W.Later = later
ev:SetScript("OnEvent", function(_, e, a1)
    local ok, err = pcall(function()
        if W.off and e ~= "PLAYER_REGEN_ENABLED" then return end
        if e == "BAG_UPDATE_COOLDOWN" then W.Cooldowns()
        elseif e == "BAG_UPDATE_DELAYED" then
            if combat() then
                W.Counts()
                if not W.dirty and W.Stale() then W.dirty = true; W.Hint() end
            else later() end
        elseif e == "GET_ITEM_INFO_RECEIVED" then
            if a1 and NEED_INFO[a1] then NEED_INFO[a1] = nil; if not combat() then later() end end
        elseif e == "PLAYER_REGEN_ENABLED" then
            if W.pendOff then W.Disable()
            elseif W.pendInit or W.dirty then W.pendInit = nil; W.Rebuild() end
        elseif e == "UI_SCALE_CHANGED" or e == "DISPLAY_SIZE_CHANGED" then W.ScreenSize()
        else
            if not W.ring or not W.list then W.Rebuild() else later() end
        end
    end)
    if not ok then W.lastErr = err end
end)

-- 已经登录了（组队信标登录时拉起 / 设置里打开时 LoadAddOn）：当场建好（战斗中 = 脱战再建）
if ns.db and IsLoggedIn and IsLoggedIn() then local ok, err = pcall(W.Enable); if not ok then W.lastErr = err end end
