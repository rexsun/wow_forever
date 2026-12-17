-- 12-15 用户「把正式服天赋系统搬过来」「每个BOSS的天赋，可以导入」：「BOSS 天赋」小窗（HOLD，整个子插件按需加载）
--   正式服做法：WCL 天赋库按 BOSS 列顶尖玩家整套天赋、点一行复制导入串。《无限》照搬到 GIF2 配点码：
--   选副本 → 选 BOSS → 本职业某专精在这个 BOSS 的顶尖配点（WCL 官方排行前 N 名里最常用的 1~3 套：使用率 / 人数 / 最好名次），
--   每套：和我当前天赋差几点 ·「设为天赋计划」·「复制配点码」·「在模拟器里看」。
--   12-16 用户「这里把绝对排序写上，就是所有天赋总排序」：每套再写「全职业总排名 #N」= 用这套最好那位在本首领全职业同档里第几名
--   （输出专精按 DPS 混排 / 治疗按 HPS 混排 / 坦克按 DPS 混排；「#N+」= WCL 翻页上限内排不全，只是下限）；标题行写本专精榜首的全职业名次。
--   ⛔《无限》插件不能替玩家点天赋：「导入」= 设成天赋计划（ns.ApplyTalentCode → ns.TalentPlanSet），天赋面板绿框 / 计划小窗按它提示下一点。
--   数据 BossTalData.lua（scripts/gi_forever_boss_talents.py 从 data/forever_boss_talents.json 渲染，三端同一份）；只显示本职业。
--   入口：天赋页右上角「BOSS 天赋」（PageTalent.lua，设置 → 职业 → 天赋「BOSS 天赋」开关，默认开）第一次点才 LoadAddOn 这个子插件。
--   ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local BT = {}
ns.BossTal = BT

local function myClass()
    if ns._ClassKey then return ns._ClassKey() end
    local _, t = UnitClass("player"); t = t or ""
    return t:sub(1, 1) .. t:sub(2):lower()
end

-- ---------------------------------------------------------------- 数据（按职业现解，缓存）
local cache = {}
-- → { pool = { 码正文… }, specs = { { spec, cn, en, tree, role, bosses = { [enc] = { n, low, r1all, r1plus, builds = { { body, n, pct, best, all, plus } } } } } } } 或 nil
--   all / plus = 全职业名次 / 只是下限（12-16；旧数据没有这一列 = nil）
function BT.Parse(cls)
    local D = ns.BossTalData
    if not (cls and type(D) == "table" and type(D.d) == "string") then return nil end
    if cache[cls] ~= nil then return cache[cls] or nil end
    local pool, specs, byKey = {}, {}, {}
    for line in D.d:gmatch("[^\r\n]+") do
        local f = {}
        for v in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
        if f[2] == cls then
            if f[1] == "P" then
                for b in (f[3] or ""):gmatch("[^;]+") do pool[#pool + 1] = b end
            elseif f[1] == "S" then
                local s = { spec = f[3], cn = f[4], en = f[5], tree = tonumber(f[6]) or 1, role = f[7] ~= "" and f[7] or nil, bosses = {} }
                specs[#specs + 1] = s; byKey[f[3]] = s
            elseif f[1] == "B" and byKey[f[3]] then
                local n = tonumber(f[5]) or 0
                local ra, rp = (f[8] or ""):match("^(%d+)(%+?)$")
                local e = { n = n, low = f[6] == "1", builds = {}, r1all = tonumber(ra), r1plus = rp == "+" }
                for it in (f[7] or ""):gmatch("[^;]+") do
                    local i, c, best, all, plus = it:match("^(%d+),(%d+),(%d+),?(%d*)(%+?)$")
                    if i then
                        c = tonumber(c)
                        e.builds[#e.builds + 1] = { body = pool[tonumber(i)], n = c, pct = n > 0 and 100 * c / n or 0, best = tonumber(best),
                            all = tonumber(all), plus = plus == "+" }
                    end
                end
                byKey[f[3]].bosses[tonumber(f[4])] = e
            end
        end
    end
    cache[cls] = #specs > 0 and { pool = pool, specs = specs } or false
    return cache[cls] or nil
end

-- 设置开关（存档 ns.db.ui.bossTalOff = true 表示关；设置项在内核 Settings.lua「bosstal」组）
function BT.Enabled()
    return not (ns.db and type(ns.db.ui) == "table" and ns.db.ui.bossTalOff)
end

local function sel()
    ns.db.ui = ns.db.ui or {}
    local s = ns.db.ui.bossTalSel
    if type(s) ~= "table" then s = {}; ns.db.ui.bossTalSel = s end
    return s
end

-- 默认专精：我投点最多那系对应的专精（同系多个 = 熊猫德取第一个）；没点 → 样本最多的
function BT.DefaultSpec(cls)
    local P = BT.Parse(cls)
    if not P then return nil end
    local mt = (cls == myClass()) and ns.MyMainTree and ns.MyMainTree() or nil
    if mt then for _, s in ipairs(P.specs) do if s.tree == mt then return s end end end
    local best, bn = nil, -1
    for _, s in ipairs(P.specs) do
        local n = 0
        for _, b in pairs(s.bosses) do n = n + b.n end
        if n > bn then best, bn = s, n end
    end
    return best
end

-- 当前配点和这套差多少：add = 还要加的点，extra = 已点但这套里没有的点（要重置）；读不到天赋 → nil
function BT.Diff(cls, body)
    if cls ~= myClass() or not (ns.CurrentTalentCode and ns.ParseTalentCode) then return nil end
    local ok, code = pcall(ns.CurrentTalentCode)
    local cur = ok and code and ns.ParseTalentCode(code)
    local want = ns.ParseTalentCode("GIF2." .. cls .. "." .. tostring(body or ""))
    if not (cur and want) then return nil end
    local add, extra = 0, 0
    for ti, row in ipairs(want.pts) do
        for i, v in ipairs(row) do
            local c = (cur.pts[ti] and cur.pts[ti][i]) or 0
            if v > c then add = add + v - c elseif c > v then extra = extra + c - v end
        end
    end
    return add, extra
end

-- 「设为天赋计划」：和天赋页「按这套逐点学」同一条路（ns.ApplyTalentCode：校验职业 → TalentPlanSet → 计划小窗）
function BT.Import(cls, body)
    local code = "GIF2." .. cls .. "." .. tostring(body or "")
    local ok
    if ns.ApplyTalentCode then
        ok = ns.ApplyTalentCode(code)
    else   -- _Class 没加载（理论上入口在天赋页，不会走到）：只存计划
        local plan, why = ns.ParseTalentCode(code)
        if not plan then ns.Print(why); return false end
        if plan.cls ~= myClass() then return false end
        ns.TalentPlanSet(plan); ok = true
    end
    if ok then
        ns.Print(L("已设为天赋计划：打开游戏天赋面板，按绿框 / 计划小窗提示一点一点加；已经点了别的天赋，先找职业训练师重置天赋再按计划点（插件不能替你点）",
            "Set as your talent plan: open the talent frame and follow the green highlight / plan window; if you already spent points elsewhere, reset at your class trainer first (addons can't spend points for you)"))
    end
    return ok
end

-- ---------------------------------------------------------------- 界面
local W, H, LIST_W, CARD_H = 620, 448, 196, 96
local f
local tipHide = function() GameTooltip:Hide() end

local function txt(parent, font, w)
    local s = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    s:SetJustifyH("LEFT"); if w then s:SetWidth(w) end
    s:SetWordWrap(false)
    return s
end

local function curRaid()
    local D = ns.BossTalData
    local k = sel().raid
    for _, r in ipairs(D.raids or {}) do if r.k == k then return r end end
    return D.raids and D.raids[1]
end

local function curSpec(P)
    local k = sel().spec
    for _, s in ipairs(P.specs) do if s.spec == k then return s end end
    local s = BT.DefaultSpec(myClass())
    return s
end

local function bossName(b) return L(b[2], (b[3] ~= "" and b[3]) or b[2]) end

-- 全职业名次文字：「#37」/「#2000+」
local function rankNo(n, plus) return "#" .. tostring(n) .. (plus and "+" or "") end
local ROLE_TXT = {
    dps = function() return L("输出专精按 DPS 混排", "all DPS specs by DPS") end,
    heal = function() return L("治疗专精按 HPS 混排", "all healers by HPS") end,
    tank = function() return L("坦克专精按 DPS 混排", "all tanks by DPS") end,
}
function BT.RoleText(role) local fn = ROLE_TXT[role or "dps"] or ROLE_TXT.dps; return fn() end

local function curBoss(r, s)
    local enc = sel().enc
    local first
    for _, b in ipairs(r.b) do
        if b[1] == enc then return b end
        if not first and s and s.bosses[b[1]] then first = b end
    end
    return first or r.b[1]
end

local function buildCard(parent, k)
    local c = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(W - LIST_W - 26, CARD_H - 6)
    if c.SetBackdrop then
        pcall(c.SetBackdrop, c, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        if c.SetBackdropColor then c:SetBackdropColor(1, 1, 1, 0.03) end
        if c.SetBackdropBorderColor then c:SetBackdropBorderColor(0.4, 0.4, 0.42, 0.8) end
    end
    c.head = txt(c, "GameFontNormal", W - LIST_W - 46); c.head:SetPoint("TOPLEFT", 10, -8)
    c.l2 = txt(c, "GameFontHighlightSmall", W - LIST_W - 46); c.l2:SetPoint("TOPLEFT", 10, -28)
    c.l3 = txt(c, "GameFontHighlightSmall", W - LIST_W - 46); c.l3:SetPoint("TOPLEFT", 10, -44)
    c.imp = ns.Button(c, L("设为天赋计划", "Set as plan"), 118, 22, function() BT.Import(c.cls, c.body); BT.Refresh() end)
    c.imp:SetPoint("BOTTOMLEFT", 8, 6)
    c.imp:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("设为天赋计划", "Set as talent plan"), 1, 0.82, 0)
        GameTooltip:AddLine(L("《无限》插件不能替你点天赋：导入后游戏天赋面板会用绿框提示下一点，天赋计划小窗显示进度。\n已经点了别的天赋：先找职业训练师重置天赋，再按计划点。",
            "Addons can't spend talent points in Forever: the talent frame highlights the next point in green and the plan window tracks progress.\nAlready spent points elsewhere? Reset at your class trainer first."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c.imp:SetScript("OnLeave", tipHide)
    c.copy = ns.Button(c, L("复制配点码", "Copy code"), 96, 22, function()
        ns.ShowBox(L("配点码", "Build code"), L("Ctrl+C 复制，可以粘到小程序 / 网站「无限 · 天赋模拟」", "Ctrl+C, paste into the site / mini program simulator"),
            "GIF2." .. c.cls .. "." .. c.body)
    end)
    c.copy:SetPoint("LEFT", c.imp, "RIGHT", 4, 0)
    c.sim = ns.Button(c, L("在模拟器里看", "View in planner"), 108, 22, function()
        if ns.LoadWclSim and ns.LoadWclSim(c.cls, c.body, c.label) then
            if ns.CurrentPage and ns.CurrentPage() ~= "talent" and ns.ShowPage then pcall(ns.ShowPage, "talent") end
        end
    end)
    c.sim:SetPoint("LEFT", c.copy, "RIGHT", 4, 0)
    c.sim:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("载入 GI 天赋页的模拟器，看每一点点在哪（不改你的天赋）", "Load into the GI talent planner to see every point (your talents are not changed)"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c.sim:SetScript("OnLeave", tipHide)
    c.planTag = txt(c, "GameFontNormalSmall"); c.planTag:SetPoint("BOTTOMRIGHT", -10, 10)
    -- 鼠标移到卡片上：讲清两个名次的口径
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
        if not self.all then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L("全职业总排名", "Overall rank"), 1, 0.82, 0)
        GameTooltip:AddLine(string.format(L("用这套的人里最好那位，在这个首领全职业排行里第 %s 名（%s；同一角色只算一次）。\n「最好名次」是他在本专精排行里的名次。",
            "The best player using this build ranks %s on this boss across all classes (%s; each character once).\n\"Best rank\" is his rank within this spec."),
            rankNo(self.all, self.plus), BT.RoleText(self.role)), 1, 1, 1, true)
        if self.plus then
            GameTooltip:AddLine(L("「+」：WCL 排行最多往下翻 2000 名，排不全，实际名次可能更靠后", "\"+\": WCL rankings only go 2000 deep per spec, so this is a lower bound"), 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", tipHide)
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", LIST_W + 16, -112 - (k - 1) * CARD_H)
    return c
end

function BT.Build()
    if f then return f end
    f = CreateFrame("Frame", "GearInsightForeverBossTal", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(W, H)
    f:SetFrameStrata("DIALOG")
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    if f.SetBackdrop then
        pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        if f.SetBackdropColor then f:SetBackdropColor(0.05, 0.06, 0.08, 0.97) end
        if f.SetBackdropBorderColor then f:SetBackdropBorderColor(1, 0.82, 0, 0.6) end
    end
    f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "GearInsightForeverBossTal") end
    f.title = txt(f, "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetText(L("BOSS 天赋 · 顶尖玩家配点", "Boss talents · top players' builds"))
    f.sub = txt(f, "GameFontDisableSmall", W - 60); f.sub:SetPoint("TOPLEFT", 12, -32)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(24, 24); close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() f:Hide() end)
    -- 副本 / 专精分段按钮
    f.raidBtns, f.specBtns = {}, {}
    for i, r in ipairs(ns.BossTalData.raids or {}) do
        local b = ns.Button(f, L(r.n, r.e), 96, 20, function() sel().raid = r.k; sel().enc = nil; BT.Refresh() end)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 100, -52)
        b.k = r.k
        f.raidBtns[i] = b
    end
    -- 首领列表
    f.bossRows = {}
    for i = 1, 14 do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(LIST_W, 22)
        r:SetPoint("TOPLEFT", 10, -82 - (i - 1) * 24)
        r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 0.82, 0, 0.18)
        local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
        r.t = txt(r, "GameFontHighlightSmall", LIST_W - 50); r.t:SetPoint("LEFT", 6, 0)
        r.tag = txt(r, "GameFontDisableSmall"); r.tag:SetPoint("RIGHT", -4, 0); r.tag:SetJustifyH("RIGHT")
        r:SetScript("OnClick", function(self) sel().enc = self.enc; BT.Refresh() end)
        r:Hide()
        f.bossRows[i] = r
    end
    f.head = txt(f, "GameFontNormal", W - LIST_W - 40); f.head:SetPoint("TOPLEFT", LIST_W + 18, -84)
    f.head2 = txt(f, "GameFontDisableSmall", W - LIST_W - 40); f.head2:SetPoint("TOPLEFT", LIST_W + 18, -100)
    f.cards = {}
    for k = 1, 3 do f.cards[k] = buildCard(f, k) end
    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.empty:SetPoint("TOPLEFT", LIST_W + 22, -130); f.empty:SetWidth(W - LIST_W - 50); f.empty:SetJustifyH("LEFT")
    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", 12, 10); f.foot:SetWidth(W - 24); f.foot:SetJustifyH("LEFT")
    f.foot:SetText(L("「设为天赋计划」= 游戏天赋面板绿框提示下一点（插件不能替你点）；已点了别的先找训练师重置天赋。配点码可贴到小程序 / 网站天赋模拟。",
        "\"Set as plan\" = the talent frame highlights your next point (addons can't spend points). Reset at a trainer first if needed. Codes work in the site / mini program planner."))
    f:SetScript("OnShow", function() BT.Refresh() end)
    local ev = CreateFrame("Frame", nil, f)
    for _, e in ipairs(ns.TALENT_EVENTS or {}) do pcall(ev.RegisterEvent, ev, e) end
    ev:SetScript("OnEvent", function() if f:IsShown() then BT.Refresh() end end)
    f:Hide()
    return f
end

function BT.Refresh()
    if not (f and f:IsShown()) then return end
    local D, cls = ns.BossTalData, myClass()
    local P = BT.Parse(cls)
    f.sub:SetText(string.format(L("WCL 新团本排行：每个首领本专精前 %d 名的天赋，最常用 1~3 套 · 数据 %s（%s 至 %s）",
        "WCL new-raid rankings: talents of the top %d per boss for your spec, 1-3 most used builds · data %s (%s to %s)"),
        D.top or 50, tostring(D.date or "?"), tostring(D.from or "?"), tostring(D.to or "?")))
    local r = curRaid()
    for _, b in ipairs(f.raidBtns) do if ns.SegSelect then ns.SegSelect(b, b.k == r.k) end end
    for _, b in ipairs(f.specBtns) do b:Hide() end
    for _, c in ipairs(f.cards) do c:Hide() end
    f.empty:Hide()
    if not P then
        for _, row in ipairs(f.bossRows) do row:Hide() end
        f.head:SetText(""); f.head2:SetText("")
        f.empty:SetText(L("你的职业暂时没有 BOSS 天赋数据", "No boss talent data for your class yet")); f.empty:Show()
        return
    end
    local s = curSpec(P)
    -- 专精按钮（只本职业），排在副本按钮右边
    local x = 12 + #f.raidBtns * 100 + 16
    for i, sp in ipairs(P.specs) do
        local b = f.specBtns[i]
        if not b then
            b = ns.Button(f, "", 84, 20, function(self) sel().spec = self.spec; BT.Refresh() end)
            f.specBtns[i] = b
        end
        b.spec = sp.spec
        b:SetText(L(sp.cn, sp.en))
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", x + (i - 1) * 88, -52)
        if ns.SegSelect then ns.SegSelect(b, sp == s) end
        b:Show()
    end
    local boss = curBoss(r, s)
    for i, row in ipairs(f.bossRows) do
        local b = r.b[i]
        if b then
            local e = s and s.bosses[b[1]]
            row.enc = b[1]
            row.t:SetText(i .. ". " .. bossName(b))
            row.tag:SetText(not e and L("暂无", "no data") or (e.low and ("|cffff9933" .. L("样本少", "few") .. "|r")) or "")
            row.t:SetTextColor(e and 1 or 0.5, e and 1 or 0.5, e and 1 or 0.5)
            row.bg:SetShown(b == boss)
            row:Show()
        else row:Hide() end
    end
    if not (s and boss) then return end
    local e = s.bosses[boss[1]]
    f.head:SetText(bossName(boss) .. "  ·  " .. L(s.cn, s.en))
    if not e then
        f.head2:SetText("")
        f.empty:SetText(L("WCL 上这个首领还没有本专精的排行（还没人打过 / 没上传日志）", "No WCL rankings for your spec on this boss yet")); f.empty:Show()
        return
    end
    f.head2:SetText(string.format(L("排行前 %d 名里 %d 人的天赋", "Top %d on the rankings: %d players' talents"), D.top or 50, e.n)
        .. (e.low and ("  |cffff9933" .. L("样本少，使用率仅供参考", "few samples - take percentages loosely") .. "|r") or "")
        .. (e.r1all and ("  " .. string.format(L("本专精第 1 名 = 全职业 %s", "spec #1 = overall %s"), rankNo(e.r1all, e.r1plus))) or ""))
    local plan = ns.TalentPlanGet and ns.TalentPlanGet()
    for k, b in ipairs(e.builds) do
        local c = f.cards[k]
        if not c then break end
        local want = ns.ParseTalentCode("GIF2." .. cls .. "." .. b.body)
        local sp = {}
        for ti, row in ipairs(want and want.pts or {}) do local n = 0; for _, v in ipairs(row) do n = n + v end; sp[ti] = n end
        c.cls, c.body, c.label = cls, b.body, bossName(boss) .. "#" .. k
        c.head:SetText(string.format(L("第 %d 套　使用率 %.0f%%（%d 人）", "Build %d   %.0f%% (%d players)"), k, b.pct, b.n)
            .. "  |cff9a9a9a" .. (b.best == 1 and ("|cffffd100" .. L("本专精榜首在用", "used by spec #1") .. "|r")
                or string.format(L("本专精最好名次 #%d", "best spec rank #%d"), b.best or 0)) .. "|r")
        c.all, c.plus, c.role = b.all, b.plus, s.role
        c.l2:SetText(L("三系 ", "Trees ") .. table.concat(sp, " / ")
            .. (b.all and ("    |cffffd100" .. L("全职业总排名 ", "Overall rank ") .. rankNo(b.all, b.plus) .. "|r") or ""))
        local add, extra = BT.Diff(cls, b.body)
        if not add then c.l3:SetText("|cff9a9a9a" .. L("读不到你当前的天赋", "Can't read your current talents") .. "|r")
        elseif add == 0 and extra == 0 then c.l3:SetText("|cff33ff66" .. L("和你当前天赋一模一样", "Same as your current talents") .. "|r")
        else
            c.l3:SetText(string.format(L("和你当前：还差 %d 点", "Vs yours: %d points to add"), add)
                .. (extra > 0 and ("|cffff6666" .. string.format(L("，有 %d 点不在这套里（要重置）", ", %d points not in this build (reset needed)"), extra) .. "|r") or ""))
        end
        local isPlan = plan and plan.cls == cls and want and ns.TalentCodeOfPlan and ns.TalentCodeOfPlan(plan) == ("GIF2." .. cls .. "." .. b.body)
        c.planTag:SetText(isPlan and ("|cff33ff66" .. L("当前天赋计划", "Current plan") .. "|r") or "")
        c:Show()
    end
end

-- 计划（ParseTalentCode 的表）→ 码，判断「这套是不是当前计划」用
function ns.TalentCodeOfPlan(p)
    if type(p) ~= "table" or type(p.pts) ~= "table" or not p.cls then return nil end
    local parts = {}
    for ti, row in ipairs(p.pts) do
        local s = {}
        for i, v in ipairs(row) do s[i] = tostring(math.min(9, v)) end
        parts[ti] = table.concat(s)
    end
    return "GIF2." .. p.cls .. "." .. table.concat(parts, "-")
end

function BT.Show(anchor)
    if not BT.Enabled() then return false end
    BT.Build()
    f:ClearAllPoints()
    if anchor then f:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4) else f:SetPoint("CENTER", 0, 40) end
    f:Show(); BT.Refresh()
    return true
end
function BT.Hide() if f then f:Hide() end end
function BT.Toggle(anchor)
    if f and f:IsShown() then f:Hide(); return false end
    return BT.Show(anchor)
end
BT._f = function() return f end   -- 测试用
