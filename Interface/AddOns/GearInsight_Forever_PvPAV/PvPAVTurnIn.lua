-- 12-18 奥山全自动交物资 + 全团召唤/升级进度解析 + NPC 一键地图钉（Capping + AutoTurnIn 体验）
--   · 按住 Shift 临时跳过自动交互，绝不打断玩家手动看剧情/接一次性任务
--   · 只在奥山且开启「自动交奥山物资」时工作；不碰任何受保护接口
local _, ns = ...; ns = _G.GearInsightForever or ns
local A = ns.PvPAV
if not A or A.TurnInEnter then return end
local T = ns.PvPBGText
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end
local function G(n) return _G[n] end
local function get(k) return A.M and A.M.Get(k) end

-- 奥山可重复上交任务关键词（简 / 繁 / 英）
local QUEST_KEYS = {
    "护甲碎片", "護甲碎片", "敌人的战利品", "敵人的戰利品", "更多护甲", "更多護甲", "更多战利品", "更多戰利品", "armor scraps", "enemy booty", "more booty",
    "风暴水晶", "風暴水晶", "水晶簇", "storm crystal", "crystal cluster",
    "士兵的血", "一加仑的血", "一加侖的血", "洛克霍拉", "伊弗斯", "gallon of blood", "soldier's blood", "ivus", "lokholar",
    "士兵的勋章", "士官的勋章", "指挥官的勋章", "士兵的勳章", "士官的勳章", "指揮官的勳章", "medal",
    "士兵的食物", "士官的食物", "指挥官的食物", "flesh",
    "山羊皮", "霜狼毛皮", "ram hide", "frostwolf hide", "ram riding", "wolf riding",
    "深铁矿洞补给", "冷齿矿洞补给", "深鐵礦洞補給", "冷齒礦洞補給", "irondeep supplies", "coldtooth supplies",
}

-- 常用奥山交任务 NPC 坐标（联盟雷矛 / 部落霜狼）
A.NPCS = {
    Alliance = {
        { id = 17422, cn = "铁匠莫格特（护甲碎片）", en = "Murgot Deepforge (Scraps)", x = 0.435, y = 0.155 },
        { id = 17423, cn = "大德鲁伊雷弗拉尔（风暴水晶/伊弗斯）", en = "Arch Druid Renferal (Ivus)", x = 0.439, y = 0.126 },
        { id = 17642, cn = "山羊骑兵指挥官（山羊皮）", en = "Ram Rider Commander", x = 0.431, y = 0.168 },
    },
    Horde = {
        { id = 17422, cn = "铁匠雷格萨（护甲碎片）", en = "Smith Regzar (Scraps)", x = 0.495, y = 0.827 },
        { id = 17306, cn = "原始萨满瑟鲁加（士兵的血/洛克霍拉）", en = "Primalist Thurloga (Lokholar)", x = 0.501, y = 0.851 },
        { id = 17643, cn = "狼骑兵指挥官（霜狼毛皮）", en = "Wolf Rider Commander", x = 0.512, y = 0.835 },
    },
}

local function matchAVQuest(title)
    if type(title) ~= "string" or title == "" then return false end
    return T.Has(T.Low(T.Clean(title) or ""), QUEST_KEYS)
end
A.MatchAVQuest = matchAVQuest

local function parseProgress(text)
    if type(text) ~= "string" or text == "" then return end
    local cur, tot
    if T.AVProgress then cur, tot = T.AVProgress(text) end
    if not (cur and tot) then return end
    local low = T.Low(T.Clean(text) or "")
    local key, label
    if T.Has(low, { "护甲", "護甲", "armor", "scrap" }) then
        key, label = "armor", L("全团护甲升级", "Armor upgrade")
    elseif T.Has(low, { "水晶", "伊弗斯", "crystal", "ivus" }) then
        key, label = "ivus", L("伊弗斯召唤", "Ivus summon")
    elseif T.Has(low, { "血", "洛克霍拉", "blood", "lokholar" }) then
        key, label = "lok", L("洛克霍拉召唤", "Lokholar summon")
    else
        key, label = "prog_" .. tot, L("奥山进度", "AV progress")
    end
    A.progress = A.progress or {}
    A.progress[key] = { label = label, cur = cur, tot = tot }
end
A.ParseProgress = parseProgress

local function skipShift()
    local f = G("IsShiftKeyDown")
    if f then local ok, v = pcall(f); if ok and v then return true end end
    return false
end

function A.OnGossipShow()
    if not get("av") or not get("avTurnIn") or skipShift() then return end
    -- 解析对话文本中的全团收集进度
    local gt = (C_GossipInfo and C_GossipInfo.GetText) or G("GetGossipText")
    if gt then
        local ok, txt = pcall(gt)
        if ok and type(txt) == "string" then parseProgress(txt) end
    end
    -- C_GossipInfo 优先（12.0 标准）
    if C_GossipInfo then
        if C_GossipInfo.GetActiveQuests then
            local ok, list = pcall(C_GossipInfo.GetActiveQuests)
            if ok and type(list) == "table" then
                for _, q in ipairs(list) do
                    if q.isComplete and matchAVQuest(q.title) and C_GossipInfo.SelectActiveQuest then
                        pcall(C_GossipInfo.SelectActiveQuest, q.questID)
                        return
                    end
                end
            end
        end
        if C_GossipInfo.GetAvailableQuests then
            local ok, list = pcall(C_GossipInfo.GetAvailableQuests)
            if ok and type(list) == "table" then
                for _, q in ipairs(list) do
                    if matchAVQuest(q.title) and C_GossipInfo.SelectAvailableQuest then
                        pcall(C_GossipInfo.SelectAvailableQuest, q.questID)
                        return
                    end
                end
            end
        end
        if C_GossipInfo.GetOptions then
            local ok, opts = pcall(C_GossipInfo.GetOptions)
            if ok and type(opts) == "table" then
                for _, o in ipairs(opts) do
                    if matchAVQuest(o.name) and C_GossipInfo.SelectOption then
                        pcall(C_GossipInfo.SelectOption, o.gossipOptionID)
                        return
                    end
                end
            end
        end
    end
end

function A.OnQuestProgress()
    if not get("av") or not get("avTurnIn") or skipShift() then return end
    local qt = G("GetTitleText") and select(2, pcall(G("GetTitleText")))
    local pt = G("GetProgressText") and select(2, pcall(G("GetProgressText")))
    if type(pt) == "string" then parseProgress(pt) end
    if not matchAVQuest(qt) then return end
    local ic = G("IsQuestCompletable")
    if ic and select(2, pcall(ic)) and G("CompleteQuest") then
        pcall(G("CompleteQuest"))
    end
end

function A.OnQuestComplete()
    if not get("av") or not get("avTurnIn") or skipShift() then return end
    local qt = G("GetTitleText") and select(2, pcall(G("GetTitleText")))
    if not matchAVQuest(qt) then return end
    local nc = G("GetNumQuestChoices")
    local n = nc and select(2, pcall(nc)) or 0
    if (tonumber(n) or 0) <= 1 and G("GetQuestReward") then
        pcall(G("GetQuestReward"), 1)
    end
end

function A.PinTurnInNPC(which)
    local side = A.M and A.M.MyFaction() or "Horde"
    local list = A.NPCS[side]
    if not list then return false end
    local target = list[1]
    if which == "boss" or which == "summon" then target = list[2]
    elseif which == "mount" or which == "hide" then target = list[3]
    else
        -- 自动挑背包里折算声望最高的那一项对应的 NPC（兜底按已有物资）
        local bestRep = 0
        if A.BagRepValue then
            local _, det = A.BagRepValue()
            if det and #det > 0 then
                for _, item in ipairs(det) do
                    for _, npc in ipairs(list) do
                        if npc.id == item.id and item.rep > bestRep then bestRep = item.rep; target = npc end
                    end
                end
            end
        end
        if bestRep == 0 then
            for _, npc in ipairs(list) do
                if (A.cnt and (A.cnt[npc.id] or 0) > 0) then target = npc; break end
            end
        end
    end
    if A.PinCoord and target then return A.PinCoord(target.x, target.y, L(target.cn, target.en)) end
    return false
end

local tev = CreateFrame("Frame")
A.turnEv = tev
tev:SetScript("OnEvent", function(_, e)
    pcall(function()
        if e == "GOSSIP_SHOW" then A.OnGossipShow()
        elseif e == "QUEST_PROGRESS" then A.OnQuestProgress()
        elseif e == "QUEST_COMPLETE" then A.OnQuestComplete()
        end
    end)
end)

function A.TurnInEnter()
    for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do tev:RegisterEvent(e) end
end
function A.TurnInLeave()
    tev:UnregisterAllEvents()
end
