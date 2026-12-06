-- 12-06 GI-425（玩家 哒啦滴哒啦，德鲁伊，插件 1.10.2）「如果人物在游泳是否可以自动替换[海加尔邮政扣环]这个饰品增加游泳速度」
--   海加尔邮政扣环 260308（饰品；装备效果 1284734「Mod Speed 05」= 跑速 +5% + 游泳速度 +5%，被动、没有「使用：」）
--     ⚠️ 客户端 ItemSparse（1.60.1.71309）没有它的名字行（服务器 / 热修下发）→ 全按物品号认；名字读不到就用写死的「海加尔邮政扣环 / Hyjal Postal Buckle」
--   做法：游泳（IsSwimming；德鲁伊水栖形态也算）连续约 1.5 秒、不在战斗、不坐飞行点 → 戴上；出水连续约 3 秒 → 换回原装（水面上一沉一浮不来回换）
--     换装执行 / 忙排队（战斗 = 脱战后）/ 存档 / 弹字全用 MountTrinket.lua 那一套；存档 ns.db.mtSwaps[角色][13 或 14] = { 原装, 260308, z = "sw", w = true }（/reload 后照样换回）
--   优先级：委任徽章（z = "ad"）> 游泳扣环（z = "sw"）> 上马胡萝卜
--     ① 不占委任徽章那格（AC.Lock 原函数对任何 z 记录 / 区域里戴着的黎明饰品都锁）
--     ② 顶胡萝卜那格时，MT.Do 先读那格旧记录的原装 r[1] → 出水换回的是玩家自己的饰品，不是胡萝卜（不会链式换）
--     ③ 戴着扣环（判定在游泳）时两格饰品都不许胡萝卜动（水里骑速不算，免得胡萝卜挪去另一格多换一次）
--   玩家水里自己摘了扣环 = 尊重，到出水为止不再戴；两格都是主动饰品 = 不换，每次下水提示一次
--   开关 ns.db.mtOpt.sw（nil = 默认开；内核桩 MountSwimStub.lua 放设置勾选，菜单「换哪些」多一行同一个键）；「上马换饰品」总开关关着也不换（GI-400 / 403：关了总开关别再自动换饰品），关掉时戴着 = 当场换回
--   检测：游泳没有事件 → 每 0.5 秒看一眼 IsSwimming，只在「开着且背包 / 身上有扣环」或「有没换回的扣环记录」时跑，没有就停
--     （BAG_UPDATE_DELAYED → AC.Want、每次排换装 → AC.Acts 时再起）；不注册战斗日志、不建 OnUpdate、不建框体
--   ⛔ 不改 MountTrinket.lua / MountCommission.lua：包一层 MT.AC 的 Acts / Lock / Lost / Want 和 MT.CatStatus / CatTip（HOLD 时这个文件不在 = 一切照旧）
--   ⛔ HOLD：本文件和内核 MountSwimStub.lua 一起登记在各自的 _hold.txt，没在游戏里实测前不进发行包
local _, ns = ...; ns = _G.GearInsightForever or ns
local MT = ns.MountTrinket
local AC = MT and MT.AC
if not AC then return end
local L, gi = ns.L, GetInventoryItemID   -- 12-06 省 _Mount 内存：不另包函数
local ID, S = 260308, { n = 0 }   -- S：on = 判定在游泳（去抖后）· n = 和 on 不一样已连着几次 · run = 定时在跑 · skip = 玩家水里摘了 · told = 这次下水提示过两格主动
local cnt = C_Item and C_Item.GetItemCount or GetItemCount   -- 《无限》没有全局 GetItemCount（11-25）→ 新接口优先；身上戴着的也算
local A, K, Lo, W, CS, CT = AC.Acts, AC.Lock, AC.Lost, AC.Want, MT.CatStatus, MT.CatTip
local function on() return MT.Opt("sw") and not MT.Off() end
-- 我们戴上的扣环那格 → 槽位, 记录
local function mine()
    local r = MT.Rec() or {}
    for sl = 13, 14 do if r[sl] and r[sl].z == "sw" then return sl, r[sl] end end
end

-- 每 0.5 秒一次：游泳状态和判定不一样连着 3 次（1.5 秒）下水 / 6 次（3 秒）出水才翻；翻了让调度员排一遍
local tick
local function go()
    if S.run then return end
    if mine() or (on() and (cnt and cnt(ID) or 0) > 0) then S.run = true; C_Timer.After(0.5, tick)
    else S.on, S.n = nil, 0 end
end
local function step()
    S.run = nil
    local ok, w = pcall(IsSwimming)
    w = (ok and w) and true or false
    if w == (S.on or false) then S.n = 0 else S.n = S.n + 1 end
    local sl, r = mine()
    if S.n >= (w and 3 or 6) then
        S.on, S.n = w or nil, 0
        if not w then S.skip, S.told = nil, nil end
        MT.wait = true; pcall(MT.Sync)
    elseif sl and r.w and gi("player", sl) ~= ID and not MT.stepping then MT.wait = true; pcall(MT.Sync) end   -- 玩家水里自己摘了：让 MT.Step 清记录（→ AC.Lost 记 skip）
    go()
end
function tick() pcall(step) end

-- 戴哪一格（同 MountCommission.lua 的 Pick 思路）：委任徽章锁的格不碰；空格 > 胡萝卜那格（底下是被动饰品）> 被动的那件（都被动 = 物品等级低的，一样低 = 下格）；主动饰品不换
local function pick()
    local rec, best, bv = MT.Rec() or {}, nil, nil
    local f = C_Item and C_Item.GetItemSpell or GetItemSpell
    for sl = 13, 14 do
        local r = rec[sl]
        if not K(sl) then
            local sp = r and gi("player", sl) == r[2]   -- 胡萝卜那格：看底下玩家自己的饰品
            local u = sp and r[1] or (not sp and (GetInventoryItemLink("player", sl) or gi("player", sl))) or false
            local v = 0
            if u then
                local ok, s = pcall(f, u)
                if ok and s ~= nil then v = nil
                else local ok2, _, _, _, l = MT.itemInfo(MT.idOf(u)); v = (sp and 1 or 2) + (ok2 and tonumber(l) or 0) / 1e4 end
            end
            if v and (not bv or v <= bv) then best, bv = sl, v end
        end
    end
    return best
end

-- 这一步：戴着扣环、不在游泳 / 关了 → 换回原装；判定在游泳、没戴 → 戴上
local function acts()
    local sl, r = mine()
    local want = S.on and on()
    if sl then
        if want or gi("player", sl) ~= ID then return end
        local o = r[1]
        if o and not MT.FindOrig(o) then   -- 原装不在背包（卖了 / 进银行）：放弃，别让 MT.Do 弹委任徽章那句
            MT.SetSlot(sl, nil)
            MT.Note("msg", MT.Name(o) .. L(" 不在背包里，扣环没换回", " is not in your bags - buckle left on"))
            return
        end
        return { slot = sl, back = true, say = L("已换回 原装", "Swapped back your trinket") }
    end
    if not want or S.skip or (UnitOnTaxi and UnitOnTaxi("player")) or gi("player", 13) == ID or gi("player", 14) == ID then return end
    local b, s = MT.FindOrig(ID)
    local e = b and { b = b, s = s, id = ID, link = MT.slotLink(b, s) }
    if not (e and MT.Usable(e)) then return end
    local t = pick()
    if not t then
        if not S.told then S.told = true; MT.Note("msg", L("两格都是主动饰品，没戴海加尔邮政扣环", "Both trinkets have Use effects: Hyjal Postal Buckle not equipped")) end
        return
    end
    local n = MT.Name(e.link or ID)
    if n:sub(1, 1) == "#" then n = L("海加尔邮政扣环", "Hyjal Postal Buckle") end
    return { slot = t, e = e, z = "sw", say = L("已戴上 ", "Equipped ") .. n .. L("（游泳）", " (swimming)") }
end

function AC.Acts()
    local t = A()
    local a = acts()
    go()
    if a then t[#t + 1] = a end
    return t
end
function AC.Lock(sl) return K(sl) or (S.on and (sl == 13 or sl == 14) and mine() ~= nil) or false end
function AC.Lost(r) if r.z == "sw" then if r.w then S.skip = true end else Lo(r) end end   -- 扣环那格别让委任徽章记成「这次进区不戴」
function AC.Want(t) go(); return W(t) end
-- 菜单「换哪些」多一行（MT.OPTS 的设置勾选在 MountTrinket 加载时已登记过，这里追加只进菜单；设置勾选在内核桩）
MT.OPTS[#MT.OPTS + 1] = { "sw", "游泳时自动戴海加尔邮政扣环（游泳速度 +5%）", "Auto-equip Hyjal Postal Buckle while swimming" }
function MT.CatStatus(c)
    if c ~= "sw" then return CS(c) end
    if mine() then return L("已戴上（游泳）", "on (swimming)"), true end
    if (cnt and cnt(ID) or 0) > 0 then return S.skip and L("你摘下了，出水前不戴", "removed") or L("下水就戴", "when swimming"), true end
    return L("背包里没有", "none in bags"), false
end
function MT.CatTip(o, c) if c ~= "sw" then return CT(o, c) end end
-- 设置组：内核桩放的勾选挪到最后（委任徽章那几项后面）
do
    local g = ns.SettingsGroup and ns.SettingsGroup("mounttrinket")
    local t = g and g.items or {}
    for i = #t, 1, -1 do if t[i].id == "mounttrinket.sw" then local x = table.remove(t, i); t[#t + 1] = x; break end end   -- ⛔ 别写成 t[#t + 1] = table.remove(t, i)：下标先算 → 中间留洞，ipairs 到洞就停
end
-- /reload 时还戴着扣环：按现在游没游泳接上（不在水里 = 马上换回，不等 3 秒）
if mine() then local ok, w = pcall(IsSwimming); S.on = (ok and w) or nil end
go()
MT.SW = S   -- 测试用
