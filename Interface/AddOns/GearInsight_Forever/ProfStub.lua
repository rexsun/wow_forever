-- 专业子插件（GearInsight_Forever_Prof）在主插件里的「占位」（11-13 重构第 4 期，docs/forever-ui-refactor-design.md 第 4.3 节）
-- 专业页、冲级路线、配方库、专业助手和两张大表（ProfData.lua / ProfRecipes.lua，离线约 4.4 MB）登录不加载，第一次用到才 LoadAddOn：
--   · 点「专业」页签 / /gi prof / 小地图菜单「专业」（都走 ToggleMain("prof") → 下面的占位页）
--   · 升级规划页画专业行（ns.ProfPlanItems / ns.ProfRenderRow / ns.ProfOpenTab 外壳）
--   · 内核里漏改的 ns.Prof.<专业页才用的函数> / ns.ProfData / ns.ProfRecipes 读取（元表 / 占位表兜底，不会静默拿到 nil）
-- 登录就要用的留在主插件：Prof.lua 小核（读角色专业、专业名、事件、探针、/gi prof 命令）+ ProfCoreData.lua 精简数据
--   + ProfSeen.lua（见到图纸记出处）+ ReagentSrc.lua / ReagentSrcData.lua（材料鼠标提示，默认开、任何物品提示都会问一句，
--   放进子插件 = 指到第一种材料就把 4 MB 全拉进来，所以它和它约 260 KB 的数据留在内核）
--   + Prices.lua 价格层（HOLD；只读写存档、不建框体，以后拍卖行扫描要在拍卖行事件里直接写价格，不该为了记一笔价拉起整个专业模块）。
local _, ns = ...

local M = ns.LazyModule({ key = "prof", addon = "GearInsight_Forever_Prof", zh = "专业", en = "Professions",
    what = "专业页 / 冲级路线 / 配方库", whatEn = "the Professions page / leveling routes / recipe library" })
ns._ProfMod = M   -- 测试用

-- ⛔ 页名 / 顺序 / 图标要和 PageProf.lua 里真页的 ns.RegisterPage 一模一样
-- 11-14 order 1.85 → 1.15：专业从「升级」大类里拿出来成了左栏独立一级（UI.lua GROUPS 的 grp_up 1.1 / grp_gear 1.2 之间）
M:Page({ key = "prof", order = 1.15, title = ns.L("专业", "Professions"), tabTitle = ns.L("专业", "Profs"),
    icon = "Interface\\Icons\\Trade_BlackSmithing", hold = true, file = "PageProf.lua" })

-- 升级规划（_Plan）里画专业行用的函数
M:Shell("ProfPlanItems", { file = "ProfLib.lua" })
M:Shell("ProfRenderRow", { file = "ProfLib.lua" })
M:Shell("ProfOpenTab", { file = "PageProf.lua" })
M:Shell("ProfRecipeBySpell", { file = "PageProf.lua" })   -- 漏改兜底（内核原来经验食物走它，现在走 ns.ProfFoodItem）

-- 大表：漏改的 ns.ProfData.x / ns.ProfRecipes.x 读取 → 加载后返回真表里的字段
M:Table("ProfData", "ProfData.lua")
M:Table("ProfRecipes", "ProfRecipes.lua")

-- ns.Prof 上专业页才用的函数（ProfLib.lua / ProfPlan.lua 挂上去的）：没加载时一读就加载
--   ⛔ 名单要和那两个文件实际挂的一致（gi_forever_split_p4_test.py 核对）
ns._ProfLibNames = {
    "GatherColor", "HEX", "COLOR_NAME", "RecipeColor", "TierIndex", "NextTier", "RouteStep", "CurrentZone", "ZoneGather", "XpFoods",
    "BlueprintProf", "LegacyClaimed", "Strategy", "SetStrategy", "GATHER", "CRAFT",
    "MUST_GAP", "MUST_LEVELS", "Legs", "LegAt", "LegFor", "CurLeg", "NodeName", "ZoneGate", "ZoneReach", "Gate", "SideOK", "FirstSpot",
    "TrainerIn", "AnyTrainer", "NextTrainerLeg", "Hub", "CAPITAL", "CAPITALS", "CityHub", "TrainWhere", "PRIMARY", "PICK", "PICK_NOTE",
    "Planned", "SetPlanned", "PlanSkills", "Timeline", "CampHas", "CraftNow", "WHERE",
}
if M.installed and type(ns.Prof) == "table" and not getmetatable(ns.Prof) then
    local LIB = {}
    for _, k in ipairs(ns._ProfLibNames) do LIB[k] = true end
    setmetatable(ns.Prof, { __index = function(t, k)
        if not LIB[k] or ns._modReady.prof then return nil end
        M:Load(nil, true)
        return rawget(t, k)
    end })
end

function ns.ProfLoad() return M:Load(nil, true) end

-- 11-15 用户「专业购买的快捷窗口」：开商人 / 拍卖行时贴一个小窗列出专业路线现在要买的（PageProf.lua 的 ns.ProfShop.QuickShow）
--   主插件只管事件：学了制造 / 烹饪 / 急救、没关掉（ns.db.prof.quick ~= false）、不在战斗 → 才加载专业子插件（不学专业的人不会多占内存）
local QUICK_KEYS = { alchemy = true, blacksmithing = true, enchanting = true, engineering = true, leatherworking = true, tailoring = true, cooking = true, firstaid = true }
local function quickWanted()
    if not ns.db or (ns.db.prof and ns.db.prof.quick == false) then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    local P = ns.Prof
    local sk = P and P.Skills and P.Skills() or {}
    for k, s in pairs(sk) do if QUICK_KEYS[k] and type(s) == "table" and (tonumber(s.r) or 300) < 300 then return true end end
    return false
end
ns.ProfQuickWanted = quickWanted
local qev = CreateFrame("Frame")
-- 12-03 开专业窗口也走这里：加载专业子插件后 QuickShow("trade") 转给专业窗口旁的冲级提示（ProfAnchor.lua）；它不在包里（HOLD）= 不听这个事件、开专业窗口不加载
for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", ns._ModFiles and ns._ModFiles.prof["ProfAnchor.lua"] and "TRADE_SKILL_SHOW" or nil }) do pcall(qev.RegisterEvent, qev, e) end
qev:SetScript("OnEvent", function(_, e)
    if e == "MERCHANT_CLOSED" or e == "AUCTION_HOUSE_CLOSED" then
        if ns.ProfShop and ns.ProfShop.QuickHide then pcall(ns.ProfShop.QuickHide) end
        return
    end
    if not quickWanted() then return end
    local kind = (e == "MERCHANT_SHOW") and "merchant" or e == "TRADE_SKILL_SHOW" and "trade" or "ah"
    -- 商人列表要等一帧才齐
    local function go()
        if not ns.ProfShop then pcall(ns.ProfLoad) end
        if ns.ProfShop and ns.ProfShop.QuickShow then pcall(ns.ProfShop.QuickShow, kind) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, go) else go() end
end)
ns._ProfQuickEvent = qev:GetScript("OnEvent")   -- 测试用

-- 11-15 用户截图「锚定个按钮 Gearinsight，可以直接在旁边打开冲专业页面」：拍卖行 / 商人窗口右上角挂一个「GearInsight 冲专业」按钮，
--   点了在它右边打开主面板的「专业 → 专业助手（冲级路线）」，行上的「买 / 搜」直接对着这个窗口用；面板位置只在这次贴过去，不改存的位置
function ns.ProfOpenBeside(host)
    if InCombatLockdown and InCombatLockdown() then return false end
    if ns.ProfShop and ns.ProfShop.QuickHide then pcall(ns.ProfShop.QuickHide) end   -- 页里有同样的买 / 搜，快捷窗就收起
    if not ns.ProfOpenTab then pcall(ns.ProfLoad) end
    if ns.ProfOpenTab then pcall(ns.ProfOpenTab, "route") elseif ns.ToggleMain then ns.ToggleMain("prof") end
    local m = _G.GearInsightForeverMain
    if m and host and m:IsShown() then m:ClearAllPoints(); m:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0) end
    return true
end
-- 12-15 用户截图「右上角跟那个攻略插件重叠了，能不能调」：拍卖行顶栏右侧常有别的插件按钮（无限副本手册 DungeonsForeverProf 的「扫描行情」
--   DFProfAHScanButton 挂在关闭按钮左边 8 像素、宽 122）→ 我们的「冲专业」「团本物资」按钮统一走这里排位：
--   ① 默认：量顶栏右半边别人的小按钮，最左边再往左 6 像素开始，从右往左横排（冲专业在右、团本物资在左，间隔 4）；排不下（会压到标题）→ 挪到窗口下沿右侧
--   ② Shift + 左键拖动 = 自己摆，位置存账号级存档 ns.db.ahBtn[key] = { x, y }（相对拍卖行右上角）；设置 → 界面「拍卖行按钮和小窗位置：恢复默认」清掉
local AHB = { order = { prof = 1, supply = 2 } }
ns.AHBtn = AHB
local function edge(f, hs)   -- 换算到宿主坐标：左 / 右 / 上 / 下
    local s = (f.GetEffectiveScale and f:GetEffectiveScale() or 1) / hs
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if not (l and r and t and b) then return end
    return l * s, r * s, t * s, b * s
end
-- 顶栏右半边别的插件的按钮最左边在哪（宿主坐标）；没有 = nil
function AHB.Occupied(host)
    local hs = host.GetEffectiveScale and host:GetEffectiveScale() or 1
    local hl, hr, ht = edge(host, hs)
    if not hl then return end
    local mid, minL = (hl + hr) / 2, nil
    local list = { host.GetChildren and host:GetChildren() }
    list[#list + 1] = rawget(_G, "DFProfAHScanButton")
    for _, c in ipairs(list) do
        if type(c) == "table" and not rawget(c, "_giAHKey") and c.IsVisible and c:IsVisible() and c.GetLeft then
            local l, r, t, b = edge(c, hs)
            if l and r - l < 260 and t - b < 44 and t > ht - 40 and b < ht + 12 and r > mid then minL = math.min(minL or l, l) end
        end
    end
    return minL and (minL - hr) or nil, hr - hl
end
local ahBtns = setmetatable({}, { __mode = "k" })   -- GI-499：弱表记宿主按钮映射，不往暴雪拍卖行 / 商人框体写字段
local profBtns = setmetatable({}, { __mode = "k" })
AHB._btns, AHB._profBtns = ahBtns, profBtns
function AHB.Layout(host)
    local list = type(host) == "table" and ahBtns[host]
    if not list then return end
    local pos = type(ns.db.ahBtn) == "table" and ns.db.ahBtn or {}
    local row = {}
    for k, b in pairs(list) do
        local p = pos[k]
        if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) then
            b:ClearAllPoints(); b:SetPoint("TOPRIGHT", host, "TOPRIGHT", p[1], p[2])
        elseif b:IsShown() then row[#row + 1] = b end
    end
    table.sort(row, function(a, b) return (AHB.order[a._giAHKey] or 9) < (AHB.order[b._giAHKey] or 9) end)
    local ok, occ, w = pcall(AHB.Occupied, host)
    local x = math.min(-30, ok and occ and occ - 6 or -30)
    local need = 0
    for _, b in ipairs(row) do need = need + (b:GetWidth() or 100) + 4 end
    local below = ok and w and (x - need) < -(w / 2 - 50)   -- 会压到中间标题「浏览拍卖」→ 挪到窗口下沿右侧
    if below then x = 0 end
    for _, b in ipairs(row) do
        b:ClearAllPoints()
        if below then b:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", x, -2) else b:SetPoint("TOPRIGHT", host, "TOPRIGHT", x, -2) end
        x = x - (b:GetWidth() or 100) - 4
    end
    AHB.below = below and true or false
end
-- 别的插件按钮可能比我们晚一点才挂上 → 当场排一次，0.5 / 1.5 秒后再排
function AHB.Relayout(host)
    if not host then return end
    pcall(AHB.Layout, host)
    if C_Timer and C_Timer.After then
        for _, t in ipairs({ 0.5, 1.5 }) do C_Timer.After(t, function() pcall(AHB.Layout, host) end) end
    end
end
function AHB.Reset()
    ns.db.ahBtn = nil; ns.db.ahPanel = nil   -- 12-15 顺带清掉拍卖行旁小窗的拖动位置（下面 ns.AHPanel）
    for _, n in ipairs({ "AuctionHouseFrame", "AuctionFrame" }) do pcall(AHB.Layout, rawget(_G, n)) end
end

-- 12-15 用户截图「这俩最好别重合」：拍卖行旁边两个小窗 ——「专业路线 · 拍卖行找」（_Prof PageProf.lua 的 GearInsightForeverProfQuick）
--   和「团本物资」（_Supply Supply.lua）原来都贴拍卖行右上角外侧（TOPLEFT ← 拍卖行 TOPRIGHT +4,-24），同时开就整块叠住（连两个「不再弹」和 × 一起）。
--   统一走这里摆（两个子插件都晚于内核加载，各自 Show 时调 ns.AHPanel.Place）：
--   ① 没存档：照旧贴拍卖行右边；真压住另一个开着的小窗 → 贴到它外侧：右边放得下 → 右边，否则下面 → 左边 → 上面（都在屏幕内才选）
--   ② Shift + 左键拖动自己摆：存账号级 ns.db.ahPanel[key] = { 左, 上 }（UIParent 坐标）；有存档就照存档，也只在真压住另一个时才挪开（存档不改）
--   ③ 关掉一个：贴着它的那个先就地钉成绝对坐标 → 不跳；设置 → 界面「拍卖行按钮和小窗位置：恢复默认」清存档
local function now() return GetTime and GetTime() or 0 end
local AHP = { list = {}, seq = 0 }
ns.AHPanel = AHP
AHP.TIP = function() return ns.L("Shift+拖动可移动小窗（设置 → 界面 可恢复默认位置）", "Shift+drag to move this panel (reset in Settings > Interface)") end
local function box(f)
    local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if l and r and t and b then return l, r, t, b end
end
function AHP.Hit(a, b)   -- 两个框体矩形相交（贴边 / 留缝不算）
    local al, ar, at, ab = box(a)
    local bl, br, bt, bb = box(b)
    if not (al and bl) then return false end
    return al < br - 0.5 and bl < ar - 0.5 and ab < bt - 0.5 and bb < at - 0.5
end
local function pin(f)    -- 就地钉成绝对坐标（不再跟着别的小窗走）
    local l, t = f:GetLeft(), f:GetTop()
    f._giAHRel = nil
    if not (l and t) then return end
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
end
AHP.Pin = pin
local function others(f)
    local out = {}
    for _, o in pairs(AHP.list) do if o ~= f and o:IsShown() then out[#out + 1] = o end end
    table.sort(out, function(a, b) return (a._giAHT or 0) < (b._giAHT or 0) end)
    return out
end
-- 登记 + Shift 拖动（handles = 标题按钮这类自己吃鼠标的子框体，也能拖；拖完那一下的点击不算）
function AHP.Reg(f, key, handles)
    if rawget(f, "_giAHPKey") then return end
    f._giAHPKey = key
    AHP.list[key] = f
    if f.SetMovable then f:SetMovable(true) end
    if f.EnableMouse then f:EnableMouse(true) end
    if f.HookScript then
        f:HookScript("OnHide", function(self) for _, o in pairs(AHP.list) do if o._giAHRel == self then pin(o) end end end)
        f:HookScript("OnShow", function(self) AHP.seq = AHP.seq + 1; self._giAHT = AHP.seq end)   -- 打开先后
    end
    local function start()
        if not (IsShiftKeyDown and IsShiftKeyDown()) or (InCombatLockdown and InCombatLockdown()) then return end
        f._giMoving = true; f:StartMoving()
    end
    local function stop()
        if not f._giMoving then return end
        f._giMoving = nil; f._giDragT = now()
        f:StopMovingOrSizing()
        if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
        pin(f)
        local l, t = f:GetLeft(), f:GetTop()
        if l and t then
            ns.db.ahPanel = type(ns.db.ahPanel) == "table" and ns.db.ahPanel or {}
            ns.db.ahPanel[key] = { math.floor(l + 0.5), math.floor(t + 0.5) }
        end
    end
    local hs = { f }
    for _, h in ipairs(handles or {}) do hs[#hs + 1] = h end
    for _, h in ipairs(hs) do
        if h.RegisterForDrag then h:RegisterForDrag("LeftButton") end
        h:SetScript("OnDragStart", start); h:SetScript("OnDragStop", stop)
        if h ~= f then
            local oc = h:GetScript("OnClick")
            if oc then h:SetScript("OnClick", function(self, ...) if f._giDragT and now() - f._giDragT < 0.4 then return end return oc(self, ...) end) end
        end
    end
end
-- 摆位：先按存档 / 默认（贴宿主右边）放，再看压没压住别的开着的小窗。⛔ 先把内容和高度定好、Show 之后再调（要量自己多高；没显示过的框体量不到位置）
function AHP.Place(f, key, host, handles)
    AHP.Reg(f, key, handles)
    if not f._giAHT then AHP.seq = AHP.seq + 1; f._giAHT = AHP.seq end
    f._giAHRel = nil
    f:ClearAllPoints()
    local p = type(ns.db.ahPanel) == "table" and ns.db.ahPanel[key]
    if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
    elseif host then f:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, -24)
    else f:SetPoint("CENTER") end
    local list, hit = others(f), nil
    for _, o in ipairs(list) do if AHP.Hit(f, o) then hit = o; break end end
    if not hit then return "own" end
    if hit._giAHRel == f then pin(hit) end   -- 它正跟着我走：先钉住，免得互相锚成环
    local ol, or_, ot, ob = box(hit)
    local w, h = f:GetWidth() or 0, f:GetHeight() or 0
    local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local tries = {   -- 名字 / 新左上角 / 锚点
        { "right", or_ + 4, ot, { "TOPLEFT", hit, "TOPRIGHT", 4, 0 } },
        { "below", ol, ob - 4, { "TOPLEFT", hit, "BOTTOMLEFT", 0, -4 } },
        { "left", ol - 4 - w, ot, { "TOPRIGHT", hit, "TOPLEFT", -4, 0 } },
        { "above", ol, ot + 4 + h, { "BOTTOMLEFT", hit, "TOPLEFT", 0, 4 } },
    }
    local pick
    for _, c in ipairs(tries) do
        local l, t = c[2], c[3]
        local fits = l >= 0 and l + w <= sw and t <= sh and t - h >= 0
        if fits then   -- 也不能压住别的开着的小窗
            for _, o in ipairs(list) do
                local xl, xr, xt, xb = box(o)
                if xl and o ~= hit and l < xr and xl < l + w and t - h < xt and xb < t then fits = false end
            end
        end
        if fits then pick = c; break end
    end
    pick = pick or tries[2]   -- 哪边都放不下：下面（ClampedToScreen 兜底）
    local a = pick[4]
    f:ClearAllPoints(); f:SetPoint(a[1], a[2], a[3], a[4], a[5])
    f._giAHRel = hit   -- 跟着它（它变高 / 被拖动一起走）；它关掉时 OnHide 把我钉住
    return pick[1]
end
-- 登记一个拍卖行按钮：排位 + Shift 拖动（拖完那一下的点击不算）
function ns.AHBtnAdd(host, b, key)
    if type(host) ~= "table" or type(b) ~= "table" then return end
    b._giAHKey = key
    local list = ahBtns[host] or {}
    ahBtns[host] = list
    list[key] = b
    if b.SetMovable then b:SetMovable(true); b:RegisterForDrag("LeftButton") end
    b:SetScript("OnDragStart", function(self)
        if not (IsShiftKeyDown and IsShiftKeyDown()) or (InCombatLockdown and InCombatLockdown()) then return end
        self._giMoving = true; self:StartMoving()
    end)
    b:SetScript("OnDragStop", function(self)
        if not self._giMoving then return end
        self._giMoving = nil; self._giDragT = now()
        self:StopMovingOrSizing()
        if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
        local hs = host:GetEffectiveScale() or 1
        local _, r, t = edge(self, hs)
        local _, hr, ht = edge(host, hs)
        if r and hr then
            ns.db.ahBtn = type(ns.db.ahBtn) == "table" and ns.db.ahBtn or {}
            ns.db.ahBtn[key] = { math.floor(r - hr + 0.5), math.floor(t - ht + 0.5) }
        end
        pcall(AHB.Layout, host)
    end)
    local oc = b:GetScript("OnClick")
    b:SetScript("OnClick", function(self, ...)
        if self._giDragT and now() - self._giDragT < 0.4 then return end
        if oc then return oc(self, ...) end
    end)
    AHB.Relayout(host)
end
AHB.TIP = function() return ns.L("Shift+拖动可移动（设置 → 界面 可恢复默认位置）", "Shift+drag to move (reset in Settings > Interface)") end
-- 11-17 玩家「这个怎么关闭」：右键 = 不再显示（ns.db.prof.btn = false）；/gi 专业购买 找回（内存紧，不单独加命令 / 设置项）
local function attachBtn(host, key)
    if not host then return end
    local old = profBtns[host]
    if old then old:SetShown(not (ns.db.prof and ns.db.prof.btn == false)); AHB.Relayout(host); return end
    local b = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    if ns.SkinButton then ns.SkinButton(b) end
    b:SetSize(128, 22); b:SetText("GearInsight " .. ns.L("冲专业", "Profs"))
    if key == "merchant" then b:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", 0, -2) end   -- 商人窗口标题栏窄：挂在窗口下沿；拍卖行 → 下面 ns.AHBtnAdd 排位
    b:SetFrameLevel((host:GetFrameLevel() or 1) + 20)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, btn)
        if btn ~= "RightButton" then return ns.ProfOpenBeside(host) end
        ns.db.prof = ns.db.prof or {}; ns.db.prof.btn = false; self:Hide(); pcall(AHB.Layout, host)
        ns.Print(ns.L("冲专业按钮已隐藏，找回：/gi 专业购买 或 设置 → 界面", "Prof button hidden: /gi profshop or Settings > Interface"))
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("GearInsight · " .. ns.L("冲专业", "Profession route"), 1, 0.82, 0)
        GameTooltip:AddLine(ns.L("在旁边打开冲级路线：每行的「买 / 搜」直接对着这个窗口买图纸、材料，或在拍卖行搜。右键：不再显示", "Open your leveling route beside this window; use Buy / Search on each row. Right-click: hide"), 1, 1, 1, true)
        if key ~= "merchant" then GameTooltip:AddLine(AHB.TIP(), 0.6, 0.8, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    profBtns[host] = b
    if ns.db.prof and ns.db.prof.btn == false then b:Hide() end
    if key ~= "merchant" then ns.AHBtnAdd(host, b, "prof") end
end
ns.ProfAttachBtn = attachBtn
local bev = CreateFrame("Frame")
for _, e in ipairs({ "MERCHANT_SHOW", "AUCTION_HOUSE_SHOW" }) do pcall(bev.RegisterEvent, bev, e) end
bev:SetScript("OnEvent", function(_, e)
    if e == "MERCHANT_SHOW" then pcall(attachBtn, _G.MerchantFrame, "merchant")
    else pcall(attachBtn, _G.AuctionHouseFrame or _G.AuctionFrame, "ah") end
end)
-- /gi 专业购买 · /gi profshop：重新打开自动弹（开着商人 / 拍卖行时顺便弹出来）
ns.ExtraSlash = ns.ExtraSlash or {}
for _, c in ipairs({ "专业购买", "profshop" }) do
    ns.ExtraSlash[c] = function()
        ns.db.prof = ns.db.prof or {}
        ns.db.prof.quick = nil; ns.db.prof.btn = nil   -- 11-17 顺带找回右键隐藏的「冲专业」按钮
        for _, h in ipairs({ _G.MerchantFrame or false, _G.AuctionHouseFrame or false, _G.AuctionFrame or false }) do if h and profBtns[h] then attachBtn(h) end end
        ns.Print(ns.L("专业购买窗口和「冲专业」按钮：开商人 / 拍卖行时自动弹（已打开）", "Profession shopping window & button: on"))
        if not ns.ProfShop then pcall(ns.ProfLoad) end
        local S = ns.ProfShop
        if S and S.MerchantOpen and S.MerchantOpen() then S.QuickShow("merchant", true)
        elseif S and S.AHOpen and S.AHOpen() then S.QuickShow("ah", true) end
    end
end
for _, c in ipairs({ "购物清单", "購物清單", "shoplist" }) do
    ns.ExtraSlash[c] = function()
        if not ns.ProfShopListOpen then pcall(ns.ProfLoad) end
        local fn = ns.ExtraSlash and ns.ExtraSlash[c]
        if type(fn) == "function" and ns.ProfShopListOpen then fn() end
    end
end

-- 11-17 用户「这些弹出的功能都确保能永久关闭」：按需加载的子插件里会自己弹出来的东西，关掉后这个子插件登录时可能就不加载了，
--   真模块的「窗口与提醒」条目也就没了 → 这里放同 key 的占位：读存档显示状态，点「打开」写回存档再加载子插件（真模块加载后用同一个 key 顶替）
M:Window({ key = "profShop", order = 71, title = function() return ns.L("专业购买窗口（开商人 / 拍卖行时）", "Profession shopping window") end,
    state = function()
        local p = ns.db and ns.db.prof
        return (type(p) == "table" and p.quick == false) and ns.L("已关闭（/gi 专业购买 仍能打开）", "Closed") or ns.L("开商人 / 拍卖行时弹出", "Pops up at merchants / the AH")
    end,
    actions = function()
        local p = ns.db and ns.db.prof
        local on = not (type(p) == "table" and p.quick == false)
        return { { text = on and ns.L("关闭", "Turn off") or ns.L("打开", "Turn on"), fn = function()
            if not ns.db then return end
            if type(ns.db.prof) ~= "table" then ns.db.prof = {} end
            if on then ns.db.prof.quick = false else ns.db.prof.quick = nil end
        end } }
    end }, "PageProf.lua")
