-- 12-09 饰品小窗口（HOLD，待游戏内验收）
--   来历：用户截图黎明之印 13209 的鼠标提示「有这个优先在亡灵区域装备这个」→ 答复已有「瘟疫之地 / 斯坦索姆 / 通灵学院自动戴黎明饰品」（_Mount 的 MountCommission.lua）；
--     用户：「自动换饰品功能，然后做一个饰品小窗口，可以看到当前的两个饰品，点击可以使用，换的时候，有动画提示」
--   ① 小窗：两个按钮 = 饰品栏 13 / 14（图标 + 冷却转圈 + 悬停物品提示）
--      左键 = 使用（SecureActionButtonTemplate，type1 = "item"、item = "13" / "14" 静态属性，战斗中也能点；被动饰品点了无事发生）
--      右键 = 换饰品（脱战才行）：弹背包里所有饰品（图标 + 名字），点一个换到这一格；战斗中右键 = 窗下小字「脱战后再换」
--      拖动：标题条左键拖 / 按钮上 Shift+左键拖，位置存档 ns.db.ui.trinketWinPos；标题条右键 = 选项菜单（锁定位置 / 隐藏小窗 / 自动换饰品三个开关）
--      角标：这一格是 _Mount 自动换上的（ns.db.mtSwaps[角色][格] 记录的物品 = 身上这件）→ z = "ad"「亡灵」/ z = "sw"「游泳」/ 没 z（胡萝卜等提速）「坐骑」
--   ② 换的时候有动画：PLAYER_EQUIPMENT_CHANGED 且 13 / 14 物品号变了 → 新图标缩放弹入 + 金色闪光边框、旧图标淡出；
--      窗下一行小字「换上 黎明之印（换下 xxx）」约 1.5 秒淡出。全用 AnimationGroup，⛔ 不建常驻 OnUpdate、不注册 COMBAT_LOG_EVENT_UNFILTERED
--   ③ 自动换饰品：_Mount 的胡萝卜 / 黎明饰品 / 游泳扣环逻辑一行不改；选项菜单里的三个开关复用原存档键
--      （ns.db.mountTrinket / ns.db.mtComm / ns.db.mtOpt.sw），_Mount 加载了就调它的 SetOpt / Sync，没加载只写存档
--      黎明之印 13209 / 黎明符文 19812 / 委任徽章 12846 的鼠标提示加一行「亡灵区域自动戴：…（已开 / 已关）」（内核放不下：只在这里，子插件没加载就不出）
--   ④ 设置 → 通用「饰品小窗口」：显示（默认开）+ 锁定位置；「窗口与提醒」里也有；任何等级都显示，两格都空时藏
--   触发：组队信标 _Group 的 TrinketWinHook.lua 登录时 LoadAddOn（内核 0 增长；信标被设成「点了才加载」= 没有小窗，已知限制）；关着也加载（开关在这里登记，要能再打开）
--   ⛔ 战斗中不许 Show / Hide / 挪动安全框体：InCombatLockdown 守卫，排队到 PLAYER_REGEN_ENABLED；菜单是普通框体、贴 UIParent（不锚到安全按钮上，免得被连带保护）
--   ⛔ 不给暴雪全局赋值；《无限》客户端没有全局 GetItemCount 之类：C_Container / C_Item 优先；这里的文件晚于主插件加载：ns = _G.GearInsightForever or ns
local _, ns = ...; ns = _G.GearInsightForever or ns
if ns.TrinketWin then return end   -- 网易DD 包并进主文件夹后又被 LoadAddOn 一次：别建第二份
local TW = {}
ns.TrinketWin = TW
local L = function(cn, en) return ns.L and ns.L(cn, en) or cn end

TW.SLOTS = { 13, 14 }
TW.cur, TW.played = { [13] = {}, [14] = {} }, {}
TW.SIZE, TW.GAP, TW.HEAD, TW.ROW = 36, 4, 14, 22
TW.DAWN = { [13209] = 1, [19812] = 1, [12846] = 1 }   -- 黎明之印 / 黎明符文 / 银色黎明委任徽章（MountCommission.lua 的 AD 同一套）
local WHY = { ad = { "亡灵", "Undead" }, sw = { "游泳", "Swim" } }   -- _Mount 换装记录的 z；没 z = 上马提速（胡萝卜 / 沙漠玫瑰）
local EMPTY = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket"
local GLOW = "Interface\\Buttons\\UI-ActionButton-Border"

local function combat() return InCombatLockdown and InCombatLockdown() and true or false end
local function inv(sl) return GetInventoryItemID and GetInventoryItemID("player", sl) or nil end
local function invLink(sl) return GetInventoryItemLink and GetInventoryItemLink("player", sl) or nil end
local function ui() ns.db.ui = ns.db.ui or {}; return ns.db.ui end
local function C(name) local c = rawget(_G, "C_Container"); return (type(c) == "table" and c[name]) or rawget(_G, name) end
local function CI(name) local c = rawget(_G, "C_Item"); return (type(c) == "table" and c[name]) or rawget(_G, name) end

-- 开关 ns.db.ui.trinketWin（false = 关，nil = 默认开）· 锁定 ns.db.ui.trinketWinLock（true = 锁）
function TW.On() return not (ns.db and ns.db.ui and ns.db.ui.trinketWin == false) end
function TW.Locked() return ns.db ~= nil and ns.db.ui ~= nil and ns.db.ui.trinketWinLock == true end

-- 物品名：链接里的 [名字] 优先，其次按物品号问客户端
function TW.Name(x)
    if type(x) == "string" then
        local n = x:match("|h%[(.-)%]|h")
        if n and n ~= "" then return n end
    end
    local id = tonumber(x) or (type(x) == "string" and tonumber(x:match("item:(%d+)") or ""))
    local ok, n = pcall(CI("GetItemNameByID") or CI("GetItemInfo"), id)
    if ok and type(n) == "string" and n ~= "" then return n end
    return "#" .. tostring(id)
end

-- 这一格为什么换的（角标字）：_Mount 换装记录里这一格换上的就是身上这件 → 亡灵 / 游泳 / 坐骑；玩家自己戴的 = nil
--   记录格式见 MountTrinket.lua MT.Rec()：ns.db.mtSwaps[名字-服务器] = { v = 2, [格] = { 原装, 换上的物品号, z = "ad" / "sw" / nil } }
function TW.Why(sl)
    local t = ns.db and ns.db.mtSwaps
    local me = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
    local r = type(t) == "table" and t[me]
    r = type(r) == "table" and r.v == 2 and r[sl]
    if type(r) ~= "table" or r[2] == nil or r[2] ~= inv(sl) then return nil end
    local w = WHY[r.z]
    if w then return L(w[1], w[2]) end
    if r.z == nil then return L("坐骑", "Mount") end
end

-- ---------- 动画（AnimationGroup；mock / 老客户端没有就跳过）----------
local function group(region, fin)
    local g = region and region.CreateAnimationGroup and region:CreateAnimationGroup()
    if g and fin then g:SetScript("OnFinished", fin) end
    return g
end
local function alpha(g, a, b, dur, order, delay)
    local x = g:CreateAnimation("Alpha")
    if not x then return end
    if x.SetFromAlpha then x:SetFromAlpha(a); x:SetToAlpha(b) elseif x.SetChange then x:SetChange(b - a) end
    x:SetDuration(dur)
    x:SetOrder(order or 1)
    if delay and x.SetStartDelay then x:SetStartDelay(delay) end
    return x
end
local function play(g) if g then g:Stop(); g:Play() end end

-- 新图标：缩放弹入（0.3 → 1）+ 淡入 · 金边：亮一下再慢慢暗掉 · 旧图标：淡出后藏
local function anims(b)
    local x = {}   -- 动画组放普通表 b.fx（pop 弹入 / glow 金边 / old 旧图标）：没有动画接口时就是空表，播的地方判 nil
    b.fx = x
    x.pop = group(b.icon)
    if x.pop then
        local s = x.pop:CreateAnimation("Scale")
        if s then
            if s.SetScaleFrom then s:SetScaleFrom(0.3, 0.3); s:SetScaleTo(1, 1)
            elseif s.SetFromScale then s:SetFromScale(0.3, 0.3); s:SetToScale(1, 1) end
            s:SetDuration(0.25)
            if s.SetSmoothing then s:SetSmoothing("OUT") end
        end
        alpha(x.pop, 0, 1, 0.15)
    end
    x.glow = group(b.glow, function() b.glow:Hide() end)
    if x.glow then alpha(x.glow, 0, 1, 0.12, 1); alpha(x.glow, 1, 0, 0.9, 2) end
    x.old = group(b.old, function() b.old:Hide() end)
    if x.old then alpha(x.old, 1, 0, 0.4) end
end

-- 窗下一行小字：停 1.1 秒再 0.4 秒淡出（≈ 1.5 秒）
function TW.Msg(s)
    local f = TW.f
    if not (f and f.msg) then return end
    f.msg:SetText(s)
    f.msg:Show()
    TW.lastMsg = s
    play(TW.fxMsg)
end

-- 一格换了：b.old 盖上旧图标淡出，新图标弹入 + 金边闪一下 → 返回这一格的说明「换上 X（换下 Y）」
function TW.Swapped(b, oldLink, oldTex, newLink)
    if oldTex then b.old:SetTexture(oldTex); b.old:Show(); play(b.fx.old) end
    if newLink then b.glow:Show(); play(b.fx.glow); play(b.fx.pop) end
    TW.played[b.slot] = (TW.played[b.slot] or 0) + 1   -- 测试用：这一格播过几次
    if newLink and oldLink then return L("换上 ", "Equipped ") .. TW.Name(newLink) .. L("（换下 ", " (replacing ") .. TW.Name(oldLink) .. L("）", ")") end
    if newLink then return L("换上 ", "Equipped ") .. TW.Name(newLink) end
    if oldLink then return L("卸下 ", "Removed ") .. TW.Name(oldLink) end
end

-- ---------- 小窗 ----------
function TW.StartMove()
    if TW.Locked() or combat() or not TW.f then return end
    TW.f:StartMoving()
    TW.moving = true
end
function TW.StopMove()
    if not (TW.moving and TW.f) then return end
    TW.moving = nil
    TW.f:StopMovingOrSizing()
    local p, _, rp, x, y = TW.f:GetPoint(1)
    if p then ui().trinketWinPos = { p, rp or p, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
end
-- 默认位置：屏幕中间偏左下（上马换装图标在偏右下 220, -120，两个别叠）
function TW.Place()
    local f = TW.f
    if not f or combat() then return end
    local p = ns.db and ns.db.ui and ns.db.ui.trinketWinPos
    f:ClearAllPoints()
    if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", -220, -120) end
end

local function enter(b)
    if not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if not (inv(b.slot) and GameTooltip:SetInventoryItem("player", b.slot)) then
        GameTooltip:SetText(b.slot == 13 and L("饰品 · 上格（空）", "Trinket 1 (empty)") or L("饰品 · 下格（空）", "Trinket 2 (empty)"))
    end
    local why = TW.Why(b.slot)
    if why then GameTooltip:AddLine(L("自动换上的：", "Auto-equipped: ") .. why, 0.4, 0.8, 1) end
    GameTooltip:AddLine(L("左键使用 · 右键换饰品 · Shift+拖动挪位置", "Left: use · Right: swap · Shift-drag: move"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end
local function leave() if GameTooltip then GameTooltip:Hide() end end

function TW.Button(f, i, sl)
    local S = TW.SIZE
    local b = CreateFrame("Button", "GearInsightForeverTrinket" .. sl, f, "SecureActionButtonTemplate")
    b.slot = sl
    b:SetSize(S, S)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 4 + (i - 1) * (S + TW.GAP), -TW.HEAD)
    b:RegisterForClicks("AnyUp", "AnyDown")   -- 新版安全按钮按「按下 / 松开」哪一下触发看 ActionButtonUseKeyDown：两个都登记
    -- 静态属性（建好就不再改，战斗中也能点）：左键 = 用这一格的饰品；右键不设 = 没有安全动作，只走下面 PostClick 开换饰品菜单
    b:SetAttribute("type1", "item")
    b:SetAttribute("item", tostring(sl))
    b:SetAttribute("shift-type1", "")   -- Shift+左键留给拖动：不使用
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.old = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.old:SetAllPoints()
    b.old:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.old:Hide()
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetTexture(GLOW)
    b.glow:SetBlendMode("ADD")
    b.glow:SetVertexColor(1, 0.82, 0.2)
    b.glow:SetSize(S * 1.75, S * 1.75)
    b.glow:SetPoint("CENTER")
    b.glow:Hide()
    b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.tag:SetPoint("BOTTOM", b, "BOTTOM", 0, 1)
    local font = b.tag.GetFont and b.tag:GetFont()
    if font then b.tag:SetFont(font, 10, "OUTLINE") end
    b.tag:SetTextColor(0.4, 0.85, 1)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", enter)
    b:SetScript("OnLeave", leave)
    b:SetScript("PostClick", function(self, btn, down)
        if btn == "RightButton" and not down then TW.SwapMenu(self) end
    end)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() if IsShiftKeyDown and IsShiftKeyDown() then TW.StartMove() end end)
    b:SetScript("OnDragStop", TW.StopMove)
    anims(b)
    return b
end

function TW.Build()
    if TW.f then return TW.f end
    local S = TW.SIZE
    local f = CreateFrame("Frame", "GearInsightForeverTrinketWin", UIParent)
    TW.f = f
    f:SetSize(S * 2 + TW.GAP + 8, S + TW.HEAD + 4)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    -- 标题条：左键拖动、右键选项菜单
    local h = CreateFrame("Frame", nil, f)
    h:SetPoint("TOPLEFT")
    h:SetPoint("TOPRIGHT")
    h:SetHeight(TW.HEAD)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", TW.StartMove)
    h:SetScript("OnDragStop", TW.StopMove)
    h:SetScript("OnMouseUp", function(self, btn) if btn == "RightButton" then TW.OptMenu(self) end end)
    h:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("饰品小窗口", "Trinket window"))
        GameTooltip:AddLine(L("拖动挪位置 · 右键：锁定 / 隐藏 / 自动换饰品开关", "Drag to move · Right-click: lock / hide / auto-swap options"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", leave)
    f.head = h
    local t = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t:SetPoint("CENTER", 0, 0)
    t:SetText(L("饰品", "Trinkets"))
    TW.btn = {}
    for i, sl in ipairs(TW.SLOTS) do TW.btn[i] = TW.Button(f, i, sl) end
    -- 窗下一行小字（换上 X（换下 Y）/ 脱战后再换），普通文字不吃鼠标
    f.msg = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.msg:SetPoint("TOP", f, "BOTTOM", 0, -3)
    f.msg:Hide()
    TW.fxMsg = group(f.msg, function() f.msg:Hide() end)
    if TW.fxMsg then alpha(TW.fxMsg, 1, 0, 0.4, 1, 1.1) end
    f:Hide()
    TW.Place()
    return f
end

-- 两格的图标 / 冷却 / 角标；anim = 装备变了（PLAYER_EQUIPMENT_CHANGED）：物品号变了的格播动画 + 窗下小字
function TW.Refresh(anim)
    local f = TW.f
    if not f then return end
    local said = {}
    for _, b in ipairs(TW.btn) do
        local sl = b.slot
        local id, lk = inv(sl), invLink(sl)
        local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", sl) or nil
        local o = TW.cur[sl]   -- 上一次刷新时这一格是什么（状态放普通表，不挂在框体上）
        if anim and TW.ready and o.id ~= id then
            local s = TW.Swapped(b, o.lk or o.id, o.tex, id and (lk or id))
            if s then said[#said + 1] = s end
        end
        o.id, o.lk, o.tex = id, lk, tex
        b.icon:SetTexture(tex or EMPTY)
        if b.icon.SetDesaturated then b.icon:SetDesaturated(not tex) end
        local why = TW.Why(sl)
        b.tag:SetText(why or "")
        if why then b.tag:Show() else b.tag:Hide() end
    end
    TW.ready = true
    if #said > 0 then TW.Msg(table.concat(said, L("；", "; "))) end
    TW.Cooldown()
    TW.Apply()
end
function TW.Cooldown()
    if not (TW.f and GetInventoryItemCooldown) then return end
    for _, b in ipairs(TW.btn) do
        local s, d, e = GetInventoryItemCooldown("player", b.slot)
        if s and d and d > 0 and e ~= 0 then b.cd:SetCooldown(s, d) elseif b.cd.Clear then b.cd:Clear() else b.cd:SetCooldown(0, 0) end
    end
end

-- 显示 = 开着 + 至少一格有饰品；⛔ 战斗中不动（排队到脱战）
function TW.Want() return TW.On() and (inv(13) ~= nil or inv(14) ~= nil) end
function TW.Apply()
    local f = TW.f
    if not f then return end
    local w = TW.Want()
    if (f:IsShown() and true or false) == w then return end
    if combat() then TW.pend = true; return end
    if w then f:Show() else f:Hide(); TW.CloseMenu() end
end

-- ---------- 菜单（普通框体，贴 UIParent 摆在按钮上方；点一行执行、再点同一个按钮 / Esc 关）----------
function TW.CloseMenu() if TW.m then TW.m:Hide() end end
local function row(m, i)
    local r = CreateFrame("Button", nil, m)
    r:SetHeight(TW.ROW)
    r:SetPoint("TOPLEFT", m, "TOPLEFT", 6, -6 - (i - 1) * TW.ROW)
    r:SetPoint("RIGHT", m, "RIGHT", -6, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(TW.ROW - 4, TW.ROW - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.text:SetJustifyH("LEFT")
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r:SetScript("OnClick", function(self)
        local x = self.data or {}
        if x.off then return end
        TW.CloseMenu()
        if x.fn then local ok, err = pcall(x.fn); if not ok then TW.lastErr = err end end
    end)
    m.rows[i] = r
    return r
end
-- rows = { { text, icon = 贴图 / nil, check = true / false / nil（不是勾选行）, off = 灰掉不能点, fn } }
function TW.Menu(owner, rows)
    local m = TW.m
    if m and m:IsShown() and m.owner == owner then m:Hide(); return m end   -- 再点一次同一处 = 关
    if not m then
        m = CreateFrame("Frame", "GearInsightForeverTrinketMenu", UIParent)
        m:SetFrameStrata("DIALOG")
        m:EnableMouse(true)
        m:SetClampedToScreen(true)
        local bg = m:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.07, 0.94)
        m.rows = {}
        if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "GearInsightForeverTrinketMenu") end   -- Esc 关（往暴雪表里加一项，不重新赋值）
        TW.m = m
    end
    local w = 200
    for i, x in ipairs(rows) do
        local r = m.rows[i] or row(m, i)
        local ic = x.icon
        if x.check ~= nil then ic = x.check and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up" end
        r.icon:SetTexture(ic)
        if ic then r.icon:Show() else r.icon:Hide() end
        r.text:SetText(x.text)
        if x.off then r.text:SetTextColor(0.5, 0.5, 0.5) else r.text:SetTextColor(1, 1, 1) end
        r.data = x
        r:Show()
        local tw = r.text.GetStringWidth and tonumber(r.text:GetStringWidth()) or 0
        if tw + 44 > w then w = tw + 44 end
    end
    for i = #rows + 1, #m.rows do m.rows[i]:Hide() end
    m:SetSize(math.min(w, 420), #rows * TW.ROW + 12)
    m:ClearAllPoints()
    local l, t = owner.GetLeft and owner:GetLeft(), owner.GetTop and owner:GetTop()
    if l and t then m:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, t + 4) else m:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
    m.owner, m.list = owner, rows
    m:Show()
    return m
end

-- 背包里的饰品 → { b, s, id, link, tex }（按物品名排）
function TW.BagTrinkets()
    local out = {}
    local num, gid, glk = C("GetContainerNumSlots"), C("GetContainerItemID"), C("GetContainerItemLink")
    local info = CI("GetItemInfoInstant")
    if not (num and gid) then return out end
    for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
        for s = 1, tonumber(num(bag)) or 0 do
            local id = gid(bag, s)
            if id then
                local loc, tex
                if info then local ok, _, _, _, l, t = pcall(info, id); if ok then loc, tex = l, t end end
                if not loc and ns.ItemInfo then local t = { pcall(ns.ItemInfo, id) }; loc, tex = t[10], t[11] end   -- 《无限》没有全局 GetItemInfo：走 ns.ItemInfo（第 9 个 = 装备位置）
                if loc == "INVTYPE_TRINKET" then
                    local lk = glk and glk(bag, s)
                    out[#out + 1] = { b = bag, s = s, id = id, link = lk, tex = tex, name = TW.Name(lk or id) }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- 背包第几格的饰品 → 这一格（和 MountTrinket.lua 的 put 同一做法：拿起来点装备栏，换下来的落回背包那格）
function TW.Equip(sl, e)
    if combat() then TW.Msg(L("脱战后再换", "Swap after combat")); return false end
    local pick, gid = C("PickupContainerItem"), C("GetContainerItemID")
    if not (pick and PickupInventoryItem and e) then return false end
    if gid and gid(e.b, e.s) ~= e.id then return false end   -- 菜单开着时背包变了：这格已经不是它
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
    pick(e.b, e.s)
    if CursorHasItem and not CursorHasItem() then return false end   -- 那一格锁着没拿起来：别去点装备栏
    PickupInventoryItem(sl)
    if CursorHasItem and CursorHasItem() then pick(e.b, e.s) end
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
    return true
end

-- 右键一格：背包饰品列表（战斗中 = 窗下小字「脱战后再换」）
function TW.SwapMenu(b)
    if combat() then TW.CloseMenu(); TW.Msg(L("脱战后再换", "Swap after combat")); return end
    local rows = {}
    for _, e in ipairs(TW.BagTrinkets()) do
        rows[#rows + 1] = { text = e.link or e.name, icon = e.tex, fn = function() TW.Equip(b.slot, e) end }
    end
    if #rows == 0 then rows[1] = { text = L("背包里没有别的饰品", "No other trinkets in your bags"), off = true } end
    table.insert(rows, 1, { text = b.slot == 13 and L("换到上格：", "Swap into slot 1:") or L("换到下格：", "Swap into slot 2:"), off = true })
    return TW.Menu(b, rows)
end

-- ---------- 自动换饰品开关（复用 _Mount 的存档键；_Mount 加载了调它的 SetOpt / Sync，没加载只写存档）----------
local function mtSync()
    local MT = ns.MountTrinket
    if MT then MT.wait = true; pcall(MT.Sync); pcall(MT.BtnUpdate) end
end
TW.OPTS = {
    { "on", "上马自动换胡萝卜（提速饰品）", "Mount: swap to speed trinkets",
      function() return ns.db.mountTrinket ~= false end,
      function(v) if v then ns.db.mountTrinket = nil else ns.db.mountTrinket = false end; mtSync() end },   -- 同内核 MountStub.lua mtSet
    { "ad", "亡灵区域戴黎明饰品（瘟疫之地 / 斯坦索姆 / 通灵学院）", "Dawn trinket in undead zones (Plaguelands / Strat / Scholo)",
      function() return ns.db.mtComm ~= false end,
      function(v)
          local MT = ns.MountTrinket
          if MT and MT.AC and MT.AC.SetOpt then return MT.AC.SetOpt("on", v) end
          ns.db.mtComm = false
          if v then ns.db.mtComm = nil end
      end },
    { "sw", "游泳时戴海加尔邮政扣环", "Hyjal Postal Buckle while swimming",
      function() local o = ns.db.mtOpt; return not (o and o.sw == false) end,
      function(v)
          local MT = ns.MountTrinket
          if MT and MT.SetOpt then return MT.SetOpt("sw", v) end
          local o = ns.db.mtOpt or {}
          o.sw = v and true or false
          ns.db.mtOpt = o
      end },
}
function TW.Opt(k, v)
    for _, o in ipairs(TW.OPTS) do
        if o[1] == k then
            if v == nil then return o[4]() end
            o[5](v)
            if ns.RefreshSettings then pcall(ns.RefreshSettings) end
            return v
        end
    end
end
function TW.OptMenu(owner)
    local rows = {}
    for _, o in ipairs(TW.OPTS) do
        local k = o[1]
        rows[#rows + 1] = { text = L(o[2], o[3]), check = TW.Opt(k), fn = function() TW.Opt(k, not TW.Opt(k)) end }
    end
    rows[#rows + 1] = { text = L("锁定位置", "Lock position"), check = TW.Locked(), fn = function() TW.SetLock(not TW.Locked()) end }
    rows[#rows + 1] = { text = L("重置位置", "Reset position"), fn = TW.ResetPos }
    rows[#rows + 1] = { text = L("|cffff9966隐藏小窗|r", "|cffff9966Hide window|r"), fn = function() TW.SetOn(false) end }
    return TW.Menu(owner, rows)
end

function TW.SetOn(v)
    if v then ui().trinketWin = nil else ui().trinketWin = false end   -- ⛔ 别写 (not v) and false or nil：恒为 nil
    if not v then
        ns.Print(L("饰品小窗口已隐藏：设置 → 通用「饰品小窗口」或「窗口与提醒」里再打开", "Trinket window hidden: turn it back on in Settings > General > Trinket window"))
    end
    TW.Init()
    TW.Apply()
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
end
function TW.SetLock(v)
    ui().trinketWinLock = v and true or nil
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
end
function TW.ResetPos()
    if ns.db and ns.db.ui then ns.db.ui.trinketWinPos = nil end
    if combat() then TW.pend = true else TW.Place() end
end

-- ---------- 黎明饰品的鼠标提示加一行 ----------
function TW.TipLine(id)
    if not TW.DAWN[tonumber(id) or 0] then return nil end
    local on = ns.db ~= nil and ns.db.mtComm ~= false
    return L("亡灵区域自动戴：瘟疫之地 / 斯坦索姆 / 通灵学院", "Auto-equipped in undead zones: Plaguelands / Stratholme / Scholomance")
        .. (on and L("（已开）", " (on)") or L("（已关）", " (off)")), on
end
local function tip(tt, id)
    if not tt or rawget(tt, "__gifTW") == id then return end
    local s, on = TW.TipLine(id)
    if not s then return end
    rawset(tt, "__gifTW", id)
    if on then tt:AddLine(s, 0.4, 1, 0.4, true) else tt:AddLine(s, 0.6, 0.6, 0.6, true) end
    tt:Show()
end
TW.Tip = tip
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, d) if d and d.id then pcall(tip, tt, d.id) end end)
end
for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt and tt.HookScript then
        tt:HookScript("OnTooltipCleared", function(self) rawset(self, "__gifTW", nil) end)
        if not (TooltipDataProcessor and Enum and Enum.TooltipDataType) then
            tt:HookScript("OnTooltipSetItem", function(self)
                local _, lk = self:GetItem()
                local id = type(lk) == "string" and tonumber(lk:match("item:(%d+)") or "")
                if id then pcall(tip, self, id) end
            end)
        end
    end
end

-- ---------- 事件 / 启动 ----------
-- 建小窗（战斗中不建：排到脱战）+ 刷新
function TW.Init()
    if not ns.db then return end
    if not TW.f then
        if combat() then TW.pend = true; return end
        TW.Build()
    end
    TW.Refresh()
end
local ev = CreateFrame("Frame")
TW.ev = ev   -- 测试用
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_COOLDOWN", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, slot)
    local ok, err = pcall(function()
        if e == "PLAYER_EQUIPMENT_CHANGED" then
            if not TW.f then return TW.Init() end
            if slot == nil or slot == 13 or slot == 14 then TW.Refresh(true) end
        elseif e == "BAG_UPDATE_COOLDOWN" then TW.Cooldown()
        elseif e == "PLAYER_REGEN_DISABLED" then TW.CloseMenu()
        elseif e == "PLAYER_REGEN_ENABLED" then
            if TW.pend then TW.pend = nil; TW.Init(); TW.Place() end
        else TW.Init() end
    end)
    if not ok then TW.lastErr = err end
end)

-- ---------- 设置 → 通用「界面」组末尾追加「饰品小窗口」三行（可搜「饰品 / 黎明 / 胡萝卜」）· 窗口与提醒 ----------
--   ⛔ 不另登记新组（ns.RegisterSettings）：设置的组表 / 索引表多一组，离线会整表扩容，_GearPlan 等后加载的子插件加载量凭空 +1.7 KB；
--      照 _Dura 往现成的组里追加（ns.SettingsGroup + g.items）。不放「上马自动换胡萝卜」组：那一组的顺序 _Mount 加载时会重排、各测试逐项核对
local KEYS = "饰品 饰品窗 小窗 换饰品 黎明之印 黎明符文 委任徽章 胡萝卜 trinket window swap"
do
    local g = ns.SettingsGroup and ns.SettingsGroup("ui")
    local have = false
    for _, it in ipairs(g and g.items or {}) do if it.id == "trinketwin.on" then have = true end end
    if g and g.items and not have then
        local list = {
            { type = "head", id = "trinketwin.head", text = function() return L("饰品小窗口", "Trinket window") end },
            { type = "check", id = "trinketwin.on", keys = KEYS,
              text = function() return L("屏幕上显示饰品小窗口（左键使用 · 右键换饰品 · 换的时候有动画）", "Show the trinket window (left: use · right: swap · animates on swap)") end,
              get = function() return TW.On() end, set = function(v) TW.SetOn(v) end },
            { type = "check", id = "trinketwin.lock", indent = 18, keys = KEYS,
              text = function() return L("锁定位置（不能拖动）", "Lock position") end,
              get = function() return TW.Locked() end, set = function(v) TW.SetLock(v) end },
        }
        for _, it in ipairs(list) do it.group = g; g.items[#g.items + 1] = it end
    end
end
if ns.RegisterWindow then
    ns.RegisterWindow({ key = "trinketWin", order = 55.9, title = function() return L("饰品小窗口", "Trinket window") end,
        avail = function() return ns.TrinketWin ~= nil end,
        state = function() return TW.On() and L("开着（两格都空时不出来）", "On (hidden while both slots are empty)") or L("已关闭", "Closed") end,
        actions = function()
            local on = TW.On()
            return { { text = on and L("关闭", "Hide") or L("打开", "Show"), fn = function() TW.SetOn(not on) end },
                { text = L("重置位置", "Reset position"), fn = TW.ResetPos } }
        end })
end
-- ⛔ 不登记 /gi 子命令：ns.ExtraSlash 再多两个键离线会整表扩容（_BuffCheck 加载量凭空 +4.9 KB）；开关走设置 / 窗口与提醒 / 标题条右键

-- 已经登录了（组队信标登录时拉起 / 手动 LoadAddOn）：当场建好；网易DD 包并进主文件夹（主插件加载期间 ns.db 还没有）→ 等 PLAYER_LOGIN
if ns.db and IsLoggedIn and IsLoggedIn() then local ok, err = pcall(TW.Init); if not ok then TW.lastErr = err end end
