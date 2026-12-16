-- 12-15 一键把我的装备发给队长求组（HOLD，整个子插件）
--   玩家「这个插件为何看不了装等」→ 用户「装等旁边一个按钮，一键发给队长求组，带上装备，目的是提高进组率，特别是团本」
--   两个入口：① 角色面板「平均装等 X」旁「发给队长」：发给 当前目标（其他玩家）→ 否则最近一个跟你密语的人 → 都没有就提示
--             ② 副本组队「求组」列表每条组人消息「申请」旁「附装备」：发给那条消息的队长
--   发的内容（⛔ 用户拍板「只发官方数据」，11-25 无限团本招募治理公告）：
--     第 1 条「装等 58.3 · 防护战士（坦克）· 装备如下」= 平均装等数字 + 天赋点数最多那一系 + 职业 + 职责；
--     随后身上装备的物品链接（GetInventoryItemLink 原样，跳过衬衣 / 战袍 / 空格），按 255 字节打包成若干条，条与条间隔 0.5 秒
--   ⛔ 只在玩家自己点按钮时发（不自动、不定时）；不算 / 不发附魔率、评分、强度这类自定义指标；不排序 / 不筛人
--   ⛔ 发出去的话不带插件名；对外文字一律 ns.ChatL（服务器地区决定语言），界面文字 ns.L
--   ⛔ 同一个人 30 秒内重复点只提示、不重发
--   开关：设置 → 装备「装等」组「显示『发给队长』按钮」（登记在组队信标 GearApplyHook.lua，默认开；存档 ns.db.gearApply.off = true 为关）
--   ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local CL = function(cn, en) return ns.ChatL(cn, en) end

local GA = { last = {}, CD = 30, GAP = 0.5, MAX = 255 }
ns.GearApply = GA

local function clean(v)
    if v == nil or (ns.Secret and ns.Secret(v)) then return nil end
    return v
end
local function now() return (GetTime and GetTime()) or 0 end

function GA.On() local g = ns.db and ns.db.gearApply; return not (g and g.off == true) end

-- ---------- 装备链接 ----------
-- 装备栏号：头 颈 肩 背 胸 腕 手 腰 腿 脚 戒指×2 饰品×2 主手 副手 远程；⛔ 4 衬衣 / 19 战袍 / 0 弹药不发
GA.SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
GA.SKIP = { [0] = true, [4] = true, [19] = true }
function GA.Links()
    local out = {}
    if not GetInventoryItemLink then return out end
    for _, id in ipairs(GA.SLOTS) do
        if not GA.SKIP[id] then
            local ok, link = pcall(GetInventoryItemLink, "player", id)
            link = ok and clean(link)
            if type(link) == "string" and link ~= "" then out[#out + 1] = link end
        end
    end
    return out
end

-- 链接按字节上限打包：一条里放得下就空格接上，放不下另起一条；单个链接超长（不会出现）丢掉
function GA.Pack(links, limit)
    limit = limit or GA.MAX
    local msgs, cur = {}, ""
    for _, l in ipairs(links or {}) do
        if #l <= limit then
            if cur == "" then cur = l
            elseif #cur + 1 + #l <= limit then cur = cur .. " " .. l
            else msgs[#msgs + 1] = cur; cur = l end
        end
    end
    if cur ~= "" then msgs[#msgs + 1] = cur end
    return msgs
end

-- ---------- 职业 / 专精 / 职责（游戏原生：职业 + 天赋点数最多的系）----------
local CLS = { WARRIOR = { "战士", "Warrior" }, PALADIN = { "圣骑士", "Paladin" }, HUNTER = { "猎人", "Hunter" },
    ROGUE = { "盗贼", "Rogue" }, PRIEST = { "牧师", "Priest" }, SHAMAN = { "萨满祭司", "Shaman" },
    MAGE = { "法师", "Mage" }, WARLOCK = { "术士", "Warlock" }, DRUID = { "德鲁伊", "Druid" } }
-- 天赋系（按 GetTalentTabInfo 的序号 1 / 2 / 3）
GA.TREES = {
    WARRIOR = { { "武器", "Arms" }, { "狂怒", "Fury" }, { "防护", "Protection" } },
    PALADIN = { { "神圣", "Holy" }, { "防护", "Protection" }, { "惩戒", "Retribution" } },
    HUNTER = { { "野兽控制", "Beast Mastery" }, { "射击", "Marksmanship" }, { "生存", "Survival" } },
    ROGUE = { { "刺杀", "Assassination" }, { "战斗", "Combat" }, { "敏锐", "Subtlety" } },
    PRIEST = { { "戒律", "Discipline" }, { "神圣", "Holy" }, { "暗影", "Shadow" } },
    SHAMAN = { { "元素", "Elemental" }, { "增强", "Enhancement" }, { "恢复", "Restoration" } },
    MAGE = { { "奥术", "Arcane" }, { "火焰", "Fire" }, { "冰霜", "Frost" } },
    WARLOCK = { { "痛苦", "Affliction" }, { "恶魔学识", "Demonology" }, { "毁灭", "Destruction" } },
    DRUID = { { "平衡", "Balance" }, { "野性战斗", "Feral Combat" }, { "恢复", "Restoration" } },
}
-- 天赋系（英文名）→ 职责（没写 = 伤害输出；德鲁伊野性看副本组队里选的职责）
local TREE_ROLE = { WARRIOR = { Protection = "TANK" }, PALADIN = { Holy = "HEALER", Protection = "TANK" }, PRIEST = { Discipline = "HEALER", Holy = "HEALER" },
    SHAMAN = { Restoration = "HEALER" }, DRUID = { Restoration = "HEALER" } }
local CAN = { TANK = { WARRIOR = true, PALADIN = true, DRUID = true }, HEALER = { PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true } }
local ROLE = { TANK = { "坦克", "Tank" }, HEALER = { "治疗", "Healer" }, DAMAGER = { "伤害输出", "DPS" } }

function GA.MyClass()
    if not UnitClass then return nil end
    local _, c = UnitClass("player")
    return clean(c)
end
-- 点数最多的系（< 10 点 = 还没定，nil）；不同客户端返回位置不同，取第一个像投点数的整数（同 _Class Keys.MainTree）
function GA.MainTree()
    if not GetTalentTabInfo then return nil end
    local best, bp = nil, -1
    for i = 1, 3 do
        local ok, a, b, c, d, e = pcall(GetTalentTabInfo, i)
        if ok then
            local pts = 0
            for _, v in ipairs({ a, b, c, d, e }) do
                v = clean(v)
                if type(v) == "number" and v >= 0 and v <= 61 and v == math.floor(v) and v ~= i then pts = v; break end
            end
            if pts > bp then best, bp = i, pts end
        end
    end
    return (bp >= 10) and best or nil
end
-- 我的天赋系 → 中文名, 英文名：先用内核 ns.MyMainTree（配点码，《无限》天赋走 Trait 接口）+ 天赋树骨架的系名（和申请私聊同一来源）；
--   读不到再退回经典 GetTalentTabInfo（≥ 10 点才算）+ 上面的系名表
function GA.Spec(cls)
    local ok, ti = pcall(ns.MyMainTree or error)
    if ok and ti and ns.TalentTrees and ns._ClassKey then
        local ok2, trees = pcall(ns.TalentTrees, ns._ClassKey())
        local tr = ok2 and type(trees) == "table" and trees[ti]
        if tr and (tr.c or tr.n) then return tr.c or tr.n, tr.n or tr.c end
    end
    local i = GA.MainTree()
    local t = i and GA.TREES[cls or ""] and GA.TREES[cls][i]
    if t then return t[1], t[2] end
    return nil
end
function GA.Role(cls, specEn)
    -- 副本组队里自己选过职责（这个职业能打的）就用它：和申请私聊写的一致
    local dc = ns.db and ns.db.dchat
    local r = dc and dc.role
    if r == "DAMAGER" or (r and CAN[r] and CAN[r][cls or ""]) then return r end
    return (specEn and TREE_ROLE[cls or ""] and TREE_ROLE[cls][specEn]) or "DAMAGER"
end
-- 「防护战士（坦克）」/「Protection Warrior (Tank)」；还没点天赋 = 只写职业
function GA.WhoText()
    local cls = GA.MyClass()
    local c = CLS[cls or ""]
    local scn, sen = GA.Spec(cls)
    local name
    if c then
        name = scn and CL(scn .. c[1], (sen or scn) .. " " .. c[2]) or CL(c[1], c[2])
    else
        name = clean(UnitClass and UnitClass("player")) or "?"
    end
    local role = ROLE[GA.Role(cls, sen)]
    return string.format(CL("%s（%s）", "%s (%s)"), name, CL(role[1], role[2]))
end

-- 第 1 条：「装等 58.3 · 防护战士（坦克）· 装备如下」（平均装等 = 内核 ItemLevel.lua 那个数，和角色面板顶上一致）
function GA.Header()
    local IL = ns.ItemLevel
    local avg = IL and IL.Average and IL.Average()
    local who = GA.WhoText()
    if avg then
        return string.format(CL("装等 %.1f · %s · 装备如下", "iLvl %.1f · %s · gear below"), avg, who)
    end
    return string.format(CL("%s · 装备如下", "%s · gear below"), who)
end

function GA.Messages()
    local msgs = { GA.Header() }
    for _, m in ipairs(GA.Pack(GA.Links())) do msgs[#msgs + 1] = m end
    return msgs
end

-- ---------- 发给谁 ----------
-- 当前目标是其他（友方）玩家 → 目标；否则最近一个跟你密语的人；都没有 → nil
--   ⛔ 无限角色名是「名 姓」：GetUnitName(unit, true) 回全名（跨服带 -服务器），UnitName 只回名 = 密不到
function GA.PickTarget()
    local u = "target"
    if UnitExists and clean(UnitExists(u)) and UnitIsPlayer and clean(UnitIsPlayer(u)) and not (UnitIsUnit and clean(UnitIsUnit(u, "player"))) then
        local friend = true
        if UnitIsFriend then friend = clean(UnitIsFriend("player", u)) and true or false end
        if friend and GetUnitName then
            local ok, n = pcall(GetUnitName, u, true)
            n = ok and clean(n)
            if type(n) == "string" and n ~= "" then return n, "target" end
        end
    end
    local get = _G.ChatEdit_GetLastTellTarget
    if get then
        local ok, n = pcall(get)
        n = ok and clean(n)
        if type(n) == "string" and n ~= "" then return n, "tell" end
    end
    return nil
end

-- ---------- 发 ----------
local function short(n) return type(n) == "string" and (n:match("^[^-]+") or n) or "?" end
function GA.Send(target)
    target = clean(target)
    if type(target) ~= "string" or target == "" then
        ns.Print(L("先选中队长，或先跟他密语一句，再点「发给队长」", "Target the leader (or whisper them first), then click Send to leader"))
        return false, "none"
    end
    local t = GA.last[target]
    if t and now() - t < GA.CD then
        ns.Print(string.format(L("%d 秒内已经发给 %s 了，先别重发（%d 秒后可再发）", "Within %d s you already sent it to %s - try again in %d s"),
            GA.CD, short(target), math.ceil(GA.CD - (now() - t))))
        return false, "cd"
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false, "nosend" end
    local msgs = GA.Messages()
    GA.last[target] = now()
    pcall(send, msgs[1], "WHISPER", nil, target)
    for i = 2, #msgs do
        local m = msgs[i]
        if C_Timer and C_Timer.After then
            C_Timer.After(GA.GAP * (i - 1), function() pcall(send, m, "WHISPER", nil, target) end)
        else
            pcall(send, m, "WHISPER", nil, target)
        end
    end
    ns.Print(string.format(L("已把装等、职责和 %d 件装备密给 %s", "Sent your item level, role and %d items to %s"), #GA.Links(), short(target)))
    return true, #msgs
end

function GA.SendPicked()
    local n = GA.PickTarget()
    return GA.Send(n)
end

-- ---------- 按钮 ----------
local function tip(b, title, body)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine(body, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local TIP_BODY = function() return L("点一下把平均装等、职责专精和身上装备的物品链接密给对方（只发游戏里能看到的原始数据，30 秒内不重发）。发给谁：选中的玩家 → 最近跟你密语的人。设置 → 装备「装等」可关掉这个按钮",
    "Whispers your average item level, spec/role and equipped item links (game data only; not resent within 30 s). Goes to your target player, else the last person who whispered you. Hide it in Settings > Gear > Item level") end

-- 角色面板「平均装等 X」旁（ItemLevel.lua 那行在 TOP 0,-56 居中）
function GA.UpdatePanel()
    local p = _G.PaperDollFrame or _G.CharacterFrame
    if not p then return end
    local b = GA.pb
    -- 12-16 用户截图「发给队长的按钮调一下，位置」：原来按面板中心 +92 硬放，换了宽皮肤（EllesmereUI 等）会离装等文字忽远忽近、顶着别的字。
    --   改成：按钮贴在「平均装等 X」文字右边 8 像素，两者作为一组在面板顶部居中（装等行左移半个按钮宽）；装等行没出来时退回旧位置
    local af = ns.ItemLevel and rawget(ns.ItemLevel, "avgFrame")
    if not GA.On() then
        if b then b:Hide() end
        if af then af:ClearAllPoints(); af:SetPoint("TOP", p, "TOP", 0, -56) end
        return
    end
    if not b then
        b = ns.Button(p, L("发给队长", "Send to leader"), 72, 18)
        b:SetScript("OnClick", function() GA.SendPicked() end)
        tip(b, L("发给队长", "Send to leader"), TIP_BODY())
        GA.pb = b
    end
    b:ClearAllPoints()
    if af and af.IsShown and af:IsShown() and af.t then
        af:ClearAllPoints(); af:SetPoint("TOP", p, "TOP", -40, -56)
        b:SetPoint("LEFT", af.t, "RIGHT", 8, 0)
    else
        b:SetPoint("TOP", p, "TOP", 92, -55)
        -- 装等行可能比本函数晚一帧画出来：下一帧再贴一次（只补一次）
        if not af and not GA._retry and C_Timer and C_Timer.After then
            GA._retry = true
            C_Timer.After(0, function() GA._retry = nil; if rawget(ns.ItemLevel or {}, "avgFrame") then pcall(GA.UpdatePanel) end end)
        end
    end
    b:Show()
end

-- 副本组队「求组」列表一行（DungeonChat.lua 画完一行调 ns.GearApplyRow → 这里）：组人消息「申请」/「私聊」旁加「附装备」
local RIGHT_OFF, RIGHT_ON = -134, -190
function GA.DecorateRow(r, p)
    if not r then return end
    local b = rawget(r, "giGear")
    local show = GA.On() and p and not p.lfg and p.author and true or false
    if not show then
        if b then b:Hide(); r.t:SetPoint("RIGHT", RIGHT_OFF, 0); r.s:SetPoint("RIGHT", RIGHT_OFF, 0) end
        return
    end
    if not b then
        b = ns.Button(r, L("附装备", "+Gear"), 52, 22)
        b:SetPoint("RIGHT", r.w or r.b or r, (r.w or r.b) and "LEFT" or "RIGHT", -4, 0)
        tip(b, L("附装备", "+Gear"), L("把平均装等、职责专精和身上装备的物品链接密给这位队长（只发游戏原始数据，30 秒内不重发）。设置 → 装备「装等」可关掉",
            "Whisper this leader your average item level, spec/role and equipped item links (game data only; not resent within 30 s). Hide it in Settings > Gear > Item level"))
        rawset(r, "giGear", b)
    end
    local who = p.author
    b:SetScript("OnClick", function() GA.Send(who) end)
    r.t:SetPoint("RIGHT", RIGHT_ON, 0); r.s:SetPoint("RIGHT", RIGHT_ON, 0)
    b:Show()
end

-- 开关变了：面板按钮 + 副本组队列表重画
function GA.Refresh()
    pcall(GA.UpdatePanel)
    local DC = ns.DungeonChat
    if DC and DC.Render then pcall(DC.Render) end
end
