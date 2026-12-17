-- GearInsight 无限版：地下城攻略弹框（10-26 首篇达拉然城：钥匙 / 隐藏首领 / 首领逐个打 / 套装 / 营地蓝图）
-- 数据 DungeonGuideData.lua ← scripts/gi_forever_dungeon_guide.py（三端同一份 dungeon_guides.json）
-- 入口：掉落页横幅「攻略」按钮（PageLoot.lua 只在 ns.DungeonGuideFor 存在时显示 → 本文件在 HOLD 时按钮自动消失）
-- ⛔ HOLD：待游戏内验收（_hold.txt）。⛔ 游戏内不放网址、不提众包 / 更新器；没证据的写「待确认」。
local _, ns = ...; ns = _G.GearInsightForever or ns

local pop
local W = 600   -- 文字区宽度

-- 掉落页副本 → 攻略（按英文名，Data.loot 的 nEn；分区本取「：」前的本名）
function ns.DungeonGuideFor(d)
    local G = ns.DungeonGuideData
    if not G or type(d) ~= "table" then return nil end
    return G[d.nEn or ""] or G[(d.nEn or ""):gsub(":.*$", "")]
end

local function T(o) return o and ns.EnSafe(ns.L(o.cn or "", o.en or "")) or "" end
local function N(x) return ns.EnSafe(ns.L(x.n or "", x.nEn or "")) end
local function spellIcon(a)
    local t
    if (a.spell or 0) > 0 then
        t = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(a.spell)) or (GetSpellTexture and GetSpellTexture(a.spell))
    end
    if not t and (a.icon or "") ~= "" then t = "Interface\\Icons\\" .. a.icon end
    return t or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- GI-253：「(暂译)」以前是文件加载时拼好的简体字面量，繁体端不转 → 用到时再过 ns.TD（设置里切繁體也跟着换）
local function trTag(x) return (ns.zh and x.tr) and (" |cff777777" .. ns.TD("(暂译)") .. "|r") or "" end

-- 一行：{ k = "h" | "sub" | "p" | "step" | "ab" | "item" | "gap", text, icon, spell, item, tip, anchor }
local function lines(g)
    local L = {}
    local function add(e) L[#L + 1] = e; return e end
    add({ k = "p", text = "|cffff9966" .. T(g.status) .. "|r" })
    add({ k = "p", text = T(g.intro) })
    -- 钥匙
    add({ k = "h", text = ns.L("钥匙：", "Key: ") .. N(g.key), anchor = "key", item = g.key.id, icon = "Interface\\Icons\\INV_Misc_Key_10" })
    add({ k = "p", text = T(g.key.note) })
    for _, e in ipairs(g.entry or {}) do
        local side = e.side == "A" and ("|cff6fa8ff" .. ns.L("联盟", "Alliance") .. "|r") or ("|cffff7a6b" .. ns.L("部落", "Horde") .. "|r")
        local qs = {}
        for _, q in ipairs(e.quests or {}) do qs[#qs + 1] = "|cffffd100" .. N(q) .. "|r" .. trTag(q) end
        add({ k = "sub", text = side .. "  " .. table.concat(qs, ns.L(" → ", " -> ")) })
        for i, s in ipairs(e.steps or {}) do add({ k = "step", text = i .. ". " .. T(s) }) end
    end
    add({ k = "p", text = "|cffaaaaaa" .. T(g.entryNote) .. "|r" })
    -- 隐藏首领
    local h = g.hidden
    add({ k = "h", text = ns.L("隐藏首领：", "Hidden boss: ") .. N(h), anchor = "hidden", icon = "Interface\\Icons\\INV_Misc_Book_07" })
    for _, it in ipairs(h.items or {}) do add({ k = "item", text = "|cff1eff00" .. N(it) .. "|r", item = it.id }) end
    for i, s in ipairs(h.steps or {}) do add({ k = "step", text = i .. ". " .. T(s) }) end
    add({ k = "p", text = "|cffaaaaaa" .. T(h.note) .. "|r" })
    -- 首领
    add({ k = "h", text = string.format(ns.L("%d 个首领逐个打", "The %d bosses"), #(g.bosses or {})), anchor = "bosses", icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" })
    for bi, b in ipairs(g.bosses or {}) do
        add({ k = "sub", text = "|cffffd100" .. bi .. ". " .. N(b) .. "|r" .. trTag(b)
            .. (b.hidden and ("  |cffe8b04a" .. ns.L("隐藏", "Hidden") .. "|r") or "") .. "  |cff888888" .. T(b.where) .. "|r", anchor = "b" .. bi })
        for _, t in ipairs(b.tips or {}) do add({ k = "step", text = "· " .. T(t) }) end
        for _, a in ipairs(b.ab or {}) do
            local fl = ns.zh and a.flags or a.flagsEn or {}
            add({ k = "ab", text = "|cffffffff" .. N(a) .. "|r" .. ((a.cast or 0) > 0 and ("  |cff888888" .. string.format(ns.L("施法 %s 秒", "%ss cast"), tostring(a.cast)) .. "|r") or "")
                .. (#fl > 0 and ("  |cffc4aef0" .. ns.TD(table.concat(fl, " ")) .. "|r") or "") .. "\n|cffcccccc" .. T(a.tip) .. "|r",
                icon = spellIcon(a), spell = (a.spell or 0) > 0 and a.spell or nil, tip = T(a.tip), name = N(a) })
        end
        if #(b.drops or {}) > 0 then
            local ds = {}
            for _, d in ipairs(b.drops) do ds[#ds + 1] = N(d) .. (d.p and (" " .. d.p .. "%") or "") end
            add({ k = "step", text = "|cff888888" .. ns.L("掉落：", "Drops: ") .. table.concat(ds, ns.L("、", ", ")) .. "|r" })
        end
    end
    -- 套装
    for _, s in ipairs(g.sets or {}) do
        add({ k = "h", text = ns.L("套装：", "Set: ") .. N(s), anchor = "set", icon = "Interface\\Icons\\INV_Chest_Cloth_05" })
        for _, p in ipairs(s.pieces or {}) do
            add({ k = "item", text = "|cff0070dd" .. N(p) .. "|r  |cff888888" .. ns.EnSafe(ns.L(p.from or "", p.fromEn or "")) .. "|r", item = p.id })
        end
        for _, x in ipairs(s.bonus or {}) do add({ k = "step", text = "|cff40ff40(" .. x.k .. ") " .. ns.L("套装：", "Set: ") .. ns.EnSafe(ns.L(x.t or "", x.tEn or "")) .. "|r" }) end
    end
    -- 营地蓝图
    if #(g.bp or {}) > 0 then
        add({ k = "h", text = ns.L("营地蓝图", "Camp blueprints"), anchor = "bp", icon = "Interface\\Icons\\INV_Scroll_03" })
        for _, p in ipairs(g.bp) do
            add({ k = "item", text = "|cff1eff00" .. N(p) .. "|r  |cff888888" .. ns.EnSafe(ns.L(p.from or "", p.fromEn or ""))
                .. (p.p and (ns.L("  测试服约 ", "  beta ~") .. p.p .. "%") or "") .. "|r", item = p.id })
        end
    end
    for _, n in ipairs(g.notes or {}) do add({ k = "p", text = "|cffaaaaaa· " .. T(n) .. "|r" }) end
    return L
end
ns._DungeonGuideLines = lines   -- 测试用

local function rowTip(r)
    local e = r.e
    if not e then return end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    if e.spell and GameTooltip.SetSpellByID then
        pcall(GameTooltip.SetSpellByID, GameTooltip, e.spell)
        if e.tip and e.tip ~= "" then GameTooltip:AddLine(" "); GameTooltip:AddLine(e.tip, 1, 0.82, 0, true) end
    elseif e.item and GameTooltip.SetItemByID then
        pcall(GameTooltip.SetItemByID, GameTooltip, e.item)
        GameTooltip:AddLine(ns.L("Shift 点击：发到聊天", "Shift-click: link in chat"), 0.6, 0.6, 0.6)
    else
        return
    end
    GameTooltip:Show()
end

local function build(parent)
    local f = CreateFrame("Frame", "GearInsightForeverDGPop", parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -40)
    f:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    f:SetFrameLevel((parent:GetFrameLevel() or 1) + 30)
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.04, 0.07, 0.97)
    end
    local solid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    solid:SetPoint("TOPLEFT", 4, -4); solid:SetPoint("BOTTOMRIGHT", -4, 4); solid:SetColorTexture(0.05, 0.05, 0.08, 1)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 14, -12); f.title:SetPoint("RIGHT", -40, 0); f.title:SetJustifyH("LEFT"); f.title:SetWordWrap(false)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)   -- 战斗中也能关（同副本任务弹框）
    -- 跳转条：钥匙 / 隐藏首领 / 首领 / 套装 / 蓝图
    f.nav = {}
    local NAV = { { "key", "钥匙", "Key" }, { "hidden", "隐藏首领", "Hidden boss" }, { "bosses", "首领", "Bosses" }, { "set", "套装", "Set" }, { "bp", "蓝图", "Blueprints" } }
    local prev
    for i, n in ipairs(NAV) do
        local b = ns.Button(f, ns.L(n[2], n[3]), ns.zh and 66 or 84, 20, function()
            local y = f.anchors and f.anchors[n[1]]
            if y and f.sf.SetVerticalScroll then f.sf:SetVerticalScroll(y) end
        end)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 14, -36) end
        b.key = n[1]
        f.nav[i] = b
        prev = b
    end
    local sf, c = ns.Scroll(f, 10, -62, W + 10, 352)
    f.sf, f.child, f.rows = sf, c, {}
    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", 14, 8); f.foot:SetPoint("RIGHT", -14, 0); f.foot:SetJustifyH("LEFT"); f.foot:SetWordWrap(false)
    f.foot:SetText(ns.L("技能名取自客户端 · 打法为测试服实测整理 · 标「暂译」的名字以游戏内为准 · 悬停看技能 / 物品", "Spell names from the client - tactics from beta runs - hover for spells / items"))
    f:Hide()
    return f
end

local function getRow(i)
    local r = pop.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, pop.child)
    r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(22, 22); r.ic:SetPoint("TOPLEFT", 2, -2)
    r.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.t:SetJustifyH("LEFT"); r.t:SetJustifyV("TOP"); r.t:SetWordWrap(true)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.05)
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
        local e = self.e
        if e and e.item and ns.ItemModClick then ns.ItemModClick(e.item, nil) end
    end)
    pop.rows[i] = r
    return r
end

local FONT = { h = "GameFontNormal", sub = "GameFontNormalSmall", p = "GameFontHighlightSmall", step = "GameFontHighlightSmall",
               ab = "GameFontHighlightSmall", item = "GameFontHighlightSmall" }

function ns.ShowDungeonGuide(g, parent)
    if type(g) ~= "table" then return end
    parent = parent or (ns.ActivePage and ns.ActivePage()) or ns.LootPage
    if not parent then return end
    if not pop or pop:GetParent() ~= parent then
        if pop then pop:Hide() end
        pop = build(parent)
        ns.DGPop = pop   -- 测试 / 调试用
    end
    pop.cur = g
    pop.title:SetText("|cffffd100" .. N(g) .. "|r " .. ns.L("攻略", "guide") .. "  |cff888888" .. ns.EnSafe(ns.L("等级 ", "Level ") .. (g.lv or "")) .. "|r")
    for _, r in ipairs(pop.rows) do r:Hide(); r.e = nil end
    pop.anchors = {}
    local y = 0
    for i, e in ipairs(lines(g)) do
        local r = getRow(i)
        r.e = e
        local hasIc = e.icon ~= nil
        r.ic:SetShown(hasIc)
        if hasIc then r.ic:SetTexture(e.icon) end
        local indent = (e.k == "step" or e.k == "item" or e.k == "ab") and 14 or 0
        local x = indent + (hasIc and 28 or 2)
        r.t:SetFontObject(FONT[e.k] or "GameFontHighlightSmall")
        r.t:ClearAllPoints(); r.t:SetPoint("TOPLEFT", x, (e.k == "h") and -6 or -3); r.t:SetWidth(W - x - 8)
        r.ic:ClearAllPoints(); r.ic:SetPoint("TOPLEFT", indent + 2, -2)
        r.t:SetText(e.text or "")
        -- 高度：真实换行高度；测试桩 / 未布局时按字数估（中文约 46 字一行）
        local h = r.t.GetStringHeight and r.t:GetStringHeight()
        if type(h) ~= "number" or h <= 0 or h > 400 then
            local n = 0
            for _ in tostring(e.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
            local lines_ = 1
            for _ in tostring(e.text or ""):gmatch("\n") do lines_ = lines_ + 1 end
            h = 13 * (math.ceil(n / 46) + lines_ - 1)
        end
        local rh = math.max(hasIc and 26 or 14, math.ceil(h) + ((e.k == "h") and 10 or 6))
        if e.k == "h" and i > 1 then y = y - 6 end
        if e.anchor then pop.anchors[e.anchor] = -y end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", pop.child, "RIGHT", -4, 0); r:SetHeight(rh)
        r:Show()
        y = y - rh - 1
    end
    for _, b in ipairs(pop.nav) do b:SetShown(pop.anchors[b.key] ~= nil) end
    pop.child:SetHeight(-y + 6)
    if pop.sf.SetVerticalScroll then pop.sf:SetVerticalScroll(0) end
    pop:Show()
end
