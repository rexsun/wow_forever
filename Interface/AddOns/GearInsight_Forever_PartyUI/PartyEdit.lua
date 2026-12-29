-- HOLD：队长分配 · 改一条（设计稿 docs/forever/party-status-design.md 第 5 节）：点负责人 / 给谁 / 方案模板 → 下拉菜单（内核 ns.PopMenu）
--   负责人：会这个 BUFF 的人（PP.Providers），带职业色；一个都认不出来时列同职业的人
--   给谁：全队 · 按职责（坦克 / 治疗 / 近战 / 有蓝）· 按职业 · 团队按小队 · 指定人名（灵魂石优先置顶牧师/德鲁伊）
--   加一条：全目录（常规 BUFF / 暗影防护 / 圣骑祝福 / 圣骑光环 / 术士诅咒 / 灵魂石）
--   方案模板：一键保存当前团本分配方案 / 读取 / 删除（存 ns.db.party.tpls）
-- ⛔ 只改草稿（UI.draft），不下发、不说话
local _, ns = ...; ns = _G.GearInsightForever or ns
local PP, UI, B = ns and ns.PartyPlan, ns and ns.PartyUI, ns and ns.BuffCheck
if not (PP and UI and B) or UI.PickWho then return end
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function clsColor(c, txt)
    local h = c and UI.CLS_HEX and UI.CLS_HEX[c]
    return h and ("|cff" .. h .. txt .. "|r") or txt
end

local function entry(i) return UI.CanEdit() and UI.draft and UI.draft.a[i] or nil end
local function changed(e) e.m = 1; UI.Dirty() end
function UI.WhoItems(e)
    local s, roster, items = PP.BYK[e.s], UI.Roster(), {}
    if not s then return items end
    local list = PP.Providers(s, roster)
    if #list == 0 then
        for _, m in ipairs(roster) do if m.cls == s.cls then list[#list + 1] = m end end
    end
    for _, m in ipairs(list) do
        local off = (m.online == false) and (" |cffff4d40" .. L("(掉线)", "(off)") .. "|r") or ""
        local grp = roster.raid and (" |cff94a3b8" .. (m.g or 1) .. L("队", "G") .. "|r") or ""
        items[#items + 1] = { text = (m.name == e.who and "|cff4ade80√|r " or "   ") .. clsColor(m.cls, m.name) .. grp .. off,
            fn = function() e.who = m.name; changed(e) end }
    end
    return items
end
-- 目标里加 / 去掉一项（kind = "c" / "g" / "r" / "n"）；去光了 = 全队
function UI.ToggleTo(to, kind, v)
    local k, list = tostring(to):match("^(%a):(.*)$")
    local out, had = {}, false
    if k == kind then
        for x in list:gmatch("[^,]+") do
            if x == v then had = true else out[#out + 1] = x end
        end
    end
    if not had then out[#out + 1] = v end
    if #out == 0 then return "*" end
    if kind == "g" then table.sort(out, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end) end
    return kind .. ":" .. table.concat(out, ",")
end
function UI.ToItems(e)
    local roster, items = UI.Roster(), {}
    local s = PP.BYK[e.s]
    -- 诅咒 / 光环：固定目标（全程首领 / 本小队 / 全团）
    if s and (s.boss or s.selfOnly) then
        items[#items + 1] = { text = "|cff4ade80√|r " .. PP.ToText("*", false, e.s), fn = function() e.to = "*"; changed(e) end }
        return items
    end
    -- 灵魂石：直接按人名点选（优先置顶牧师 / 德鲁伊，提示避开萨满 / 圣骑）
    if s and s.ss then
        local ordered = {}
        local function pri(m)
            if m.cls == "PRIEST" then return 1 end
            if m.cls == "DRUID" then return 2 end
            if m.cls == "PALADIN" or m.cls == "SHAMAN" then return 9 end
            return 5
        end
        for _, m in ipairs(roster) do ordered[#ordered + 1] = m end
        table.sort(ordered, function(a, b)
            local pa, pb = pri(a), pri(b)
            if pa ~= pb then return pa < pb end
            return a.name < b.name
        end)
        for _, m in ipairs(ordered) do
            local sel = (e.to == "n:" .. m.name)
            local tag = (m.cls == "PRIEST" or m.cls == "DRUID") and (" |cff4ade80" .. L("推荐", "rec") .. "|r")
                or ((m.cls == "SHAMAN" or m.cls == "PALADIN") and (" |cff94a3b8" .. L("有自保/复生", "self-res") .. "|r") or "")
            items[#items + 1] = { text = (sel and "|cff4ade80√|r " or "   ") .. clsColor(m.cls, m.name) .. " |cff94a3b8" .. PP.ClsName(m.cls) .. "|r" .. tag,
                fn = function() e.to = "n:" .. m.name; changed(e) end }
        end
        return items
    end
    local function on(kind, v)
        if e.to == "*" then return false end
        local k, list = tostring(e.to):match("^(%a):(.*)$")
        if k ~= kind then return false end
        for x in list:gmatch("[^,]+") do if x == v then return true end end
        return false
    end
    items[#items + 1] = { text = (e.to == "*" and "|cff4ade80√|r " or "   ") .. L("全队 / 全团", "Everyone"), fn = function() e.to = "*"; changed(e) end }
    local present, groups = {}, {}
    for _, m in ipairs(roster) do
        if m.cls then present[m.cls] = true end
        groups[m.g or 1] = true
    end
    -- 按职责（r:tank / healer / melee / mana）
    for _, r0 in ipairs({
        { "tank", L("职责：坦克", "Role: Tanks") },
        { "healer", L("职责：治疗", "Role: Healers") },
        { "melee", L("职责：近战物理", "Role: Melee") },
        { "mana", L("职责：有蓝职业", "Role: Mana users") },
    }) do
        items[#items + 1] = { text = (on("r", r0[1]) and "|cff4ade80√|r " or "   ") .. "|cfffbbf24" .. r0[2] .. "|r",
            fn = function() e.to = UI.ToggleTo(e.to, "r", r0[1]); changed(e) end }
    end
    -- 按职业
    for _, c in ipairs(PP.CLASSES) do
        if present[c] and (not s or not s.t or B.Useful(s, c)) then
            items[#items + 1] = { text = (on("c", c) and "|cff4ade80√|r " or "   ") .. clsColor(c, PP.ClsName(c)),
                fn = function() e.to = UI.ToggleTo(e.to, "c", c); changed(e) end }
        end
    end
    -- 团队按小队
    if roster.raid then
        for g = 1, 8 do
            if groups[g] then
                items[#items + 1] = { text = (on("g", tostring(g)) and "|cff4ade80√|r " or "   ") .. string.format(L("%d 队", "Group %d"), g),
                    fn = function() e.to = UI.ToggleTo(e.to, "g", tostring(g)); changed(e) end }
            end
        end
    end
    -- 按指定队员（n:，适合单给坦克/指定人）
    local nAdded = 0
    for _, m in ipairs(roster) do
        if (not s or not s.t or B.Useful(s, m.cls)) and nAdded < 12 then
            nAdded = nAdded + 1
            items[#items + 1] = { text = (on("n", m.name) and "|cff4ade80√|r " or "   ") .. L("指定：", "Only: ") .. clsColor(m.cls, m.name),
                fn = function() e.to = UI.ToggleTo(e.to, "n", m.name); changed(e) end }
        end
    end
    return items
end
function UI.PickWho(anchor, i)
    local e = entry(i)
    if not (e and ns.PopMenu) then return end
    local items = UI.WhoItems(e)
    if #items == 0 then ns.Print(L("队里没有能给这个 BUFF 的人", "Nobody in the group can cast this")); return end
    ns.PopMenu(anchor, PP.SvcName(e.s) .. L("：谁负责", ": who"), items)
end
function UI.PickTo(anchor, i)
    local e = entry(i)
    if not (e and ns.PopMenu) then return end
    ns.PopMenu(anchor, PP.SvcName(e.s) .. L("：给谁（点一下加 / 再点去掉）", ": for whom (click to toggle)"), UI.ToItems(e))
end
local function svcIcon(s)
    if not (s and s.sid) then return "" end
    local ok, tex = pcall((C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture, s.sid)
    return (ok and tex) and ("|T" .. tex .. ":13:13:0:0:64:64:5:59:5:59|t ") or ""
end
function UI.AddItems()
    local roster, items = UI.Roster(), {}
    for _, s in ipairs(PP.SVC) do
        local p = PP.Providers(s, roster)
        if #p > 0 then
            local defTo = "*"
            if s.ss then
                for _, m in ipairs(roster) do if m.cls == "PRIEST" or m.cls == "DRUID" then defTo = "n:" .. m.name; break end end
            end
            items[#items + 1] = { text = svcIcon(s) .. PP.SvcName(s.k) .. "  " .. clsColor(p[1].cls, p[1].name), fn = function()
                UI.draft.a[#UI.draft.a + 1] = { s = s.k, who = p[1].name, to = defTo, m = 1 }
                UI.Dirty()
            end }
        end
    end
    return items
end
function UI.AddEntry(anchor)
    if not (UI.CanEdit() and ns.PopMenu) then return end
    local items = UI.AddItems()
    if #items == 0 then ns.Print(L("队里没有能给 BUFF / 光环 / 诅咒的职业", "Nobody in the group can cast buffs/auras/curses")); return end
    ns.PopMenu(anchor, L("加一条：常规 BUFF / 光环 / 诅咒 / 灵魂石", "Add: Buff / Aura / Curse / Soulstone"), items)
end

-- ---------- 方案模板菜单（一键保存当前副本方案 / 读取 / 删除）----------
function UI.TplItems()
    local items, tpls = {}, PP.Templates and PP.Templates() or {}
    local zone = PP.Ask(GetRealZoneText) or PP.Ask(GetZoneText) or ""
    zone = type(zone) == "string" and zone ~= "" and zone or L("默认团本方案", "Default Raid Plan")
    if UI.CanEdit() and UI.draft and UI.draft.a and #UI.draft.a > 0 then
        items[#items + 1] = { text = "|cff4ade80+ " .. string.format(L("保存当前方案为「%s」", "Save current as '%s'"), zone) .. "|r",
            fn = function()
                if PP.SaveTemplate(zone, UI.draft) then
                    UI.draft.tpl = zone
                    ns.Print(string.format(L("已保存团本分配方案「%s」（%d 条）", "Saved raid plan '%s' (%d entries)"), zone, #UI.draft.a))
                    UI.Refresh()
                end
            end }
    end
    local names = {}
    for k in pairs(tpls) do names[#names + 1] = k end
    table.sort(names)
    for _, nm in ipairs(names) do
        local cnt = (tpls[nm] and tpls[nm].a) and #tpls[nm].a or 0
        if UI.CanEdit() then
            items[#items + 1] = { text = string.format(L("读取「%s」（%d 条）", "Load '%s' (%d)"), nm, cnt), fn = function()
                local loaded = PP.LoadTemplate(nm)
                if loaded then
                    UI.draft = loaded
                    UI.Dirty()
                    ns.Print(string.format(L("已载入方案「%s」，核对后点「下发」生效", "Loaded '%s'; click Send to apply"), nm))
                end
            end }
            items[#items + 1] = { text = "   |cfffb7185" .. string.format(L("删除「%s」", "Delete '%s'"), nm) .. "|r", fn = function()
                PP.DeleteTemplate(nm)
                ns.Print(string.format(L("已删除方案「%s」", "Deleted '%s'"), nm))
                UI.Refresh()
            end }
        end
    end
    if #items == 0 then
        items[1] = { text = "|cff94a3b8" .. L("暂无已保存方案（先出建议再保存）", "No saved templates yet") .. "|r", fn = function() end }
    end
    return items
end
function UI.TplMenu(anchor)
    if not ns.PopMenu then return end
    ns.PopMenu(anchor, L("团本分配方案模板", "Raid Assignment Templates"), UI.TplItems())
end
