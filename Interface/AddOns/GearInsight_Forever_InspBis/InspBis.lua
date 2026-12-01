-- 11-29 用户截图观察窗（「飞雪 弗瑞格搬」等级 60 圣骑士，格子旁蓝色装等 + 附魔字、左下「Transmog」、左上眼睛）「这里加入BIS视角」（HOLD，待游戏内验收）
--   那个窗 = 暴雪自带观察窗 InspectFrame（Blizzard_InspectUI），被 EllesmereUIBlizzardSkin 的 InspectSheet 换了皮：
--     装等 / 附魔字、眼睛开关、「Transmog」按钮都是 EUI 画在暴雪框上的；格子还是暴雪的 InspectHeadSlot … InspectRangedSlot（EUI 只改样式不另建格子）
--     → 挂在暴雪格子上 = 两种外观都支持（没装 EUI 的人看原版观察窗也一样）。⛔ 不改 EUI 的文件、不碰暴雪全局，只 HookScript
--   每个装备格角上一个小角标（位置跟角色面板 BiS 角标同一个设置 BC.Pos，默认右上）：
--     对方穿的就是该专精 BiS 第 1 名（戒指 / 饰品：第 1 / 第 2 名都算）→ 绿勾
--     在前 5 里但不是第 1 → 黑底黄字「名次」（2 ~ 5）
--     不在前 5 / 这格空着 → 该专精 BiS 第 1 名的图标（和角色面板角标同款；没图标名找游戏要，要不到才问号 BC.Icon）
--     不到 60 级：没有 WCL 前 5，按升级规划同一套挑法（ns.PlanBestGearItems）只分「是推荐 / 不是」
--   专精：职业 UnitClass(观察对象)；天赋先读观察天赋（《无限》= C_Traits 的观察配置 INSPECT_TRAIT_CONFIG_ID，按节点坐标 ns.TraitCellOf 归到三系；
--     经典 GetTalentTabInfo(系, true) 兜底），点数最多的系 → 插件天赋键（SpecGear trees）→ WCL 专精（BisData.map，牧师治疗按系分戒律 / 神圣）；
--     读不到 → 该职业 WCL 样本人数最多的专精，提示里写「按 XX 推测」
--   悬停：BiS 第 1 名的原生提示（SetItemByID；⛔ 不用 SetHyperlink —— 没缓存的物品会卡死拍卖插件，gi_forever_auc_tent_* 闸）+ 对方穿的是第几 +
--     获取方式（角标同一个 BC.SourceText）+ 前 5（BisCuratedName / BisStatText，BiS 页同一套）；Shift 发聊天 / Ctrl 试穿（ns.ItemModClick）
--   数据全在 _Plan（PagePlan.lua 的 ns.BisSpecRaw 前 5 / ns.BisItemInfo 来源 / ns.PlanBestGearItems 不到 60 的挑法），⛔ 别另抄一份数据
--   开关 ns.db.ui.inspBis（nil = 开，false = 关）：设置 → 装备角标「观察别人时…」（登记在 _Plan 的 InspBisHook.lua，没观察过也能找到）/ /gi inspbis
--   触发：_Plan 的 InspBisHook.lua 第一次打开观察窗才 LoadAddOn 这里（关着也加载，开关读写在这里也能用）
--   ⛔ 保密值：观察对象的 GUID / 物品 ID / 天赋点先过 ns.Secret；⛔ 战斗中不新建角标（脱战补）；角标是我们自己的子框（不是安全框）
--   ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
local IB = {}
ns.InspBis = IB
local L = function(a, b) return ns.L(a, b) end

local SLOTS = { { "head", "HeadSlot" }, { "neck", "NeckSlot" }, { "shoulder", "ShoulderSlot" }, { "back", "BackSlot" },
    { "chest", "ChestSlot" }, { "wrist", "WristSlot" }, { "hands", "HandsSlot" }, { "waist", "WaistSlot" },
    { "legs", "LegsSlot" }, { "feet", "FeetSlot" }, { "finger1", "Finger0Slot" }, { "finger2", "Finger1Slot" },
    { "trinket1", "Trinket0Slot" }, { "trinket2", "Trinket1Slot" }, { "main", "MainHandSlot" },
    { "off", "SecondaryHandSlot" }, { "ranged", "RangedSlot" } }
local PAIR = { finger1 = "finger2", finger2 = "finger1", trinket1 = "trinket2", trinket2 = "trinket1" }
local CK = { finger1 = "finger", finger2 = "finger", trinket1 = "trinket", trinket2 = "trinket" }   -- 其余槽位键 = 前 5 的键
local SIZE, CHECK, QM = 16, "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\Icons\\INV_Misc_QuestionMark"
local OFS = { TOPRIGHT = { -1, -1 }, TOPLEFT = { 1, -1 }, BOTTOMLEFT = { 1, 1 }, BOTTOMRIGHT = { -1, 1 } }
local marks = {}
IB.marks = marks   -- 测试用

function IB.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.inspBis == false) end
local function sec(v) return v ~= nil and ns.Secret(v) end
local function frame() return _G.InspectFrame end
local function shown() local f = frame(); return f and f.IsShown and f:IsShown() end
local function unit() local f = frame(); local u = f and f.unit; return (type(u) == "string" and not sec(u)) and u or nil end

local function slotId(inv)
    local ok, id = pcall(GetInventorySlotInfo or function() end, inv)
    return ok and id or nil
end
-- 暴雪观察窗的格子（EUI 换皮后还是这些按钮）：按名字取，取不到按 GetID 在 InspectPaperDollItemsFrame 里找
local function slotButton(inv)
    local b = _G["Inspect" .. inv]
    if b then return b end
    local id, p = slotId(inv), _G.InspectPaperDollItemsFrame or _G.InspectPaperDollFrame
    if id and p and p.GetChildren then
        for _, k in ipairs({ p:GetChildren() }) do if k.GetID and k:GetID() == id then return k end end
    end
end
IB._SlotButton = slotButton

local function equipped(u, inv)
    local id = slotId(inv)
    if not (u and id) then return nil end
    local v = GetInventoryItemID and GetInventoryItemID(u, id)
    if not v and GetInventoryItemLink then
        local l = GetInventoryItemLink(u, id)
        if l and not sec(l) then v = tonumber(l:match("item:(%d+)")) end
    end
    if sec(v) then return nil end
    return tonumber(v)
end

-- ---------- 观察对象的专精 ----------
local function ckey(tok) return (type(tok) == "string" and tok ~= "" and not sec(tok)) and (tok:sub(1, 1) .. tok:sub(2):lower()) or nil end
local function num(v) return (type(v) == "number" and not sec(v)) and v or 0 end
-- 三系点数 { a, b, c }；读不到 / 一点都没有 → nil
function IB.TreePoints()
    local pts, tot = { 0, 0, 0 }, 0
    local C = C_Traits
    local TC = Constants and Constants.TraitConsts
    local cfg = TC and TC.INSPECT_TRAIT_CONFIG_ID or -1
    if C and C.GetConfigInfo and C.GetTreeNodes and C.GetNodeInfo and ns.TraitCellOf then
        local ok, info = pcall(C.GetConfigInfo, cfg)
        for _, tree in ipairs((ok and type(info) == "table" and type(info.treeIDs) == "table") and info.treeIDs or {}) do
            local ok2, nodes = pcall(C.GetTreeNodes, tree)
            for _, nid in ipairs((ok2 and type(nodes) == "table") and nodes or {}) do
                local ok3, ni = pcall(C.GetNodeInfo, cfg, nid)
                if ok3 and type(ni) == "table" and num(ni.maxRanks) > 0 then
                    local r = num(ni.activeRank)
                    if r == 0 then r = num(ni.ranksPurchased) end
                    local t = ns.TraitCellOf(num(ni.posX), num(ni.posY))
                    if r > 0 and pts[t] then pts[t], tot = pts[t] + r, tot + r end
                end
            end
        end
    end
    if tot == 0 and GetTalentTabInfo then   -- 经典接口：第二个参数 true = 观察对象；不同客户端返回位置不同，取第一个像投点数的整数（Keys.MainTree 同一条）
        for i = 1, 3 do
            local r = { pcall(GetTalentTabInfo, i, true) }
            if r[1] then
                for k = 2, 6 do
                    local v = r[k]
                    if type(v) == "number" and not sec(v) and v >= 0 and v <= 61 and v == math.floor(v) and v ~= i then pts[i] = v; tot = tot + v; break end
                end
            end
        end
    end
    return tot > 0 and pts or nil
end

-- 职业 → { spec 插件天赋键, ws WCL 专精, guess 是不是推测, pts 三系点数 }
function IB.Spec(cls)
    local SG, B = ns.SpecGear, ns.BisData
    local m = B and B.map and B.map[cls] or {}
    local pts = IB.TreePoints()
    if pts and SG and SG.Available() then
        local best, bp = 1, -1
        for i = 1, 3 do if pts[i] > bp then best, bp = i, pts[i] end end
        for _, s in ipairs(SG.Specs(cls)) do
            for _, t in ipairs(s.trees or {}) do
                if t == best then
                    local v = m[s.k]
                    return { spec = s.k, ws = type(v) == "table" and (v[best] or v.d) or v, pts = pts }
                end
            end
        end
    end
    -- 读不到天赋：该职业 WCL 样本人数最多的专精（BisData 的 S 行）
    local ws, n = nil, -1
    for w, c in string.gmatch(B and B.d or "", "\nS\t" .. cls .. "/(%a+)\t(%d+)") do
        if tonumber(c) > n then ws, n = w, tonumber(c) end
    end
    local spec
    for k, v in pairs(m) do
        if v == ws then spec = k end
        if type(v) == "table" then for _, x in ipairs(v) do if x == ws then spec = spec or k end end end
    end
    if not spec and SG and SG.Available() then local f = SG.Specs(cls)[1]; spec = f and f.k end
    return { spec = spec, ws = ws, guess = true }
end

-- ---------- 每格 ----------
-- → 槽位键 → { key, inv, it 推荐件（BiS 第 1 / 第 2 名或升级规划推荐）, eq 对方身上, rank 在前 5 第几（nil = 不在 / 不到 60）, list 前 5, state }，ctx
function IB.Compute(u)
    u = u or unit()
    if not u then return {}, nil end
    if ns.PlanLoad then ns.PlanLoad() end
    local _, tok = UnitClass(u)
    local cls = ckey(tok)
    if not (cls and ns.PlanBestGearItems) then return {}, nil end
    local lv = num(UnitLevel and UnitLevel(u))
    if lv <= 0 then lv = 60 end   -- 骷髅头（比你高太多）按满级
    lv = math.min(60, lv)
    local sp = IB.Spec(cls)
    local B = ns.BisData
    local cur = lv >= ((B and B.lv) or 60) and ((sp.ws and ns.BisSpecRaw and ns.BisSpecRaw(cls .. "/" .. sp.ws)) or (ns.PlanBisFor and ns.PlanBisFor(cls, sp.spec, lv)))
    local picks = {}
    if cur and ns.BisItemInfo then
        -- 60 级：推荐件 = 前 5 第 1 名（戒指 / 饰品第二格 = 第 2 名；主手双手就不推副手；副手第 1 名和主手同一件且唯一 → 顺延），同 _Plan applyCurated。
        --   ⛔ 不调 ns.BisPicks：它给每件拷一份整条候选（PagePlan curItem + 本职业装备池索引），观察十个职业就多十份；这里只要编号 + I 行（bisItem，小缓存）
        local function nth(lst, n, skip)
            local k = 0
            for _, x in ipairs(lst or {}) do if x.id ~= skip then k = k + 1; if k == n then return x end end end
        end
        local function info(x) if x then local i = ns.BisItemInfo(x.id) or {}; return { id = x.id, i = i.i, how = i.how, s = i.s, sEn = i.sEn, two = i.two, uniq = i.uniq, bis = true } end end
        for _, s in ipairs(SLOTS) do
            local k = s[1]
            if k ~= "off" then picks[k] = info(nth(cur[CK[k] or k], (k == "finger2" or k == "trinket2") and 2 or 1)) end
        end
        local m = picks.main
        if not (m and m.two) then picks.off = info(nth(cur.off, 1, (m and m.uniq) and m.id or nil)) end
    else
        local ok, best = pcall(ns.PlanBestGearItems, lv, cls, sp.spec)
        picks = ok and type(best) == "table" and best or {}
        cur = nil
    end
    local eq = {}
    for _, s in ipairs(SLOTS) do eq[s[1]] = equipped(u, s[2]) end
    local out = {}
    for _, s in ipairs(SLOTS) do
        local key, it = s[1], picks[s[1]]
        local e = { key = key, inv = s[2], it = it, eq = eq[key] }
        if cur then
            e.list = cur[CK[key] or key] or {}
            for i, x in ipairs(e.list) do if e.eq and (x.id == e.eq or x.alt == e.eq) then e.rank = i; break end end
        end
        if not e.eq then e.state = it and "icon"
        elseif cur then
            e.state = (e.rank == 1 or (PAIR[key] and e.rank == 2)) and "check" or (e.rank and "rank") or (it and "icon")
        elseif it then
            e.state = (e.eq == it.id or (PAIR[key] and eq[PAIR[key]] == it.id)) and "check" or "icon"
        end
        if e.state then out[key] = e end
    end
    local nm = UnitName and UnitName(u)
    return out, { cls = cls, lv = lv, sp = sp, top = cur, name = (nm and not sec(nm)) and nm or "?" }
end

-- ---------- 悬停 ----------
local function eqName(id)
    if not id then return "|cffff5555" .. L("（空）", "(empty)") .. "|r" end
    local ok, name, _, q = pcall(ns.ItemInfo, id)   -- 1.6.3 合版：《无限》客户端没有全局 GetItemInfo（gi_forever_no_global_getiteminfo_test）
    if ok and name then
        local c = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
        return (c and c.hex or "|cffffffff") .. name .. "|r"
    end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return L("（读取中，再指一次）", "(loading...)")
end

local function specName(c)
    local SG = ns.SpecGear
    local si = SG and c.sp.spec and SG.SpecInfo(c.cls, c.sp.spec)
    local top = c.top
    if top and top.zh and top.zh ~= "" then return L(top.zh, c.sp.ws or "") end
    return si and L(si.s or si.zh, si.sEn or si.en) or (c.sp.ws or "?")
end
IB.SpecName = specName

function IB.OnEnter(m)
    local e, c = m._e, IB.ctx
    if not (e and c) then return end
    local it = e.it
    local tt = GameTooltip
    tt:SetOwner(m, "ANCHOR_RIGHT")
    if it then
        local ok = pcall(tt.SetItemByID, tt, it.id)
        local fs = _G.GameTooltipTextLeft1
        local first = (tt:NumLines() or 0) > 0 and fs and fs:GetText()
        if not ok or not first or first == "" or first == RETRIEVING_ITEM_INFO then
            tt:ClearLines()
            if it.bis then tt:AddLine(ns.BisCuratedName(it), 1, 1, 1)   -- 60 级 BiS 件：名字同 BiS 页（BisData 中文名 → 客户端名）
            elseif ns.ItemFallbackTip then ns.ItemFallbackTip(it) else tt:AddLine(ns.ItemNm(it)) end
        end
        tt:AddLine(" ")
    end
    tt:AddLine("|cff33ff99GearInsight " .. L("无限", "Forever") .. "|r  |cff888888" .. string.format(L("%s 的 BiS 视角 · %s「%s」", "BiS view for %s - %s %s"),
        c.name, c.top and L("60 级 BiS", "Lv60 BiS") or string.format(L("%d 级推荐", "Lv%d picks"), c.lv), specName(c)) .. "|r", 1, 1, 1, true)
    local p = c.sp.pts
    tt:AddLine(p and string.format(L("按对方天赋（%d / %d / %d）", "From their talents (%d/%d/%d)"), p[1], p[2], p[3])
        or string.format(L("读不到对方天赋，按「%s」推测（这个职业最常见的专精）", "Talents unavailable - guessed %s (most common spec)"), specName(c)), 0.6, 0.6, 0.6, true)
    if e.state == "check" then
        tt:AddLine("|T" .. CHECK .. ":12:12|t " .. (c.top and L("对方穿的就是 BiS", "They wear the BiS item") or L("对方穿的就是推荐件", "They wear the pick")), 0.2, 0.9, 0.2, true)
    elseif not e.eq then
        tt:AddLine(L("对方这格空着", "This slot is empty"), 1, 0.4, 0.4, true)
    elseif e.rank then
        tt:AddLine(string.format(L("对方穿的 %s 在 BiS 前 5 排第 %d", "They wear %s - #%d in the BiS top 5"), eqName(e.eq), e.rank), 1, 0.82, 0, true)
    else
        tt:AddLine(L("对方穿的：", "They wear: ") .. eqName(e.eq) .. (c.top and L("（不在 BiS 前 5）", " (not in BiS top 5)") or ""), 1, 1, 1, true)
    end
    local BC = ns.BisCorner
    -- 获取：60 级 BiS 件同 BiS 前 5 面板（ns.BisSrcText），升级规划推荐件同角色面板角标（BC.SourceText）
    local src = it and ((it.bis and ns.BisSrcText and ns.BisSrcText(it.how, it.s, it.sEn)) or (not it.bis and BC and BC.SourceText and BC.SourceText(it)))
    if src then tt:AddLine("|cff33ff99GI|r " .. L("获取：", "Source: ") .. src, 1, 0.82, 0.4, true) end
    if e.list and #e.list > 0 and ns.BisCuratedName then
        tt:AddLine(L("前 5：", "Top 5:"), 0.8, 0.8, 0.8)
        for i, x in ipairs(e.list) do
            local me = e.eq and (x.id == e.eq or x.alt == e.eq)
            tt:AddLine((me and "|cff33ff99" or "|cffc0c0c0") .. i .. ". " .. ns.BisCuratedName(x) .. "|r  |cff808080" .. (ns.BisStatText and ns.BisStatText(x) or "") .. "|r"
                .. (me and L("  ← 对方", "  <- them") or ""), 1, 1, 1, true)
        end
    end
    if it then tt:AddLine(L("Shift + 点击：发到聊天框 · Ctrl + 点击：试穿", "Shift-click: link in chat - Ctrl-click: try on"), 0.55, 0.55, 0.55) end
    tt:Show()
end

-- ---------- 角标 ----------
local function place(m)
    local BC = ns.BisCorner
    local pos = BC and BC.Pos and BC.Pos() or "TOPRIGHT"
    local o = OFS[pos] or OFS.TOPRIGHT
    m:ClearAllPoints()
    m:SetPoint(pos, m.host, pos, o[1], o[2])
end

local function onEnter(s) local ok, err = pcall(IB.OnEnter, s); if not ok then IB.lastErr = err end end
local function onLeave() GameTooltip:Hide() end
local function onClick(s) local e = s._e; if e and e.it and ns.ItemModClick then ns.ItemModClick(e.it.id, e.it.n or (ns.BisCuratedName and ns.BisCuratedName(e.it))) end end
local function mark(inv)
    if marks[inv] then return marks[inv] end
    if InCombatLockdown and InCombatLockdown() then IB.pendingCombat = true; return nil end
    local host = slotButton(inv)
    if not host then return nil end
    local m = CreateFrame("Button", nil, host)
    m.host = host
    m:SetFrameLevel((host.GetFrameLevel and host:GetFrameLevel() or 1) + 8)   -- 压过 EUI 的品质色边框
    m:SetSize(SIZE, SIZE)
    -- 省内存：一个黑底 + 一个图标（绿勾也画在它上面），名次字要用时才建；三个脚本全部角标共用
    m.border = m:CreateTexture(nil, "BACKGROUND")
    m.border:SetPoint("TOPLEFT", -1, 1); m.border:SetPoint("BOTTOMRIGHT", 1, -1)
    m.border:SetColorTexture(0, 0, 0, 0.9)
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetAllPoints()
    m:SetScript("OnEnter", onEnter)
    m:SetScript("OnLeave", onLeave)
    m:SetScript("OnClick", onClick)
    marks[inv] = m
    return m
end
local function numText(m)
    local t = rawget(m, "num")   -- 框体表上没有的键别走元表（同 BisTop rowEnter）
    if not t then
        t = m:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        t:SetPoint("CENTER", 0, 0); t:SetTextColor(1, 0.82, 0)
        rawset(m, "num", t)
    end
    return t
end

local function hideAll() for _, m in pairs(marks) do m:Hide(); m._e = nil end end
IB.HideAll = hideAll

function IB.Update()
    if not (IB.Enabled() and shown()) then hideAll(); return end
    local list, ctx = IB.Compute()
    IB.ctx = ctx
    local seen = {}
    for _, s in ipairs(SLOTS) do
        local e = list[s[1]]
        local m = e and mark(s[2])
        if m then
            seen[s[2]] = true
            m._e = e
            place(m)
            local st = e.state
            m.state = st
            m.border:SetShown(st ~= "check")
            m.icon:SetShown(st ~= "rank")
            if rawget(m, "num") or st == "rank" then numText(m):SetShown(st == "rank") end
            if st == "rank" then numText(m):SetText(tostring(e.rank)) end
            if st == "check" then
                m.icon:SetTexture(CHECK); m.icon:SetTexCoord(0, 1, 0, 1)
            elseif st == "icon" then
                local it = e.it
                m.icon:SetTexture((it.i and it.i ~= "") and ("Interface\\Icons\\" .. it.i) or (ns.BisCorner and ns.BisCorner.Icon(it.id)) or QM)
                m.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            end
            m:Show()
        end
    end
    for inv, m in pairs(marks) do if not seen[inv] then m:Hide(); m._e = nil end end
end

local function safe() local ok, err = pcall(IB.Update); if not ok then IB.lastErr = err end end
IB.Safe = safe
-- 物品 / 天赋数据经常比观察窗晚到：当场 + 下一帧 + 0.5 秒各刷一次
local function soon()
    safe()
    if C_Timer and C_Timer.After then C_Timer.After(0, safe); C_Timer.After(0.5, safe) end
end

function IB.SetOn(v)
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.inspBis = false
    if v then ns.db.ui.inspBis = nil end   -- ⛔ 别写 (not v) and false or nil：恒为 nil
    safe()
end

-- ---------- 钩子 / 事件 ----------
-- 观察窗在（钩子从 InspectUnit / OnShow 拉起我们）→ 当场挂；网易DD 包并进主文件夹、登录就跑到这里时观察窗还没建 → 等第一次 InspectUnit 再挂
local function hookFrame()
    local f = frame()
    if IB.hooked or not (f and f.HookScript) then return end
    IB.hooked = true
    f:HookScript("OnShow", soon)
    f:HookScript("OnHide", hideAll)
end
hookFrame()
if not IB.hooked and InspectUnit and hooksecurefunc then hooksecurefunc("InspectUnit", hookFrame) end
local ev = CreateFrame("Frame")
IB.ev = ev
for _, e in ipairs({ "INSPECT_READY", "UNIT_INVENTORY_CHANGED", "PLAYER_REGEN_ENABLED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1)
    if not shown() then return end
    if e == "PLAYER_REGEN_ENABLED" then
        if not IB.pendingCombat then return end
        IB.pendingCombat = nil
    elseif e == "INSPECT_READY" then
        local u = unit()
        local g = u and UnitGUID and UnitGUID(u)
        if a1 and g and not sec(a1) and not sec(g) and a1 ~= g then return end   -- 别人的观察结果（鼠标提示类插件也会 NotifyInspect）
    elseif e == "UNIT_INVENTORY_CHANGED" then
        if a1 ~= unit() then return end
    end
    soon()
end)

-- /gi inspbis on|off（/gi 观察bis）
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.inspbis = function(rest)
    local a = tostring(rest or ""):lower()
    if a == "on" or a == "off" then IB.SetOn(a == "on") else IB.SetOn(not IB.Enabled()) end
    ns.Print(IB.Enabled() and L("观察别人时的 BiS 角标：已开（/gi inspbis off 关掉）", "BiS icons when inspecting: on (/gi inspbis off)")
        or L("观察别人时的 BiS 角标：已关（/gi inspbis on 打开）", "BiS icons when inspecting: off (/gi inspbis on)"))
end
ns.ExtraSlash["观察bis"] = ns.ExtraSlash.inspbis

-- 第一次加载是在观察窗 OnShow 里（InspBisHook LoadAddOn）：那一次 OnShow 已经过去了，自己补刷
if shown() then soon() end
