-- 11-06 角色面板当前等级 BiS 角标（照正式服 ui/PaperDollBis.lua / 时光服 Paperdoll.lua）：HOLD，待游戏内验收
--   用户：「当前这个等级的BIS 装备，按照正式服那样做在角落的TOOLTIP小图标」「点击可以指引获取方式」
-- 每个装备格（暴雪 CharacterHeadSlot … CharacterRangedSlot，按名字取，取不到按 GetID 在 PaperDollItemsFrame 里找）角上一个小图标：
--   推荐件 ≠ 身上   → 推荐件图标（16px，右上角内缩 1px，黑边，和正式服同款）
--   已穿 / 身上这件按当前天赋的属性分 ≥ 推荐 → 居中绿勾（图标隐藏）
--   两件都没属性数据、身上装等 ≥ 推荐 → 图标变灰（推荐不一定更好）
--   这格没推荐（副手被双手武器占了 / 数据里没候选）→ 不出
-- ⭐ BiS 规则 = 升级规划「装备」页同一套（PagePlan.lua bestGearBySlot，经 ns.PlanBestGearItems 取，⛔别另抄一份）：
--   候选 = 本职业的地下城掉落 + 职业任务链奖励 + 11-06 起商人出售（ns.Data.gear）里「需要等级 ≤ 角色当前等级」的（不 +2，穿不上的不推），
--   11-06 制造件只当备选：提示里主推荐下面多一行「也可以：<制造件>（<专业> <技能> · 找人做 / 拍卖行，+N%）」（分数比主推荐高才出；
--   拾取绑定 / 装备要求专业的只在角色有这个专业时算，ns.Prof 读角色专业），点击照旧按主推荐走
--   排除服务器没有的（ItemMissing）、只用确认掉过的（ItemRecommendIds）、40 级前不推锁甲 / 板甲；
--   按当前天赋（SpecGear.Current：手动选的 > 点数最多的那系）的属性权重打分，同分按装等 / 物品 ID 定死；
--   戒指 / 饰品两格不重复；双手 vs 单手 + 副手比总分（双持副手秒伤算一半）。网站 / 小程序 gear.json 同一份结果。
-- 悬停：推荐件原生提示（SetItemByID，没缓存用掉落页简版）+ 状态 + 获取方式 + 这件按当前天赋算的属性（负属性红字扣分）+ 点击说明
-- 点击：11-26 起一律打开「推荐装备」页（60 级 = 60 级 BiS 视图并高亮这一格；不到 60 级目标等级回到当前等级），不再跳掉落 / 任务 / 专业页；Shift 发聊天 / Ctrl 试穿
-- ⛔ 不碰暴雪全局、只 HookScript；按钮是我们自己建的子框（不是安全框），战斗中不新建（脱战补）
-- ⛔ 只在角色面板开着时算：事件来了面板没开直接返回
local _, ns = ...

local BC = {}
ns.BisCorner = BC

-- 槽位键（和 PagePlan 的 GEAR_* 一致）→ 背包槽名（GetInventorySlotInfo）
local SLOTS = {
    { "head", "HeadSlot" }, { "neck", "NeckSlot" }, { "shoulder", "ShoulderSlot" }, { "back", "BackSlot" },
    { "chest", "ChestSlot" }, { "wrist", "WristSlot" }, { "hands", "HandsSlot" }, { "waist", "WaistSlot" },
    { "legs", "LegsSlot" }, { "feet", "FeetSlot" }, { "finger1", "Finger0Slot" }, { "finger2", "Finger1Slot" },
    { "trinket1", "Trinket0Slot" }, { "trinket2", "Trinket1Slot" }, { "main", "MainHandSlot" },
    { "off", "SecondaryHandSlot" }, { "ranged", "RangedSlot" },
}
BC.SLOTS = SLOTS
local PAIR = { finger1 = "finger2", finger2 = "finger1", trinket1 = "trinket2", trinket2 = "trinket1" }
local INV_OF = {}
for _, s in ipairs(SLOTS) do INV_OF[s[1]] = s[2] end

local SIZE = 16
-- 12-15 用户截图（EllesmereUI 换皮）「UI」：40px 图标上叠了外侧装等 / 内侧装等 / 左上耐久 / 右上绿勾 → 「已穿推荐件」的绿勾缩到 12px（只占右上一小角），
--   设置可关（ns.db.ui.bisCheck == false = 已穿的格子不出对勾，没穿推荐件的照旧出推荐件图标）。整格绿边是 EllesmereUI 按物品品质（优秀 = 绿）描的，不是我们
local CHECK_SIZE = 12
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local QM = "Interface\\Icons\\INV_Misc_QuestionMark"

local marks = {}
BC.marks = marks   -- 测试用

function BC.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.bisCorner == false) end
function BC.CheckOn() return not (ns.db and ns.db.ui and ns.db.ui.bisCheck == false) end
function BC.SetCheckOn(v)
    ns.db.ui = ns.db.ui or {}
    if v then ns.db.ui.bisCheck = nil else ns.db.ui.bisCheck = false end
    BC.Update()
end
function BC.SetEnabled(v)
    ns.db.ui = ns.db.ui or {}
    if v then ns.db.ui.bisCorner = nil else ns.db.ui.bisCorner = false end   -- ⛔ 别写 (not v) and false or nil：恒为 nil
    BC.Update()
end

-- 11-08 用户「0.8.1加tooltip(装备栏的隐藏功能，可以设置位置）」→ 选「装备角标加说明+可换角」：
--   角标可放格子四个角（默认右上）：Alt + 点击角标轮换 / 设置页「换位置」/ /gi bis pos 左上|右上|左下|右下；
--   悬停提示末尾写明这些；第一次在角色面板看到角标时聊天框说一句这是什么
BC.POS = { "TOPRIGHT", "TOPLEFT", "BOTTOMLEFT", "BOTTOMRIGHT" }
BC.POS_NAME = { TOPRIGHT = { "右上", "top right" }, TOPLEFT = { "左上", "top left" }, BOTTOMLEFT = { "左下", "bottom left" }, BOTTOMRIGHT = { "右下", "bottom right" } }
local POS_OFS = { TOPRIGHT = { -1, -1 }, TOPLEFT = { 1, -1 }, BOTTOMLEFT = { 1, 1 }, BOTTOMRIGHT = { -1, 1 } }
function BC.Pos()
    local v = ns.db and ns.db.ui and ns.db.ui.bisCornerPos
    return POS_OFS[v] and v or "TOPRIGHT"
end
function BC.PosName(v) local n = BC.POS_NAME[v or BC.Pos()]; return ns.L(n[1], n[2]) end
local function place(m)
    local pos = BC.Pos()
    local o = POS_OFS[pos]
    m:ClearAllPoints()
    m:SetPoint(pos, m.host, pos, o[1], o[2])
end
function BC.SetPos(v)
    if not POS_OFS[v] then return false end
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.bisCornerPos = (v ~= "TOPRIGHT") and v or nil
    for _, m in pairs(marks) do place(m) end
    return true
end
function BC.NextPos()
    local cur = BC.Pos()
    for i, v in ipairs(BC.POS) do if v == cur then BC.SetPos(BC.POS[i % #BC.POS + 1]); break end end
    return BC.Pos()
end

local function slotId(inv)
    if not GetInventorySlotInfo then return nil end
    local ok, id = pcall(GetInventorySlotInfo, inv)
    return ok and id or nil
end

local function slotButton(inv)
    local b = _G["Character" .. inv]
    if b then return b end
    local id = slotId(inv)
    local parent = _G.PaperDollItemsFrame or _G.PaperDollFrame
    if id and parent and parent.GetChildren then
        for _, k in ipairs({ parent:GetChildren() }) do
            if k.GetID and k:GetID() == id then return k end
        end
    end
end
BC._SlotId, BC._SlotButton = slotId, slotButton   -- 11-20 ItemLevel.lua 共用

local function equippedId(inv)
    local id = slotId(inv)
    if not id then return nil end
    local v
    if GetInventoryItemID then v = GetInventoryItemID("player", id) end
    if not v and GetInventoryItemLink then
        local link = GetInventoryItemLink("player", id)
        v = link and tonumber(link:match("item:(%d+)"))
    end
    if ns.Secret(v) then return nil end
    return tonumber(v)
end

local function itemIlvl(id)
    if not id then return nil end
    local ok, _, _, _, lv = pcall(ns.ItemInfo, id)
    return ok and tonumber(lv) or nil
end

local function playerLevel(override)
    return math.max(1, math.min(60, tonumber(override) or (UnitLevel and UnitLevel("player")) or 1))
end

-- 这一格：推荐件 + 状态（"check" / "icon" / "down"）+ 判据（"worn" / "spec" / "ilvl"）
-- 戒指 / 饰品：推荐件戴在另一格也算已穿（两格互换不该提示）
function BC.Compute(lvOverride)
    local cls = ns.MyClass and ns.MyClass()
    -- 11-12 重构第 3 期：挑装备的逻辑和数据在按需加载的 GearInsight_Forever_Plan —— 角标开着、第一次打开角色面板时走到这里才加载
    --   （BC.Update 先判了开关和面板，关着角标的人不会因为开角色面板而加载）。没装 / 加载不上 = 不出角标
    if ns.PlanLoad then ns.PlanLoad() end
    if not (cls and ns.PlanBestGearItems) then return {}, nil, nil end
    local lv = playerLevel(lvOverride)
    local ok, best, spec, alts, cur = pcall(ns.PlanBestGearItems, lv, cls)
    if not ok or type(best) ~= "table" then return {}, nil, lv end
    local SG = ns.SpecGear
    local eq = {}
    for _, s in ipairs(SLOTS) do eq[s[1]] = equippedId(s[2]) end
    local out = {}
    for _, s in ipairs(SLOTS) do
        local key, it = s[1], best[s[1]]
        if it then
            local e = { it = it, eq = eq[key], key = key, inv = s[2], alt = alts and alts[key] or nil }
            local scoreSlot = (key == "off") and "副手" or it.slot
            if e.eq == it.id or (PAIR[key] and eq[PAIR[key]] == it.id) then
                e.state, e.why = "check", "worn"
            elseif cur then e.state = "icon"   -- 11-26 60 级：推荐 = 当前天赋 BiS 第 1 名，没穿它就出图标（不再按属性分判「不比推荐差」）
            else
                local sNew = spec and e.eq and SG and SG.Score(it.id, scoreSlot, cls, spec, lv) or nil
                local sOld = sNew and SG.Score(e.eq, scoreSlot, cls, spec, lv) or nil
                if sNew and sOld then
                    e.why = "spec"
                    e.state = (sOld >= sNew - 1e-6) and "check" or "icon"
                else
                    local il = e.eq and itemIlvl(e.eq)
                    if il and il >= (it.ilvl or 0) then e.state, e.why = "down", "ilvl" else e.state = "icon" end
                end
            end
            out[key] = e
        end
    end
    return out, spec, lv
end

-- ---------- 获取方式 ----------
-- 任务件：接任务的人 { n=, z=, x=, y= }（找不到 → nil；只给悬停「获取」一行用，11-26 起点击不再标地图）
function BC.QuestGiver(title)
    if not title or title == "" then return nil end
    for _, d in ipairs(ns.DQ and ns.DQ.dungeons or {}) do
        for _, o in ipairs(d.off or {}) do
            if o.c == title and o.g and (o.x or 0) > 0 then
                return { n = o.g, z = o.z, x = o.x, y = o.y }
            end
        end
    end
    local cls = ns.MyClass and ns.MyClass()
    for _, info in pairs(((ns.Data and ns.Data.questSeries) or {})[cls] or {}) do
        for _, v in ipairs(info.variants or {}) do
            for _, q in ipairs(v.q or {}) do
                local g = q.t == title and q.g and q.g[1]
                if g then
                    return g
                end
            end
        end
    end
end

local function reqLv(it) return (it.req and it.req > 0) and it.req or (it.min or 0) end

-- 获取方式一行（悬停 / 聊天框共用）
function BC.SourceText(it)
    if (it.src == "craft" or it.src == "vendor") and ns.GearSourceText then return ns.GearSourceText(it) end
    -- 11-26 用户截图「写清楚来源」：60 级 BiS 池外件（商人 / 声望 / 任务 / 世界掉落…）按它自己的来源写，别一律叫「地下城掉落」
    if it.src == "bis" and ns.BisSrcText then return ns.BisSrcText(it.how, it.srcName, it.srcName) end
    if it.src == "quest" then
        local t = ns.L("任务「", "Quest \"") .. ns.TD(it.srcName or "?") .. ns.L("」", "\"")
        local g = BC.QuestGiver(it.srcName)
        if g then
            t = t .. ns.L(" · 找 ", " - from ") .. ns.TD(g.n or "?") .. (g.z and g.z ~= "" and (" @ " .. ns.TD(g.z)) or "")
                .. (((g.x or 0) > 0) and string.format(" (%.0f, %.0f)", g.x, g.y) or "")
        end
        return t
    end
    return ns.L("地下城掉落：", "Dungeon drop: ") .. ns.TD(it.srcName or it.dn or "?")
end

-- 点击：11-26 用户截图「点角标一律打开推荐装备页」：60 级（有 BisData）= 60 级 BiS 视图并高亮这一格（ns.BisOpenSlot，_Bis）；
--   不到 60 级 / BiS 页打不开 = 推荐装备页、目标等级回到当前等级。⛔ 不再跳掉落 / 任务 / 专业页（不管来源是副本、任务还是制造）
local function b60() local B = ns.BisData; return B and (BC.lv or 0) >= (B.lv or 60) end
function BC.Guide(it, button, key)
    if not it then return end
    if ns.ItemModClick and ns.ItemModClick(it.id, it.n) then return "mod" end   -- Shift 发聊天 / Ctrl 试穿
    if b60() and ns.BisLoad and ns.BisLoad() and ns.BisOpenSlot and ns.BisOpenSlot(key) then return "bispage" end
    if not ns.OpenPage then return end
    if ns.db and ns.db.ui then ns.db.ui.gearTgt = nil end
    ns.OpenPage("gear")
    if ns.RefreshGearPage then ns.RefreshGearPage() end
    return "gearpage"
end

-- ---------- 悬停 ----------
local function eqName(id)
    if not id then return "|cffff5555" .. ns.L("（空）", "(empty)") .. "|r" end
    local ok, name, _, q = pcall(ns.ItemInfo, id)
    if ok and name then
        local c = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
        return (c and c.hex or "|cffffffff") .. name .. "|r"
    end
    -- 11-26 用户截图「你现在：item:12653」：名字还没缓存 → 请求一次，先显示「读取中」，再指上去就有了
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return ns.L("（读取中，再指一次）", "(loading...)")
end

function BC.OnEnter(m)
    local e = m._e
    if not e then return end
    local it = e.it
    GameTooltip:SetOwner(m, "ANCHOR_RIGHT")
    local ok = pcall(GameTooltip.SetItemByID, GameTooltip, it.id)
    local fs = _G.GameTooltipTextLeft1
    local first = (GameTooltip:NumLines() or 0) > 0 and fs and fs:GetText()
    if not ok or not first or first == "" or first == RETRIEVING_ITEM_INFO then
        if ns.ItemFallbackTip then ns.ItemFallbackTip(it)
        else GameTooltip:ClearLines(); GameTooltip:AddLine(ns.ItemNm(it)) end
    end
    GameTooltip:AddLine(" ")
    local cls = ns.MyClass and ns.MyClass()
    local SG = ns.SpecGear
    local si = BC.spec and SG and SG.SpecInfo(cls, BC.spec)
    GameTooltip:AddLine("|cff33ff99GearInsight " .. ns.L("无限", "Forever") .. "|r  |cff888888"
        .. string.format(ns.L("%d 级推荐", "Pick for level %d"), BC.lv or 0)
        .. (si and (ns.L(" · 天赋「", " - ") .. ns.L(si.s or si.zh, si.sEn or si.en) .. ns.L("」", "")) or "") .. "|r", 1, 1, 1)
    if e.state == "check" and e.why == "worn" then
        GameTooltip:AddLine("|T" .. CHECK .. ":12:12|t " .. ns.L("你已经穿着这件", "You're wearing this"), 0.2, 0.9, 0.2, true)
    elseif e.state == "check" then
        GameTooltip:AddLine("|T" .. CHECK .. ":12:12|t " .. ns.L("你身上这件按当前天赋的属性算不比推荐差：", "What you wear already scores at least as well: ") .. eqName(e.eq), 0.2, 0.9, 0.2, true)
    elseif e.state == "down" then
        GameTooltip:AddLine(ns.L("你现在：", "You wear: ") .. eqName(e.eq) .. ns.L("（装等不低于推荐，两件都没属性数据，推荐不一定更好）", " (ilvl not lower; no stat data to compare)"), 0.7, 0.7, 0.7, true)
    else
        GameTooltip:AddLine(ns.L("你现在：", "You wear: ") .. eqName(e.eq), 1, 1, 1, true)
    end
    -- 获取方式：掉落那行全局物品提示（PageLoot）已经加了就不重复（10-07 用户嫌重复）
    if it.src == "quest" or it.src == "craft" or it.src == "vendor" or (ns._LootTipSeen and ns._LootTipSeen[GameTooltip]) ~= it.id then
        GameTooltip:AddLine("|cff33ff99GI|r " .. ns.L("获取：", "Source: ") .. BC.SourceText(it) .. (reqLv(it) > 0 and (ns.L("（需要 ", " (req ") .. reqLv(it) .. ns.L(" 级）", ")")) or ""), 1, 0.82, 0.4, true)
    end
    if e.alt and ns.GearAltText then
        GameTooltip:AddLine("|cff33ff99GI|r " .. ns.GearAltText(e.alt), 0.4, 0.8, 1, true)
    end
    if si then
        local top = SG.TopStats(it.id, it.slot, cls, BC.spec, BC.lv, 3)
        if #top > 0 then GameTooltip:AddLine(ns.L("按这个天赋算：", "For this spec: ") .. table.concat(top, " · "), 0.8, 0.8, 0.8, true) end
    end
    GameTooltip:AddLine(ns.L("点击：打开推荐装备页", "Click: open Gear picks"), 0.55, 0.55, 0.55)
    GameTooltip:AddLine(ns.L("Shift + 点击：发到聊天框 · Ctrl + 点击：试穿", "Shift-click: link in chat - Ctrl-click: try on"), 0.55, 0.55, 0.55)
    GameTooltip:AddLine(string.format(ns.L("Alt + 点击：角标换到另一个角（现在在%s）· 设置页可关", "Alt-click: move icons to another corner (now %s) - can be turned off in Settings"), BC.PosName()), 0.55, 0.55, 0.55, true)
    GameTooltip:Show()
end

-- ---------- 角标 ----------
local function mark(inv)
    if marks[inv] then return marks[inv] end
    if InCombatLockdown and InCombatLockdown() then BC.pendingCombat = true; return nil end
    local host = slotButton(inv)
    if not host then return nil end
    local m = CreateFrame("Button", nil, host)
    m.host = host
    m:SetFrameLevel((host.GetFrameLevel and host:GetFrameLevel() or 1) + 5)
    m:SetSize(SIZE, SIZE)
    place(m)
    m.border = m:CreateTexture(nil, "BACKGROUND")
    m.border:SetPoint("TOPLEFT", -2, 2); m.border:SetPoint("BOTTOMRIGHT", 2, -2)
    m.border:SetColorTexture(0.2, 1, 0.6, 1)   -- 12-05 用户「角标也加绿色描边」：GI 绿 2 像素（原黑 1 像素，EllesmereUI 缩小的面板上和装备图标混在一起）
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetAllPoints()
    m.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    m.check = m:CreateTexture(nil, "OVERLAY")
    m.check:SetAllPoints()   -- 跟着角标大小走（已穿 12px / 推荐件 16px）
    m.check:SetTexture(CHECK)
    m.check:Hide()
    if m.RegisterForClicks then m:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    -- 11-26 用户截图「这个视图按 SHIFT 也应该有效」：指着角标时按 / 松 Shift 重画提示（只在指着时听这个事件）
    m:SetScript("OnEnter", function(s) BC.hover = s; pcall(BC.ev.RegisterEvent, BC.ev, "MODIFIER_STATE_CHANGED"); local ok, err = pcall(BC.OnEnter, s); if not ok then BC.lastErr = err end end)
    m:SetScript("OnLeave", function() BC.hover = nil; pcall(BC.ev.UnregisterEvent, BC.ev, "MODIFIER_STATE_CHANGED"); GameTooltip:Hide() end)
    m:SetScript("OnClick", function(s, button)
        if IsAltKeyDown and IsAltKeyDown() then
            BC.NextPos()
            ns.Print(string.format(ns.L("推荐装备角标挪到格子%s（Alt + 点击继续换）", "BiS corner icons moved to %s (Alt-click to cycle)"), BC.PosName()))
            if GameTooltip:IsOwned(s) then pcall(BC.OnEnter, s) end
            return
        end
        local e = s._e; if e then pcall(BC.Guide, e.it, button, e.key) end
    end)
    marks[inv] = m
    return m
end

-- 11-28 用户截图「黎明护甲为啥是？」：新物品数据里没图标名（it.i 空）→ 找游戏要图标，要不到才用问号
function BC.Icon(id)
    local f = id and ((C_Item and C_Item.GetItemIconByID) or GetItemIcon)
    local ok, v = pcall(f or function() end, id)
    return ok and v or nil
end

local function hideAll() for _, m in pairs(marks) do m:Hide() end end

local function panelShown()
    local f = _G.PaperDollFrame or _G.CharacterFrame
    return f and f.IsShown and f:IsShown()
end

function BC.Update(lvOverride)
    if not (BC.Enabled() and panelShown()) then hideAll(); return end
    local list, spec, lv = BC.Compute(lvOverride)
    BC.spec, BC.lv = spec, lv
    local seen = {}
    for _, s in ipairs(SLOTS) do
        local e = list[s[1]]
        if e and e.state == "check" and not BC.CheckOn() then e = nil end
        local m = e and mark(s[2])
        if m then
            seen[s[2]] = true
            m._e = e
            local check = e.state == "check"
            m:SetSize(check and CHECK_SIZE or SIZE, check and CHECK_SIZE or SIZE)
            m.icon:SetShown(not check); m.border:SetShown(not check); m.check:SetShown(check)
            if not check then
                m.icon:SetTexture((e.it.i and e.it.i ~= "") and ("Interface\\Icons\\" .. e.it.i) or BC.Icon(e.it.id) or QM)
                m.icon:SetDesaturated(e.state == "down")
            end
            m:Show()
        end
    end
    -- 第一次看到角标：聊天框说一句这是什么（只说一次）
    if next(seen) and ns.db and ns.db.ui and not ns.db.ui.bisCornerHint then
        ns.db.ui.bisCornerHint = true
        ns.Print(ns.L("角色面板装备格角上的小图标 = GearInsight 当前等级推荐装备：悬停看从哪来，点击指引获取，Alt + 点击换个角放",
            "The small icons on your character panel slots are GearInsight picks for your level: hover for source, click for directions, Alt-click to move them"))
    end
    for inv, m in pairs(marks) do if not seen[inv] then m:Hide(); m._e = nil end end
end

local function safeUpdate(lv) local ok, err = pcall(BC.Update, lv); if not ok then BC.lastErr = err end end

function BC.Hook()
    if BC.hooked then return end
    local f = _G.PaperDollFrame or _G.CharacterFrame
    if not (f and f.HookScript) then return end
    BC.hooked = true
    f:HookScript("OnShow", function()
        safeUpdate()
        -- 等一帧：OnShow 时装备信息 / 槽按钮布局可能还没就绪
        if C_Timer and C_Timer.After then C_Timer.After(0, function() safeUpdate() end) end
    end)
    f:HookScript("OnHide", hideAll)
end

local ev = CreateFrame("Frame")
BC.ev = ev
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a1)
    if e == "PLAYER_ENTERING_WORLD" then BC.Hook(); return end
    if e == "MODIFIER_STATE_CHANGED" then
        if BC.hover and (a1 == "LSHIFT" or a1 == "RSHIFT") and GameTooltip:IsOwned(BC.hover) then pcall(BC.OnEnter, BC.hover) end
        return
    end
    if e == "PLAYER_REGEN_ENABLED" then
        if not BC.pendingCombat then return end
        BC.pendingCombat = nil
    end
    -- 升级事件里 UnitLevel 可能还是旧的 → 用事件给的新等级
    safeUpdate(e == "PLAYER_LEVEL_UP" and a1 or nil)
end)

table.insert(ns.modules, function() BC.Hook() end)

-- /gi bis：开 / 关
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.bis = function(rest)
    local sub, arg = tostring(rest or ""):match("^(%S*)%s*(.-)$")
    if sub == "pos" then
        local map = { ["右上"] = "TOPRIGHT", ["左上"] = "TOPLEFT", ["左下"] = "BOTTOMLEFT", ["右下"] = "BOTTOMRIGHT",
            tr = "TOPRIGHT", tl = "TOPLEFT", bl = "BOTTOMLEFT", br = "BOTTOMRIGHT" }
        local v = map[arg] or map[arg:lower()]
        if v then BC.SetPos(v) end
        ns.Print(string.format(ns.L("推荐装备角标位置：%s（/gi bis pos 左上|右上|左下|右下）", "BiS corner icon position: %s (/gi bis pos tl|tr|bl|br)"), BC.PosName()))
        return
    end
    BC.SetEnabled(not BC.Enabled())
    ns.Print(BC.Enabled() and ns.L("角色面板推荐装备角标：已开", "Character panel BiS corner icons: on")
        or ns.L("角色面板推荐装备角标：已关", "Character panel BiS corner icons: off"))
end
