-- 套装页：T1（海加尔峰）各职业 / 定位的套装效果（数据 = 小程序 / 网站「T1 套装」同一份 tier1）
-- Beta 客户端里套装件属性是隐藏的，只有套装效果；上线前可能改
-- 10-07 用户：每个专精一张卡（左边专精图标），每条套装效果前加技能图标；职业按钮加图标，本职业高亮
-- 12-14 用户「T1套装和高手配装都更新成最新的」：数据换成团本开门后的游戏内数据（scripts/gi_forever_tier1_update.py → tier1.json → Data.tier）；
--   最上面加一张「怎么拿」卡（本职业的腐化兑换物分组 + 各部位掉落首领 + 制作件），效果下面灰字写备注（暂译 / 中英不一致 / 改动）
local _, ns = ...; ns = _G.GearInsightForever or ns

local page, cur
local CARD_W = 600

local function icon(name, size)
    if not name or name == "" then return "" end
    return "|TInterface\\Icons\\" .. name .. ":" .. (size or 16) .. ":" .. (size or 16) .. ":0:0:64:64:5:59:5:59|t"
end

local function getCard(i)
    local c = page.cards[i]
    if c then return c end
    c = CreateFrame("Frame", nil, page.child)
    c:SetWidth(CARD_W)
    local bg = c:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, 0.04)
    c.ic = c:CreateTexture(nil, "ARTWORK"); c.ic:SetSize(40, 40); c.ic:SetPoint("TOPLEFT", 8, -8)
    c.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.name:SetPoint("TOPLEFT", 56, -8); c.name:SetPoint("RIGHT", -8, 0); c.name:SetJustifyH("LEFT")
    c.sub = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.sub:SetPoint("TOPLEFT", 56, -26); c.sub:SetPoint("RIGHT", -8, 0); c.sub:SetJustifyH("LEFT")
    c.body = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.body:SetPoint("TOPLEFT", 56, -46); c.body:SetWidth(CARD_W - 66)
    c.body:SetJustifyH("LEFT"); c.body:SetSpacing(4)
    page.cards[i] = c
    return c
end

-- 「怎么拿」卡：本职业的兑换物分组（守望者 / 哨兵 / 先驱）+ 各部位掉落首领（查不到的标待确认）+ 制作件
local function acqCard(n, y)
    local a = ns.Data.tier and ns.Data.tier.acq
    if not a then return n, y end
    local grp, grpEn
    for _, s in ipairs(ns.Data.tier.sets or {}) do
        if s.cls == cur and s.grp then grp, grpEn = s.grp, s.grpEn; break end
    end
    n = n + 1
    local c = getCard(n)
    c:ClearAllPoints(); c:SetPoint("TOPLEFT", 4, y)
    c.ic:SetTexture("Interface\\Icons\\inv_misc_bag_10_blue")
    c.name:SetText("|cffffd100" .. ns.L("怎么拿", "How to get it") .. "|r")
    c.sub:SetText(ns.EnSafe(grp and ns.L("本职业兑换物：" .. grp .. "的腐化 X · 每套最多穿 " .. (a.max or 6) .. " 件",
        "Your tokens: Corrupted X of the " .. (grpEn or "") .. " - wear up to " .. (a.max or 6) .. " pieces") or ""))
    local lines = {}
    for _, t in ipairs(a.tok or {}) do
        lines[#lines + 1] = "|cff33ff99" .. ns.L(t.s, t.sEn) .. "|r  " .. (t.tbd and "|cff9a9a9a" or "") .. ns.EnSafe(ns.L(t.src, t.srcEn)) .. (t.tbd and "|r" or "")
    end
    lines[#lines + 1] = "|cff9a9a9a" .. ns.EnSafe(ns.L(a.token, a.tokenEn)) .. "|r"
    lines[#lines + 1] = "|cff9a9a9a" .. ns.EnSafe(ns.L(a.craft, a.craftEn)) .. "|r"
    c.body:SetText(table.concat(lines, "\n"))
    local h = 54 + c.body:GetStringHeight()
    c:SetHeight(h)
    c:Show()
    return n, y - h - 8
end

local function refresh()
    if not page then return end
    for _, b in ipairs(page.classBtns) do b.sel:SetShown(b.cls == cur) end
    for _, c in ipairs(page.cards) do c:Hide() end
    local y, n = -4, 0
    n, y = acqCard(n, y)
    for _, s in ipairs(ns.Data.tier.sets or {}) do
        if s.cls == cur then
            n = n + 1
            local c = getCard(n)
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", 4, y)
            c.ic:SetTexture("Interface\\Icons\\" .. (s.si or "inv_misc_questionmark"))
            c.name:SetText("|cffffd100" .. ns.L(s.n, s.nEn) .. "|r")
            c.sub:SetText(ns.EnSafe(ns.L(s.role, s.roleEn) .. " · " .. ns.L(s.spec, s.specEn)))   -- 10-07 用户截图「这有英文」：中文界面不再附英文套装名
            local lines = {}
            for _, b in ipairs(s.b) do
                lines[#lines + 1] = icon(b.i, 16) .. " |cff33ff99" .. b.p .. ns.L(" 件", "-pc") .. "|r  " .. ns.EnSafe(ns.L(b.cn, b.en))
                local nt = ns.L(b.nt, b.ntEn)
                if nt and nt ~= "" then lines[#lines + 1] = "      |cff9a9a9a" .. ns.EnSafe(nt) .. "|r" end
            end
            c.body:SetText(table.concat(lines, "\n"))
            local h = 54 + c.body:GetStringHeight()
            c:SetHeight(h)
            c:Show()
            y = y - h - 8
        end
    end
    if n <= 1 then
        local c = getCard(n + 1)
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", 4, y)
        c.ic:SetTexture("Interface\\Icons\\inv_misc_questionmark")
        c.name:SetText(ns.L("这个职业还没有 T1 数据", "No Tier 1 data for this class yet"))
        c.sub:SetText(""); c.body:SetText(""); c:SetHeight(56); c:Show()
        y = y - 64
    end
    page.child:SetHeight(-y + 4)
end

local function build(p)
    page = p
    p.cards = {}
    ns.PageHeader(p, ns.L("T1 套装", "Tier 1 sets"),
        ns.L("团本已开 · 每套 10 件（4 件制作 + 6 件腐化兑换），最多穿 6 件 · 效果为游戏内已确认（12-14）",
            "Raids are open - 10 items per set (4 crafted + 6 from tokens), wear up to 6 - bonuses as confirmed in game (Dec 14)"))
    p.classBtns = ns.ClassBar(p, -38, function(cls) cur = cls; refresh() end)
    local _, c = ns.Scroll(p, 6, -70, 616, 474 - 70 - 12)
    p.child = c
    cur = ns.MyClass()
end

ns.RegisterPage({ key = "tier", order = 3, title = ns.L("T1 套装", "Tier 1"), build = build, refresh = refresh })
