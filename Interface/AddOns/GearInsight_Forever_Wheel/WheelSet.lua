-- 12-14 快速吃药转盘 · 设置 / 快捷键 / 管理物品 / 探针（HOLD，和 Wheel.lua 一起解除）
--   设置 → 通用「界面」组：总开关在组队信标 WheelHook.lua 里登记（没加载也能打开）；这里在它后面追加子项（开关关着时藏起来）：
--     使用方式（常驻显示〔12-14 起默认〕/ 按住松开 / 点击）· 常驻：排列 / 透明度 / 锁定 / 重置位置 / 显示 · 弹出位置（鼠标 / 屏幕中央）· 转盘大小 · 快捷键（录键，只绑一个键）· 显示哪些类别 · 管理物品（置顶 / 隐藏）
--   ⛔ 键位只许用户逐个设置（feedback-keybind-one-at-a-time）：插件不自动占用任何键；录键时这个键原来有用途 → 先提示，再按一次同一个键才顶替
--   ⛔ 不另登记新组（ns.RegisterSettings 会让设置组表整表扩容）；照 _TrinketWin 往现成的「ui」组里追加
local _, ns = ...; ns = _G.GearInsightForever or ns
local W = ns.Wheel
if type(W) ~= "table" then return end
local L = W.L
local function call(fn, ...) if fn then local r = { pcall(fn, ...) }; if r[1] then return select(2, unpack(r)) end end end
local function say(s) if ns.Print then ns.Print(s) end end

-- 游戏「按键设置」里 Bindings.xml 那一条的名字（只是新全局，不碰暴雪表）
_G.BINDING_HEADER_GIFVWHEEL = L("GearInsight 吃药转盘", "GearInsight consumable wheel")
_G["BINDING_NAME_CLICK GIFvWheelKey:LeftButton"] = L("吃药转盘（常驻 = 显示 / 隐藏；弹出式 = 按住弹出）", "Consumable wheel (docked: show / hide; pop-up: hold)")

-- ---------- 快捷键：只绑一个键（SetBindingClick 到 GIFvWheelKey）----------
function W.BindKeys()
    local out = {}
    if GetBindingKey then
        local k1, k2 = call(GetBindingKey, W.BIND_CMD)
        if k1 then out[#out + 1] = k1 end
        if k2 then out[#out + 1] = k2 end
    end
    return out
end
-- → true / nil, 原因（combat / api / taken, 原来的功能）
function W.Bind(key, force)
    if W.Combat() then return nil, "combat" end
    if not (SetBindingClick and SetBinding) then return nil, "api" end
    if key then
        W.Frames()
        local act = GetBindingAction and call(GetBindingAction, key)
        if act and act ~= "" and act ~= W.BIND_CMD and not force then return nil, "taken", act end
    end
    for _, k in ipairs(W.BindKeys()) do call(SetBinding, k) end
    if key then call(SetBindingClick, key, W.KEY, "LeftButton") end
    if SaveBindings then call(SaveBindings, (GetCurrentBindingSet and call(GetCurrentBindingSet)) or 2) end
    return true
end
local capture, pendingKey
local function withMods(k)
    local m = ""
    if IsAltKeyDown and IsAltKeyDown() then m = m .. "ALT-" end
    if IsControlKeyDown and IsControlKeyDown() then m = m .. "CTRL-" end
    if IsShiftKeyDown and IsShiftKeyDown() then m = m .. "SHIFT-" end
    return m .. k
end
local function finish(key)
    if capture then capture:Hide() end
    if key == nil then pendingKey = nil; return end
    local ok, why, act = W.Bind(key or nil, key ~= false and pendingKey == key)
    if ok then
        pendingKey = nil
        say(key and string.format(W.Mode() == "dock" and L("吃药转盘快捷键：%s（显示 / 隐藏常驻转盘）", "Consumable wheel key: %s (show / hide the docked wheel)")
            or L("吃药转盘快捷键：%s（按住弹出转盘，移向一格松开使用）", "Consumable wheel key: %s (hold, point, release)"), key)
            or L("吃药转盘快捷键已清除", "Consumable wheel key cleared"))
    elseif why == "taken" then
        pendingKey = key
        say(string.format(L("%s 现在是「%s」。要顶替就再设一次、按同一个键", "%s is bound to %s. Set it again with the same key to replace"), key, _G["BINDING_NAME_" .. tostring(act)] or tostring(act)))
    elseif why == "combat" then
        say(L("战斗中不能改键位，脱战后再设", "Can't change keys in combat"))
    end
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
end
W._finishBind = finish   -- 测试用
function W.BeginBind()
    if W.Combat() then say(L("战斗中不能改键位，脱战后再设", "Can't change keys in combat")); return end
    if not capture then
        local c = CreateFrame("Frame", nil, UIParent)
        c:SetAllPoints()
        c:EnableKeyboard(true)
        c:EnableMouse(true)
        pcall(c.SetPropagateKeyboardInput, c, false)
        c:SetFrameStrata("DIALOG")
        local dim = c:CreateTexture(nil, "BACKGROUND")
        dim:SetAllPoints()
        dim:SetColorTexture(0, 0, 0, 0.7)
        c.t = c:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        c.t:SetPoint("CENTER", 0, 20)
        c.t:SetText(L("给「吃药转盘」按一个键…", "Press a key for the consumable wheel..."))
        c.t2 = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        c.t2:SetPoint("TOP", c.t, "BOTTOM", 0, -12)
        c.t2:SetText(L("支持 Shift / Ctrl / Alt 组合、鼠标侧键\nEsc 取消 · Backspace 清除", "Shift / Ctrl / Alt and mouse buttons work\nEsc cancels - Backspace clears"))
        c:SetScript("OnKeyDown", function(_, key)
            if key == "ESCAPE" then finish(nil)
            elseif key == "BACKSPACE" or key == "DELETE" then finish(false)
            elseif key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then
            else finish(withMods(key)) end
        end)
        c:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" or button == "RightButton" then return end
            local MOUSE_KEY = { MIDDLEBUTTON = "BUTTON3", BUTTON4 = "BUTTON4", BUTTON5 = "BUTTON5" }
            local kb = string.upper(button or "")
            finish(withMods(MOUSE_KEY[kb] or kb))
        end)
        capture = c
    end
    capture:Show()
end

-- ---------- 选项写入（战斗外立刻重建；战斗中记下，脱战重建）----------
local function set(k, v)
    W.Opt()[k] = v
    if W.Combat() then W.dirty = true; W.Hint(); say(L("吃药转盘：脱战后生效", "Consumable wheel: active after combat"))
    else W.Rebuild() end
    if (k == "mode" or k == "layout") and ns.RefreshSettings then pcall(ns.RefreshSettings) end   -- 常驻 / 弹出式的子项要跟着显隐
end
W.Set = set
function W.CatOn(k) local c = W.Opt().cats; return not (c and c[k] == false) end
function W.SetCat(k, v)
    local o = W.Opt()
    o.cats = o.cats or {}
    if v then o.cats[k] = nil else o.cats[k] = false end   -- ⛔ 别写成 (not v) and false or nil（恒为 nil）
    if not next(o.cats) then o.cats = nil end
    set("cats", o.cats)
end
function W.IsPinned(id) for i, x in ipairs(W.Opt().pin or {}) do if x == id then return i end end end
function W.TogglePin(id)
    local o = W.Opt()
    o.pin = o.pin or {}
    local i = W.IsPinned(id)
    if i then table.remove(o.pin, i) else o.pin[#o.pin + 1] = id end
    if #o.pin == 0 then o.pin = nil end
    set("pin", o.pin)
end
function W.ToggleHide(id)
    local o = W.Opt()
    o.hide = o.hide or {}
    o.hide[id] = (not o.hide[id]) or nil
    if not next(o.hide) then o.hide = nil end
    set("hide", o.hide)
end
function W.UnhideAll() set("hide", nil) end
function W.HiddenCount() local n = 0; for _ in pairs(W.Opt().hide or {}) do n = n + 1 end; return n end

-- ---------- 管理物品（置顶 / 隐藏）：非安全小窗，列背包里所有认得的消耗品 + 已隐藏的 ----------
local PER = 12
function W.ManageRows()
    local _, all = W.Scan()
    local rows, seen = {}, {}
    for _, c in ipairs(all) do rows[#rows + 1] = c; seen[c.id] = true end
    for id in pairs(W.Opt().hide or {}) do
        if not seen[id] then
            local cat = W.Classify(id)
            rows[#rows + 1] = { id = id, cat = cat or "other", hidden = true, count = W.Count(id), ord = W.ORD[cat or "other"] or 99 }
        end
    end
    return rows
end
local manageSrc = [=[
local W,ns,L,PER=...
return function()
 local f=W.mf
 if not f then
  f=CreateFrame("Frame","GIFvWheelManage",UIParent)
  f:SetSize(442,78+PER*26);f:SetPoint("CENTER");f:SetFrameStrata("DIALOG");f:EnableMouse(true);f:SetMovable(true)
  f:RegisterForDrag("LeftButton");f:SetScript("OnDragStart",f.StartMoving);f:SetScript("OnDragStop",f.StopMovingOrSizing)
  local bdr=f:CreateTexture(nil,"BACKGROUND",nil,-3);bdr:SetAllPoints();bdr:SetColorTexture(0.85,0.68,0.25,0.50)
  local bg=f:CreateTexture(nil,"BACKGROUND",nil,-2);bg:SetPoint("TOPLEFT",1,-1);bg:SetPoint("BOTTOMRIGHT",-1,1);bg:SetColorTexture(0.04,0.04,0.07,0.95)
  local hdr=f:CreateTexture(nil,"BACKGROUND",nil,-1);hdr:SetPoint("TOPLEFT",1,-1);hdr:SetPoint("TOPRIGHT",-1,-1);hdr:SetHeight(28);hdr:SetColorTexture(0.10,0.09,0.15,0.94)
  local acc=f:CreateTexture(nil,"ARTWORK");acc:SetPoint("TOPLEFT",1,-1);acc:SetSize(3,28);acc:SetColorTexture(0.85,0.68,0.25,0.95)
  local hln=f:CreateTexture(nil,"ARTWORK");hln:SetPoint("TOPLEFT",6,-29);hln:SetPoint("TOPRIGHT",-6,-29);hln:SetHeight(1);hln:SetColorTexture(0.85,0.68,0.25,0.40)
  f.title=f:CreateFontString(nil,"OVERLAY","GameFontNormal");f.title:SetPoint("TOPLEFT",12,-8)
  f.title:SetText("|cfff5e2b0"..L("吃药转盘 · 管理物品（置顶的排最前；隐藏的不上转盘）","Consumable wheel - pin / hide items").."|r")
  local mkBtn=function(p,txt,w,h,fn)
   if ns.Button then return ns.Button(p,txt,w,h,fn) end
   local b=CreateFrame("Button",nil,p,"UIPanelButtonTemplate");b:SetSize(w,h);b:SetText(txt)
   if fn then b:SetScript("OnClick",fn) end;return b
  end
  local x=mkBtn(f,"|cffff7777X|r",22,20,function() f:Hide() end);x:SetPoint("TOPRIGHT",-5,-4)
  f.rows={}
  for i=1,PER do
   local r=CreateFrame("Frame",nil,f);r:SetSize(422,24);r:SetPoint("TOPLEFT",10,-35-(i-1)*26)
   local rb=r:CreateTexture(nil,"BACKGROUND");rb:SetAllPoints();rb:SetColorTexture(0.09,0.09,0.14,i%2==1 and 0.50 or 0.28)
   local ib=r:CreateTexture(nil,"BORDER");ib:SetSize(20,20);ib:SetPoint("LEFT",3,0);ib:SetColorTexture(0.85,0.68,0.25,0.40)
   r.icon=r:CreateTexture(nil,"ARTWORK");r.icon:SetSize(18,18);r.icon:SetPoint("LEFT",4,0);r.icon:SetTexCoord(0.075,0.925,0.075,0.925)
   r.name=r:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");r.name:SetPoint("LEFT",28,0);r.name:SetWidth(196);r.name:SetJustifyH("LEFT")
   if r.name.SetWordWrap then r.name:SetWordWrap(false) end
   r.cat=r:CreateFontString(nil,"OVERLAY","GameFontDisableSmall");r.cat:SetPoint("LEFT",226,0);r.cat:SetWidth(74);r.cat:SetJustifyH("LEFT")
   if r.cat.SetWordWrap then r.cat:SetWordWrap(false) end
   r.pin=mkBtn(r,"",56,20,function(self) if self.id then W.TogglePin(self.id);W.PaintManage() end end);r.pin:SetPoint("RIGHT",-62,0)
   r.hide=mkBtn(r,"",56,20,function(self) if self.id then W.ToggleHide(self.id);W.PaintManage() end end);r.hide:SetPoint("RIGHT",-2,0)
   f.rows[i]=r
  end
  local fln=f:CreateTexture(nil,"ARTWORK");fln:SetPoint("BOTTOMLEFT",8,36);fln:SetPoint("BOTTOMRIGHT",-8,36);fln:SetHeight(1);fln:SetColorTexture(0.85,0.68,0.25,0.28)
  f.prev=mkBtn(f,L("上一页","Prev"),72,20,function() f.page=math.max(1,(f.page or 1)-1);W.PaintManage() end);f.prev:SetPoint("BOTTOMLEFT",10,10)
  f.next=mkBtn(f,L("下一页","Next"),72,20,function() f.page=(f.page or 1)+1;W.PaintManage() end);f.next:SetPoint("LEFT",f.prev,"RIGHT",6,0)
  f.foot=f:CreateFontString(nil,"OVERLAY","GameFontDisableSmall");f.foot:SetPoint("BOTTOMRIGHT",-12,14)
  W.mf=f
 end
 f.page=1;f:Show();W.PaintManage()
end
]=]
local mkManage
function W.OpenManage()
    if not mkManage then
        local fn = manageSrc and (loadstring or load)(manageSrc, "=WheelManage")
        manageSrc = nil
        if fn then mkManage = fn(W, ns, L, PER) end
    end
    if mkManage then mkManage() end
end
function W.PaintManage()
    local f = W.mf
    if not (f and f:IsShown()) then return end
    local rows = W.ManageRows()
    local pages = math.max(1, math.ceil(#rows / PER))
    f.page = math.min(f.page or 1, pages)
    for i, r in ipairs(f.rows) do
        local c = rows[(f.page - 1) * PER + i]
        if c then
            r.icon:SetTexture(c.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local nm = c.name or ("#" .. c.id)
            r.name:SetText(nm .. ((c.count or 0) > 0 and ("  x" .. c.count) or ""))
            r.cat:SetText(W.CatName(c.cat) .. (c.off and L("（类别已关）", " (category off)") or "")
                .. (c.nobuff and not W.IsPinned(c.id) and L("（不带 BUFF，没放；点置顶就放）", " (no buff, not shown; pin to show)") or ""))   -- 12-15 只放带 BUFF 的
            r.pin.id, r.hide.id = c.id, c.id
            r.pin:SetText(W.IsPinned(c.id) and L("取消置顶", "Unpin") or L("置顶", "Pin"))
            r.hide:SetText(c.hidden and L("显示", "Show") or L("隐藏", "Hide"))
            r:Show()
        else
            r:Hide()
        end
    end
    f.prev:SetEnabled(f.page > 1)
    f.next:SetEnabled(f.page < pages)
    f.foot:SetText(#rows == 0 and L("包里没有认得的消耗品", "No known consumables in bags") or string.format("%d / %d", f.page, pages))
end

-- ---------- 探针：受限环境里能不能读鼠标位置（GetMousePosition）、键位 / 按键执行方式 ----------
function W.Probe()
    if W.Combat() then say(L("战斗中不能跑探针，脱战后再试", "Not in combat")); return end
    W.Frames()
    local ring = W.ring
    ring:SetAttribute("gi-probe-ok", nil)
    local ok, err = pcall(SecureHandlerExecute or function() error("no SecureHandlerExecute") end, ring, W.SNIP_PROBE)
    local mx, my = ring:GetAttribute("gi-probe-mx"), ring:GetAttribute("gi-probe-my")
    local cvar = GetCVar and call(GetCVar, "ActionButtonUseKeyDown")
    local keys = W.BindKeys()
    local good = ok and ring:GetAttribute("gi-probe-ok") == 1 and tonumber(mx) and tonumber(mx) >= 0
    W.probe = { ok = ok, err = err, mx = mx, my = my, cvar = cvar, wrapped = W.wrapped, keys = keys, good = good }
    say(string.format(L("吃药转盘探针：受限环境读鼠标位置 %s（%s, %s）· WrapScript %s · ActionButtonUseKeyDown=%s · 快捷键 %s",
        "Wheel probe: secure mouse position %s (%s, %s) · WrapScript %s · ActionButtonUseKeyDown=%s · key %s"),
        good and L("可以", "OK") or L("不行", "FAILED"), tostring(mx), tostring(my), W.wrapped and "OK" or L("失败", "FAILED"),
        tostring(cvar), #keys > 0 and table.concat(keys, " / ") or L("未设置", "not set")))
    if not good then say(L("读不到鼠标位置：松键时转盘会留着，改为点击扇区使用（再按一次键关闭）", "No secure mouse position: the wheel stays open, click an item to use it")) end
    if not ok then say("err: " .. tostring(err)) end
end

-- 斜杠命令（只在开着时有）：/giwheel 战斗外弹出看看 · /giwheel probe 探针 · /giwheel items 管理物品 · /giwheel key 设快捷键
_G.SLASH_GIFVWHEEL1 = "/giwheel"
SlashCmdList.GIFVWHEEL = function(msg)
    msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "probe" then W.Probe()
    elseif msg == "items" then W.OpenManage()
    elseif msg == "key" then W.BeginBind()
    elseif msg == "diag" then
        local d, keys = W.diag or {}, W.BindKeys()
        local sm = W.sum or {}
        say(string.format("wheel: on=%s mode=%s fold=%s n=%d dirty=%s key=%s last=%s used=%s err=%s shown=%s dot=%s spec=%s buff=%s/%s miss=%s", tostring(W.On()), W.Mode(), tostring(W.Fold()), W.list and #W.list or -1, tostring(W.dirty),
            table.concat(keys, "/"), tostring(d.id), tostring(d.used), tostring(W.lastErr), tostring(W.ring and W.ring:IsShown()), tostring(W.dot and W.dot:IsShown()),
            tostring(W.mustKey), tostring(sm.ok), tostring(sm.n), tostring(sm.miss)))
    elseif not W.On() then   -- 12-15 总开关关着（DD 包里命令一直在）：不拉出转盘，告诉去哪打开
        say(L("快速吃药转盘没开：设置 → 通用 → 勾选「启用快速吃药转盘」", "Consumable wheel is off: Settings > General > enable Consumable wheel"))
    elseif W.Mode() == "dock" then
        W.SetDockShown(W.Opt().dockHide and true or false)   -- 常驻模式：/giwheel = 显示 / 隐藏
    else
        if W.Combat() or W.off then return end
        W.Rebuild()
        local r = W.ring
        if r then
            if r:IsShown() then r:Hide() else r:ClearAllPoints(); r:SetPoint("CENTER", UIParent, "CENTER", 0, 0); r:Show(); r:SetAttribute("gi-sticky", 1) end
        end
    end
end

-- ---------- 设置 → 通用「界面」组：总开关（WheelHook.lua 登记）后面追加子项 ----------
local KEYS = "吃药 转盘 喝药 药水 消耗品 治疗石 合剂 药剂 食物 绷带 卷轴 快捷键 wheel potion consumable ring"
local function on() return W.On() end
local function dock() return W.On() and W.Mode() == "dock" end
local function pop() return W.On() and W.Mode() ~= "dock" end
local DEF = { pos = "mouse", size = "m", alpha = 1 }
local function cur(k)
    if k == "mode" then return W.Mode() elseif k == "layout" then return W.Layout() end
    local v = W.Opt()[k]
    if v == nil then return DEF[k] end
    return v
end
local function radio(id, label, k, v, w, avail)
    return { type = "check", radio = true, inline = true, id = id, indent = 18, minW = w, gap = 8, keys = KEYS, avail = avail or on,
        text = function() return label() end, get = function() return cur(k) == v end,
        set = function() set(k, v) end }
end
function W.SettingItems()
    local list = {
        { type = "label", id = "wheel.modeLabel", indent = 18, w = 80, avail = on, text = function() return L("使用方式：", "Use by:") end },
        radio("wheel.mode.dock", function() return L("常驻显示（屏幕上一直在，点哪格用哪格）", "Always on screen, click to use") end, "mode", "dock"),
        radio("wheel.mode.hold", function() return L("按住键 → 移向一格 → 松开使用", "Hold, point, release") end, "mode", "hold"),
        radio("wheel.mode.click", function() return L("按一下弹出 → 点击使用", "Press to open, click to use") end, "mode", "click"),
        { type = "check", id = "wheel.dockShow", indent = 18, keys = KEYS .. " 常驻 显示 隐藏", avail = dock,
          text = function() return L("屏幕上显示常驻转盘（取消 = 先藏起来；快捷键也能切显示 / 隐藏）", "Show the docked wheel (the key also toggles it)") end,
          get = function() return not W.Opt().dockHide end, set = function(v) W.SetDockShown(v) end },
        { type = "check", id = "wheel.fold", indent = 18, keys = KEYS .. " 小点 收起 展开 折叠 fold dot", avail = dock,
          text = function() return L("平时收成小点，鼠标移上去才展开（取消 = 一直展开）", "Collapse to a small dot, expand on mouse-over (off = always expanded)") end,
          get = function() return W.Opt().fold ~= false end,
          set = function(v) if v then set("fold", nil) else set("fold", false) end end },
        { type = "check", id = "wheel.buffShow", indent = 18, keys = KEYS .. " BUFF 增益 已吃 磕 剩余时间 buff", avail = on,
          text = function() return L("显示是否已吃 BUFF（绿框 + 剩余时间，快到期变黄）", "Show active buffs (green border + time left, yellow when expiring)") end,
          get = function() return W.Opt().buffShow ~= false end,
          set = function(v) if v then W.Opt().buffShow = nil else W.Opt().buffShow = false end; if W.Buffs then W.Buffs() end end },
        { type = "check", id = "wheel.buffMiss", indent = 36, keys = KEYS .. " 必备 缺 红角标 团本物资 missing", avail = function() return on() and W.Opt().buffShow ~= false end,
          text = function() return L("本专精团本必备没吃时红角标「缺」", "Red \"missing\" badge on raid must-haves you haven't used") end,
          get = function() return W.Opt().buffMiss ~= false end,
          set = function(v) if v then W.Opt().buffMiss = nil else W.Opt().buffMiss = false end; if W.Buffs then W.Buffs() end end },
        -- 12-15 用户「包里有，但是没吃」：所有能看 BUFF 的格子（不只是团本必备）包里有、身上没有 → 橙色角标「没吃」 + 汇总「没吃 N」
        { type = "check", id = "wheel.buffBag", indent = 36, keys = KEYS .. " 没吃 包里有 橙角标 药剂 食物 卷轴 not used", avail = function() return on() and W.Opt().buffShow ~= false end,
          text = function() return L("包里有但没吃的格子标橙色「没吃」（战斗中读不到的不标）", "Orange \"off\" badge on bag consumables whose buff isn't active (skipped when unreadable in combat)") end,
          get = function() return W.Opt().buffBag ~= false end,
          set = function(v) if v then W.Opt().buffBag = nil else W.Opt().buffBag = false end; if W.Buffs then W.Buffs() end end },
        { type = "label", id = "wheel.layoutLabel", indent = 18, w = 80, avail = dock, text = function() return L("排列：", "Layout:") end },
        radio("wheel.layout.ring", function() return L("一圈", "Ring") end, "layout", "ring", 40, dock),
        radio("wheel.layout.row", function() return L("横排", "Row") end, "layout", "row", 40, dock),
        radio("wheel.layout.col", function() return L("竖排", "Column") end, "layout", "col", 40, dock),
        { type = "label", id = "wheel.alphaLabel", indent = 18, w = 80, avail = dock, text = function() return L("透明度：", "Opacity:") end },
        radio("wheel.alpha.100", function() return "100%" end, "alpha", 1, 40, dock),
        radio("wheel.alpha.75", function() return "75%" end, "alpha", 0.75, 40, dock),
        radio("wheel.alpha.50", function() return "50%" end, "alpha", 0.5, 40, dock),
        { type = "check", id = "wheel.dockLock", indent = 18, keys = KEYS .. " 锁定 位置 lock", avail = dock,
          text = function() return L("锁定位置（不能拖动）", "Lock position") end,
          get = function() return W.Opt().dockLock == true end, set = function(v) W.Opt().dockLock = v and true or nil end },
        { type = "button", id = "wheel.resetPos", inline = true, w = 110, avail = dock, text = function() return L("重置位置", "Reset position") end,
          click = function() if W.Combat() then say(L("战斗中不能挪，脱战后再点", "Not in combat")) else W.ResetPos() end end },
        { type = "label", id = "wheel.posLabel", indent = 18, w = 80, avail = pop, text = function() return L("弹出位置：", "Pops up at:") end },
        radio("wheel.pos.mouse", function() return L("鼠标位置", "Mouse") end, "pos", "mouse", nil, pop),
        radio("wheel.pos.center", function() return L("屏幕中央", "Screen center") end, "pos", "center", nil, pop),
        { type = "label", id = "wheel.sizeLabel", indent = 18, w = 80, avail = on, text = function() return L("转盘大小：", "Size:") end },
        radio("wheel.size.s", function() return L("小", "Small") end, "size", "s", 30),
        radio("wheel.size.m", function() return L("中", "Medium") end, "size", "m", 30),
        radio("wheel.size.l", function() return L("大", "Large") end, "size", "l", 30),
        { type = "button", id = "wheel.bind", indent = 18, w = 300, dyn = true, keys = KEYS, avail = on,
          text = function() local k = W.BindKeys(); local now = #k > 0 and table.concat(k, " / ") or L("未设置", "none")
              return W.Mode() == "dock" and string.format(L("设置快捷键：显示 / 隐藏（当前：%s）", "Set key: show / hide (now: %s)"), now)
                  or string.format(L("设置快捷键（当前：%s）", "Set key (now: %s)"), now) end,
          click = function() W.BeginBind() end },
        { type = "button", id = "wheel.unbind", inline = true, w = 110, avail = on, text = function() return L("清除快捷键", "Clear key") end,
          click = function() finish(false) end },
        -- 12-15 用户「不带BUFF的，都不要放这里了」：默认只放带持续 BUFF 的；要战斗中快速喝药的勾这个（普通食物 / 水勾上也不放）
        { type = "check", id = "wheel.instant", indent = 18, keys = KEYS .. " 药水 治疗石 绷带 即用品 不带BUFF 法力药水 治疗药水 potion healthstone bandage",
          avail = on,
          text = function() return L("转盘也放药水 / 治疗石 / 绷带等即用品（不带 BUFF）", "Also show potions / healthstones / bandages (no buff)") end,
          get = function() return W.InstantOn() end,
          set = function(v) set("instant", v and true or nil); if ns.RefreshSettings then pcall(ns.RefreshSettings) end end },
        -- 12-16 GI-476：法师自己做的水 / 面包等普通食物默认不放，勾这个才放（置顶的物品不管勾没勾都放）
        { type = "check", id = "wheel.food", indent = 18, keys = KEYS .. " 食物 饮料 水 面包 法师 造水 魔法水 魔法面包 不带BUFF food drink water bread conjured mage",
          avail = on,
          text = function() return L("转盘也放普通食物 / 水（法师造的水和面包等，不带 BUFF）", "Also show plain food / drink (conjured water and bread etc., no buff)") end,
          get = function() return W.FoodOn() end,
          set = function(v) set("food", v and true or nil); if ns.RefreshSettings then pcall(ns.RefreshSettings) end end },
        { type = "label", id = "wheel.catLabel", indent = 18, w = 300, avail = on, text = function() return L("转盘上显示哪些：", "Show on the wheel:") end },
    }
    for i, c in ipairs(W.CATS) do
        list[#list + 1] = { type = "check", id = "wheel.cat." .. c.k, inline = (i % 4) ~= 1, indent = 18, minW = 90, gap = 10, keys = KEYS, avail = on,
            text = function() return L(c.cn, c.en) end, get = function() return W.CatOn(c.k) end, set = function(v) W.SetCat(c.k, v) end }
    end
    list[#list + 1] = { type = "button", id = "wheel.items", indent = 18, w = 200, keys = KEYS .. " 置顶 隐藏 pin hide", avail = on,
        text = function() return L("管理物品（置顶 / 隐藏）", "Pin / hide items") end, click = function() W.OpenManage() end }
    list[#list + 1] = { type = "button", id = "wheel.unhide", inline = true, w = 170, dyn = true, avail = on,
        text = function() return string.format(L("恢复隐藏的物品（%d）", "Unhide all (%d)"), W.HiddenCount()) end, click = function() W.UnhideAll() end }
    list[#list + 1] = { type = "note", id = "wheel.note", indent = 18, avail = on,
        text = function() return W.Mode() == "dock"
            and L("格子 = 背包里的消耗品，每类同种只放效果最好的一种；左键使用（战斗中可点）· 右键置顶 · Shift + 右键隐藏 · 拖把手 / 小点或 Shift + 拖挪位置（按角色记）；战斗中进包的新物品脱战后才上。绿框 = 已吃上 BUFF（黄 = 不到 5 分钟），红「缺」= 本专精团本必备还没吃，橙「没吃」= 包里有、身上没这个 BUFF（战斗中读不到的不显示）",
                "Slots = consumables in your bags, best of each kind. Click to use (works in combat) · right-click to pin · Shift-right-click to hide · drag the handle / dot or Shift-drag to move (per character). New items appear after combat. Green border = buff active (yellow < 5 min), red badge = raid must-have not active, orange \"off\" = in bags but buff not active (unreadable in combat = blank)")
            or L("扇区 = 背包里的消耗品，每类同种只放效果最好的一种（内圈 10 格，多的进外圈）；中间松开 = 取消；战斗中进包的新物品脱战后才上转盘。/giwheel probe 测客户端支持情况",
            "Slots = consumables in your bags, best of each kind (10 inner, rest outer). Release in the middle to cancel. New items appear after combat. /giwheel probe") end }
    return list
end
do
    local g = ns.SettingsGroup and ns.SettingsGroup("ui")
    if g and g.items then
        local at, have
        for i, it in ipairs(g.items) do
            if it.id == "wheel.on" then at = i end
            if it.id == "wheel.modeLabel" then have = true end
        end
        if not have then
            local list = W.SettingItems()
            for j, it in ipairs(list) do ns.AddSettingItem("ui", it, at and at + j) end   -- 12-14 同时进 ITEMS 索引
        end
    end
end
