-- 组队 · 同任务的人 —— 扫描聊天频道（11-18 用户「任务组队加上感知大脚组队频道等各频道，相同任务的能力」「有个开关打开，就开始扫描」
--   「并探知最新的消息跟这个任务有关的，展示，方便组人和私聊」）
--
-- 插件信标（QuestMates.lua，GIFQM1）只能看到装了本插件的人；这里补上「没装插件、但在频道里喊了我任务」的人：
--   · 开关 ns.db.qm.chanScan（默认关；页签里「扫描聊天频道」勾，/gi qm chan on|off）。
--     开 → 注册 CHAT_MSG_CHANNEL（所有已加入的频道：大脚世界频道 / 综合 / 交易 / 寻求组队 / 本地防务…，频道名照游戏给的）
--          + CHAT_MSG_SAY / CHAT_MSG_YELL（附近说话 / 大喊：同样是「身边有人在喊这个任务」，量小、便宜）+ QUEST_LOG_UPDATE（任务名索引记脏）
--     关 → 立刻注销这些事件、清空结果
--   · 命中 = 消息里提到「我任务日志里的任务」：
--       ① 任务链接 |Hquest:ID 直接按 ID 认（最准）
--       ② 纯文字按任务名匹配：任务名和消息都先「规范化」（去颜色码 / 去链接 / 去纹理、A-Z 变小写、去 ASCII 标点空白、去常见全角标点）再做纯文本 find
--          防误判：中文任务名规范化后 ≥ 4 个字；英文 / 拼音（不含中日韩字）要 ≥ 2 个单词且 ≥ 8 个字母；
--                   在 STOP 名单里（求组 / 一起做任务这类喊话套话、Wanted 这类单词）的不按文字认；拿不到标题的（#ID）不认
--   · 结果按人合并：每人一条（最新那条消息），记下他提到过的每个任务各自最新的一条（按任务筛选时显示那条）；
--     最多 MAX_ENTRIES 人（超了丢最久没说话的）、EXPIRE 秒没再提就过期；自己的消息不收；拒绝过 / 已有队伍的人按现有规则在列表里藏掉
-- 性能：每条聊天消息 = 一次 find("|Hquest:") + （够长时）一次规范化 + 对任务名列表（≤ MAX_NAMES 个，按任务日志建好、日志变了才重建）各一次纯文本 find；
--   没命中不建表；没有 OnUpdate。
-- ⛔ 只读聊天，不发任何消息、不碰暴雪聊天框 / 全局表；密语 / 邀请只在界面按钮里由玩家点（复用 QM.Whisper / QM.Invite）
-- ⛔ HOLD 中（_hold.txt）：游戏里实测通过、用户点头后再移出。界面在 GearInsight_Forever_GroupUI/QuestMatesChanUI.lua（也 HOLD）
local _, ns = ...; ns = _G.GearInsightForever or ns
local QM = ns.QM
if not QM or not QM._b then return end
local B = QM._b
local L, now, dbq = B.L, B.now, B.dbq
local find, sub, gsub = string.find, string.sub, string.gsub

local QC = {}
QM.Chan = QC
QC.EXPIRE = 300        -- 秒：一个人 5 分钟没再提我的任务 → 过期
QC.MAX_ENTRIES = 60    -- 最多记多少人（超了丢最久没说话的）
QC.MAX_SHOW = 30       -- 列表里最多显示多少条
QC.MAX_NAMES = 60      -- 任务名索引最多多少个（任务日志本身 ≤ 35）
QC.MIN_CJK = 4         -- 中文任务名至少几个字才按文字认
QC.MIN_LATIN = 8       -- 英文任务名规范化后至少几个字母
QC.REBUILD_GAP = 5     -- 秒：任务日志变了，最多这么久重建一次任务名索引
QC.MAX_TEXT = 255      -- 存消息原文的上限（聊天本身 ≤ 255 字节）
QC.entries = {}        -- [短名] = { name, short, cls, clsName, t, text, chan, n, by = { [qid] = { t, text, chan } } }
QC.count = 0
QC.registered = {}     -- 当前注册着的事件（测试 / 探针看）

-- 规范化 ----------------------------------------------------------------
local LOWER = {}
for c = 65, 90 do LOWER[string.char(c)] = string.char(c + 32) end
-- 全角标点（任务名里的「」·：和喊话里的，。！？都去掉，两边一致）
local WIDE_PUNCT = { "，", "。", "！", "？", "：", "；", "、", "「", "」", "『", "』", "【", "】", "《", "》", "（", "）", "·", "“", "”", "‘", "’", "…", "～", "—" }
local function norm(s)
    s = gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = gsub(s, "|r", "")
    s = gsub(s, "|H.-|h.-|h", "")       -- 链接整段去掉（任务链接已按 ID 认过；物品名别撞任务名）
    s = gsub(s, "|T.-|t", "")
    s = gsub(s, "|A.-|a", "")
    s = gsub(s, "[A-Z]", LOWER)         -- ⛔ 别用 string.lower：跟着 C 运行库区域设置走，可能改坏中文字节
    s = gsub(s, "[\1-\47\58-\64\91-\96\123-\127]", "")   -- ASCII 标点 + 空白 + 控制字符（数字字母留着）
    if find(s, "[\226-\239]") then
        for i = 1, #WIDE_PUNCT do s = gsub(s, WIDE_PUNCT[i], "") end
    end
    return s
end
QC.Norm = norm

local function nChars(s) return #s - select(2, gsub(s, "[\128-\191]", "")) end   -- UTF-8 字数
local function hasCJK(s) return find(s, "[\228-\233][\128-\191][\128-\191]") ~= nil end   -- 中日韩统一汉字（U+4E00–U+9FFF）

-- 套话：任务名规范化后正好是这些的，不按文字认（只认链接）
local STOP = {}
for _, w in ipairs({ "求组任务", "一起做任务", "组队做任务", "任务组队", "有人一起吗", "一起组队吗", "来人一起", "精英任务", "日常任务",
    "lookingforgroup", "lookingformore", "anyonewantto", "wanted", "collecting", "investigation" }) do STOP[w] = true end
QC.STOP = STOP

-- 返回规范化后的 key（能按文字认）或 nil + 原因
function QC.NameKey(title)
    if type(title) ~= "string" or title == "" or ns.Secret(title) then return nil, "none" end
    if find(title, "^#%d+$") then return nil, "noTitle" end
    local k = norm(title)
    if k == "" then return nil, "empty" end
    if STOP[k] then return nil, "stop" end
    if hasCJK(k) then
        if nChars(k) < QC.MIN_CJK then return nil, "short" end
    else
        if not find(k, "%a") then return nil, "digits" end
        local words = 0
        for _ in title:gmatch("%a[%a']*") do words = words + 1 end
        if words < 2 or #k < QC.MIN_LATIN then return nil, "short" end
    end
    return k
end

-- 任务名索引 ---------------------------------------------------------------
local idx = { ids = {}, names = {}, nNames = 0, minLen = 1e9, titles = {}, dirty = true, at = -1e9, any = false }
QC._idx = idx

-- 只读标题（不读目标进度，比 QM.MyQuests 便宜）
local function questTitles(out)
    local n = 0
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then n = select(1, C_QuestLog.GetNumQuestLogEntries()) or 0
    elseif GetNumQuestLogEntries then n = select(1, GetNumQuestLogEntries()) or 0 end
    for i = 1, tonumber(n) or 0 do
        local title, isHeader, qid
        if C_QuestLog and C_QuestLog.GetInfo then
            local ok, info = pcall(C_QuestLog.GetInfo, i)
            if ok and type(info) == "table" then title, isHeader, qid = B.safe(info.title), info.isHeader, B.safe(info.questID) end
        elseif GetQuestLogTitle then
            local ok, t1, _, _, t4, _, _, _, t8 = pcall(GetQuestLogTitle, i)
            if ok then title, isHeader, qid = B.safe(t1), t4, B.safe(t8) end
        end
        qid = tonumber(qid)
        if qid and qid > 0 and not isHeader then out[#out + 1] = { id = qid, title = (type(title) == "string" and title) or ("#" .. qid) } end
    end
    return out
end

function QC.Rebuild()
    local ids, names, titles = {}, {}, {}
    local minLen = 1e9
    for _, q in ipairs(questTitles({})) do
        ids[q.id] = true
        titles[q.id] = q.title
        local k = #names < QC.MAX_NAMES and QC.NameKey(q.title)
        if k then
            names[#names + 1] = { key = k, qid = q.id }
            if #k < minLen then minLen = #k end
        end
    end
    -- 长的在前（「斑马的威胁」和「斑马的威胁（二）」都在日志里时两个都认，先比长的）
    table.sort(names, function(a, b) if #a.key ~= #b.key then return #a.key > #b.key end return a.qid < b.qid end)
    idx.ids, idx.names, idx.nNames, idx.titles, idx.minLen = ids, names, #names, titles, minLen
    idx.any = next(ids) ~= nil
    idx.dirty, idx.at = false, now()
end

local function ensureIndex()
    if idx.dirty and now() - idx.at >= QC.REBUILD_GAP then QC.Rebuild() end
end
function QC.MarkDirty() idx.dirty = true end
function QC.Title(qid) ensureIndex(); return idx.titles[qid] end

-- 匹配：返回 { [qid] = true } 或 nil（没命中不建表）
function QC.Match(text)
    if type(text) ~= "string" or text == "" or ns.Secret(text) then return nil end
    ensureIndex()
    if not idx.any then return nil end
    if #text > 512 then text = sub(text, 1, 512) end
    local hit
    if find(text, "|Hquest:", 1, true) then
        for id in text:gmatch("|Hquest:(%d+)") do
            id = tonumber(id)
            if id and idx.ids[id] then hit = hit or {}; hit[id] = true end
        end
    end
    if idx.nNames > 0 and #text >= idx.minLen then
        local m = norm(text)
        local ml = #m
        if ml >= idx.minLen then
            local names = idx.names
            for i = 1, idx.nNames do
                local n = names[i]
                if #n.key <= ml and not (hit and hit[n.qid]) and find(m, n.key, 1, true) then hit = hit or {}; hit[n.qid] = true end
            end
        end
    end
    return hit
end

-- 记录 ---------------------------------------------------------------------
local function clean(v) if v == nil or ns.Secret(v) then return nil end return v end
local function whoOf(guid)
    guid = clean(guid)
    if type(guid) ~= "string" or not GetPlayerInfoByGUID then return nil end
    local ok, locCls, cls = pcall(GetPlayerInfoByGUID, guid)
    if not ok then return nil end
    return clean(cls), clean(locCls)
end
-- 频道名照游戏给的：优先 channelBaseName（「大脚世界频道」「交易」），没有就用 channelName 去掉前面的「2. 」
local function chanLabel(ev, chanName, chanBase)
    if ev == "CHAT_MSG_SAY" then return L("附近", "Say") end
    if ev == "CHAT_MSG_YELL" then return L("大喊", "Yell") end
    local b = clean(chanBase)
    if type(b) == "string" and b ~= "" then return b end
    local n = clean(chanName)
    if type(n) == "string" and n ~= "" then return (gsub(n, "^%d+%.%s*", "")) end
    return L("频道", "Channel")
end

local function evictOldest()
    local oldK, oldT
    for k, e in pairs(QC.entries) do if not oldT or e.t < oldT then oldK, oldT = k, e.t end end
    if oldK then QC.entries[oldK] = nil; QC.count = QC.count - 1 end
end

-- 过期清理；有删掉的返回 true
function QC.Purge()
    local t, removed = now(), false
    for k, e in pairs(QC.entries) do
        for qid, m in pairs(e.by) do if t - m.t > QC.EXPIRE then e.by[qid] = nil end end
        if next(e.by) == nil or t - e.t > QC.EXPIRE then QC.entries[k] = nil; QC.count = QC.count - 1; removed = true end
    end
    return removed
end

function QC.OnChat(ev, text, sender, chanName, guid, chanBase)
    if not QC.On() then return false end
    if type(sender) ~= "string" or sender == "" or ns.Secret(sender) then return false end
    if type(text) ~= "string" or ns.Secret(text) then return false end
    local short = sender:match("^([^%-]+)") or sender
    if QM.IsMe and QM.IsMe(sender, short, clean(guid)) then return false end
    local hit = QC.Match(text)
    if not hit then return false end
    local t = now()
    local e = QC.entries[short]
    if not e then
        if QC.count >= QC.MAX_ENTRIES then evictOldest() end
        e = { short = short, by = {}, n = 0 }
        QC.entries[short] = e
        QC.count = QC.count + 1
    end
    if #text > QC.MAX_TEXT then text = sub(text, 1, QC.MAX_TEXT) end
    local ch = chanLabel(ev, chanName, chanBase)
    e.name, e.t, e.text, e.chan, e.n = sender, t, text, ch, e.n + 1
    if not e.cls then e.cls, e.clsName = whoOf(guid) end
    for qid in pairs(hit) do
        local m = e.by[qid]
        if m then m.t, m.text, m.chan = t, text, ch else e.by[qid] = { t = t, text = text, chan = ch } end
    end
    QM.dirty = true
    return true
end

-- 列表数据：按时间倒序（最新在上），每人一条；selQid = 只看提到这个任务的（显示他关于这个任务的最新一条）
-- 返回 rows, total；row = { key, name, cls, clsName, t, text, chan, qids = {…}, n }
function QC.Rows(selQid)
    QC.Purge()
    ensureIndex()
    local out = {}
    for short, e in pairs(QC.entries) do
        if not (QM.IsDeclined and QM.IsDeclined(short)) and not (QM.IsBusy and QM.IsBusy(short)) then
            local best, qids = nil, nil
            for qid, m in pairs(e.by) do
                if idx.ids[qid] and (not selQid or qid == selQid) then
                    qids = qids or {}
                    qids[#qids + 1] = qid
                    if not best or m.t > best.t then best = m end
                end
            end
            if best then
                table.sort(qids)
                out[#out + 1] = { key = short, name = e.name, cls = e.cls, clsName = e.clsName, t = best.t, text = best.text, chan = best.chan, qids = qids, n = e.n }
            end
        end
    end
    table.sort(out, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.key < b.key end)
    local total = #out
    for i = total, QC.MAX_SHOW + 1, -1 do out[i] = nil end
    return out, total
end

-- 开关 ---------------------------------------------------------------------
local EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "QUEST_LOG_UPDATE" }
local ev = CreateFrame("Frame")
QC.ev = ev

function QC.On()
    local ok, q = pcall(dbq)
    return ok and q.chanScan == true
end

function QC.Clear()
    for k in pairs(QC.entries) do QC.entries[k] = nil end
    QC.count = 0
end

function QC.Apply()
    local on = QC.On()
    for _, e in ipairs(EVENTS) do
        if on and not QC.registered[e] then
            local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
            if valid and pcall(ev.RegisterEvent, ev, e) then QC.registered[e] = true end
        elseif not on and QC.registered[e] then
            pcall(ev.UnregisterEvent, ev, e)
            QC.registered[e] = nil
        end
    end
    if on then
        idx.dirty, idx.at = true, -1e9
        if not QC.ticker and C_Timer and C_Timer.NewTicker then
            QC.ticker = C_Timer.NewTicker(15, function() if QC.Purge() then QM.dirty = true end end)
        end
    else
        QC.Clear()
        if QC.ticker and QC.ticker.Cancel then pcall(QC.ticker.Cancel, QC.ticker) end
        QC.ticker = nil
    end
    QM.dirty = true
end

function QC.Set(on)
    local ok, q = pcall(dbq)
    if not ok then return end
    q.chanScan = on and true or nil
    QC.Apply()
end

ev:SetScript("OnEvent", function(_, e, a1, a2, _, a4, _, _, _, _, a9, _, _, a12)
    if e == "QUEST_LOG_UPDATE" then idx.dirty = true
    elseif e == "PLAYER_ENTERING_WORLD" then
        pcall(ev.UnregisterEvent, ev, "PLAYER_ENTERING_WORLD")
        QC.Apply()
    elseif e == "CHAT_MSG_CHANNEL" or e == "CHAT_MSG_SAY" or e == "CHAT_MSG_YELL" then
        pcall(QC.OnChat, e, a1, a2, a4, a12, a9)
    end
end)
-- 存档登录时才有：进世界后按存档挂 / 不挂；已经有存档（/reload 后子插件晚加载）就直接按存档来
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
if ns.db then QC.Apply() end

-- /gi qm chan on|off（其余子命令照旧交给 QuestMates.lua）
ns.ExtraSlash = ns.ExtraSlash or {}
local prevSlash = ns.ExtraSlash.qm
ns.ExtraSlash.qm = function(rest, rawRest)
    if rest == "chan on" or rest == "chan off" or rest == "chan" then
        local on = (rest == "chan on") or (rest == "chan" and not QC.On())
        QC.Set(on)
        ns.Print(on and L("组队：开始扫描聊天频道里提到你任务的人（大脚世界频道 / 综合 / 交易 / 寻求组队…）", "Group up: scanning chat channels for players mentioning your quests")
            or L("组队：已停止扫描聊天频道，结果已清空", "Group up: channel scan off, results cleared"))
        return
    end
    if prevSlash then return prevSlash(rest, rawRest) end
end
