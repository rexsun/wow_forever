-- 专业助手的界面（11-12）：接管「专业」页的冲级路线子页（PageProf.lua 的 renderRoute 先问这里）。
--   行 / 标题 / 图标都用 PageProf 导出的那套（ns._ProfUI），不另起一套控件。
--   这个文件不在包里时（HOLD）PageProf 照旧画原来的冲级路线，所以这里不能被别处硬依赖。
local _, ns = ...; ns = _G.GearInsightForever or ns

local A = ns.ProfAssist
if not A then return end

local showAll = false       -- 「显示已练完的」
local function UI() return ns._ProfUI end
local function P() return ns.Prof end
local function AD() return ns.ProfAssistData end

local GREEN, RED, GREY, GOLD, BLUE = "|cff33ff99", "|cffff6060", "|cff888888", "|cffffd100", "|cff66ccff"
local SEP = function() return ns.L("、", ", ") end

local function matText(item, need, have)
    local s = A.ItemName(item)
    if have and have > 0 then
        s = s .. " " .. GREEN .. have .. "|r/" .. need
    else
        s = s .. "×" .. need
    end
    if have and have < need then s = s .. RED .. ns.L(" 缺", " need ") .. (need - have) .. "|r" end
    return s
end

local function matList(mats)
    local out = {}
    for _, mt in ipairs(mats) do
        local have = P().BagCount and P().BagCount(mt[1])
        out[#out + 1] = matText(mt[1], mt[2], have)
    end
    return out
end

-- 合计材料：一行放不下，每行 6 种（上 3 下 3），悬停看全部
local function totalRows(title, total, note, recipes)
    local ui = UI()
    if #total == 0 then return end
    local all, lack = {}, 0
    for _, e in ipairs(total) do
        all[#all + 1] = matText(e.item, e.need, e.have)
        if e.lack and e.lack > 0 then lack = lack + 1 end
    end
    local tip = { title }
    for _, s in ipairs(all) do tip[#tip + 1] = s end
    if note then tip[#tip + 1] = note end
    -- 11-15「点击就能买材料」：合计行也能点（开着商人买 / 开着拍卖行搜）
    local mlink = { mats = {}, recipes = recipes }   -- 12-01 recipes = 这一段路线上要买图纸的配方（「搜配方 / 买配方」按钮）
    for _, e in ipairs(total) do mlink.mats[#mlink.mats + 1] = { e.item, e.need } end
    local i, first = 1, true
    while i <= #all do
        local a, b = {}, {}
        for j = i, math.min(i + 2, #all) do a[#a + 1] = all[j] end
        for j = i + 3, math.min(i + 5, #all) do b[#b + 1] = all[j] end
        local t = table.concat(a, SEP())
        if first then
            t = GOLD .. title .. "|r" .. (lack > 0 and (RED .. string.format(ns.L("（%d 种不够）", " (%d short)"), lack) .. "|r")
                or (total[1].have and (GREEN .. ns.L("（背包里都够）", " (all in bags)") .. "|r") or "")) .. "  " .. t
        end
        ui.item(first and "Interface\\Icons\\INV_Misc_Bag_08" or nil, t, table.concat(b, SEP()), tip, mlink)
        i, first = i + 6, false
    end
end

-- 11-15 用户「烹饪还有急救各个学习的书的东西在哪里买也标记，能AH的标记，点击可以直接搜」：
--   教材物品 ID（经典 ID，《无限》客户端 ItemSparse 核过名字）；出处（商人 / 坐标）在 ns.ProfBooks（ProfBookData.lua，没有就只给按钮）
-- 教材在哪买（经典库 vmangos npc_vendor 口径；物品 ID / 名字 / 绑定对过《无限》客户端 ItemSparse 70938：三本都不绑定，客户端买价 1 金）
ns.ProfBooks = ns.ProfBooks or {
    ["中级烹饪教材"] = { item = 16072, vendors = { { n = "珊蒂瑞亚", ne = "Shandrina", z = "灰谷", ze = "Ashenvale", um = 1440, x = 49.5, y = 67.1, side = "A" }, { n = "乌兰", ne = "Wulan", z = "凄凉之地", ze = "Desolace", um = 1443, x = 26.2, y = 69.6, side = "H" } } },
    ["中级急救教材 - 绷带缚体"] = { item = 16084, vendors = { { n = "德尼布·沃克", ne = "Deneb Walker", z = "阿拉希高地", ze = "Arathi Highlands", um = 1417, x = 27.0, y = 58.8, side = "A" }, { n = "巴莱·洛克维", ne = "Balai Lok'Wein", z = "尘泥沼泽", ze = "Dustwallow Marsh", um = 1445, x = 36.5, y = 30.4, side = "H" } } },
    ["中级钓鱼教材 - 鲈鱼与你"] = { item = 16083, vendors = { { n = "老人海明威", ne = "Old Man Heming", z = "荆棘谷", ze = "Stranglethorn Vale", um = 1434, x = 27.4, y = 77.2, side = "N" } } },
}
A.BOOK_ITEM = A.BOOK_ITEM or { ["中级烹饪教材"] = 16072, ["中级急救教材 - 绷带缚体"] = 16084, ["中级钓鱼教材 - 鲈鱼与你"] = 16083 }
local function bookOf(t)
    if not (t and t.via == "book" and t.name) then return nil end
    local bd = ns.ProfBooks and ns.ProfBooks[t.name]
    local id = (bd and bd.item) or A.BOOK_ITEM[t.name]
    if not id then return nil end
    return { item = id, mats = { { id, 1 } }, book = t.name, vendors = bd and bd.vendors or nil }
end
A.BookOf = bookOf
local function bookTag(t)
    local b = bookOf(t)
    if not b then return "" end
    local S = ns.ProfShop
    local tag = S and S.AHTag and S.AHTag(b.item) or ""
    -- 本阵营的商人排前面（中立也算）
    local side = UnitFactionGroup and UnitFactionGroup("player")
    side = side == "Alliance" and "A" or side == "Horde" and "H" or nil
    local v
    for _, x in ipairs(b.vendors or {}) do if not side or x.side == side or x.side == "N" then v = x; break end end
    v = v or (b.vendors and b.vendors[1])
    local where = v and (GREY .. ns.L("  商人 ", "  vendor ") .. ns.L(v.n, v.ne or v.n) .. "·" .. ns.L(v.z or "", v.ze or v.z or "")
        .. ((#b.vendors > 1) and string.format(ns.L(" 等%d处", " +%d"), #b.vendors) or "") .. "|r") or ""
    return (tag ~= "" and ("  " .. tag) or "") .. where
end
-- 11-18 用户截图（烹饪「先学 大师级 · 任务：蚌肉大餐」）「这个在哪里学」：任务档只写了任务名，没说去哪接 →
--   按阵营补上接任务的 NPC 和位置。来源 = 烹饪攻略（GuideData，视频 + 经典数据一致；训练师位置《无限》实测 ≥8 台）
--   行只有一行高：行里写「去哪接」（short），完整流程放悬停提示（full）
local QUEST_WHERE = {
    ["蚌肉大餐"] = {
        Horde = { short = { "奥格瑞玛 扎姆沙 (57, 54) 接", "from Zamja, Orgrimmar (57, 54)" },
                  full = { "奥格瑞玛烹饪训练师 扎姆沙 (57, 54) 接「加基森之旅！」，再去塔纳利斯加基森交材料完成「蚌肉大餐」",
                           "Take To Gadgetzan You Go! from Zamja, Orgrimmar cooking trainer (57, 54), then turn in the materials at Gadgetzan, Tanaris for Clamlette Surprise" } },
        Alliance = { short = { "铁炉堡 达瑞尔·瑞克努索 (60, 36) 接", "from Daryl Riknussun, Ironforge (60, 36)" },
                     full = { "铁炉堡烹饪训练师 达瑞尔·瑞克努索 (60, 36) 接「我认识一个家伙…」，再去塔纳利斯加基森交材料完成「蚌肉大餐」",
                              "Take I Know A Guy... from Daryl Riknussun, Ironforge cooking trainer (60, 36), then turn in the materials at Gadgetzan, Tanaris for Clamlette Surprise" } },
    },
}
A.QUEST_WHERE = QUEST_WHERE
-- 返回本阵营那一份（读不到阵营 → nil，调用方两边都给）
local function questSide(t)
    local w = t and QUEST_WHERE[t.name or ""]
    if not w then return nil, nil end
    local side = UnitFactionGroup and UnitFactionGroup("player")
    if ns.Secret and ns.Secret(side) then side = nil end
    return w, w[side or ""]
end
function A.QuestWhereShort(t)
    local w, s = questSide(t)
    if not w then return "" end
    if s then return ns.L("（", " (") .. ns.L(s.short[1], s.short[2]) .. ns.L("）", ")") end
    return ns.L("（主城烹饪训练师接，悬停看详情）", " (from your capital's cooking trainer; hover for details)")
end
-- 悬停提示：nil = 用默认 { 标题, 副标题 }
function A.QuestWhereTip(t, title, sub)
    local w, s = questSide(t)
    if not w then return nil end
    local tip = { title or "", sub or "" }
    if s then tip[#tip + 1] = ns.L(s.full[1], s.full[2])
    else
        tip[#tip + 1] = ns.L("部落：", "Horde: ") .. ns.L(w.Horde.full[1], w.Horde.full[2])
        tip[#tip + 1] = ns.L("联盟：", "Alliance: ") .. ns.L(w.Alliance.full[1], w.Alliance.full[2])
    end
    tip[#tip + 1] = "|cffff8040" .. ns.L(string.format("任务要技能 %s%s 才会出现：不够时训练师头上没有感叹号，对话里也不给", tostring(t.sk or "?"), (t.lv or 0) > 0 and ("、角色 " .. t.lv .. " 级") or ""),
        string.format("The quest only appears at skill %s%s: below that the trainer shows no ! and offers nothing", tostring(t.sk or "?"), (t.lv or 0) > 0 and (" and level " .. t.lv) or "")) .. "|r"
    tip[#tip + 1] = "|cffaaaaaa" .. ns.L("主城这条只是引路任务，也可以直接去塔纳利斯加基森交「蚌肉大餐」（《无限》改没改待众包确认）",
        "The capital quest is only a breadcrumb; you can also go straight to Gadgetzan, Tanaris (unconfirmed on Forever)") .. "|r"
    tip[#tip + 1] = "|cff999999" .. ns.L("点一下：任务已接 = 追踪任务并打开任务地图；没接 = 地图上标出接任务的人并开始导航",
        "Click: quest in log = track it and open the quest map; otherwise pin the quest giver and navigate") .. "|r"
    return tip
end

-- 11-18 用户「点击打开任务追踪视图」「然后可以定位」：任务档那行点一下 →
--   任务日志里有这条链上的任务 → 加追踪 + 超级追踪 + 打开任务地图；还没接 → 本阵营接任务的人打地图标记（ns.ShowOnMap：游戏标记 + 超级追踪 + TomTom + 开地图）
--   坐标 / 地图 ID 同 GuideData 烹饪攻略（奥格瑞玛 1454 / 铁炉堡 1455）；任务 ID 同 ObsProf.QUESTS（6610 蚌肉大餐，6611 / 6612 两条前置）
local QUEST_PIN = {
    ["蚌肉大餐"] = { quests = { 6611, 6612, 6610 },
        Horde = { n = "扎姆沙", ne = "Zamja", um = 1454, x = 57.4, y = 54.0 },
        Alliance = { n = "达瑞尔·瑞克努索", ne = "Daryl Riknussun", um = 1455, x = 60.1, y = 36.4 } },
}
A.QUEST_PIN = QUEST_PIN
function A.QuestLink(t)
    if not (t and t.via == "quest" and QUEST_PIN[t.name or ""]) then return nil end
    return { quest = t.name }
end
local function inLog(qid)
    if not (C_QuestLog and C_QuestLog.GetLogIndexForQuestID) then return false end
    local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, qid)
    return ok and type(idx) == "number" and idx > 0 and not (ns.Secret and ns.Secret(idx))
end
function ns.ProfPinQuest(link)
    local p = link and QUEST_PIN[link.quest or ""]
    if not p then return false end
    for _, qid in ipairs(p.quests) do
        if inLog(qid) then
            if C_QuestLog.AddQuestWatch then pcall(C_QuestLog.AddQuestWatch, qid) end
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, qid) end
            local inCombat = InCombatLockdown and InCombatLockdown()
            if not inCombat then
                if QuestMapFrame_OpenToQuestDetails then pcall(QuestMapFrame_OpenToQuestDetails, qid)
                elseif OpenWorldMap then pcall(OpenWorldMap) end
            end
            ns.Print(ns.L("「", "") .. link.quest .. ns.L("」这条任务已在任务日志里：已追踪", " is in your quest log: now tracked"))
            return true, "track"
        end
    end
    local side = UnitFactionGroup and UnitFactionGroup("player")
    if ns.Secret and ns.Secret(side) then side = nil end
    local list = side and p[side] and { p[side] } or { p.Horde, p.Alliance }
    for _, v in ipairs(list) do
        ns.Print(ns.L("「", "") .. link.quest .. ns.L("」去这里接：", " - start here: ") .. ns.L(v.n, v.ne)
            .. string.format(" %.1f, %.1f", v.x, v.y))
    end
    local v = list[1]
    local pinned = ns.ShowOnMap and ns.ShowOnMap(v.um, { { v.x, v.y } }, ns.L(v.n, v.ne)) or false
    return pinned and true or false, "pin"
end

-- 11-18 用户「按照坐标过来，没任务啊」（技能还没到 225）→「这个提示加到插件里」：任务档技能 / 等级不够时行里直接写
function A.QuestGate(t, rank)
    if not (t and t.via == "quest") then return "" end
    local lv = UnitLevel and UnitLevel("player")
    if ns.Secret and ns.Secret(lv) then lv = nil end
    local need = {}
    if rank and t.sk and rank < t.sk then need[#need + 1] = string.format(ns.L("技能到 %d（现在 %d）", "skill %d (now %d)"), t.sk, rank) end
    if lv and (t.lv or 0) > 0 and lv < t.lv then need[#need + 1] = string.format(ns.L("角色 %d 级（现在 %d）", "level %d (now %d)"), t.lv, lv) end
    if #need == 0 then return "" end
    return RED .. ns.L("  · 要", "  - needs ") .. table.concat(need, ns.L("、", ", ")) .. ns.L("才有任务", " before the quest shows") .. "|r"
end

local function tierVia(t)
    if t.via == "book" then return ns.L("买书：", "Book: ") .. ns.L(t.name or "", rawget(t, "nameEn") or t.name or "") .. bookTag(t) end
    if t.via == "quest" then return ns.L("任务：", "Quest: ") .. ns.L(t.name or "", rawget(t, "nameEn") or t.name or "") .. A.QuestWhereShort(t) end
    return ns.L("找训练师", "Trainer")
end

-- 12-03 用户截图（锻造 225-300「先学 大师级 · 找训练师」没写去哪找）「所有的在哪里学，都标记上来」：
--   训练师档 / 训练师教的配方 → 具体的人 + 地点（本阵营、离你最近），悬停列几位可选的，点一下插旗
--   数据和选人在 ProfTrain.lua（HOLD 时不在包里）→ 拿不到就返回 nil，调用方照旧写「找训练师」/「训练师」
local curKey   -- 正在画哪个专业（ns.ProfAssistRender 里设）
local function trainWhere(idx, learn)
    local tr = ns.ProfTrain
    if not (tr and curKey) then return nil end
    local fn = learn and tr.RecipeWhere or tr.TierWhere
    if not fn then return nil end
    local ok, txt, tip, r = pcall(fn, curKey, learn or idx)
    if ok and type(txt) == "string" and txt ~= "" and r then return txt, tip, r end
    return nil
end
local function addTip(tip, lines)
    for i, l in ipairs(lines or {}) do if i > 1 then tip[#tip + 1] = l end end
    return tip
end
-- 12-03 要营地设施 / 特殊制作台的配方（ProfFocus.lua，HOLD 时不在包里 → 不标）
local function focusTag(sp) local F = ns.ProfFocus; return F and F.Tag(sp) or "" end
local function focusTip(tip, sp) local F = ns.ProfFocus; if F then F.Tip(tip, sp) end; return tip end
local function focusRows(spells) local F = ns.ProfFocus; if F and #spells > 0 then F.Rows(UI(), spells) end end

local function tierNeed(t)
    local s = ns.L("技能 ", "skill ") .. (t.sk or "?")
    if (t.lv or 0) > 0 then s = s .. ns.L("、角色 ", ", Lv ") .. t.lv .. ns.L(" 级", "") end
    return s
end

local function myLevel() return UnitLevel and UnitLevel("player") or 1 end
local function myClass()
    if not UnitClass then return nil end
    local _, c = UnitClass("player")
    return c
end

-- 顶上一行：下一档去学什么
local function nextTierRow(key, s)
    local ui = UI()
    local nt = A.NextTier(key, s, myLevel())
    if not nt then return end
    local t = nt.tier
    local state
    if not s then
        state = ns.L("还没学这个专业：先去学", "Not learned yet: train ") .. ns.L(t.zh, t.en)
    elseif nt.ready and nt.lvOk then
        state = GREEN .. ns.L("现在就能学 ", "You can train ") .. ns.L(t.zh, t.en) .. "|r"
    elseif not nt.ready and t.sk then
        state = ns.L("下一档 ", "Next: ") .. ns.L(t.zh, t.en) .. RED .. string.format(ns.L("（技能还差 %d 点）", " (%d more skill)"), t.sk - s.r) .. "|r"
    else
        state = ns.L("下一档 ", "Next: ") .. ns.L(t.zh, t.en) .. RED .. string.format(ns.L("（要角色 %d 级）", " (needs Lv %d)"), t.lv or 0) .. "|r"
    end
    local sub = (s and (tierNeed(t) .. ns.L(" 可学 · ", " to train - ")) or "") .. tierVia(t) .. ns.L(" · 上限 ", " - cap ") .. (t.cap or "?")
    -- 12-01「去哪学」（ProfTrain.lua，HOLD 时不在包里）：副标题换成「下一档去 XX 学」，快到上限（≤ 10 点）标题前标橙；训练师档点一下插旗
    local tr = ns.ProfTrain
    if tr and tr.NextText then
        local txt, who, nx = tr.NextText(key, s)
        if txt then
            sub = txt
            if nx and nx.near then state = "|cffff8040" .. string.format(ns.L("快到上限 %d/%d · ", "Almost capped %d/%d - "), s.r, s.m or 0) .. "|r" .. state end
            if who and not bookOf(t) and not A.QuestLink(t) then
                ui.item("Interface\\Icons\\INV_Misc_Book_11", BLUE .. state .. "|r", sub,
                    { BLUE .. state .. "|r", sub, ns.L("点一下：地图上插旗；专业页「去哪学」看每一档全部训练师", "Click: pin it; see the Trainers tab for every rank") }, { pin = who })
                return
            end
        end
    end
    ui.item("Interface\\Icons\\INV_Misc_Book_11", BLUE .. state .. "|r", sub, A.QuestWhereTip(t, BLUE .. state .. "|r", sub), bookOf(t) or A.QuestLink(t))
end

local function segTitle(seg)
    local t = seg.tier
    local s = seg.f .. "-" .. seg.t .. (t and ("  " .. ns.L(t.zh, t.en)) or "")
    if seg.state == "here" then s = "> " .. s .. ns.L("  你在这一段", "  you are here") end
    return s
end

-- 这一段要先学的档位（第一段 = 学专业本身）
local function segTierRow(seg, rank)
    local t = seg.tier
    if not t or seg.idx == 1 then return end
    local title = BLUE .. ns.L("先学 ", "Train ") .. ns.L(t.zh, t.en) .. "|r  " .. tierNeed(t) .. A.QuestGate(t, rank)
    local sub = tierVia(t) .. ns.L(" · 学了上限到 ", " - raises the cap to ") .. (t.cap or seg.t)
    -- 12-03 训练师档：写具体的人和地点，点一下插旗（ProfTrain 不在 = 照旧「找训练师」）
    local txt, ttip, r
    if t.via ~= "book" and t.via ~= "quest" then txt, ttip, r = trainWhere(seg.idx) end
    if txt then sub = ns.L("找训练师 ", "Trainer: ") .. txt .. ns.L(" · 学了上限到 ", " - raises the cap to ") .. (t.cap or seg.t) end
    local function pick(tip, link)
        if link or not txt then return tip, link end
        return addTip({ title, sub }, ttip), { pin = r }
    end
    UI().item("Interface\\Icons\\INV_Misc_Book_11", title, sub, pick(A.QuestWhereTip(t, title, sub), bookOf(t) or A.QuestLink(t)))
end

local function doneRow(seg)
    UI().item(nil, GREY .. seg.f .. "-" .. seg.t .. (seg.tier and ("  " .. ns.L(seg.tier.zh, seg.tier.en)) or "")
        .. ns.L("  已练完", "  done") .. "|r", GREY .. ns.L("点右上「显示已练完的」展开", "Use \"Show finished\" to expand") .. "|r")
end

local function coverageRow(key)
    local c = A.Coverage(key)
    if c == "full" then return end
    local ui = UI()
    if c == "none" then
        ui.item("Interface\\Icons\\INV_Misc_QuestionMark", RED .. ns.L("数据待补", "Data pending") .. "|r",
            ns.L("这个专业还没有可靠的游戏数据，先不给路线", "No reliable game data for this profession yet"))
    elseif A.KIND[key] == "fish" then
        ui.item("Interface\\Icons\\INV_Misc_QuestionMark", GOLD .. ns.L("经典旧世基线，《无限》还没实测", "Classic baseline, not verified in Forever") .. "|r",
            ns.L("水域要求来自经典数据；钓多少次涨一点没有数据（待补），以游戏里为准", "Water skill from Classic data; skill-up rate unknown"),
            { ns.L("钓鱼数据说明", "About fishing data"),
              ns.L("水域基础技能取自经典旧世数据库（vmangos skill_fishing_base_level）。", "Water base skill comes from the Classic database."),
              ns.L("经典规则：技能达到「基础 + 95」不再跑鱼。《无限》有没有改过还没实测。", "Classic rule: no getaways at base + 95. Not yet verified in Forever."),
              ns.L("涨点次数规律客户端数据里没有，这里不写数字。", "Skill-up rate is not in client data, so no numbers here.") })
    else
        ui.item("Interface\\Icons\\INV_Misc_QuestionMark", GOLD .. ns.L("采集点分布是经典旧世基线", "Node spawns are the Classic baseline") .. "|r",
            ns.L("需求技能来自《无限》客户端；每张图有多少点来自经典数据库，《无限》可能挪过", "Skill needed is from the Forever client; spawn counts are from Classic data"))
    end
end

-- ---------- 烹饪：现在最值得吃的 ----------
local function foodRows(cookRank)
    local ui = UI()
    local lv, cls = myLevel(), myClass()
    local list = A.BestFoods(lv, cls, cookRank, 3)
    if #list == 0 then return end
    ui.head(string.format(ns.L("%d 级现在最值得吃的（按职业挑属性）", "Best food at level %d (by class)"), lv))
    for _, e in ipairs(list) do
        local f = e.f
        local kn = A.KIND_NAME[e.kind]
        local state
        if e.can then state = GREEN .. ns.L("你能做", "You can cook it") .. "|r"
        elseif e.unknown then state = GREY .. ns.L("学习技能数据待补", "skill needed: unknown") .. "|r"
        elseif e.nocook then state = RED .. string.format(ns.L("要烹饪 %d（你还没学烹饪）", "Cooking %d (not learned)"), f.learn) .. "|r"
        else state = RED .. string.format(ns.L("烹饪还差 %d 点（要 %d）", "%d more Cooking (needs %d)"), e.lack, f.learn) .. "|r" end
        local mats = matList(f.m)
        -- 12-03 训练师教的食物：写最近的烹饪训练师（ProfTrain 不在 = 照旧「训练师」）
        local ttxt, ttip, tr
        if f.src == "trainer" then ttxt, ttip, tr = trainWhere(nil, f.learn or 1) end
        local fsrc = A.FoodSource(f) .. (ttxt and (" " .. ttxt) or "")
        local sub = string.format(ns.L("使用 %d 级 · ", "Use Lv %d - "), f.use or 1)
        if e.now then
            sub = sub .. ns.L("现在能做：", "Now: ") .. ns.L(e.now.f.zh, e.now.f.en) .. " +" .. e.now.amt .. ns.L(" · ", " - ")
        end
        sub = sub .. ns.L("材料：", "Mats: ") .. table.concat(mats, SEP()) .. ns.L(" · 配方：", " - Recipe: ") .. fsrc
        local tip = { ns.L(f.zh, f.en), A.FoodBuff(f) }
        if f.xp then tip[#tip + 1] = ns.L("自制食物：击杀经验 +", "Crafted food: kill XP +") .. ((ns.ProfData and ns.ProfData.xpPct) or 5) .. "%" end
        tip[#tip + 1] = string.format(ns.L("使用等级 %d · 学习要烹饪 %s · 黄 %d · 灰 %d", "Use Lv %d, learn at Cooking %s, yellow %d, grey %d"),
            f.use or 1, f.learn and tostring(f.learn) or "?", f.y, f.gr)
        tip[#tip + 1] = ns.L("材料：", "Mats: ") .. table.concat(mats, SEP())
        tip[#tip + 1] = ns.L("配方：", "Recipe: ") .. fsrc .. ((f.fz or f.fe) and (ns.L(" · ", " - ") .. ns.L(f.fz or f.fe, f.fe or f.fz)) or "")
        addTip(tip, ttip)
        focusTip(tip, f.sp)
        if e.now then
            tip[#tip + 1] = ns.L("现在能做的同类：", "What you can cook now: ") .. ns.L(e.now.f.zh, e.now.f.en) .. " · " .. A.FoodBuff(e.now.f)
        end
        local rr = ns.ProfRecipeBySpell and ns.ProfRecipeBySpell(f.sp)
        ui.item(ui.icon("cooking"), GOLD .. ns.L(kn[1], kn[2]) .. " +" .. e.amt .. "|r  " .. ns.L(f.zh, f.en) .. "  " .. state .. focusTag(f.sp), sub, tip,
            { item = f.item, spell = f.sp, mats = f.m, recipe = rr and rr[14] ~= 1 and rr or nil, trainPin = tr })
    end
end

-- ---------- 制造 ----------
local function stepRow(key, e)
    local ui = UI()
    local st, rem = e.st, e.rem
    local rank = e.rank
    local col = rank and P().HEX[P().RecipeColor(st, rank)] or "ffffff"
    local mats = matList(rem and rem.mats or st.m)
    local rr = ns.ProfRecipeBySpell and ns.ProfRecipeBySpell(st.sp)
    local src
    local ttxt, ttip, tr   -- 12-03 训练师教的：最近的那位训练师（ProfTrain 不在 = nil）
    if rr and rr[14] ~= 1 and (rr[16] or 0) > 0 and ui.shortSource then
        src = ui.shortSource(rr)
    elseif st.src == "vendor" then
        src = ns.L("配方商人卖", "recipe from a vendor")
    elseif st.src == "auto" then
        src = ns.L("学专业就会", "known from the start")
    else
        ttxt, ttip, tr = trainWhere(nil, (rr and rr[4]) or st.f)
        src = ns.L("训练师", "trainer") .. (ttxt and (" " .. ttxt) or "") .. ((rr and rr[4]) and string.format(ns.L("（技能 %d 可学）", " (at %d)"), rr[4]) or "")
    end
    local where = (st.fo == 1 and ns.L("  要铁砧", "  needs anvil") or st.fo == 3 and ns.L("  要熔炉", "  needs forge") or "") .. focusTag(st.sp)
    local tip = { ns.L(st.zh, st.en), string.format(ns.L("黄 %d · 绿 %d · 灰 %d", "Yellow %d, green %d, grey %d"), st.y, st.g, st.gr),
        ns.L("材料：", "Mats: ") .. table.concat(mats, SEP()), ns.L("配方：", "Recipe: ") .. src }
    if st.nz then tip[#tip + 1] = "|cffffd100" .. ns.L(st.nz, st.ne or st.nz) .. "|r" end   -- 12-03 路线步骤备注（网站 note 的短版）
    addTip(tip, ttip)
    focusTip(tip, st.sp)
    local info = A.StepInfo(key, st)
    for _, al in ipairs(info and info.alt or {}) do
        local am = {}
        for _, mt in ipairs(al.m) do am[#am + 1] = A.ItemName(mt[1]) .. "×" .. mt[2] end
        tip[#tip + 1] = string.format(ns.L("备选：%s ×%d（每次 %s）", "Alt: %s x%d (each: %s)"), ns.L(al.zh, al.en), al.c, table.concat(am, SEP()))
            .. (al.x and string.format(ns.L(" · 材料价值约 %.1f 倍", ", ~%.1fx mat value"), al.x) or "")
    end
    tip[#tip + 1] = ns.L("次数是期望值；材料价值按商人价估算，不是拍卖行价格。路线已经按这个估算挑了最省的，备选是手头正好有材料时可以换着做的", "Counts are expected values; mat value uses vendor prices, not the auction house. The route already picks the cheapest by this estimate; alts are for when you happen to have the mats")
    if rr and rr[14] ~= 1 and ns.ProfSourceTip then ns.ProfSourceTip(tip, rr) end
    local title
    if not rem then
        title = GREY .. st.f .. "-" .. st.t .. "  " .. ns.L(st.zh, st.en) .. ns.L("  已过", "  done") .. "|r"
    else
        title = (e.here and (GREEN .. "> |r") or "") .. GOLD .. ((rem.part and rank) or st.f) .. "-" .. st.t .. "|r  |cff" .. col
            .. ns.L(st.zh, st.en) .. "|r ×" .. rem.c .. (rem.part and (GREEN .. ns.L("（从你现在算）", " (from now)") .. "|r") or "")
            .. GREY .. where .. "|r"
    end
    ui.item(nil, title, ns.L("材料：", "Mats: ") .. table.concat(mats, SEP()) .. GREY .. ns.L("  配方：", "  Recipe: ") .. src .. "|r", tip,
        { spell = st.sp, mats = rem and rem.mats or st.m, recipe = rr and rr[14] ~= 1 and rr or nil, trainPin = tr })
end

local function DEDUCT_NOTE()
    return ns.L("自己做的半成品（布卷、火药、磨刀石这类）已经折成原料，不重复算", "Intermediates you craft yourself are folded into raw mats, not counted twice")
end

-- 估算花费一行：写明按什么价格算。有了真实价格（拍卖行扫描 / 手填）才多出「按现在的价格重算」那一行
--   ⛔ 现在还没有拍卖行扫描，也没有手填价格的界面，所以重算那一行平时不出现（入口先留在这里）
local function costRow(key, plan)
    local ui = UI()
    if not plan.cost or not ns.Prices then return end
    local M = ns.Prices
    ui.item("Interface\\Icons\\INV_Misc_Coin_01", GOLD .. ns.L("材料估价 ", "Mat cost ") .. "|r" .. M.Money(plan.cost)
        .. GREY .. ns.L("（", " (") .. plan.priceLabel .. ns.L("）", ")") .. "|r",
        plan.priceKind and "" or ns.L("没有拍卖行价格：商人卖的按商人价，其余按卖店价估算，只用来比较哪个配方更省", "No auction prices: vendor items at vendor price, the rest estimated from sell price - only for comparing recipes"),
        { ns.L("材料估价", "Mat cost"), plan.priceLabel,
          ns.L("这不是你真要花的钱，只是挑配方用的同一把尺子", "Not what you will really pay - just one yardstick for picking recipes") })
    if not plan.priceKind then return end
    local res = A.Reroute(key, plan.rank)
    if not res or not res.base or res.total.cost >= res.base then return end
    local tip = { ns.L("按现在的价格重算的路线", "Route re-solved with current prices") }
    for _, st in ipairs(res.steps) do
        local nm = ns.SpellNameRaw(st.sp)   -- 11-15 GI-266：C_Spell.GetSpellName 优先（《无限》新客户端没有全局 GetSpellInfo）
        nm = nm and ns.FromClient(nm)
        tip[#tip + 1] = st.f .. "-" .. st.t .. "  " .. (type(nm) == "string" and nm or tostring(st.sp)) .. " ×" .. st.c
    end
    ui.item("Interface\\Icons\\INV_Misc_Coin_02", GREEN .. ns.L("按现在的价格重算能再省 ", "Re-solving with current prices saves ") .. "|r"
        .. M.Money(res.base - res.total.cost), ns.L("悬停看重算后的步骤", "Hover for the re-solved steps"), tip)
end

-- 12-03 专业窗口旁的冲级提示（ProfAnchor.lua，HOLD 不在 = 不出这一行）：关掉以后从这里再打开
local function anchorRow()
    local X = ns.ProfAnchor
    if not X then return end
    local on = X.On()
    local t = ns.L("专业窗口旁的冲级提示：", "Profession window helper: ") .. (on and (GREEN .. ns.L("开", "on")) or (GREY .. ns.L("关", "off"))) .. "|r"
    local sub = ns.L("开暴雪专业窗口时在旁边显示现在做什么、还差几个，一键选中 / 制造。点这一行", "Shows what to craft next beside the profession window. Click to turn ") .. (on and ns.L("关掉", "off") or ns.L("打开", "on"))
    UI().item("Interface\\Icons\\INV_Misc_Gear_08", t, sub, { t, sub, ns.L("命令：/gi 专业提示", "Command: /gi profhint") }, nil, function()
        X.Set(not on)
        if ns.RefreshProfPage then ns.RefreshProfPage() end
    end, on and ns.L("关闭", "Turn off") or ns.L("打开", "Turn on"))
end

local function renderCraft(key, s)
    local ui = UI()
    local rank = s and s.r
    local plan = A.CraftPlan(key, rank)
    ui.head(P().Name(key) .. ns.L(" 专业助手 · 1 至 300 省材料路线", " assistant - 1 to 300, low-mat route")
        .. (plan and (GREY .. ns.L("（", " (") .. plan.priceLabel .. ns.L("）", ")") .. "|r") or "")
        .. (rank and ("   " .. GREEN .. ns.L("你现在 ", "you: ") .. rank .. (s.m and ("/" .. s.m) or "") .. "|r")
            or ("   " .. GREY .. ns.L("还没学，先看看", "not learned - browsing") .. "|r")))
    coverageRow(key)
    if not plan then return end
    anchorRow()
    nextTierRow(key, s)
    if ns.ProfShopListRow then ns.ProfShopListRow(key, rank) end
    if key == "cooking" then foodRows(rank) end
    for _, seg in ipairs(plan.segs) do
        if seg.state == "done" and not showAll then
            doneRow(seg)
        else
            ui.head(segTitle(seg))
            if seg.state ~= "done" then segTierRow(seg, rank) end
            local recs, fsp = {}, {}
            for _, e in ipairs(seg.steps) do
                e.rank = rank
                if e.rem or showAll then stepRow(key, e); fsp[#fsp + 1] = e.st.sp end
                local rr = e.rem and ns.ProfRecipeBySpell and ns.ProfRecipeBySpell(e.st.sp)
                if rr and rr[14] ~= 1 then recs[#recs + 1] = rr end
            end
            if #seg.steps == 0 then
                ui.item(nil, GREY .. ns.L("这一段路线上没有步骤", "No steps in this bracket") .. "|r", "")
            end
            focusRows(fsp)   -- 12-03 这一段要营地设施（铁炉 / 制革架…）的配方：设施怎么弄一行，点一下蓝图出处插旗
            totalRows(rank and seg.state == "here" and ns.L("这一段还要的材料", "Mats left for this bracket") or ns.L("这一段材料合计", "Mats for this bracket"),
                seg.total, seg.deducted and DEDUCT_NOTE() or nil, seg.state ~= "done" and recs or nil)
        end
    end
    if #plan.total > 0 then
        ui.head(rank and ns.L("从现在练到 300 一共还要", "Everything left to reach 300") or ns.L("1 练到 300 一共要", "Everything from 1 to 300"))
        totalRows(ns.L("材料合计", "All mats"), plan.total,
            plan.deducted and DEDUCT_NOTE() or ns.L("没有扣掉前面步骤做出来又被后面用掉的半成品", "Intermediates crafted in earlier steps are not deducted"))
        costRow(key, plan)
    elseif rank and rank >= 300 then
        ui.item(nil, GREEN .. ns.L("已经 300 了", "Already at 300") .. "|r", "")
    end
end

-- ---------- 采集 ----------
local function lvText(lv)
    if type(lv) ~= "table" or not lv[1] then return "" end
    return string.format(ns.L("（%d-%d 级）", " (Lv %d-%d)"), lv[1], lv[2] or lv[1])
end

local function mapName(mp)
    return ns.L(mp.zh or "", mp.en or mp.zh or "")
end

-- ---------- 12-03 采集点位：点推荐地图行 → 世界地图上标出这张图推荐矿 / 草的刷新点 ----------
--   点位数据 + 画点代码在按需加载的子插件 GearInsight_Forever_GatherPins（HOLD），这里只留入口：
--   用户「单独模块，按需加载，点了弹窗问一下再加载，超过2天不用就先不加载了」→
--   还没加载：2 天内用过（ns.db.ui.pinsUsedAt）直接加载；否则先弹小框问「加载并标出 / 取消」，点了才 LoadAddOn。
--   ⛔ 任何情况下都不在登录时加载；⛔ 战斗中不打开地图；子插件不在包里（HOLD / 没装）→ 不出提示、不能点
local PINS_ADDON = "GearInsight_Forever_GatherPins"
local PINS_KEEP = 2 * 24 * 3600      -- 2 天内用过就不再问
local PINS_KB = 90                   -- 子插件加载后多占的内存（12-03 加常驻小窗 + 图标后离线实测约 88，scripts/gi_forever_gather_pins_test.py 核对，差太多会红）
local pinAsk

local function pinsDB()
    if not ns.db then return nil end
    ns.db.ui = ns.db.ui or {}
    return ns.db.ui
end

local function pinsInstalled()
    if ns.GatherPins then return true end
    local info = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if not info then return false end
    local ok, _, _, _, _, reason = pcall(info, PINS_ADDON)
    return ok and reason ~= "MISSING" and reason ~= nil
end

local function pinsRecent()
    local d = pinsDB()
    local t = d and tonumber(d.pinsUsedAt)
    local now = time and time()
    return t ~= nil and now ~= nil and now >= t and now - t < PINS_KEEP
end

-- 12-03 用户「如果发现内存占用过高，自动取消加载这个模块」：加载前把已加载的 GearInsight 各模块内存加一遍，
--   超过 PINS_GI_MAX（KB）就这次不加载（加载了卸不掉）；画完以后子插件自己再量一次（GatherPins.lua GP.MemKB）
local PINS_GI_MAX = 102400   -- 12-03 用户批：100 MB
function ns.PinsGiKB()
    if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return nil end
    pcall(UpdateAddOnMemoryUsage)
    local num = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
    local info = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if not (num and info) then return nil end
    local okn, n = pcall(num)
    local sum = 0
    for i = 1, (okn and tonumber(n)) or 0 do
        local ok, name = pcall(info, i)
        if ok and type(name) == "string" and name:find("^GearInsight_Forever") then
            local okk, kb = pcall(GetAddOnMemoryUsage, name)
            sum = sum + ((okk and tonumber(kb)) or 0)
        end
    end
    return sum
end

local function pinsLoad()
    if ns.GatherPins then return true end
    local gi = ns.PinsGiKB()
    if gi and gi > PINS_GI_MAX then
        ns.Print(string.format(ns.L("GearInsight 现在已占 %.1f MB 内存（超过 %.0f MB），这次先不加载采集点位；/reload 后再点",
            "GearInsight already uses %.1f MB (over %.0f MB) - not loading gathering nodes now; /reload and try again"), gi / 1024, PINS_GI_MAX / 1024))
        return false, "mem"
    end
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn   -- 《无限》客户端只有 C_AddOns.LoadAddOn
    if load then pcall(load, PINS_ADDON) end
    return ns.GatherPins ~= nil
end

local function pinsGo(key, mp, rank)
    local okl, why = pinsLoad()
    if not okl then
        if why == "mem" then return false end
        ns.Print(ns.L("采集点位模块没加载上，先看列表里的地图", "Couldn't load the gathering-node module; use the zone list for now"))
        return false
    end
    local d = pinsDB()
    if d and time then d.pinsUsedAt = time() end
    local G = P().GatherColor
    local nodes = {}
    for _, nd in ipairs(mp.nodes or {}) do
        local c = rank and G and G(nd[3], rank)
        nodes[#nodes + 1] = { en = nd[2], zh = ns.L(nd[1], nd[2]), need = nd[3], hex = c and P().HEX[c] or "ffffff" }
    end
    local name = mapName(mp)
    local n = ns.GatherPins.Show(mp.m, nodes, name) or 0
    if ns.GatherPins.off then return false end   -- 内存超了刚收起 / 本次登录已收起：子插件自己说过原因
    local ore = key == "mining"
    ns.Print(ns.L(string.format("已在地图上标出 %s 的 %d 个%s点位（经典数据，仅供参考）", name, n, ore and "矿" or "草"),
        string.format("Marked %d %s nodes in %s on the map (Classic data, for reference)", n, ore and "ore" or "herb", name)))
    return true
end

local function pinsAskShow(text, onYes)
    if not pinAsk then
        local f = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(400, 96); f:SetPoint("TOP", UIParent, "TOP", 0, -170); f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.06, 0.1, 0.95); f:SetBackdropBorderColor(1, 0.82, 0.2, 0.9)
        end
        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.text:SetPoint("TOPLEFT", 12, -12); f.text:SetWidth(376); f.text:SetJustifyH("LEFT")
        f.yes = ns.Button(f, ns.L("加载并标出", "Load and mark"), 110, 22, function()
            local cb = f.onYes
            f.onYes = nil
            f:Hide()
            if cb then cb() end
        end)
        f.yes:SetPoint("BOTTOMLEFT", 12, 10)
        f.no = ns.Button(f, ns.L("取消", "Cancel"), 80, 22, function() f.onYes = nil; f:Hide() end)
        f.no:SetPoint("LEFT", f.yes, "RIGHT", 8, 0)
        pinAsk = f
    end
    pinAsk.onYes = onYes
    pinAsk.text:SetText(text)
    pinAsk:Show()
end

-- 推荐地图行的点击：返回 "combat" / "go"（直接加载并标出）/ "ask"（弹框问了）
local function pinsClick(key, mp, rank)
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(ns.L("战斗中不打开地图，脱战后再点", "Not opening the map in combat; click again after combat"))
        return "combat"
    end
    if ns.GatherPins or pinsRecent() then
        pinsGo(key, mp, rank)
        return "go"
    end
    pinsAskShow(string.format(ns.L("要加载采集点位模块（约 %d KB）在地图上标出 %s 的%s点位。\n加载后本次登录一直占内存，下次登录不会自动加载；2 天内再点不再问。",
        "Load the gathering-node module (~%d KB) to mark %s %s nodes on the map?\nIt stays in memory this session and won't load at next login; no asking again within 2 days."),
        PINS_KB, mapName(mp), ns.L(key == "mining" and "矿" or "草", key == "mining" and "ore" or "herb")),
        function() pinsGo(key, mp, rank) end)
    return "ask"
end
ns._GatherPinsClick = pinsClick                       -- 测试用
ns._GatherPinsAsk = function() return pinAsk end      -- 测试用
ns._GatherPinsKB = PINS_KB                            -- 测试用

local function renderGather(key, s)
    local ui = UI()
    local rank = s and s.r
    local G = P().GatherColor
    ui.head(P().Name(key) .. ns.L(" 专业助手 · 每一段去哪张图", " assistant - where to go in each bracket")
        .. (rank and ("   " .. GREEN .. ns.L("你现在 ", "you: ") .. rank .. (s.m and ("/" .. s.m) or "") .. "|r")
            or ("   " .. GREY .. ns.L("还没学，先看看", "not learned - browsing") .. "|r")))
    coverageRow(key)
    nextTierRow(key, s)
    for _, seg in ipairs(A.GatherSegs(key, rank) or {}) do
        if seg.state == "done" and not showAll then
            doneRow(seg)
        else
            ui.head(segTitle(seg))
            if seg.state ~= "done" then segTierRow(seg, rank) end
            for i, mp in ipairs(seg.maps) do
                local sub, tip
                if key == "skinning" then
                    local sk = mp.sk
                    sub = string.format(ns.L("%d-%d 级野兽 · 要剥皮 %d-%d · 练到 %d 不再涨", "Lv %d-%d beasts, needs %d-%d, grey at %d"),
                        sk[1], sk[2], sk[3], sk[4], sk[4] + 100)
                else
                    local parts = {}
                    for _, nd in ipairs(mp.nodes or {}) do
                        local c = rank and G and G(nd[3], rank)
                        local hex = c and P().HEX[c] or "ffffff"
                        parts[#parts + 1] = "|cff" .. hex .. ns.L(nd[1], nd[2]) .. "|r" .. string.format(ns.L("（要 %d · 约 %d 处）", " (%d, ~%d)"), nd[3], nd[4])
                    end
                    sub = table.concat(parts, SEP())
                end
                tip = { mapName(mp) .. lvText(mp.lv), sub,
                    ns.L("颜色按你现在的技能：红 = 采不了，橙 / 黄 / 绿 = 会涨，灰 = 不涨", "Colors use your skill: red = can't, orange/yellow/green = skill-ups, grey = none") }
                -- 12-03 采集点位：采矿 / 草药的推荐地图行可点（子插件在包里才出提示、才能点）
                local onClick
                if key ~= "skinning" and mp.nodes and #mp.nodes > 0 and pinsInstalled() then
                    local total = 0
                    for _, nd in ipairs(mp.nodes) do total = total + (nd[4] or 0) end
                    tip[#tip + 1] = GREY .. string.format(ns.L("点击在地图上看约 %d 个点位（经典数据，仅供参考）", "Click to see ~%d nodes on the map (Classic data, for reference)"), total) .. "|r"
                    local m = mp
                    onClick = function() pinsClick(key, m, rank) end
                end
                ui.item(i == 1 and ui.icon(key) or nil, GOLD .. i .. ".|r " .. mapName(mp) .. GREY .. lvText(mp.lv) .. "|r", sub, tip, nil, onClick)
            end
            if #seg.maps == 0 then
                ui.item(nil, RED .. ns.L("数据待补", "Data pending") .. "|r", ns.L("这一段没有合适地图的资料", "No zone data for this bracket"))
            end
        end
    end
    -- 明细：原来的「技能多少去哪张图」总表
    if ui.renderGather then ui.renderGather(key, rank) end
end

-- ---------- 钓鱼 ----------
local FISH_HEX = { safe = "33ff99", ok = "ffd100", low = "ff6060" }
local function renderFish(s)
    local ui = UI()
    local rank = s and s.r
    ui.head(P().Name("fishing") .. ns.L(" 专业助手 · 技能多少去哪钓", " assistant - where to fish at each skill")
        .. (rank and ("   " .. GREEN .. ns.L("你现在 ", "you: ") .. rank .. (s.m and ("/" .. s.m) or "") .. "|r")
            or ("   " .. GREY .. ns.L("还没学，先看看", "not learned - browsing") .. "|r")))
    coverageRow("fishing")
    nextTierRow("fishing", s)
    local p = ns.ProfData.profs.fishing
    if p and p.tiers then
        ui.head(ns.L("档位", "Ranks"))
        for i, t in ipairs(p.tiers) do
            if i > 1 then
                -- 12-03 训练师档写具体的人和地点、点一下插旗（ProfTrain 不在 = 照旧「找训练师」）
                local title, sub = BLUE .. ns.L(t.zh, t.en) .. "|r  " .. tierNeed(t), tierVia(t) .. ns.L(" · 上限 ", " - cap ") .. (t.cap or "?")
                local txt, ttip, r
                if t.via ~= "book" and t.via ~= "quest" then txt, ttip, r = trainWhere(i) end
                if txt then sub = ns.L("找训练师 ", "Trainer: ") .. txt .. ns.L(" · 上限 ", " - cap ") .. (t.cap or "?") end
                ui.item("Interface\\Icons\\INV_Misc_Book_11", title, sub, txt and addTip({ title, sub }, ttip) or nil, r and { pin = r } or nil)
            end
        end
    end
    local groups = A.FishGroups(rank)
    if not groups then return end
    ui.head(ns.L("水域（从低到高）", "Waters (low to high)"))
    for _, g in ipairs(groups) do
        local names = {}
        for _, mp in ipairs(g.maps) do names[#names + 1] = mapName(mp) end
        local hex = g.state and FISH_HEX[g.state] or "ffffff"
        local st = g.state == "safe" and ns.L("不跑鱼", "no getaways") or g.state == "ok" and ns.L("能钓，会跑鱼", "fishable, some getaways")
            or g.state == "low" and ns.L("技能不够", "skill too low") or ""
        local title = (g.best and (GREEN .. "> |r") or "") .. "|cff" .. hex
            .. string.format(ns.L("技能 %d 起能钓 · %d 起不跑鱼", "Fish from %d, no getaways from %d"), g.cast, math.max(1, g.safe)) .. "|r"
            .. (st ~= "" and ("  " .. GREY .. st .. "|r") or "") .. (g.best and (GREEN .. ns.L("  现在去这里", "  go here now") .. "|r") or "")
        local sub = table.concat(names, SEP())
        ui.item(g.best and ui.icon("fishing") or nil, title, sub,
            { title, sub, ns.L("经典旧世水域基础技能 ", "Classic water base skill ") .. g.base .. ns.L("；《无限》未实测", "; not verified in Forever") })
    end
end

-- PageProf 的冲级路线先问这里；返回 true = 已经画了
function ns.ProfAssistRender(key, skills)
    if not (A.Ready() and UI()) then return false end
    curKey = key
    local kind = A.KIND[key]
    local s = skills and skills[key]
    if kind == "craft" then renderCraft(key, s)
    elseif kind == "gather" then renderGather(key, s)
    elseif kind == "fish" then renderFish(s)
    else return false end
    return true
end

-- 页面上多一个「显示已练完的」开关（只在冲级路线子页出现）
function ns.ProfAssistBuild(page, refresh)
    local b = ns.Button(page, ns.L("显示已练完的", "Show finished"), 110, 20, function()
        showAll = not showAll
        refresh()
    end)
    b:SetPoint("TOPRIGHT", -12, -96)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.L("默认只列接下来要做的；点一下把已经练完的段和步骤也列出来", "By default only what's left is listed; click to show finished brackets too"), 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    page.assistBtn = b
end

function ns.ProfAssistRefresh(page, tab)
    local b = rawget(page, "assistBtn")
    if not b then return end
    b:SetShown(tab == "route")
    b:SetText(showAll and ns.L("只看接下来的", "Only what's left") or ns.L("显示已练完的", "Show finished"))
end

ns._ProfAssistShowAll = function(v) if v ~= nil then showAll = v end return showAll end   -- 测试用

-- ---------- 12-22 按自选冲级范围生成拍卖行购物清单（含精确数量 · 直连 Auctionator / GI 快捷窗 / 复制导入串）----------
local slFrame
local SL_MAX = 8
local slSt = { key = nil, rank = nil, from = 1, to = 75, exclVendor = true, incRec = true, bufPct = 20, page = 1, copyMode = nil, plan = nil }

local function defaultRange(rank)
    local r = math.max(1, math.min(299, math.floor(tonumber(rank) or 1)))
    local targets = { 75, 150, 225, 300 }
    for _, t in ipairs(targets) do
        if r < t then return r, t end
    end
    return 1, 300
end

local function slMakeBtn(parent, txt, w, h, fn)
    local b = ns.Button and ns.Button(parent, txt, w, h) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h); b:SetText(txt)
    if b.RegisterForClicks then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
    if fn then b:SetScript("OnClick", fn) end
    return b
end

local function slBuild()
    if slFrame then return slFrame end
    local f = CreateFrame("Frame", "GIFProfShopList", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(468, 360); f:SetPoint("CENTER", UIParent, "CENTER", 140, 20); f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if f.SetBackdrop then
        pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.05, 0.06, 0.09, 0.96); f:SetBackdropBorderColor(1, 0.82, 0.15, 0.85)
    end

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -8); f.title:SetWidth(410); f.title:SetJustifyH("LEFT")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(22, 22); close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)

    -- 快捷范围档位 + 多备5%防不够开关
    f.quickBtns = {}
    local presets = {
        { lbl = ns.L("到75", "To 75"), to = 75, w = 52 },
        { lbl = ns.L("到150", "To 150"), to = 150, w = 54 },
        { lbl = ns.L("到225", "To 225"), to = 225, w = 54 },
        { lbl = ns.L("到300", "To 300"), to = 300, w = 54 },
        { lbl = ns.L("1-300全套", "Full 1-300"), from = 1, to = 300, w = 74 },
    }
    local qx = 10
    for _, pr in ipairs(presets) do
        local bw = pr.w or 54
        local b = slMakeBtn(f, pr.lbl, bw, 20, function()
            local base = pr.from or math.max(1, math.min(pr.to - 1, tonumber(slSt.rank) or 1))
            slSt.from, slSt.to, slSt.page = base, pr.to, 1
            ns.ProfShopListRefresh()
        end)
        b:SetPoint("TOPLEFT", qx, -30)
        b._pr = pr
        f.quickBtns[#f.quickBtns + 1] = b
        qx = qx + bw + 4
    end
    f.bufBtn = slMakeBtn(f, "", 104, 20, function()
        slSt.bufPct = (slSt.bufPct or 0) > 0 and 0 or 20
        ns.ProfShopListRefresh()
    end)
    f.bufBtn:SetPoint("TOPRIGHT", -10, -30)

    -- 自定义起止输入框 + 筛选开关
    local lblF = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lblF:SetPoint("TOPLEFT", 10, -58); lblF:SetText(ns.L("从", "From"))
    local fromBox = CreateFrame("EditBox", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    fromBox:SetSize(40, 20); fromBox:SetPoint("LEFT", lblF, "RIGHT", 4, 0)
    fromBox:SetAutoFocus(false); fromBox:SetNumeric(true); fromBox:SetMaxLetters(3)
    if fromBox.SetFontObject then fromBox:SetFontObject("GameFontHighlightSmall") end
    if fromBox.SetBackdrop then pcall(fromBox.SetBackdrop, fromBox, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }); fromBox:SetBackdropColor(0.1, 0.12, 0.16, 1); fromBox:SetBackdropBorderColor(0.45, 0.45, 0.5, 0.9) end
    f.fromBox = fromBox

    local lblT = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lblT:SetPoint("LEFT", fromBox, "RIGHT", 6, 0); lblT:SetText(ns.L("到", "to"))
    local toBox = CreateFrame("EditBox", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    toBox:SetSize(40, 20); toBox:SetPoint("LEFT", lblT, "RIGHT", 4, 0)
    toBox:SetAutoFocus(false); toBox:SetNumeric(true); toBox:SetMaxLetters(3)
    if toBox.SetFontObject then toBox:SetFontObject("GameFontHighlightSmall") end
    if toBox.SetBackdrop then pcall(toBox.SetBackdrop, toBox, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }); toBox:SetBackdropColor(0.1, 0.12, 0.16, 1); toBox:SetBackdropBorderColor(0.45, 0.45, 0.5, 0.9) end
    f.toBox = toBox

    local function applyInput()
        local fv = tonumber(fromBox:GetText()) or slSt.from or 1
        local tv = tonumber(toBox:GetText()) or slSt.to or 300
        fv = math.max(1, math.min(299, math.floor(fv)))
        tv = math.max(fv + 1, math.min(300, math.floor(tv)))
        slSt.from, slSt.to, slSt.page = fv, tv, 1
        if fromBox.ClearFocus then fromBox:ClearFocus() end
        if toBox.ClearFocus then toBox:ClearFocus() end
        ns.ProfShopListRefresh()
    end
    fromBox:SetScript("OnEnterPressed", applyInput)
    toBox:SetScript("OnEnterPressed", applyInput)

    f.calcBtn = slMakeBtn(f, ns.L("重算", "Calc"), 46, 20, applyInput)
    f.calcBtn:SetPoint("LEFT", toBox, "RIGHT", 6, 0)

    f.vendBtn = slMakeBtn(f, "", 126, 20, function()
        slSt.exclVendor = not slSt.exclVendor; slSt.page = 1
        ns.ProfShopListRefresh()
    end)
    f.vendBtn:SetPoint("LEFT", f.calcBtn, "RIGHT", 8, 0)

    f.recBtn = slMakeBtn(f, "", 102, 20, function()
        slSt.incRec = not slSt.incRec; slSt.page = 1
        ns.ProfShopListRefresh()
    end)
    f.recBtn:SetPoint("LEFT", f.vendBtn, "RIGHT", 4, 0)

    -- 预览列表行
    f.rows = {}
    for i = 1, SL_MAX do
        local r = CreateFrame("Frame", nil, f)
        r:SetSize(448, 22); r:SetPoint("TOPLEFT", 10, -84 - (i - 1) * 23)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        if r.bg.SetColorTexture then r.bg:SetColorTexture(0.08, 0.09, 0.13, (i % 2 == 0) and 0.65 or 0.42) end
        r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(18, 18); r.ic:SetPoint("LEFT", 3, 0)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", r.ic, "RIGHT", 6, 0); r.name:SetWidth(230); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.qty = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.qty:SetPoint("RIGHT", -6, 0); r.qty:SetWidth(185); r.qty:SetJustifyH("RIGHT")
        r:Hide()
        f.rows[i] = r
    end

    if f.EnableMouseWheel then
        f:EnableMouseWheel(true)
        f:SetScript("OnMouseWheel", function(self, delta)
            local pages = self._pages or 1
            if pages <= 1 then return end
            local np = math.max(1, math.min(pages, (slSt.page or 1) + (delta > 0 and -1 or 1)))
            if np ~= slSt.page then slSt.page = np; ns.ProfShopListRefresh() end
        end)
    end

    f.pgPrev = slMakeBtn(f, ns.L("上页", "Prev"), 46, 18, function() if slSt.page > 1 then slSt.page = slSt.page - 1; ns.ProfShopListRefresh() end end)
    f.pgPrev:SetPoint("TOPLEFT", 10, -270)
    f.pgNext = slMakeBtn(f, ns.L("下页", "Next"), 46, 18, function() if slSt.page < (f._pages or 1) then slSt.page = slSt.page + 1; ns.ProfShopListRefresh() end end)
    f.pgNext:SetPoint("LEFT", f.pgPrev, "RIGHT", 4, 0)
    f.summary = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.summary:SetPoint("LEFT", f.pgNext, "RIGHT", 8, 0); f.summary:SetWidth(340); f.summary:SetJustifyH("LEFT")

    -- 底部三大动作按钮
    f.auctBtn = slMakeBtn(f, ns.L("写入 Auctionator 清单", "Send to Auctionator"), 154, 24, function()
        local S = ns.ProfShop
        if not (S and slSt.plan) then return end
        local ok, why, lnm, cnt, imp, pend = S.PushAuctionator(slSt.plan)
        if ok then
            ns.Print(string.format(ns.L("已写入 Auctionator 购物清单「%s」（%d 项含精确数量）%s", "Created Auctionator list \"%s\" (%d items with quantities)%s"),
                lnm, cnt, pend > 0 and string.format(ns.L("，另有 %d 项待加载", ", %d still loading"), pend) or ""))
        elseif why == "no_addon" then
            slSt.copyMode = "auct"
            ns.ProfShopListRefresh()
            ns.Print(ns.L("未检测到 Auctionator：已生成导入串放在下方，按 Ctrl+C 复制", "Auctionator not found: import string ready below (Ctrl+C)"))
        elseif why == "loading" then
            ns.Print(ns.L("物品名还在加载，过 1 秒再点一次", "Item names are still loading - click again in 1s"))
        elseif why == "empty" then
            ns.Print(ns.L("这个范围背包里材料已经够了，没有需要上拍卖行买的", "You already have everything needed for this range"))
        else
            ns.Print(ns.L("写入 Auctionator 失败：", "Auctionator error: ") .. tostring(why))
        end
    end)
    f.auctBtn:SetPoint("TOPLEFT", 10, -296)

    f.quickBtn = slMakeBtn(f, ns.L("推到 GI 拍卖行窗", "Sync GI AH Panel"), 144, 24, function()
        local S = ns.ProfShop
        if not (S and slSt.plan) then return end
        if #(slSt.plan.ah or {}) == 0 then
            ns.Print(ns.L("这个范围没有需要上拍卖行买的材料", "Nothing to buy on the AH for this range"))
            return
        end
        S.SetCustomAH(slSt.plan)
        S.QuickShow("ah", true)
        ns.Print(string.format(ns.L("已同步到 GI 拍卖行快捷窗：%s（%d 项）", "Synced to GI AH quick window: %s (%d items)"), S.ListName(slSt.plan.key, slSt.plan.from, slSt.plan.to), #slSt.plan.ah))
    end)
    f.quickBtn:SetPoint("LEFT", f.auctBtn, "RIGHT", 6, 0)

    f.copyBtn = slMakeBtn(f, ns.L("复制导入串", "Copy String"), 138, 24, function()
        if slSt.copyMode == "auct" then slSt.copyMode = "plain"
        elseif slSt.copyMode == "plain" then slSt.copyMode = nil
        else slSt.copyMode = "auct" end
        ns.ProfShopListRefresh()
    end)
    f.copyBtn:SetPoint("LEFT", f.quickBtn, "RIGHT", 6, 0)

    -- 可选复制框（点「复制导入串」展开，支持 Ctrl+C）
    local cpBox = CreateFrame("EditBox", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    cpBox:SetSize(448, 24); cpBox:SetPoint("TOPLEFT", 10, -328)
    cpBox:SetAutoFocus(false)
    if cpBox.SetFontObject then cpBox:SetFontObject("GameFontHighlightSmall") end
    if cpBox.SetBackdrop then pcall(cpBox.SetBackdrop, cpBox, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }); cpBox:SetBackdropColor(0.08, 0.1, 0.14, 1); cpBox:SetBackdropBorderColor(0.3, 0.75, 0.55, 0.9) end
    cpBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    cpBox:Hide()
    f.cpBox = cpBox

    f:Hide()
    slFrame = f
    return f
end

function ns.ProfShopListRefresh()
    local f = slFrame
    if not (f and f:IsShown() and slSt.key) then return end
    local S = ns.ProfShop
    local plan = A.RangePlan and A.RangePlan(slSt.key, slSt.from, slSt.to, { excludeVendor = slSt.exclVendor, includeRecipes = slSt.incRec, bufferPct = slSt.bufPct })
    slSt.plan = plan
    local pname = (P() and P().Name and P().Name(slSt.key)) or slSt.key
    f.title:SetText(GOLD .. pname .. ns.L(" · 拍卖行购物清单", " - AH Shopping List") .. "|r"
        .. (slSt.rank and ("  " .. GREEN .. ns.L("当前 ", "now ") .. slSt.rank .. "|r") or ""))
    f.fromBox:SetText(tostring(slSt.from))
    f.toBox:SetText(tostring(slSt.to))
    f.bufBtn:SetText((slSt.bufPct or 0) > 0 and (GREEN .. ns.L("多备20%:开", "+20% buf:ON") .. "|r") or (GREY .. ns.L("多备20%:关", "+20% buf:OFF") .. "|r"))
    f.vendBtn:SetText(slSt.exclVendor and (GREEN .. ns.L("剔除商人货:开", "Skip vendor:ON") .. "|r") or (GREY .. ns.L("剔除商人货:关", "Skip vendor:OFF") .. "|r"))
    f.recBtn:SetText(slSt.incRec and (GREEN .. ns.L("含图纸:开", "Recipes:ON") .. "|r") or (GREY .. ns.L("含图纸:关", "Recipes:OFF") .. "|r"))

    -- 合并展示行：先拍卖行要买，再商人直购参考
    local rows = {}
    if plan then
        for _, it in ipairs(plan.ah or {}) do rows[#rows + 1] = { it = it, kind = (it.recipe or it.book) and "rec" or "ah" } end
        if slSt.exclVendor then
            for _, it in ipairs(plan.vendor or {}) do rows[#rows + 1] = { it = it, kind = "vend" } end
        end
    end

    local pages = math.max(1, math.ceil(#rows / SL_MAX))
    slSt.page = math.max(1, math.min(pages, slSt.page or 1))
    f._pages = pages
    local off = (slSt.page - 1) * SL_MAX

    for i = 1, SL_MAX do
        local r, d = f.rows[i], rows[off + i]
        if d then
            local it = d.it
            local ic = S and S.Icon and S.Icon(it.id) or "Interface\\Icons\\INV_Misc_QuestionMark"
            local nm = (S and S.Name and S.Name(it.id, it.hint)) or A.ItemName(it.id)
            local tag = d.kind == "rec" and (GOLD .. ns.L("[图纸] ", "[Recipe] ") .. "|r")
                or d.kind == "vend" and (BLUE .. ns.L("[商人] ", "[Vendor] ") .. "|r") or ""
            r.ic:SetTexture(ic)
            r.name:SetText(tag .. nm)
            if d.kind == "rec" then
                r.qty:SetText(GOLD .. ns.L("买 1 张", "Buy 1") .. "|r")
            elseif d.kind == "vend" then
                r.qty:SetText(BLUE .. string.format(ns.L("商人买 %d（已有 %d）", "Vendor %d (have %d)"), it.lack, it.have or 0) .. "|r")
            else
                r.qty:SetText((it.have and it.have > 0 and (GREY .. string.format(ns.L("包里%d · ", "bag %d - "), it.have) .. "|r") or "")
                    .. RED .. string.format(ns.L("买 %d", "Buy %d"), it.lack) .. "|r"
                    .. GREY .. string.format(ns.L("（共%d）", " (of %d)"), it.need) .. "|r")
            end
            r:Show()
        else
            r:Hide()
        end
    end

    local ahN = plan and #(plan.ah or {}) or 0
    local vN = plan and #(plan.vendor or {}) or 0
    local bufTag = (slSt.bufPct or 0) > 0 and ns.L("（已多备20%）", " (+20% buf)") or ""
    f.summary:SetText(string.format(ns.L("%d-%d：拍卖行 %d 种 · 商人 %d 种%s（第 %d/%d 页）", "%d-%d: %d AH, %d vendor%s (p.%d/%d)"),
        slSt.from, slSt.to, ahN, vN, bufTag, slSt.page, pages))
    f.pgPrev:SetShown(pages > 1); f.pgNext:SetShown(pages > 1)
    if S and S.HasAuctionator and S.HasAuctionator() then
        f.auctBtn:SetText(GREEN .. ns.L("写入 Auctionator 清单", "Send to Auctionator") .. "|r")
    else
        f.auctBtn:SetText(ns.L("生成 Auctionator 串", "Build Auctionator Str"))
    end

    if slSt.copyMode and S and plan then
        local imp, plain = S.BuildShoppingExport(plan)
        f.cpBox:SetText(slSt.copyMode == "plain" and plain:gsub("\n", " | ") or imp)
        f.cpBox:Show()
        if f.cpBox.HighlightText then pcall(f.cpBox.HighlightText, f.cpBox) end
        f.copyBtn:SetText(slSt.copyMode == "auct" and ns.L("切纯文本", "Plain Text") or ns.L("收起复制框", "Hide Copy"))
        f:SetHeight(362)
    else
        f.cpBox:Hide()
        f.copyBtn:SetText(ns.L("复制导入串", "Copy String"))
        f:SetHeight(330)
    end
end

function ns.ProfShopListOpen(key, rank, customFrom, customTo, openCopy)
    if not (A.Ready() and key and A.KIND[key] == "craft") then return false end
    local r = rank
    if r == nil and P() and P().Skills then
        local s = (P().Skills() or {})[key]
        r = type(s) == "table" and tonumber(s.r) or nil
    end
    local f0, t0 = defaultRange(r)
    if customFrom and customTo then
        slSt.from = math.max(1, math.min(299, math.floor(tonumber(customFrom) or f0)))
        slSt.to = math.max(slSt.from + 1, math.min(300, math.floor(tonumber(customTo) or t0)))
    elseif slSt.key ~= key then
        slSt.from, slSt.to = f0, t0
    else
        slSt.from = math.max(1, slSt.from or f0)
        slSt.to = math.max(slSt.from + 1, slSt.to or t0)
    end
    slSt.key, slSt.rank, slSt.page = key, r, 1
    if openCopy then slSt.copyMode = "auct" end
    local f = slBuild()
    f:Show()
    ns.ProfShopListRefresh()
    return true
end

function ns.ProfShopListRow(key, rank)
    local ui = UI()
    if not (ui and A.RangePlan) then return end
    local f0, t0 = defaultRange(rank)
    local t = GOLD .. ns.L("拍卖行购物清单（按冲级范围生成，含数量）", "AH Shopping List (pick range, with quantities)") .. "|r"
    local sub = string.format(ns.L("默认 %d-%d · 可选到 75 / 150 / 225 / 300 或自定义起止 · 自动剔除商人便宜货，一键写入 Auctionator / GI 快捷窗",
        "Default %d-%d - pick 75/150/225/300 or custom - skips vendor mats, 1-click Auctionator / GI AH panel"), f0, t0)
    ui.item("Interface\\Icons\\INV_Misc_Coin_02", t, sub, { t, sub, ns.L("命令：/gi 购物清单（或 /gi shoplist）", "Command: /gi shoplist") }, nil, function()
        ns.ProfShopListOpen(key, rank)
    end, ns.L("购物清单", "Shop List"))
end

ns.ExtraSlash = ns.ExtraSlash or {}
local function shopListSlash()
    local k = curKey
    local skills = P() and P().Skills and P().Skills() or {}
    if not (k and A.KIND[k] == "craft") then
        for _, ck in ipairs(A.CRAFT or {}) do
            local s = skills[ck]
            if type(s) == "table" and (tonumber(s.r) or 300) < 300 then k = ck; break end
        end
    end
    k = k or "engineering"
    ns.ProfShopListOpen(k)
end
ns.ExtraSlash["购物清单"] = shopListSlash
ns.ExtraSlash.shoplist = shopListSlash
