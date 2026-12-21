-- 全队灵魂石 · 右键菜单 + 播报（11-27 用户截图「这里 UI 优化，然后同时兼顾播报」）
--   单独一个按需加载的小子插件 GearInsight_Forever_SSMenu：队长视图 SoulstoneParty.lua 在法师吃喝 _GroupMage 里（299.8 / 300 KB 放不下），
--   第一次在全队灵魂石框上点右键时才由 P.Pop LoadAddOn（同 _SSPop 的做法）；没装上 = 右键没反应，框照常显示
--   菜单（照 BUFF 检查 B.Pop）：贴在框右边，右边放不下换左边，⛔ 不盖框；Esc / 点菜单和框以外的地方关掉
--     行（没灵魂石的人：已用掉 / 已失效 / 已到期）：「密 术士 要灵魂石」—— 先给他上石头的术士，再队里其他术士，最多 3 个；密语用全名（「名 姓」，GetUnitName(u, true)）
--     整体：「队伍里说灵魂石情况」/ 团队里「团队里说灵魂石情况」；团队里我是团长 / 助理多一条「团队警告说灵魂石情况」（RAID_WARNING）
--       只列要关注的（用掉 / 失效 / 快到期，快到期 = 和术士追踪同一个提醒线 ssTrack.warn）；全队一块都没有 =「灵魂石：全队都没有」；都正常 = 不出这项
--     设置：不是队长也显示 / 复位位置 / 关闭（原样搬来）
--   ⛔ 只在点了菜单项才发（BA.Send：战斗中 / 聊天受限发不了，超 255 字节按字符边界截 DC.CutBytes）；队伍 / 团队播报随 BA.Send 带插件前缀（11-27 小队通报加前缀），私聊不带、走 ns.ChatL 对外语言
-- ⛔ 不建 OnUpdate（点外面关菜单 = 菜单弹着时框上临时注册 GLOBAL_MOUSE_DOWN）；不给暴雪全局重新赋值
local _, ns = ...; ns = _G.GearInsightForever or ns
local P = ns and ns.SoulstoneParty
if not P or P.menu then return end

local M = {}
P.menu = M
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function CL(zh, en) return (ns.ChatL and ns.ChatL(zh, en)) or L(zh, en) end
local function ask(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if not ok or (v ~= nil and ns.Secret and ns.Secret(v)) then return nil end
    return v
end
local function send(text, chan, to)
    local BA = ns.BuffAsk
    if BA and BA.Send and BA.Send(text, chan, to) then return true end
    if ns.Print then ns.Print(L("现在发不了（战斗中 / 聊天受限），过一会儿再点", "Can't send right now (combat / chat locked) - try again in a moment")) end
    return false
end
local function done(k) return k == "used" or k == "expired" or k == "gone" end

-- 整体播报：只列要关注的；全队一块都没有 →「全队都没有」；都正常 → nil
function M.SayText(rows)
    local p, live = {}, false
    for _, r in ipairs(rows or P.rows or {}) do
        local s
        if r.kind == "used" then s = CL("已用掉", "used")
        elseif done(r.kind) then s = CL("已失效", "expired")
        else
            live = true
            if r.left and r.left <= P.Warn() * 60 then s = r.left < 60 and CL("不到 1 分钟", "under 1 min") or string.format(CL("还 %d 分钟", "%d min left"), math.floor(r.left / 60)) end
        end
        if s then p[#p + 1] = r.name .. " " .. s end
    end
    if #p == 0 then return (not live) and CL("灵魂石：全队都没有", "Soulstones: nobody has one") or nil end
    return CL("灵魂石：", "Soulstones: ") .. table.concat(p, CL("；", "; "))
end
-- 密术士要：给我 / 给某人
function M.AskText(row, me)
    if row.name == me then return CL("能给我上一块灵魂石吗？谢谢", "Could I get a soulstone? Thanks") end
    return string.format(CL("能给 %s 补一块灵魂石吗？谢谢", "Could you soulstone %s? Thanks"), row.name)
end
function M.Items(row, win, locks)
    local items, me, raid = {}, ask(UnitName, "player"), ask(IsInRaid) and true or false
    if row and done(row.kind) then
        local text, seen = M.AskText(row, me), {}
        local cand = { row.src or "" }
        for _, w in ipairs(locks or {}) do cand[#cand + 1] = w end
        for _, w in ipairs(cand) do
            local to = P.full[w]
            if #items < 3 and to and w ~= me and not seen[w] then
                seen[w] = true
                items[#items + 1] = { text = string.format(L("密 %s 要灵魂石", "Whisper %s for a soulstone"), w), fn = function() send(text, "WHISPER", to) end }
            end
        end
    end
    if M.SayText() then
        local function say(ch) return function() local t = M.SayText(); if t then send(t, ch) end end end
        items[#items + 1] = { text = raid and L("团队里说灵魂石情况", "Say soulstones in raid") or L("队伍里说灵魂石情况", "Say soulstones in party"), fn = say(raid and "RAID" or "PARTY") }
        if raid and P.Leader() then items[#items + 1] = { text = L("团队警告说灵魂石情况", "Raid warning: soulstones"), fn = say("RAID_WARNING") } end
    end
    items[#items + 1] = { text = (P.Mode() == "all" and "|cff33ff66√|r " or "    ") .. L("不是队长也显示", "Show even when not leader"), fn = function()
        P.DB().mode = (P.Mode() ~= "all") and "all" or nil; P.Update("set") end }
    items[#items + 1] = { text = L("复位位置", "Reset position"), fn = function()
        P.DB().pos = nil
        if not ask(InCombatLockdown) and not P.attached then win:ClearAllPoints(); win:SetPoint("CENTER", UIParent, "CENTER", 200, -60) end
    end }
    items[#items + 1] = { text = L("关闭全队灵魂石（设置搜「灵魂石」重开）", "Turn off (search \"soulstone\" in Settings)"), fn = function() P.DB().mode = "off"; P.Update("set") end }
    return items, "|cff33ff99GI|r · " .. L("全队灵魂石", "Party soulstones") .. (row and (" · " .. row.name) or "")
end
-- 弹菜单：贴在框右边，右边放不下换左边（按菜单实宽）；Esc / 点外面关
function M.Pop(row, win, locks)
    if not (ns.PopMenu and win) then return nil end
    local items, title = M.Items(row, win, locks)
    local m = ns.PopMenu(win, title, items)
    if not m then return nil end
    local r, sw, mw = win:GetRight(), UIParent and UIParent.GetWidth and UIParent:GetWidth(), (m.GetWidth and m:GetWidth()) or 214
    M.left = type(r) == "number" and type(sw) == "number" and r + mw + 4 > sw or false
    m:ClearAllPoints()
    if M.left then m:SetPoint("TOPRIGHT", win, "TOPLEFT", -2, 0) else m:SetPoint("TOPLEFT", win, "TOPRIGHT", 2, 0) end
    M.pop = m
    if not _G.GearInsightForeverPopMenu then   -- BUFF 检查也用这个名字（同一个菜单框）：谁先弹谁登记
        _G.GearInsightForeverPopMenu = m
        if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "GearInsightForeverPopMenu") end
    end
    if not rawget(win, "_ssm") then
        rawset(win, "_ssm", true)
        win:SetScript("OnEvent", function(self)
            local p = M.pop
            if p and p:IsShown() and not p:IsMouseOver() and not self:IsMouseOver() then p:Hide() end
            if not (p and p:IsShown()) then self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
        end)
    end
    pcall(win.RegisterEvent, win, "GLOBAL_MOUSE_DOWN")
    return m
end
-- 左键点快到期 / 已失效的那一行：私聊上石头的术士「给谁补灵魂石」（11-26 从 SoulstoneParty.lua 搬来；话在按需加载的 _SSPop：G.Soon；点了才发）
--   11-26 Shift + 左键 = 同一句话说在队伍 / 团队里
function M.Remind(r, say, locks)
    if not r or (r.mine and not say) or P.Look(r) == "ok" then return end
    if not ns.SSGone then pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_SSPop") end
    if ns.SSGone then pcall(ns.SSGone, "soon", { who = r.name, src = r.src, say = say, left = (r.kind == "on" or r.kind == "far") and r.left or nil, locks = locks }) end
end
-- 框 / 行的点击（SoulstoneParty.lua 转过来）
function M.Click(b, mb, win, locks)
    local r = rawget(b, "row")
    if mb == "RightButton" then return M.Pop(r, win, locks) end
    return M.Remind(r, ask(IsShiftKeyDown) and true or false, locks)
end
