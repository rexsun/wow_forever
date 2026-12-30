-- 无限 · 团长指挥 · 页面（12-11，HOLD）—— 逻辑在 RaidCmd.lua
--   区域 650 × 432（团本页签「指挥」段给 host），第一次点开才建：
--     顶：[首领：深穴 · XX ▼] [战术卡] [我的任务] [就位检查]
--     战术卡：一句话 → 打法 → 关键技能（谁要管 + 怎么处理；标「攻略口径」的 = 日志看不出、照攻略说的）→ 专属岗位；滚轮翻
--     我的任务：按我在任务分配里的岗位出 2~3 条（团长同步过来的优先，没有就用我自己排的）+ 要带的药水和我背包里有几瓶
--     就位检查：一行一个人 —— 装没装 / 收没收到这一份分配 / 指定药水各人自己报的数量 / 岗位；滚轮翻
--     底：[同步分配给团队]（团长 / 助理）[刷新] + 设置里开了才有的 [密语没装的人] [发到团队频道]
--         右边（12-12 第 2 批）：[演练] [2×] [全团演练]（团长 / 助理、在团队里才有）—— 不进战斗把这个首领的时间轴跑一遍
--   12-12「点击加载，关页关闭」：这一页开着 = 占着引擎（RC.Hold page）；页面隐藏（切走 / 关主窗）后 RC.PAGEGAP 秒没再打开 → 引擎关掉
--   任务卡小窗：收到团长同步的分配时弹（也用来显示进本入口提示），45 秒后自己收起，点一下关
--   ⛔ 不建逐帧刷新；这里不显示任何打分 / 排名 / 装等 / 伤害
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local RC = ns.RaidCmd
if type(RC) ~= "table" then return end
local R = ns.Raid
local API, A, M = R.API, R.ASG, R.CMD
local S = ns.RaidScan
local U = {}
RC.UI = U
U.view = "card"
U.off = 0
U.roff = 0

local page, card, tipFr
local ROWS, RH = 14, 22
local GUIDE = function() return " |cffb0a070" .. L("（攻略口径）", "(guide)") .. "|r" end

local function fs(parent, x, y, w, tmpl)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(false) end
    return s
end
local function btn(parent, w, text, x, y)
    local b = ns.Button(parent, text, w, 22)
    b:SetPoint("TOPLEFT", x, y)
    return b
end
local function say(msg) U.msg = msg; U.Refresh() end
local WHY = {
    noraid = { "要在团队里才能用", "Raid only" }, notlead = { "要团长或助理才能发", "Leader / assistant only" },
    noasg = { "这个首领还没有分配：先去「任务分配」里排", "No assignment for this boss yet (see Assign)" },
    busy = { "正在发，稍等", "Busy" }, off = { "设置里没开这个按钮", "Disabled in settings" },
    nothing = { "没有需要发的人（都装了，或没有任务）", "Nobody to send to" },
    combat = { "战斗中不能演练", "Not in combat" }, fight = { "正在打首领", "A boss fight is running" },
    nodata = { "这个首领还没有时间轴", "No timeline for this boss yet" },
}
local function why(k, left)
    if k == "cd" then return string.format(L("刚发过，%d 秒后再发", "Wait %d s"), math.ceil(tonumber(left) or 0)) end
    local w = WHY[k]
    return w and L(w[1], w[2]) or tostring(k)
end

-- ---------- 文字（不依赖界面，测试直接调）----------
local WHO = { tank = { "坦克", "Tanks" }, heal = { "治疗", "Healers" }, dps = { "输出", "DPS" }, all = { "全员", "Everyone" },
    melee = { "近战", "Melee" }, ranged = { "远程", "Ranged" }, lead = { "团长", "Leader" } }
function U.CardLines(key)
    local B, def = RC.Boss(key)
    local out = {}
    if not B then
        out[1] = "|cff999999" .. L("这个首领的数据还没有。", "No data for this boss yet.") .. "|r"
        return out
    end
    out[#out + 1] = "|cffffd200" .. L(def.zh, def.en) .. " · " .. L(B.zh, B.en) .. "|r"
        .. (B.tanks and ("  |cff999999" .. string.format(L("%d 坦", "%d tank(s)"), B.tanks) .. "|r") or "")
    out[#out + 1] = L(B.sum[1], B.sum[2])
    out[#out + 1] = " "
    out[#out + 1] = "|cff80c0ff" .. L("打法", "Plan") .. "|r"
    for i, p in ipairs(B.plan or {}) do out[#out + 1] = i .. ". " .. L(p[1], p[2]) .. (p[3] == "guide" and GUIDE() or "") end
    out[#out + 1] = " "
    out[#out + 1] = "|cff80c0ff" .. L("关键技能", "Key abilities") .. "|r"
    for _, m in ipairs(B.mech or {}) do
        local w = WHO[m.who or ""]
        out[#out + 1] = "|cffff9a40" .. RC.SpellName(m) .. "|r" .. (w and (" |cff999999[" .. L(w[1], w[2]) .. "]|r") or "")
            .. L("：", ": ") .. L(m.t[1], m.t[2]) .. (m.t[3] == "guide" and GUIDE() or "")
    end
    if B.posts and #B.posts > 0 then
        out[#out + 1] = " "
        out[#out + 1] = "|cff80c0ff" .. L("专属岗位（在「任务分配」里排人）", "Posts (set in Assign)") .. "|r"
        local a, asrc = RC.Asg(key)
        -- 12-15 按当前团核对（用户截图：岗位里排着上一场的人，「和当前的团队不符合」）：不在团的灰掉写「不在团」，
        --   上一场 / 别的团留下的 → 提示按当前团重排（下面有按钮），要人的岗位没人 → 「没排人」+ 团里能上的人
        local rc, fit, pool = A.DB().rc, U.Fit(key, a)
        if rc and API.inGroup() then pool = A.Pool() end
        if pool and pool.src ~= "group" then pool = nil end
        if fit and fit.stale and asrc ~= "sync" then
            out[#out + 1] = "|cffff9a40" .. string.format(L("这是上次的分配：排了的 %d 人里 %d 人不在团。点下面「按当前团重新分配」（上一版留在存档里）",
                "Old assignment: %d of the %d assigned players are not in the raid. Click \"Re-assign for this raid\" below (the old one stays saved)"), fit.nmiss, fit.named) .. "|r"
        end
        local sep = L("、", ", ")
        for _, P in ipairs(B.posts) do
            local s = "· " .. L(P.zh, P.en)
            local need, row, here = (tonumber(P.n) or 0) > 0 and P.auto ~= "tanks", nil, 0
            for _, r in ipairs(a and a.rows or {}) do
                if r.k == "post" and r.pk == P.k then
                    row = r
                    if r.v ~= nil then s = s .. " |cffffffff" .. A.NumText(r, a) .. "|r" end
                    local names = {}
                    for _, n in ipairs(type(r.who) == "table" and r.who or {}) do
                        if fit and fit.miss[n] then names[#names + 1] = "|cff808080" .. n .. L("（不在团）", " (not in raid)") .. "|r"
                        else names[#names + 1] = n; here = here + 1 end
                    end
                    if #names > 0 then s = s .. L("：", ": ") .. table.concat(names, P.ord and " → " or sep) end
                end
            end
            if rc and need and here == 0 then
                s = s .. (row and #(type(row.who) == "table" and row.who or {}) > 0 and "  " or L("：", ": ")) .. "|cffff9a40" .. L("没排人", "nobody assigned") .. "|r"
                local c = pool and A.PostSuggest(row or { k = "post", pk = P.k }, a or { boss = key, rows = {} }, pool)
                if c then
                    s = s .. "|cff999999" .. (#c > 0 and (L("，团里能上：", "; in the raid: ") .. table.concat(c, sep)) or L("，团里没有合适的人", "; nobody suitable in the raid")) .. "|r"
                end
            end
            out[#out + 1] = s
        end
    end
    return out
end
-- 12-15 这个首领用的那份分配和当前团对不对得上（设置关了 / 不在团里 → nil）
function U.Fit(key, a)
    if not (A.DB().rc and API.inGroup()) then return nil end
    a = a or RC.Asg(key)
    return a and A.Fit(a, A.Pool()) or nil
end
-- 按当前团重新分配（自己任务分配页里存的那份；团长同步来的不动）：新排一份放最前面，上一版留在存档里
function U.Reauto(key)
    key = key or RC.CurBoss()
    local pool = A.Pool()
    if not key or #pool.ppl == 0 then return false end
    A.cur = A.Auto(key, pool)
    return true
end
function U.MyLines(key)
    local out = {}
    local B, def = RC.Boss(key)
    local a, src = RC.Asg(key)
    if not B then out[1] = "|cff999999" .. L("这个首领的数据还没有。", "No data for this boss yet.") .. "|r"; return out end
    out[#out + 1] = "|cffffd200" .. L(B.zh, B.en) .. L(" · 我的任务", " - my tasks") .. "|r"
    if not a then
        out[#out + 1] = "|cff999999" .. L("还没有分配：等团长同步，或自己在「任务分配」里点「按名单自动分配」。下面先按输出位给。", "No assignment yet: wait for the leader's sync or use Auto-assign. Showing the DPS default.") .. "|r"
        a = { boss = key, rows = {} }
    elseif src == "sync" then
        out[#out + 1] = "|cff60d060" .. string.format(L("团长同步的分配（来自 %s）", "Synced by %s"), tostring(a.from or "?")) .. "|r"
    else
        out[#out + 1] = "|cff999999" .. L("用的是我自己「任务分配」里排的（团长还没同步）", "Using my own assignment (nothing synced yet)") .. "|r"
        local fit = U.Fit(key, a)
        if fit and fit.stale then
            out[#out + 1] = "|cffff9a40" .. string.format(L("这是上次的分配（%d 人不在团），点下面「按当前团重新分配」", "Old assignment (%d not in the raid): click \"Re-assign for this raid\" below"), fit.nmiss) .. "|r"
        end
    end
    out[#out + 1] = " "
    local tasks, pots = RC.TasksFor(API.me(), a, false)
    for i, t in ipairs(tasks) do out[#out + 1] = "|cffffffff" .. i .. ". " .. t .. "|r" end
    if pots then
        out[#out + 1] = " "
        out[#out + 1] = "|cffff9a40" .. pots .. "|r"
    end
    local have = {}
    for _, p in ipairs(def.pots or {}) do have[#have + 1] = L(p.zh, p.en) .. " " .. RC.PotCount(def, p.k) end
    if #have > 0 then out[#out + 1] = "|cff999999" .. L("我背包里：", "In my bags: ") .. table.concat(have, L("　", "  ")) .. "|r" end
    return out
end

-- ---------- 任务卡小窗 ----------
function U.Card(title, lines, act, permOff)      -- act = { 按钮上的字, 点了干什么 }（机制复盘「发到团队频道」）；permOff = { 永久关闭字, 回调 }
    if not (CreateFrame and UIParent) then return end
    if not card then
        local c = CreateFrame("Frame", "GIFRaidCmdCard", UIParent)
        c:SetSize(384, 154); c:SetPoint("TOP", 0, -170)
        c:SetFrameStrata("DIALOG")
        local bdr = c:CreateTexture(nil, "BACKGROUND", nil, -3); bdr:SetAllPoints()
        if bdr.SetColorTexture then bdr:SetColorTexture(0.85, 0.68, 0.25, 0.50) end
        c.bg = c:CreateTexture(nil, "BACKGROUND", nil, -2)
        c.bg:SetPoint("TOPLEFT", 1, -1); c.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        if c.bg.SetColorTexture then c.bg:SetColorTexture(0.04, 0.04, 0.07, 0.94) end
        local hdr = c:CreateTexture(nil, "BACKGROUND", nil, -1)
        hdr:SetPoint("TOPLEFT", 1, -1); hdr:SetPoint("TOPRIGHT", -1, -1); hdr:SetHeight(26)
        if hdr.SetColorTexture then hdr:SetColorTexture(0.10, 0.09, 0.15, 0.94) end
        local acc = c:CreateTexture(nil, "ARTWORK"); acc:SetPoint("TOPLEFT", 1, -1); acc:SetSize(3, 26)
        if acc.SetColorTexture then acc:SetColorTexture(0.85, 0.68, 0.25, 0.95) end
        local hln = c:CreateTexture(nil, "ARTWORK"); hln:SetPoint("TOPLEFT", 6, -27); hln:SetPoint("TOPRIGHT", -6, -27); hln:SetHeight(1)
        if hln.SetColorTexture then hln:SetColorTexture(0.85, 0.68, 0.25, 0.40) end
        c.title = fs(c, 12, -7, 330, "GameFontNormal")
        c.body = fs(c, 12, -35, 360, "GameFontHighlight")
        if c.body.SetWordWrap then c.body:SetWordWrap(true) end
        if c.body.SetSpacing then c.body:SetSpacing(3) end
        c.x = R.TextButton(c, "|cffff7777" .. L("关", "x") .. "|r", 28, 20)
        c.x:SetPoint("TOPRIGHT", -4, -4)
        c.x:SetScript("OnClick", function() c:Hide() end)
        c:EnableMouse(true)
        c:SetScript("OnMouseUp", function() c:Hide() end)
        card = c
    end
    card.title:SetText("|cffffd200" .. tostring(title) .. "|r")
    card.body:SetText(table.concat(lines, "\n"))
    local h = card.body.GetStringHeight and tonumber(card.body:GetStringHeight()) or 0
    card:SetHeight(math.max(96, 48 + (h > 0 and h or #lines * 18)) + ((act or permOff) and 28 or 0))
    if act and not U.cardBtn then
        U.cardBtn = ns.Button(card, "", 130, 20)
        U.cardBtn:SetPoint("BOTTOMRIGHT", -8, 6)
    end
    if U.cardBtn then
        U.cardBtn:SetShown(act ~= nil)
        if act then
            U.cardBtn:SetText(act[1])
            U.cardBtn:SetScript("OnClick", function() pcall(act[2]) end)
        end
    end
    if permOff and not U.cardPerm then
        U.cardPerm = R.TextButton(card, "", 82, 20)
        U.cardPerm:SetPoint("BOTTOMLEFT", 8, 6)
    end
    if U.cardPerm then
        U.cardPerm:SetShown(permOff ~= nil)
        if permOff then
            U.cardPerm:SetText(permOff[1])
            U.cardPerm:SetScript("OnClick", function() pcall(permOff[2]) end)
        end
    end
    U.cardAct = act
    U.cardPermAct = permOff
    card:Show()
    U.cardSeq = (U.cardSeq or 0) + 1
    local seq = U.cardSeq
    if C_Timer and C_Timer.After then C_Timer.After(45, function() if U.cardSeq == seq and card then card:Hide() end end) end
    U.cardTitle, U.cardLines = title, lines
end
function U.HideCard()
    U.cardSeq = (U.cardSeq or 0) + 1
    if card then card:Hide() end
    U.cardTitle, U.cardLines, U.cardAct, U.cardPermAct = nil, nil, nil, nil
end
function U.CardShown() return card and card:IsShown() and true or false end
function U.TaskCard(a, tasks, pots)
    local lines = {}
    for i, t in ipairs(tasks) do lines[i] = i .. ". " .. t end
    if pots then lines[#lines + 1] = "|cffff9a40" .. pots .. "|r" end
    lines[#lines + 1] = "|cff999999" .. string.format(L("%s 同步的分配 · 团本页签 →「指挥」看全部", "Synced by %s - Raids tab > Command for details"), tostring(a.from or "?")) .. "|r"
    U.Card(A.BossName(a.boss) .. L(" · 我的任务", " - my tasks"), lines)
end

-- ---------- 首领开荒经验卡（打该首领时自动弹出；可拖动 / 折叠，战斗中不自动消失，打完自动收起）----------
local function layoutTip(c)
    if not c then return end
    local fold = c._fold and true or false
    c.body:SetShown(not fold)
    c.foot:SetShown(not fold)
    c.fb:SetText("|cff999999" .. (fold and L("展", "+") or L("收", "-")) .. "|r")
    if fold then c:SetHeight(28); return end
    local h = c.body.GetStringHeight and tonumber(c.body:GetStringHeight()) or 0
    local bh = h > 0 and h or (c._nlines or 6) * 26
    c.foot:ClearAllPoints(); c.foot:SetPoint("TOPLEFT", 10, -32 - bh - 6)
    c:SetHeight(math.max(96, 32 + bh + 24))
end
function U.TipCard(b, preview)
    if type(b) ~= "table" or type(b.tips) ~= "table" or #b.tips == 0 then return false end
    local lines = {}
    for _, x in ipairs(b.tips) do lines[#lines + 1] = L(x[1], x[2]) end
    U.tipKey, U.tipPreview, U.tipLines = b.key, preview and true or false, lines
    if not (CreateFrame and UIParent) then return true end
    if not tipFr then
        local c = CreateFrame("Frame", "GIFRaidBossTip", UIParent)
        c:SetSize(376, 180)
        local pos = M.DB().tipPos
        if type(pos) == "table" and pos[1] then c:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
        else c:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -240, -140) end
        c:SetFrameStrata("HIGH")
        c:SetMovable(true); c:EnableMouse(true); c:SetClampedToScreen(true)
        c:RegisterForDrag("LeftButton")
        c:SetScript("OnDragStart", function(self) self:StartMoving() end)
        c:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local a, _, rp, x, y = self:GetPoint(1)
            if a then M.DB().tipPos = { a, rp, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
        end)
        local bdr = c:CreateTexture(nil, "BACKGROUND", nil, -3); bdr:SetAllPoints()
        if bdr.SetColorTexture then bdr:SetColorTexture(0.85, 0.68, 0.25, 0.50) end
        c.bg = c:CreateTexture(nil, "BACKGROUND", nil, -2)
        c.bg:SetPoint("TOPLEFT", 1, -1); c.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        if c.bg.SetColorTexture then c.bg:SetColorTexture(0.04, 0.04, 0.07, 0.93) end
        local hdr = c:CreateTexture(nil, "BACKGROUND", nil, -1)
        hdr:SetPoint("TOPLEFT", 1, -1); hdr:SetPoint("TOPRIGHT", -1, -1); hdr:SetHeight(26)
        if hdr.SetColorTexture then hdr:SetColorTexture(0.10, 0.09, 0.15, 0.94) end
        local acc = c:CreateTexture(nil, "ARTWORK"); acc:SetPoint("TOPLEFT", 1, -1); acc:SetSize(3, 26)
        if acc.SetColorTexture then acc:SetColorTexture(0.85, 0.68, 0.25, 0.95) end
        c.bar = c:CreateTexture(nil, "ARTWORK"); c.bar:SetHeight(1)
        c.bar:SetPoint("TOPLEFT", 6, -27); c.bar:SetPoint("TOPRIGHT", -6, -27)
        if c.bar.SetColorTexture then c.bar:SetColorTexture(0.85, 0.68, 0.25, 0.42) end
        c.title = fs(c, 12, -7, 296, "GameFontNormal")
        c.fb = R.TextButton(c, "|cffb0b8c8" .. L("收", "-") .. "|r", 26, 20)
        c.fb:SetPoint("TOPRIGHT", -32, -4)
        c.fb:SetScript("OnClick", function() c._fold = not c._fold; layoutTip(c) end)
        c.x = R.TextButton(c, "|cffff7777" .. L("关", "x") .. "|r", 26, 20)
        c.x:SetPoint("TOPRIGHT", -4, -4)
        c.x:SetScript("OnClick", function() U.HideTip() end)
        c.body = fs(c, 12, -34, 352, "GameFontHighlightSmall")
        if c.body.SetWordWrap then c.body:SetWordWrap(true) end
        if c.body.SetSpacing then c.body:SetSpacing(3) end
        c.foot = fs(c, 12, -160, 352, "GameFontHighlightSmall")
        if c.foot.SetTextColor then c.foot:SetTextColor(0.6, 0.6, 0.6) end
        tipFr = c
        U.tipFr = c
    end
    tipFr._fold = false
    tipFr._nlines = #lines
    tipFr.title:SetText("|cffffd200" .. L(b.zh, b.en) .. L(" · 开荒经验", " - Boss Tips") .. "|r")
    tipFr.body:SetText(table.concat(lines, "\n"))
    tipFr.foot:SetText(preview
        and L("预览 · 可拖动调位置 · 打此首领自动弹出（设置 → 团本 可关）", "Preview · drag to place · auto-opens on pull (Settings > Raids)")
        or L("可拖动 · 本场结束自动收起 · /gi 索尼娅 随时查看", "Drag to move · auto-hides after fight · /gi sonya anytime"))
    layoutTip(tipFr)
    tipFr:Show()
    return true
end
function U.HideTip()
    if tipFr then tipFr:Hide() end
    U.tipKey, U.tipPreview, U.tipLines = nil, nil, nil
end
function U.TipShown() return tipFr and tipFr:IsShown() and true or false end

-- ---------- 页面 ----------
local function menu(anchor, title, items)
    if ns.PopMenu then return ns.PopMenu(anchor, title, items) end
    if items[1] then pcall(items[1].fn) end
end
function U.PickBoss(anchor)
    local items = {}
    for _, b in ipairs(RC.BossList()) do
        items[#items + 1] = { text = L(b.raid.zh, b.raid.en) .. " · " .. L(b.zh, b.en), fn = function() RC.SetBoss(b.key); U.off = 0; U.roff = 0; U.msg = nil; U.Refresh() end }
    end
    menu(anchor, L("选首领", "Boss"), items)
end
local VIEWS = { { "card", "战术卡", "Tactics" }, { "me", "我的任务", "My tasks" }, { "ready", "就位检查", "Ready check" } }
local function build(host)
    if page then return page end
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(650, 432); p:SetPoint("TOPLEFT", 0, 0)
    p:SetScript("OnShow", function() RC.Hold("page", true) end)
    p:SetScript("OnHide", function() RC.Hold("page", false, RC.PAGEGAP) end)     -- 关主窗 / 切页签：过一会儿没再打开就关引擎
    p.boss = btn(p, 220, "", 0, -2)
    p.boss:SetScript("OnClick", function(self) U.PickBoss(self) end)
    p.vb = {}
    for i, v in ipairs(VIEWS) do
        local b = btn(p, 96, L(v[2], v[3]), 226 + (i - 1) * 100, -2)
        b:SetScript("OnClick", function() U.view = v[1]; U.msg = nil; U.Refresh() end)
        p.vb[v[1]] = b
    end
    -- 文字区（战术卡 / 我的任务）：一个自动换行的文字块，外面一个裁剪框，滚轮挪
    p.clip = CreateFrame("Frame", nil, p)
    p.clip:SetSize(646, 340); p.clip:SetPoint("TOPLEFT", 2, -32)
    if p.clip.SetClipsChildren then p.clip:SetClipsChildren(true) end
    p.text = p.clip:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    p.text:SetWidth(636); p.text:SetJustifyH("LEFT")
    if p.text.SetJustifyV then p.text:SetJustifyV("TOP") end
    if p.text.SetWordWrap then p.text:SetWordWrap(true) end
    if p.text.SetSpacing then p.text:SetSpacing(4) end
    p.clip:EnableMouseWheel(true)
    p.clip:SetScript("OnMouseWheel", function(_, d) U.off = math.max(0, U.off - d * 60); U.Refresh() end)
    -- 就位检查
    p.list = CreateFrame("Frame", nil, p)
    p.list:SetSize(650, (ROWS + 1) * RH); p.list:SetPoint("TOPLEFT", 0, -32)
    p.head = {}
    local X = { 4, 150, 214, 270, 336, 402, 468 }
    local W = { 142, 60, 52, 62, 62, 62, 178 }
    for j = 1, 7 do p.head[j] = fs(p.list, X[j], -4, W[j]) end
    p.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Frame", nil, p.list)
        r:SetSize(650, RH - 2); r:SetPoint("TOPLEFT", 0, -i * RH)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
        if r.bg.SetColorTexture then r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06) end
        r.c = {}
        for j = 1, 7 do r.c[j] = fs(r, X[j], -5, W[j]) end
        p.rows[i] = r
    end
    p.list:EnableMouseWheel(true)
    p.list:SetScript("OnMouseWheel", function(_, d) U.roff = math.max(0, U.roff - d * 3); U.Refresh() end)
    -- 底
    p.sync = btn(p, 130, L("同步分配给团队", "Sync to raid"), 0, -380)
    p.sync:SetScript("OnClick", function()
        local ok, n = RC.Sync()
        say(ok and ("|cff60d060" .. L("已同步给团队（装了的人会弹出自己的任务卡）", "Synced to the raid") .. "|r") or ("|cffff6060" .. why(n) .. "|r"))
    end)
    p.ref = btn(p, 60, L("刷新", "Refresh"), 136, -380)
    p.ref:SetScript("OnClick", function() RC.Hello(1); say("|cff999999" .. L("已请大家回报，几秒后更新", "Asked everyone to report") .. "|r") end)
    p.wsp = btn(p, 130, L("密语没装的人", "Whisper the rest"), 202, -380)
    p.wsp:SetScript("OnClick", function()
        local ok, n, left = RC.SayTasks("whisper")
        say(ok and string.format(L("正在密语 %d 条", "Whispering %d line(s)"), n) or ("|cffff6060" .. why(n, left) .. "|r"))
    end)
    -- 12-15 战术卡 / 我的任务：分配是上一场 / 别的团留下的 → 这个按钮（占「密语没装的人」的位置，那个只在就位检查出）
    p.reauto = btn(p, 200, L("按当前团重新分配", "Re-assign for this raid"), 202, -380)
    p.reauto:SetScript("OnClick", function()
        say(U.Reauto() and ("|cff60d060" .. L("已按当前团重新分配（上一版留在存档里；要发给大家点「同步分配给团队」）", "Re-assigned for this raid (old one kept); click Sync to send it") .. "|r")
            or ("|cffff6060" .. L("没有人：先进团", "Nobody: join a raid first") .. "|r"))
    end)
    p.rsay = btn(p, 130, L("发到团队频道", "Post to raid chat"), 338, -380)
    p.rsay:SetScript("OnClick", function()
        local ok, n, left = RC.SayTasks("raid")
        say(ok and string.format(L("正在发 %d 条", "Posting %d line(s)"), n) or ("|cffff6060" .. why(n, left) .. "|r"))
    end)
    -- 演练（不进战斗把时间轴按真实间隔跑一遍；⛔ 不发任何聊天）
    p.drill = btn(p, 60, "", 472, -380)
    p.drill:SetScript("OnClick", function()
        local F = RC.Fight
        if F.st and F.st.drill then F.StopDrill(API.inRaid() and A.CanAssist()); say(nil) return end
        local ok, n = F.Drill(RC.CurBoss(), U.x2 and 2 or 1)
        say(ok and ("|cff60c0ff" .. L("演练开始：首领面板和个人提示照真打时那样出（都带「演练」字样）", "Drill started: panel and alerts run as in a real pull") .. "|r") or ("|cffff6060" .. why(n) .. "|r"))
    end)
    p.x2 = btn(p, 40, "", 536, -380)
    p.x2:SetScript("OnClick", function() U.x2 = not U.x2; U.Refresh() end)
    p.drillAll = btn(p, 70, L("全团演练", "Raid drill"), 580, -380)
    p.drillAll:SetScript("OnClick", function()
        local ok, n = RC.Fight.Drill(RC.CurBoss(), U.x2 and 2 or 1, true)
        say(ok and ("|cff60c0ff" .. L("全团演练开始（装了的人一起跑；不发聊天）", "Raid-wide drill started") .. "|r") or ("|cffff6060" .. why(n) .. "|r"))
    end)
    p.st = fs(p, 4, -410, 640)
    page = p
    U._page = p   -- 12-15 测试用
    return p
end

local function yn(v) if v then return "|cff60d060" .. L("是", "yes") .. "|r" end return "|cffff6060" .. L("否", "no") .. "|r" end
local function drawReady(p, key)
    local list, def = RC.Ready(key)
    local pots = def and def.pots or {}
    local H = { L("名字", "Name"), L("装了", "Addon"), L("收到", "Got"), "", "", "", L("岗位", "Posts") }
    for j = 1, 3 do H[3 + j] = pots[j] and L(pots[j].short or pots[j].zh, pots[j].en):gsub("^强效", "") or "" end
    for j = 1, 7 do p.head[j]:SetText("|cffffd200" .. tostring(H[j]) .. "|r") end
    U.roff = math.max(0, math.min(U.roff, #list - ROWS))
    for i, r in ipairs(p.rows) do
        local x = list[i + U.roff]
        r:SetShown(x ~= nil)
        if x then
            r.c[1]:SetText("|cff" .. S.Color(x.cls) .. tostring(x.n) .. "|r")
            r.c[2]:SetText(x.gi and ("|cff60d060" .. tostring(x.ver or "?") .. "|r") or ("|cff999999" .. L("没装", "no") .. "|r"))
            r.c[3]:SetText(x.gi and yn(x.got) or "")
            for j = 1, 3 do
                local pk = pots[j] and pots[j].k
                local v = pk and x.pots and x.pots[pk]
                r.c[3 + j]:SetText(v and ((v > 0 and "|cffffffff" or "|cffff6060") .. v .. "|r") or (x.gi and pk and "|cff999999-|r" or ""))
            end
            r.c[7]:SetText(x.posts or "")
        end
    end
    return #list
end

function U.Refresh()
    local p = page
    if not (p and p:IsShown()) then return end
    local key = RC.CurBoss()
    local x = key and RC.IndexOf(key)
    local nm
    for _, b in ipairs(RC.BossList()) do if b.key == key then nm = L(b.raid.zh, b.raid.en) .. " · " .. L(b.zh, b.en) end end
    p.boss:SetText(L("首领：", "Boss: ") .. (nm or L("（没有副本模块）", "(none)")) .. " ▼")
    for _, v in ipairs(VIEWS) do
        local b = p.vb[v[1]]
        b:SetText((U.view == v[1] and "|cffffd200" or "|cffffffff") .. L(v[2], v[3]) .. "|r")
    end
    local ready = U.view == "ready"
    p.clip:SetShown(not ready)
    p.list:SetShown(ready)
    local d = M.DB()
    p.sync:SetShown(true); p.ref:SetShown(ready)
    p.wsp:SetShown(ready and d.say and true or false)
    p.rsay:SetShown(ready and d.say and true or false)
    local _, asrc = RC.Asg(key)
    local fit = not ready and asrc ~= "sync" and U.Fit(key)
    p.reauto:SetShown(fit and fit.stale and true or false)
    local F = RC.Fight
    local st = F and F.st
    local B = key and RC.Boss(key)
    local can = F ~= nil and B ~= nil and B.fight ~= nil
    p.drill:SetShown(can)
    p.drill:SetText(st and st.drill and L("停止", "Stop") or L("演练", "Drill"))
    p.x2:SetShown(can)
    p.x2:SetText((U.x2 and "|cffffd200" or "|cff999999") .. "2×|r")
    p.drillAll:SetShown(can and API.inRaid() and A.CanAssist() and d.drill and true or false)
    if RC.Call and RC.Call.Update then pcall(RC.Call.Update) end
    local tip
    if ready then
        local n = drawReady(p, key)
        tip = n == 0 and L("|cff999999不在队伍里。进团后这里列出每个人：装没装、收没收到分配、指定药水各人自己报的数量。|r", "|cff999999Not in a group.|r")
            or L("|cff999999药水数量是各人自己报的（只报指定的几种），不读别人的背包；只留在这次登录里。|r", "|cff999999Potion counts are self-reported and kept for this session only.|r")
    else
        local lines = U.view == "me" and U.MyLines(key) or U.CardLines(key)
        p.text:SetText(table.concat(lines, "\n"))
        local h = p.text.GetStringHeight and tonumber(p.text:GetStringHeight()) or 0
        U.off = math.max(0, math.min(U.off, math.max(0, h - 320)))
        p.text:ClearAllPoints()
        p.text:SetPoint("TOPLEFT", 4, -4 + U.off)
        tip = L("|cff999999滚轮翻页。数值以战斗日志为准；标「攻略口径」的是日志看不出、照攻略说的。|r", "|cff999999Scroll with the mouse wheel. Numbers come from combat logs; \"(guide)\" marks guide-sourced notes.|r")
    end
    p.st:SetText(U.msg or tip)
    if not x then p.st:SetText("|cffff6060" .. L("没有找到任何副本模块。", "No raid modules found.") .. "|r") end
end

function U.Show(host)
    local p = build(host)
    RC.Hold("page", true)
    p:Show()
    RC.Boss(RC.CurBoss())
    RC.Hello(0)
    U.Refresh()
end
function U.Hide()
    if page then page:Hide() end
    RC.Hold("page", false, RC.PAGEGAP)
end
function U.IsShown() return page and page:IsShown() or false end
