-- 配方「要特殊制作台」（12-03 用户：铁炉这类配方在哪弄制作台没写）
--   《无限》DB2 SpellCastingRequirements：烹饪 18244 水煮阳鳞鲑鱼等 19 个配方要「铁炉」、制皮 48 个要「制革架」、裁缝 74 个要「纺车」……
--   这些是营地设施（玩家自己做、放在营火旁，所有露营功能共享 1 小时冷却），不是城里就有的。
--   专业助手 / 配方库：要这类制作台的配方行标一句「要铁炉（营地设施）」，悬停写怎么得到；每段 / 每页多一行设施说明，点一下 = 蓝图出处插旗 / 打开副本导航
--   暴雪专业窗口（经典 TradeSkillFrame）：选中这类配方时「需要：铁炉」后面多一个小标记，悬停看同样的说明（只 hooksecurefunc，不改暴雪框体）
--   数据 ProfFocusData.lua ← scripts/gi_forever_prof_focus.py
--   ⛔ 在 HOLD（_Prof/_hold.txt）：没在游戏里实测完不进发行包；不在时调用方一律退回原样
local _, ns = ...; ns = _G.GearInsightForever or ns

local F = {}
ns.ProfFocus = F

local function D() return ns.ProfFocusData end
local GOLD, ORANGE, GREY, BLUE = "|cffffd100", "|cffff8040", "|cff999999", "|cff66ccff"
F.LAST_MIN = 15        -- 放一次存在多久（分钟）
F.CD_MIN = 60          -- 所有露营功能共享冷却（camping.json cdSeconds = 3600）

-- 配方法术 → 制作台 ID, 那一条
function F.Of(spell)
    local d = D()
    local fid = d and d.sp and d.sp[tonumber(spell) or 0]
    if not fid then return nil end
    return fid, d.f[fid]
end

function F.Name(e) return ns.L(e.zh, e.en) end

local function profName(key)
    local P = ns.Prof
    return (P and P.Name and P.Name(key)) or key or ""
end

-- 行里那一句：「要铁炉（营地设施）」/「要黑铁砧（黑石深渊）」；不要制作台 = ""
function F.Tag(spell)
    local _, e = F.Of(spell)
    if not e then return "" end
    local where
    if e.camp == 1 then where = ns.L("营地设施", "camp station")
    elseif e.where then where = ns.L(e.where, e.whereEn or e.where)
    else where = ns.L("固定地点", "fixed spot") end
    return "  " .. ORANGE .. ns.L("要", "needs ") .. F.Name(e) .. ns.L("（", " (") .. where .. ns.L("）", ")") .. "|r"
end

local function matsText(e)
    local out = {}
    for _, m in ipairs(e.mats or {}) do out[#out + 1] = ns.L(m[3] ~= "" and m[3] or m[4], m[4] ~= "" and m[4] or m[3]) .. "×" .. m[2] end
    return table.concat(out, ns.L("、", ", "))
end

-- 蓝图出处一句（有就给，没有 = nil）
function F.SrcText(e)
    local s = e and e.src
    if not s then return nil end
    if s.k == "vendor" then
        return ns.L("商人 ", "vendor ") .. ns.L(s.n, s.ne or s.n) .. " · " .. ns.L(s.zc or "", s.ze or s.zc or "")
            .. string.format(" %.1f, %.1f", s.x or 0, s.y or 0) .. (s.ok == 1 and ns.L("（玩家游戏内实测）", " (seen in game)") or "")
    end
    if s.k == "drop" then
        return ns.L(s.dn or "", s.dnEn or s.dn or "") .. " · " .. ns.L(s.boss or "", s.bossEn or s.boss or "") .. ns.L(" 掉落", " drop")
            .. (s.ok == 1 and "" or ns.L("（出处来自网上攻略，待实测）", " (from an online guide, unverified)"))
    end
    return nil
end

-- 悬停的几行：怎么得到这个制作台
function F.Lines(fid)
    local d = D()
    local e = d and d.f[fid]
    if not e then return {} end
    local nm = F.Name(e)
    local L = {}
    if e.camp ~= 1 then
        L[1] = GOLD .. ns.L("要「", "Needs ") .. nm .. ns.L("」才能做（固定地点的制作台）", " to craft (a fixed station)") .. "|r"
        L[2] = e.where and (ns.L("在：", "At: ") .. ns.L(e.where, e.whereEn or e.where) .. ns.L("，站在它旁边做", "; craft next to it"))
            or ns.L("《无限》新加的制作台，在哪待实测", "New in Forever; location still to be checked")
        return L
    end
    L[1] = GOLD .. ns.L("要「", "Needs ") .. nm .. ns.L("」才能做：营地设施", ": a camp station") .. "|r"
    if e.prof then
        local bp = ns.L("「蓝图：", "\"Blueprint: ") .. ns.L(e.zh, e.en) .. ns.L("」", "\"")
        L[#L + 1] = string.format(ns.L("自己做：%s %d + %s，材料 %s", "Make it: %s %d + %s, mats %s"), profName(e.prof), e.sk or 0, bp, matsText(e))
        local st = F.SrcText(e)
        L[#L + 1] = ns.L("蓝图出处：", "Blueprint from: ") .. (st or ns.L("待补", "unknown yet"))
        L[#L + 1] = string.format(ns.L("或者：请会做的玩家（%s %d）在营火旁放一个，你在旁边做", "Or: ask a player with %s %d to place one at a campfire and craft next to it"), profName(e.prof), e.sk or 0)
        if e.prof == "cooking" then L[#L + 1] = GREY .. ns.L("网上攻略说拍卖行也有人卖做好的铁炉（待实测）", "Guides say finished ovens are sold on the AH (unverified)") .. "|r" end
    else
        L[#L + 1] = ns.L("营地设施，问会做的玩家放一个（谁能做、蓝图在哪待补）", "Camp station: ask a player who can make it to place one (maker / blueprint unknown yet)")
    end
    L[#L + 1] = string.format(ns.L("要附近有%s；放一次约 %d 分钟；所有露营功能共享 %d 分钟冷却", "Needs a %s nearby; lasts ~%d min; all camping functions share a %d-min cooldown"),
        e.fire == 2 and ns.L("烹饪用火", "cooking fire") or ns.L("营火", "campfire"), F.LAST_MIN, F.CD_MIN)
    local s = e.src
    if s and s.k == "drop" then
        L[#L + 1] = "|cff999999" .. ns.L("点一下：打开副本导航看首领在哪 + 地图上标出副本入口", "Click: open the dungeon navigator and pin the entrance") .. "|r"
    elseif s and s.k == "vendor" then
        L[#L + 1] = "|cff999999" .. ns.L("点一下：地图上标出卖蓝图的商人", "Click: pin the blueprint vendor on the map") .. "|r"
    end
    return L
end

-- 往一张悬停表里追加（这个配方不要制作台 = 不动）
function F.Tip(tip, spell)
    local fid = F.Of(spell)
    if not fid or type(tip) ~= "table" then return tip end
    for _, l in ipairs(F.Lines(fid)) do tip[#tip + 1] = l end
    return tip
end

-- 一组配方里用到的制作台各一行（专业助手每段 / 配方库每页）：标题「要铁炉（营地设施）的配方 N 个」，副标题 = 蓝图出处，点一下 = 插旗 / 开导航
function F.Rows(ui, spells)
    local d = D()
    if not (d and ui and ui.item and spells) then return 0 end
    local cnt, order = {}, {}
    for _, sp in ipairs(spells) do
        local fid = d.sp[sp]
        if fid then
            if not cnt[fid] then order[#order + 1] = fid end
            cnt[fid] = (cnt[fid] or 0) + 1
        end
    end
    table.sort(order)
    for _, fid in ipairs(order) do
        local e = d.f[fid]
        local title = ORANGE .. ns.L(string.format("要%s的配方 %d 个", F.Name(e), cnt[fid]), string.format("%d recipe(s) need %s", cnt[fid], F.Name(e))) .. "|r"
        local sub
        if e.camp == 1 then
            local st = F.SrcText(e)
            sub = ns.L("营地设施", "Camp station") .. (e.prof and string.format(ns.L(" · %s %d 自己做", " - %s %d makes it"), profName(e.prof), e.sk or 0) or "")
                .. (st and (ns.L(" · 蓝图：", " - blueprint: ") .. st) or ns.L(" · 问会做的玩家放一个", " - ask someone to place one"))
        else
            sub = e.where and (ns.L("固定地点：", "Fixed spot: ") .. ns.L(e.where, e.whereEn or e.where)) or ns.L("固定地点，在哪待实测", "Fixed spot, location unknown")
        end
        local tip = F.Lines(fid)
        ui.item("Interface\\Icons\\INV_Misc_Gear_01", title, sub, tip, (e.src and { focus = fid }) or nil)
    end
    return #order
end

-- 点设施那一行：卖蓝图的商人插旗；掉落 = 打开副本导航（预览那个本）+ 副本入口插旗
function ns.ProfFocusClick(link)
    local d = D()
    local e = d and link and d.f[link.focus or 0]
    local s = e and e.src
    if not s then return false end
    local nm = F.Name(e)
    ns.Print(ns.L("「", "") .. nm .. ns.L("」蓝图：", " blueprint: ") .. (F.SrcText(e) or ""))
    local ok = false
    if s.k == "drop" then
        local DN = ns.DungeonNav
        local k = DN and DN.Find and (DN.Find(s.dn or "") or DN.Find(s.dnEn or ""))
        if k and DN.Get and DN.Get(k) and DN.Toggle then
            if not (DN.Shown and DN.Shown() and DN.preview and DN.previewRun and DN.previewRun.iid == k) then pcall(DN.Toggle, s.dn) end
            ok = true
        end
        if (s.ui or 0) > 0 and (s.x or 0) > 0 and ns.ShowOnMap then
            ok = ns.ShowOnMap(s.ui, { { s.x, s.y } }, ns.L(s.dn, s.dnEn or s.dn) .. ns.L(" 入口", " entrance")) or ok
            ns.Print(ns.L("副本入口：", "Entrance: ") .. ns.L(s.zc or "", s.ze or s.zc or "") .. string.format(" %.1f, %.1f", s.x, s.y))
        end
    elseif (s.ui or 0) > 0 and ns.ShowOnMap then
        ok = ns.ShowOnMap(s.ui, { { s.x, s.y } }, ns.L(s.n, s.ne or s.n)) or false
    end
    return ok
end

-- ---------- 暴雪专业窗口：选中要特殊制作台的配方 → 「需要：铁炉」后面一个小标记，悬停看说明 ----------
--   只 hooksecurefunc("TradeSkillFrame_SetSelection") + 自己建的小按钮（挂在暴雪框体下面，不改它的东西、不赋值暴雪全局）
--   ⛔ 本文件在按需加载的专业子插件里：本次登录打开过 GI 专业页之后才生效
local note, hooked
local function secret(v) return ns.Secret and ns.Secret(v) end
local function getNote()
    if note then return note end
    local anchor = rawget(_G, "TradeSkillRequirementText")
    local parent = rawget(_G, "TradeSkillDetailScrollChildFrame") or rawget(_G, "TradeSkillFrame")
    if not (anchor and parent and CreateFrame) then return nil end
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(140, 14)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 0, 0)
    b:SetScript("OnEnter", function(self)
        if not self.fid then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local e = D().f[self.fid]
        local first = F.Name(e) .. ns.L("：", ": ") .. (e.camp == 1 and (e.prof and string.format(ns.L("营地设施，%s %d 自己做 / 请会做的人放（详见 GI 专业页）", "camp station - make it with %s %d or ask someone to place one (see the GI Professions page)"), profName(e.prof), e.sk or 0)
            or ns.L("营地设施，请会做的人放（详见 GI 专业页）", "camp station - ask someone to place one (see the GI Professions page)"))
            or ns.L("固定地点的制作台（详见 GI 专业页）", "a fixed station (see the GI Professions page)"))
        GameTooltip:AddLine("GI: " .. first, 1, 0.82, 0, true)
        for i, l in ipairs(F.Lines(self.fid)) do
            if i > 1 and not l:find("|cff999999", 1, true) then GameTooltip:AddLine(l, 1, 1, 1, true) end
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    note = b
    return b
end
local function spellOf(id)
    if not (id and GetTradeSkillRecipeLink) then return nil end
    local ok, l = pcall(GetTradeSkillRecipeLink, id)
    if not ok or type(l) ~= "string" or secret(l) then return nil end
    return tonumber(l:match("enchant:(%d+)") or l:match("spell:(%d+)"))
end
-- 链接里拿不到法术 ID：按「需要：」那几样的名字认（中 / 英都试）
local function byTools(id)
    if not GetTradeSkillTools then return nil end
    local ok, a, b, c, dd = pcall(GetTradeSkillTools, id)
    if not ok then return nil end
    for _, nm in ipairs({ a, b, c, dd }) do
        if type(nm) == "string" and not secret(nm) then
            for fid, e in pairs(D().f) do
                if e.camp == 1 and (nm == e.zh or nm == e.en) then return fid end
            end
        end
    end
    return nil
end
function F.OnSelect(id)
    local b = getNote()
    if not b then return end
    b:Hide(); b.fid = nil
    if not D() then return end
    local sp = spellOf(id)
    local fid = (sp and D().sp[sp]) or byTools(id)
    if not fid then return end
    local anchor = rawget(_G, "TradeSkillRequirementText")
    local w = anchor and anchor.GetStringWidth and anchor:GetStringWidth() or 0
    b:ClearAllPoints()
    b:SetPoint("LEFT", anchor, "LEFT", (tonumber(w) or 0) + 6, 0)
    b.fid = fid
    b.text:SetText(BLUE .. ns.L("（GI：营地设施，悬停看怎么弄）", "(GI: camp station, hover)") .. "|r")
    if D().f[fid].camp ~= 1 then b.text:SetText(BLUE .. ns.L("（GI：固定地点，悬停看在哪）", "(GI: fixed station, hover)") .. "|r") end
    b:Show()
end
function F.Note() return note end   -- 测试用
function F.Hook()
    if hooked or type(rawget(_G, "TradeSkillFrame_SetSelection")) ~= "function" or not hooksecurefunc then return false end
    hooked = true
    hooksecurefunc("TradeSkillFrame_SetSelection", function(id) pcall(F.OnSelect, id) end)
    return true
end
do
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "ADDON_LOADED")
    pcall(f.RegisterEvent, f, "TRADE_SKILL_SHOW")
    f:SetScript("OnEvent", function(_, e, name)
        if e == "ADDON_LOADED" and name ~= "Blizzard_TradeSkillUI" then return end
        pcall(F.Hook)
        if e == "TRADE_SKILL_SHOW" and GetTradeSkillSelectionIndex then
            local ok, i = pcall(GetTradeSkillSelectionIndex)
            if ok and i and i > 0 then pcall(F.OnSelect, i) end
        end
    end)
    pcall(F.Hook)
end
