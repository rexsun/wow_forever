-- 无限 · 团长指挥 · 团长口令（12-12 第 2 批，HOLD）—— 团长 / 助理的迷你指挥条 + 口令收发
--   指挥条：一排小按钮，只有团长 / 助理、在团队里、引擎开着（在团本副本里 / 开着指挥页）才显示；可拖动（12-14 起 Shift 拖 / 左端把手拖，可锁定），位置按角色存档（raidCmd.barPosC）。
--     通用口令：集合 / 分散 / 开爆发 / 停手 / 喝药；后面跟当前首领的专属口令（来自副本模块 fight.calls，如悲伤之井「坦克去消层 / 全体不消层 / 点人去消层」）。
--   点一下 → 插件通道发一条 C 消息（GIFRC1：C \t 首领 key 或 - \t 口令 key \t 被点的人）→ 装了的人按受众出大字；自己这边也出。
--     接收：只认团长 / 助理发来的（引擎主文件先挡一道）；设置「接收团长口令」关 = 不显示；同一个人 1 秒内只收一条。
--     发送节流：任意两条间隔 ≥ 1.5 秒，同一条口令 ≥ 5 秒。
--   ⛔ 口令默认只走插件通道、不往任何聊天频道发。设置「口令同时发团队警告」开了（默认关）才另发一条团队警告 / 团队频道，
--      文案不带插件名（ns.ChatL）；演练时永远不发聊天。
--   12-12 第 3 批：指挥条最右边多两个按钮 ——「指挥模式：开 / 关」（开了才有自动标记，见 RaidCmdCoord.lua）、「复盘」（有上一场的机制复盘时才出）。
-- ⛔ 普通按钮（不是安全按钮），战斗中可以建可以点；不建逐帧刷新
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local C = function(a, b) return (ns.ChatL or ns.L)(a, b) end
local RC = ns.RaidCmd
if type(RC) ~= "table" then return end
local R = ns.Raid
local API, A, M = R.API, R.ASG, R.CMD
local S = ns.RaidScan
local K = {}
RC.Call = K
K.GAP, K.SAME, K.RECVGAP = 1.5, 5, 1

-- 通用口令：k, 按钮上的字, 受众, 大字文案
K.GEN = {
    { k = "gather", zh = "集合", en = "Stack", who = "all", t = { "集合！靠拢到标记 / 团长脚下", "Stack up on the mark / leader!" } },
    { k = "spread", zh = "分散", en = "Spread", who = "all", t = { "分散！互相拉开距离", "Spread out!" } },
    { k = "burst", zh = "开爆发", en = "Burn", who = "all", t = { "开爆发！技能和饰品全交", "Burn now! Use cooldowns and trinkets" } },
    { k = "stop", zh = "停手", en = "Stop", who = "all", t = { "停手！停止输出", "Stop DPS!" } },
    { k = "pot", zh = "喝药", en = "Potion", who = "all", t = { "喝药！", "Use your potion!" } },
}
local function clock() return (GetTime and GetTime()) or API.now() end
local function inRaidInst() return GetInstanceInfo and select(2, GetInstanceInfo()) == "raid" or false end
-- 现在用哪个首领的专属口令：正在打 / 演练的那个；没在打 = 人在已适配的团本里（或城里开指挥页预览）才取页面选着的那个
function K.BossKey()
    local st = RC.Fight and RC.Fight.st
    if st then return st.key end
    local key = M.DB().boss
    local x, here = key and RC.IndexOf(key), RC.HereRaid()
    if x and (here and here.key == x.key or (not here and not inRaidInst())) then return key end
end
function K.Find(bossKey, k)
    for _, c in ipairs(K.GEN) do if c.k == k then return c end end
    local B = bossKey and bossKey ~= "-" and RC.IndexOf(bossKey) and RC.Boss(bossKey)
    for _, c in ipairs(B and B.fight and B.fight.calls or {}) do if c.k == k then return c, B end end
end
function K.List()
    local out = {}
    for _, c in ipairs(K.GEN) do out[#out + 1] = c end
    local key = K.BossKey()
    local B = key and RC.Boss(key)
    for _, c in ipairs(B and B.fight and B.fight.calls or {}) do out[#out + 1] = c end
    return out, key
end

-- 显示一条口令（发的人自己和收的人都走这里）：按受众过滤；pick 口令只给被点的人（团长自己看到「已点 XX」）
function K.Show(c, bossKey, arg, from, mine)
    local F = RC.Fight
    local me = arg and arg ~= "" and S.Key(arg) == S.Key(API.me())
    local text
    if c.pick and not me then
        if not mine then return false end
        text = string.format(L("已点 %s：%s", "Called %s: %s"), R.Short(arg or "?"), L(c.zh, c.en))
    elseif not F.ForMe(c.who, { me = me }, bossKey ~= "-" and bossKey or nil) and not mine then
        return false
    else
        text = L(c.t[1], c.t[2])
    end
    K.last = { k = c.k, from = from, text = text }
    return F.Show(L("团长：", "Leader: ") .. text, true, true)
end
function K.Send(k, arg)
    if not API.inRaid() then return false, "noraid" end
    if not A.CanAssist() then return false, "notlead" end
    local list, key = K.List()
    local c
    for _, x in ipairs(list) do if x.k == k then c = x end end
    if not c then return false, "nothing" end
    if c.pick and not (type(arg) == "string" and arg ~= "") then return false, "nothing" end
    local t = clock()
    K.sent = K.sent or {}
    if t - (K.sentAt or -99) < K.GAP or t - (K.sent[k] or -99) < K.SAME then return false, "cd" end
    K.sentAt, K.sent[k] = t, t
    local gen = false
    for _, x in ipairs(K.GEN) do if x == c then gen = true end end
    local bk = gen and "-" or key
    RC.Send("C\t" .. bk .. "\t" .. k .. "\t" .. (c.pick and arg or ""))
    K.Show(c, bk, arg, API.me(), true)
    local st = RC.Fight and RC.Fight.st
    if M.DB().rw and not (st and st.drill) and SendChatMessage then     -- 默认关；不带插件名
        local msg = C(c.t[1], c.t[2])
        if c.pick then msg = R.Short(arg) .. C("：", ": ") .. C(c.zh, c.en) end
        local ok, lead = pcall(UnitIsGroupLeader, "player")
        local ok2, asst = pcall(UnitIsGroupAssistant or error, "player")
        pcall(SendChatMessage, msg, ((ok and lead) or (ok2 and asst)) and "RAID_WARNING" or "RAID")
    end
    return true
end
-- 收到 C 消息（引擎主文件已经确认是团长 / 助理发的）
function K.OnMsg(f, sender)
    if not M.DB().call then return end
    if S.Key(R.Short(sender)) == S.Key(API.me()) then return end     -- 自己发的已经显示过
    local t = clock()
    K.recv = K.recv or {}
    local who = S.Key(R.Short(sender))
    if t - (K.recv[who] or -99) < K.RECVGAP then return end
    K.recv[who] = t
    local c = K.Find(f[2], f[3])
    if c then K.Show(c, f[2], f[4], R.Short(sender), false) end
end

-- ---------- 指挥条 ----------
local bar
function K.Want()
    if not (M.DB().strip and RC.live and API.inRaid() and A.CanAssist()) then return false end
    -- 在未适配指挥模块的团本（如黑龙 / MC 等）里不弹指挥条，避免错带其他团本口令遮挡屏幕
    if inRaidInst() and not RC.HereRaid() and not (RC.Fight and RC.Fight.st) then return false end
    return true
end
-- 12-14 用户「可以移动」：按住 Shift 拖整条（按钮上也行），或拖最左边的小把手；设置「锁定指挥条位置」开了就拖不动
--   位置按角色存（M.BarPos / M.SetBarPos，见 RaidCmdStub.lua）；默认位置在屏幕上方报错黄字那一行（UIErrorsFrame，BUFF 检查「补 BUFF」也走它）的上面，
--   旧默认 TOP -120 正好压在黄字上（12-14 截图字压按钮看不清）。没存过位置时如果还是和黄字叠着 → 挪到黄字下面。
--   普通框体（不是安全框体）战斗中也能拖；万一被别的插件改成受保护的，战斗中拖只给一句提示。
K.DEFY = -92
local moving, movedAt = false, -99     -- 拖动状态放本地变量（别挂在框体字段上）
local function busy(self)
    if M.DB().lock then return true end
    if InCombatLockdown and InCombatLockdown() and self.IsProtected and self:IsProtected() then
        if ns.Print then ns.Print(L("战斗中不能移动指挥条，脱战后再拖", "Can't move the call strip in combat")) end
        return true
    end
end
local function dragStart(force)
    if not bar or (not force and not (IsShiftKeyDown and IsShiftKeyDown())) or busy(bar) then return end
    moving = true
    bar:StartMoving()
end
local function dragStop()
    if not (bar and moving) then return end
    moving = false
    bar:StopMovingOrSizing()
    movedAt = clock()
    local a, _, r, x, y = bar:GetPoint(1)
    if a then M.SetBarPos({ a, r, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }) end
end
K.DragStart, K.DragStop = dragStart, dragStop
-- 两个框上下有没有叠
local function overlap(a, b)
    local at, ab, bt, bb = a:GetTop(), a:GetBottom(), b:GetTop(), b:GetBottom()
    if not (at and ab and bt and bb) then return false end
    return ab < bt and at > bb
end
function K.Place()
    if not bar then return end
    bar:ClearAllPoints()
    local pos = M.BarPos()
    if pos then bar:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0) return end
    bar:SetPoint("TOP", UIParent, "TOP", 0, K.DEFY)
    local E = UIErrorsFrame
    if E and E.IsShown and E:IsShown() and E.GetBottom and overlap(bar, E) then
        bar:ClearAllPoints(); bar:SetPoint("TOP", E, "BOTTOM", 0, -4)
    end
end
local function click(c, anchor)
    if (IsShiftKeyDown and IsShiftKeyDown()) or clock() - movedAt < 0.3 then return end   -- Shift = 拖动，不发口令
    if not c.pick then K.Send(c.k) return end
    local items = {}
    for _, m in ipairs(S.Units()) do
        items[#items + 1] = { text = "|cff" .. S.Color(m.cls) .. R.Short(m.full) .. "|r", fn = function() K.Send(c.k, m.full) end }
    end
    if ns.PopMenu then ns.PopMenu(anchor, L(c.zh, c.en), items) end
end
-- 按钮也能 Shift 拖整条
local function dragBtn(bt)
    if bt.giDrag then return end
    bt.giDrag = true
    bt:RegisterForDrag("LeftButton")
    bt:SetScript("OnDragStart", function() dragStart(false) end)
    bt:SetScript("OnDragStop", dragStop)
end
function K.Update()
    if not K.Want() then
        if bar then bar:Hide() end
        return
    end
    if not bar then
        if not (CreateFrame and UIParent) then return end
        local b = CreateFrame("Frame", "GIFRaidCmdBar", UIParent)
        b:SetSize(300, 28)
        b:SetFrameStrata("MEDIUM")
        local bdr = b:CreateTexture(nil, "BACKGROUND", nil, -2); bdr:SetAllPoints()
        if bdr.SetColorTexture then bdr:SetColorTexture(0.85, 0.68, 0.25, 0.48) end
        b.bg = b:CreateTexture(nil, "BACKGROUND", nil, -1)
        b.bg:SetPoint("TOPLEFT", 1, -1); b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        if b.bg.SetColorTexture then b.bg:SetColorTexture(0.05, 0.05, 0.08, 0.90) end
        b:SetMovable(true); b:EnableMouse(true); b:SetClampedToScreen(true)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", function() dragStart(false) end)
        b:SetScript("OnDragStop", dragStop)
        -- 左边小把手：不用按 Shift 直接拖；锁定时变暗
        local h = CreateFrame("Frame", nil, b)
        h:SetSize(10, 20); h:SetPoint("LEFT", 4, 0); h:EnableMouse(true); h:RegisterForDrag("LeftButton")
        h.t = h:CreateTexture(nil, "ARTWORK"); h.t:SetPoint("TOPLEFT", 2, -2); h.t:SetPoint("BOTTOMLEFT", 2, 2); h.t:SetWidth(3)
        if h.t.SetColorTexture then h.t:SetColorTexture(0.85, 0.68, 0.25, 0.72) end
        local h2 = h:CreateTexture(nil, "ARTWORK"); h2:SetPoint("TOPLEFT", 7, -2); h2:SetPoint("BOTTOMLEFT", 7, 2); h2:SetWidth(1)
        if h2.SetColorTexture then h2:SetColorTexture(0.85, 0.68, 0.25, 0.35) end
        h:SetScript("OnDragStart", function() dragStart(true) end)
        h:SetScript("OnDragStop", dragStop)
        h:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:SetText(M.DB().lock and L("指挥条已锁定（设置 → 团本 里解锁）", "Strip locked (unlock in Settings > Raid)")
                or L("拖这里移动指挥条；按住 Shift 拖条上任意位置也行", "Drag here to move; or Shift-drag anywhere on the strip"))
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        b.grip = h
        b.sep = b:CreateTexture(nil, "ARTWORK")
        b.sep:SetSize(1, 16)
        if b.sep.SetColorTexture then b.sep:SetColorTexture(0.85, 0.68, 0.25, 0.35) end
        b.btn = {}
        bar = b
        K.bar = b
        K.Place()
    end
    if bar.grip and bar.grip.t and bar.grip.t.SetAlpha then bar.grip.t:SetAlpha(M.DB().lock and 0.3 or 1) end
    local list = K.List()
    local x = 16       -- 左边留拖动把手
    for i, c in ipairs(list) do
        local bt = bar.btn[i]
        if not bt then
            bt = ns.Button(bar, "", 60, 20)
            dragBtn(bt)
            bar.btn[i] = bt
        end
        local text = L(c.zh, c.en)
        local w = math.max(44, #text * 5 + 16)
        bt:SetSize(w, 20)
        bt:ClearAllPoints(); bt:SetPoint("LEFT", x, 0)
        bt:SetText(text .. (c.pick and " ▼" or ""))
        bt:SetScript("OnClick", function(self) click(c, self) end)
        bt:Show()
        x = x + w + 3
    end
    for i = #list + 1, #bar.btn do bar.btn[i]:Hide() end
    local Co = RC.Coord
    if Co then
        if bar.sep then bar.sep:ClearAllPoints(); bar.sep:SetPoint("LEFT", x + 2, 0); bar.sep:Show() end
        x = x + 4
        local function extra(k, text, fn)
            K.ext = K.ext or {}
            local bt = K.ext[k]
            if not bt then bt = ns.Button(bar, "", 60, 20); dragBtn(bt); K.ext[k] = bt end
            if not text then bt:Hide() return end
            local w = math.max(44, #text * 5 + 16)
            bt:SetSize(w, 20)
            bt:ClearAllPoints(); bt:SetPoint("LEFT", x + 4, 0)
            bt:SetText(text)
            bt:SetScript("OnClick", function() if (IsShiftKeyDown and IsShiftKeyDown()) or clock() - movedAt < 0.3 then return end fn() end)
            bt:Show()
            x = x + w + 6
        end
        local on = Co.Mode()
        extra("mode", L("指挥模式：", "Command: ") .. (on and ("|cff60d060" .. L("开", "on") .. "|r") or L("关", "off")), function() Co.SetMode(not Co.Mode()) end)
        extra("recap", Co.last and L("复盘", "Recap") or nil, function() Co.ShowRecap() end)
    elseif bar.sep then
        bar.sep:Hide()
    end
    if not rawget(bar, "closeBtn") then
        local cb = ns.Button(bar, "|cffff7777X|r", 20, 20)
        cb:SetScript("OnClick", function()
            M.DB().strip = false
            K.Update()
            if ns.Print then ns.Print(L("团长指挥条：已关闭（/gi set 指挥条 可重新打开）", "Leader call strip: closed (/gi set strip to re-enable)")) end
        end)
        cb:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
            GameTooltip:SetText(L("关闭团长指挥条（/gi set 指挥条 可重新打开）", "Close leader call strip (/gi set strip to re-enable)"))
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        bar.closeBtn = cb
    end
    bar.closeBtn:ClearAllPoints(); bar.closeBtn:SetPoint("LEFT", x + 4, 0); bar.closeBtn:Show()
    x = x + 28
    bar:SetWidth(x + 2)
    K.n = #list
    if not bar:IsShown() then bar:Show() end
end
function K.IsShown() return bar and bar:IsShown() and true or false end
function K.Zone() K.Update() end
function K.OnEvent(e)
    if e == "GROUP_ROSTER_UPDATE" or e == "ENCOUNTER_START" or e == "ENCOUNTER_END" then K.Update() end
end
function K.Shutdown()
    if bar then dragStop(); bar:Hide() end
    K.recv, K.sent, K.sentAt, K.last = nil, nil, nil, nil
end
