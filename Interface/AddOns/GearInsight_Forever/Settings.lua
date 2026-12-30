-- 设置描述表 + 渲染器（11-12 界面重构第 2 期「菜单合并 + 设置就近」）
--   用户「目的是用户可以更快找到自己要用的功能和配置，功能和配置关联到一起」：
--   原来 80 来个开关手写在设置页一张长页上（PageData.lua），和它们控制的功能分开。现在每个功能登记一份描述（ns.RegisterSettings），
--   同一份描述渲染到三处：功能页右上角「本页设置」、公会 / 组队抽屉的齿轮、设置页「全部设置」索引（带搜索，点「前往」跳到功能页）。
--   ⛔ 存档键一个都不许变：get / set 都是从原 PageData.lua 原样搬过来的（读写逻辑不变），这里只换了「画在哪」。
--   ⛔ 描述放内核、不随子插件：索引和搜索不需要加载任何子插件；要模块配合的项（组队）模块没加载时这一组写明「点了才加载」。
--   item.type：check（勾选，radio = 单选组）· label（单选组 / 输入的标签）· button · edit（自动私信）· note（灰色小字）· head（组内小标题）· custom
--   inline = 和上一项同一行；x = 行内绝对横坐标；step = 画完往右挪多少（数字或函数）
local _, ns = ...
local L = function(cn, en) return ns.L(cn, en) end

local GROUPS, BYKEY, ITEMS = {}, {}, {}
ns._SettingsGroups = GROUPS   -- 测试 / 清单脚本用
ns._SettingsItems = ITEMS

local function txt(v)
    if type(v) == "function" then
        local ok, s = pcall(v)
        return ok and tostring(s or "") or ""
    end
    return tostring(v or "")
end
ns.SettingText = txt

function ns.RegisterSettings(g)
    if not (g and g.key) or BYKEY[g.key] then return end
    BYKEY[g.key] = g
    for i, it in ipairs(g.items or {}) do
        it.group = g
        it.id = it.id or (g.key .. "." .. i)
        ITEMS[it.id] = it
    end
    GROUPS[#GROUPS + 1] = g
    table.sort(GROUPS, function(a, b) return (a.order or 99) < (b.order or 99) end)
end
function ns.SettingsGroup(key) return BYKEY[key] end
-- 12-14 子插件 / 桩往已登记的组里追加一项（at = 插到第几个，缺省末尾）：同时登记 ITEMS（「前往」跳转 / ns.SettingItem / 功能中心「设置 ›」都按 ITEMS 找）；同 id 已有 = 不重复加，返回 nil
function ns.AddSettingItem(k, it, at)
    local g = BYKEY[k]
    if not (g and it) or (it.id and ITEMS[it.id]) then return end
    it.group = g
    it.id = it.id or (k .. "." .. (#g.items + 1))
    ITEMS[it.id] = it
    table.insert(g.items, at or #g.items + 1, it)
    return it
end

local function avail(t)
    if not t.avail then return true end
    local ok, v = pcall(t.avail)
    return ok and v and true or false
end

-- 11-16 GI-286 版本更新弹窗里的「新功能开关」：按 id 取一个当前可用的勾选项（组 + 项 avail 都过、有 get / set）；
--   没登记（子插件没加载 / HOLD 没进包）、不可用（职业专属等）→ nil，弹窗就不画这一项
function ns.SettingItem(id)
    local it = id and ITEMS[id]
    if not it or it.type ~= "check" or type(it.get) ~= "function" or type(it.set) ~= "function" then return nil end
    if it.group and not avail(it.group) then return nil end
    if not avail(it) then return nil end
    return it
end

-- 全部设置项（扁平），给搜索 / 清单脚本 / 测试用：{ id, group, type, text, where }
function ns.SettingsList(all)
    local out = {}
    for _, g in ipairs(GROUPS) do
        if all or avail(g) then
            for _, it in ipairs(g.items) do
                if (all or avail(it)) and it.type ~= "note" then
                    out[#out + 1] = { id = it.id, group = g.key, type = it.type, text = txt(it.text), where = g.page or g.data or g.drawer, jumpOnly = g.jumpOnly and true or false, tag = it.tag, keys = it.keys }
                end
            end
        end
    end
    return out
end

-- 搜索：只把 ASCII 大写转小写（⛔ 中文字节别过 lower()，见 Core.lua 斜杠命令的注释）
local function norm(s) return (tostring(s or ""):gsub("[A-Z]", function(c) return c:lower() end)) end
local function hit(s, q) return q == "" or norm(s):find(q, 1, true) ~= nil end
function ns.SettingsSearch(q)
    q = norm(q)
    local out = {}
    for _, r in ipairs(ns.SettingsList()) do
        local g = BYKEY[r.group]
        if r.type ~= "head" and (hit(r.text, q) or hit(txt(g.title), q) or (r.keys and hit(r.keys, q))) then out[#out + 1] = r end
    end
    return out
end

-- ---------- 渲染 ----------
-- 所有画出来的勾选框都记一份（弱表）：任何一处点了，别处同一个开关跟着刷新（功能页 / 索引 / 抽屉齿轮显示永远一致）
local LIVE = setmetatable({}, { __mode = "k" })
local DYN = setmetatable({}, { __mode = "k" })   -- 文字会变的按钮（「移动提醒条」↔「锁定位置」）
local HOOKS = {}
function ns.OnSettingsRefresh(fn) HOOKS[#HOOKS + 1] = fn end
function ns.RefreshSettings()
    for c in pairs(LIVE) do
        local ok, v = pcall(c.get)
        c:SetChecked(ok and v and true or false)
        local it = rawget(c, "item")
        if it and it.label then c.text:SetText(txt(it.label)) end
    end
    for b, fn in pairs(DYN) do b:SetText(txt(fn)) end
    for _, fn in ipairs(HOOKS) do pcall(fn) end
end

local H = { check = 28, label = 28, button = 30, edit = 26, note = 22, head = 22 }

local function estW(fs, minW)
    local w = fs and fs.GetStringWidth and tonumber(fs:GetStringWidth()) or 60
    return math.max(minW or 60, w or 60)
end

local function makeCheck(row, it, x, ww)
    local c = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    c:SetSize(24, 24); c:SetPoint("TOPLEFT", x, 0)
    local fs = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetText(txt(it.label or it.text))
    -- 11-21 用户截图「组队设置」：长勾选项冲出面板右边 → 独占一行的勾选项限宽换行，行高跟着字
    if ww and ww > 60 and estW(fs, 0) > ww then
        fs:SetWidth(ww); fs:SetJustifyH("LEFT"); fs:SetPoint("TOPLEFT", c, "TOPRIGHT", 4, -5)
        c.wrapped = true
    else
        fs:SetPoint("LEFT", c, "RIGHT", 4, 0)
    end
    c.text, c.get, c.item = fs, it.get, it
    if it.radio then c.radio = true end
    c:SetScript("OnClick", function(self)
        it.set(self:GetChecked() and true or false)
        ns.RefreshSettings()   -- 单选组：点一个，同组其他的跟着刷；别处画的同一个开关也跟着刷
    end)
    if it.tip then
        c:SetScript("OnEnter", function(self) it.tip(self) end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    LIVE[c] = true
    local ok, v = pcall(it.get)
    c:SetChecked(ok and v and true or false)
    return c, 30 + estW(fs, it.minW or 60) + (it.gap or 18)
end

-- 画一项，返回 控件、往右挪多少
local function drawItem(row, it, x, ctx)
    local t = it.type
    if t == "check" then
        local c, w = makeCheck(row, it, x, ctx.wrapW)
        if ctx.onCheck then ctx.onCheck(c, it) end
        return c, w
    elseif t == "label" then
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", x + 4, -5); fs:SetText(txt(it.text))
        return fs, math.max(it.w or 0, estW(fs, 40) + 10)   -- 11-21 字比 w 宽时别压到后面的勾选框
    elseif t == "head" then
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", x + 2, -2); fs:SetText(txt(it.text))
        return fs, estW(fs, 40) + 10
    elseif t == "note" then
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetPoint("TOPLEFT", x + 6, it.inline and -7 or -2); fs:SetText(txt(it.text))
        if not it.inline then
            -- 11-21 显式限宽（行框此时还没摆位置，两点锚定量不出换行后的高度）
            if ctx.W then fs:SetWidth(math.max(80, ctx.W - x - 18)) else fs:SetPoint("RIGHT", row, "RIGHT", -12, 0) end
            fs:SetJustifyH("LEFT")
        end
        return fs, estW(fs, 40) + 10
    elseif t == "button" then
        local w = it.w or 120
        local b = ns.Button(row, txt(it.text), w, 22, function(self, btn)
            local ok, err = pcall(it.click, self, btn)
            if not ok and ns.Print then ns.Print(tostring(err)) end
            ns.RefreshSettings()
        end)
        if it.rclick and b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetPoint("TOPLEFT", x + 4, 0)
        if it.dyn then DYN[b] = it.text end
        if it.tip then
            b:SetScript("OnEnter", function(self) it.tip(self) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return b, w + 8
    elseif t == "edit" then
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", x + 4, -5); fs:SetText(txt(it.text))
        local e = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
        e:SetSize(it.w or 360, 20); e:SetPoint("TOPLEFT", x + (ns.zh and 126 or 156), -2)
        e:SetAutoFocus(false); e:SetMaxLetters(200)
        local function save(self)
            local v = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
            it.set(v ~= "" and v or nil)
        end
        e:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
        e:SetScript("OnEscapePressed", function(self) self:SetText(it.get() or ""); self:ClearFocus() end)
        e:SetScript("OnEditFocusLost", save)
        e:SetScript("OnShow", function(self) self:SetText(it.get() or "") end)
        e:SetText(it.get() or "")
        e.item = it
        if ctx.onEdit then ctx.onEdit(e, it) end
        return e, 0
    elseif t == "custom" and it.build then
        local ok, ctrl, w = pcall(it.build, row, x, ctx)
        if ok then return ctrl, w or 0 end
        if ns.Print then ns.Print(tostring(ctrl)) end
    end
    return nil, 0
end

-- 一项实际要多高（说明换行 / 勾选项换行后）；量不出 = 0（用默认行高）
local function strH(fs)
    local ok, h = pcall(fs.GetStringHeight, fs)
    return ok and tonumber(h) or 0
end
function ns.SettingsRowNeed(it, ctrl)
    if not ctrl or it.inline then return 0 end
    if it.type == "note" and ctrl.GetStringHeight then return math.ceil(strH(ctrl)) + 6 end
    if it.type == "check" and rawget(ctrl, "wrapped") and ctrl.text then return math.max(28, math.ceil(strH(ctrl.text)) + 12) end
    return 0
end

local function rowsOf(g)
    local rows, cur = {}, nil
    for _, it in ipairs(g.items) do
        if avail(it) then
            if not cur or not it.inline then cur = { items = {}, h = 0 }; rows[#rows + 1] = cur end
            cur.items[#cur.items + 1] = it
            cur.h = math.max(cur.h, it.h or H[it.type] or 28)
        end
    end
    return rows
end

-- 一块设置区：parent 里按 groups 画（keys = 组 key 列表或返回列表的函数）
--   opts.width · opts.heading（画组标题，默认 true）· opts.jump（组标题右边「前往 ›」）· opts.index（索引模式：jumpOnly 组只列文字）
--   opts.onCheck(c, item) / opts.onEdit(e, item)：调用方收集控件（设置页的 p.checks / p.modChecks）
local Block = {}
Block.__index = Block

local function groupKeys(b)
    local keys = b.keys
    if type(keys) == "function" then keys = keys() end
    local out = {}
    for _, k in ipairs(keys or {}) do if BYKEY[k] then out[#out + 1] = BYKEY[k] end end
    return out
end

function Block:Sig()
    local t = {}
    for _, g in ipairs(groupKeys(self)) do
        t[#t + 1] = avail(g) and "1" or "0"
        for _, it in ipairs(g.items) do t[#t + 1] = avail(it) and "1" or "0" end
    end
    return table.concat(t)
end

function Block:Render()
    if self.frame then self.frame:Hide() end
    local f = CreateFrame("Frame", nil, self.parent)
    f:SetPoint("TOPLEFT", 0, self.top or 0); f:SetWidth(self.opts.width or 640); f:SetHeight(10)
    self.frame, self.sig, self.entries, self.pos, self.gpos = f, self:Sig(), {}, {}, {}
    if self.opts.onRender then self.opts.onRender(self) end
    local W = self.opts.width or 640
    local ctx = { onCheck = self.opts.onCheck, onEdit = self.opts.onEdit, block = self, W = W }
    for _, g in ipairs(groupKeys(self)) do
        local ok = avail(g)
        local missing = (not ok) and g.missing and txt(g.missing) or nil
        if ok or (missing and missing ~= "") then
            local hd
            if self.opts.heading ~= false then
                hd = CreateFrame("Frame", nil, f); hd:SetSize(W, 24)
                local fs = hd:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                fs:SetPoint("TOPLEFT", 12, -2); fs:SetText(txt(g.title))
                local ln = hd:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(1, 0.82, 0, 0.18)
                ln:SetPoint("LEFT", fs, "RIGHT", 8, 0); ln:SetPoint("RIGHT", hd, "RIGHT", -12, 0); ln:SetHeight(1)
                hd.title = fs
                if self.opts.jump and (g.page or g.drawer) then
                    local jb = ns.Button(hd, L("前往 ›", "Go ›"), 64, 18, function()
                        ns.JumpToSetting(rawget(hd, "jumpTo") or g.key)
                    end)
                    jb:SetPoint("RIGHT", hd, "RIGHT", -14, 0)
                    ln:SetPoint("RIGHT", jb, "LEFT", -6, 0)
                    jb:SetScript("OnEnter", function(self2)
                        GameTooltip:SetOwner(self2, "ANCHOR_RIGHT")
                        GameTooltip:AddLine(ns.SettingWhere(g), 1, 0.82, 0)
                        GameTooltip:Show()
                    end)
                    jb:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    hd.jump = jb
                end
            end
            local ent = { group = g, head = hd, rows = {} }
            self.entries[#self.entries + 1] = ent
            if not ok then
                local r = CreateFrame("Frame", nil, f); r:SetSize(W, 22)
                local fs = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                fs:SetPoint("TOPLEFT", 16, -2); fs:SetPoint("RIGHT", r, "RIGHT", -12, 0); fs:SetJustifyH("LEFT"); fs:SetText(missing)
                ent.rows[1] = { frame = r, h = 22, items = {}, missing = true }
            elseif self.opts.index and g.jumpOnly then
                -- 决定 4：法师吃喝的开关只在组队抽屉的子页签里；索引只列名字，点「前往」过去（手法 / 位面同理：开关本来就画在那一页上）
                for _, it in ipairs(g.items) do
                    if avail(it) and it.type ~= "note" then
                        local r = CreateFrame("Frame", nil, f); r:SetSize(W, 20)
                        local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                        fs:SetPoint("TOPLEFT", it.type == "head" and 18 or 30, -3); fs:SetPoint("RIGHT", r, "RIGHT", -12, 0); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
                        fs:SetText((it.type == "head" and "" or "· ") .. txt(it.text))
                        ent.rows[#ent.rows + 1] = { frame = r, h = 20, items = { it } }
                    end
                end
            else
                for _, rw in ipairs(rowsOf(g)) do
                    local r = CreateFrame("Frame", nil, f); r:SetSize(W, rw.h)
                    local hl = r:CreateTexture(nil, "BACKGROUND"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.16); hl:Hide()
                    r.flash = hl
                    local x = 14
                    for i, it in ipairs(rw.items) do
                        if it.x then x = it.x elseif i == 1 and it.indent then x = 14 + it.indent end
                        ctx.wrapW = (#rw.items == 1 and not it.inline) and (W - x - 30 - 16) or nil
                        local ctrl, w = drawItem(r, it, x, ctx)
                        ctx.wrapW = nil
                        it._ctrl = ctrl
                        -- 11-21 换行的说明 / 勾选项：行高按实际字高撑开，别和下一行叠字
                        local need = ns.SettingsRowNeed(it, ctrl)
                        if need > rw.h then rw.h = need; r:SetHeight(need) end
                        local st = it.step
                        if type(st) == "function" then st = st() end
                        x = x + (st or w or 0)
                    end
                    ent.rows[#ent.rows + 1] = { frame = r, h = rw.h, items = rw.items }
                end
            end
        end
    end
    self:Layout()
    return self
end

-- 按过滤条件摆位置（不重建控件：⛔ WoW 的框体建了就删不掉，搜索每敲一个字都重建会一直涨内存）
function Block:Layout()
    local q = norm(self.filter or "")
    local tag = self.tag
    local y = -(self.opts.pad or 4)
    local W = self.opts.width or 640
    for _, ent in ipairs(self.entries or {}) do
        local g = ent.group
        local gHit = (q ~= "" and (hit(txt(g.title), q) or hit(txt(g.short), q))) and not tag
        local shown = {}
        for _, r in ipairs(ent.rows) do
            local ok = true
            if tag then
                ok = false
                for _, it in ipairs(r.items) do if it.tag == tag then ok = true end end
            elseif q ~= "" and not gHit then
                ok = false
                for _, it in ipairs(r.items) do
                    if hit(txt(it.text), q) or (it.label and hit(txt(it.label), q)) or (it.keys and hit(it.keys, q)) then ok = true end
                end
            end
            if ok then shown[#shown + 1] = r else r.frame:Hide() end
        end
        if #shown == 0 then
            if ent.head then ent.head:Hide() end
            ent.y = nil
        else
            if ent.head then
                y = y - 2
                ent.head:ClearAllPoints(); ent.head:SetPoint("TOPLEFT", 0, y); ent.head:Show()
                ent.head.jumpTo = nil
                ent.y = y
                self.gpos[g.key] = y
                y = y - 24
            end
            for _, r in ipairs(shown) do
                r.frame:ClearAllPoints(); r.frame:SetPoint("TOPLEFT", 0, y); r.frame:SetWidth(W); r.frame:Show()
                for _, it in ipairs(r.items) do
                    self.pos[it.id] = y
                    -- 搜索命中：「前往」直接跳到第一条命中的那项（同一行好几项时挑真正命中的那项）
                    if ent.head and q ~= "" and not rawget(ent.head, "jumpTo") and it.type ~= "label" and it.type ~= "note"
                        and (gHit or hit(txt(it.text), q) or (it.label and hit(txt(it.label), q))) then ent.head.jumpTo = it.id end
                end
                y = y - r.h
            end
            y = y - 6
        end
    end
    self.height = -y + 4
    if self.frame then self.frame:SetHeight(self.height) end
    if self.opts.onLayout then self.opts.onLayout(self) end
end

function Block:SetFilter(q, tag)
    self.filter, self.tag = q, tag
    self:Layout()
end

function Block:Refresh()
    if not self.frame or self.sig ~= self:Sig() then self:Render() end
    ns.RefreshSettings()
end

-- 闪一下目标那行（跳转过来时让人一眼看到是哪项）
function Block:Flash(id)
    for _, ent in ipairs(self.entries or {}) do
        for _, r in ipairs(ent.rows) do
            for _, it in ipairs(r.items) do
                if it.id == id and r.frame.flash then
                    r.frame.flash:Show()
                    if C_Timer and C_Timer.After then C_Timer.After(1.6, function() r.frame.flash:Hide() end) end
                    self.flashed = id
                    return true
                end
            end
        end
    end
end

function ns.SettingsBlock(parent, keys, opts)
    local b = setmetatable({ parent = parent, keys = keys, opts = opts or {}, top = (opts or {}).top }, Block)
    b:Render()
    return b
end

-- ---------- 在哪 / 跳转 ----------
local PAGE_NAME = {
    plan = function() return L("升级 → 升级规划", "Leveling → Plan") end,
    prof = function() return L("专业", "Professions") end,   -- 11-14 专业成了左栏独立一级（原「升级 → 专业」）
    xp = function() return L("升级 → 经验加成", "Leveling → XP bonuses") end,
    gear = function() return L("装备 → 推荐装备", "Gear → Gear picks") end,
    talent = function() return L("职业 → 天赋", "Class → Talents") end,
    rot = function() return L("职业 → 手法", "Class → Rotation") end,
    keys = function() return L("职业 → 键位", "Class → Keys") end,
    ammo = function() return L("职业 → 弹药商", "Class → Ammo") end,
    pally = function() return L("职业 → 一键祝福", "Class → Blessings") end,
    layer = function() return L("右侧「位面」页签", "Layers tab (right side)") end,
}
local DRAWER_NAME = {
    guild = function() return L("右侧「公会」页签 → 公会设置", "Guild tab → Guild settings") end,
    group = function() return L("右侧「组队」页签 → 组队设置", "Group tab → Group settings") end,
    mage = function() return L("右侧「组队」页签 → 法师吃喝", "Group tab → Mage food") end,
}
local SUB_NAME = {
    features = function() return L("设置 → 功能", "Settings → Features") end,   -- 11-17 界面重构第 6 期：功能开关中心
    general = function() return L("设置 → 通用", "Settings → General") end,
    perf = function() return L("设置 → 性能", "Settings → Performance") end,
}
function ns.SettingWhere(g)
    if type(g) == "string" then g = BYKEY[g] or (ITEMS[g] and ITEMS[g].group) end
    if not g then return "" end
    local f = (g.page and PAGE_NAME[g.page]) or (g.drawer and DRAWER_NAME[g.drawer]) or (g.data and SUB_NAME[g.data])
    return f and f() or ""
end

local function pageObj(key)
    for _, p in ipairs(ns._Pages or {}) do if p.key == key then return p end end
end

-- 功能页的「本页设置」：页头右上角一个按钮，点开是盖在页面上的一层（可滚动），收起回到功能本身
local PANEL_W = 646
function ns.PageSettingsGroups(key)
    local out = {}
    for _, g in ipairs(GROUPS) do if (g.page or g.alsoPage) == key and not g.jumpOnly then out[#out + 1] = g.key end end   -- 12-06 alsoPage：组住在设置页，功能页的「本页设置」也画（清背包）
    return out
end

-- 盖在页面上的那层第一次点开才建（不点不占内存）
local function ensurePanel(p)
    local f = p.frame
    local panel = rawget(f, "_setPanel")
    if panel then return panel end
    local keys = ns.PageSettingsGroups(p.key)
    panel = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetPoint("TOPLEFT", 0, -38); panel:SetPoint("BOTTOMRIGHT", 0, 0)
    if panel.SetBackdrop then
        panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        panel:SetBackdropColor(0.04, 0.05, 0.07, 0.98); panel:SetBackdropBorderColor(1, 0.82, 0, 0.5)
    end
    if panel.SetFrameLevel and f.GetFrameLevel then panel:SetFrameLevel((f:GetFrameLevel() or 1) + 40) end
    panel:EnableMouse(true)
    local hd = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hd:SetPoint("TOPLEFT", 12, -8)
    hd:SetText(L("本页设置：只影响这一页的功能，改了立刻生效（设置 → 全部设置 里也能搜到）", "Settings for this page - changes apply right away (also searchable under Settings → All settings)"))
    local sf, body = ns.Scroll(panel, 4, -26, PANEL_W - 30, 474 - 38 - 32)
    panel.scroll, panel.body = sf, body
    panel.block = ns.SettingsBlock(body, keys, { width = PANEL_W - 34, onLayout = function(bk) body:SetHeight(bk.height or 10) end })
    panel:Hide()
    f._setPanel = panel
    return panel
end

function ns.AttachPageSettings(p)
    if not (p and p.frame) or rawget(p.frame, "_setBtn") then return end
    local keys = ns.PageSettingsGroups(p.key)
    if #keys == 0 then return end
    local f = p.frame
    local btn = ns.Button(f, L("本页设置", "Page settings"), 92, 20)
    btn:SetPoint("TOPRIGHT", -8, -7)
    if rawget(f, "_sub") then f._sub:SetPoint("RIGHT", btn, "LEFT", -8, 0) end
    btn:SetScript("OnClick", function() ns.TogglePageSettings(p.key) end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L("本页设置", "Page settings"), 1, 0.82, 0)
        for _, k in ipairs(keys) do GameTooltip:AddLine("· " .. txt(BYKEY[k].title), 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f._setBtn = btn
    return btn
end

local function setBtnText(f)
    local b = rawget(f, "_setBtn")
    local pn = rawget(f, "_setPanel")
    if b then b:SetText((pn and pn:IsShown()) and L("收起设置", "Close settings") or L("本页设置", "Page settings")) end
end
function ns.TogglePageSettings(key, show)
    local p = pageObj(key)
    if not (p and p.frame) then return false end
    ns.AttachPageSettings(p)
    if not rawget(p.frame, "_setBtn") then return false end
    local panel = ensurePanel(p)
    if show == nil then show = not panel:IsShown() end
    if show then panel.block:Refresh(); panel:Show() else panel:Hide() end
    setBtnText(p.frame)
    return show, panel
end

local function scrollTo(sf, y)
    if not (sf and sf.SetVerticalScroll) then return end
    local v = math.max(0, -(tonumber(y) or 0) - 4)
    local ok, range = pcall(sf.GetVerticalScrollRange, sf)
    if ok and type(range) == "number" and range > 0 and v > range then v = range end
    pcall(sf.SetVerticalScroll, sf, v)
    return v
end
ns._SettingsScrollSF = scrollTo

function ns.OpenPageSettings(key, id)
    if ns.OpenPage then ns.OpenPage(key) end
    local cur = ns.db and ns.db.ui and ns.db.ui.page
    if cur ~= key then return false end   -- 这一页对当前角色不可见（比如弹药页只给猎人）
    local shown, panel = ns.TogglePageSettings(key, true)
    if not shown then return false end
    if id and panel.block.pos[id] then scrollTo(panel.scroll, panel.block.pos[id]); panel.block:Flash(id) end
    return true
end

-- 公会 / 组队抽屉的齿轮：一个浮在抽屉上的设置小面板
local pop
local function buildPop()
    local f = CreateFrame("Frame", "GearInsightForeverSettingsPop", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(500, 440)
    f:SetFrameStrata("DIALOG"); if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    if f.SetBackdrop then
        pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.05, 0.07, 0.98); f:SetBackdropBorderColor(1, 0.82, 0, 0.8)
    end
    f:EnableMouse(true); f:SetMovable(true)
    if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 12, -10)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() f:Hide() end)
    f.scroll, f.body = ns.Scroll(f, 4, -36, 470, 440 - 44)
    f.blocks = {}
    if UISpecialFrames then table.insert(UISpecialFrames, "GearInsightForeverSettingsPop") end
    f:Hide()
    return f
end
local POP_TITLE = {
    guild = function() return L("公会设置", "Guild settings") end,
    group = function() return L("组队设置", "Group settings") end,
}
function ns.OpenSettingsPopup(which, anchor, id)
    pop = pop or buildPop()
    for _, b in pairs(pop.blocks) do b.frame:Hide() end
    local b = pop.blocks[which]
    if not b then
        local keys = {}
        for _, g in ipairs(GROUPS) do if g.drawer == which and not g.jumpOnly then keys[#keys + 1] = g.key end end
        b = ns.SettingsBlock(pop.body, keys, { width = 460, heading = true, onLayout = function(bb) pop.body:SetHeight(bb.height or 10) end })
        pop.blocks[which] = b
    end
    b:Refresh(); b.frame:Show()
    pop.body:SetHeight(b.height or 10)
    pop.title:SetText((POP_TITLE[which] or POP_TITLE.guild)())
    pop.which = which
    pop:ClearAllPoints()
    if anchor and anchor.GetCenter then pop:SetPoint("TOP", anchor, "TOP", 0, -36) else pop:SetPoint("CENTER", UIParent, "CENTER", 0, 60) end
    pop:Show()
    scrollTo(pop.scroll, (id and b.pos[id]) or 0)
    if id then b:Flash(id) end
    return pop, b
end
ns._SettingsPop = function() return pop end   -- 测试用

-- 抽屉标题栏上的「公会设置 / 组队设置」按钮（子插件建抽屉时调）
--   small = 只出齿轮图标（组队抽屉标题栏挤：子页签按钮 + 外观 + 钉住）
function ns.SettingsGearButton(parent, which, small)
    local b
    if small then
        b = CreateFrame("Button", nil, parent)
        b:SetSize(22, 22)
        local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetAllPoints(); ic:SetTexture("Interface\\Icons\\INV_Misc_Gear_01"); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.25)
        b:SetScript("OnClick", function() ns.OpenSettingsPopup(which, parent) end)
    else
        b = ns.Button(parent, (POP_TITLE[which] or POP_TITLE.guild)(), 76, 22, function() ns.OpenSettingsPopup(which, parent) end)
    end
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine((POP_TITLE[which] or POP_TITLE.guild)(), 1, 0.82, 0)
        for _, g in ipairs(GROUPS) do if g.drawer == which and not g.jumpOnly then
            for _, it in ipairs(g.items) do if it.type == "head" then GameTooltip:AddLine("· " .. txt(it.text), 1, 1, 1, true) end end
        end end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- 打开公会抽屉（按需加载公会子插件）；子插件不在就只开主面板
local function openGuildDrawer()
    local host = _G.GearInsightForeverMain
    if not (host and host:IsShown()) and ns.ToggleMain then ns.ToggleMain() end
    if not (ns.ModuleAvailable and ns.ModuleAvailable("guild")) then return _G.GearInsightForeverMain end
    if not (ns.OpenModule and ns.OpenModule("guild")) then return _G.GearInsightForeverMain end
    local gh = ns.GuildHome
    if gh and gh.drawer and gh.drawer:IsShown() then return gh.drawer end
    host = _G.GearInsightForeverMain
    local tab = host and rawget(host, "_giGuildTab")
    local d = tab and rawget(tab, "_drawer")
    if d and d:IsShown() then return d end
    if tab and ns.ClickSideTab then pcall(ns.ClickSideTab, tab) end
    if gh and gh.drawer and gh.drawer:IsShown() then return gh.drawer end
    d = tab and rawget(tab, "_drawer")
    return (d and d:IsShown() and d) or host
end

function ns.OpenMageSettings()
    -- 11-13 第 5 期：法师吃喝在单独的按需加载子插件里（组队信标加载后再加载它）
    if ns.LoadModule and ns.LoadModule("group") and not ns.MageWater and ns.GroupLoadMage then ns.GroupLoadMage(true) end
    if ns.LoadModule and ns.LoadModule("group") and ns.MageWater and ns.MageWater.OpenSettings then
        return ns.MageWater.OpenSettings()
    end
end

function ns.JumpToSetting(target)
    local it = ITEMS[target]
    local g = (it and it.group) or BYKEY[target]
    if not g then return false end
    local id = it and it.id or nil
    ns._lastJump = { group = g.key, item = id }
    if g.page and g.jumpOnly then   -- 手法 / 位面：开关本来就画在页面上，打开那一页就行
        if ns.OpenPage then ns.OpenPage(g.page) end
        return (ns.db and ns.db.ui and ns.db.ui.page) == g.page
    end
    if g.page then return ns.OpenPageSettings(g.page, id) end
    if g.data and ns.OpenSettingsSub then return ns.OpenSettingsSub(g.data, id) end
    if g.drawer == "mage" then return ns.OpenMageSettings() and true or false end
    if g.drawer == "guild" then
        local a = openGuildDrawer()
        ns.OpenSettingsPopup("guild", a, id)
        return true
    end
    if g.drawer == "group" then
        if ns.LoadModule and ns.ModuleAvailable and ns.ModuleAvailable("group") then ns.LoadModule("group") end
        if ns.OpenGroupDrawer then pcall(ns.OpenGroupDrawer) end
        local QM = ns.QM
        ns.OpenSettingsPopup("group", (QM and QM.drawer and QM.drawer:IsShown() and QM.drawer) or _G.GearInsightForeverMain, id)
        return true
    end
    return false
end

-- /gi set 关键词（/gi 设置 关键词）：打开「全部设置」并搜索
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash.set = function(rest, rawRest)
    local q = rawRest or rest or ""
    if ns.OpenSettingsSearch then ns.OpenSettingsSearch(q) end
end
ns.ExtraSlash["设置"] = ns.ExtraSlash.set

-- ================= 描述表（get / set 原样搬自 PageData.lua，存档键不变）=================
local function mod(key) return ns.ModuleAvailable and ns.ModuleAvailable(key) or false end

-- ---------- 设置 → 通用 ----------
local langItems = {}
for i, lg in ipairs(ns.LANGS or {}) do
    local code = lg[1]
    langItems[#langItems + 1] = { type = "check", radio = true, inline = i > 1, id = "lang." .. tostring(code or "auto"),
        -- 繁体对照表（ZhTW.lua）用不上（11-13 第 4 期起在按需加载的 GearInsight_Forever_LocaleTW，简体客户端没加载但文件夹在也算能用）：不给这个选项
        avail = function() return not (code == "tw" and not (ns.TW_CHAR or (ns.TWAvailable and ns.TWAvailable()))) end,
        text = function() return code and ns.TD(lg[2]) or ns.L(lg[2], lg[3]) end,   -- 11-15 GI-266：繁体端「簡體中文」
        step = function() return code == "en" and 96 or code and 112 or 150 end,
        get = function() return ns.Lang() == code end, set = function() ns.SetLang(code) end }
end
langItems[#langItems + 1] = { type = "button", inline = true, id = "lang.reload", w = 110, text = function() return L("重载界面生效", "Reload to apply") end, click = function() ReloadUI() end }
-- 11-19 对外说话语言（ns.ChatL）：插件替你发的私聊 / 喊话用哪种语言，和上面的界面语言分开、立即生效；点一下换：自动 → 简 → 繁 → EN（内存紧，只占一个按钮）
langItems[#langItems + 1] = { type = "button", id = "chatlang", w = 230, dyn = true,
    text = function() local c = ns.db and ns.db.chatLang; return L("对外说话：", "Chat out: ") .. (c and "" or L("自动·", "Auto·")) .. ({ zh = L("简体", "简体"), tw = "繁體", en = "English" })[ns.ChatLang()] end,
    click = function() local c = ns.db.chatLang; ns.db.chatLang = ({ zh = "tw", tw = "en" })[c] or (not c and "zh" or nil) end }
ns.RegisterSettings({ key = "lang", order = 10, data = "general",
    title = function() return ns.TD("语言") .. " / Language" end, short = function() return L("语言", "Language") end,
    items = langItems })

local scaleItems = {
    { type = "label", id = "ui.scaleLabel", text = function() return L("窗口大小：", "Window size:") end, w = 72 },   -- 11-20 去掉 avail：ns.SetUIScale 在内核 UI.lua（toc 排在前面）里恒有，省 8 个闭包给 GI-292 腾内存
}
for _, sc in ipairs(ns.SCALES or { 0.9, 1, 1.1, 1.2, 1.3, 1.4 }) do
    local pct = math.floor(sc * 100 + 0.5)
    scaleItems[#scaleItems + 1] = { type = "check", radio = true, inline = true, id = "ui.scale" .. pct, step = 70,
        text = pct .. "%",
        get = function() return math.abs(ns.UIScale() - sc) < 0.001 end, set = function() ns.SetUIScale(sc) end }
end
scaleItems[#scaleItems + 1] = { type = "note", indent = 28,
    text = function() return L("也可以在主窗口上按住 Ctrl 滚滚轮微调，或输入 /gi scale 125", "Or hold Ctrl and scroll over the window, or type /gi scale 125") end }
-- 11-20 GI-292「面板底色」：点一下循环 默认 → 实色(不透明) → 透明 20% → … → 100% → 默认；细调 /gi alpha solid | 0-100
--   内核登录内存只剩约 2 KB，滑条控件要 +2.6 KB 放不下 → 照「对外说话」只占一个按钮（UI.lua ns.SetUIAlpha 同时当按钮文字 / 斜杠命令）
scaleItems[#scaleItems + 1] = { type = "button", id = "ui.alpha", w = 200, dyn = true, keys = "透明 不透明 实色 底色 alpha", text = ns.SetUIAlpha,
    click = function() local _, n = ns.SetUIAlpha(); ns.SetUIAlpha(n == 0 and -1 or n < 0 and 20 or (n + 20) % 120) end }
scaleItems[#scaleItems + 1] = { type = "check", id = "ui.minimap", text = function() return L("显示小地图按钮", "Show minimap button") end,
    get = function() return not (ns.db.minimap and ns.db.minimap.hide) end, set = function(v) ns.SetMinimapShown(v) end }
-- 12-14 用户「GI 掉落：副本 · 首领 这个在哪里关」：物品鼠标提示的掉落来源行（LootTip.lua addItemLine 读 ns.db.ui.lootTip：false = 关，nil = 开）
scaleItems[#scaleItems + 1] = { type = "check", id = "ui.lootTip", keys = "掉落 掉落来源 首领 副本 心愿单 鼠标提示 物品提示 loot drop tooltip",
    text = function() return L("物品鼠标提示里显示掉落来源（「GI 掉落：副本 · 首领」和心愿单标记）", "Show drop source in item tooltips (\"GI Drops: dungeon · boss\" + wishlist mark)") end,
    get = function() return not (ns.db.ui and ns.db.ui.lootTip == false) end, set = function(v) ns.db.ui = ns.db.ui or {}; ns.db.ui.lootTip = false; if v then ns.db.ui.lootTip = nil end end }
-- 12-17 群友截图「GI 无限 《无限》种族天赋：… 有人知道这个提示在哪关吗」：技能 / 天赋 / 种族天赋鼠标提示里的《无限》改动说明（Tooltip.lua addNote 读 ns.db.ui.spellTip：false = 关，nil = 开）
scaleItems[#scaleItems + 1] = { type = "check", id = "ui.spellTip", keys = "技能 天赋 种族天赋 改动 改动说明 鼠标提示 提示 GI无限 spell talent racial change tooltip",
    text = function() return L("技能 / 天赋 / 种族天赋鼠标提示里显示《无限》改动说明（「GI 无限 …」）", "Show Forever changes in spell / talent / racial tooltips (\"GI Forever ...\")") end,
    get = function() return not (ns.db.ui and ns.db.ui.spellTip == false) end, set = function(v) ns.db.ui = ns.db.ui or {}; ns.db.ui.spellTip = false; if v then ns.db.ui.spellTip = nil end end }
-- 12-15 用户截图「拍卖行右上角跟攻略插件重叠了，能不能调」：拍卖行上的「冲专业」「团本物资」按钮 Shift+拖动自己摆（ProfStub.lua ns.AHBtn），这里恢复默认 + 找回右键隐藏的「冲专业」
scaleItems[#scaleItems + 1] = { type = "button", id = "ui.ahBtnReset", w = 230, keys = "拍卖行 按钮位置 小窗 恢复默认 冲专业 专业路线 团本物资 重叠 拖动 auction house button panel position reset",
    text = function() return L("拍卖行按钮和小窗位置：恢复默认", "AH buttons & panels: reset position") end, click = function() if ns.AHBtn then ns.AHBtn.Reset() end end }
scaleItems[#scaleItems + 1] = { type = "check", id = "ui.profBtn", keys = "拍卖行 商人 冲专业 按钮 显示 auction house merchant profession button",
    text = function() return L("拍卖行 / 商人窗口上显示「GearInsight 冲专业」按钮（右键按钮可隐藏）", "Show the \"GearInsight Profs\" button on the AH / merchant (right-click it to hide)") end,
    get = function() return not (ns.db.prof and ns.db.prof.btn == false) end,
    set = function(v)
        ns.db.prof = ns.db.prof or {}; ns.db.prof.btn = false; if v then ns.db.prof.btn = nil end
        for _, n in ipairs({ "MerchantFrame", "AuctionHouseFrame", "AuctionFrame" }) do local h = rawget(_G, n); if h and ns.AHBtn and ns.AHBtn._profBtns and ns.AHBtn._profBtns[h] and ns.ProfAttachBtn then pcall(ns.ProfAttachBtn, h) end end
    end }
scaleItems[#scaleItems + 1] = { type = "note", indent = 28,
    text = function() return L("按住 Shift 拖动拍卖行上的「冲专业」「团本物资」按钮可以挪位置（账号通用）；默认会自动避开别的插件按钮", "Shift+drag the Profs / Raid supplies buttons on the AH to move them (account-wide); by default they avoid other addons' buttons") end }
ns.RegisterSettings({ key = "ui", order = 20, data = "general",
    title = function() return L("界面", "Interface") end, short = function() return L("界面", "Interface") end,
    items = scaleItems })
-- 12-15 用户「门任务道谢也改成默认关」：法师阈限传送（门任务）传到后自动私聊道谢，默认关（存 liminal.thankOn = true 才发；老存档一律按关）。
--   法师专属子插件按需加载，开关直接读写存档、不用先加载它；只有法师角色才出这一项
ns.AddSettingItem("ui", { type = "check", id = "ui.liminalThank", keys = "阈限 传送 门 道谢 谢谢 私聊 liminal thank",
    avail = function() return ns.MyClass ~= nil and ns.MyClass() == "Mage" end,
    text = function() return L("阈限传送（门任务）传到后自动私聊道谢帮忙的人（默认关）", "Auto-whisper thanks after a Liminal teleport (off by default)") end,
    get = function() return ns.db ~= nil and type(ns.db.liminal) == "table" and ns.db.liminal.thankOn == true end,
    set = function(v)
        if not ns.db then return end
        ns.db.liminal = type(ns.db.liminal) == "table" and ns.db.liminal or {}
        ns.db.liminal.thankOn = v and true or nil
    end })

-- ---------- 设置 → 通用：交易回执（11-15 用户截图别人的插件交易完私聊回执「这个功能也加到插件」，TradeReceipt.lua，HOLD）----------
local function TRC() return ns.TradeReceipt end
-- 11-18 GI-307「求人给buff改改词儿」→ 用户「增加自定义」：要 BUFF / 要水 / 道谢 / 蹭帐篷 / 喊 BUFF 对别人的称呼
local callItems = {
    { type = "label", id = "callword.label", w = 60, text = function() return L("称呼：", "Call them:") end },
}
for i, w in ipairs(ns.CALL_PRESETS or {}) do
    callItems[#callItems + 1] = { type = "check", radio = true, inline = true, id = "callword.p" .. i, minW = 40, gap = 8,
        text = function() return w end,
        get = function() return ns.CallWord() == w end, set = function() ns.SetCallWord(w) end }
end
callItems[#callItems + 1] = { type = "edit", id = "callword.custom", tag = "whisper", w = 120,
    text = function() return L("或者自己填：", "Or your own:") end,
    get = function()
        local cur = ns.CallWord()
        for _, w in ipairs(ns.CALL_PRESETS or {}) do if w == cur then return nil end end
        return cur
    end,
    set = function(v) ns.SetCallWord(v) end }
callItems[#callItems + 1] = { type = "note", id = "callword.note",
    text = function() return L("要 BUFF / 要水 / 道谢 / 蹭帐篷 / 喊 BUFF 里对别人的称呼，默认「老哥」（对外说英文时默认 friend，填英文词如 bro 才替换）；也可以输入 /gi 称呼 义父",
        "How you address people when asking for buffs / water / tents. Default 老哥 in Chinese, \"friend\" in English chat (an English word like bro replaces it); /gi 称呼 <word>") end }
ns.RegisterSettings({ key = "callword", order = 24, data = "general",
    title = function() return L("求人 / 道谢的称呼", "Form of address") end, short = function() return L("称呼", "Address") end,
    items = callItems })
ns.ExtraSlash = ns.ExtraSlash or {}
ns.ExtraSlash["称呼"] = function(rest, rawRest)
    local v = (rawRest or rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if v == "" then ns.Print(L("现在的称呼：", "Current: ") .. ns.CallWord() .. L("（/gi 称呼 义父 改；/gi 称呼 老哥 恢复默认）", " (/gi 称呼 <word>)")); return end
    ns.SetCallWord(v)
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
    ns.Print(L("求人 / 道谢的称呼改成：", "Form of address: ") .. ns.CallWord())
end
-- 11-18 用户「自定义 义父替代在哪里，要做到UI的」「要不用户找不到」：用得到称呼的地方直接给入口 ——
--   要 BUFF 小框标题右边「称呼：义父」按钮、出发前清单「职业BUFF」行（悬停写当前称呼，右键「喊」/ BUFF 图标改）、清单齿轮菜单、组队设置「要 BUFF」
--   ns.CallMenu = 小菜单（预设，当前那个标「（当前）」+ 自己填… + 在设置里改）；ns.CallEdit = 自己填的小输入框（插件自己的框，⛔ 不用 StaticPopupDialogs）
--   after(新称呼) = 改完回调（调用方重画自己的预览句子）
function ns.CallTip()
    return string.format(L("称呼：%s（右键改；设置 → 通用 →「求人 / 道谢的称呼」）", "Form of address: %s (right-click to change; Settings > General)"), ns.CallWord())
end
function ns.SetCallWordUI(v, after)
    ns.SetCallWord(v)
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
    ns.Print(L("求人 / 道谢的称呼改成：", "Form of address: ") .. ns.CallWord())
    if type(after) == "function" then pcall(after, ns.CallWord()) end
end
function ns.CallIsPreset(w)
    for _, p in ipairs(ns.CALL_PRESETS or {}) do if p == w then return true end end
    return false
end
function ns.CallMenuItems(anchor, after)
    local cur, items = ns.CallWord(), {}
    local now = L("（当前）", " (now)")
    for _, w in ipairs(ns.CALL_PRESETS or {}) do
        items[#items + 1] = { text = (w == cur and "|cff40e060" or "") .. w .. (w == ns.CALL_DEFAULT and L("（默认）", " (default)") or "") .. (w == cur and (now .. "|r") or ""),
            fn = function() ns.SetCallWordUI(w, after) end }
    end
    local own = not ns.CallIsPreset(cur)
    items[#items + 1] = { text = own and ("|cff40e060" .. L("自己填：", "Custom: ") .. cur .. now .. "|r") or L("自己填…", "Type your own..."),
        fn = function() ns.CallEdit(anchor, after) end }
    items[#items + 1] = { text = L("在设置里改（设置 → 通用）", "Open in Settings > General"), fn = function() if ns.JumpToSetting then ns.JumpToSetting("callword.custom") end end }
    return items
end
function ns.CallMenu(anchor, after)
    if not ns.PopMenu then
        if ns.JumpToSetting then ns.JumpToSetting("callword.custom") end
        return nil
    end
    return ns.PopMenu(anchor or UIParent, L("求人 / 道谢的称呼：", "Form of address: ") .. ns.CallWord(), ns.CallMenuItems(anchor, after))
end
local callEdit
function ns.CallEdit(anchor, after)
    local f = callEdit
    if not f then
        f = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(250, 74); f:SetFrameStrata("FULLSCREEN_DIALOG")
        if f.SetClampedToScreen then f:SetClampedToScreen(true) end
        if f.EnableMouse then f:EnableMouse(true) end
        if f.SetBackdrop then
            pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.05, 0.06, 0.08, 0.97); f:SetBackdropBorderColor(1, 0.82, 0, 0.8)
        end
        f.t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); f.t:SetPoint("TOPLEFT", 10, -8)
        f.t:SetText(L("自己填称呼（发出去的话里「义父」换成它）", "Your own form of address"))
        local e = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        e:SetSize(140, 20); e:SetPoint("BOTTOMLEFT", 16, 12)
        if e.SetAutoFocus then e:SetAutoFocus(false) end
        if e.SetMaxLetters then e:SetMaxLetters(12) end
        f.e = e
        local function done()
            local v = e:GetText()
            f:Hide()
            ns.SetCallWordUI(v, f.after)
        end
        f.done = done
        e:SetScript("OnEnterPressed", done)
        e:SetScript("OnEscapePressed", function() f:Hide() end)
        local ok = ns.Button and ns.Button(f, L("确定", "OK"), 60, 22, done)
        if ok then ok:SetPoint("BOTTOMRIGHT", -12, 11) end
        f.ok = ok
        local cl = CreateFrame("Button", nil, f, "UIPanelCloseButton"); cl:SetSize(20, 20); cl:SetPoint("TOPRIGHT", 0, 0)
        cl:SetScript("OnClick", function() f:Hide() end)
        callEdit = f
    end
    f.after = after
    f.e:SetText(ns.CallWord())
    f:ClearAllPoints()
    if anchor then f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2) else f:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
    f:Show()
    if f.e.SetFocus then f.e:SetFocus() end
    if f.e.HighlightText then f.e:HighlightText() end
    ns._CallEdit = f   -- 测试用
    return f
end
ns.RegisterSettings({ key = "trade", order = 25, data = "general", avail = function() return ns.TradeReceipt ~= nil end,
    title = function() return L("交易回执", "Trade receipt") end, short = function() return L("交易回执", "Trade receipt") end,
    items = {
        { type = "button", id = "trade.open", w = 180, keys = "交易助手 交易记录 邮件 防骗 trade",
          text = function() return L("打开交易助手（/gi 交易）", "Open Trade Helper (/gi trade)") end,
          click = function() if ns.BagLoad then ns.BagLoad(true) end; if ns.TradeLog and ns.TradeLog.UI then ns.TradeLog.UI.Show() end end },
        { type = "check", id = "trade.on", text = function() return L("交易成功后自动私聊对方交易回执（写明给了什么；默认关）", "Auto-whisper a trade receipt to your partner after a trade (what you gave; off by default)") end,
          get = function() return TRC().On() end, set = function(v) TRC().SetOn(v) end },
        { type = "check", id = "trade.got", indent = 18, text = function() return L("回执里也写我收到了什么", "Also list what you received") end,
          get = function() return TRC().GotOn() end, set = function(v) TRC().SetGot(v) end },
        { type = "note", indent = 28, h = 34, text = function() return L("例：与<名字>的交易成功了。给予[魔法纯净水]x20；收到 1金20银。取消 / 失败、双方都没放东西、战斗中都不发；跟法师换水时先发道谢、回执随后（只收了水没给东西就不再发回执）",
              "e.g. \"Trade with <name> complete. Gave [Conjured Water]x20; got 1g 20s.\" Not sent if cancelled, empty or in combat; after a mage's water the thank-you goes first") end },
    } })

-- ---------- 设置 → 性能 ----------
local function perfTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L("卡顿自查", "Lag check"), 1, 0.82, 0)
    GameTooltip:AddLine(L("站着别动约 2 分钟：自动切换几种姓名板设置各测一遍，测完全部还原，然后告诉你卡在哪（GearInsight 自己占多少、友方姓名板有没有影响、哪个插件最占时间）。进战斗会自动停。",
        "Stand still for ~2 minutes: tries a few nameplate settings, restores them all, then tells you what is slow (GearInsight itself, friendly nameplates, the heaviest addons). Stops if you enter combat."), 1, 1, 1, true)
    local last = ns.db.perfPlates and ns.db.perfPlates[#ns.db.perfPlates]
    if last and last.verdict then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("上次自查（", "Last check (") .. (last.at or "") .. L("）：", "):"), 1, 0.82, 0)
        for _, v in ipairs(last.verdict) do GameTooltip:AddLine(ns.L(v[1], v[2]), 0.85, 0.85, 0.85, true) end
    end
    GameTooltip:Show()
end
local groupLoadItem = { type = "check", text = function() return L("登录时加载组队模块（不加载 = 附近的人看不到你的任务进度）", "Load the group module at login (otherwise nearby players can't see your quests)") end,
    avail = function() return ns.GroupAutoLoad ~= nil and mod("group") end,
    get = function() return ns.GroupAutoLoad() end,
    set = function(v) ns.db.ui = ns.db.ui or {}; ns.db.ui.groupLazy = (not v) or nil; if v and ns.PerfGuard then ns.PerfGuard.UserOpened() end end }
local function copyItem(src, id) local t = {}; for k, v in pairs(src) do t[k] = v end; t.id = id; return t end
ns.RegisterSettings({ key = "perf", order = 30, data = "perf",
    title = function() return L("性能（觉得卡先看这里）", "Performance (feels laggy? start here)") end, short = function() return L("性能", "Performance") end,
    items = {
        { type = "check", id = "perf.cityPlates", avail = function() return ns.CityPlates ~= nil end,
          text = function() return L("进主城自动隐藏友方玩家姓名板和头顶名字，出城恢复（城里人多会卡）", "Hide friendly player nameplates and names in capitals, restore outside (saves FPS)") end,
          get = function() return ns.CityPlates.Enabled() end, set = function(v) ns.CityPlates.SetOn(v) end },
        -- 11-13 GI-244 玩家「是否还有别的地方需要设置」：默认就开着，不用再设置；城里自己按 Shift+V / 界面里打开 = 这次不再替你关
        { type = "note", id = "perf.cityPlatesNote", indent = 28, avail = function() return ns.CityPlates ~= nil end,
          text = function() return L("默认开着，不用另外设置；在城里自己打开了，插件就不再替你关", "On by default, nothing else to set; if you turn them back on in town, the addon leaves them alone") end },
        -- 10-18 卡顿自查（Perf.lua）：玩家觉得卡 → 一键测，用大白话告诉他是谁卡的，别直接把插件删了
        { type = "button", id = "perf.check", w = 150, avail = function() return ns.Perf ~= nil and ns.Perf.Plates ~= nil end,
          text = function() return L("卡顿自查（约 2 分钟）", "Lag check (~2 min)") end, click = function() ns.Perf.Plates() end, tip = perfTip },
        { type = "custom", inline = true, id = "perf.last", avail = function() return ns.Perf ~= nil and ns.Perf.Plates ~= nil end,
          text = function() return L("上次：", "Last: ") end,
          build = function(row, x, ctx)
              local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
              fs:SetPoint("TOPLEFT", x + 6, -5); fs:SetPoint("RIGHT", row, "RIGHT", -12, 0); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
              local hitF = CreateFrame("Frame", nil, row)
              hitF:SetPoint("TOPLEFT", fs, "TOPLEFT", 0, 4); hitF:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", 0, -4)
              hitF:EnableMouse(true)
              hitF:SetScript("OnEnter", perfTip)
              hitF:SetScript("OnLeave", function() GameTooltip:Hide() end)
              if ctx and ctx.block then ctx.block.perfLast, ctx.block.perfLastHit = fs, hitF end   -- 设置页记一份（测试 / 刷新用）
              local function paint()
                  local last = ns.db.perfPlates and ns.db.perfPlates[#ns.db.perfPlates]
                  local first = last and last.verdict and last.verdict[2] or (last and last.verdict and last.verdict[1])
                  fs:SetText(first and ("|cff999999" .. L("上次：", "Last: ") .. "|r" .. ns.L(first[1], first[2]) .. "|cff777777" .. L("（悬停看全部）", " (hover for all)") .. "|r")
                      or ("|cff777777" .. L("觉得卡？点这里测一下是不是 GearInsight 的问题", "Feels laggy? Check whether GearInsight is the cause") .. "|r"))
              end
              local prev = ns.RefreshPerfVerdict
              ns.RefreshPerfVerdict = function() if prev then pcall(prev) end; paint() end
              paint()
              return fs, 0
          end },
        -- 10-22 自动卡顿检测（PerfGuard.lua）
        { type = "check", id = "perf.guard", avail = function() return ns.PerfGuard ~= nil end,
          text = function() return L("自动检测卡顿（如果是组队引起的，自动关掉组队）", "Auto lag detection (turns Group off if Group is the cause)") end,
          get = function() return ns.PerfGuard.On() end, set = function(v) ns.PerfGuard.Set(v) end,
          tip = function(self)
              GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
              GameTooltip:AddLine(L("自动检测卡顿", "Auto lag detection"), 1, 0.82, 0)
              GameTooltip:AddLine(L("一直量帧率：连续卡 30 秒，先把组队暂停 30 秒对照，明显变顺才关掉组队，没变顺就原样恢复。每次卡顿都记日志（/gi perf log 查看）。",
                  "Watches frame times: after 30s of lag, pauses Group for 30s; turns it off only if that clearly helps, otherwise resumes. Every lag event is logged (/gi perf log)."), 1, 1, 1, true)
              local line = ns.PerfGuard.LastLine()
              if line then GameTooltip:AddLine(" "); GameTooltip:AddLine(L("最近一次：", "Last: ") .. line, 0.85, 0.85, 0.85, true) end
              GameTooltip:Show()
          end },
        copyItem(groupLoadItem, "perf.groupLoad"),
    } })

-- ---------- 装备 → 推荐装备 ----------
local bisItems = {
    -- 11-24 GI-348「增加关闭推荐装备功能」：物品鼠标提示里那行「GI 60 级 BiS：xx 第N」（PagePlan.lua 读同一个键）—— 存 ns.db.ui.bisTip（nil = 开，false = 关）
    { type = "check", id = "bis.tip", text = function() return L("物品鼠标提示里加一行「60 级 BiS：哪个专精第几」", "Lv60 BiS rank line in item tooltips") end,
      get = function() return not (ns.db.ui and ns.db.ui.bisTip == false) end, set = function(v) ns.db.ui = ns.db.ui or {}; if v then ns.db.ui.bisTip = nil else ns.db.ui.bisTip = false end end },
    -- 12-16 用户截图「字太多了」：BiS 页 / 前 5 悬停默认精简；勾上找回强度分、排名口径说明、点击操作提示（BisTop.lua ns.BisTipFull，存 ns.db.ui.bisTipFull，nil = 精简）
    { type = "check", id = "bis.tipFull", keys = "BiS 悬停 详细 说明 强度 口径 点击 提示 tooltip detail",
      text = function() return L("BiS 页 / 前 5 悬停显示详细说明（强度分、排名口径、点击操作）", "BiS page / top 5 hover: show details (score, ranking notes, click actions)") end,
      get = function() return ns.db.ui and ns.db.ui.bisTipFull == true or false end, set = function(v) ns.db.ui = ns.db.ui or {}; ns.db.ui.bisTipFull = v and true or nil end },
    { type = "check", id = "bis.on", text = function() return L("显示角标（悬停看来源，点击指引获取）", "Show icons (hover for source, click for directions)") end,
      get = function() return ns.BisCorner.Enabled() end, set = function(v) ns.BisCorner.SetEnabled(v) end },
    { type = "label", id = "bis.posLabel", w = 50, avail = function() return ns.BisCorner.SetPos ~= nil end, text = function() return L("位置：", "Position:") end },
}
for i = 1, 4 do
    bisItems[#bisItems + 1] = { type = "check", radio = true, inline = true, id = "bis.pos" .. i, step = 92,
        avail = function() return ns.BisCorner.SetPos ~= nil and ns.BisCorner.POS and ns.BisCorner.POS[i] ~= nil end,
        text = function() return ns.BisCorner.PosName(ns.BisCorner.POS[i]) end,
        get = function() return ns.BisCorner.Pos() == ns.BisCorner.POS[i] end, set = function() ns.BisCorner.SetPos(ns.BisCorner.POS[i]) end }
end
bisItems[#bisItems + 1] = { type = "note", inline = true, avail = function() return ns.BisCorner.SetPos ~= nil end, text = function() return L("角标上 Alt + 点击也能换", "or Alt-click an icon") end }
-- 12-15 用户截图（EllesmereUI 换皮）格子太挤：「已穿推荐件」的绿勾可关（BisCorner.lua BC.CheckOn，默认开）
bisItems[#bisItems + 1] = { type = "check", id = "bis.check", avail = function() return ns.BisCorner.SetCheckOn ~= nil and ns.BisCorner.Enabled() end,
    text = function() return L("已经穿着推荐件的格子也打绿勾", "Green tick on slots already wearing the pick") end,
    get = function() return ns.BisCorner.CheckOn() end, set = function(v) ns.BisCorner.SetCheckOn(v) end }
ns.RegisterSettings({ key = "bis", order = 40, page = "gear", avail = function() return ns.BisCorner ~= nil end,
    title = function() return L("装备角标（角色面板装备格上的推荐装备小图标）", "BiS corner icons (character panel)") end, short = function() return L("装备角标", "BiS icons") end,
    items = bisItems })
ns.RegisterSettings({ key = "ilvl", order = 45, page = "gear", avail = function() return ns.ItemLevel ~= nil end,
    title = function() return L("装等", "Item level") end, short = function() return L("装等", "Item level") end,
    items = {
        { type = "check", id = "ilvl.on", text = function() return L("显示装等（鼠标提示 / 角色面板每格 + 平均装等 / 背包）", "Show item levels (tooltips, character panel + average, bags)") end,
          get = function() return ns.ItemLevel.Enabled() end, set = function(v) ns.ItemLevel.SetOn(v) end },
        -- 12-15 用户截图（EllesmereUI 换皮）每格装等画了两遍：角色面板格子上的装等三档（ItemLevel.lua IL.SlotMode）
        { type = "label", id = "ilvl.slotLabel", w = 90, avail = function() return ns.ItemLevel.SetSlotMode ~= nil and ns.ItemLevel.Enabled() end, text = function() return L("装备格装等：", "Slot item level:") end },
    } })
do
    local names = { auto = function() return L("自动（别的界面画了就不画）", "Auto (skip if another UI shows it)") end,
        on = function() return L("总是显示", "Always") end, off = function() return L("不显示", "Never") end }
    for _, m in ipairs({ "auto", "on", "off" }) do   -- ⛔ 和 ItemLevel.lua IL.SLOT_MODES 一致（ItemLevel.lua 晚于本文件加载，这里只能懒取 ns.ItemLevel）
        ns.AddSettingItem("ilvl", { type = "check", radio = true, inline = true, id = "ilvl.slot." .. m, minW = 40, gap = 8,
            avail = function() return ns.ItemLevel.SetSlotMode ~= nil and ns.ItemLevel.Enabled() end, keys = "装等 装备格 重复 EllesmereUI item level slot",
            text = names[m], get = function() return ns.ItemLevel.SlotMode() == m end, set = function() ns.ItemLevel.SetSlotMode(m) end })
    end
end

-- ---------- 专业（11-14 起左栏独立一级） ----------
ns.RegisterSettings({ key = "reagent", order = 50, page = "prof", avail = function() return ns.ReagentSrcTip ~= nil end,
    title = function() return L("材料来源提示", "Material sources") end, short = function() return L("材料来源", "Materials") end,
    items = {
        { type = "check", id = "reagent.on", text = function() return L("材料鼠标提示写从哪来（采集点 / 剥皮地区 / 掉落的怪 / 商人）", "Show where crafting materials come from in tooltips") end,
          get = function() return ns.ReagentSrcTip.Enabled() end, set = function(v) ns.ReagentSrcTip.SetOn(v) end },
        -- 11-23 玩家截图「GI: 剥皮需要 1 技能（你现在 66）」「这行信息怎么关掉」
        ns.Prof and { type = "check", id = "prof.skinTip", text = function() return L("可剥皮的怪：提示剥皮要几级技能", "Skinning skill on skinnable mobs") end, get = ns.Prof.SkinTipOn, set = ns.Prof.SkinTipOn } or nil,   -- 最后一项：Prof.lua 没加载（离线测试）= 不登记
    } })

-- ---------- 职业 → 天赋 ----------
ns.RegisterSettings({ key = "trainnow", order = 55, page = "talent", avail = function() return ns.TrainNow ~= nil or (ns.Trainers ~= nil and ns.Trainers.Go ~= nil) end,
    title = function() return L("技能与训练师", "Skills & trainers") end, short = function() return L("训练师", "Trainer") end,
    items = {
        { type = "check", id = "trainnow.remind", avail = function() return ns.TrainNow ~= nil end,
          text = function() return L("进有职业训练师的城镇时，提醒这一级能学的技能", "Remind me of trainable spells when I enter a town with my class trainer") end,
          get = function() return ns.TrainNow.RemindOn() end, set = function(v) ns.TrainNow.SetRemindOn(v) end },
        -- 11-14 低等级技能提醒（LowRank.lua，HOLD）：没进包时不出
        { type = "check", id = "trainnow.lowrank", avail = function() return ns.LowRank ~= nil end,
          text = function() return L("我放了低等级技能（已经学会更高级）时，在聊天框提醒我", "Tell me in chat when I cast a lower rank than I know") end,
          get = function() return ns.LowRank.On() end, set = function(v) ns.LowRank.SetOn(v) end },
        { type = "check", id = "trainnow.lowrankW", avail = function() return ns.LowRank ~= nil end,
          text = function() return L("队友放了低等级技能时，自动私聊提醒对方去训练师学（每人每个技能只提醒一次；默认关）", "Auto-whisper teammates who cast outdated ranks (once per spell; off by default)") end,
          get = function() return ns.LowRank.WhisperOn() end, set = function(v) ns.LowRank.SetWhisper(v) end },
        { type = "check", id = "trainnow.lowrankP", avail = function() return ns.LowRank ~= nil end,
          text = function() return L("队友放了低等级技能时，自动在小队 / 团队频道点名提醒（队里所有人都看得到；默认关）", "Auto call-out of outdated ranks in party / raid chat (everyone sees it; off by default)") end,
          get = function() return ns.LowRank.PartyOn() end, set = function(v) ns.LowRank.SetParty(v) end },
        { type = "edit", id = "trainnow.lowrankTag", tag = "whisper", avail = function() return ns.LowRank ~= nil and ns.LowRank.Tag ~= nil end,
          text = function() return L("私聊 / 点名的前缀（清空 = 不带）：", "Prefix for whispers / call-outs (empty = none):") end,
          get = function() return ns.LowRank.Tag() end, set = function(v) ns.LowRank.SetTag(v or "") end },
        { type = "button", id = "trainnow.go", w = 160, avail = function() return ns.Trainers ~= nil and ns.Trainers.Go ~= nil end,
          text = function() return L("找最近的职业训练师", "Nearest class trainer") end, click = function() ns.Trainers.Go() end },
    } })

-- ---------- 职业 → 弹药商（猎人）----------
-- 11-13 重构第 4 期：弹药提醒 / 冷却管理器键位 / 手法钉板在按需加载的 _Class 里 —— 没加载时设置项照常出（按「包里有没有这个文件」），
--   读开关直接读存档（同一个键），改开关才加载 _Class 再调真函数（战斗中排到脱战后）
local classHas = ns._ClassHas
local classDo = ns._ClassDo   -- Features.lua
local function ammoDB() return (ns.db and type(ns.db.ammoRemind) == "table") and ns.db.ammoRemind or {} end
local AMMO_DEF = { warn = 400, urgent = 150, full = 1000 }   -- ⛔ 和 AmmoRemind.lua 的 R.DEF 一致（没加载时说明文字用）
ns.RegisterSettings({ key = "ammo", order = 58, page = "ammo", avail = function() return classHas("AmmoRemind.lua", "AmmoRemind") and ns.MyClass ~= nil and ns.MyClass() == "Hunter" end,
    title = function() return L("箭 / 子弹提醒", "Ammo reminder") end, short = function() return L("弹药提醒", "Ammo") end,
    items = {
        { type = "check", id = "ammo.on", text = function() return L("箭 / 子弹快没了提醒（浮动图标 + 聊天框；商人那里一键补满）", "Ammo running-low reminder (icon + chat; one-click top-up at vendors)") end,
          get = function() return ns.db ~= nil and ammoDB().on ~= false end, set = function(v) classDo("AmmoRemind", function(AR) AR.SetOn(v) end) end },
        { type = "check", id = "ammo.sound", x = 520, inline = true, text = function() return L("提醒音效", "Sound") end,
          get = function() return ammoDB().sound == true end, set = function(v) ns.db.ammoRemind = ns.db.ammoRemind or {}; ns.db.ammoRemind.sound = v and true or nil end },
        { type = "check", id = "ammo.always", indent = 18, text = function() return L("常驻显示弹药图标（剩余发数 + 最多能买多少）", "Always show ammo icon") end,
          get = function() return ammoDB().always == true end, set = function(v) classDo("AmmoRemind", function(AR) AR.SetAlways(v) end) end },
        { type = "note", indent = 26, text = function()
              local function get(k) return tonumber(ammoDB()[k]) or AMMO_DEF[k] end
              return string.format(L("少于 %d 发黄、少于 %d 发红，商人那里补到 %d 发；改：/gi ammo warn 400 · urgent 150 · full 1000", "Warn < %d, urgent < %d, top up to %d; change: /gi ammo warn 400 / urgent 150 / full 1000"),
                  get("warn"), get("urgent"), get("full"))
          end },
    } })

-- ---------- 职业 → 一键祝福（圣骑士；11-14 PallyBless.lua，HOLD：没进包时不出）----------
--   读开关直接读存档 ns.db.pally（同一个键，⛔ 和 PallyBless.lua 的 PB.FloatOn / GreaterOn / AllKings 一致），改开关才加载 _Class
local function pallyDB() return (ns.db and type(ns.db.pally) == "table") and ns.db.pally or {} end
local function pallySet(k, v)   -- v = 默认值时存 nil
    if not ns.db then return end
    if type(ns.db.pally) ~= "table" then ns.db.pally = {} end
    ns.db.pally[k] = v
    classDo("PallyBless", function(PB) PB.Refresh() end)
end
ns.RegisterSettings({ key = "pally", order = 58.5, page = "pally", avail = function() return classHas("PallyBless.lua", "PallyBless") and ns.MyClass ~= nil and ns.MyClass() == "Paladin" end,
    title = function() return L("一键祝福", "One-click blessings") end, short = function() return L("祝福", "Blessings") end,
    items = {
        { type = "check", id = "pally.page", text = function() return L("在「职业」里显示「一键祝福」页", "Show the Blessings page under Class") end,
          get = function() return pallyDB().page ~= false end, set = function(v) if v then pallySet("page", nil) else pallySet("page", false) end end },
        { type = "check", id = "pally.float", text = function() return L("组队时显示一键祝福悬浮按钮（可拖动；页上「设置快捷键」可绑一个键）", "Show the floating blessing button in groups (drag to move; bind a key on the page)") end,
          get = function() return pallyDB().float ~= false end, set = function(v) if v then pallySet("float", nil) else pallySet("float", false) end end },
        -- 11-15 圣骑士光环没开提醒（AuraRemind.lua，HOLD：没进包时不出）；读开关直接读存档 ns.db.auraRemind.on（⛔ 和 AR.On 一致），改开关才加载 _Class
        { type = "check", id = "pally.aura", avail = function() return classHas("AuraRemind.lua", "AuraRemind") end,
          text = function() return L("圣骑士光环没开时提醒（屏幕上出小条 + 一键开光环按钮；/gi 光环）", "Remind me when no paladin aura is on (bar + one-click button; /gi aura)") end,
          get = function() return not (ns.db and type(ns.db.auraRemind) == "table" and ns.db.auraRemind.on == false) end,
          set = function(v)
              if not ns.db then return end
              if type(ns.db.auraRemind) ~= "table" then ns.db.auraRemind = {} end
              if v then ns.db.auraRemind.on = nil else ns.db.auraRemind.on = false end
              classDo("AuraRemind", function(AR) AR.SetOn(v) end)
          end },
        { type = "head", id = "pally.assignHead", text = function() return L("默认分配", "Default assignment") end },
        { type = "note", indent = 8, h = 34, text = function() return L("战士 / 盗贼 = 力量；法师 / 术士 / 牧师 / 猎人 = 智慧；德鲁伊 / 圣骑士 / 萨满 = 智慧（页上点职业格可换，右键名字单独指定）",
              "Warrior / Rogue = Might; Mage / Warlock / Priest / Hunter = Wisdom; Druid / Paladin / Shaman = Wisdom (change per class on the page)") end },
        { type = "check", id = "pally.allKings", text = function() return L("学会王者祝福后全给王者", "Give everyone Kings once learned") end,
          get = function() return pallyDB().allKings == true end, set = function(v) pallySet("allKings", v and true or nil) end },
        { type = "check", id = "pally.greater", text = function() return L("52 级起用强效祝福（一次给队里整个职业，要学会 + 背包有王者印记；用不了时改单体并提示原因）", "Use Greater blessings (level 52+, whole class in your group; needs the spell + Symbol of Kings, otherwise single with a reason)") end,
          get = function() return pallyDB().greater ~= false end, set = function(v) if v then pallySet("greater", nil) else pallySet("greater", false) end end },
        { type = "button", id = "pally.reset", w = 140, text = function() return L("恢复默认分配", "Reset assignments") end,
          click = function() if ns.db and type(ns.db.pally) == "table" then ns.db.pally.by, ns.db.pally.who, ns.db.pally.allKings = nil, nil, nil end; classDo("PallyBless", function(PB) PB.ResetAssign() end) end },
    } })

-- ---------- 升级 → 经验加成：帐篷蹭露营 ----------
local function CP() return ns.Camp end
-- 12-09 GI-444 省内存：camp 下「勾上 = true、取消 = nil」的几项共用一对读写（原来每项各一对函数，内核超预算）
local function flag(k, it)
    it.type, it.indent, it.id = "check", 18, it.id or ("camp." .. k)
    it.get = function() return CP().DB()[k] == true end
    it.set = function(v) CP().DB()[k] = v or nil end
    return it
end
ns.RegisterSettings({ key = "camp", order = 60, page = "xp", avail = function() return ns.Camp ~= nil and ns.Camp.Enabled ~= nil end,
    title = function() return L("帐篷蹭露营", "Tent sharing") end, short = function() return L("帐篷", "Tent") end,
    items = {
        { type = "check", id = "camp.on", text = function() return L("指到别人的帐篷时弹窗问要不要密他求组蹭露营", "Offer to whisper the owner when you mouse over someone's tent") end,
          get = function() return CP().Enabled() end, set = function(v) CP().SetOn(v) end },
        { type = "note", indent = 18, text = function() local w = CP().BlockWhy and CP().BlockWhy(); return w and ("|cffff9933" .. L("当前不会自动弹：", "Currently blocked: ") .. w .. "|r") or L("状态正常：指到别人的帐篷即弹窗", "Active: hovering another player's tent pops up") end },
        -- 11-24 GI-347「满级角色能不能就别弹了」：满级默认不弹；12-07 用户「只要有开关就行」：「只按 Ctrl 才弹」去掉
        -- 12-09 GI-444 玩家要回「按 Ctrl 才弹」→ 用户：恢复，新存档键 ctrlOnly、默认关（老键 ctrl 不读）；文字写明勾上后不按 Ctrl 不弹
        flag("ctrlOnly", { keys = "Ctrl 帐篷 弹窗", text = function() return L("只在按住 Ctrl 指帐篷时才弹窗（勾上后不按 Ctrl 不会弹）", "Only with Ctrl held over a tent") end }),
        flag("maxLv", { text = function() return L("满级（60 级）也弹（默认满级不弹）", "Also at max level (60)") end }),
        -- 11-16 GI-282 → 12-15 GI-455 无限客户端拦 /who：改成进队后提醒主人不在同图；/gi camp zone on|off 同一个开关
        { type = "check", id = "camp.zoneCheck", indent = 18, text = function() return L("进队后提醒主人不在同一张地图（拿不到 20% 经验加成）", "Warn if the owner is in another zone after joining (no 20% XP bonus)") end,
          get = function() return CP().DB().zoneCheck ~= false end, set = function(v) if v then CP().DB().zoneCheck = nil else CP().DB().zoneCheck = false end end },
        -- 11-10 用户「主动发私聊就行，申请加入功能放到设置，默认关闭」；12-21 GI-483 补充解卡提示
        flag("reqJoin", { text = function() return L("求组时同时发系统入队申请（对方不回应时会自动清旧申请，也可输 /gi camp clear）", "Also send a system join request (/gi camp clear if stuck)") end }),
        -- 12-03 GI-413：强化休息（1 小时拿不到帐篷经验）结束时提醒；默认开，跟上面「弹窗」开关无关
        { type = "check", id = "camp.ready", text = function() return L("强化休息冷却好了提醒我（屏幕中间 + 提示音）", "Tell me when Empowered Rest is over (tents give XP again)") end,
          get = function() return CP().DB().ready ~= false end, set = function(v) if v then CP().DB().ready = nil else CP().DB().ready = false end end },
        { type = "label", id = "camp.reqLabel", h = 26, text = function() return L("别人申请加入我的队伍时：", "When others ask to join my group:") end },
        flag("reqAcceptSolo", { id = "camp.acceptSolo", text = function() return L("单人（没组队）时自动同意", "Auto-accept when solo") end }),
        flag("reqDecline", { id = "camp.decline", text = function() return L("自动拒绝来蹭露营的（对方密语提到帐篷 / 露营，或用本插件申请的）", "Decline tent requests (they whispered about a tent, or asked via this addon)") end }),
        -- 12-15 用户「自动发言改成默认关」：离队自动私聊感谢主人，默认关（存 camp.thank = true，同 /gi camp thank on|off）
        flag("thank", { keys = "感谢 道谢 帐篷 离队", text = function() return L("蹭完帐篷离队时自动私聊感谢主人（默认关）", "Auto-whisper thanks to the tent owner when leaving (off by default)") end }),
        -- 12-30 GI-521「怎么关闭30Y喊话」：蹭帐篷辛苦费进设置页 + 支持搜索「30Y / 辛苦费 / 出价 / 喊话」，右键直接切回不出价
        { type = "button", id = "camp.pay", w = 260, dyn = true, rclick = true, keys = "30Y 50Y 1G 辛苦费 出价 喊话",
          text = function() local v = tonumber(CP().DB().pay); return L("蹭帐篷辛苦费：", "Tent tip: ") .. (v and v > 0 and ((v >= 10000 and (v / 10000 .. "G") or (v / 100 .. "Y")) .. L("（右键关闭）", " (R-click off)")) or L("不出价", "No tip")) end,
          click = function(_, b) local d = CP().DB(); local v = tonumber(d.pay); d.pay = (b ~= "RightButton") and ((not v and 3000) or (v == 3000 and 5000) or (v == 5000 and 10000) or nil) or nil; if CP().pop and CP().pop.pay then CP().pop.pay:SetText(d.pay and (L("给 ", "Tip ") .. (d.pay >= 10000 and (d.pay / 10000 .. "G") or (d.pay / 100 .. "Y"))) or L("不出价", "No tip")) end end },
        -- 11-09 GI-212「蹭帐篷自己设置密聊内容」：存 camp.msg / camp.thankMsg（和 /gi camp msg、/gi camp thanks 同一份）
        { type = "edit", id = "camp.msg", tag = "whisper", text = function() return L("蹭帐篷求组：", "Tent ask:") end,
          get = function() return CP().DB().msg end, set = function(v) CP().DB().msg = v end },
        { type = "edit", id = "camp.thankMsg", tag = "whisper", text = function() return L("蹭完帐篷感谢：", "Tent thanks:") end,
          get = function() return CP().DB().thankMsg end, set = function(v) CP().DB().thankMsg = v end },
        { type = "note", tag = "whisper", indent = 28, text = function() return L("留空 = 用插件默认话术（每次随机一句）；改完按回车保存", "Leave empty for the default; press Enter to save") end },
    } })

-- ---------- 升级 → 经验加成：检查 ----------
local function XC() return ns.XpCheck end
local xpItems = {
    { type = "check", id = "xp.on", text = function() return L("开启（有没有、还剩多久、缺了怎么补）", "On (what you have, time left, how to get the rest)") end,
      get = function() return XC().Enabled() end, set = function(v) XC().Set("on", v) end },
    { type = "check", id = "xp.win", text = function() return L("显示提醒条（平时隐藏，快没了浮出来、再近一点高亮）", "Show the reminder bar (hidden until a bonus is ending)") end,
      get = function() return XC().DB().win ~= false end, set = function(v) XC().Set("win", v) end },
    { type = "check", id = "xp.always", inline = true, x = 380, text = function() return L("生效中也半透明显示", "Always show (faded)") end,
      get = function() return XC().DB().always == true end, set = function(v) XC().Set("always", v) end },
    { type = "check", id = "xp.warn", text = function() return L("聊天框提醒（浮出来 / 高亮 / 掉了各一次）", "Chat alerts (ending / urgent / ended)") end,
      get = function() return XC().DB().warn ~= false end, set = function(v) XC().Set("warn", v) end },
    { type = "check", id = "xp.sound", inline = true, x = 380, text = function() return L("提醒音效", "Alert sound") end,
      get = function() return XC().DB().sound == true end, set = function(v) XC().Set("sound", v) end },
    -- GI-225「提醒条可以移动」：平时没东西可拖 → 点「移动提醒条」五项全摆出来拖，再点锁定
    { type = "button", id = "xp.move", dyn = true, text = function() return (XC() and XC().moving) and L("锁定位置", "Lock position") or L("移动提醒条", "Move reminder bar") end,
      click = function() XC().SetMoving(not XC().moving) end },
    { type = "button", id = "xp.reset", inline = true, w = 90, text = function() return L("重置位置", "Reset position") end, click = function() XC().ResetPos() end },
    { type = "note", inline = true, text = function() return L("提醒条出来时也能直接按住拖", "You can also just drag the bar when it shows") end },
    { type = "label", id = "xp.checkLabel", w = 60, text = function() return L("查哪些：", "Check:") end },
}
-- 11-17 加第 6 项「药剂/武器油」：一行 6 个放不下 640 宽 → 第 5 个起换一行（缩进对齐「查哪些：」后面）；同日第 7 项「经验药剂/活动」
local function xpStep() return ns.zh and 104 or 112 end
for i = 1, 8 do
    xpItems[#xpItems + 1] = { type = "check", inline = i ~= 5 or nil, indent = (i == 5) and 60 or nil, id = "xp.item" .. i, step = xpStep,
        avail = function() return XC().KEYS and XC().KEYS[i] ~= nil end,
        text = function() local t = XC().TITLE[XC().KEYS[i]]; return ns.L(t[1], t[2]) end,
        get = function() return XC().ItemOn(XC().KEYS[i]) end, set = function(v) XC().SetItem(XC().KEYS[i], v) end }
end
-- 12-01 缺木柴提醒（不在 KEYS 里，单独一行；默认开）
xpItems[#xpItems + 1] = { type = "check", id = "xp.wood", avail = function() return XC().NeedWood ~= nil end,
    text = function() return L("缺木柴提醒（有帐篷、学了烹饪，包里没营火工具包也没木柴）", "No-wood reminder (tent + Cooking, no campfire kit or wood)") end,
    get = function() return XC().ItemOn("wood") end, set = function(v) XC().SetItem("wood", v) end }
ns.RegisterSettings({ key = "xp", order = 70, page = "xp", avail = function() return ns.XpCheck ~= nil end,
    title = function() return L("经验加成检查（帐篷 / 营火 / 睡袋 / 经验食物 / 经验药剂·活动 / 药剂 / 磨刀石武器油 / 休息经验）", "XP bonus check (tent / fire / bag / food / XP potion & events / elixir / stone & oil / rested)") end, short = function() return L("经验加成", "XP check") end,
    items = xpItems })

-- ---------- 升级 → 升级规划：两扇小窗 ----------
ns.RegisterSettings({ key = "plan", order = 75, page = "plan",
    avail = function() return (ns.SetLevelingShown ~= nil and ns.LevelingShown ~= nil) or (ns.SideChains ~= nil and ns.SideChains.TrackerEnabled ~= nil) end,
    title = function() return L("升级指引 / 任务线追踪", "Leveling guide / quest line tracker") end, short = function() return L("升级指引", "Guide") end,
    items = {
        -- 11-12 玩家「升级指引关闭后怎么再开启」（只对当前角色）
        { type = "check", id = "plan.leveling", avail = function() return ns.SetLevelingShown ~= nil and ns.LevelingShown ~= nil end,
          text = function() return L("升级指引小窗（推荐地图 / 地下城 / 任务线，满 60 级前登录自动显示）", "Leveling guide window (shown on login until level 60)") end,
          get = function() return ns.LevelingShown() end, set = function(v) ns.SetLevelingShown(v) end },
        -- 11-07 用户「睡袋加一个全追踪的窗口吧，14级开始一直到做完」
        { type = "check", id = "plan.chain", avail = function() return ns.SideChains ~= nil and ns.SideChains.TrackerEnabled ~= nil end,
          text = function() return L("睡袋任务线追踪窗（14 级起钉在屏幕上显示当前第几步，做完自动消失）", "Sleeping bag quest line tracker (pinned from level 14 until done)") end,
          get = function() local SCh = ns.SideChains; return SCh.TrackerAllOn and SCh.TrackerAllOn() or SCh.TrackerEnabled() end,
          set = function(v) ns.SideChains.SetTrackerEnabled(v) end },
    } })

-- ---------- 职业 → 键位 ----------
ns.RegisterSettings({ key = "keys", order = 80, page = "keys", avail = function() return classHas("KeysCdm.lua", "KeysCdm") end,
    title = function() return L("键位", "Keys") end, short = function() return L("键位", "Keys") end,
    items = {
        { type = "check", id = "keys.cdm", text = function() return L("官方冷却管理器图标上显示快捷键", "Show keybinds on the Cooldown Manager") end,
          get = function() return not (ns.db and ns.db.ui and ns.db.ui.cdmKeys == false) end,   -- = KeysCdm.lua 的 KC.Enabled（默认开）
          set = function(v) classDo("KeysCdm", function(KC) KC.SetEnabled(v) end) end },
    } })

-- ---------- 职业 → 手法 / 右侧位面：开关本来就画在那一页上，这里只进索引（jumpOnly）----------
ns.RegisterSettings({ key = "rot", order = 82, page = "rot", jumpOnly = true, avail = function() return classHas("KeysRot.lua", "KeysRot") end,
    title = function() return L("手法（钉板 / 决策 HUD）", "Rotation (board / HUD)") end, short = function() return L("手法", "Rotation") end,
    items = {
        { type = "check", id = "rot.board", text = function() return L("屏幕上显示 GI 循环助手（钉板）", "Show the GI rotation helper on screen") end },
        { type = "check", id = "rot.hud", text = function() return L("钉板下挂决策 HUD（训练模式）", "Decision HUD under the helper (training)") end },
        { type = "check", id = "rot.share", text = function() return L("贡献我的施法频率（匿名，用来做「顶尖手法 · 公测版」）", "Share my cast frequency (anonymous, builds the beta rotation)") end },
    } })
ns.RegisterSettings({ key = "layer", order = 84, page = "layer", jumpOnly = true, avail = function() return ns.Layer ~= nil or ns.LayerGuild ~= nil end,
    title = function() return L("位面", "Layers") end, short = function() return L("位面", "Layers") end,
    items = {
        { type = "check", id = "layer.on", text = function() return L("开启位面识别（关了就不扫描、不发布）", "Layer detection on (off = no scanning, no broadcasting)") end },
        { type = "check", id = "layer.helper", text = function() return L("我愿意帮公会会员换层", "Help guildmates switch layers") end },
        { type = "check", id = "layer.autoHelp", text = function() return L("换层求助自动拉（没组队时，公会会员和同图插件用户都直接拉）", "Auto-invite layer requests when solo") end },
        -- 11-22 autoLeave 还是 nil（没问过）时显示没勾：说明写清楚，不是「不退」
        { type = "check", id = "layer.autoLeave", text = function() return L("换过去后自动退队（没设过的：第一次换成后问你）", "Leave the group after the move (unset = asked once)") end },
        { type = "check", id = "layer.autoAccept", text = function() return L("会长 / 官员的组队邀请自动接受", "Auto-accept leader / officer invites") end },
        -- 12-08 用户「位面切换都要弹确认接受进组」「默认弹，可以自动接收设置」：默认关 = 暴雪邀请框自己点「接受」
        { type = "check", id = "layer.hopAccept", text = function() return L("换层邀请自动接受（关掉 = 弹邀请框自己点接受）", "Auto-accept layer-hop invites (off = click Accept yourself)") end },
        { type = "check", id = "layer.pub", text = function() return L("加入公共频道（关了只和公会会员互通）", "Join public channel (off = guild only)") end },
        { type = "check", id = "layer.recipPrio", text = function() return L("帮人多的人求助优先（帮过你的 / 近 7 天帮过别人的先拉，从不帮人的晚 5 秒）", "Prioritize requests from players who help others") end },
        { type = "check", id = "layer.rcPop", text = function() return L("帮人多的人没人拉时，弹框请我回报（我没开帮忙、但最近被别人拉过）", "Ask me to return the favor when a frequent helper is stuck") end },
    } })

-- ---------- 组队 → 法师吃喝（决定 4：开关只在组队抽屉第三个子页签里；索引只列名字能跳转）----------
--   文字和 MageWater.lua 的 OPT_ROWS 一致（gi_forever_ui_refactor_p2_test.py 核对两边一字不差）
local function hasGroupMod() return mod("group") or (ns.ModuleLoaded and ns.ModuleLoaded("group")) end
ns.RegisterSettings({ key = "mage", order = 86, drawer = "mage", jumpOnly = true, avail = hasGroupMod,
    title = function() return L("法师吃喝（找法师要水 / 法师发水）", "Mage food & water") end, short = function() return L("法师吃喝", "Mage food") end,
    items = {
        { type = "check", id = "mage.on", text = function() return L("总开关（和组队页「法师吃喝」按钮是同一个）", "Master switch (same as the Mage food button)") end },
        { type = "head", id = "mage.headAsk", text = function() return L("不是法师：帮你要", "Not a mage: ask for it") end },
        { type = "check", id = "mage.askTrade", text = function() return L("副本里跟法师开交易时，私聊他要", "Whisper the mage when you open a trade (in dungeons)") end },
        { type = "check", id = "mage.askAuto", keys = "30Y 喊话 要水", text = function() return L("进副本 / 队伍满 5 人时自动要（队里有法师、背包不到一组才要）", "Ask automatically on entering a dungeon / full party (only if you're short)") end },
        { type = "check", id = "mage.askParty", keys = "30Y 喊话", text = function() return L("自动要改发队伍频道（默认私聊法师）", "Ask in party chat instead of whispering") end },
        { type = "check", id = "mage.thank", text = function() return L("法师给了水 / 面包、交易完成后自动私聊道谢（默认关）", "Whisper thanks after a mage trades you food / water (off by default)") end },
        { type = "check", id = "mage.fieldAsk", text = function() return L("野外 / 主城碰到法师、背包水不够时弹框问要不要密他（点了才发）", "Pop a prompt when a mage is nearby and you're low on water (only sends if you click)") end },
        { type = "button", id = "mage.pay", keys = "30Y 50Y 1G 出价 喊话 要水 不出价", text = function() return L("要水出价", "Offer gold") end },
        { type = "head", id = "mage.headGive", text = function() return L("是法师：帮你发", "Mage: hand it out") end },
        { type = "check", id = "mage.reply", text = function() return L("队友要水时自动回一句", "Auto-reply when a party member asks") end },
        { type = "check", id = "mage.giveBtn", text = function() return L("交易窗下面出「一键放入」按钮", "Show a one-click \"put in\" button under the trade window") end },
        { type = "check", id = "mage.bar", text = function() return L("有人要时弹提醒条（带造水 / 造食按钮）", "Pop a request bar (with Conjure buttons) when someone asks") end },
        { type = "edit", id = "mage.whisper", tag = "whisper", text = function() return L("法师给水后道谢：", "Thanks to mage:") end },
    } })

-- ---------- 公会 → 公会设置（齿轮）：聊天里显示等级 / 升级播报 / 邀请入会 / 野外 PvP 通报 ----------
--   代码在内核（登录就要工作），界面在公会抽屉的齿轮里，也在「全部设置」索引里（不用加载公会子插件）
local function GCL()
    local g = ns.GuildChatLevel
    if g and g.Paused then return nil end   -- 10-25 0.5.5：公会频道等级暂停时开关不出
    return g
end
local function GWA() return GCL() ~= nil and GCL().WhisperOn ~= nil end   -- 密语 / 小队 / 查等级地点 三项共用（省两个闭包）
local function hasGCL() return GCL() ~= nil end
local function hasLS() return ns.LevelShare ~= nil end
local function hasPvp() return ns.PvPShout ~= nil end
local function pvpCdLbl() return L("最多多久报一次：", "At most once per:") end
local pvpCdAvail, pvpCdText = {}, {}
for ci = 1, 4 do
    pvpCdAvail[ci] = function() local c = ns.PvPShout and (ns.PvPShout.CD_CHOICES or { 300 }); return c ~= nil and c[ci] ~= nil end
    pvpCdText[ci] = function() local s = (ns.PvPShout.CD_CHOICES or { 300 })[ci]; return ns.L((s / 60) .. " 分钟", (s / 60) .. " min") end
end
local guildItems = {
    { type = "head", id = "guild.headChat", avail = hasGCL, text = function() return L("聊天里显示等级", "Levels in chat") end },
    { type = "check", id = "guild.chat", avail = hasGCL, text = function() return L("公会频道消息前显示说话人的当前等级", "Show the speaker's level in guild chat") end,
      get = function() return GCL().Enabled() end, set = function(v) GCL().SetEnabled(v) end },
    { type = "check", id = "guild.zone", indent = 20, avail = function() return GCL() ~= nil and GCL().ZoneEnabled ~= nil end,   -- 11-06 用户「这里可以加上地区吗」
      text = function() return L("等级后面再加上所在地区（[24·贫瘠之地]）", "Also show their zone ([24·Barrens])") end,
      get = function() return GCL().ZoneEnabled() end, set = function(v) GCL().SetZoneEnabled(v) end },
    -- 11-10 用户「密语和小队都带上…都可以在设置关闭」
    { type = "check", id = "guild.whisper", avail = GWA,
      text = L("密语消息前也显示对方等级（·地区）", "Also in whispers"),
      get = function() return GCL().WhisperOn() end, set = function(v) GCL().SetWhisperOn(v) end },
    -- 12-08 群友「怎么今天更新完不显示…等级和位置了」「我昨天试了下感觉很方便」→ 用户「加设置项」：1.12.5 起默认不挂的「[查等级地点]」在这里打开（存 ui.whoLink，_Group 的 WhisperInfo.lua 读）
    { type = "check", id = "guild.whoLink", indent = 20, avail = GWA,
      text = L("陌生人行尾挂可点的「[查等级地点]」", "Strangers: clickable [Level & zone]"),   -- 语言登录时就定了，直接存字串省闭包
      get = function() return (ns.db.ui or {}).whoLink == true end, set = function(v) ns.db.ui = ns.db.ui or {}; ns.db.ui.whoLink = v or nil end },
    { type = "check", id = "guild.party", avail = GWA,
      text = L("小队频道消息前也显示等级（·地区）", "Also in party chat"),   -- 12-08 这三项文字直接存字串（语言登录时就定了），省闭包给「[查等级地点]」腾内核内存
      get = function() return GCL().PartyOn() end, set = function(v) GCL().SetPartyOn(v) end },
    { type = "head", id = "guild.headShout", avail = function() return ns.LevelShare ~= nil or ns.LevelMute ~= nil end, text = function() return L("升级播报（发到公会频道，6 级起）", "Level-up shout (guild chat, from level 6)") end },
}
for i, m in ipairs({ { "off", function() return L("关", "Off") end }, { "ask", function() return L("每级弹框问（点了才发，默认）", "Ask each level (default)") end },
    { "five", function() return L("每 5 级自动发", "Auto every 5 levels") end }, { "milestone", function() return L("10·20·…·60 级自动发", "Auto at milestones") end } }) do
    local key = m[1]
    guildItems[#guildItems + 1] = { type = "check", radio = true, inline = i > 1, id = "guild.shout." .. key, avail = hasLS,
        text = m[2],
        get = function() return (ns.db.lvlShare or "ask") == key end, set = function() ns.LevelShare.SetMode(key) end }
end
-- 10-26 玩家「公会里全是各家插件升级提醒」
guildItems[#guildItems + 1] = { type = "check", id = "guild.mute", avail = function() return ns.LevelMute ~= nil end,
    text = function() return L("屏蔽别人的升级 / 入会欢迎播报（各家插件在公会 / 队伍里刷的「升到 N 级」「欢迎 XX 加入」）", "Hide other players' level-up / guild-welcome shouts (addon spam in guild / group chat)") end,
    get = function() return ns.LevelMute.Enabled() end, set = function(v) ns.LevelMute.SetEnabled(v) end }
-- 11-06 用户「这些都是设置，有设置，默认打开」
guildItems[#guildItems + 1] = { type = "check", id = "guild.invite", avail = function() return ns.InviteMenu ~= nil and ns.InviteMenu.Enabled ~= nil end,
    text = function() return L("右键玩家菜单里加「邀请入会」", "Add \"Invite to guild\" to the player right-click menu") end,
    get = function() return ns.InviteMenu.Enabled() end, set = function(v) ns.InviteMenu.SetEnabled(v) end }
-- 11-18 用户「加入公会优先展示我的，不要其他插件的」：装了露露工具箱才出；勾上 = 替你关掉它自己那一项（改的是它的设置，取消勾选就还原）
guildItems[#guildItems + 1] = { type = "check", id = "guild.inviteOnly", indent = 18,
    avail = function() return ns.InviteMenu ~= nil and ns.InviteMenu.RurutiaOn ~= nil and ns.InviteMenu.RurutiaOn() ~= nil end,
    text = function() return L("只留 GearInsight 的「邀请入会」（关掉露露工具箱自己那一项）", "Only GearInsight's \"Invite to guild\" (turn off RurutiaSuite's)") end,
    get = function() return ns.InviteMenu.RurutiaOn() == false end, set = function(v) ns.InviteMenu.SetRurutia(not v) end }
-- 11-15 用户「设置里加个开关」：右键法师「找他要水」（MageAskMenu.lua，HOLD；不在包里时这项不出）—— 和「邀请入会」都是右键菜单项，放一起
guildItems[#guildItems + 1] = { type = "check", id = "guild.mageAsk", avail = function() return ns.MageAskMenu ~= nil and ns.MageAskMenu.Enabled ~= nil end,
    text = function() return L("右键法师菜单里加「找他要水」（战士 / 盗贼是「找他要面包」）", "Add \"Ask for water\" to a mage's right-click menu") end,
    get = function() return ns.MageAskMenu.Enabled() end, set = function(v) ns.MageAskMenu.SetEnabled(v) end }
-- 11-18 用户截图「加上要BUFF」：右键能给我缺的 BUFF 的人「找他要BUFF（耐力）」（BuffAskMenu.lua，HOLD；不在包里时这项不出）—— 和「找他要水」放一起
guildItems[#guildItems + 1] = { type = "check", id = "guild.buffAsk", avail = function() return ns.BuffAskMenu ~= nil and ns.BuffAskMenu.Enabled ~= nil end,
    text = function() return L("右键能给你缺的 BUFF 的人（牧师 / 法师 / 德鲁伊 / 圣骑士），菜单里加「找他要BUFF」", "Add \"Ask for buffs\" to the right-click menu of players who can buff you") end,
    get = function() return ns.BuffAskMenu.Enabled() end, set = function(v) ns.BuffAskMenu.SetEnabled(v) end }
-- 11-06 野外荣誉击杀 / 被杀报公会；每项一个开关 + 「最多多久报一次」（1 / 5 / 10 / 30 分钟，默认 5）
guildItems[#guildItems + 1] = { type = "head", id = "guild.headPvp", avail = hasPvp, text = function() return L("野外通报（PvP / 帐篷）", "World alerts (PvP / tent)") end }
for _, r in ipairs({
    { "kill", function() return L("野外荣誉击杀弹炫耀框（公会 / 小队 / 团队，写出对方阵营 / 等级 / 种族 / 职业 / 名字和坐标）", "Offer to show off world honorable kills (guild / party / raid; victim's faction / level / race / class / name and map pin)") end },
    { "death", function() return L("野外被玩家击杀弹求助框（公会 / 小队 / 团队，写出对方阵营 / 等级 / 种族 / 职业 / 名字和坐标）", "Ask for help when killed by a player in the world (guild / party / raid; killer's faction / level / race / class / name and map pin)") end },
    -- 11-18 用户「加个公会内帐篷通报，跟荣誉击杀一个意思」：自己放帐篷时弹框问要不要通报（PvPShout.lua 末尾）
    { "tent", function() return L("自己放帐篷时弹框问要不要通报（公会 / 小队 / 团队，带坐标和地图标记）", "Offer to announce your tent (guild / party / raid, with location)") end },
}) do
    local kind = r[1]
    guildItems[#guildItems + 1] = { type = "check", id = "guild.pvp." .. kind, avail = hasPvp, h = 26,
        text = r[2],
        get = function() return ns.PvPShout.On(kind) end, set = function(v) ns.PvPShout.Set(kind, v) end }
    guildItems[#guildItems + 1] = { type = "label", id = "guild.pvp." .. kind .. ".cdLabel", indent = 18, w = 100, avail = hasPvp,
        text = pvpCdLbl }
    for ci, sec in ipairs({ 60, 300, 600, 1800 }) do
        guildItems[#guildItems + 1] = { type = "check", radio = true, inline = true, id = "guild.pvp." .. kind .. ".cd" .. sec,
            avail = pvpCdAvail[ci], minW = 40, gap = 10, text = pvpCdText[ci],
            get = function() return ns.PvPShout.GetCD(kind) == sec end,
            set = function() ns.PvPShout.SetCD(kind, sec) end }
    end
end
ns.RegisterSettings({ key = "guild", order = 90, drawer = "guild", mods = true,
    avail = function() return GCL() ~= nil or ns.LevelShare ~= nil or ns.LevelMute ~= nil or ns.InviteMenu ~= nil or ns.PvPShout ~= nil end,
    title = function() return L("公会", "Guild") end, short = function() return L("公会", "Guild") end,
    items = guildItems })

-- ---------- 组队 → 组队设置（齿轮）----------
local function QM() return ns.QM end
local function wdb() ns.db.whispers = ns.db.whispers or {}; return ns.db.whispers end
local function whisperItem(k, text, id)
    return { type = "edit", id = id, tag = "whisper", text = text,
        get = function() return ns.db.whispers and ns.db.whispers[k] end, set = function(v) wdb()[k] = v end }
end
local SAME_LV = L("（公会页同一开关）", " (same as Guild)")
local function sameLv(src, id) local t = copyItem(ITEMS[src], id); t.text = t.text .. SAME_LV; return t end
ns.RegisterSettings({ key = "group", order = 95, drawer = "group", mods = true,
    avail = hasGroupMod,
    title = function() return L("组队", "Group up") end, short = function() return L("组队", "Group up") end,
    items = {
        copyItem(groupLoadItem, "group.load"),   -- 10-18 组队默认登录就加载（性能页也有同一个开关）
        { type = "note", id = "group.notLoaded", avail = function() return not QM() end,
          text = function() return string.format(L("%s模块还没加载（默认不加载）：点右侧「%s」页签后，这里出现它的设置", "The %s module isn't loaded yet: open the %s tab on the right and its settings appear here"),
              L("组队", "Group up"), L("组队", "Group up")) end },
        { type = "check", id = "group.share", avail = function() return QM() ~= nil end,
          text = function() return L("和附近玩家共享任务进度（组队页「附近任务」靠它）", "Share quest progress with nearby players") end,
          get = function() return not (ns.db.qm and ns.db.qm.share == false) end, set = function(v) QM().SetSharing(v) end },
        -- 11-12 用户「到主城关闭任务组队功能 / 停止扫描」
        { type = "check", id = "group.cityPause", avail = function() return QM() ~= nil and QM().SetCityPause ~= nil end,
          text = function() return L("进主城暂停任务共享和身边玩家扫描，出城自动恢复（城里人多会卡）", "Pause quest sharing and nearby scanning in capitals (saves FPS)") end,
          get = function() return QM().CityPauseOn() end, set = function(v) QM().SetCityPause(v) end },
        -- 10-18 觉得卡的玩家能在这里关（组队抽屉「身边玩家」标题右边也有同一个勾）
        { type = "check", id = "group.autoPlates", avail = function() return QM() ~= nil and QM().AutoPlatesOn ~= nil end,
          text = function() return L("打开组队窗口时自动开友方姓名板（认出身边没装插件的人；觉得卡可以先关掉）", "Auto friendly nameplates while the group window is open (try off if it feels laggy)") end,
          get = function() return QM().AutoPlatesOn() end, set = function(v) QM().SetAutoPlates(v) end },
        { type = "check", id = "group.thanks", avail = function() return QM() ~= nil and QM().Thanks ~= nil end,
          text = function() return L("队伍解散后提示向队友道谢", "Offer to thank teammates when a group ends") end,
          get = function() return QM().Thanks.On() end, set = function(v) QM().Thanks.Set(v) end },
        { type = "check", id = "group.ffa", avail = function() return QM() ~= nil and QM().AutoFFAOn ~= nil and QM().SetAutoFFA ~= nil end,
          text = function() return L("用组队工具组的队自动改成自由拾取（副本里不改）", "Groups formed with Group up switch to free-for-all loot (not in dungeons)") end,
          get = function() return QM().AutoFFAOn() end, set = function(v) QM().SetAutoFFA(v) end },
        -- 12-09 群友孤岛找不到「组队显示等级和位置」（开关在 公会 页）→ 用户「组队里也放一份」：照抄公会那三项（同一 get / set / avail = 同一存档，两边勾一个另一边跟着变），文字后缀注明同一开关
        { type = "head", id = "group.headLv", avail = GWA, text = L("聊天里显示等级和地区", "Levels & zones in chat") },
        sameLv("guild.whisper", "group.lvWhisper"), sameLv("guild.whoLink", "group.whoLink"), sameLv("guild.party", "group.lvParty"),
        -- GI-210「各种自动私信内容编辑」：存 ns.db.whispers[key]，留空 = 插件默认话术
        whisperItem("qm", function() return L("邀请一起做任务：", "Quest invite:") end, "group.wQm"),
        whisperItem("thanks", function() return L("退队感谢队友：", "Thanks on leave:") end, "group.wThanks"),
        whisperItem("lfg", function() return L("申请活动后私信：", "After applying:") end, "group.wLfg"),
        { type = "note", tag = "whisper", indent = 28, text = function() return L("留空 = 用插件默认话术；可用 {任务} {职业} {活动} {等级} {人数}，申请私信还能用 {职责} {专精}；改完按回车保存",
              "Leave empty for the default; placeholders {任务} {职业} {活动} {等级} {人数} (apply also {职责} {专精}); press Enter to save") end },
        -- 12-14 群友东方云逸「密别人的时候不会说自己是什么，总有人回来问我是什么专精」：副本组队「申请」私聊带 专精职业 + 职责，默认开（关存 dchat.noRoleSpec）
        { type = "check", id = "group.roleSpec", avail = function() return ns.DungeonChat ~= nil end,
          text = function() return L("密语里带上我的职责和专精（副本组队点「申请」时，例：60级 防护战士（坦克）求组）", "Include my role & spec when applying (e.g. Lv60 Protection Warrior (Tank) LFG)") end,
          get = function() return not ns.DungeonChat.DB().noRoleSpec end, set = function(v) ns.DungeonChat.DB().noRoleSpec = (not v) or nil end },
    } })
