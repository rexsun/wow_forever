-- 副本导航 · 掉落点击展开 + 正文精简（11-18 用户「掉落要能点击查看的」「掉落的视图点击展开」「字太多没必要」，HOLD）
--   主插件 DungeonNav.lua 第一次刷新面板时调 ns.DnavLootAttach(面板)（InfoStub.lua 的外壳 → 这里按需加载，主插件登录内存不涨）：
--     · 正文里「掉落」那一行换成一个可点的按钮「掉落 ▸ 前三件…（N 件）」，点了在面板右边展开掉落视图，再点收起
--     · 掉落视图：这个首领的每件掉落 —— 图标 / 名字（品质色）/ 部位；悬停 = 游戏物品提示（GameTooltip:SetItemByID）；
--       Shift + 点击 = 把物品链接放进聊天输入框（ChatEdit_InsertLink，玩家自己按回车）；Ctrl + 点击 = 试穿（DressUpItemLink）
--       第一步的「其他掉落（稀有 / 宝箱）」挪到视图最下面
--     · 数据：主插件常驻的掉落索引 ns.LootIdx（物品 ID → 副本序号 × 1000 + 首领序号），按副本名 / 首领中英文名对上；
--       正文里写了名字、索引里找不到 ID 的 → 用 ns.LootIdx.zh（物品中文名）反查，查不到只显示文字（不能悬停 / 链接）
--     · 正文精简：在副本里（不是预览）不再列「怎么去副本」的阵营路线和「入口：…」；地图开着时不再列「地图 N 号点：在上一个首领的…边」（图上看得到）
--   ⛔ 只改我们自己的表字段（DN.StepBody / DN.AfterText），不碰暴雪全局；物品信息没缓存好时等 GET_ITEM_INFO_RECEIVED 再刷新
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local function TW(s) if type(s) ~= "string" then return s end if ns.TD then return ns.TD(s) end return s end

local LV = {}
ns.DnavLoot = LV

local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if r[1] then return unpack(r, 2) end
    return nil
end

-- ---------- 数据（纯计算，离线测试直接调） ----------
-- 正文 loot 串「名字（部位） · 名字（部位） · …」→ { { n = 名字, slot = 部位 }, … }
function LV.ParseLoot(str)
    local out = {}
    if type(str) ~= "string" then return out end
    for part in (str .. " · "):gmatch("(.-) · ") do
        part = part:gsub("^%s+", ""):gsub("%s+$", "")
        if part ~= "" then
            local n, slot = part:match("^(.-)（(.-)）$")
            out[#out + 1] = { n = n or part, slot = slot }
        end
    end
    return out
end

-- 副本序号 / 首领序号（ns.LootIdx.d 里）：副本按中 / 英文名，首领按中文名 / 英文别名
function LV.FindBoss(d, s)
    local LI = ns.LootIdx
    if not (LI and LI.d and d and s) then return nil end
    local names = {}
    for _, n in ipairs(d.names or {}) do names[n] = true end
    if d.name then names[d.name] = true end
    for di, dd in ipairs(LI.d) do
        if names[dd[1]] or names[dd[2]] then
            local want = { [s.boss or ""] = true, [s.title or ""] = true }
            for _, a in ipairs(s.alias or {}) do want[a] = true end
            for bi, b in ipairs(dd[3] or {}) do
                if want[b[1]] or want[b[2]] then return di, bi end
            end
            return di, nil
        end
    end
    return nil
end

-- 名字 → 物品 ID（ns.LootIdx.zh 反查，第一次用时建表）
function LV.IdByName(n)
    local LI = ns.LootIdx
    if not (LI and LI.zh) then return nil end
    if not LV._rev then
        LV._rev = {}
        for id, nm in pairs(LI.zh) do if LV._rev[nm] == nil or id < LV._rev[nm] then LV._rev[nm] = id end end
    end
    return LV._rev[n]
end

-- 这个首领的掉落：{ { id = 物品ID 或 nil, n = 名字, slot = 正文里的部位 }, … }；正文里列的排前面（按正文顺序），其余按 ID
function LV.Items(d, s)
    local out, seen = {}, {}
    local parsed = LV.ParseLoot(s and s.loot)
    local di, bi = LV.FindBoss(d, s)
    local LI = ns.LootIdx
    local mine = {}
    if di and bi and LI and LI.it then
        if not LV._byKey then   -- 第一次用时按「副本 × 1000 + 首领」分好组（之后每次刷新不再扫整张索引）
            LV._byKey = {}
            for id, v in pairs(LI.it) do
                local t = LV._byKey[v]; if not t then t = {}; LV._byKey[v] = t end
                t[#t + 1] = id
            end
            for _, t in pairs(LV._byKey) do table.sort(t) end
        end
        mine = LV._byKey[di * 1000 + bi] or {}
    end
    local byName = {}
    for _, id in ipairs(mine) do local nm = LI.zh and LI.zh[id]; if nm then byName[nm] = id end end
    for _, p in ipairs(parsed) do
        local id = byName[p.n] or LV.IdByName(p.n)
        if id and seen[id] then id = nil end
        if id then seen[id] = true end
        out[#out + 1] = { id = id, n = p.n, slot = p.slot }
    end
    for _, id in ipairs(mine) do
        if not seen[id] then
            seen[id] = true
            out[#out + 1] = { id = id, n = (LI.zh and LI.zh[id]) or nil }
        end
    end
    return out
end

-- 正文精简：返回过滤后的 route（在副本里去掉阵营路线 / 入口；地图开着去掉「地图 N 号点」）
function LV.TrimRoute(route, inDungeon, mapOn)
    local o = {}
    for _, t in ipairs(route or {}) do
        local keep = true
        if type(t) == "table" then
            if inDungeon and t.s then keep = false end
        elseif type(t) == "string" then
            if inDungeon and t:find("^入口") then keep = false end
            if mapOn and t:find("^地图 %d+ 号点") then keep = false end
        end
        if keep then o[#o + 1] = t end
    end
    return o
end

-- ---------- 物品信息 ----------
local function info(id)
    if not id then return nil end
    local gi = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
    local name, link, q, _, _, _, _, _, loc, icon = call(gi, id)
    if not icon then
        local gii = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
        local _, _, _, loc2, icon2 = call(gii, id)
        icon, loc = icon or icon2, loc or loc2
    end
    if ns.Secret and (ns.Secret(name) or ns.Secret(link)) then name, link = nil, nil end
    return name, link, q, loc, icon
end

local function qcolor(q)
    local t = rawget(_G, "ITEM_QUALITY_COLORS")
    local c = t and q and t[q]
    if c and c.hex then return c.hex end
    if c and c.r then return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
    return "|cffffffff"
end

-- ---------- 掉落视图 ----------
function LV.Build(panel)
    if LV.view then return LV.view end
    local v = CreateFrame("Frame", nil, panel, BackdropTemplateMixin and "BackdropTemplate" or nil)
    v:SetSize(250, 60)
    v:SetFrameStrata("HIGH")
    v:SetPoint("TOPLEFT", panel, "TOPRIGHT", 4, 0)
    if v.SetBackdrop then
        pcall(v.SetBackdrop, v, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        pcall(v.SetBackdropColor, v, 0.05, 0.06, 0.08, 0.95); pcall(v.SetBackdropBorderColor, v, 0.64, 0.21, 0.93, 0.9)
    end
    v.title = v:CreateFontString(nil, "OVERLAY", "GameFontNormal"); v.title:SetPoint("TOPLEFT", 8, -7); v.title:SetWidth(210); v.title:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, v, "UIPanelCloseButton"); close:SetSize(20, 20); close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() LV.Hide() end)
    v.hint = v:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); v.hint:SetJustifyH("LEFT"); v.hint:SetWidth(234)
    v.more = v:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); v.more:SetJustifyH("LEFT"); v.more:SetWidth(234)
    v.rows = {}
    v:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    v:SetScript("OnEvent", function(self) if self:IsShown() then LV.Fill() end end)
    v:Hide()
    LV.view = v
    return v
end

local function row(v, j)
    local r = v.rows[j]
    if r then return r end
    r = CreateFrame("Button", nil, v)
    -- 11-21 用户截图「UI优化下」：图标 20 高塞两行小字 → 名字和部位叠在一起；行高 30、图标 26，名字 / 部位各占一行、不折行
    r:SetSize(234, 30)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(26, 26); r.icon:SetPoint("LEFT", 0, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, -1); r.name:SetWidth(200); r.name:SetJustifyH("LEFT")
    r.slot = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); r.slot:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 6, 1); r.slot:SetWidth(200); r.slot:SetJustifyH("LEFT")
    if r.name.SetWordWrap then r.name:SetWordWrap(false); r.slot:SetWordWrap(false) end
    r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); call(r.hl.SetColorTexture, r.hl, 1, 1, 1, 0.08)
    r:SetScript("OnEnter", function(self) LV.RowEnter(self) end)
    r:SetScript("OnLeave", function() local tt = rawget(_G, "GameTooltip"); if tt then call(tt.Hide, tt) end end)
    r:SetScript("OnClick", function(self) LV.RowClick(self) end)
    v.rows[j] = r
    return r
end

function LV.RowEnter(r)
    local tt = rawget(_G, "GameTooltip")
    if not tt then return end
    call(tt.SetOwner, tt, r, "ANCHOR_RIGHT")
    if r.id and tt.SetItemByID then
        call(tt.SetItemByID, tt, r.id)
    else
        call(tt.SetText, tt, TW(r.n or "?"), 1, 1, 1, 1, true)
        call(tt.AddLine, tt, L("没有物品 ID，只能看名字", "No item ID; name only"), 0.6, 0.6, 0.6, true)
    end
    call(tt.AddLine, tt, L("Shift + 点击：发到聊天框　Ctrl + 点击：试穿", "Shift-click: link to chat, Ctrl-click: dress up"), 0.5, 0.8, 1, true)
    call(tt.Show, tt)
end

-- Shift = 链接进聊天输入框（标准写法，玩家自己按回车）；Ctrl = 试穿
function LV.RowClick(r)
    if not r.id then return end
    local _, link = info(r.id)
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    local ctrl = IsControlKeyDown and IsControlKeyDown()
    if shift and link then
        local ins = rawget(_G, "ChatEdit_InsertLink")
        if not (ins and call(ins, link)) then
            local open = rawget(_G, "ChatFrame_OpenChat")
            if open then call(open, link) end
        end
        LV.lastLink = link
    elseif ctrl then
        local du = rawget(_G, "DressUpItemLink")
        if du then call(du, link or ("item:" .. r.id)) end
        LV.lastDress = link or ("item:" .. r.id)
    end
end

function LV.Fill()
    local v = LV.view
    local st = LV.cur
    if not (v and st) then return end
    local items = LV.Items(st.d, st.s)
    v.title:SetText(TW(L("掉落 · ", "Loot - ") .. (st.s.boss or st.s.title or "")))
    local y = -28
    for j, it in ipairs(items) do
        local r = row(v, j)
        local name, _, q, loc, icon = info(it.id)
        r.id, r.n = it.id, it.n or name
        r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        r.name:SetText(qcolor(q) .. TW(it.n or name or ("#" .. tostring(it.id))) .. "|r")
        local slot = it.slot or (loc and loc ~= "" and rawget(_G, loc)) or ""
        r.slot:SetText(TW(slot))
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 8, y)
        r:Show()
        y = y - 32
    end
    for j = #items + 1, #v.rows do v.rows[j]:Hide() end
    if #items == 0 then
        v.hint:SetText(L("这个首领没有掉落数据", "No loot data for this boss"))
    else
        v.hint:SetText(L("悬停看属性　Shift + 点击发聊天　Ctrl + 点击试穿", "Hover for stats, Shift-click to link, Ctrl-click to dress up"))
    end
    -- 说明折成两行时按实际高度留位（原来写死 16 → 第二行掉到框外）
    v.hint:ClearAllPoints(); v.hint:SetPoint("TOPLEFT", 8, y - 2)
    y = y - 4 - math.max(12, (v.hint.GetStringHeight and tonumber(v.hint:GetStringHeight())) or 12)
    local more = (st.c == 1 and type(st.d.more) == "string" and st.d.more ~= "") and st.d.more or nil
    if more then
        v.more:SetText(TW(L("其他掉落（稀有 / 宝箱等）：", "Other loot (rares / chests): ") .. more))
        v.more:ClearAllPoints(); v.more:SetPoint("TOPLEFT", 8, y - 2); v.more:Show()
        y = y - 4 - ((v.more.GetStringHeight and tonumber(v.more:GetStringHeight())) or 24)
    else
        v.more:Hide()
    end
    v:SetHeight(-y + 8)
    v.items = items
end

function LV.Show(d, s, c)
    local v = LV.Build(LV.panel)
    LV.cur = { d = d, s = s, c = c, key = tostring(d.iid) .. ":" .. tostring(c) }
    v:Show()
    LV.Fill()
end
function LV.Hide()
    if LV.view then LV.view:Hide() end
    LV.cur = nil
end
function LV.Toggle(d, s, c)
    local key = tostring(d.iid) .. ":" .. tostring(c)
    if LV.view and LV.view:IsShown() and LV.cur and LV.cur.key == key then LV.Hide() else LV.Show(d, s, c) end
end

-- 面板正文下面的「掉落 ▸ …」按钮；返回新的 y（主插件 DungeonNav.Refresh 调）
function LV.AfterText(f, cs, d, c, y)
    local b = rawget(f, "lootBtn")
    local items = (cs and d) and LV.Items(d, cs) or {}
    if #items == 0 then
        if b then b:Hide() end
        if LV.view and LV.view:IsShown() then LV.Hide() end
        return y
    end
    if not b then
        b = CreateFrame("Button", nil, f.body or f)
        b:SetHeight(16)
        b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.t:SetPoint("LEFT", 0, 0); b.t:SetJustifyH("LEFT")
        if b.t.SetWordWrap then b.t:SetWordWrap(false) end
        b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); call(b.hl.SetColorTexture, b.hl, 0.64, 0.21, 0.93, 0.15)
        b:SetScript("OnClick", function(self) if self.d then LV.Toggle(self.d, self.s, self.c) end end)
        b:SetScript("OnEnter", function(self)
            local tt = rawget(_G, "GameTooltip")
            if not tt then return end
            call(tt.SetOwner, tt, self, "ANCHOR_RIGHT")
            call(tt.SetText, tt, L("点击展开 / 收起掉落", "Click to show / hide loot"), 1, 0.82, 0, 1, true)
            call(tt.Show, tt)
        end)
        b:SetScript("OnLeave", function() local tt = rawget(_G, "GameTooltip"); if tt then call(tt.Hide, tt) end end)
        f.lootBtn = b
    end
    local w = ((rawget(f, "curW") or 440) - 16)
    b:SetWidth(w); b.t:SetWidth(w)
    local names = {}
    for j = 1, math.min(3, #items) do names[j] = items[j].n or ("#" .. tostring(items[j].id)) end
    local open = LV.view and LV.view:IsShown() and LV.cur and LV.cur.key == (tostring(d.iid) .. ":" .. tostring(c))
    -- ⛔ 游戏中文字体不一定有 ▸ / ▾ 这类符号 → 只用文字
    -- 11-21「UI优化下」：件数 / 点击提示放前面（原来放最后，名字一长就被截成「（3 件，…」）
    b.t:SetText("|cffa335ee" .. L("掉落", "Loot") .. "|r|cff8c8c8c" .. string.format(open and L("（%d 件，点击收起）", " (%d, click to hide)") or L("（%d 件，点击展开）", " (%d, click to show)"), #items)
        .. "|r" .. L("：", ": ") .. TW(table.concat(names, " · ")))
    b.d, b.s, b.c = d, cs, c
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y)
    b:Show()
    if LV.view and LV.view:IsShown() and not open then LV.Show(d, cs, c) end   -- 视图开着、换了一步 → 跟着换成新首领
    return y - 20
end

function ns.DnavLootAttach(f)
    local DN = ns.DungeonNav
    if not DN or rawget(DN, "_lootOn") then return end
    DN._lootOn = true
    LV.panel = f
    local orig = DN.StepBody
    -- 面板正文（Refresh 调时带 d）：去掉掉落行 / 其他掉落（挪进按钮和视图）+ 精简路线；地图悬停提示（不带 d）照旧带掉落
    DN.StepBody = function(s, side, d, i)
        if not (d and type(s) == "table") then return orig(s, side, d, i) end
        local inDungeon = not DN.preview
        local mapOn = DN.MapUsable and DN.MapOn and call(DN.MapUsable, d) and call(DN.MapOn, d)
        local loot, route = s.loot, s.route
        local has = #LV.Items(d, s) > 0
        if has then s.loot = nil end
        s.route = LV.TrimRoute(route, inDungeon, mapOn)
        local ok, r = pcall(orig, s, side, has and nil or d, i)
        s.loot, s.route = loot, route
        return ok and r or ""
    end
    DN.AfterText = LV.AfterText
    if f and f.HookScript then f:HookScript("OnHide", function() LV.Hide() end) end
end
