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
-- ③ 存档 ns.db.wheel：on（总开关，12-15 起默认开、v = 2 迁移标记，见 WheelHook.lua ns.WheelMigrate；钩子 WheelHook.lua 读写）· pos（"mouse" / "center"）· mode（"hold" 松键使用 / "click" 点击使用）
--   · size（"s" / "m" / "l"）· cats[类别] = false 隐藏这一类 · hide[物品] = true · pin = { 物品号… }（置顶顺序）
-- ④ 12-14 用户（按键方式一直没弄出来）「屏幕上直接展示吧」→ 新增「常驻显示」模式 mode = "dock"，并设为默认（没设过 mode 的老用户也走它）：
--   · 转盘一直在屏幕上（横排（默认）/ 竖排 / 一圈，o.layout = "row" / "col" / "ring"），点哪格用哪格（扇区按钮本来就是 SecureActionButton，战斗中可点）
--   · 安全：战斗外 Show / 摆位置 / 写属性；进战后保持显示，插件代码战斗中不 Show / Hide / SetPoint / SetAttribute（扇区 post snippet 见 gi-dock 不收起）
--   · 挪位置：拖中间圆心（横 / 竖排 = 头上的小把手）或 Shift + 拖任意一格；位置按角色存 o.dockPos[名字-服务器] = { x, y }（相对屏幕中心）；
--     o.dockLock 锁定；o.alpha 透明度；o.dockHide 藏起来（快捷键 = 显示 / 隐藏，走 SNIP_KEY 受限环境，战斗中也能切）
--   · 右键一格 = 置顶 / 取消置顶；Shift + 右键 = 隐藏这一种（战斗中改 = 脱战生效）；右键圆心 = 打开设置
--   · 包里没消耗品：留一个淡淡的空圆心 +「包里没有消耗品」（还能拖、能看到它在），不整个藏掉
-- ⑤ 12-14 用户「鼠标不移动上来，不展开，收缩到一个小点」→ 常驻模式默认收成小点（o.fold ~= false）：
--   · 小点 DOT（GIFvWheelDot，SecureHandlerEnterLeaveTemplate）：鼠标进来 → 受限 _onenter（SNIP_DOT）Show 转盘 + ring:RegisterAutoHide(0.4)
--     → 鼠标离开整个转盘的矩形 0.4 秒后由暴雪的安全自动隐藏收起（战斗中也行；格子是 RING 的子框体 = 真的藏起来、点不到，不是透明度 0）
--   · 收起时转盘锚在小点上（一圈 = 圆心对小点；横 / 竖排 = 拖动把手对小点）；拖小点 / 拖圆心 = 挪位置，位置存的是小点（按角色）
--   · 快捷键 = 显示 / 隐藏小点；小点颜色 = BUFF 汇总（红 = 必备没吃齐，旁边写「缺 N」；绿 = 吃齐；灰 = 没数据）——见 WheelBuff.lua
-- ⛔ 不照搬任何现有转盘插件（名字 / 外观 / 代码）：这里的 snippet / 布局都是自己写的
-- ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns；不给暴雪全局表重新赋值
local _, ns = ...; ns = _G.GearInsightForever or ns
local W = {}
ns.Wheel = W
-- 12-15 玩家反馈「设置里显示未勾选，转盘照样出现，重载后还在」：网易DD 单文件夹包把本子插件并进主插件（gi_forever_pack.DD_FOLD）= 登录就跑这里，
--   原来下面的登录 / 背包事件不看总开关直接 Rebuild → 常驻转盘冒出来，勾选框（读 wheel.on）却是未勾选；点开再关只是当场藏，重载又出来。
--   → 一开始就是「关」：只有 W.Enable() 能打开（总开关 wheel.on = true 时登录事件 / 设置里勾选才调），显示只认总开关这一个键
W.off = true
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
function W.On()   -- 12-15 默认开：先跑一次性迁移（组队信标 WheelHook.lua 里的 ns.WheelMigrate；没有信标 = 照旧只认 on = true）
    if ns.WheelMigrate then ns.WheelMigrate() end
    local o = ns.db and ns.db.wheel; return o ~= nil and o.on == true
end
-- 使用方式：没设过 / 认不得 = "dock"（常驻显示，12-14 起默认）
function W.Mode() local m = opt().mode; if m == "hold" or m == "click" then return m end return "dock" end
function W.Layout() local l = opt().layout; if l == "ring" or l == "col" then return l end return "row" end   -- 12-14 用户拍板：常驻默认横排（一圈只对按键弹出式有意义）
-- 常驻时平时收成小点（12-14 默认开；o.fold = false = 一直展开）
function W.Fold() return W.Mode() == "dock" and opt().fold ~= false end
W.FOLD_DELAY = 0.4   -- 鼠标离开转盘多久收回小点（秒）
W.DOT = { s = 18, m = 22, l = 26 }
W.DEF_X, W.DEF_Y = 360, -80   -- 常驻默认位置：屏幕中心往右 360、往下 80（人物右下方，不压动作条）
local function me() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?") end
function W.DockPos()
    local p = opt().dockPos
    p = type(p) == "table" and p[me()]
    if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) then return tonumber(p[1]), tonumber(p[2]) end
    return W.DEF_X, W.DEF_Y, true
end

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
    if not cat then
        -- 12-30 GI-516：部分带进食充分 BUFF 的食物在 DB2 挂在 0/8（如松仁黄油/徘徊者肉排/朝阳鸡蛋卷），按 BuffKind 归食物
        if W.BuffKind and W.BuffKind(id) == "F" then return "food", "i" .. id end
        return nil
    end
    if ONE[cat] then return cat, cat end
    if cat == "scroll" then
        local name = info(id)
        if name then return cat, "s" .. name:gsub("%s*[IVX]+$", "") end
    elseif cat == "food" then
        -- 12-30 GI-516：所有带 BUFF 的食物（含无限服自定义团本食物如 250069 / 嫩狼肉排等）各自独立一格，不与普通食物或其它 BUFF 食物挤同一格被高装等顶掉
        if W.BuffKind and W.BuffKind(id) then return cat, "i" .. id end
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

-- 12-15 用户截图（竖排转盘里有晨露酒等）「不带BUFF的，都不要放这里了」→ 转盘默认只放用了会给持续 BUFF 的消耗品：
--   判据 = WheelBuffData 物品 → 光环 / 临时附魔对照表能对上（W.BuffKind，WheelBuff.lua）：药剂 / 合剂 / BUFF 食物 / 卷轴 / 武器油磨刀石 / 朗姆酒火酒等
--   12-15 用户拍板：抗性（防护）药水算带 BUFF（WheelBuffData 收了它们的吸收光环），默认放
--   不带 BUFF 的：治疗石 / 治疗药水 / 法力药水（含法力宝石）/ 绷带 / 自由行动等其他药水（对照表里没有的抗性药水也归这里）→ 设置「转盘也放药水 / 治疗石 / 绷带等即用品」（o.instant = true，默认关）勾上才放
--   普通食物 / 水（只回血回蓝，如晨露酒）：勾上也不放（原来「食物 / 饮料」类整类上转盘是为了脱战吃喝方便；用户拍板这里只放带 BUFF 的）
--   WheelBuff.lua 没加载（W.BuffKind 不在）= 照旧全放，免得转盘空掉
W.INSTANT = { hs = true, heal = true, mana = true, bandage = true, resist = true, other = true }
function W.InstantOn() return opt().instant == true end
-- 12-16 GI-476（法师「转盘不显示自己做的水和面包，怎么都调不出来」）：
--   ① 设置「转盘也放普通食物 / 水」（o.food = true，默认关，保持 12-15「只放带 BUFF」的拍板）勾上 → 食物 / 饮料类不带 BUFF 的也放（法师造的水和面包、晨露酒等）
--   ② 管理物品里「置顶」的物品一律上转盘（原来置顶了也被「不带 BUFF」挡掉 = 怎么都调不出来）
function W.FoodOn() return opt().food == true end
function W.NoBuff(id, cat)
    if not W.BuffKind or W.BuffKind(id) then return nil end
    if W.InstantOn() and W.INSTANT[cat] then return nil end
    if cat == "food" and W.FoodOn() then return nil end
    return true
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
                        ord = W.ORD[cat] or 99, hidden = hide[id] and true or nil, off = cats[cat] == false or nil, nobuff = W.NoBuff(id, cat) }
                    all[#all + 1] = c
                    if not c.hidden and not c.off and (not c.nobuff or c.pin) then   -- 置顶的不受「只放带 BUFF」限制（GI-476）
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
if self:GetAttribute("gi-mode") == "dock" then
  if down then
    local dot = ring:GetFrameRef("dot")
    if ring:GetAttribute("gi-fold") and dot then
      if dot:IsShown() then dot:Hide(); ring:Hide() else dot:Show() end
    elseif ring:IsShown() then ring:Hide() else ring:Show() end
  end
  return false
end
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
-- 扇区按钮：点了照常用（放行），之后收起转盘（常驻模式 gi-dock = 不收）
W.SNIP_BTN_PRE = [=[return nil, "used"]=]
W.SNIP_BTN_POST = [=[if owner:GetAttribute("gi-dock") then return end
owner:SetAttribute("gi-sticky", nil); owner:Hide()]=]
-- 小点（self = DOT）的 _onenter：展开转盘，交给暴雪的安全自动隐藏（鼠标离开转盘矩形 gi-delay 秒后 Hide；每次展开都重新登记，计时从头算）
W.SNIP_DOT = [=[
local ring = self:GetFrameRef("ring")
if ring and ring:GetAttribute("gi-fold") then
  ring:Show()
  ring:RegisterAutoHide(ring:GetAttribute("gi-delay") or 0.4)
end
]=]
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
    ring:SetClampedToScreen(true)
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

    -- 常驻模式的拖动把手（非安全按钮，挂在转盘上：一圈 = 中间圆心，横 / 竖排 = 头上一小块）；拖 = 挪位置，右键 = 打开设置
    local grip = CreateFrame("Button", nil, ring)
    grip:SetSize(40, 40)
    grip:SetPoint("CENTER")
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    grip:RegisterForClicks("RightButtonUp")
    grip.tex = tex(grip, "ARTWORK")
    grip.tex:SetAllPoints()
    grip.tex:SetColorTexture(1, 0.82, 0, 0.25)
    grip:SetScript("OnDragStart", W.StartMove)
    grip:SetScript("OnDragStop", W.StopMove)
    grip:SetScript("OnClick", function() if ns.JumpToSetting then pcall(ns.JumpToSetting, "wheel.on") end end)
    grip:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("快速吃药转盘", "Consumable wheel"))
        GameTooltip:AddLine(opt().dockLock and L("位置已锁定（设置里可解锁）", "Position locked (unlock in settings)") or L("拖动 = 挪位置（Shift + 拖任意一格也行）", "Drag to move (or Shift-drag any slot)"), 1, 1, 1)
        GameTooltip:AddLine(L("右键 = 打开设置 · 左键一格 = 使用 · 右键一格 = 置顶", "Right-click: settings · click a slot to use · right-click a slot to pin"), 0.6, 0.6, 0.6)
        if W.SumTip then W.SumTip() end
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    grip:Hide()
    W.grip = grip

    -- 12-14 小点（常驻 + 收起时）：鼠标进来 = 受限 _onenter 展开转盘（战斗中也行）；拖 = 挪位置；右键 = 设置；⛔ 不 SetScript OnEnter / OnLeave（模板自己的）
    local dot = CreateFrame("Frame", "GIFvWheelDot", UIParent, "SecureHandlerEnterLeaveTemplate")
    dot:SetSize(W.DOT.m, W.DOT.m)
    dot:SetFrameStrata("MEDIUM")
    dot:SetClampedToScreen(true)
    dot:SetPoint("CENTER", UIParent, "CENTER", W.DEF_X, W.DEF_Y)
    dot:EnableMouse(true)
    dot:RegisterForDrag("LeftButton")
    dot:Hide()
    if dot.SetFrameRef then dot:SetFrameRef("ring", ring) elseif SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(dot, "ring", ring) end
    if ring.SetFrameRef then ring:SetFrameRef("dot", dot) elseif SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(ring, "dot", dot) end
    dot:SetAttribute("_onenter", W.SNIP_DOT)
    ring:SetAttribute("gi-delay", W.FOLD_DELAY)
    -- 12-16 用户「这个按钮美化下，炫酷点」：纯色圆点 → 宝珠：外发光（状态色，缺必备时呼吸闪）+ 金边 + 黑描边 + 状态色珠体 + 中间药水图标 + 左上高光；「缺 N」描边大字 + 深色底
    local MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
    dot.glow = tex(dot, "BACKGROUND", "Interface\\Buttons\\UI-ActionButton-Border")
    dot.glow:SetPoint("CENTER")
    dot.glow:SetBlendMode("ADD")
    dot.glow:SetDrawLayer("BACKGROUND", 0)
    dot.rim = tex(dot, "BACKGROUND", MASK)
    dot.rim:SetPoint("CENTER")
    dot.rim:SetDrawLayer("BACKGROUND", 1)
    dot.rim:SetVertexColor(1, 0.78, 0.25, 1)
    dot.edge = tex(dot, "BACKGROUND", MASK)
    dot.edge:SetPoint("CENTER")
    dot.edge:SetDrawLayer("BACKGROUND", 2)
    dot.edge:SetVertexColor(0, 0, 0, 0.9)
    dot.bg = tex(dot, "ARTWORK", MASK)
    dot.bg:SetPoint("CENTER")
    dot.bg:SetDrawLayer("ARTWORK", 0)
    dot.bg:SetVertexColor(1, 0.82, 0, 0.9)
    dot.icon = dot:CreateTexture(nil, "ARTWORK")
    dot.icon:SetDrawLayer("ARTWORK", 1)
    dot.icon:SetPoint("CENTER")
    if not (SetPortraitToTexture and pcall(SetPortraitToTexture, dot.icon, "Interface\\Icons\\INV_Potion_54")) then dot.icon:SetTexture(nil) end
    dot.shine = tex(dot, "OVERLAY", MASK)
    dot.shine:SetVertexColor(1, 1, 1, 0.35)
    dot.shine:SetBlendMode("ADD")
    if dot.glow.CreateAnimationGroup then   -- 缺必备时外发光呼吸（WheelBuff.lua 按状态 Play / Stop）
        local ok, g = pcall(dot.glow.CreateAnimationGroup, dot.glow)
        local a = ok and g and g:CreateAnimation("Alpha")
        if a and a.SetFromAlpha then
            a:SetFromAlpha(0.25); a:SetToAlpha(1); a:SetDuration(0.7); a:SetSmoothing("IN_OUT")
            g:SetLooping("BOUNCE"); dot.pulse = g
        end
    end
    dot.pill = tex(dot, "BORDER", "Interface\\Buttons\\WHITE8X8")
    dot.pill:SetVertexColor(0.25, 0.02, 0.02, 0.8)
    dot.txt = dot:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dot.txt:SetPoint("LEFT", dot, "RIGHT", 6, 0)
    do local f, s = dot.txt:GetFont(); if f then dot.txt:SetFont(f, (s or 10) + 2, "OUTLINE") end end
    dot.txt:SetShadowOffset(1, -1)
    dot.pill:SetPoint("TOPLEFT", dot.txt, "TOPLEFT", -4, 3)
    dot.pill:SetPoint("BOTTOMRIGHT", dot.txt, "BOTTOMRIGHT", 4, -3)
    dot.pill:Hide()
    dot:SetScript("OnDragStart", W.StartMove)
    dot:SetScript("OnDragStop", W.StopMove)
    dot:SetScript("OnMouseUp", function(_, button) if button == "RightButton" and ns.JumpToSetting then pcall(ns.JumpToSetting, "wheel.on") end end)
    W.dot = dot

    W.btn, W.slot = {}, {}   -- 扇区按钮按需建（Rebuild 用到第几格才建第几格，战斗外）
    -- 常驻模式：快捷键（SNIP_KEY 受限环境）切显示 / 隐藏 → 这里只记进存档（纯 Lua 表，战斗中也能写；父框 UIParent 被 Alt+Z 藏起来时 IsShown 还是 true，不算）
    --   收成小点时记的是小点的显示 / 隐藏（转盘自己展开 / 收起是常态，不算）
    ring:HookScript("OnHide", function() if W.Mode() == "dock" and not W.Fold() and not W.off and not W.quiet and not ring:IsShown() then opt().dockHide = true end end)
    ring:HookScript("OnShow", function() if W.Mode() == "dock" and not W.Fold() and not W.off and not W.quiet then opt().dockHide = nil end end)
    dot:HookScript("OnHide", function() if W.Fold() and not W.off and not W.quiet and not dot:IsShown() then opt().dockHide = true end end)
    dot:HookScript("OnShow", function() if W.Fold() and not W.off and not W.quiet then opt().dockHide = nil end; if W.Buffs then W.Buffs() end end)
    -- 收回小点时：清掉指着的格子 / 我们的鼠标提示（非安全，只动字）
    ring:HookScript("OnHide", function() W.hover = nil; if W.tipOn and GameTooltip then W.tipOn = nil; GameTooltip:Hide() end end)
    ring:HookScript("OnShow", function() W.shownAt = GetTime and GetTime() or 0; W.Counts(); W.Cooldowns(); if W.Buffs then W.Buffs() end end)
    ring:HookScript("OnUpdate", function(_, el) W.Tick(el) end)
    return true
end

local function shift() return IsShiftKeyDown and IsShiftKeyDown() and true or false end
local BTN_HOOKS = {
    OnEnter = function(b) W.hover = b.i; W.SlotTip(b, b.i) end,
    OnLeave = function(b) if W.hover == b.i then W.hover = nil end; if W.tipOn and GameTooltip then W.tipOn = nil; GameTooltip:Hide() end end,
    OnDragStart = function() if shift() then W.StartMove() end end,
    OnDragStop = W.StopMove,
    OnMouseUp = function(b, button) if button == "RightButton" then W.SlotClick(b.i, shift()) end end,
}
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
    -- 12-14 BUFF 状态的边框 / 剩余时间 / 红角标：WheelBuff.lua 用到才建（W.BuffRegions，非安全贴图 / 字，战斗中也能建能改）
    b.icon = tex(b, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 3)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.i = i
    -- 常驻模式：Shift + 拖 = 挪整个转盘；右键 = 置顶 / Shift + 右键 = 隐藏（非安全钩子，只改存档；战斗中 = 脱战生效）；钩子 24 格共用一套函数
    b:RegisterForDrag("LeftButton")
    for ev, fn in pairs(BTN_HOOKS) do b:HookScript(ev, fn) end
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
    if W.off then return false end   -- 12-15 总开关关着（或还没 Enable）：一个框体都不建、不显示
    if not W.Frames() then return false end
    if combat() then W.dirty = true; W.Hint(); return false end
    local o = opt()
    local mode, lay = W.Mode(), W.Layout()
    local dock = mode == "dock"
    local list = W.Scan()
    W.list = list
    local size = W.SIZES[o.size or "m"] or W.SIZES.m
    local n = #list
    -- 常驻一圈：一圈最多 16 格（不分内外圈更好点）；弹出式照旧内圈 10
    local max1 = dock and 16 or W.MAX1
    local n1 = math.min(n, max1)
    local n2 = math.min(n - n1, W.MAX1 + W.MAX2 - max1)
    local r1 = math.max(size * 1.6, (size + 8) / (2 * math.sin(math.pi / math.max(n1, 3))))
    local r2 = r1 + size + 12
    if n2 > 0 then r2 = math.max(r2, (size + 8) / (2 * math.sin(math.pi / math.max(n2, 3)))) end
    local outer = n2 > 0 and r2 or r1
    local half = math.floor(outer + size / 2 + 8)
    local line = dock and lay ~= "ring"
    local GRIP, STEP = 14, size + 4
    if dock and n == 0 then half = math.floor(size * 0.9) end
    local g = { n1 = n1, n2 = n2, r1 = r1, r2 = r2, dead = (r1 * 0.4) ^ 2, split = ((r1 + r2) / 2) ^ 2, vx = {}, vy = {}, half = half }
    W.geo = g
    local ring, key, grip = W.ring, W.key, W.grip
    if line and n > 0 then
        local len = GRIP + 6 + n * STEP
        if lay == "row" then ring:SetSize(len, size + 8) else ring:SetSize(size + 8, len) end
    else
        ring:SetSize(half * 2, half * 2)
    end
    ring.bg:SetSize(half * 2, half * 2)
    ring.bg:SetVertexColor(0, 0, 0, dock and 0.22 or 0.45)
    ring.bg:SetShown(not line or n == 0)
    ring.hub:SetShown(not line or n == 0)
    ring.name:ClearAllPoints()
    ring.sub:ClearAllPoints()
    if line and n > 0 then
        ring.name:SetPoint("BOTTOM", ring, "TOP", 0, 16)
        ring.sub:SetPoint("BOTTOM", ring, "TOP", 0, 3)
    else
        ring.name:SetPoint("CENTER", 0, 6)
        ring.sub:SetPoint("TOP", ring.name, "BOTTOM", 0, -2)
    end
    ring.name:SetText(n == 0 and (dock and L("包里没有消耗品", "No consumables") or L("包里没有可用的消耗品", "No consumables in your bags")) or "")
    ring.sub:SetText("")
    ring:SetAttribute("gi-n1", n1)
    ring:SetAttribute("gi-n2", n2)
    ring:SetAttribute("gi-dead", g.dead)
    ring:SetAttribute("gi-split", g.split)
    ring:SetAttribute("gi-half", half)
    ring:SetAttribute("gi-dock", dock and 1 or nil)
    ring:SetFrameStrata(dock and "MEDIUM" or "DIALOG")   -- 常驻别压在背包 / 地图等窗口上面；弹出式照旧最上层
    W.ScreenSize()
    key:SetAttribute("gi-pos", o.pos == "center" and "center" or "mouse")
    key:SetAttribute("gi-mode", mode)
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
            if line and lay == "row" then b:SetPoint("CENTER", ring, "LEFT", GRIP + 6 + (i - 1) * STEP + STEP / 2, 0)
            elseif line then b:SetPoint("CENTER", ring, "TOP", 0, -(GRIP + 6 + (i - 1) * STEP + STEP / 2))
            else b:SetPoint("CENTER", ring, "CENTER", math.cos(a) * r, math.sin(a) * r) end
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
    -- 拖动把手：一圈 = 中间圆心（内圈半径的一半）；横排 = 左头；竖排 = 顶头；弹出式不要
    grip:ClearAllPoints()
    if line and n > 0 then
        if lay == "row" then grip:SetSize(GRIP, size); grip:SetPoint("LEFT", ring, "LEFT", 2, 0)
        else grip:SetSize(size, GRIP); grip:SetPoint("TOP", ring, "TOP", 0, -2) end
        grip.tex:SetAlpha(1)
    else
        local d = math.floor(n == 0 and size * 1.2 or math.max(36, math.min(r1 * 0.9, r1 * 2 - size - 6)))
        grip:SetSize(d, d)
        grip:SetPoint("CENTER", ring, "CENTER", 0, 0)
        grip.tex:SetAlpha(0)   -- 一圈的圆心本身就有底色（ring.hub），把手透明
    end
    grip:SetShown(dock)
    local hub = dock and math.max(40, grip:GetWidth() or 40) or 70
    ring.hub:SetSize(hub, hub)
    W.dirty = nil
    W.quiet = true
    -- 收成小点：转盘锚在小点上（一圈 = 圆心对小点；横排 / 竖排 = 拖动把手对小点）
    local fold, dot = dock and W.Fold(), W.dot
    W.foldAt = (line and n > 0) and (lay == "row" and { "LEFT", -(2 + GRIP / 2), 0 } or { "TOP", 0, 2 + GRIP / 2 }) or { "CENTER", 0, 0 }
    ring:SetAttribute("gi-fold", fold and 1 or nil)
    local ds = W.DOT[o.size or "m"] or W.DOT.m
    dot:SetSize(ds, ds)
    dot.glow:SetSize(ds * 2.1, ds * 2.1)
    dot.rim:SetSize(ds + 6, ds + 6)
    dot.edge:SetSize(ds + 3, ds + 3)
    dot.bg:SetSize(ds, ds)
    dot.icon:SetSize(ds * 0.66, ds * 0.66)
    dot.shine:SetSize(ds * 0.42, ds * 0.3)
    dot.shine:ClearAllPoints(); dot.shine:SetPoint("CENTER", dot, "CENTER", -ds * 0.16, ds * 0.2)
    if fold and dot.GetFrameLevel and ring.SetFrameLevel then pcall(function() ring:SetFrameLevel(dot:GetFrameLevel() + 3) end) end   -- 展开时转盘（圆心把手）盖在小点上面
    W.AutoHide(fold)
    if dock then
        W.Place()
        local a = tonumber(o.alpha) or 1
        ring:SetAlpha(a * (n == 0 and 0.5 or 1))
        dot:SetAlpha(a)
        if fold then
            if o.dockHide then dot:Hide(); ring:Hide()
            else
                dot:Show()
                -- 正指着转盘（背包变化重建）就留着，交给自动隐藏；否则收回小点
                local over = MouseIsOver and ring:IsShown() and select(2, pcall(MouseIsOver, ring))
                if over ~= true then ring:Hide() end
            end
        else
            dot:Hide()
            if o.dockHide then ring:Hide() else ring:Show() end
        end
    else
        dot:Hide()
        ring:SetAlpha(1)
        if W.wasDock then ring:Hide() end
    end
    W.quiet = nil
    W.wasDock = dock
    W.Counts()
    W.Cooldowns()
    W.Hint()
    if W.Buffs then W.Buffs() end
    return true
end
-- 安全自动隐藏（⛔ 只在战斗外调；战斗中展开靠小点的受限 _onenter 自己登记）：收成小点 = 登记（离开 0.4 秒收起），否则注销（免得一直展开的被收掉）
function W.AutoHide(on)
    local ring = W.ring
    if not ring or combat() then return end
    if on then
        if RegisterAutoHide then pcall(RegisterAutoHide, ring, W.FOLD_DELAY) end
    elseif W.autoHideOn and UnregisterAutoHide then
        pcall(UnregisterAutoHide, ring)
    end
    W.autoHideOn = on and true or nil
end
-- 常驻位置（⛔ 只在战斗外）：存的是相对屏幕中心的偏移，按角色
--   收成小点时：小点摆在存的位置，转盘锚在小点上；一直展开时：转盘中心摆在存的位置（小点藏着，也跟过去）
function W.Place()
    local ring, dot = W.ring, W.dot
    if not ring or combat() then return end
    local x, y = W.DockPos()
    if dot then
        dot:ClearAllPoints()
        dot:SetPoint("CENTER", UIParent, "CENTER", x, y)
    end
    ring:ClearAllPoints()
    if dot and W.Fold() then
        local a = W.foldAt or { "CENTER", 0, 0 }
        ring:SetPoint(a[1], dot, "CENTER", a[2], a[3])
    else
        ring:SetPoint("CENTER", UIParent, "CENTER", x, y)
    end
end
-- 挪的是哪个：收成小点 = 小点（转盘锚在它上面跟着走）；一直展开 = 转盘
local function mover() if W.Fold() and W.dot then return W.dot end return W.ring end
function W.StartMove()
    local ring = W.ring
    if not ring or combat() or W.Mode() ~= "dock" or opt().dockLock then return end
    local f = mover()
    f:SetMovable(true)
    f:StartMoving()
    W.moving = f
end
function W.StopMove()
    local ring = W.ring
    if not (W.moving and ring) then return end
    local f = W.moving == true and ring or W.moving
    W.moving = nil
    f:StopMovingOrSizing()
    pcall(f.SetUserPlaced, f, false)   -- 位置我们自己存（按角色），别让游戏的 layout-cache 也记一份
    local cx, cy = f:GetCenter()
    local px, py = UIParent:GetCenter()
    if cx and px then
        local o = opt()
        o.dockPos = type(o.dockPos) == "table" and o.dockPos or {}
        o.dockPos[me()] = { math.floor(cx - px + 0.5), math.floor(cy - py + 0.5) }
    end
    W.Place()
end
function W.ResetPos()
    local o = opt()
    if type(o.dockPos) == "table" then o.dockPos[me()] = nil; if not next(o.dockPos) then o.dockPos = nil end end
    W.Place()
end
-- 右键一格：置顶 / 取消置顶；Shift + 右键：隐藏这一种（只改存档，W.Set 战斗中自己等脱战）
function W.SlotClick(i, shift)
    local c = W.slot and W.slot[i]
    if not c or W.Mode() ~= "dock" then return end
    local nm = c.name or (info(c.id)) or ("#" .. c.id)
    if shift then
        if W.ToggleHide then W.ToggleHide(c.id) end
        if ns.Print then ns.Print(L("吃药转盘：已隐藏 ", "Wheel: hid ") .. nm .. L("（管理物品可恢复）", " (Manage to restore)")) end
    elseif W.TogglePin then
        local was, nb = c.pin, c.nobuff
        W.TogglePin(c.id)
        if ns.Print then ns.Print(L("吃药转盘：", "Wheel: ") .. (was and L("已取消置顶 ", "unpinned ") or L("已置顶 ", "pinned ")) .. nm .. (was and nb and L("（无BUFF已撤下，勾选「也放普通食物/水」可自动显示）", " (plain removed; enable plain food)") or "")) end
    end
end
-- 常驻模式鼠标指上去：物品提示 + 操作说明（非安全）
function W.SlotTip(b, i)
    local c = W.slot and W.slot[i]
    if not (c and GameTooltip) or W.Mode() ~= "dock" then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(c.id) else GameTooltip:SetText(c.name or ("#" .. c.id)) end
    if W.BuffTip then W.BuffTip(c) end
    GameTooltip:AddLine((c.pin and c.nobuff) and L("左键使用 · 右键取消置顶（无BUFF将撤下）· Shift+右键隐藏 · Shift+拖挪位置", "Click: use · Right: unpin (removes) · Shift-right: hide · Shift-drag: move")
        or L("左键使用 · 右键置顶 / 取消 · Shift + 右键隐藏 · Shift + 拖挪位置", "Click: use · Right: pin/unpin · Shift-right: hide · Shift-drag: move"), 0.6, 0.8, 1)
    GameTooltip:Show()
    W.tipOn = true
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
    if W.Mode() ~= "hold" or ring:GetAttribute("gi-sticky") then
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
        local m = W.Mode()
        ring.name:SetText(m == "dock" and (W.SumText and W.SumText() or "") or m == "click" and L("点一格使用", "Click one to use") or L("移向一格，松开使用", "Point at one, release to use"))
        ring.sub:SetText(m == "dock" and "" or L("中间松开 = 取消", "Release in the middle to cancel"))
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
    if not W.On() then return end   -- 12-15 显示只认总开关 wheel.on（勾选框读的同一个键）
    W.off = nil
    if combat() then W.pendInit = true; if ns.Print then ns.Print(L("吃药转盘：脱战后生效", "Consumable wheel: active after combat")) end; return end
    W.Rebuild()
    local o = opt()
    if W.Mode() == "dock" and not o.dockTold then   -- 常驻模式第一次出来：聊天框说一句在哪、怎么用（只说一次）
        o.dockTold = true
        if ns.Print then ns.Print(W.Fold() and L("吃药转盘已常驻在屏幕上（人物右下方的小圆点）：鼠标移上去展开 · 左键一格 = 使用（战斗中可点）· 拖小点 = 挪位置 · 右键小点 = 设置；小点红 = 必备 BUFF 没吃齐",
            "Consumable wheel is docked as a small dot (lower right of your character): hover to expand · click a slot to use (works in combat) · drag the dot to move · right-click for settings; red dot = missing a must-have buff")
            or L("吃药转盘已常驻在屏幕上（人物右下方）：左键一格 = 使用（战斗中可点）· 拖把手（横排左头 / 一圈圆心）= 挪位置 · 右键把手 = 设置（排列 / 锁定 / 透明度 / 隐藏）",
            "Consumable wheel is now on screen (lower right of your character): click a slot to use (works in combat) · drag the handle (left end / ring center) to move · right-click it for settings")) end
    end
end
-- 常驻模式：显示 / 隐藏（设置项 · /giwheel；⛔ 战斗中只记下，脱战生效——快捷键走受限 snippet，战斗中也能切）
function W.SetDockShown(v)
    if W.off then return end   -- 12-15 总开关关着：/giwheel、子项都不许把转盘拉出来（DD 包里斜杠命令一直在）
    opt().dockHide = (not v) or nil
    if combat() then W.dirty = true; W.Hint(); return end
    W.Rebuild()
end
-- 关掉：收起转盘 + 解除快捷键（不留一个按了没反应的键）；下次登录不再加载
function W.Disable()
    W.off = true
    if combat() then W.pendOff = true; return end
    W.pendOff = nil
    W.AutoHide(false)
    if W.ring then W.ring:Hide() end
    if W.dot then W.dot:Hide() end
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
    "GET_ITEM_INFO_RECEIVED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "CHARACTER_POINTS_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
-- 12-14 BUFF 显示：只听自己的光环 / 装备变化（武器油磨刀石），标脏；下面 OnUpdate 节流重画（剩余时间每秒走一次）
if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player"); pcall(ev.RegisterUnitEvent, ev, "UNIT_INVENTORY_CHANGED", "player")
else pcall(ev.RegisterEvent, ev, "UNIT_AURA"); pcall(ev.RegisterEvent, ev, "UNIT_INVENTORY_CHANGED") end
ev:SetScript("OnUpdate", function(_, el)
    W.bacc = (W.bacc or 0) + (el or 0)
    if W.bacc < (W.buffDirty and 0.2 or 1) then return end
    W.bacc = 0
    if W.off or not W.Buffs then return end
    local r, d = W.ring, W.dot
    if (r and r:IsShown()) or (d and d:IsShown()) then W.buffDirty = nil; local ok, err = pcall(W.Buffs); if not ok then W.lastErr = err end end
end)
local function later()
    if W.queued then return end
    W.queued = true
    local function go() W.queued = nil; if not W.off then W.Rebuild() end end
    if C_Timer and C_Timer.After then C_Timer.After(0.4, go) else go() end
end
W.Later = later
ev:SetScript("OnEvent", function(_, e, a1)
    local ok, err = pcall(function()
        -- 12-15 登录 / 进世界：总开关开着才打开（DD 包并进主插件时这里登录就会跑；常规包由组队信标按开关 LoadAddOn）
        if W.off and (e == "PLAYER_LOGIN" or e == "PLAYER_ENTERING_WORLD") then if W.On() then W.Enable() end; return end
        if W.off and not (e == "PLAYER_REGEN_ENABLED" and W.pendOff) then return end
        if e == "UNIT_AURA" or e == "UNIT_INVENTORY_CHANGED" then if a1 == nil or a1 == "player" then W.buffDirty = true end
        elseif e == "PLAYER_SPECIALIZATION_CHANGED" or e == "CHARACTER_POINTS_CHANGED" then W.mustKey = nil; W.buffDirty = true
        elseif e == "BAG_UPDATE_COOLDOWN" then W.Cooldowns()
        elseif e == "BAG_UPDATE_DELAYED" then
            W.buffDirty = true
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
if ns.db and IsLoggedIn and IsLoggedIn() and W.On() then local ok, err = pcall(W.Enable); if not ok then W.lastErr = err end end
