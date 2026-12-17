-- 组队 · 同任务的人 —— 「频道消息」一段（11-18，数据在 GearInsight_Forever_Group/QuestMatesChan.lua）
--   用户「任务组队加上感知大脚组队频道等各频道，相同任务的能力」「有个开关打开，就开始扫描」
--   「并探知最新的消息跟这个任务有关的，展示，方便组人和私聊」
-- 放在插件用户那一段下面：段头右边一个勾「扫描聊天频道」（默认关，存 ns.db.qm.chanScan）；
--   开着时按时间倒序（最新在上）列出频道里提到我任务的人，每人一条（同一个人多条合并成最新一条，悬停看合并了几条）：
--   第一行 名字（职业色，拿得到才有）· 多久前 · [频道名] · 命中的任务；第二行 消息原文（链接保留，太长截断，悬停看全文）
--   右边「密语」（QM.Whisper，和其他行右键同一套话术）+「邀请」（QM.Invite / QM.CanInvite）；点名字 = 打开对他的密语输入框（不替你发任何话）
--   选了具体任务（含「自动」）时只列提到这个任务的人，显示他关于这个任务的最新一条；「全部共同任务」时列全部命中
-- ⛔ 这里不发任何消息：密语 / 邀请都在玩家点按钮时调现有函数
-- ⛔ HOLD 中（_hold.txt），游戏里实测通过、用户点头后再移出；本文件不加载时 QuestMatesUI.lua 的 Render 跳过这一段
local _, ns = ...; ns = _G.GearInsightForever or ns
local QM = ns.QM
if not QM or not QM._b then return end
local B = QM._b
local L, now = B.L, B.now
local GOLD, DIM, TXT = "|cffffd200", "|cff8a93a6", "|cffe6e0c8"
local CROW_H = 40
local CLASS_HEX = { DRUID = "FF7C0A", HUNTER = "AAD372", MAGE = "3FC7EB", PALADIN = "F48CBA", PRIEST = "FFFFFF", ROGUE = "FFF468",
    SHAMAN = "0070DD", WARLOCK = "8788EE", WARRIOR = "C79C6E" }
local function classHex(cls)
    local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    if c and c.GenerateHexColor then return c:GenerateHexColor():sub(3) end
    return (cls and CLASS_HEX[cls]) or "e6e0c8"
end
local function ago(t)
    local s = math.max(0, math.floor(now() - (t or 0)))
    if s < 60 then return s .. L(" 秒前", "s ago") end
    return math.floor(s / 60) .. L(" 分钟前", " min ago")
end
QM.ChanAgo = ago

-- 点名字：打开密语输入框（玩家自己打字发；客户端没有这个函数时退回现有的 QM.Whisper）
local function openTell(name, peer)
    local fn = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    if fn and pcall(fn, name) then return true end
    return QM.Whisper(name, false, peer)
end
QM.ChanOpenTell = openTell

local function chanRow(d, i)
    d.chanRows = rawget(d, "chanRows") or {}
    local r = d.chanRows[i]
    if r then return r end
    local W = ns.W
    r = CreateFrame("Button", nil, d.child)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
    r.acc = r:CreateTexture(nil, "BORDER"); r.acc:SetWidth(3); r.acc:SetPoint("TOPLEFT"); r.acc:SetPoint("BOTTOMLEFT")
    r.acc:SetColorTexture(0.43, 0.65, 0.97, 0.9)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.08)
    -- 名字：单独一个按钮，点了打开密语框
    r.nb = CreateFrame("Button", nil, r)
    r.nb:SetPoint("TOPLEFT", 8, -4); r.nb:SetSize(118, 16)
    r.nm = r.nb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.nm:SetAllPoints(); r.nm:SetJustifyH("LEFT"); r.nm:SetWordWrap(false)
    r.meta = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.meta:SetPoint("TOPLEFT", 130, -4); r.meta:SetPoint("RIGHT", -120, 0); r.meta:SetJustifyH("LEFT"); r.meta:SetWordWrap(false)
    r.msg = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.msg:SetPoint("TOPLEFT", 8, -22); r.msg:SetPoint("RIGHT", -120, 0); r.msg:SetJustifyH("LEFT"); r.msg:SetWordWrap(false)
    if r.msg.SetMaxLines then r.msg:SetMaxLines(1) end
    r.inv = (W and W.Button) and W.Button(r, nil, "primary") or ns.Button(r, "", 54, 22)
    r.inv:SetSize(54, 22); r.inv:SetPoint("RIGHT", -2, 0); r.inv:SetText(L("邀请", "Invite"))
    r.wh = (W and W.Button) and W.Button(r, nil) or ns.Button(r, "", 54, 22)
    r.wh:SetSize(54, 22); r.wh:SetPoint("RIGHT", -60, 0); r.wh:SetText(L("密语", "Whisper"))
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.nb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.inv:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.wh:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.chanRows[i] = r
    return r
end

local function questsText(qids, QC, sep)
    local t = {}
    for _, qid in ipairs(qids) do t[#t + 1] = QC.Title(qid) or ("#" .. qid) end
    return table.concat(t, sep or "、")
end

local function header(d)
    local h = rawget(d, "chanHdr")
    if h then return h end
    h = CreateFrame("Frame", nil, d.child)
    h:SetHeight(22)
    local bg = h:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.43, 0.65, 0.97, 0.14)
    local cb = CreateFrame("CheckButton", nil, h, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb.label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cb.label:SetPoint("RIGHT", h, "RIGHT", -6, 0); cb.label:SetText(L("扫描聊天频道", "Scan chat channels"))
    cb:SetPoint("RIGHT", cb.label, "LEFT", -1, 0)
    cb:SetScript("OnClick", function()
        local QC = QM.Chan
        if not QC then return end
        QC.Set(not QC.On())
        QM.Render()
    end)
    cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L("扫描聊天频道", "Scan chat channels"), 1, 0.82, 0)
        GameTooltip:AddLine(L("打开后读你已加入的所有频道（大脚世界频道 / 综合 / 交易 / 寻求组队 / 本地防务…）和附近说话、大喊：谁的消息里有你任务日志里的任务（任务链接，或完整的任务名），就列在这里，最新的在最上面。",
            "Reads every channel you have joined (world / General / Trade / LookingForGroup...) plus Say and Yell: anyone mentioning a quest from your log (quest link or full quest name) is listed here, newest first."), 1, 1, 1, true)
        GameTooltip:AddLine(L("只读不发：插件不会替你说任何话。关掉立刻停止读取并清空结果。每人只留最新一条，5 分钟没再提就消失。",
            "Read-only: nothing is ever sent for you. Turning it off stops reading and clears results. One line per player (latest), gone after 5 min."), 0.7, 0.7, 0.7, true)
        GameTooltip:AddLine(L("太短或太常见的任务名（中文不到 4 个字、英文单个单词）不按文字认，只认任务链接。", "Very short or generic quest names are matched by link only."), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    h.cb = cb
    h.t = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); h.t:SetPoint("LEFT", 8, 0); h.t:SetPoint("RIGHT", cb, "LEFT", -6, 0)
    h.t:SetJustifyH("LEFT"); h.t:SetWordWrap(false)
    d.chanHdr = h
    return h
end

local function hint(d)
    local h = rawget(d, "chanHint")
    if h then return h end
    h = CreateFrame("Frame", nil, d.child)
    h:SetHeight(22)
    h.t = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); h.t:SetPoint("LEFT", 8, 0); h.t:SetPoint("RIGHT", -8, 0)
    h.t:SetJustifyH("LEFT"); h.t:SetWordWrap(false)
    d.chanHint = h
    return h
end

-- QuestMatesUI.lua 的 Render 调：从 y 往下画这一段，返回新的 y
function QM.RenderChan(d, y, selQ)
    local QC = QM.Chan
    for _, r in ipairs(rawget(d, "chanRows") or {}) do r:Hide() end
    if not QC then
        if rawget(d, "chanHdr") then d.chanHdr:Hide() end
        if rawget(d, "chanHint") then d.chanHint:Hide() end
        return y
    end
    local on = QC.On()
    local rows, total = {}, 0
    if on then rows, total = QC.Rows(selQ and selQ.id or nil) end
    y = y + 6
    local h = header(d)
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("RIGHT", d.child, "RIGHT", 0, 0)
    if h.cb and h.cb.SetChecked then h.cb:SetChecked(on) end
    local scope = selQ and (GOLD .. (selQ.title or "") .. "|r") or L("全部任务", "all quests")
    h.t:SetText("|cff6ea6f7" .. L("频道消息 · 同任务", "Chat mentions - same quest") .. "|r  " .. DIM
        .. (on and (string.format(L("%d 人 · ", "%d - "), total) .. scope .. L(" · 最新在上", " - newest first")) or L("未开启", "off")) .. "|r")
    h:Show()
    y = y + 24
    QM._chanShown = rows   -- 测试 / 探针看
    for i, it in ipairs(rows) do
        local r = chanRow(d, i)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", d.child, "RIGHT", 0, 0); r:SetHeight(CROW_H)
        r.bg:SetColorTexture(0.43, 0.65, 0.97, (i % 2 == 0) and 0.03 or 0.06)
        local name = it.name or it.key
        local short = name:match("^([^%-]+)") or name
        local peer = { quests = {} }   -- 给 QM.FocusQuest：私聊话术里的任务 = 他提到的那个
        for _, qid in ipairs(it.qids) do peer.quests[qid] = true end
        r.nm:SetText("|cff" .. classHex(it.cls) .. short .. "|r" .. (it.clsName and (" " .. DIM .. it.clsName .. "|r") or ""))
        r.meta:SetText(DIM .. ago(it.t) .. "|r  |cff6ea6f7[" .. (it.chan or "?") .. "]|r  " .. GOLD .. questsText(it.qids, QC) .. "|r")
        r.msg:SetText(TXT .. (it.text or "") .. "|r")
        r.it = it
        local can, why = QM.CanInvite(name)
        r.inv:SetEnabled(can)
        r.inv:SetScript("OnClick", function() QM.Invite(name) end)
        r.inv:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(can and L("邀请组队", "Invite to group") or why, 1, 0.82, 0); GameTooltip:Show()
        end)
        r.wh:SetEnabled(true)
        r.wh:SetScript("OnClick", function() QM.Whisper(name, false, peer) end)
        r.wh:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L("私聊问他组不组", "Whisper to group up"), 1, 0.82, 0)
            GameTooltip:AddLine(QM.WhisperText(QM.FocusQuest(peer), false), 0.7, 0.85, 1, true); GameTooltip:Show()
        end)
        r.nb:SetScript("OnClick", function() openTell(name, peer) end)
        r.nb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L("点名字：打开对他的密语输入框（自己打字）", "Click: open a whisper to them (you type)"), 1, 0.82, 0); GameTooltip:Show()
        end)
        r:SetScript("OnClick", function(_, btn) if btn == "RightButton" then QM.Whisper(name, false, peer) end end)
        r:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("|cff" .. classHex(it.cls) .. name .. "|r" .. (it.clsName and ("  " .. it.clsName) or ""))
            GameTooltip:AddLine(string.format(L("%s · [%s]", "%s - [%s]"), ago(it.t), it.chan or "?"), 0.43, 0.65, 0.97)
            GameTooltip:AddLine(L("提到的任务：", "Quests mentioned: ") .. questsText(it.qids, QC), 1, 0.82, 0, true)
            GameTooltip:AddLine(it.text or "", 1, 1, 1, true)
            if (it.n or 1) > 1 then
                GameTooltip:AddLine(string.format(L("5 分钟内他说了 %d 条相关的，只显示最新一条", "%d related messages in 5 min; showing the latest"), it.n), 0.7, 0.7, 0.7, true)
            end
            QM.TipLastInvite(name)
            GameTooltip:AddLine(L("频道里读到的，没装插件 → 看不到他的进度 · 点名字打开密语框 · 右键 / 「密语」发组队私聊",
                "Read from chat (no addon, no progress) - click name to open a whisper - right-click / Whisper sends the group-up whisper"), 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        r:Show()
        y = y + CROW_H + 2
    end
    local hh = hint(d)
    if #rows == 0 then
        hh:ClearAllPoints(); hh:SetPoint("TOPLEFT", 0, -y); hh:SetPoint("RIGHT", d.child, "RIGHT", 0, 0)
        hh.t:SetText(DIM .. (on and (selQ and L("5 分钟内频道里还没人提到这个任务（任务链接或完整任务名）", "Nobody mentioned this quest in chat in the last 5 min")
                or L("5 分钟内频道里还没人提到你的任务（任务链接或完整任务名）", "Nobody mentioned your quests in chat in the last 5 min"))
            or L("勾右边「扫描聊天频道」：大脚世界频道 / 综合 / 交易 / 寻求组队 / 附近说话里提到你任务的人会列在这里", "Tick \"Scan chat channels\" to list players mentioning your quests in chat")) .. "|r")
        hh:Show()
        y = y + 24
    else
        hh:Hide()
        if total > #rows then
            hh:ClearAllPoints(); hh:SetPoint("TOPLEFT", 0, -y); hh:SetPoint("RIGHT", d.child, "RIGHT", 0, 0)
            hh.t:SetText(DIM .. string.format(L("另有 %d 人没列出（只显示最新 %d 人）", "%d more not shown (latest %d only)"), total - #rows, #rows) .. "|r")
            hh:Show()
            y = y + 24
        end
    end
    return y
end
