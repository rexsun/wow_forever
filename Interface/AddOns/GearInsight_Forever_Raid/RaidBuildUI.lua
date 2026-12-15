-- 无限「团本」页签：开团 · 8 队模板视图 —— 界面（12-15，HOLD）；逻辑在 RaidBuild.lua
--   区域 650 × 432（RaidPage.lua 给 host），第一次点「开团」段才建：
--     顶：模板名 · 模式（照现在的小队对照 / 按模板排的预览）· 状态
--         统计 4 行（每项「现在 / 模板要」：少了红、多了黄、正好绿）：人数 · 坦 · 治疗 · 输出（近战 · 远程）｜布 / 皮 / 锁 / 板甲｜各职业｜还差什么
--     中：8 个小队（4 列 × 2 行），每队 5 个坑位：「坦 / 治 / 近 / 远 / 输 / 任」标签 + 人名（职业色）；
--         没人 = 灰字写模板要什么；职责不合 = 标签红 + 「!」；职业不是模板要的 = 黄「*」；要挪队 = 灰「←现在几队」
--         拖人到别的格子（或点一个再点一个）= 换坑位；右键 = 改这个人的职责（自动 → 坦 → 治 → 近战 → 远程 → 自动）
--     底：[按模板自动分组] [执行调整] [照现在小队] [模板 ▼] [问团员天赋]；模板串输入框（GIRT1）
--     进来时（在团里、设置「打开时问一次」开着、这次进团还没问过）盖一层：[自动分组（按模板换队）] [只看，不动队伍] [以后不问]
--   ⛔ 不建 OnUpdate；拖动只在 OnDragStart / OnDragStop 里判断鼠标在哪个格子上
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local R = ns.Raid
local RB = R and R.RB
if not RB then return end
local S = ns.RaidScan
local API = R.API
local U = {}
RB.UI = U

local page
local CW, CH, GH = 158, 17, 18   -- 格子宽 / 行高 / 队名行高
local KTAG = { tank = { "坦", "T", "6fa8ff" }, heal = { "治", "H", "33ff99" }, melee = { "近", "M", "ff9c40" }, ranged = { "远", "R", "c080ff" },
    dps = { "输", "D", "ffd200" }, any = { "任", "*", "999999" } }
local KNAME = { tank = { "坦克", "Tanks" }, heal = { "治疗", "Healers" }, melee = { "近战", "Melee" }, ranged = { "远程", "Ranged" }, dps = { "输出", "DPS" }, any = { "任意", "Any" } }
local ANAME = { cloth = { "布甲", "Cloth" }, leather = { "皮甲", "Leather" }, mail = { "锁甲", "Mail" }, plate = { "板甲", "Plate" } }
local SRC = { ov = { "手动改的", "set by hand" }, sync = { "天赋", "talents" }, role = { "团队职责", "raid role" }, list = { "名单", "roster" }, guess = { "按职业猜", "guessed by class" } }
local function kn(k) local t = KNAME[k] or KNAME.any; return L(t[1], t[2]) end
local function tag(k, bad)
    local t = KTAG[k] or KTAG.any
    return "|cff" .. (bad and "ff4040" or t[3]) .. L(t[1], t[2]) .. "|r"
end
local function cmp(cur, need)
    local col = (need > 0 and cur < need) and "ff6060" or (cur > need) and "ffd200" or "33ff99"
    if need == 0 and cur == 0 then col = "777777" end
    return "|cff" .. col .. cur .. "/" .. need .. "|r"
end
local function call(o, m, ...) if o and o[m] then return pcall(o[m], o, ...) end end

local function fs(parent, x, y, w, tmpl, wrap)
    local s = parent:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", x, y); s:SetWidth(w); s:SetJustifyH("LEFT")
    if s.SetWordWrap then s:SetWordWrap(wrap and true or false) end
    return s
end
local function btn(parent, w, text, fn)
    local b = ns.Button(parent, text, w, 22)
    b:SetScript("OnClick", fn)
    return b
end

-- ---------- 格子：拖动 / 点选 / 右键 ----------
local function cellAt()
    for i, c in ipairs(page and page.cells or {}) do
        local ok, over = call(c, "IsMouseOver")
        if ok and over then return i end
    end
end
local function drop(a, b)
    if a and b and a ~= b and RB.Swap(a, b) then U.sel = nil; U.Refresh() end
end
local function onClick(self, button)
    local lay = RB.layout
    if not lay then return end
    local key = lay.at[self.i]
    if button == "RightButton" then
        if key then RB.CycleOverride(key); RB.Rebuild(true); U.sel = nil; U.Refresh() end
        return
    end
    if not U.sel then if key then U.sel = self.i; U.Refresh() end return end
    if U.sel == self.i then U.sel = nil; U.Refresh(); return end
    drop(U.sel, self.i)
end
local function tipLines(i)
    local lay = RB.layout
    if not lay then return {} end
    local sl = lay.tpl.slots[i]
    local want = RB.ROLE_CODE[sl.r or "*"] or "any"
    local req = kn(want) .. (sl.c and (" · " .. S.ClsName(sl.c)) or "") .. (sl.s and (" · " .. sl.s) or "")
    local out = { string.format(L("模板：%d 队第 %d 个坑位 —— %s", "Template: G%d slot %d — %s"), sl.g, sl.n, req) }
    local p = lay.at[i] and lay.by[lay.at[i]]
    if p then
        out[#out + 1] = "|cff" .. S.Color(p.cls) .. tostring(p.name) .. "|r  " .. S.ClsName(p.cls) .. (p.specName and ("  " .. p.specName) or "")
        local s = SRC[p.src or ""] or SRC.guess
        out[#out + 1] = string.format(L("职责：%s（%s）", "Role: %s (%s)"), kn(p.kind), L(s[1], s[2]))
        local f = RB.Fit(sl, p)
        if f == 0 then out[#out + 1] = L("|cffff6060职责和这个坑位对不上|r", "|cffff6060Role does not match this slot|r")
        elseif f == 1 and sl.c then out[#out + 1] = L("|cffffd200职业不是模板要的|r", "|cffffd200Not the class the template wants|r") end
        if p.cur and p.cur ~= sl.g then out[#out + 1] = string.format(L("现在在 %d 队，执行调整后挪到 %d 队", "Now in G%d, will move to G%d"), p.cur, sl.g) end
        out[#out + 1] = L("|cff999999右键 = 改职责（自动 → 坦 → 治 → 近战 → 远程 → 自动）|r", "|cff999999Right-click: change role|r")
    end
    out[#out + 1] = L("|cff999999拖到别的格子 / 点一个再点一个 = 换坑位|r", "|cff999999Drag to another slot (or click two) to swap|r")
    return out
end

-- ---------- 建页面 ----------
local function build(host)
    if page then return page end
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(650, 432); p:SetPoint("TOPLEFT", 0, 0)
    page = p
    p.head = fs(p, 4, -2, 640, "GameFontNormal")
    p.l1 = fs(p, 4, -20, 640)
    p.l2 = fs(p, 4, -36, 640)
    p.l3 = fs(p, 4, -52, 640)
    p.l4 = fs(p, 4, -68, 640, nil, true)
    p.ghead, p.cells = {}, {}
    for g = 1, 8 do
        local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
        local x, y = col * (CW + 4), -100 - row * (GH + 5 * CH + 8)
        local h = fs(p, x + 2, y, CW)
        p.ghead[g] = h
        for n = 1, 5 do
            local i = (g - 1) * 5 + n
            local c = R.TextButton(p, "", CW, CH)
            c:SetPoint("TOPLEFT", x, y - GH - (n - 1) * CH)
            local t = c.GetFontString and c:GetFontString()
            if t then t:ClearAllPoints(); t:SetPoint("LEFT", 4, 0); t:SetWidth(CW - 6); t:SetJustifyH("LEFT") end
            c.i = i
            local bg = c:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            if bg.SetColorTexture then bg:SetColorTexture(1, 1, 1, (n % 2 == 0) and 0.04 or 0.08) end
            c.bg = bg
            call(c, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
            call(c, "RegisterForDrag", "LeftButton")
            c:SetScript("OnClick", onClick)
            c:SetScript("OnDragStart", function(self) if RB.layout and RB.layout.at[self.i] then U.drag = self.i end end)
            c:SetScript("OnDragStop", function() local a = U.drag; U.drag = nil; drop(a, cellAt()) end)
            if R.AI and R.AI.Tip then R.AI.Tip(c, L("开团 · 坑位", "Raid builder · slot"), function() return tipLines(c.i) end) end
            p.cells[i] = c
        end
    end
    local by = -100 - 2 * (GH + 5 * CH + 8) - 2
    p.auto = btn(p, 130, L("按模板自动分组", "Auto-arrange"), function() U.DoAuto() end)
    p.auto:SetPoint("TOPLEFT", 0, by)
    p.apply = btn(p, 90, L("执行调整", "Apply"), function()
        local ok, why = RB.ApplyLayout()
        U.Why(ok, why)
        U.Refresh()
    end)
    p.apply:SetPoint("LEFT", p.auto, "RIGHT", 4, 0)
    p.view = btn(p, 100, L("照现在小队", "Current groups"), function() RB.mode = "view"; RB.layout = nil; U.sel = nil; U.Refresh() end)
    p.view:SetPoint("LEFT", p.apply, "RIGHT", 4, 0)
    p.tpl = btn(p, 100, L("模板 ▼", "Template ▼"), function(self) U.PickTemplate(self) end)
    p.tpl:SetPoint("LEFT", p.view, "RIGHT", 4, 0)
    p.ask = btn(p, 110, L("问团员天赋", "Ask talents"), function()
        if RB.AskAll() then R.Print(L("开团：已向团里装了插件的人要天赋职责（插件消息，不发言）", "Builder: asked raid addons for talent roles (no chat)"))
        else R.Print(L("开团：不在团里，或 15 秒内问过了", "Builder: not in a raid, or asked within 15s")) end
    end)
    p.ask:SetPoint("LEFT", p.tpl, "RIGHT", 4, 0)
    -- 模板串
    local lb = fs(p, 4, by - 32, 150)
    lb:SetText(L("模板串（GIRT1）：", "Template (GIRT1):"))
    local eb = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    eb:SetSize(380, 20); eb:SetPoint("TOPLEFT", 120, by - 28)
    call(eb, "SetAutoFocus", false)
    call(eb, "SetMaxLetters", 1200)
    eb:SetScript("OnEnterPressed", function(self) U.ImportText(self:GetText()); call(self, "ClearFocus") end)
    eb:SetScript("OnEscapePressed", function(self) call(self, "ClearFocus"); U.Refresh() end)
    p.eb = eb
    p.imp = btn(p, 70, L("导入", "Import"), function() U.ImportText(eb:GetText()) end)
    p.imp:SetPoint("LEFT", eb, "RIGHT", 6, 0)
    p.hint = fs(p, 4, by - 54, 640, nil, true)
    p.hint:SetText(L("|cff999999只看职业 / 职责 / 护甲这些游戏原生信息。职责：手动 > 天赋（装了插件的团员进团自动同步）> 团队职责 > 名单 > 按职业猜。|r",
        "|cff999999Game info only: class / role / armor. Role: manual > talents (synced by addon) > raid role > roster > class guess.|r"))
    -- 进来时问一次
    local ov = CreateFrame("Frame", nil, p)
    ov:SetPoint("TOPLEFT", 0, -96); ov:SetSize(650, 2 * (GH + 5 * CH + 8))
    call(ov, "SetFrameLevel", (p.GetFrameLevel and p:GetFrameLevel() or 1) + 20)   -- 盖在 40 个格子上面，点不穿
    call(ov, "EnableMouse", true)
    local obg = ov:CreateTexture(nil, "BACKGROUND")
    obg:SetAllPoints()
    if obg.SetColorTexture then obg:SetColorTexture(0, 0, 0, 0.85) end
    local ot = fs(ov, 20, -30, 610, "GameFontNormal", true)
    ot:SetText(L("要按模板自动分组吗？\n|cffffffff自动分组 = 把团里的人按模板排进 8 个小队的坑位，并真的换队（要团长 / 助理；战斗中等脱战）。\n只看 = 不动队伍，用现在的小队对照模板，看差什么。|r",
        "Auto-arrange groups by the template?\n|cffffffffAuto = place everyone into the template slots and actually move them (lead / assist; waits out of combat).\nView = keep groups, compare with the template.|r"))
    ov.yes = btn(ov, 170, L("自动分组（按模板换队）", "Auto-arrange"), function() U.asked = RB.session; ov:Hide(); U.DoAuto() end)
    ov.yes:SetPoint("TOPLEFT", 20, -110)
    ov.no = btn(ov, 150, L("只看，不动队伍", "Just view"), function() U.asked = RB.session; RB.mode = "view"; RB.layout = nil; ov:Hide(); U.Refresh() end)
    ov.no:SetPoint("LEFT", ov.yes, "RIGHT", 8, 0)
    ov.never = btn(ov, 110, L("以后不问", "Don't ask"), function() U.asked = RB.session; RB.Set("ask", false); RB.mode = "view"; ov:Hide(); U.Refresh() end)
    ov.never:SetPoint("LEFT", ov.no, "RIGHT", 8, 0)
    ov:Hide()
    p.ov = ov
    return p
end

function U.Why(ok, why)
    if ok then
        if why == "combat" then R.Print(L("开团：战斗中，脱战后自动换队", "Builder: in combat, will move after combat")) end
        return
    end
    R.Print(why == "notlead" and L("开团：你不是团长 / 助理，只能看", "Builder: not leader / assist, view only")
        or why == "noraid" and L("开团：不在团队里，只能看", "Builder: not in a raid, view only")
        or L("开团：调小队模块没加载", "Builder: group module missing"))
end
function U.DoAuto()
    U.sel = nil
    if not API.inRaid() then
        RB.mode = "auto"; RB.Rebuild(false)
        R.Print(L("开团：不在团队里，只按名单预览自动排法", "Builder: not in a raid, preview only"))
    else
        local ok, why = RB.AutoGroup()
        U.Why(ok, why)
    end
    U.Refresh()
end
function U.ImportText(text)
    if RB.Import(text) then R.Print(L("开团模板已导入", "Template imported"))
    else R.Print(L("|cffff6060模板串不认识（要以 GIRT1| 开头）|r", "|cffff6060Not a GIRT1 template|r")) end
    U.Refresh()
end
function U.PickTemplate(anchor)
    local items = {
        { text = L("内置：奥妮克希亚 40 人（4 坦 10 治疗 26 输出）", "Built-in: Onyxia 40 (4T / 10H / 26D)"), fn = function() RB.UseBuiltin(); U.Refresh() end },
        { text = L("从当前名单生成（网站排团页导入串 GIRP2 的坑位 / 小队）", "From current roster (GIRP2 slots / groups)"), fn = function()
            local t, why = RB.UseList()
            if not t then R.Print(why == "nolist" and L("开团：没有当前名单（团队扫描 → 名单对照 导入）", "Builder: no current roster")
                or L("开团：名单里没有坑位 / 小队信息（要网站排团页的 GIRP2 导入串）", "Builder: roster has no slots (needs GIRP2)")) end
            U.Refresh()
        end },
    }
    if ns.PopMenu then ns.PopMenu(anchor, L("开团模板", "Template"), items) else pcall(items[1].fn) end
end

-- ---------- 画 ----------
local function cellText(i, lay)
    local sl = lay.tpl.slots[i]
    local want = RB.ROLE_CODE[sl.r or "*"] or "any"
    local p = lay.at[i] and lay.by[lay.at[i]]
    if not p then
        local req = sl.c and S.ClsName(sl.c) or kn(want)
        if sl.s then req = req .. "·" .. ((ns.ToTW and ns.ToTW(sl.s)) or sl.s) end   -- 12-15 模板里的专精名是简体数据，繁体端上屏转一下（gi266）
        return tag(want) .. " |cff666666" .. req .. "|r"
    end
    local f = RB.Fit(sl, p)
    local t = tag(want, f == 0) .. " " .. (U.sel == i and "|cffffd200>|r" or "") .. "|cff" .. S.Color(p.cls) .. tostring(p.name) .. "|r"
    if f == 0 then t = t .. "|cffff4040!|r" .. tag(p.kind) elseif f == 1 and sl.c then t = t .. "|cffffd200*|r" end
    if p.src == "guess" then t = t .. L("|cff777777猜|r", "|cff777777?|r") end
    if p.cur and p.cur ~= sl.g then t = t .. "|cff999999←" .. p.cur .. "|r" end
    return t
end
local function missText(st)
    local parts = {}
    for _, m in ipairs(st.miss) do
        local sub = {}
        for _, c in ipairs(RB.CLASSES) do
            local n = m.cls[c]
            if n then sub[#sub + 1] = S.ClsName(c) .. (n > 1 and ("×" .. n) or "") end
        end
        if m.any > 0 then sub[#sub + 1] = L("任意", "any") .. (m.any > 1 and ("×" .. m.any) or "") end
        parts[#parts + 1] = string.format("%d %s", m.n, kn(m.kind)) .. (#sub > 0 and (L("（建议 ", " (") .. table.concat(sub, L("/", "/")) .. L("）", ")")) or "")
    end
    local t = #parts > 0 and (L("|cffff6060还差：|r", "|cffff6060Missing: |r") .. table.concat(parts, L("、", ", "))) or L("|cff33ff99模板要的职责都齐了|r", "|cff33ff99All template roles filled|r")
    if #st.swap > 0 then
        local w = {}
        for _, x in ipairs(st.swap) do w[S.ClsName(x.want)] = (w[S.ClsName(x.want)] or 0) + 1 end
        local sub = {}
        for k, n in pairs(w) do sub[#sub + 1] = k .. (n > 1 and ("×" .. n) or "") end
        table.sort(sub)
        t = t .. L("　|cffffd200职业不是模板要的：缺 |r", "  |cffffd200Class gaps: |r") .. table.concat(sub, L("、", ", "))
    end
    if #st.extra > 0 then t = t .. string.format(L("　|cffffd200多出 %d 人没合适坑位|r", "  |cffffd200%d without a fitting slot|r"), #st.extra) end
    return t
end
function U.Refresh()
    local p = page
    if not (p and p:IsShown()) then return end
    local inRaid = API.inRaid()
    -- 进来时问一次（每次进团只问一次）
    if inRaid and RB.DB().ask and U.asked ~= RB.session and RB.session then p.ov:Show() else p.ov:Hide() end
    local lay = RB.layout
    if not lay or lay.inRaid ~= inRaid then lay = RB.Rebuild(false)
    else
        lay = RB.Rebuild(lay.manual)
        -- 手动排的都已经到位 = 不再「保住」，以后跟着团里实际小队走
        if lay.manual and inRaid and not (R.GR and R.GR.job) then
            local _, pending = RB.Plan(lay)
            if pending == 0 then lay.manual = false; RB.mode = "view" end
        end
    end
    local st = RB.stats
    local tpl = lay.tpl
    local from = tpl.from == "import" and L("导入", "imported") or tpl.from == "list" and L("名单生成", "from roster") or L("内置", "built-in")
    local mode = lay.manual and L("|cffffd200排法预览（点「执行调整」换队）|r", "|cffffd200Preview (Apply to move)|r")
        or inRaid and L("照现在的小队对照", "Current groups vs template") or L("|cff999999不在团里：按名单预览|r", "|cff999999Not in a raid: roster preview|r")
    local _, pending = RB.Plan(lay)
    local stt = ""
    if R.GR and R.GR.job then stt = L(" · |cff33ff99换队中…|r", " · |cff33ff99moving…|r")
    elseif inRaid and R.GR and not R.GR.CanMove() then stt = L(" · |cffff6060不是团长 / 助理：只能看|r", " · |cffff6060not lead: view only|r")
    elseif pending > 0 then stt = string.format(L(" · 要挪 %d 人", " · %d to move"), pending) end
    p.head:SetText(string.format(L("模板：%s（%s） · %s%s", "Template: %s (%s) · %s%s"), (ns.ToTW and ns.ToTW(tostring(tpl.title or ""))) or tostring(tpl.title or ""), from, mode, stt))   -- 12-15 模板名繁体端转一下（gi266）
    local k = st.kind
    p.l1:SetText(string.format(L("人数 %s　坦克 %s　治疗 %s　输出 %s（近战 %s · 远程 %s）", "Raid %s   Tanks %s   Healers %s   DPS %s (melee %s · ranged %s)"),
        cmp(st.n, st.need), cmp(k.tank.cur, k.tank.need), cmp(k.heal.cur, k.heal.need), cmp(k.dps.cur, k.dps.need), cmp(k.melee.cur, k.melee.need), cmp(k.ranged.cur, k.ranged.need)))
    local a = {}
    for _, x in ipairs(RB.ARMORS) do a[#a + 1] = L(ANAME[x][1], ANAME[x][2]) .. " " .. cmp(st.armor[x].cur, st.armor[x].need) end
    p.l2:SetText(table.concat(a, "　"))
    local c = {}
    for _, x in ipairs(RB.CLASSES) do
        local v = st.cls[x]
        if v.cur > 0 or v.need > 0 then c[#c + 1] = "|cff" .. S.Color(x) .. S.ClsName(x) .. "|r " .. cmp(v.cur, v.need) end
    end
    p.l3:SetText(table.concat(c, "  "))
    p.l4:SetText(missText(st))
    local by = {}
    for g = 1, 8 do by[g] = { n = 0 } end
    for i, key in pairs(lay.at) do if lay.by[key] then local g = tpl.slots[i].g; by[g].n = by[g].n + 1 end end
    for g = 1, 8 do p.ghead[g]:SetText(string.format(L("|cffffd200%d 队|r |cff999999(%d/5)|r", "|cffffd200G%d|r |cff999999(%d/5)|r"), g, by[g].n)) end
    for i, cell in ipairs(p.cells) do cell:SetText(cellText(i, lay)) end
    if p.eb and not (p.eb.HasFocus and p.eb:HasFocus()) then p.eb:SetText(RB.Export(tpl)) end
end
function U.Show(host)
    local p = build(host)
    p:Show()
    U.Refresh()
end
function U.Hide() if page then page:Hide() end end
function U.IsShown() return page and page:IsShown() or false end
function U.Page() return page end
