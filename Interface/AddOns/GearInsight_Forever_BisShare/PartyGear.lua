-- 组队 → 「队伍装备」子页签（11-14 BIS 撞装，设计稿 docs/forever-bis-conflict-design.md §4.1 / §4.2；画板 1、2）
--   数据和通信全在信标 GearInsight_Forever_Group/BisShare.lua（ns.BisShare）；这里只画，不发插件消息（发 R 也走 BS.Request）
--   两种看法：按队友（我自己一行 + 每个队友一行，点开看撞的每一件）/ 按物品（按首领分组，每件谁要、掉率、份额）
--   不在队里也能看（只有我自己那行 = 设计稿 P1「只看自己」）；在队里自动和队友交换
-- 11-28 用户「这个也要继续设计下，多一些视觉元素」：物品行两行（图标 + 品质色边框 + 品质色名 / 灰字 部位 · 来源）、掉率色条、
--   「独享 / 冲突 + 对方职业色名」徽章、已拿到打勾变灰；队友头部 职业图标 + 「还差 N 件」进度条；底部「去哪刷」汇总条 + 不在队伍的居中说明
--   纹理全用游戏自带；⛔ _GroupUI 内存闸 600 KB（另有子任务也往这里加），别在这里放数据表
-- 11-28 1.6.2 解除 HOLD（用户「都加进去」），和 BisShare.lua 一起搬进按需子插件 GearInsight_Forever_BisShare
local _, ns = ...; ns = _G.GearInsightForever or ns
local BS = ns.BisShare
if not BS then return end

local PG = {}
ns.PartyGear = PG
local L = function(cn, en) return ns.L(cn, en) end
local GOLD, DIM, ORANGE, GREEN = "|cffffd200", "|cff8a93a6", "|cffff9a3d", "|cff7ee08a"
local QC = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000" }   -- 品质色（GetItemQualityColor 同值，测试不依赖全局）
local TEX_Q, TEX_CK = "Interface\\Icons\\INV_Misc_QuestionMark", "Interface\\RaidFrame\\ReadyCheck-Ready"
local H = { item = 32, person = 30, boss = 22, sum = 40, empty = 60, note = 20 }
PG.view = "mate"        -- "mate" 按队友 / "item" 按物品
PG.open = {}            -- 展开的行：[短名 / "me"] = true
PG.open.me = true

local function seg(parent, text, w, onClick)
    return (ns.SegButton or ns.Button)(parent, text, w, 22, onClick)
end
local function sel(b, on) if ns.SegSelect then ns.SegSelect(b, on) end end
local function tip(owner, title, body)
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(title, 1, 0.82, 0)
        if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function slotName(key) local n = key and BS.SLOT_NAME[key]; return n and L(n[1], n[2]) or "" end
local function pctText(x) return math.floor(x * 100 + 0.5) .. "%" end
local function cname(c) return "|cff" .. BS.Hex(c.cls) .. c.name .. "|r" end

-- ---------- 物品显示信息（名字 / 品质 / 图标 / 来源）----------
-- 名字回退链在 BS.ItemName：客户端缓存 → 掉落索引中文 → BiS 数据中文名（ns.BisCuratedName）→ 都没有才「#ID」
function PG.Item(id)
    local nm, link, q = BS.ItemName(id)
    local inf = ns.BisItemInfo and ns.BisItemInfo(id)
    local ic = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or (GetItemIcon and GetItemIcon(id))
    if ns.Secret(ic) then ic = nil end
    if not ic and inf and inf.i ~= "" then ic = "Interface\\Icons\\" .. inf.i end
    local dd, b = BS.Where(id)
    local src
    if dd then
        local bn = BS.BossName(dd, b)
        src = (BS.DungeonName(dd) or "?") .. (bn and (" · " .. bn) or "")
    elseif inf and inf.s ~= "" then
        src = L(inf.s, inf.sEn ~= "" and inf.sEn or inf.s)
    end
    return nm, q or 1, ic or TEX_Q, src or "", link, inf and inf.slot or ""
end

-- 徽章：没别人要 = 「独享」绿；有人要 = 「冲突 + 对方职业色名（+N）」，对方是 BIS 橙、只是提升金；我不要的件 = 「N 人要」
function PG.Badge(claim, mineNeeds)
    local o, hard = {}, false
    for _, c in ipairs(claim) do if not c.me then o[#o + 1] = c; hard = hard or c.bis end end
    if not mineNeeds then return string.format(L("%d 人要", "%d want"), #claim), 0.55, 0.6, 0.7 end
    if #o == 0 then return L("独享", "Yours"), 0.35, 0.85, 0.45 end
    local s = L("冲突 ", "vs ") .. cname(o[1]) .. ((#o > 1) and (" +" .. (#o - 1)) or "")
    if hard then return s, 1, 0.55, 0.2 end
    return s, 1, 0.82, 0
end

-- 进度：BIS 已有 / 总数（d > 0 只数这本掉的）；不公开 / 没数据 → 0, 0
function PG.Progress(e, d)
    local have, tot = 0, 0
    if e and e.o ~= false then
        for _, v in pairs(e.bis or {}) do
            if v and v.id and (d <= 0 or BS.Where(v.id) == d) then
                tot = tot + 1
                if v.got then have = have + 1 end
            end
        end
    end
    return have, tot
end

-- ---------- 数据 → 一行一行 ----------
-- 我的份额 + 机会那一小段：「1/3 份 · 每趟约 6%（理论）」/「礼让」/「独享」
function PG.ShareText(id, mineNeed, claim)
    if #claim <= 1 then
        local p = BS.DropPct(id)
        return GREEN .. L("独享", "yours") .. "|r" .. (p and string.format(L(" · 掉率 %d%%", " - drop %d%%"), math.floor(p + 0.5)) or "")
    end
    local share = BS.Share(mineNeed and mineNeed.bis, claim, BS.DB().bisFirst)
    if share <= 0 then return DIM .. L("礼让（他 BIS）", "yield (their BIS)") .. "|r" end
    local s = string.format(L("1/%d 份", "1/%d share"), math.floor(1 / share + 0.5))
    local ch = BS.Chance(BS.DropPct(id), share)
    if ch then
        s = s .. string.format(L(" · 每趟约 %s，平均 %d 趟", " - ~%s/run, ~%d runs"), pctText(ch), math.ceil(1 / ch))
            .. DIM .. L("（理论）", " (theory)") .. "|r"
    else
        s = s .. DIM .. L(" · 掉率未知", " - drop rate unknown") .. "|r"
    end
    return s
end

-- 队里每个人（含我）这本的需求：{ { key, name, cls, lv, e, needs, me, guess, rec } }
function PG.People(d)
    local out = {}
    local me = BS.Mine()
    out[1] = { key = "me", name = L("你", "You"), cls = me.cls, lv = me.lv, e = me, needs = BS.Needs(me, d), me = true }
    for _, m in ipairs(BS.Members()) do
        local rec = BS.mates[m.name]
        local e, guess = rec and rec.e, false
        if not e then e = BS.Guess(m.cls, m.lv); guess = e ~= nil end
        out[#out + 1] = { key = m.name, name = m.name, cls = m.cls or (e and e.cls), lv = m.lv or (e and e.lv), e = e,
            needs = e and BS.Needs(e, d) or {}, guess = guess, rec = rec, full = m.full }
    end
    return out
end
-- 一件东西谁要：{ { name, cls, bis, me, guess } }
local function claimOf(people, id)
    local c = {}
    for _, p in ipairs(people) do
        local n = p.needs[id]
        if n then c[#c + 1] = { name = p.name, cls = p.cls, bis = n.bis, me = p.me, guess = p.guess } end
    end
    return c
end

-- 状态小字：未装 GI · 推测 / 不公开 / 过期 / 对方插件旧 / 刚同步
function PG.Status(p)
    if p.me then return "" end
    if not p.rec then return DIM .. L("未装 GI · 推测", "no GI - guessed") .. "|r" end
    if p.rec.e and p.rec.e.o == false then return DIM .. L("不公开", "private") .. "|r" end
    if BS.Stale(p.rec) then return DIM .. L("过期", "stale") .. "|r" end
    local mine = ns.AddonVersion and ns.AddonVersion() or ""
    local his = p.rec.e and p.rec.e.dv or ""
    if his ~= "" and mine ~= "" and his < mine then return DIM .. L("对方插件旧", "older addon") .. "|r" end
    local ago = (GetTime and GetTime() or 0) - (p.rec.seen or 0)
    return GREEN .. (ago < 60 and L("刚同步", "synced") or L("已同步", "synced")) .. "|r"
end

-- 一件物品的行：tag = 「BIS / 提升 / 硬撞…」小标；slot = 槽位键；mineN = 我对它的需求（nil = 我不要）
local function itemLine(people, id, tag, slot, mineN, extra)
    local nm, q, ic, src, _, islot = PG.Item(id)
    local claim = claimOf(people, id)
    local sn = slotName(slot); if sn == "" then sn = islot end
    local ln = { kind = "item", id = id, nm = nm, q = q, ic = ic, src = src, slot = sn, claim = claim, p = BS.DropPct(id),
        left = "    " .. tag .. nm, mid = DIM .. sn .. ((src ~= "") and (" · " .. src) or "") .. "|r",
        right = mineN and PG.ShareText(id, mineN, claim) or (DIM .. string.format(L("%d 人要", "%d want"), #claim) .. "|r") }
    ln.tag, ln.contested = tag, #claim > 1 and mineN ~= nil
    ln.badge, ln.br, ln.bg, ln.bb = PG.Badge(claim, mineN)
    for k, v in pairs(extra or {}) do ln[k] = v end
    return ln
end

-- 「去哪刷」：我要的件按 副本（全部）/ 首领（本副本）数，前 3 名 + 任务 / 商人等其它
function PG.Where(needs, d)
    local cnt, keys, other, n = {}, {}, 0, 0
    for id in pairs(needs) do
        n = n + 1
        local dd, b = BS.Where(id)
        local k = dd and ((d > 0) and (dd * 1000 + b) or dd)
        if k then
            if not cnt[k] then cnt[k] = 0; keys[#keys + 1] = k end
            cnt[k] = cnt[k] + 1
        else other = other + 1 end
    end
    table.sort(keys, function(a, b) if cnt[a] ~= cnt[b] then return cnt[a] > cnt[b] end return a < b end)
    local t = {}
    for i = 1, math.min(3, #keys) do
        local k = keys[i]
        local nm = (d > 0) and BS.BossName(math.floor(k / 1000), k % 1000) or BS.DungeonName(k)
        t[#t + 1] = GOLD .. (nm or "?") .. "|r " .. string.format(L("%d 件", "%d"), cnt[k])
    end
    if other > 0 then t[#t + 1] = DIM .. string.format(L("任务 / 商人等 %d 件", "quest/vendor %d"), other) .. "|r" end
    return n, table.concat(t, DIM .. " · |r")
end

-- 组装要画的行。每行 = { kind, left, mid, right, …画图用的字段 }
function PG.Lines(d)
    local lines = {}
    local people = PG.People(d)
    local me = people[1]
    local function add(t) lines[#lines + 1] = t end
    if PG.view == "mate" then
        -- 我自己
        local nb, nu, solo = 0, 0, 0
        for id, n in pairs(me.needs) do
            if n.bis then nb = nb + 1 else nu = nu + 1 end
            if #claimOf(people, id) <= 1 then solo = solo + 1 end
        end
        local hv, tt = PG.Progress(me.e, d)
        add({ kind = "person", key = "me", cls = me.cls, have = hv, tot = tt, need = nb,
            left = "|cff" .. BS.Hex(me.cls) .. L("你", "You") .. "|r" .. DIM .. "  Lv" .. (me.lv or "?") .. "|r",
            mid = string.format(L("要 %d 件（BIS %d · 提升 %d）", "need %d (BIS %d - upg %d)"), nb + nu, nb, nu),
            right = GREEN .. string.format(L("独享 %d", "solo %d"), solo) .. "|r" })
        if PG.open.me then
            local ids, got = {}, {}
            for id in pairs(me.needs) do ids[#ids + 1] = id end
            for i, v in pairs(me.e.bis or {}) do
                if v.id and (d <= 0 or BS.Where(v.id) == d) then
                    -- 手动标了「不需要」的 BIS（灰着，右键改回来）；真拿到了的（打勾变灰，排最后）
                    if BS.Skipped(v.id) then ids[#ids + 1] = v.id elseif v.got then got[#got + 1] = { v.id, BS.SLOTS and BS.SLOTS[i] } end
                end
            end
            table.sort(ids, function(a, b)
                local na, nb2 = me.needs[a], me.needs[b]
                if (na and 1 or 0) ~= (nb2 and 1 or 0) then return na and true or false end
                if na and nb2 and na.bis ~= nb2.bis then return na.bis end
                return a < b
            end)
            for _, id in ipairs(ids) do
                local n = me.needs[id]
                add(itemLine(people, id, n and (n.bis and (ORANGE .. "BIS|r ") or L("提升 ", "upg ")) or (DIM .. L("不需要 ", "skip ")),
                    n and n.slot, n, { mine = true, skip = not n, right = not n and (DIM .. L("右键恢复", "right-click to undo") .. "|r") or nil,
                      badge = not n and L("已让出", "Skipped") or nil }))
            end
            table.sort(got, function(a, b) return a[1] < b[1] end)
            for _, g in ipairs(got) do
                add(itemLine(people, g[1], GREEN .. L("已有 ", "got ") .. "|r", g[2], nil,
                    { got = true, badge = L("已获得", "Owned"), br = 0.5, bg = 0.55, bb = 0.6, right = "" }))
            end
            if #ids + #got == 0 then
                add({ kind = "note", left = "    " .. DIM .. ((d > 0) and L("这本没有你要的 BIS / 提升", "Nothing you need drops here")
                    or L("BIS 全拿到了", "All BIS collected")) .. "|r" })
            end
        end
        -- 队友
        for i = 2, #people do
            local p = people[i]
            local cmp = BS.Compare(me.needs, p.needs)
            local cnt = 0
            for _ in pairs(p.needs) do cnt = cnt + 1 end
            local hv2, tt2 = PG.Progress(p.e, d)
            add({ kind = "person", key = p.key, cls = p.cls, pct = cmp.pct, hot = cmp.pct > 50, have = hv2, tot = tt2,
                left = "|cff" .. BS.Hex(p.cls) .. p.name .. "|r" .. DIM .. "  Lv" .. (p.lv or "?") .. "|r",
                mid = string.format(L("要 %d · 撞 %d 件", "needs %d - %d shared"), cnt, cmp.n)
                    .. ((cmp.n > 0) and (((cmp.pct > 50) and ORANGE or GOLD) .. "（" .. cmp.pct .. "%）|r") or ""),
                right = PG.Status(p) })
            if PG.open[p.key] then
                for _, it in ipairs(cmp.items) do
                    local kn = BS.KIND_NAME[it.kind]
                    add(itemLine(people, it.id, ((it.kind == "hard") and ORANGE or (it.kind == "soft") and GOLD or DIM) .. L(kn[1], kn[2]) .. "|r ",
                        it.me.slot or it.him.slot, it.me))
                end
                if cmp.n == 0 then add({ kind = "note", left = "    " .. DIM .. L("和你不撞", "No overlap with you") .. "|r" }) end
            end
        end
    else
        -- 按物品：按 副本 → 首领 分组
        local all = {}
        for _, p in ipairs(people) do for id in pairs(p.needs) do all[id] = true end end
        local groups, order = {}, {}
        for id in pairs(all) do
            local dd, b = BS.Where(id)
            local gk = dd and (dd * 1000 + b) or 0
            if not groups[gk] then groups[gk] = {}; order[#order + 1] = gk end
            table.insert(groups[gk], id)
        end
        table.sort(order)
        local nextB = (d > 0) and BS.NextBoss(d) or nil
        for _, gk in ipairs(order) do
            local dd, b = math.floor(gk / 1000), gk % 1000
            local killed = d > 0 and dd == d and BS.killed[b]
            local nm = (gk == 0) and L("任务 / 制造 / 商人 / 野外", "Quest / craft / vendor / world")
                or (((d <= 0) and ((BS.DungeonName(dd) or "?") .. " · ") or "") .. (BS.BossName(dd, b) or "?"))
            add({ kind = "boss", dim = killed, quest = gk == 0,
                left = (killed and DIM or GOLD) .. nm .. "|r" .. DIM .. string.format(L("  %d 件", "  %d items"), #groups[gk]) .. "|r"
                    .. ((nextB and dd == d and b == nextB) and (GREEN .. L("  ← 下一个", "  <- next") .. "|r") or "")
                    .. (killed and (DIM .. L("  已打", "  done") .. "|r") or "") })
            table.sort(groups[gk])
            for _, id in ipairs(groups[gk]) do
                local slot
                for _, p in ipairs(people) do if p.needs[id] and p.needs[id].slot then slot = p.needs[id].slot end end
                local ln = itemLine(people, id, "", slot, me.needs[id], { dim = killed })
                ln.mid = BS.ClaimText(ln.claim)   -- 按物品：第二行写谁要
                add(ln)
            end
        end
        if #order == 0 then add({ kind = "note", left = DIM .. L("这本队里没人要东西", "Nobody in the group needs anything here") .. "|r" }) end
    end
    -- 底部：「去哪刷」汇总条（只用已有的掉落索引 / BiS 来源）+ 不在队伍的居中说明
    local n, wh = PG.Where(me.needs, d)
    if n > 0 and wh ~= "" then
        add({ kind = "sum", left = GOLD .. ((d > 0) and string.format(L("这本你还差 %d 件 · 掉得最多的首领", "%d left here - top bosses"), n)
            or string.format(L("你还差 %d 件 · 最值得刷", "%d left - best places"), n)) .. "|r", mid = wh })
    end
    if #people == 1 then
        add({ kind = "empty", left = L("不在队伍里", "Not in a group"),
            mid = DIM .. L("现在只看你自己。进队后自动和装了 GI 的队友交换需求（静默插件消息，不发聊天）",
                "Only you for now. Party members with GI exchange needs automatically (silent addon messages)") .. "|r" })
    end
    return lines, people
end

-- 页头一句：「影牙城堡 · 你要 6 件，5 件有人抢（80%）」
function PG.Summary(d, people)
    local me = people[1]
    local tot, hot, n, nh = BS.Total(me.needs), 0, 0, 0
    for id, nd in pairs(me.needs) do
        n = n + 1
        if #claimOf(people, id) > 1 then hot = hot + nd.w; nh = nh + 1 end
    end
    local where = (d > 0) and BS.DungeonName(d) or L("全部（17 槽 BIS，不限副本）", "All (every BIS slot)")
    if n == 0 then return GOLD .. where .. "|r  " .. DIM .. L("你没有要的", "nothing you need") .. "|r" end
    local s = GOLD .. where .. "|r  " .. string.format(L("你要 %d 件", "you need %d"), n)
    if #people > 1 then
        s = s .. string.format(L("，%d 件有人抢（%d%%）", ", %d contested (%d%%)"), nh, (tot > 0) and math.floor(hot / tot * 100 + 0.5) or 0)
    end
    return s
end

-- ---------- 界面 ----------
-- 11-28 省内存：界面代码（建框 / 摆行 / 设置框 / 重画）以源码字符串放着，第一次打开「队伍装备」才 loadstring 编译（同 DungeonNavData 的做法）：
--   _GroupUI 加载时只占字符串字节（约为编译后函数原型的 1/3），没点过这个子页签的人不付编译后的内存。⛔ 字符串里别写 ]==]
local UI_SRC = [==[
local PG, BS, ns, L, seg, sel, tip, QC, H, TEX_CK = ...
local GOLD, DIM, ORANGE, GREEN = "|cffffd200", "|cff8a93a6", "|cffff9a3d", "|cff7ee08a"
local function fs(r, tmpl) local f = r:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlightSmall"); f:SetJustifyH("LEFT"); f:SetWordWrap(false); return f end
local function tx(r, layer, c) local t = r:CreateTexture(nil, layer); if c then t:SetColorTexture(c[1], c[2], c[3], c[4]) end; return t end
local function rowFrame(parent)
    local r = CreateFrame("Button", nil, parent)
    r.bg = tx(r, "BACKGROUND", { 1, 1, 1, 0 }); r.bg:SetAllPoints()
    r.hl = tx(r, "HIGHLIGHT", { 1, 0.82, 0, 0.08 }); r.hl:SetAllPoints()
    r.qb = tx(r, "BORDER", { 1, 1, 1, 1 })          -- 品质色边框（图标后面大 2 像素的色块）
    r.ic = tx(r, "ARTWORK")
    r.ck = tx(r, "OVERLAY"); r.ck:SetTexture(TEX_CK); r.ck:SetSize(14, 14); r.ck:SetPoint("BOTTOMRIGHT", r.ic, 3, -3)
    r.tog = tx(r, "ARTWORK"); r.tog:SetSize(12, 12); r.tog:SetPoint("LEFT", 4, 0)
    r.l, r.m, r.rt, r.r2 = fs(r), fs(r), fs(r), fs(r)
    r.rt:SetJustifyH("RIGHT"); r.r2:SetJustifyH("RIGHT")
    r.bdg = fs(r); r.bdgBg = tx(r, "ARTWORK", { 1, 1, 1, 0.2 })
    r.bdgBg:SetPoint("TOPLEFT", r.bdg, -4, 2); r.bdgBg:SetPoint("BOTTOMRIGHT", r.bdg, 4, -2)
    r.barBg = tx(r, "ARTWORK", { 0.13, 0.2, 0.3, 1 }); r.bar = tx(r, "OVERLAY", { 1, 1, 1, 1 })
    r.bar:SetPoint("LEFT", r.barBg, "LEFT", 0, 0)
    if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r:SetScript("OnClick", function(self, btn)
        local ln = self.ln
        if not ln then return end
        if ln.kind == "person" then
            PG.open[ln.key] = (not PG.open[ln.key]) or nil
            PG.Refresh()
        elseif ln.kind == "item" and ln.mine and btn == "RightButton" then
            BS.ToggleSkip(ln.id)   -- 自己的件：右键 = 标「不需要」/ 改回来
            PG.Refresh()
        elseif ln.kind == "item" and IsModifiedClick and IsModifiedClick("CHATLINK") then
            local _, link = BS.ItemName(ln.id)
            if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        end
    end)
    r:SetScript("OnEnter", function(self)
        local ln = self.ln
        if not (ln and ln.id) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(ln.id) else GameTooltip:SetHyperlink("item:" .. ln.id) end
        -- 原生提示后追加：来源 / 掉率 / 队里谁要（客户端没缓存时原生提示是空的，这几行照样有）
        if (GameTooltip:NumLines() or 0) == 0 then GameTooltip:AddLine("|cff" .. QC[ln.q or 1] .. ln.nm .. "|r") end
        if ln.src ~= "" then GameTooltip:AddDoubleLine(L("来源", "Source"), ln.src, 0.6, 0.8, 1, 1, 1, 1) end
        if ln.p then GameTooltip:AddDoubleLine(L("掉率", "Drop rate"), math.floor(ln.p + 0.5) .. "%", 0.6, 0.8, 1, 1, 1, 1) end
        if #ln.claim > 0 then GameTooltip:AddLine(L("队里谁要：", "Wanted by: ") .. BS.ClaimText(ln.claim), 1, 1, 1, true) end
        if ln.mine then GameTooltip:AddLine(L("右键：标「不需要」/ 改回来（让给队友，不再算进撞装）", "Right-click: mark as not needed / undo"), 0.6, 0.8, 1, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

-- 色条：x 从 0 到 1，lo→hi 两色插值（掉率：低红高绿）
local function barSet(r, x, w, col)
    r.barBg:SetWidth(w); r.barBg:SetHeight(6)
    r.bar:SetHeight(6); r.bar:SetWidth(math.max(1, w * math.min(1, math.max(0, x))))
    r.bar:SetColorTexture(col[1], col[2], col[3], 1)
    r.barBg:Show(); r.bar:SetShown(x > 0)
end
local function heat(p) local t = math.min(1, (p or 0) / 25); return { 1 - 0.65 * t, 0.3 + 0.55 * t, 0.3 + 0.1 * t } end

-- 一行怎么摆（W = 行宽）
local function layout(r, ln, W)
    local k = ln.kind
    local item, person = k == "item", k == "person"
    for _, w in ipairs({ r.qb, r.ic, r.ck, r.tog, r.bdg, r.bdgBg, r.barBg, r.bar, r.r2 }) do w:Hide() end
    r.l:ClearAllPoints(); r.m:ClearAllPoints(); r.rt:ClearAllPoints(); r.r2:ClearAllPoints()
    local fo = _G[k == "empty" and "GameFontNormal" or "GameFontHighlightSmall"]
    if fo then r.l:SetFontObject(fo) end
    r.l:SetJustifyH(k == "empty" and "CENTER" or "LEFT"); r.m:SetJustifyH(k == "empty" and "CENTER" or "LEFT"); r.m:SetWordWrap(k == "empty")
    r.l:SetText(ln.left or ""); r.m:SetText(""); r.rt:SetText("")
    r.bg:SetColorTexture(1, 1, 1, person and 0.06 or (k == "boss") and 0.03 or 0)
    r:SetAlpha((ln.dim or ln.skip or ln.got) and 0.5 or 1)
    if item then
        local x = (PG.view == "item") and 8 or 20
        r.qb:SetSize(28, 28); r.qb:SetPoint("LEFT", x - 1, 0)
        local c = QC[ln.q] or QC[1]
        r.qb:SetColorTexture(tonumber(c:sub(1, 2), 16) / 255, tonumber(c:sub(3, 4), 16) / 255, tonumber(c:sub(5, 6), 16) / 255, 0.9)
        r.ic:SetSize(26, 26); r.ic:SetPoint("LEFT", x, 0); r.ic:SetTexture(ln.ic); r.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.qb:Show(); r.ic:Show(); r.ck:SetShown(ln.got and true or false)
        local tx0 = x + 32
        r.l:SetText((ln.tag or "") .. "|cff" .. c .. ln.nm .. "|r")
        r.l:SetPoint("TOPLEFT", tx0, -3); r.l:SetWidth(W - tx0 - 130)
        r.bdg:SetText(ln.badge or ""); r.bdg:SetPoint("TOPRIGHT", -8, -4)
        r.bdgBg:SetColorTexture(ln.br or 1, ln.bg or 1, ln.bb or 1, 0.22)
        r.bdg:SetTextColor(ln.br or 1, ln.bg or 1, ln.bb or 1)
        r.bdg:SetShown(ln.badge ~= nil); r.bdgBg:SetShown(ln.badge ~= nil)
        -- 第二行：灰字 部位 · 来源（按物品 = 谁要）；右边：争的件写份额 / 机会，独享写掉率色条
        local rw = ln.contested and 190 or 80
        r.m:SetText(ln.mid); r.m:SetPoint("BOTTOMLEFT", tx0, 3); r.m:SetWidth(W - tx0 - rw - 6)
        r.r2:SetPoint("BOTTOMRIGHT", -4, 3); r.r2:SetWidth(rw); r.r2:Show()
        if ln.contested or ln.skip then
            r.r2:SetText(ln.right or "")
        elseif ln.p then
            barSet(r, ln.p / 30, 40, heat(ln.p)); r.barBg:ClearAllPoints(); r.barBg:SetPoint("BOTTOMRIGHT", -40, 6)
            r.r2:SetText(DIM .. math.floor(ln.p + 0.5) .. "%|r"); r.r2:SetWidth(34)
        else r.r2:SetText("") end
    elseif person then
        r.tog:SetTexture(PG.open[ln.key] and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up"); r.tog:Show()
        local tc = ln.cls and ((CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[ln.cls]) or (ns.DungeonChat and ns.DungeonChat.CLS_TC or {})[ln.cls])
        if tc then
            r.ic:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"); r.ic:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
            r.ic:SetSize(22, 22); r.ic:SetPoint("LEFT", 20, 0); r.ic:Show()
        end
        r.l:SetText((ln.left or "") .. "  " .. (ln.right or "")); r.l:SetPoint("TOPLEFT", 48, -3); r.l:SetWidth(W - 48 - 120)
        r.m:SetText(DIM .. (ln.mid or "") .. "|r"); r.m:SetPoint("BOTTOMLEFT", 48, 3); r.m:SetWidth(W - 48 - 120)
        if (ln.tot or 0) > 0 then
            local left = ln.tot - ln.have
            barSet(r, ln.have / ln.tot, 90, (left == 0) and { 0.35, 0.85, 0.45 } or { 0.29, 0.64, 1 })
            r.barBg:ClearAllPoints(); r.barBg:SetPoint("TOPRIGHT", -8, -7)
            r.r2:SetText((left == 0) and (GREEN .. L("BIS 齐了", "BIS done") .. "|r")
                or (string.format(L("还差 %d 件", "%d to go"), left) .. DIM .. "  " .. ln.have .. "/" .. ln.tot .. "|r"))
            r.r2:SetPoint("BOTTOMRIGHT", -8, 3); r.r2:SetWidth(120); r.r2:Show()
        end
    elseif k == "boss" then
        r.ic:SetTexture(ln.quest and "Interface\\GossipFrame\\AvailableQuestIcon" or "Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
        r.ic:SetTexCoord(0, 1, 0, 1); r.ic:SetSize(14, 14); r.ic:SetPoint("LEFT", 4, 0); r.ic:Show()
        r.l:SetPoint("LEFT", 22, 0); r.l:SetWidth(W - 26)
    elseif k == "sum" or k == "empty" then
        r.bg:SetColorTexture(1, 0.82, 0, (k == "sum") and 0.06 or 0)
        if k == "sum" then
            r.ic:SetTexture("Interface\\Icons\\INV_Misc_Map_01"); r.ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            r.ic:SetSize(26, 26); r.ic:SetPoint("LEFT", 8, 0); r.ic:Show()
            r.l:SetPoint("TOPLEFT", 42, -5); r.l:SetWidth(W - 50)
            r.m:SetPoint("BOTTOMLEFT", 42, 5); r.m:SetWidth(W - 50)
        else
            r.l:SetPoint("TOP", 0, -8); r.l:SetWidth(W - 40)
            r.m:SetPoint("BOTTOM", 0, 8); r.m:SetWidth(W - 40)
        end
        r.m:SetText(ln.mid or "")
    else
        r.l:SetPoint("LEFT", 4, 0); r.l:SetWidth(W - 8)
    end
end

function PG.Build(pane)
    if rawget(pane, "_pg") then return pane._pg end
    local P = CreateFrame("Frame", nil, pane)
    P:SetAllPoints(pane)
    pane._pg = P
    PG.P = P
    local W = (pane.GetWidth and pane:GetWidth()) or 512
    if not W or W < 100 then W = 512 end
    P.w = W
    P.vMate = seg(P, L("按队友", "By player"), 70, function() PG.view = "mate"; PG.Refresh() end)
    P.vMate:SetPoint("TOPLEFT", 8, -6)
    P.vItem = seg(P, L("按物品", "By item"), 70, function() PG.view = "item"; PG.Refresh() end)
    P.vItem:SetPoint("LEFT", P.vMate, "RIGHT", 4, 0)
    P.sHere = seg(P, L("本副本", "This dungeon"), 70, function() BS.scopeAll = nil; BS.mineAt = nil; PG.Refresh() end)
    P.sHere:SetPoint("LEFT", P.vItem, "RIGHT", 12, 0)
    tip(P.sHere, L("本副本", "This dungeon"), L("只算当前副本（或组队页选的副本）掉的件；不在副本里 = 全部", "Only items from the current (or picked) dungeon"))
    P.sAll = seg(P, L("全部", "All"), 50, function() BS.scopeAll = true; BS.mineAt = nil; PG.Refresh() end)
    P.sAll:SetPoint("LEFT", P.sHere, "RIGHT", 4, 0)
    tip(P.sAll, L("全部", "All"), L("17 个部位的 BIS 全看，不限副本（提升件只在副本里算）", "Every BIS slot, any source"))
    P.cfg = seg(P, L("设置", "Options"), 50, function() PG.ToggleCfg() end)
    P.cfg:SetPoint("TOPRIGHT", -8, -6)
    P.post = seg(P, L("发到队伍", "Post"), 70, function()
        if BS.PostSummary() then ns.Print(L("已发到队伍：", "Posted: ") .. BS.SummaryText())
        else ns.Print(L("不在队伍里", "Not in a group")) end
    end)
    P.post:SetPoint("RIGHT", P.cfg, "LEFT", -4, 0)
    tip(P.post, L("发到队伍", "Post to party"), L("手动发一句汇总到队伍聊天（带 [Gearinsight插件]）：这本你要什么、和谁撞。只有点了才发", "Posts one summary line to party chat, only when you click"))
    P.sum = P:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    P.sum:SetPoint("TOPLEFT", 10, -36); P.sum:SetPoint("TOPRIGHT", -10, -36); P.sum:SetJustifyH("LEFT"); P.sum:SetWordWrap(false)
    local Hh = (pane.GetHeight and pane:GetHeight()) or 498
    if not Hh or Hh < 200 then Hh = 498 end
    local sf, c = ns.Scroll(P, 8, -56, W - 36, Hh - 56 - 26)
    P.sf, P.c = sf, c
    c:SetWidth(W - 36)
    P.rows = {}
    P.status = P:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    P.status:SetPoint("BOTTOMLEFT", 10, 8); P.status:SetPoint("BOTTOMRIGHT", -26, 8); P.status:SetJustifyH("LEFT"); P.status:SetWordWrap(false)
    return P
end

-- 设置小面板（§4.5）：公开 / 鼠标提示 / 掷骰小标 / 招人撞装 / BIS 优先 / 提升阈值
local CFG = {
    { "share", { "公开我的需求", "Share my needs" }, { "关了只看不发：队友那边显示「不公开」", "Off: you still see others, they see 'private'" } },
    { "tip", { "鼠标提示", "Item tooltip" }, { "物品鼠标提示里加一行「队伍需求：谁要」", "Adds 'party needs' to item tooltips" } },
    { "roll", { "掷骰小标", "Roll badge" }, { "掷骰框下面贴一行「2 人要：你 BIS · …」，只读，不替你点", "Read-only line under the roll frame" } },
    { "recruit", { "组队看撞装", "Recruit overlap" }, { "副本组队「来密」列表鼠标指名字时写和你撞几件（只给信息，不自动拒人）", "Shows overlap when hovering applicants" } },
    { "bisFirst", { "BIS 优先", "BIS first" }, { "份额怎么算：默认人人平分；开了 = 有人是 BIS 时只是提升的人份额记 0（礼让）", "Upgrade-only players yield to BIS players when splitting shares" } },
}
function PG.ToggleCfg()
    local P = PG.P
    if not P then return end
    if not rawget(P, "cfgBox") then
        local f = CreateFrame("Frame", nil, P, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(260, 26 * (#CFG + 1) + 12)
        f:SetPoint("TOPRIGHT", P.cfg, "BOTTOMRIGHT", 0, -4)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.045, 0.06, 0.98); f:SetBackdropBorderColor(0.6, 0.5, 0.2, 1)
        end
        local lvl = P.GetFrameLevel and P:GetFrameLevel()
        if lvl and f.SetFrameLevel then f:SetFrameLevel(lvl + 20) end
        f:EnableMouse(true)
        f.btns = {}
        for i, o in ipairs(CFG) do
            local b = seg(f, L(o[2][1], o[2][2]), 240, function() local db = BS.DB(); BS.Set(o[1], not db[o[1]]); PG.Refresh() end)
            b:SetPoint("TOPLEFT", 10, -6 - (i - 1) * 26)
            tip(b, L(o[2][1], o[2][2]), L(o[3][1], o[3][2]))
            f.btns[o[1]] = b
        end
        f.up = seg(f, "", 240, function()
            local v = BS.DB().upPct
            BS.Set("upPct", (v == 5) and 10 or (v == 10) and 0 or 5)
            PG.Refresh()
        end)
        f.up:SetPoint("TOPLEFT", 10, -6 - #CFG * 26)
        tip(f.up, L("提升阈值", "Upgrade threshold"), L("本副本里比你身上同部位高多少才算「提升」（0.5 分，软撞）；也可以只算 BIS", "How much better than your gear counts as an upgrade"))
        f:Hide()
        P.cfgBox = f
    end
    P.cfgBox:SetShown(not P.cfgBox:IsShown())
    PG.Refresh()
end

function PG.Refresh()
    local P = PG.P
    if not (P and P:IsVisible()) then return end
    sel(P.vMate, PG.view == "mate"); sel(P.vItem, PG.view == "item")
    sel(P.sHere, not BS.scopeAll); sel(P.sAll, BS.scopeAll and true or false)
    P.post:SetEnabled(BS.InGroup())
    if rawget(P, "cfgBox") and P.cfgBox:IsShown() then
        local db = BS.DB()
        for k, b in pairs(P.cfgBox.btns) do sel(b, db[k] and true or false) end
        local v = db.upPct
        P.cfgBox.up:SetText(L("提升阈值：", "Upgrade: ") .. ((v > 0) and ("≥ " .. v .. "%") or L("只算 BIS", "BIS only")))
        sel(P.cfgBox.up, true)
    end
    local d = BS.FocusD()
    local ok, lines, people = pcall(PG.Lines, d)
    if not ok then
        P.sum:SetText("|cffff6060" .. L("队伍装备出错（截图发给开发者）：", "Party gear error: ") .. tostring(lines) .. "|r")
        return
    end
    P.sum:SetText(PG.Summary(d, people))
    local W = P.w - 36
    local y = 0
    for i, ln in ipairs(lines) do
        local r = P.rows[i]
        if not r then r = rowFrame(P.c); P.rows[i] = r end
        r.ln = ln
        local gap = ((ln.kind == "boss" or ln.kind == "sum" or (ln.kind == "person" and ln.key ~= "me")) and i > 1) and 4 or 0
        if ln.kind == "empty" then gap = 12 end
        y = y + gap
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetWidth(W); r:SetHeight(H[ln.kind] or H.note)
        local okL, err = pcall(layout, r, ln, W)
        if not okL then r.l:SetText("|cffff6060" .. tostring(err) .. "|r") end
        r:Show()
        y = y + (H[ln.kind] or H.note)
    end
    for i = #lines + 1, #P.rows do P.rows[i]:Hide(); P.rows[i].ln = nil end
    P.c:SetHeight(math.max(10, y))
    -- 状态行：渠道 + 几个人装了 GI
    local n, withGi = 0, 0
    for i = 2, #people do n = n + 1; if people[i].rec then withGi = withGi + 1 end end
    local s = BS.stat
    local chan = (s.partyOk == true) and L("队伍频道", "party channel") or (s.partyOk == false) and L("逐个密语", "whispers") or L("队伍频道（待确认）", "party (unconfirmed)")
    P.status:SetText(BS.InGroup() and string.format(L("%d / %d 个队友装了 GI · 通信：%s · 自己的件右键 = 不需要", "%d / %d mates have GI - via %s - right-click your item = skip"), withGi, n, chan)
        or L("自己的件右键 = 标「不需要」· Shift 点物品 = 发链接", "Right-click your item = skip - Shift-click = link"))
end
]==]
-- 编译界面代码（只编一次，编完丢掉字符串）；编译前 Refresh 是空的（还没建框，本来也无可画）
function PG.Refresh() end
function PG.UI()
    if UI_SRC then
        local f = assert((loadstring or load)(UI_SRC, "@GearInsight_Forever_GroupUI/PartyGear.lua:UI"))
        UI_SRC = nil
        f(PG, BS, ns, L, seg, sel, tip, QC, H, TEX_CK)
    end
end

-- 节流重画（队友快照到了 / 物品名字 / 图标异步回来了）
local pend = false
local function soon()
    if pend then return end
    pend = true
    local function go() pend = false; pcall(PG.Refresh) end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, go) else go() end
end
PG.Soon = soon
BS.OnChange = soon

function PG.Show(pane)
    PG.UI()
    PG.Build(pane)
    BS.mineAt = nil
    if BS.InGroup() then BS.Request() end
    PG.Refresh()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
    local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
    if valid then pcall(ev.RegisterEvent, ev, e) end
end
ev:SetScript("OnEvent", function() if PG.P and PG.P:IsVisible() then soon() end end)
