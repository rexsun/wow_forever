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
    dps = { "输", "D", "ffd200" }, any = { "任", "*", "999999" }, none = { "空", "-", "555555" } }
local KNAME = { tank = { "坦克", "Tanks" }, heal = { "治疗", "Healers" }, melee = { "近战", "Melee" }, ranged = { "远程", "Ranged" }, dps = { "输出", "DPS" }, any = { "任意", "Any" }, none = { "空坑", "Empty" } }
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
local SLOT_MENU = {
    { "空坑（不招人）", "-", nil, nil },
    { "任意职业/职责（*）", "*", nil, nil },
    { "坦克 · 不限职业", "T", nil, nil },
    { "坦 · 战士（防护）", "T", "WARRIOR", "防护" },
    { "坦 · 圣骑士（防护）", "T", "PALADIN", "防护" },
    { "坦 · 德鲁伊（野性）", "T", "DRUID", "野性" },
    { "治疗 · 不限职业", "H", nil, nil },
    { "治 · 牧师", "H", "PRIEST", nil },
    { "治 · 圣骑士", "H", "PALADIN", nil },
    { "治 · 萨满", "H", "SHAMAN", nil },
    { "治 · 德鲁伊", "H", "DRUID", nil },
    { "近战 · 不限职业", "M", nil, nil },
    { "近 · 战士", "M", "WARRIOR", nil },
    { "近 · 盗贼", "M", "ROGUE", nil },
    { "近 · 圣骑士（惩戒）", "M", "PALADIN", "惩戒" },
    { "近 · 萨满（增强）", "M", "SHAMAN", "增强" },
    { "近 · 德鲁伊（野性）", "M", "DRUID", "野性" },
    { "远程 · 不限职业", "R", nil, nil },
    { "远 · 法师", "R", "MAGE", nil },
    { "远 · 术士", "R", "WARLOCK", nil },
    { "远 · 猎人", "R", "HUNTER", nil },
    { "远 · 牧师（暗影）", "R", "PRIEST", "暗影" },
    { "远 · 萨满（元素）", "R", "SHAMAN", "元素" },
    { "远 · 德鲁伊（平衡）", "R", "DRUID", "平衡" },
}
function U.EditSlot(anchor, idx)
    local items = {}
    for _, def in ipairs(SLOT_MENU) do
        items[#items + 1] = { text = def[1], fn = function() RB.SetSlot(idx, def[2], def[3], def[4]); U.Refresh() end }
    end
    if ns.PopMenu then ns.PopMenu(anchor, string.format(L("设置坑位 #%d", "Edit slot #%d"), idx), items)
    else RB.SetSlot(idx, "*", nil, nil); U.Refresh() end
end
local function onClick(self, button)
    local lay = RB.layout
    if not lay then return end
    local key = lay.at[self.i]
    if button == "RightButton" then
        if key then RB.CycleOverride(key); RB.Rebuild(true); U.sel = nil; U.Refresh()
        else RB.SetSlot(self.i, "-", nil, nil); U.Refresh() end
        return
    end
    if not U.sel then
        if key then U.sel = self.i; U.Refresh()
        else U.EditSlot(self, self.i) end
        return
    end
    if U.sel == self.i then U.sel = nil; U.Refresh(); return end
    drop(U.sel, self.i)
end
local function tipLines(i)
    local lay = RB.layout
    if not lay then return {} end
    local sl = lay.tpl.slots[i]
    local want = RB.ROLE_CODE[sl.r or "*"] or "any"
    local req = kn(want) .. (sl.c and (" · " .. S.ClsName(sl.c)) or "") .. (sl.s and (" · " .. sl.s) or "")
    local is20 = RB.Is20Man and RB.Is20Man(lay.tpl)
    local gLabel = (is20 and sl.g == 5) and L("5 队（替补 · 最多5人）", "G5 (Bench · max 5)") or string.format(L("%d 队", "G%d"), sl.g)
    local out = { string.format(L("模板：%s第 %d 个坑位 —— %s", "Template: %s slot %d — %s"), gLabel, sl.n, req) }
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
        out[#out + 1] = L("|cff999999拖到别的格子 / 点一个再点一个 = 换坑位|r", "|cff999999Drag to another slot (or click two) to swap|r")
    else
        out[#out + 1] = L("|cff33ff99左键 = 自选该坑位职业与职责 · 右键 = 设为空坑|r", "|cff33ff99Left: choose class/role · Right: clear slot|r")
    end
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
    -- 12-20 20人团视图右下：BOSS 一键切队面板（左键点 BOSS 名直接改 1~4 队，右键存当前分组）
    local c20 = CreateFrame("Frame", nil, p)
    c20:SetPoint("TOPLEFT", CW + 8, -100 - (GH + 5 * CH + 8))
    c20:SetSize(3 * CW + 4, GH + 5 * CH)
    local c20bg = c20:CreateTexture(nil, "BACKGROUND")
    c20bg:SetAllPoints()
    if c20bg.SetColorTexture then c20bg:SetColorTexture(1, 0.82, 0.25, 0.05) end
    c20.t1 = fs(c20, 8, -4, 310, "GameFontNormalSmall")
    c20.t2 = fs(c20, 8, -18, 310, "GameFontHighlightSmall")
    c20.t3 = fs(c20, 8, -88, 3 * CW - 14, "GameFontHighlightSmall")
    c20.barBtn = ns.Button(c20, L("浮条", "Bar"), 46, 18)
    c20.barBtn:SetPoint("TOPRIGHT", -54, -4)
    c20.barBtn:SetScript("OnClick", function() U.ToggleBossBar() end)
    c20.expBtn = ns.Button(c20, L("导出", "Exp"), 46, 18)
    c20.expBtn:SetPoint("TOPRIGHT", -4, -4)
    c20.expBtn:SetScript("OnClick", function()
        local s = RB.ExportBossGroups and RB.ExportBossGroups()
        if s and p.eb then p.eb:SetText(s); p.eb:HighlightText(); p.eb:SetFocus(); R.Print(L("已导出 GIRB1 到下方输入框，Ctrl+C 复制", "Exported GIRB1 to box below, press Ctrl+C"))
        else R.Print(L("还没有保存任何 BOSS 分组（右键 BOSS 名可存当前 1~4 队）", "No boss groups saved yet (right-click any boss to save)")) end
    end)
    c20.bbtns = {}
    for i = 1, 15 do
        local b = ns.Button(c20, "", 90, 17)
        local col, row = (i - 1) % 5, math.floor((i - 1) / 5)
        b:SetPoint("TOPLEFT", 6 + col * 93, -34 - row * 18)
        call(b, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
        b:Hide()
        c20.bbtns[i] = b
    end
    c20:Hide()
    p.card20 = c20
    local by = -100 - 2 * (GH + 5 * CH + 8) - 2
    p.auto = btn(p, 104, L("按模板自动分组", "Auto-arrange"), function() U.DoAuto() end)
    p.auto:SetPoint("TOPLEFT", 0, by)
    p.apply = btn(p, 64, L("执行调整", "Apply"), function()
        local ok, why = RB.ApplyLayout()
        U.Why(ok, why)
        U.Refresh()
    end)
    p.apply:SetPoint("LEFT", p.auto, "RIGHT", 3, 0)
    p.view = btn(p, 74, L("照现在小队", "Current"), function() RB.mode = "view"; RB.layout = nil; U.sel = nil; U.Refresh() end)
    p.view:SetPoint("LEFT", p.apply, "RIGHT", 3, 0)
    p.tpl = btn(p, 56, L("模板 ▼", "Tpl ▼"), function(self) U.PickTemplate(self) end)
    p.tpl:SetPoint("LEFT", p.view, "RIGHT", 3, 0)
    p.clr = btn(p, 64, L("清空模板", "Clear"), function() RB.ClearTemplate(); U.sel = nil; U.Refresh() end)
    p.clr:SetPoint("LEFT", p.tpl, "RIGHT", 3, 0)
    p.ask = btn(p, 74, L("问团员天赋", "Talents"), function()
        if RB.AskAll() then R.Print(L("开团：已向团里装了插件的人要天赋职责（插件消息，不发言）", "Builder: asked raid addons for talent roles (no chat)"))
        else R.Print(L("开团：不在团里，或 15 秒内问过了", "Builder: not in a raid, or asked within 15s")) end
    end)
    p.ask:SetPoint("LEFT", p.clr, "RIGHT", 3, 0)
    -- 12-20 按排团名单一键组人 + 侦测模式开关（默认关，关了绝不自动组人）
    p.listInvBtn = btn(p, 102, L("名单一键组", "List Inv"), function(_, b)
        if RB.Rec and RB.Rec.InviteListNow then RB.Rec.InviteListNow(b == "RightButton") end
    end)
    call(p.listInvBtn, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
    p.listInvBtn:SetPoint("LEFT", p.ask, "RIGHT", 6, 0)
    p.listDetBtn = btn(p, 88, L("侦测组人:关", "Detect:OFF"), function()
        if RB.Rec and RB.Rec.SetListDetect then RB.Rec.SetListDetect(not RB.Rec.ListDetectOn()) end
    end)
    p.listDetBtn:SetPoint("LEFT", p.listInvBtn, "RIGHT", 3, 0)
    if R.AI and R.AI.Tip then
        R.AI.Tip(p.listInvBtn, L("按排团名单一键组人", "One-click Roster Invite"), function()
            local sm = RB.Rec and RB.Rec.ListSummary and RB.Rec.ListSummary()
            if not (sm and sm.hasList) then
                return {
                    L("当前还没有导入名单", "No roster imported yet"),
                    L("|cff999999可在下方输入框粘贴 GIRP2/GIRP1/人名直接导入，或在「团队扫描 → 名单对照」导入|r",
                      "|cff999999Paste GIRP2/GIRP1/names below or import in Raid Scan|r"),
                }
            end
            local lines = {
                string.format(L("名单：%s（正式 %d · 已在团 %d）", "Roster: %s (%d main · %d in raid)"), sm.title, sm.main, sm.inGroup),
                string.format(L("|cff33ff99在线 %d|r（可拉 %d） · 离线 %d · 未知 %d", "|cff33ff99Online %d|r (ready %d) · Offline %d · Unknown %d"),
                    sm.online, sm.ready, sm.offline, sm.unknown),
            }
            if #sm.readyNames > 0 then
                local show = {}
                for i = 1, math.min(10, #sm.readyNames) do show[i] = sm.readyNames[i] end
                local more = #sm.readyNames > 10 and string.format(L(" 等 %d 人", " (+%d)"), #sm.readyNames) or ""
                lines[#lines + 1] = L("|cff33ff99当前在线：|r", "|cff33ff99Online: |r") .. table.concat(show, "、") .. more
            end
            lines[#lines + 1] = L("|cff999999左键 = 一键拉所有确认在线的正式团员（自动转团队）|r", "|cff999999Left: invite online formal members (auto raid)|r")
            lines[#lines + 1] = L("|cff999999右键 = 顺便试拉非公会非好友的「未知」成员一次（60秒冷却不刷屏）|r", "|cff999999Right: also try unknown members once (60s CD)|r")
            return lines
        end)
        R.AI.Tip(p.listDetBtn, L("名单在线侦测 · 自动组人开关", "Roster Online Detect & Auto-Invite"), function()
            local on = RB.Rec and RB.Rec.ListDetectOn and RB.Rec.ListDetectOn()
            return {
                on and L("当前状态：|cff33ff99已开启|r（侦测中）", "Status: |cff33ff99ON|r")
                    or L("当前状态：|cff999999已关闭|r（不自动组人）", "Status: |cff999999OFF|r (no auto-invite)"),
                L("· 开启后：每 30 秒刷新公会名册并监听公会/好友上线，名单正式团员一上线或密你就自动邀请", "· ON: watches guild/friend online + listed whispers and auto-invites"),
                L("· 2 人成队自动转团队；全员到齐后自动关闭；遇 12.0 硬件锁自动落入「待拉」按钮", "· Auto-converts to raid; auto-stops when all arrive; falls back to Queue"),
                L("|cffffd200· 关闭后：立即停止一切自动侦测与自动组人|r", "|cffffd200· OFF: immediately stops all detection & auto-inviting|r"),
            }
        end)
    end
    -- 12-18 招人条：开启私聊自动进组 / 一键喊话 / 频道选择 / 待拉队列 / 喊话备注
    local ry = by - 26
    p.recBtn = btn(p, 110, L("开始招人(自动组)", "Start recruit"), function()
        if RB.Rec then RB.Rec.SetOn(not RB.Rec.On()) end
    end)
    p.recBtn:SetPoint("TOPLEFT", 0, ry)
    p.shoutBtn = btn(p, 78, L("一键喊话", "Shout"), function()
        if RB.Rec then RB.Rec.Shout(); U.Refresh() end
    end)
    p.shoutBtn:SetPoint("LEFT", p.recBtn, "RIGHT", 4, 0)
    if R.AI and R.AI.Tip then
        R.AI.Tip(p.shoutBtn, L("按当前缺口一键喊话", "Shout missing roles"), function()
            local msg = RB.Rec and RB.Rec.ShoutText()
            return { msg or L("当前模板已满（或未设置坑位）", "Template full or empty"), L("|cff999999只在点击时发送，不带插件名，不问装等|r", "|cff999999Manual click only, no addon tag|r") }
        end)
    end
    p.chBtn = btn(p, 64, L("频道 ▼", "Ch ▼"), function(self) U.PickChannels(self) end)
    p.chBtn:SetPoint("LEFT", p.shoutBtn, "RIGHT", 4, 0)
    p.qBtn = btn(p, 72, L("待拉 0", "Queue 0"), function()
        if RB.Rec then RB.Rec.InviteNext(); U.Refresh() end
    end)
    p.qBtn:SetPoint("LEFT", p.chBtn, "RIGHT", 4, 0)
    local nlb = fs(p, 342, ry - 4, 40)
    nlb:SetText(L("备注:", "Note:"))
    local neb = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    neb:SetSize(256, 20); neb:SetPoint("TOPLEFT", 384, ry - 1)
    call(neb, "SetAutoFocus", false)
    call(neb, "SetMaxLetters", 120)
    neb:SetScript("OnEnterPressed", function(self) if RB.Rec then RB.Rec.DB().recNote = RB.Trim(self:GetText()) end; call(self, "ClearFocus"); U.Refresh() end)
    neb:SetScript("OnEditFocusLost", function(self) if RB.Rec then RB.Rec.DB().recNote = RB.Trim(self:GetText()) end end)
    neb:SetScript("OnEscapePressed", function(self) call(self, "ClearFocus"); U.Refresh() end)
    p.noteEb = neb
    -- 模板串 / 名单串
    local ty = by - 52
    local lb = fs(p, 4, ty - 4, 114)
    lb:SetText(L("模板/名单导入：", "Tpl / Roster:"))
    local eb = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
    eb:SetSize(442, 20); eb:SetPoint("TOPLEFT", 120, ty)
    call(eb, "SetAutoFocus", false)
    call(eb, "SetMaxLetters", 0)
    eb:SetScript("OnEnterPressed", function(self) U.ImportText(self:GetText()); call(self, "ClearFocus") end)
    eb:SetScript("OnEscapePressed", function(self) call(self, "ClearFocus"); U.Refresh() end)
    p.eb = eb
    p.imp = btn(p, 70, L("导入", "Import"), function() U.ImportText(eb:GetText()) end)
    p.imp:SetPoint("LEFT", eb, "RIGHT", 6, 0)
    p.hint = fs(p, 4, ty - 24, 640, nil, true)
    p.hint:SetText(L("|cff999999点空格子自选职业/职责；右键空格设空坑。支持导入 GIRT1 模板或 GIRP2/人名名单；「侦测组人」开后监听上线自动拉，关即停。|r",
        "|cff999999Click empty slot to edit; Right-click to clear. Import GIRT1 templates or GIRP2/name rosters; toggle Detect for auto-invite.|r"))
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
    local s = RB.Trim(text)
    local isRoster = s:sub(1, 6) == "GIRP2|" or s:sub(1, 6) == "GIRP1|" or s:sub(1, 1) == "#"
        or s:find("[\n,; ]") or s:find("，", 1, true) or s:find("、", 1, true) or s:find("；", 1, true)
    if s:sub(1, 6) == "GIRB1|" and RB.ImportBossGroups and RB.ImportBossGroups(s) then
        -- 已在 ImportBossGroups 里打印导入数量
    elseif RB.Import(s) then
        R.Print(L("开团模板已导入", "Template imported"))
    elseif RB.Rec and RB.Rec.ImportRoster and isRoster and RB.Rec.ImportRoster(s) then
        -- 已在 ImportRoster 里打印名单摘要
    else
        R.Print(L("|cffff6060导入串不认识（模板 GIRT1| · BOSS分组 GIRB1| · 名单 GIRP2/人名）|r",
            "|cffff6060Unrecognized import (GIRT1 template / GIRB1 boss groups / GIRP2 roster)|r"))
    end
    U.Refresh()
end
function U.PickTemplate(anchor)
    local szMode = RB.SizeMode and RB.SizeMode() or "auto"
    local is20 = RB.Is20Man and RB.Is20Man()
    local items = {
        { text = L("内置：海加尔山 / 深穴 20 人团（+5 替补）", "Built-in: Hyjal / Deeps 20 (+5 bench)"), fn = function() RB.UseBuiltin20(); U.Refresh() end },
        { text = L("内置：奥妮克希亚 40 人（4 坦 10 治疗 26 输出）", "Built-in: Onyxia 40 (4T / 10H / 26D)"), fn = function() RB.UseBuiltin(); U.Refresh() end },
        { text = (szMode == 20 and "|cff33ff99[*]|r " or "") .. L("视图：20 人团视角（1~4队正式 + 5队最多5替补）", "View: 20-man (+5 bench)"), fn = function() RB.SetSizeMode(20); U.Refresh() end },
        { text = (szMode == 40 and "|cff33ff99[*]|r " or "") .. L("视图：40 人团视角（完整 8 队）", "View: 40-man (8 groups)"), fn = function() RB.SetSizeMode(40); U.Refresh() end },
        { text = (szMode == "auto" and "|cff33ff99[*]|r " or "") .. string.format(L("视图：自动按模板识别（当前 %s）", "View: Auto (%s)"), is20 and L("20人+5替补", "20+5") or L("40人", "40")), fn = function() RB.SetSizeMode(nil); U.Refresh() end },
        { text = L("从当前名单生成（网站排团页导入串 GIRP2 的坑位 / 小队）", "From current roster (GIRP2 slots / groups)"), fn = function()
            local t, why = RB.UseList()
            if not t then R.Print(why == "nolist" and L("开团：没有当前名单（团队扫描 → 名单对照 导入）", "Builder: no current roster")
                or L("开团：名单里没有坑位 / 小队信息（要网站排团页的 GIRP2 导入串）", "Builder: roster has no slots (needs GIRP2)")) end
            U.Refresh()
        end },
        { text = L("打开 BOSS 一键切队浮条（/gi 切队）", "Open BOSS group-switch bar (/gi bossgrp)"), fn = function() U.ToggleBossBar(true) end },
        { text = L("清空全部坑位（从零自选职业与职责）", "Clear all slots (custom from scratch)"), fn = function() RB.ClearTemplate(); U.sel = nil; U.Refresh() end },
        { text = L("只保留职责要求（清掉具体职业限制）", "Keep roles only (clear class requirements)"), fn = function()
            local t = RB.Template()
            for _, sl in ipairs(t.slots) do sl.c, sl.s = nil, nil end
            RB.SaveTpl(t); U.Refresh()
        end },
    }
    if ns.PopMenu then ns.PopMenu(anchor, L("开团模板与人数视图", "Template & Raid Size"), items) else pcall(items[1].fn) end
end
function U.PickChannels(anchor)
    if not RB.Rec then return end
    local items = {}
    for _, c in ipairs(RB.Rec.Channels()) do
        local on = RB.Rec.ChanOn(c.name, c.def)
        items[#items + 1] = { text = (on and "|cff33ff99[✓]|r " or "|cff777777[ ]|r ") .. c.name, fn = function() RB.Rec.ToggleChan(c.name, c.def); U.Refresh() end }
    end
    if #items == 0 then items[1] = { text = L("未加入任何可用频道", "No channels joined"), fn = function() end } end
    if ns.PopMenu then ns.PopMenu(anchor, L("一键喊话频道", "Shout channels"), items) end
end

-- ---------- 画 ----------
local function cellText(i, lay, is20)
    local sl = lay.tpl.slots[i]
    local want = RB.ROLE_CODE[sl.r or "*"] or "any"
    local p = lay.at[i] and lay.by[lay.at[i]]
    if not p then
        if want == "none" then return tag("none") .. " |cff555555" .. L("点击自选", "click") .. "|r" end
        if is20 and sl.g == 5 and want == "any" and not sl.c then
            return "|cffff9933" .. L("替", "B") .. "|r |cff998866" .. L("替补位（可点选）", "Bench (click)") .. "|r"
        end
        local req = sl.c and S.ClsName(sl.c) or kn(want)
        if sl.s then req = req .. "·" .. ((ns.ToTW and ns.ToTW(sl.s)) or sl.s) end   -- 12-15 模板里的专精名是简体数据，繁体端上屏转一下（gi266）
        local col = sl.c and S.Color(sl.c) or "999999"
        return tag(want) .. " |cff" .. col .. req .. "|r"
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
        or inRaid and L("照现在的小队对照", "Current groups vs template") or L("|cff999999不在团里：纯模板坑位（点格子编辑）|r", "|cff999999Not in a raid: pure role slots (click to edit)|r")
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
    local is20 = RB.Is20Man and RB.Is20Man(tpl)
    local overflow68 = (by[6].n + by[7].n + by[8].n) > 0
    for g = 1, 8 do
        local showG = (not is20) or g <= 5 or by[g].n > 0
        if p.ghead[g].SetShown then p.ghead[g]:SetShown(showG) end
        if is20 and g == 5 then
            p.ghead[g]:SetText(string.format(L("|cffff99335 队 · 替补|r |cff999999(%d/5)|r", "|cffff9933G5 · Bench|r |cff999999(%d/5)|r"), by[g].n))
        elseif is20 and g > 5 and by[g].n > 0 then
            p.ghead[g]:SetText(string.format(L("|cffff6060%d 队 · 超出|r |cff999999(%d/5)|r", "|cffff6060G%d · Extra|r |cff999999(%d/5)|r"), g, by[g].n))
        else
            p.ghead[g]:SetText(string.format(L("|cffffd200%d 队|r |cff999999(%d/5)|r", "|cffffd200G%d|r |cff999999(%d/5)|r"), g, by[g].n))
        end
        for n = 1, 5 do
            local idx = (g - 1) * 5 + n
            local cell = p.cells[idx]
            if cell.SetShown then cell:SetShown(showG) end
            if showG then
                cell:SetText(cellText(idx, lay, is20))
                if cell.bg and cell.bg.SetColorTexture then
                    if is20 and g == 5 then cell.bg:SetColorTexture(1, 0.72, 0.25, (n % 2 == 0) and 0.06 or 0.11)
                    else cell.bg:SetColorTexture(1, 1, 1, (n % 2 == 0) and 0.04 or 0.08) end
                end
            end
        end
    end
    if p.card20 then
        local showCard = is20 and not overflow68
        p.card20:SetShown(showCard)
        if showCard then
            local mainCur = by[1].n + by[2].n + by[3].n + by[4].n
            local mainNeed = math.min(20, st.need > 0 and st.need or 20)
            p.card20.t1:SetText(L("|cffffd20020人团 · BOSS一键切队|r（左键切队 / 右键存当前）", "|cffffd20020-Man · Boss Switch|r (L:Apply / R:Save)"))
            p.card20.t2:SetText(string.format(L("正式：|cff33ff99%d/%d|r　替补：|cffff9933%d/5|r　点BOSS直接改分组", "Main: |cff33ff99%d/%d|r  Bench: |cffff9933%d/5|r  Click boss to switch"), mainCur, mainNeed, by[5].n))
            local blist = RB.BossList and RB.BossList() or {}
            local savedN = 0
            for i, b in ipairs(p.card20.bbtns or {}) do
                local bn = blist[i]
                if bn then
                    local e = RB.BossGroup and RB.BossGroup(bn)
                    if e then savedN = savedN + 1 end
                    local act = RB.activeBoss == bn
                    local col = act and "ffd200" or (e and "33ff99" or "888888")
                    b:SetText("|cff" .. col .. bn .. "|r")
                    b:SetScript("OnClick", function(_, btnName)
                        if btnName == "RightButton" then RB.SaveBossGroup(bn)
                        else local ok, why = RB.ApplyBossGroup(bn); if not ok and why ~= "empty" and why ~= "noraid" then U.Why(ok, why) end end
                        U.Refresh()
                    end)
                    b:Show()
                else b:Hide() end
            end
            p.card20.t3:SetText(string.format(L("|cff999999已存 %d/%d 个BOSS · 底部输入框支持粘贴 GIRB1 批量导入 · /gi 切队 开独立浮条|r",
                "|cff999999Saved %d/%d bosses · Paste GIRB1 below to bulk import · /gi bossgrp for bar|r"), savedN, #blist))
        end
    end
    if p.eb and not (p.eb.HasFocus and p.eb:HasFocus()) then p.eb:SetText(RB.Export(tpl)) end
    if RB.Rec then
        if p.recBtn then
            local on = RB.Rec.On()
            p.recBtn:SetText(on and string.format(L("|cff33ff99招人中(拉%d)|r", "|cff33ff99Recruit(%d)|r"), RB.Rec.invited or 0) or L("开始招人(自动组)", "Start recruit"))
        end
        if p.qBtn then
            local qn = #(RB.Rec.queue or {})
            p.qBtn:SetText(qn > 0 and string.format(L("|cffffd200待拉 %d|r", "|cffffd200Queue %d|r"), qn) or L("待拉 0", "Queue 0"))
        end
        if p.noteEb and not (p.noteEb.HasFocus and p.noteEb:HasFocus()) then
            p.noteEb:SetText(RB.Rec.DB().recNote or "")
        end
        if p.listInvBtn and RB.Rec.ListSummary then
            local sm = RB.Rec.ListSummary()
            if not sm.hasList then
                p.listInvBtn:SetText(L("名单一键组", "List Inv"))
            elseif sm.ready > 0 then
                p.listInvBtn:SetText(string.format(L("|cff33ff99名单组(%d在线)|r", "|cff33ff99List(%d on)|r"), sm.ready))
            else
                p.listInvBtn:SetText(string.format(L("名单组(%d/%d)", "List(%d/%d)"), sm.inGroup, sm.main))
            end
        end
        if p.listDetBtn and RB.Rec.ListDetectOn then
            local on = RB.Rec.ListDetectOn()
            p.listDetBtn:SetText(on and L("|cff33ff99侦测组人:开|r", "|cff33ff99Detect:ON|r") or L("侦测组人:关", "Detect:OFF"))
        end
    end
end
function U.Show(host)
    local p = build(host)
    p:Show()
    U.Refresh()
end
function U.Hide() if page then page:Hide() end end
function U.IsShown() return page and page:IsShown() or false end
function U.Page() return page end

-- ---------- 独立可拖动「BOSS 一键切队」浮条（/gi 切队）：左键点 BOSS 名立刻改 1~4 队，右键存当前分组 ----------
local bbar
local function bossTipLines(bn)
    local e = RB.BossGroup and RB.BossGroup(bn)
    if not e then
        return {
            L("尚未保存该 BOSS 的分组", "No groups saved for this boss yet"),
            L("|cff33ff99右键点击：把当前 1~4 队直接存到这个 BOSS|r", "|cff33ff99Right-click: save current G1-4 to this boss|r"),
            L("|cff999999或在「团本 → 开团」底部粘贴 GIRB1 串一次导入全部 BOSS|r", "|cff999999Or paste GIRB1 in Raids > Builder to import all bosses|r"),
        }
    end
    local out = {}
    for g = 1, 5 do
        if e.g[g] and #e.g[g] > 0 then
            out[#out + 1] = string.format(L("|cffffd200%d队：|r%s", "|cffffd200G%d: |r%s"), g, table.concat(e.g[g], L("、", ", ")))
        end
    end
    if e.spec then
        local sp = {}
        for nm, s in pairs(e.spec) do sp[#sp + 1] = nm .. "(" .. s .. ")" end
        if #sp > 0 then out[#out + 1] = L("|cff60d0ff双修：|r", "|cff60d0ffDual-spec: |r") .. table.concat(sp, L("、", ", ")) end
    end
    out[#out + 1] = L("|cff33ff99左键：立刻按此 BOSS 改小队分组|r", "|cff33ff99Left-click: apply groups now|r")
    out[#out + 1] = L("|cff999999右键：用当前 1~4 队覆盖保存|r", "|cff999999Right-click: overwrite with current G1-4|r")
    return out
end
function U.RefreshBossBar()
    if not (bbar and bbar:IsShown()) then return end
    local blist = RB.BossList and RB.BossList() or {}
    local cols = 4
    local bw, bh = 104, 20
    local n = math.min(#blist, 16)
    local rows = math.max(1, math.ceil(n / cols))
    bbar:SetSize(cols * (bw + 4) + 12, 30 + rows * (bh + 3) + 16)
    local act = RB.activeBoss
    bbar.title:SetText("|cffffd200" .. L("BOSS 一键切队", "Boss Group Switch") .. "|r" .. (act and ("  |cff33ff99" .. act .. "|r") or ""))
    local ae = act and RB.BossGroup and RB.BossGroup(act)
    bbar.wsp:SetShown(ae ~= nil and (ae.spec ~= nil or ae.note ~= nil))
    for i = 1, 16 do
        local b = bbar.btns[i]
        local bn = blist[i]
        if bn then
            local e = RB.BossGroup and RB.BossGroup(bn)
            local col = (act == bn) and "ffd200" or (e and "33ff99" or "888888")
            b:SetText("|cff" .. col .. bn .. "|r")
            b.bn = bn
            b:Show()
        else b:Hide() end
    end
    bbar.foot:ClearAllPoints(); bbar.foot:SetPoint("BOTTOMLEFT", 8, 4)
end
function U.ToggleBossBar(forceShow)
    if not (CreateFrame and UIParent) then return false end
    if not bbar then
        local f = CreateFrame("Frame", "GIFRaidBossGroupBar", UIParent)
        f:SetSize(440, 120); f:SetFrameStrata("HIGH")
        local pos = RB.DB().bgPos
        if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
        else f:SetPoint("TOP", UIParent, "TOP", 0, -110) end
        f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local a, _, rp, x, y = self:GetPoint(1)
            if a then RB.DB().bgPos = { a, rp, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
        end)
        local bdr = f:CreateTexture(nil, "BACKGROUND", nil, -3); bdr:SetAllPoints()
        if bdr.SetColorTexture then bdr:SetColorTexture(0.85, 0.68, 0.25, 0.48) end
        f.bg = f:CreateTexture(nil, "BACKGROUND", nil, -2)
        f.bg:SetPoint("TOPLEFT", 1, -1); f.bg:SetPoint("BOTTOMRIGHT", -1, 1)
        if f.bg.SetColorTexture then f.bg:SetColorTexture(0.04, 0.04, 0.07, 0.92) end
        local hdr = f:CreateTexture(nil, "BACKGROUND", nil, -1)
        hdr:SetPoint("TOPLEFT", 1, -1); hdr:SetPoint("TOPRIGHT", -1, -1); hdr:SetHeight(24)
        if hdr.SetColorTexture then hdr:SetColorTexture(0.10, 0.09, 0.15, 0.92) end
        local acc = f:CreateTexture(nil, "ARTWORK"); acc:SetPoint("TOPLEFT", 1, -1); acc:SetSize(3, 24)
        if acc.SetColorTexture then acc:SetColorTexture(0.85, 0.68, 0.25, 0.95) end
        f.bar = f:CreateTexture(nil, "ARTWORK"); f.bar:SetHeight(1)
        f.bar:SetPoint("TOPLEFT", 6, -25); f.bar:SetPoint("TOPRIGHT", -6, -25)
        if f.bar.SetColorTexture then f.bar:SetColorTexture(0.85, 0.68, 0.25, 0.40) end
        f.title = fs(f, 10, -6, 258, "GameFontNormalSmall")
        f.wsp = ns.Button(f, L("通知双修", "Whisper"), 64, 18)
        f.wsp:SetPoint("TOPRIGHT", -32, -3)
        f.wsp:SetScript("OnClick", function() RB.WhisperBossSpecs() end)
        f.wsp:Hide()
        f.x = R.TextButton(f, "|cff999999" .. L("关", "x") .. "|r", 24, 18)
        f.x:SetPoint("TOPRIGHT", -4, -3)
        f.x:SetScript("OnClick", function() f:Hide() end)
        f.btns = {}
        local bw, bh = 104, 20
        for i = 1, 16 do
            local b = ns.Button(f, "", bw, bh)
            local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
            b:SetPoint("TOPLEFT", 8 + col * (bw + 4), -28 - row * (bh + 3))
            call(b, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(self, btnName)
                if not self.bn then return end
                if btnName == "RightButton" then RB.SaveBossGroup(self.bn)
                else local ok, why = RB.ApplyBossGroup(self.bn); if not ok and why ~= "empty" and why ~= "noraid" then U.Why(ok, why) end end
                U.RefreshBossBar()
                if page and page:IsShown() then U.Refresh() end
            end)
            if R.AI and R.AI.Tip then R.AI.Tip(b, L("BOSS 一键切队", "Boss Group Switch"), function() return b.bn and bossTipLines(b.bn) or {} end) end
            b:Hide()
            f.btns[i] = b
        end
        f.foot = fs(f, 8, -100, 420, "GameFontHighlightSmall")
        if f.foot.SetTextColor then f.foot:SetTextColor(0.6, 0.6, 0.6) end
        f.foot:SetText(L("左键点BOSS名=直接改分组 · 右键=存当前1~4队 · 可拖动", "L-click boss=apply groups · R-click=save G1-4 · drag to move"))
        f:Hide()
        bbar = f
        U.bossBar = f
    end
    if forceShow or not bbar:IsShown() then bbar:Show(); U.RefreshBossBar(); return true end
    bbar:Hide(); return false
end
