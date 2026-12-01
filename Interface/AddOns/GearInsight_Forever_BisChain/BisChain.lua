-- 60 级 BiS 任务奖励件的「任务线」面板（11-27 从 _Bis 的 BisTop.lua 搬来：_Bis 内存 169.9 / 170 KB 满了，任务线 + 数据挪进按需加载的 _BisChain，
--   第一次点任务件才 LoadAddOn（BisTop.lua 的 ns.BisChainLoad）；_Bis 里只留装备页 / 前 5 面板本身）
-- 11-27 用户截图密林头盔「这个任务链做好」：
--   · 每环三行：① 序号 · 任务名（右边「任务 60 级 · 56 级可接」，最后一环再标「奖励这件」）② 目标：一句话要做什么 ③ 接：找谁 · 在哪（有坐标写「地区 x, y」，
--     副本里写副本名 + 区域；和上一环同一个人写「同上」）
--   · 做完的环标灰打勾，当前该做的那一环淡金底 + 金字；长文本截断，悬停看全（任务说明原文 / 接任务人坐标）
--   · 阵营只在真有限制时标（只有一边能做）；联盟 / 部落各有一条（任务号不同、内容一样，如辛德拉的宝藏 7462 / 7877）不再标「联盟」
--   · 底下一行不重复任务名：「最低 56 级可接（第 1 环）· 已完成 x / n 环」；来源和最后一环任务名不一样时才写来源
--   · 点某一环：副本任务页有这个任务 → 打开副本任务页并定位（同「在副本任务页查看」）；没有 → 地图上标出接任务的人；右键 = 地图上标出
-- 数据 QuestChainData.lua（scripts/gi_forever_bis_quest_chain.py 生成，⛔ 别手改）
local _, ns = ...; ns = _G.GearInsightForever or ns

local qcSF, qcChild, qcDQ, qcRows = nil, nil, nil, {}   -- 任务线区（第一次用才建，挂在 BisTop 的小面板上）：滚动区 / 一环一个按钮 / 「在副本任务页查看」
local function tipHide() GameTooltip:Hide() end

-- 「I 物品 / Q 任务 / N 接任务的人 / O 任务说明」按行首定位，用到才拆
local function qcLine(prefix)
    local d = ns.QuestChainData and ns.QuestChainData.d
    if type(d) ~= "string" then return nil end
    local p = string.find(d, "\n" .. prefix, 1, true)
    if not p then return nil end
    local q = string.find(d, "\n", p + 1, true) or (#d + 1)
    return (d:sub(p + 1 + #prefix, q - 1):gsub("\r", ""))
end
local function qcSplit(s, sep)
    local out, p = {}, 1
    while true do
        local q = string.find(s, sep, p, true)
        if not q then out[#out + 1] = s:sub(p); return out end
        out[#out + 1] = s:sub(p, q - 1); p = q + 1
    end
end
-- N 行第 5 段坐标：7 个字符 base64url = uiMapID 3 位 + x*10 2 位 + y*10 2 位（gi_forever_bis_quest_chain.py pos_code）；不对 → nil
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function qcPos(c)
    if not c or #c ~= 7 then return nil end
    local v = {}
    for i = 1, 7 do
        local p = string.find(B64, c:sub(i, i), 1, true)
        if not p then return nil end
        v[i] = p - 1
    end
    return v[1] * 4096 + v[2] * 64 + v[3], (v[4] * 64 + v[5]) / 10, (v[6] * 64 + v[7]) / 10
end
local qcC = {}
-- 一个任务号 → 一环 { id, lv 任务等级, req 需要等级, n 任务名, g 一句话目标, o 任务说明, npc, zone, ui / x / y }
local function qcQuest(qs)
    local f = qcSplit(qcLine("Q" .. qs .. "\t") or "", "\t")
    local w = qcSplit(qcLine("N" .. (f[5] or "") .. "\t") or "", "\t")   -- 接任务的人（同一个人只存一行）
    local o = qcSplit(qcLine("O" .. qs .. "\t") or "", "\t")
    local function pick(t, i) local zh, en = t[i] or "", t[i + 1] or ""; return ns.L(zh, en ~= "" and en or zh) end
    local ui, x, y = qcPos(w[5])
    return { id = tonumber(qs), lv = tonumber(f[1]) or 0, req = tonumber(f[2]) or 0, n = pick(f, 3), g = pick(f, 6), o = pick(o, 1),
        npc = pick(w, 1), zone = pick(w, 3), ui = ui, x = x, y = y }
end
-- 11-27 用户「联盟部落都认出来委任徽章」：C 行 = 银色黎明委任徽章 12846 去哪接（阵营按 QuestieDB 任务：A 联盟 普尔哈特 / H 部落 加鲁什 / 空 = 两阵营通用 瑟伦霍夫公爵）
--   id 是委任徽章或同效果的 BiS 件（黎明之印 / 黎明符文）→ { item, 一环…（多一个 fac = "A" / "H" / ""） }：只列本阵营 + 两阵营通用，拿不到阵营（中立）三处全列；别的物品 → nil
function ns.BisCommission(id)
    local f = qcSplit(qcLine("C") or "", "\t")
    local item = tonumber(f[1])
    if not (item and id) or (id ~= item and not string.find("," .. (f[3] or "") .. ",", "," .. id .. ",", 1, true)) then return nil end
    local fg = UnitFactionGroup and UnitFactionGroup("player")
    local my = (fg == "Alliance" and "A") or (fg == "Horde" and "H") or nil
    local c = { item = item }
    for _, part in ipairs(qcSplit(f[2] or "", "|")) do
        local side, ids = part:match("^(%a?):(.+)$")
        if side and (side == "" or not my or side == my) then
            for _, qs in ipairs(qcSplit(ids, ",")) do
                local q = qcQuest(qs)
                q.fac = side
                c[#c + 1] = q
            end
        end
    end
    return c[1] and c or nil
end
-- 物品 → { side = "" 两边一样 / "A" / "H", only = 只有这一边能做, 一环（qcQuest）… }；没有 → nil
function ns.BisQuestChain(id)
    local c = qcC[id]
    if c ~= nil then return c or nil end
    local raw = id and qcLine("I" .. id .. "\t")
    local ref = raw and raw:match("^=(%d+)$")   -- 同一条任务线只存一次：「=物品」
    if ref then raw = qcLine("I" .. ref .. "\t") end
    local by, first, nside = {}, nil, 0
    for _, part in ipairs(raw and qcSplit(raw, "|") or {}) do
        local side, ids = part:match("^(%a?):(.+)$")
        if side then by[side] = ids; first = first or side; nside = nside + 1 end
    end
    local my = (UnitFactionGroup and UnitFactionGroup("player")) == "Horde" and "H" or "A"
    local side = (by[""] and "") or (by[my] and my) or first
    if side then
        c = { side = side, only = side ~= "" and nside == 1 }
        for _, qs in ipairs(qcSplit(by[side], ",")) do c[#c + 1] = qcQuest(qs) end
        if #c == 0 then c = nil end
    end
    qcC[id] = c or false
    return c
end

local function questDone(qid)
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    if not (fn and qid and qid > 0) then return false end
    local ok, r = pcall(fn, qid)
    return (ok and r) and true or false
end
-- 副本任务页里有这个任务 → 它所在的副本（_Plan 的 DungeonQuestData；没加载 / 没有 → nil）
local function dqDungeon(qid)
    local dq = ns.DQ
    local q = dq and dq.quests and qid and dq.quests[qid]
    if not (q and (q.d or "") ~= "") then return nil end
    for _, d in ipairs(dq.dungeons or {}) do if d.k == q.d then return d end end
    return nil
end

local QC_W, QC_VIEW, QC_TOP = 452, 300, 82
local function chainWheel(self, d)
    local max = rawget(self, "giMax") or 0
    local v = (self:GetVerticalScroll() or 0) - d * 45
    self:SetVerticalScroll(math.max(0, math.min(max, v)))
end
local function qcWho(q) return q.npc ~= "" and q.npc or q.n end
local function qcWhere(q)
    return (q.zone ~= "" and q.zone or "") .. (q.ui and ((q.zone ~= "" and " " or "") .. q.x .. ", " .. q.y) or "")
end
local function mapPin(q)
    if not (q and q.ui and ns.ShowOnMap) then return nil end
    ns.ShowOnMap(q.ui, { { q.x, q.y } }, qcWho(q))
    ns.Print(ns.L("已在地图上标出：", "Map pin set: ") .. qcWho(q) .. ns.L("（", " (") .. qcWhere(q) .. ns.L("）", ")"))
    return true
end
-- 悬停：看全（任务名 / 等级 / 目标 / 任务说明 / 接任务人在哪）+ 能点什么
local function chainEnter(self)
    local q = rawget(self, "giQ")
    if not q then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(q.n ~= "" and q.n or ("#" .. q.id), 1, 0.82, 0)
    if q.lv > 0 then
        GameTooltip:AddLine(string.format(ns.L("任务等级 %d · 最低 %d 级可接", "Quest level %d - requires level %d"), q.lv, q.req), 0.8, 0.8, 0.8)
    end
    if q.g ~= "" then GameTooltip:AddLine(ns.L("目标：", "Goal: ") .. q.g, 1, 1, 1, true) end
    if q.o ~= "" then GameTooltip:AddLine(q.o, 0.7, 0.7, 0.7, true) end
    if q.fac then GameTooltip:AddLine(ns.L("委任徽章 / 黎明之印 / 黎明符文同效果：戴着打天灾怪才掉天灾石，只能戴一件", "Commission / Seal / Rune of the Dawn work the same: wear one to loot Scourgestones"), 0.4, 0.8, 1, true) end
    if q.npc ~= "" or q.zone ~= "" then GameTooltip:AddLine(ns.L("接任务：", "Quest giver: ") .. qcWho(q) .. (qcWhere(q) ~= "" and ("  " .. qcWhere(q)) or ""), 0.8, 0.8, 0.8, true) end
    if questDone(q.id) then GameTooltip:AddLine(ns.L("已完成", "Completed"), 0.3, 1, 0.3) end
    local dq = dqDungeon(q.id)
    if dq then GameTooltip:AddLine(ns.L("点击：在副本任务页定位这个任务", "Click: show in Dungeon quests"), 0.6, 0.6, 0.6) end
    if q.ui then
        GameTooltip:AddLine((dq and ns.L("右键：在地图上标出 ", "Right-click: map pin - ") or ns.L("点击：在地图上标出 ", "Click: map pin - ")) .. qcWho(q), 0.6, 0.6, 0.6)
    elseif not dq then
        GameTooltip:AddLine(ns.L("没有坐标", "No coordinates"), 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end
local function chainClick(self, btn)
    local q = rawget(self, "giQ")
    if not q then return nil end
    local dq = btn ~= "RightButton" and dqDungeon(q.id)
    if dq and ns.ShowDungeonQuests then
        local f = ns._BisPopFrame and ns._BisPopFrame()
        if f then f:Hide() end
        ns.ShowDungeonQuests(dq, (ns.ActivePage and ns.ActivePage()) or (ns.GearPage or {}).page or UIParent, q.id)
        return true
    end
    return mapPin(q)
end
local function chainRow(i)
    local r = qcRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, qcChild)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 0.82, 0, 0.10)   -- 当前该做的那一环
    r.lv = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); r.lv:SetPoint("TOPRIGHT", -2, -2); r.lv:SetJustifyH("RIGHT")
    r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); r.t:SetPoint("TOPLEFT", 2, -1); r.t:SetPoint("RIGHT", r.lv, "LEFT", -6, 0)
    r.goal = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.goal:SetPoint("TOPLEFT", 18, -17); r.goal:SetPoint("RIGHT", -2, 0)
    r.who = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); r.who:SetPoint("TOPLEFT", 18, -30); r.who:SetPoint("RIGHT", -2, 0)
    for _, fs in ipairs({ r.t, r.goal, r.who }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end   -- 放不下就截断，悬停看全
    r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.08)
    r:SetScript("OnEnter", chainEnter); r:SetScript("OnLeave", tipHide); r:SetScript("OnClick", chainClick)
    qcRows[i] = r
    return r
end
local ROW_H = 45
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t "

-- 换别的内容（前 5 / 装备页 / 附魔）时 BisTop 的 pop() 调这个收起任务线区
function ns.BisChainHide()
    if qcSF then qcSF:Hide(); qcDQ:Hide() end
end

-- 同一个面板的第四种内容：这件 + 任务线（一环一个按钮，做完的标灰打勾，当前这环淡金底，最后一环标「奖励这件」；环数多可滚轮翻）
-- info = ns.BisItemInfo(id)；qn = 任务名（BisData 来源去掉「任务：」）：副本任务页里也找得到这件 → 底下给「在副本任务页查看」
function ns.BisShowChain(id, info, qn)
    info = info or {}
    -- 11-26 用户截图屠兽者三叉戟（任务「绘制前路」）：没有任务线数据也开面板，只列一环（任务名 + 接任务人 / 地点数据待补 + 来源）
    local ch = ns.BisQuestChain(id) or { side = "", { id = 0, lv = 0, req = 0, npc = "", zone = "", g = "", o = "", n = ns.L(qn or "", info.sEn or qn or "") } }
    local f0 = ns._BisPopFrame and ns._BisPopFrame()
    local was = f0 and f0:IsShown()
    local n = #ch
    local tag = ch.only and (ch.side == "A" and ns.L(" · 仅联盟", " - Alliance only") or ns.L(" · 仅部落", " - Horde only")) or ""
    local f = ns.BisPop(ns.BisItemName(id) .. string.format(ns.L(" · 任务线（共 %d 环）", " - quest chain (%d steps)"), n) .. tag, { ns.BisItemRow({ id = id }, nil) }, nil)
    if not qcSF then
        qcSF = CreateFrame("ScrollFrame", nil, f)
        qcChild = CreateFrame("Frame", nil, qcSF)
        qcSF:SetScrollChild(qcChild)
        qcSF:EnableMouseWheel(true); qcSF:SetScript("OnMouseWheel", chainWheel)
        qcDQ = CreateFrame("Button", nil, f)
        qcDQ.t = qcDQ:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); qcDQ.t:SetPoint("RIGHT")
        qcDQ.t:SetText(ns.L("在副本任务页查看 >", "Open in Dungeon quests >"))
        qcDQ:SetSize(160, 18); qcDQ:SetPoint("BOTTOMRIGHT", -14, 10)
        local hl = qcDQ:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
    end
    local done, cur, prevWho = 0, nil, nil
    for i, q in ipairs(ch) do
        local isDone = questDone(q.id)
        if isDone then done = done + 1 elseif not cur then cur = i end
    end
    for i, q in ipairs(ch) do
        local isDone, isCur = questDone(q.id), i == cur
        local r = chainRow(i)
        -- ① 序号 · 任务名 ……… 任务 60 级 · 56 级可接（最后一环前面加「奖励这件」）
        r.t:SetText((isDone and CHECK or "") .. i .. ". " .. (q.n ~= "" and q.n or ("#" .. q.id)))
        local lv = q.lv > 0 and string.format(ns.L("任务 %d 级 · %d 级可接", "Lv %d - req %d"), q.lv, q.req) or ""
        r.lv:SetText((i == n and ("|cffffd100" .. ns.L("奖励这件", "Rewards this") .. "|r" .. (lv ~= "" and "  " or "")) or "") .. lv)
        -- ② 目标
        r.goal:SetText(q.g ~= "" and (ns.L("目标：", "Goal: ") .. q.g) or "")
        -- ③ 接：谁 · 在哪（和上一环同一个人 → 同上）
        local who = q.npc .. "\t" .. q.zone
        local wt
        if q.npc == "" and q.zone == "" then
            wt = ns.L("接任务人 / 地点：数据待补", "Giver / location: TBD")
        elseif who == prevWho then
            wt = ns.L("接：同上", "From: same as above")
        else
            wt = ns.L("接：", "From: ") .. qcWho(q) .. (qcWhere(q) ~= "" and (" · " .. qcWhere(q)) or "")
        end
        prevWho = who
        r.who:SetText(wt)
        if isDone then
            for _, fs in ipairs({ r.t, r.goal, r.who }) do fs:SetTextColor(0.5, 0.5, 0.5) end
        else
            if isCur then r.t:SetTextColor(1, 0.82, 0) else r.t:SetTextColor(1, 1, 1) end
            r.goal:SetTextColor(0.9, 0.9, 0.9); r.who:SetTextColor(0.62, 0.62, 0.62)
        end
        r.bg:SetShown(isCur and n > 1)
        r.hl:SetShown(q.ui ~= nil or dqDungeon(q.id) ~= nil)   -- 能点（地图 / 副本任务页）才有悬停高亮
        rawset(r, "giQ", q)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H); r:SetSize(QC_W, ROW_H - 2); r:Show()
    end
    -- 11-27 委任徽章（黎明之印 / 黎明符文同效果）：任务线下面按玩家阵营列去哪接 —— 本阵营一处 + 两阵营通用一处（不编号、不算环数）
    local cm = ns.BisCommission(id) or {}
    local FAC = { A = ns.L("联盟", "Alliance"), H = ns.L("部落", "Horde"), [""] = ns.L("两阵营通用", "both factions") }
    for k, q in ipairs(cm) do
        local r, isDone = chainRow(n + k), questDone(q.id)
        r.t:SetText((isDone and CHECK or "") .. "|cff66ccff" .. ns.L("委任徽章（", "Argent Dawn Commission (") .. FAC[q.fac] .. ns.L("）", ")") .. "|r")
        r.lv:SetText(q.lv > 0 and string.format(ns.L("任务 %d 级 · %d 级可接", "Lv %d - req %d"), q.lv, q.req) or "")
        r.goal:SetText(q.g ~= "" and (ns.L("目标：", "Goal: ") .. q.g) or "")
        r.who:SetText(ns.L("接：", "From: ") .. qcWho(q) .. (qcWhere(q) ~= "" and (" · " .. qcWhere(q)) or ""))
        r.t:SetTextColor(1, 1, 1)
        for _, fs in ipairs({ r.goal, r.who }) do if isDone then fs:SetTextColor(0.5, 0.5, 0.5) else fs:SetTextColor(0.62, 0.62, 0.62) end end
        r.bg:Hide(); r.hl:SetShown(q.ui ~= nil)
        rawset(r, "giQ", q)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(n + k - 1) * ROW_H); r:SetSize(QC_W, ROW_H - 2); r:Show()
    end
    for i = n + #cm + 1, #qcRows do qcRows[i]:Hide() end
    f:SetWidth(480)
    local h = (n + #cm) * ROW_H
    local view = math.min(h, QC_VIEW)
    qcSF:ClearAllPoints(); qcSF:SetPoint("TOPLEFT", 14, -QC_TOP); qcSF:SetPoint("RIGHT", -14, 0); qcSF:SetHeight(view)
    qcChild:SetSize(QC_W, h)
    rawset(qcSF, "giMax", h - view)
    qcSF:SetVerticalScroll(math.max(0, math.min(h - view, (math.max(1, (cur or 1) - 2) - 1) * ROW_H)))   -- 先滚到还没做的那一环附近
    qcSF:Show()
    local dq = qn and ns.DQOpenForItem and ns.DQOpenForItem(id, qn, true)
    qcDQ:SetShown(dq and true or false)
    qcDQ:SetScript("OnClick", function() local p = ns._BisPopFrame and ns._BisPopFrame(); if p then p:Hide() end; ns.DQOpenForItem(id, qn) end)
    -- 底下一行：来源（和最后一环任务名不一样才写）· 最低几级可接 · 已完成几环 · 滚轮
    local src = ns.BisSrcText(info.how, info.s or "", info.sEn)
    local lastN = ch[n].n or ""
    local bits = {}
    if lastN == "" or not string.find(src, lastN, 1, true) or n == 1 and ch[1].lv == 0 then bits[#bits + 1] = ns.L("来源：", "Source: ") .. src end
    if ch[1].req > 1 then bits[#bits + 1] = string.format(n > 1 and ns.L("最低 %d 级可接（第 1 环）", "Starts at Lv %d (step 1)") or ns.L("最低 %d 级可接", "Requires Lv %d"), ch[1].req) end
    if done > 0 then bits[#bits + 1] = string.format(ns.L("已完成 %d / %d 环", "%d / %d done"), done, n) end
    if cm[1] then bits[#bits + 1] = ns.L("委任徽章同效果，戴一件就行", "Commission works the same, wear one") end
    if h > view then bits[#bits + 1] = ns.L("滚轮翻看全部", "scroll for more") end
    f.note:ClearAllPoints(); f.note:SetPoint("TOPLEFT", 14, -QC_TOP - view - 8); f.note:SetPoint("RIGHT", -14, 0)
    f.note:SetText(table.concat(bits, " · ")); f.note:Show()
    f:SetHeight(QC_TOP + view + 8 + 40 + (dq and 20 or 0))
    if not was then f:ClearAllPoints(); f:SetPoint("CENTER", (ns.GearPage or {}).page or UIParent, "CENTER", 0, 0) end
    return f
end
ns._BisChainFrame = function() return qcSF, qcRows, qcDQ end   -- 测试用
ns._bisChainReady = true
