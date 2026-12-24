-- HOLD：右键玩家 →「GearInsight」小标题下多一项「找他要BUFF（耐力）」（11-18 用户截图：右键菜单里有「找他要水」「邀请入会」，「加上要BUFF」）
--   和「找他要水」（MageAskMenu.lua）/「邀请入会」（InviteMenu.lua）同一个口子：暴雪新菜单 Menu.ModifyMenu，没这个接口的客户端什么都不做
--   判断全用组队信标里要 BUFF（_Group 的 BuffAsk.lua）那一套：BA.Missing（我缺什么、对我有没有用）→ BA.CanGive（他的职业 / 等级给不给得了，
--     含 BA.GiverTooLow「他比我低很多、只放得出低几级的」）→ 有能要的才出这一项，菜单上写要什么：「找他要BUFF（耐力）」
--   能给的我都有了 / 他等级太低 / 职业给不了（不是牧师 / 法师 / 德鲁伊 / 圣骑士）/ 自己 / 敌对 / 读不到我身上的光环 → 不出这一项
--   组队信标没加载（设置里改成「点了才加载」）：对方职业给得了 BUFF 就出一项「找他要BUFF」，点了先加载组队，再按上面那套判断（不缺就只说一句）
--   点了 = 私聊一句 BA.AskText（「义父，求个耐力，谢谢~」那套随机组合，⛔ 不带插件名）+ BA.Send；
--     和野外弹框 / 副本自动要共用「同一个人 10 分钟内只密一次」（BA.RecentlyAsked / BA.MarkAsked）；战斗中 / 聊天受限只提示不发
--   开关 ns.db.ui.buffAskMenu（nil = 默认开）：设置页「公会」栏 + 功能中心「右键找他要BUFF」
local _, ns = ...

local BM = {}
ns.BuffAskMenu = BM
BM.MENU_TAGS = { "MENU_UNIT_FRIEND", "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID", "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS" }
-- 能给 BUFF 的职业（⛔ 和 BuffAsk.lua 的 BA.CLS_CN 一致；组队没加载时只能先按这个判断）
BM.GIVERS = { PRIEST = true, MAGE = true, DRUID = true, PALADIN = true }

local function secret(v) return issecretvalue and issecretvalue(v) end
local function clean(v) if secret(v) then return nil end return v end
local function short(n) return (tostring(n or ""):gsub("%-.*$", "")) end
local function wall() return (time and time()) or 0 end

-- 11-18 右键时读不到职业 / 等级（客户端给的是受保护值）→ 查要 BUFF 模块平时从姓名板记下的「附近的人」（BA.near[全名] = { cls, lv }）
local function nearOf(ctx)
    local BA = ns.BuffAsk
    if not (BA and type(BA.near) == "table" and type(ctx) == "table") then return nil end
    local n = clean(ctx.name)
    if type(n) ~= "string" or n == "" then return nil end
    local full = BM.Name(ctx)
    if full and BA.near[full] then return BA.near[full] end
    for who, v in pairs(BA.near) do
        -- ⛔ 别用 %S：随区域设置变，汉字的某个字节（如「欠」的 0xA0）可能被当成空白，把名字截在半个字上 → 只按半角空格切
        if type(who) == "string" and (who == n or who:match("^([^ ]+)") == n or short(who) == n) then return v end
    end
    return nil
end
BM.NearOf = nearOf
-- 对方职业 / 等级 / 全名：和「找他要水」同一套读法（单位 → 聊天行 GUID → 附近的人）
function BM.TargetClass(ctx)
    local MA = ns.MageAskMenu
    local c
    if MA and MA.TargetClass then c = MA.TargetClass(ctx)
    elseif type(ctx) == "table" and ctx.unit and UnitClass then
        local ok, _, x = pcall(UnitClass, ctx.unit)
        x = ok and clean(x) or nil
        c = type(x) == "string" and x or nil
    end
    if not c then local v = nearOf(ctx); c = v and v.cls or nil end
    return c
end
function BM.TargetLevel(ctx)
    local MA = ns.MageAskMenu
    local lv = MA and MA.TargetLevel and MA.TargetLevel(ctx) or nil
    if not lv then local v = nearOf(ctx); lv = v and v.lv or nil end
    return lv
end
function BM.Name(ctx)
    local IM = ns.InviteMenu
    if IM and IM.Target then return IM.Target(ctx) end
    local n = type(ctx) == "table" and clean(ctx.name) or nil
    return (type(n) == "string" and n ~= "") and n or nil
end

-- 开关 ns.db.ui.buffAskMenu（nil = 默认开）
function BM.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.buffAskMenu == false) end
function BM.SetEnabled(on)
    if not ns.db then return end
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.buffAskMenu = on and true or false
end

-- 组队信标在不在：已加载 → "ready"；装了没加载 → "lazy"；没装 → nil
local function groupState()
    if ns.BuffAsk then return "ready" end
    if ns.ModuleAvailable and ns.ModuleAvailable("group") and not (ns.ModuleLoaded and ns.ModuleLoaded("group")) then return "lazy" end
    return nil
end

-- 能不能找他要：→ 能要的 BUFF 列表（组队没加载 = 空表 + "lazy"）；不出这一项 = nil, 原因
function BM.Wants(ctx)
    if not BM.Enabled() then return nil, "off" end
    if type(ctx) ~= "table" then return nil, "ctx" end
    local cls = BM.TargetClass(ctx)
    if not (cls and BM.GIVERS[cls]) then return nil, "notgiver" end
    if ctx.unit and UnitIsEnemy then
        local ok, v = pcall(UnitIsEnemy, "player", ctx.unit)
        if ok and clean(v) then return nil, "enemy" end
    end
    local name = BM.Name(ctx)
    if not name then return nil, "noname" end
    local me = UnitName and clean(UnitName("player"))
    if me and short(name) == short(me) then return nil, "me" end
    local st = groupState()
    if st == "lazy" then return {}, "lazy" end
    if st ~= "ready" then return nil, "nogroup" end
    local list = BM.List(ns.BuffAsk, cls, BM.TargetLevel(ctx), name)
    if #list == 0 then return nil, "nothing" end
    return list
end
-- 找他能要什么：11-18 不看身上有没有（BA.Wantable）；但圣骑士一次只给一种祝福（11-18「祝福要齐全」）→ 先挑我缺的那种（BA.Missing + 他没给我挂别的），
--   一种都不缺时：他给我挂着哪种就续哪种，否则按对我有用的第一种
function BM.List(BA, cls, lv, name)
    if cls == "PALADIN" then
        local miss = BA.Missing and BA.Missing()
        local list = miss and BA.CanGive(cls, lv, miss, name) or {}
        if #list > 0 then return list end
        local his = BA.BlessFrom and name and BA.BlessFrom()[name]
        if his and BA.BY_K and BA.BY_K[his] then return BA.CanGive(cls, lv, { [his] = true }) end
    end
    return BA.CanGive(cls, lv, BA.Wantable and BA.Wantable() or BA.Missing(), cls == "PALADIN" and name or nil)
end

local function names(list)
    local n = {}
    for _, t in ipairs(list or {}) do n[#n + 1] = ns.L(t.cn, t.en) end
    return table.concat(n, ns.L("、", ", "))
end
function BM.Label(list)
    if not list or #list == 0 then return ns.L("找他要BUFF", "Ask for buffs") end
    return ns.L("找他要BUFF（", "Ask for buffs (") .. names(list) .. ns.L("）", ")")
end

-- 点了：（组队没加载先加载）→ 现算一次能要什么 → 私聊一句
-- 11-18 用户截图「没效果」（点了「找他要BUFF（野性印记）」什么都没发生）：原来读不到名字 / 职业、组队没加载、发送报错都是悄悄返回 →
--   每一种都在聊天框说清楚，发送报错把原文打出来（好定位）
local function fail(msg, why) ns.Print("|cffff6060" .. msg .. "|r"); return false, why end
function BM.Ask(name, cls, lv)
    if not name then return fail(ns.L("找他要BUFF：读不到对方名字，没有发", "Ask for buffs: couldn't read the player's name - nothing sent"), "name") end
    if not cls then return fail(ns.L("找他要BUFF：读不到对方职业，没有发", "Ask for buffs: couldn't read the player's class - nothing sent"), "cls") end
    if not ns.BuffAsk then
        if not (ns.LoadModule and ns.LoadModule("group")) or not ns.BuffAsk then
            return fail(ns.L("找他要BUFF：组队模块没加载上（插件列表里「GearInsight 无限版 · 组队」要勾上），没有发", "Ask for buffs: the Group module isn't loaded - nothing sent"), "group")
        end
    end
    local BA = ns.BuffAsk
    if BA.RecentlyAsked(name) then
        ns.Print(ns.L("10 分钟内已经找 ", "Already asked ") .. short(name) .. ns.L(" 要过了，不重复密", " in the last 10 min - not sending again"))
        return false, "asked"
    end
    if not BA.CanChat() then
        ns.Print(ns.L("现在发不了私聊（战斗中 / 聊天受限），过一会儿再点", "Can't whisper right now (combat / chat locked) - try again in a moment"))
        return false, "chat"
    end
    local list = BM.List(BA, cls, lv, name)
    if #list == 0 then
        ns.Print(short(name) .. ns.L(" 给不了你用得上的 BUFF（或者他等级太低），没有密他", " can't give you a buff you can use (or is too low level) - not whispering"))
        return false, "nothing"
    end
    local text = BA.AskText(cls, list, name)
    if not text then return fail(ns.L("找他要BUFF：拼不出要说的话，没有发", "Ask for buffs: couldn't build the message - nothing sent"), "text") end
    local okS, sent = pcall(BA.Send, text, "WHISPER", name)
    if not okS then return fail(ns.L("找他要BUFF：发送出错：", "Ask for buffs: send error: ") .. tostring(sent), "senderr") end
    if not sent then
        return fail(ns.L("找他要BUFF：私聊没发出去（", "Ask for buffs: whisper failed (") .. short(name) .. "）：" .. tostring(BA.lastSendErr or ns.L("聊天受限", "chat locked")), "send")
    end
    BA.MarkAsked(name, wall())
    if BA.NoteBless then BA.NoteBless(name, list) end
    ns.Print(ns.L("已密 ", "Whispered ") .. short(name) .. ns.L(" 要 ", " for ") .. names(list))
    return true
end

BM.hooked = false
function BM.Hook()
    if BM.hooked or not (Menu and Menu.ModifyMenu) or (ns.IsGamePad and ns.IsGamePad()) then return false end
    for _, tag in ipairs(BM.MENU_TAGS) do
        Menu.ModifyMenu(tag, function(_, root, ctx)
            if not BM.Enabled() or (ns.IsGamePad and ns.IsGamePad()) then return end
            pcall(BM.Note, tag, ctx)
            local ok, list = pcall(BM.Wants, ctx)
            if not ok or not list then return end
            local name, cls, lv = BM.Name(ctx), BM.TargetClass(ctx), BM.TargetLevel(ctx)
            if ns.MenuTitle then ns.MenuTitle(root) end
            root:CreateButton(BM.Label(list), function() BM.Ask(name, cls, lv) end)
        end)
    end
    BM.hooked = true
    return true
end
pcall(BM.Hook)

-- 上一次右键菜单读到了什么（诊断用；每项记「值 / 受保护 / 没有」）
local function show(v)
    if v == nil then return "无" end
    if secret(v) then return "受保护" end
    return tostring(v)
end
function BM.Note(tag, ctx)
    if type(ctx) ~= "table" then BM.last = { tag = tag, err = "ctx 不是表" }; return end
    local r = { tag = tag, unit = show(ctx.unit), name = show(ctx.name), server = show(ctx.server) }
    local guid = ctx.guid or (ctx.playerLocation and ctx.playerLocation.GetGUID and select(2, pcall(ctx.playerLocation.GetGUID, ctx.playerLocation)))
    r.guid = show(guid)
    if ctx.unit and UnitClass then local ok, _, c = pcall(UnitClass, ctx.unit); r.ucls = ok and show(c) or "出错" end
    if guid and not secret(guid) and GetPlayerInfoByGUID then local ok, _, c = pcall(GetPlayerInfoByGUID, guid); r.gcls = ok and show(c) or "出错" end
    local okW, list, why = pcall(BM.Wants, ctx)
    r.res = (not okW) and ("出错 " .. tostring(list)) or (list and ("出 " .. BM.Label(list)) or ("不出 " .. tostring(why)))
    BM.last = r
end
-- 11-18 用户截图「邀请BUFF呢」（右键圣骑士没出这一项，离线同场景能出）：/gi 右键buff —— 对当前目标算一遍，把每一步读到的说出来
local WHY = { off = "设置里关了", ctx = "菜单没给单位信息", notgiver = "对方职业给不了 BUFF（或读不到职业）", enemy = "对方是敌对",
    noname = "读不到对方名字", me = "是你自己", nogroup = "组队模块没装 / 没启用", nothing = "对方给不了你用得上的（或等级太低）" }
function BM.Diag(unit)
    unit = unit or "target"
    local ctx = { unit = unit, name = UnitName and clean(UnitName(unit)) }
    local cls, lv = BM.TargetClass(ctx), BM.TargetLevel(ctx)
    local list, why = BM.Wants(ctx)
    local BA = ns.BuffAsk
    ns.Print(string.format("右键要BUFF诊断：目标 %s · 职业 %s · 等级 %s · 组队模块 %s · 钩子 %s · 手柄 %s · 结果：%s",
        tostring(ctx.name), tostring(cls), tostring(lv), BA and "已加载" or "未加载",
        BM.hooked and "已挂" or "未挂", (ns.IsGamePad and ns.IsGamePad()) and "是" or "否",
        list and (#list > 0 and ("会出「" .. BM.Label(list) .. "」") or "会出「找他要BUFF」（组队没加载，点了再判断）") or ("不出 —— " .. (WHY[why] or tostring(why)))))
    local r = BM.last
    if r then
        ns.Print(string.format("  上次右键（%s）：unit=%s · name=%s · server=%s · guid=%s · 单位职业=%s · GUID职业=%s → %s",
            tostring(r.tag), tostring(r.unit), tostring(r.name), tostring(r.server), tostring(r.guid), tostring(r.ucls), tostring(r.gcls), tostring(r.res or r.err)))
    else
        ns.Print("  （还没右键过人：先右键他一次再输入这个命令）")
    end
    if BA and BA.Wantable then
        local w, n = BA.Wantable(), {}
        for k in pairs(w) do n[#n + 1] = k end
        ns.Print("  对你有用的：" .. table.concat(n, ", "))
    end
end
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash["右键buff"] = function() BM.Diag("target") end
ns.ExtraSlash.buffmenu = ns.ExtraSlash["右键buff"]
