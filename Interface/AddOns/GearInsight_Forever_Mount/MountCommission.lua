-- 瘟疫之地自动戴银色黎明委任徽章（11-24 P1；用户「东西瘟疫野外打怪自动装备这个」+ GI-350「骑马引怪时戴的是胡萝卜，进战斗下马不会换回委任徽章」）
--   设计稿 argent_commission_design.md，用户 4 问「都按推荐」：① 徽章锁格（四张图里徽章那格不动，胡萝卜只换另一格）
--   ② 默认开，斯坦索姆 / 通灵学院（副本 329 / 289）里也戴 ③ 两格都是主动使用饰品 = 不换，只提示一次去设置里指定一格
--   ④ 内核桩 GearInsight_Forever/MountCommStub.lua：总开关常驻 + 换区 / 进世界时「50 级以上 + 背包有黎明饰品 + 在这四张图」才加载本子插件
--   ⛔ HOLD：本文件和内核 MountCommStub.lua 一起登记在各自的 _hold.txt，没在游戏里实测前不进发行包
--   规则：戴着委任徽章 12846 / 黎明之印 13209 / 黎明符文 19812（同一唯一分类，只能戴一件）天灾怪才掉天灾石
--   做法：进区（骑不骑马都行，不在战斗）戴上 → 出区 / 关掉换回原装；换装执行 / 忙排队 / 存档 / 弹字全用 MountTrinket.lua 那一套（同一个「调度员」排谁戴哪格）
--     存档 ns.db.mtSwaps[角色][13 或 14] = { 原装, 徽章物品号, z = "ad", w = true（确认戴上了） }；下马「全部换回」/ 上马换装都跳过 z = "ad" 那格
--   11-29 出区摘黎明饰品（玩家自己戴的也摘，见 AC.Acts）；内核桩加「身上戴着就加载」
--   ⛔ _Mount 加载内存上限 180 KB（11-29 实测 179.6，几乎满）：这个文件要省（数据摊平、文字短、设置项共用函数）；不注册战斗日志；不建 OnUpdate
local _, ns = ...; ns = _G.GearInsightForever or ns
local MT = ns.MountTrinket
if not MT then return end
local L = function(cn, en) return ns.L(cn, en) end
local AC = {}
MT.AC = AC
-- 只导出 MountTrinket.lua / 测试要用的；其余是文件内局部（AC 表小 = 省内存）
local Worn, On, Opt, Where, Find, Pick, Once, Guide, Click, State
local skip, told, guided, clickAt, nag, took   -- took = 这次出区摘黎明饰品：1 = 换着（失败 / 飞行点可再试）、true = 摘成了（玩家又戴回去 = 尊重，不再摘）· nag = 出区没别的饰品可换、已提示过 · skip = 玩家摘了徽章的区域键（这次进区不再戴）· told = 这次进区已提示过的 · guided = 这次登录已在聊天框说过去哪拿
local AD = { [13209] = 1, [19812] = 1, [12846] = 3 }   -- 值小的优先：黎明之印 / 黎明符文有属性（按角色再分 1 / 2，见 pf），其次委任徽章
-- 12-09 用户「考虑物理和法系的蓝色的印」：黎明之印 13209（打亡灵 +攻强 = 物理）/ 黎明符文 19812（+法伤 = 法系）分开排
--   该戴的那件 1 > 另一件 2 > 委任徽章 3；设置「黎明饰品优先」mtCommOpt.dawn = 13209 / 19812，nil = 自动
--   自动：战士 / 盗贼 / 猎人 = 物理；法师 / 术士 / 牧师 = 法系；圣骑士 / 萨满 / 德鲁伊看 ns.MyMainTree()（投点最多的系，TalentIndexData 顺序）：
--     惩戒 3 / 防护 2、增强 2、野性 2 = 物理，其余（含治疗）= 法系；读不到天赋 = 物理。⚠ 防骑先按物理（坦克打亡灵也吃攻强），待用户定
--   （⛔ _Mount 卡内存上限：算法写在 Find 开头，职业表用一串字：0 = 纯物理，2 / 3 = 这一系 / 防护 2 是物理）
local pf   -- 这次 Find 算的「该戴哪件」（值 1 的两件里不是它的 = 2）
local ZL = { 1422, 1423, "西瘟疫之地", "东瘟疫之地", "Western Plaguelands", "Eastern Plaguelands" }   -- 和 MountTrinket 的 Z_PL 同一套（MT.Zone 往上找父地图）
local INST = { [329] = { "斯坦索姆", "Stratholme" }, [289] = { "通灵学院", "Scholomance" } }   -- GetInstanceInfo 第 8 个返回值（Map.db2）
-- 去哪拿（Questie《无限》坐标）：{ 阵营, 委任任务, NPC 中, 英, 地图, x, y, 地名中, 英 }
--   ⚠️ 瑟伦霍夫公爵：经典在圣光之愿礼拜堂 81.4, 59.8，《无限》数据是 71.6, 50.1 → 待游戏里核对
AC.WAY = {
    { "Alliance", 5401, "银色黎明军官普尔哈特", "Officer Pureheart", 1422, 42.9, 83.6, "西瘟疫之地 冰风岗", "Chillwind Camp, W. Plaguelands" },
    { "Horde", 5405, "银色黎明军官加鲁什", "Officer Garush", 1420, 83.2, 68.5, "提瑞斯法林地 壁垒", "The Bulwark, Tirisfal" },
    { false, 5503, "尼古拉斯·瑟伦霍夫公爵", "Duke Zverenhoff", 1423, 71.6, 50.1, "东瘟疫之地", "E. Plaguelands" },
}
local function inv(sl) return GetInventoryItemID("player", sl) end
-- 身上戴着的黎明饰品 → 槽位
function Worn()
    for sl = 13, 14 do if AD[inv(sl) or 0] then return sl end end
end

-- 总开关 ns.db.mtComm（false = 关，nil = 默认开；内核 MountCommStub.lua 同一个键）
-- 选项 ns.db.mtCommOpt = { inst = false（副本里不戴）, guide = false（不提示去哪拿）, slot = 13 / 14（固定哪格）, take = true（出区摘自己戴的，默认关）, dawn = 13209 / 19812（黎明饰品优先，nil = 按天赋） }
function On() return ns.db ~= nil and ns.db.mtComm ~= false end
function Opt(k)
    local v = ns.db and ns.db.mtCommOpt and ns.db.mtCommOpt[k]
    if k == "slot" or k == "take" or k == "dawn" then return v end
    return v ~= false
end
function AC.SetOpt(k, v)   -- k = "on" 是总开关
    if k == "on" then
        ns.db.mtComm = false
        if v then ns.db.mtComm = nil end
    else
        local o = ns.db.mtCommOpt or {}
        if k == "take" then v = v or nil elseif v == true then v = nil end   -- 默认开的项：开 = 不存；take 默认关：关 = 不存
        o[k] = v
        ns.db.mtCommOpt = next(o) and o or nil
    end
    MT.wait = true
    pcall(MT.Sync)
    pcall(MT.BtnUpdate)
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
end

-- 在不在生效地区 → 区域键（"pl" / "i329" / "i289"）, 地名；any = 不看「副本里也戴」（出区摘饰品用：关了这项也不摘玩家自己在副本里戴的）
function Where(any)
    local ok, _, typ, _, _, _, _, _, iid = pcall(GetInstanceInfo)
    if ok and typ and typ ~= "none" then   -- 副本里只认斯坦索姆 / 通灵学院（纳克萨玛斯等不算：别让父地图回溯认成东瘟疫之地）
        local t = INST[iid]
        if t and (any or Opt("inst")) then return "i" .. iid, L(t[1], t[2]) end
        return nil
    end
    local z = MT.Zone()
    for _, k in ipairs(ZL) do if z.ids[k] then return "pl", L("瘟疫之地", "the Plaguelands") end end
end

-- 背包里最该戴的那件 → { b, s, id, link }（换失败 3 次的 / 等级不够的 / 装绑没绑的跳过）
--   o = true（11-29 出区摘黎明饰品）：改找物品等级最高的非黎明饰品（跳过胡萝卜等 MT.ITEMS 认得的提速饰品）
function Find(o)
    local C = rawget(_G, "C_Container")
    local num = (type(C) == "table" and C.GetContainerNumSlots) or rawget(_G, "GetContainerNumSlots")
    local best
    pf = Opt("dawn")
    if AD[pf or 0] ~= 1 then
        local p, ok, t = ("WARRIOR0ROGUE0HUNTER0PALADIN3SHAMAN2DRUID2"):match((select(2, UnitClass("player")) or "?") .. "(%d)"), pcall(ns.MyMainTree)
        t = ok and t
        pf = (p == "0" or (p and (not t or t == 2 or t == p + 0))) and 13209 or 19812
    end
    for bag = 0, num and (tonumber(NUM_BAG_SLOTS) or 4) or -1 do
        for s = 1, tonumber(num(bag)) or 0 do
            local id = MT.slotID(bag, s)
            local v = AD[id or 0]
            if v == 1 and id ~= pf then v = 2 end
            if o and id then
                local t = { MT.itemInfo(id) }   -- ok, 名字, 链接, 品质, 物品等级, …, 装备位置（第 10 个）
                v = not v and not MT.ITEMS[id] and id ~= 19979 and t[10] == "INVTYPE_TRINKET" and -(tonumber(t[5]) or 0)
            end
            if v and (not best or v < best.v) then
                local e = { b = bag, s = s, id = id, v = v, link = MT.slotLink(bag, s) }
                if MT.Usable(e) then best = e end
            end
        end
    end
    return best
end

-- 主动使用饰品（有「使用：」效果）
local function active(x)
    local C = rawget(_G, "C_Item")
    local f = (type(C) == "table" and C.GetItemSpell) or rawget(_G, "GetItemSpell")
    local ok, s = pcall(f, x)
    return x and ok and s ~= nil
end
-- 戴哪一格 → 槽位, 底下的原装（玩家自己的饰品；false = 原来空着）/ nil（两格都是主动饰品）
--   ⓪ 设置里指定的格 ① 空格（原来就空着）② 我们换上的提速饰品那格（底下是被动饰品；原装继承那格记录里的真饰品）
--   ③ 被动的那件（两件都被动 = 物品等级低的，一样低 = 下格）④ 两件都主动 = 不换
function Pick()
    local rec = MT.Rec() or {}
    local u, sp, a, lv = {}, {}, {}, {}
    for sl = 13, 14 do
        local r = rec[sl]
        if r and not r.z and inv(sl) == r[2] then u[sl], sp[sl] = r[1], true
        else u[sl] = (GetInventoryItemLink and GetInventoryItemLink("player", sl)) or inv(sl) or false end
        a[sl] = active(u[sl])
        local ok, _, _, _, l = MT.itemInfo(MT.idOf(u[sl]))
        lv[sl] = ok and tonumber(l) or 0
    end
    local fix = Opt("slot")
    if fix then return fix, u[fix] end
    for sl = 13, 14 do if not u[sl] then return sl, false end end
    for sl = 13, 14 do if sp[sl] and not a[sl] then return sl, u[sl] end end
    if a[13] and a[14] then return nil end
    local sl = (a[14] or (not a[13] and lv[13] < lv[14])) and 13 or 14
    return sl, u[sl]
end

-- 同一次进区每种提示只出一次（told = { k = 区域键, [种类] = true }）
function Once(key, kind)
    local t = told
    if not t or t.k ~= key then t = { k = key }; told = t end
    if t[kind] then return false end
    t[kind] = true
    return true
end

-- 这一步该做什么（MT.Step 排在上马换装前面）：不在区域 / 关掉 → 换回徽章那格；在区域、没戴黎明饰品 → 戴上
--   11-29 用户「黎明之印在非东西瘟疫之地和副本就别带了」：出区 / 关掉时身上的黎明饰品（同一唯一分类，最多一件）
--     ① 有我们的记录（z = "ad"；Step 已清掉「那格不是它了」的）→ 换回原装（原装不在背包 / 换失败 3 次 = 记录清掉，下一轮走 ②）
--     ② 没记录（玩家自己戴的 / 记录丢了）且总开关开、不在四张图（不看「副本里也戴」）→ 换背包里物品等级最高的非黎明饰品
--        （z = false：MT.Do 不记录，下马不会「换回」成黎明饰品）；背包没别的饰品 = 不动，提示一次（进区重置）
--     坐飞行点不换（2 秒后再看）；战斗中 MT.Step 自己排队到脱战
--   12-03 GI-400 / GI-403（符文 / 黎明之印被换成钓鱼大师的鱼钩，每次上下马又换一遍，关了上马换饰品也照换）：
--     ② 改成选项「出区摘下自己戴的黎明饰品」默认关；上马换饰品关着不摘；一次出区只摘一次（玩家又戴回去 = 不动）；不换鱼钩 19979
function AC.Acts()
    local out = {}
    local key, where
    if On() then key, where = Where() end
    if not key then
        skip, told = nil, nil
        local sl = Worn()
        if took and not sl then took = true end
        local r = sl and (MT.Rec() or {})[sl]
        local a = r and r.z and { slot = sl, back = true }   -- 弹「已换回 原装」/「已摘下 徽章」
        if sl and not a and On() and Opt("take") and not MT.Off() and took ~= true and not Where(1) then
            local e = Find(1)
            if e then a = { slot = sl, e = e, z = false }; took = 1   -- 弹「已换上 X」
            elseif not nag then nag = true; MT.Say(L("不在区域：背包里没有别的饰品，黎明饰品没摘", "Not in zone: no other trinket to replace the Dawn one")) end
        end
        if UnitOnTaxi and UnitOnTaxi("player") and a then MT.Later(); a = nil end
        return { a }
    end
    nag, took = nil, nil
    if skip ~= key then skip = nil end
    if skip then return out end
    local e, ws = AC.Up()
    -- 12-09 戴着的不是该戴的那件（法系戴着黎明之印、背包有符文）→ 同一格换成那件（战斗中 MT.Step 不调这里）
    --   原装：有记录 = MT.Do 继承 r[1]（出区换回玩家原来的饰品，不是黎明之印）；没记录 = 玩家自己戴的那件
    --   记 z = "ad"：玩家又手动换回去 → AC.Lost 记 skip，这次进区不再换
    if ws then
        if e then out[1] = { slot = ws, e = e, z = "ad", say = L("已戴上 ", "Equipped ") .. MT.Name(e.link or e.id) } end
        return out
    end
    if not e then pcall(Guide, key); return out end
    local sl, o = Pick()
    if not sl then
        if Once(key, "both") then MT.Note("msg", L("两格都是主动饰品，没自动戴委任徽章 —— 设置里指定一格", "Both trinkets have Use effects: pick a slot for the Commission in Settings")) end
        return out
    end
    out[1] = { slot = sl, e = e, z = "ad", say = L("已戴上 ", "Equipped ") .. MT.Name(e.link or e.id) .. L("（", " (") .. where
        .. (o and (L("，换下 ", ", replacing ") .. MT.Name(o)) or "") .. L("）", ")") }
    return out
end

-- 上马换胡萝卜不许动的格：我们戴上的徽章那格；在区域里玩家自己戴着的黎明饰品那格
function AC.Lock(sl)
    local r = (MT.Rec() or {})[sl]
    return (r and r.z) or (AD[inv(sl) or 0] and On() and Where() ~= nil) or false
end
-- 玩家自己把我们戴上（确认过）的徽章摘了：尊重玩家，这次进区不再自动戴
function AC.Lost(r)
    if r.z and r.w then skip = Where() end
end
-- 在区域里、背包有、没戴（BAG_UPDATE_DELAYED 从银行取出来时补做）；tell = 忙的时候调（战斗中进区：弹一次「脱战后戴上」）
-- 12-09 → 该戴的那件（没有 / 已经戴着最该戴的 = false）, 戴着黎明饰品的格
function AC.Up()
    local e, ws = Find(), Worn()
    local w = ws and inv(ws)
    return e and (not w or e.v < ((w == pf and 1) or (AD[w] == 1 and 2) or AD[w])) and e, ws
end
function AC.Want(tell)
    local key, where = Where()
    local w = key and On() and skip ~= key and AC.Up() and true or false   -- 12-09 戴错件（印 / 符文）也算要换
    if w and tell and InCombatLockdown and InCombatLockdown() and Once(key, "busy") then MT.Say(L("进入", "Entered ") .. where .. L("：脱战后戴上黎明饰品", ": Dawn trinket after combat")) end
    return w
end

-- 没有黎明饰品：去哪拿（每次进区一次；聊天框那几行每次登录最多一次）；在银行里 → 取出来
function Guide(key)
    if not Opt("guide") or not Once(key, "guide") then return false end
    local n = C_Item and C_Item.GetItemCount or GetItemCount or function() return 0 end   -- 11-25 《无限》没有全局 GetItemCount
    for id in pairs(AD) do
        if (n(id, true) or 0) > (n(id) or 0) then
            MT.Say(MT.Name(id) .. L(" 在银行里：取出来放背包就会自动戴", " is in your bank"))
            return true
        end
    end
    if guided then return false end   -- 聊天框那几行：每次登录 / 重载最多一次
    guided = true
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    ns.Print(L("你没有银色黎明委任徽章：不戴它，瘟疫之地的天灾怪不掉天灾石（换银色黎明声望）。50 级可接，丢了找原 NPC 对话免费补：",
        "No Argent Dawn Commission: Scourge drop no Scourgestones without it. Quest at 50 (lost it? ask the NPC again):"))
    AC.HookLink()
    for i, g in ipairs(AC.WAY) do
        if not g[1] or g[1] == fac then ns.Print(string.format("  %s：%s %.1f, %.1f  |cff33ff99|Haddon:GIFAD:%d|h[%s]|h|r", L(g[3], g[4]), L(g[8], g[9]), g[6], g[7], i, L("在地图上标出", "Map"))) end
    end
    MT.Say(L("没有银色黎明委任徽章：天灾怪不掉天灾石（聊天框看去哪拿）", "No Argent Dawn Commission (see chat)"))
    return true
end
-- 点聊天里的 [在地图上标出]（同 TrainNow.lua：EventRegistry「SetItemRef」+ SetItemRef 后钩，0.3 秒内只认一次）→ MT.GNav（地图标记 + /way）
function Click(l)
    local g = AC.WAY[type(l) == "string" and tonumber(l:match("^addon:GIFAD:(%d)")) or 0]
    local t = GetTime and GetTime() or 0
    if not g or (t > 0 and t - (clickAt or -1) < 0.3) then return false end
    clickAt = t
    return MT.GNav({ n = { g[3], g[4] }, way = { g[5], g[6], g[7], { g[8], g[9] }, L(g[3], g[4]) } })
end
local function click(a, b) if not select(2, pcall(Click, a)) then pcall(Click, b) end end   -- SetItemRef(链接, …) / EventRegistry(主人, 链接)
-- 12-16 GI-482：原来子插件一加载就往暴雪 EventRegistry 里登记回调 + 钩 SetItemRef（往暴雪的共享表里写东西 = 潜在污染源）；
--   改成真在聊天框打出 [在地图上标出] 链接那一刻才登记（每次登录最多一次；没打出过链接的人一个字节都不往暴雪表里写）
local hooked
function AC.HookLink()
    if hooked then return end
    hooked = true
    if EventRegistry and EventRegistry.RegisterCallback then pcall(EventRegistry.RegisterCallback, EventRegistry, "SetItemRef", click, AC) end
    if hooksecurefunc and SetItemRef then pcall(hooksecurefunc, "SetItemRef", click) end
end

-- 状态小字（右键菜单那一行 / 图标悬停）→ 文字, 有没有（没有 = 菜单那行变灰）
function State()
    local sl = Worn()
    if not On() then return L("已关", "Off"), true end
    if sl then return sl == 13 and L("已戴 · 上格", "on · top") or L("已戴 · 下格", "on · bottom"), true end
    if not Find() then return L("背包里没有", "none in bags"), false end
    return Where() and (skip and L("你摘下了，这次不戴", "removed") or L("脱战后戴", "after combat")) or L("不在区域", "not in zone"), true
end
-- 图标悬停一行；没戴、背包也没有 = 不出（低等级角色别看到）
function AC.TipLine()
    if Worn() or Find() then return L("黎明饰品：", "Dawn trinket: ") .. State() end
end
function AC.MenuRow()
    local st, has = State()
    return { kind = "opt", key = "ad", text = L("瘟疫之地戴黎明饰品", "Dawn trinket in the Plaguelands"), status = st, checked = On(), dim = not has,
        fn = function() AC.SetOpt("on", not On()); pcall(MT.MenuBuild) end }
end

-- 设置 → 通用「上马自动换胡萝卜」组：总开关（内核 MountCommStub.lua 放的）挪到胡萝卜几项后面，再接子项（文件级 do 块：只跑一次，不留函数占内存）
do
    local g = ns.SettingsGroup and ns.SettingsGroup("mounttrinket")
    if g and g.items and not g.acOpts then
        g.acOpts = true
        local list = { false,
            { "inst", L("副本里也戴（斯坦索姆 / 通灵学院）", "Also in Stratholme / Scholomance") },
            { "guide", L("没有徽章时提示去哪拿", "Tell me where to get it") },
            { "take", L("出区摘下自己戴的黎明饰品", "Remove my own Dawn trinket outside the zone") },
            { "slot", L("换哪一格：", "Slot: "), 13, 14, L("固定上格", "top"), L("固定下格", "bottom"), L("自动（不换主动饰品）", "auto") },
            -- 12-09 黎明饰品优先：自动（按天赋）→ 黎明之印（物理）→ 黎明符文（法系）→ 自动
            { "dawn", L("黎明饰品优先：", "Dawn trinket: "), 13209, 19812, L("黎明之印（物理）", "Seal (physical)"), L("黎明符文（法系）", "Rune (caster)"), L("自动（按天赋）", "auto (by talents)") } }
        for i = #g.items, 1, -1 do if g.items[i].id == "mounttrinket.ad" then list[1] = table.remove(g.items, i); ns._SettingsItems["mounttrinket.ad"] = nil end end   -- 12-14 挪到这组前面：先摘索引，下面 AddSettingItem 重新登记
        list[1] = list[1] or { type = "check", id = "mounttrinket.ad", text = L("瘟疫之地自动戴黎明饰品（黎明之印 / 黎明符文 / 委任徽章）", "Auto-equip Argent Dawn trinket (Seal / Rune / Commission)"),
            get = On, set = function(v) AC.SetOpt("on", v) end }
        for _, it in ipairs(list) do
            local k, x = it[1], it
            if x[3] then   -- 循环按钮 { 键, 标签, 值 a, 值 b, a 的字, b 的字, 自动的字 }：自动 → a → b → 自动
                it = { type = "button", id = "mounttrinket.ad." .. k, w = 240, dyn = true,
                    text = function() local v = Opt(k); return x[2] .. ((v == x[3] and x[5]) or (v == x[4] and x[6]) or x[7]) end,
                    click = function() local v = Opt(k); AC.SetOpt(k, (not v and x[3]) or (v == x[3] and x[4]) or nil) end }
            elseif k then
                it = { type = "check", id = "mounttrinket.ad." .. k, indent = 18, text = x[2], get = function() return Opt(k) end, set = function(v) AC.SetOpt(k, v and true or false) end }
            end
            it.keys = "委任 天灾石 银色黎明 黎明之印 黎明符文 物理 法系 commission scourgestone dawn seal rune"
            ns.AddSettingItem("mounttrinket", it)
        end
    end
end
