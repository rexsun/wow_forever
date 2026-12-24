-- 12-09 用户「Gearinsight增加团本页签，里面整和团队扫描功能，金团表格上传记录功能…还有战斗日志分析功能，暂时只有检查是否打开高级战斗日志，如果是团本弹出，可以永久关闭」
--   「团本」页签的内核桩（HOLD，和按需子插件 GearInsight_Forever_Raid 一起解除；HOLD = 这个文件不进包 = 没有这一格、不检查）
--   ① 12-09 用户「团本扔到右边」：主面板右侧页签（公会 / 组队 / 位面 / 团本 / 提BUG，排位面下面），左栏不出（hiddenTab，同 PageLayer.lua）；
--      页仍是占位页，第一次点开才 LoadAddOn，真页就地顶替（同 StatThrStub.lua）；页开着时页签金边高亮（W.SelectTab）
--   ② 设置 → 通用「团本」组：团队扫描 / 一键提醒 / 金团账本 / 发到团队 / 拾取列待拍 / 进团本查高级战斗日志 六个开关（常驻可搜；
--      团队扫描的细项在子插件加载时追加进同一组）。组也挂在团本页「本页设置」（alsoPage）
--   ③ 进世界 / 换区：在团本副本（GetInstanceInfo 第 2 个返回值 == "raid"）+「进团本自动记录 / 自动开高级日志」任一开着（默认开）→ 加载 _Raid 开录制（12-10，CombatLog.lua）；
--      有 12 小时内导入的排团名单且「上线提示」开着 → 加载 _Raid 盯上线（只本地提示）；
--      12-09 在团本副本 +「苍穹之怒监控」开着（默认开）→ 加载 _Raid（BossWarn.lua 自己按进出团本注册 UNIT_AURA）
--      12-09 在团本副本 +「真菌感染」开着（默认开）→ 同样加载 _Raid（FungalMark.lua：自动团队通知 + 自动标记，设置也在「团本」组，搜「真菌」）
--      12-09 在团本副本 +「死亡记录」开着（默认开）→ 加载 _Raid（DeathLog.lua 自己按进出团本注册 CLEU；桩本身不碰战斗日志事件）
--   ⛔ 内核卡上限：不建框体（借 BagStub.lua 的 ns._BagStubEv）、不用 OnUpdate、不碰战斗日志事件；排在 BagStub.lua / Settings.lua 后面
local _, ns = ...
local A = "GearInsight_Forever_Raid"
local ok, n, _, _, _, why = pcall((C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo or error, A)
-- 12-15 BUG（1.14.10）：网易DD 单文件夹包（gi_forever_pack.DD_FOLD）把 _Raid 的文件并进主插件 toc 末尾 → 游戏里查 _Raid 文件夹 = MISSING，
--   旧写法这里直接 return：「设置 → 团本」整组开关没登记、右侧「团本」页签没挂，_Raid 的 RaidPage.lua 自己登记的页没有占位可顶替 → 跑到左栏。
--   修法：认出「已并入主文件夹」也往下走（页签 / 设置 / 进团本检查和常规包一模一样），只是不再 LoadAddOn（文件登录就跑完了）。
--   认法：ns.Raid 已定义（_Raid 文件先于这里跑过）或主插件 toc 带 ## X-GIF-Channel: dd（dd_variant 加，同 Layer.lua / VerNotice.lua）。
--   ⛔ DD 包里 RaidStub.lua 和 _Raid 必须同进同出（两边 _hold.txt 一起解除），否则 DD 里会有占位页没真页
local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local folded = ns.Raid ~= nil or (meta ~= nil and select(2, pcall(meta, "GearInsight_Forever", "X-GIF-Channel")) == "dd")
if not ((folded or (ok and n and why ~= "MISSING")) and ns.RegisterPage) then return end
local function load()
    if ns.Raid == nil then ns.Raid = false; if not folded then pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, A) end end
    return ns.Raid
end
local IC = "Interface\\Icons\\INV_Misc_Head_Dragon_01"
local p = { key = "raid", order = 1.16, title = ns.L("团本", "Raids"), icon = IC, lazy = "raid", hiddenTab = true }
local function mark(on)
    local h, W = _G.GearInsightForeverMain, ns.W or _G.GIWidgets
    local b = h and rawget(h, "_giRaidTab")
    if b and W and W.SelectTab then pcall(W.SelectTab, b, on and true or false) end
end
local function hookFr(fr)
    if not fr or rawget(fr, "_giRaidMk") then return end
    fr._giRaidMk = true
    fr:HookScript("OnShow", function() mark(true) end)
    fr:HookScript("OnHide", function() mark(false) end)
end
local mine
mine = function(fr)
    hookFr(fr)
    load()
    if p.build ~= mine then return p.build(fr) end
    local fs = fr:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("CENTER", 0, 20); fs:SetWidth(520)
    fs:SetText(ns.L("这一页在「GearInsight_Forever_Raid」文件夹里，没能加载上：请重新安装插件，或在插件列表里把它勾上。",
        "This page lives in the GearInsight_Forever_Raid folder, which couldn't be loaded. Reinstall or enable it in the AddOns list."))
end
p.build = mine
p = ns.RegisterPage(p) or p
-- 右侧「团本」页签：主面板打开时（公会 / 组队占位、提BUG、位面页签都挂好之后）再挂，插到「提BUG」前面 = 位面下面
local function tab()
    local h, W = _G.GearInsightForeverMain, ns.W or _G.GIWidgets
    if not (h and W and W.SideTab) then return end
    if not rawget(h, "_giRaidTab") then
        local b = W.SideTab(h, ns.L("团本", "Raids"), IC, -80)
        h._giRaidTab = b
        local s, bug = rawget(h, "_giSide"), rawget(h, "_giBoardTab")
        for i = 1, #s - 1 do if s[i] == bug then table.remove(s); table.insert(s, i, b); break end end
        b:SetScript("OnClick", function()   -- 已经在团本页：别把面板关了（ToggleMain 同页 = 关）
            local m = _G.GearInsightForeverMain
            if not (m and m:IsShown() and ns.db and ns.db.ui and ns.db.ui.page == "raid") and ns.ToggleMain then ns.ToggleMain("raid") end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(ns.L("团本", "Raids"), 1, 0.82, 0)
            GameTooltip:AddLine(ns.L("团队扫描 · 金团账本 · 战斗日志检查", "Raid scan · gold run · combat log check"), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        if ns.LayoutSideTabs then pcall(ns.LayoutSideTabs, h) end
        if W.KeepSideTabsOnScreen then pcall(W.KeepSideTabsOnScreen, h) end
    end
    hookFr(p.frame)
    mark(p.frame and p.frame:IsShown() and h:IsShown())
end
local tog = ns.ToggleMain
if type(tog) == "function" then
    ns.ToggleMain = function(...)
        tog(...)
        pcall(tab)
    end
end
-- 存档：ns.db.raidScan（团队扫描，键同子插件 S.OPTS）· ns.db.goldRun（金团账本）· ns.db.raidCLog（战斗日志检查）；nil = 默认
local function T(k) local t = ns.db[k]; if type(t) ~= "table" then t = {}; ns.db[k] = t end; return t end
local function c(id, tk, k, def, cn, en, kw, ind)
    local function f(v)
        local t = T(tk)
        if v == nil then if t[k] == nil then return def end; return t[k] and true or false end
        t[k] = v and true or false
        local R = ns.Raid
        if R and R.OnSetting then pcall(R.OnSetting, id) end
    end
    return { type = "check", id = id, indent = ind, keys = kw, get = f, set = f, text = function() return ns.L(cn, en) end }
end
-- 真菌感染可用标记（raidFungal.mk[号]；nil = 1~5 开、8 关）。⛔ 6 方块 / 7 红叉 不在可选里（用户「不要用红叉和方块」）
local function mk(i, cn, en)
    local function f(v)
        local t = T("raidFungal")
        local m = type(t.mk) == "table" and t.mk or {}
        if v == nil then if m[i] == nil then return i <= 5 end; return m[i] and true or false end
        m[i] = v and true or false
        t.mk = m
    end
    return { type = "check", id = "raid.fmm" .. i, indent = 36, keys = "真菌 真菌感染 可用标记 " .. cn .. " " .. en, get = f, set = f,
        text = function() return "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i .. ":0|t " .. ns.L("可用标记：" .. cn, "Use mark: " .. en) end }
end
ns.RegisterSettings({ key = "raid", order = 47.8, data = "general", alsoPage = "raid",
    title = function() return ns.L("团本（团队扫描 · 金团账本 · 战斗日志）", "Raids (scan / gold run / combat log)") end, short = function() return ns.L("团本", "Raids") end,
    items = {
        c("raid.scan", "raidScan", "on", true, "团队扫描：看全团 BUFF / 合剂 / 食物 / 灵魂石 / 阵容 / 名单", "Raid scan: buffs / flasks / food / soulstones / comp / roster", "扫描 团队 BUFF 合剂 食物 名单 邀请 scan"),
        c("raid.remind", "raidScan", "remind", false, "团队扫描的一键提醒按钮（密缺东西的人 / 发团队汇总；默认关，只在你点时发）", "Raid scan reminder buttons (off by default; only when you click)", "提醒 密语 团队频道 汇总 发言", 18),
        c("raid.gold", "goldRun", "on", true, "金团账本：记拍卖成交 / 支出 / 分金，导出到网站上传", "Gold-run ledger: sales / costs / payouts, export for the website", "金团 账本 拍卖 分金 上传 gdkp gold"),
        c("raid.goldpost", "goldRun", "post", false, "金团账本的「发到团队」按钮（默认关，只在你点时发结算汇总）", "Gold-run \"Post to raid\" button (off by default)", "金团 发到团队 结算 发言", 18),
        c("raid.goldloot", "goldRun", "loot", true, "金团账本：从团队拾取消息列出待拍物品（只列出来，不自动定价）", "Gold-run: list looted items to auction (no auto pricing)", "金团 拾取 待拍 物品", 18),
        c("raid.goldbgn", "goldRun", "bgn", true, "金团账本：允许从 BGNext 导入（只在你点按钮时读你在 BGNext 里记的账，只读、不联网）", "Gold-run: allow import from BGNext (reads your BGNext ledger only when you click; read-only)", "金团 BGNext BG 金团表格 表格 导入 账本 bgnext biaoge", 18),
        c("raid.clrec", "raidCLog", "rec", true, "进团本自动开始记录战斗日志（同 /combatlog；首领战开打再检查一次，团本里不自动停）", "Auto-start combat logging in raids (/combatlog)", "战斗日志 记录 录制 自动 combatlog combat log wcl"),
        c("raid.clstop", "raidCLog", "stop", false, "离开团本自动停止记录（默认关 = 宁可多记）", "Stop logging when leaving the raid", "战斗日志 停止 离开 combatlog", 18),
        c("raid.cl", "raidCLog", "on", true, "进团本自动打开高级战斗日志（脱战时帮你开，聊天框提示一次）", "Auto-enable Advanced Combat Logging in raids", "战斗日志 高级 自动 combat log wcl 上传"),
        c("raid.clist", "raidCLog", "list", true, "团本页签显示战斗日志列表（GearInsight 更新器扫到的本机团本日志，按场次）", "Show combat log list in the Raids tab (raid logs found by the GearInsight updater)", "战斗日志 列表 上传 更新器 场次 combat log upload"),
        -- 12-09 苍穹之怒监控（海加尔山老1 班达拉尔，子插件 BossWarn.lua）：总开关 / 中了自动发言频道（点一下换）/ 队友中了提醒 / 音效 / 模拟一次
        c("raid.bw", "raidWarn", "on", true, "苍穹之怒监控（海加尔山老1 班达拉尔）：中了大字倒计时（自动喊话在下面，默认关）；队友中了提示离他10码", "Heaven's Wrath alert (Hyjal boss 1): countdown on you (auto-say below, off by default); warn when raid members have it", "苍穹之怒 班达拉尔 海加尔 首领 技能 监控 debuff 喊话 M语 散开"),
        { type = "button", id = "raid.bwch", indent = 18, w = 240, dyn = true, keys = "苍穹之怒 自动发言 说 大喊 团队 频道 M语",
            text = function() local x = T("raidWarn").ch; return ns.L("中了自动发言：", "Auto-say: ") .. (({ YELL = ns.L("大喊", "Yell"), RAID = ns.L("团队", "Raid"), SAY = ns.L("说", "Say"), OFF = ns.L("关闭", "Off") })[x] or ns.L("关闭（默认）", "Off (default)")) end,
            click = function() local t = T("raidWarn"); t.ch = ({ SAY = "YELL", YELL = "RAID", RAID = "OFF" })[t.ch] or "SAY" end },
        c("raid.bwmate", "raidWarn", "mates", true, "队友中了提醒（上方黄字 + 团队框红框；对方没装插件也能看到）", "Warn when raid members have it (also without the addon)", "苍穹之怒 队友 高亮 红框", 18),
        c("raid.bwsnd", "raidWarn", "sound", true, "苍穹之怒音效", "Heaven's Wrath sound", "苍穹之怒 音效 声音", 18),
        { type = "button", id = "raid.bwtest", indent = 18, w = 240, keys = "苍穹之怒 模拟 测试",
            text = function() return ns.L("模拟一次（只看本地效果，不发言）", "Test (local only, no chat)") end,
            click = function() local R = load(); if R and R.BW then R.BW.Test() end end },
        -- 12-09 真菌感染（海加尔山老2，子插件 FungalMark.lua）：总开关 / 自动团队通知 / 自动标记 / 可用标记（⛔ 红叉 / 方块不在可选里）/ 音效 / 模拟一次
        c("raid.fm", "raidFungal", "on", true, "真菌感染（海加尔山老2）：有人中了自动团队通知 + 自动标记（只由一位开着的团长 / 助理执行）", "Fungal Infection (Hyjal boss 2): auto raid notice + auto mark (done by one leader / assistant)", "真菌 真菌感染 海加尔 老2 首领 技能 标记 团队通知 debuff"),
        c("raid.fmsay", "raidFungal", "say", false, "自动团队通知「{标记}XXX 中了真菌感染」（多人中了合并成一条；默认关）", "Auto raid notice \"{mark}Name has Fungal Infection\"", "真菌 真菌感染 团队通知 发言 团队频道", 18),
        c("raid.fmmark", "raidFungal", "mark", true, "自动标记中了的人（要团长 / 助理权限；好了只清自己打的标记）", "Auto-mark infected players (leader / assistant only)", "真菌 真菌感染 标记 团队标记", 18),
        mk(1, "星星", "Star"), mk(2, "大饼", "Circle"), mk(3, "菱形", "Diamond"), mk(4, "三角", "Triangle"), mk(5, "月亮", "Moon"), mk(8, "骷髅（通常是击杀目标，默认不用）", "Skull (usually the kill target; off by default)"),
        c("raid.fmsnd", "raidFungal", "sound", true, "真菌感染音效（自己中了）", "Fungal Infection sound (on you)", "真菌 真菌感染 音效 声音", 18),
        { type = "button", id = "raid.fmtest", indent = 18, w = 240, keys = "真菌 真菌感染 模拟 测试",
            text = function() return ns.L("模拟一次（只看本地效果，不发言、不标记）", "Test (local only, no chat / marks)") end,
            click = function() local R = load(); if R and R.FM then R.FM.Test() end end },
        -- 12-09 死亡记录（子插件 DeathLog.lua）：总开关 / 保留几场首领战（1 / 3 / 5）/ 模拟一次（生成假记录并打开团本页「死亡记录」段）
        c("raid.dl", "raidDeath", "on", true, "死亡记录：团本里记下每人死前 10 秒挨的伤害 / 吃的治疗 / DEBUFF（团本页签 → 死亡记录；不发言）", "Death log: last 10s of damage / heals / debuffs before each raid death (Raids tab → Deaths; never posts)", "死亡 死亡记录 阵亡 致命 一击 复盘 death log"),
        { type = "button", id = "raid.dlkeep", indent = 18, w = 240, dyn = true, keys = "死亡 死亡记录 保留 场数 存档",
            text = function() local k = tonumber(T("raidDeath").keep); return ns.L("死亡记录保留最近几场首领战：", "Death log keeps boss fights: ") .. ((k == 1 or k == 5) and k or 3) end,
            click = function() local t = T("raidDeath"); t.keep = ({ [1] = 3, [3] = 5, [5] = 1 })[tonumber(t.keep) or 3] or 3; local R = ns.Raid; if R and R.OnSetting then pcall(R.OnSetting, "raid.dlkeep") end end },
        { type = "button", id = "raid.dltest", indent = 18, w = 240, keys = "死亡 死亡记录 模拟 测试",
            text = function() return ns.L("模拟一次死亡记录（假队友，不进团本也能看）", "Test death log (fake entry)") end,
            click = function() local R = load(); if R and R.DL then R.DL.Test(); if R.Page and R.Page.Open then R.Page.Open("death") end end end },
    } })
local ev = ns._BagStubEv
if not ev then return end
local ci = C_ChatInfo
if ci and ci.RegisterAddonMessagePrefix then pcall(ci.RegisterAddonMessagePrefix, "GIBagChk")
elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, "GIBagChk") end
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "ZONE_CHANGED_NEW_AREA")
pcall(ev.RegisterEvent, ev, "CHAT_MSG_ADDON")
pcall(ev.RegisterEvent, ev, "BANKFRAME_OPENED")
pcall(ev.RegisterEvent, ev, "BANKFRAME_CLOSED")
local bankOpen = false
ev:HookScript("OnEvent", function(_, e, a1, a2, a3, a4)
    if e == "CHAT_MSG_ADDON" then
        if a1 == "GIBagChk" and type(a2) == "string" and a2:sub(1, 2) == "Q|" and ns.Raid == nil and ns.db then
            local R = load()
            if R and R.BagChk and R.BagChk.OnAddon then pcall(R.BagChk.OnAddon, a1, a2, a3, a4) end
        end
        return
    end
    if e == "BANKFRAME_CLOSED" then bankOpen = false; return end
    if e == "BANKFRAME_OPENED" then
        bankOpen = true
        local pr = ns.db and ns.db.raidPrep
        if ns.Raid == nil and type(pr) == "table" and pr.bankAlert ~= false then
            local function run()
                if not bankOpen or ns.Raid ~= nil then return end
                local R = load()
                if R and R.Prep and R.Prep.UI and R.Prep.UI.RefreshBankStrip then
                    R.Prep.bankOpen = true
                    pcall(R.Prep.UI.RefreshBankStrip)
                end
            end
            if C_Timer and C_Timer.After then C_Timer.After(0.15, run) else run() end
        end
        return
    end
    if (e ~= "PLAYER_ENTERING_WORLD" and e ~= "ZONE_CHANGED_NEW_AREA") or not ns.db then return end
    local cl, s, w = ns.db.raidCLog, ns.db.raidScan, ns.db.raidWarn
    local iNm, iTp, iId
    if GetInstanceInfo then iNm, iTp, _, _, _, _, _, iId = GetInstanceInfo() end
    local rd = iTp == "raid"
    local hyjal = tonumber(iId) == 2981 or (rd and type(iNm) == "string" and (iNm:find("海加尔", 1, true) or iNm:find("海加爾", 1, true) or iNm:lower():find("hyjal", 1, true)))
    if rd and not (cl and cl.on == false and cl.rec == false) then
        local R = load()
        if R and R.CLCheck then pcall(R.CLCheck) end
    end
    local fm, dl, rt = ns.db.raidFungal, ns.db.raidDeath, ns.db.raidTools
    if (rd and (not (w and w.on == false) or not (fm and fm.on == false) or not (dl and dl.on == false))) or (hyjal and not (rt and rt.hyjalAuto == false)) then load() end   -- 苍穹之怒 / 真菌感染 / 死亡记录 / 进海山团队工具：任一开着团本里就加载
    local i = s and s.on ~= false and (s.rosterAlert ~= false or s.ai) and type(s.imports) == "table" and s.imports[1]
    if e == "PLAYER_ENTERING_WORLD" and ((s and s.on ~= false and s.ai and s.aiOpen) or (type(i) == "table" and time() - (tonumber(i.at) or 0) < 43200)) then load() end
    local pr = ns.db.raidPrep
    if e == "PLAYER_ENTERING_WORLD" and type(pr) == "table" and pr.remind ~= false and type(pr.sched) == "table" and (tonumber(pr.sched.day) or 0) > 0 then load() end
end)
local origSlash = SlashCmdList and SlashCmdList.GEARINSIGHTFOREVER
if type(origSlash) == "function" then
    SlashCmdList.GEARINSIGHTFOREVER = function(msg, ...)
        local low = tostring(msg or ""):match("^%s*(.-)%s*$"):lower()
        local cmCmd, cmRest = low:match("^([^ \t]+)[ \t]*(.*)$")
        if low == "prep" or low == "备战" or low == "備戰" then
            local R = load(); if R and R.Page and R.Page.Open then R.Page.Open("prep") end; return
        elseif low == "tools" or low == "raidtools" or low == "工具" or low == "团队工具" or low == "團隊工具" then
            local R = load(); if R and R.Page and R.Page.Open then R.Page.Open("tools") end; return
        elseif low == "bossgrp" or low == "切队" or low == "切隊" then
            local R = load(); if R and R.RB and R.RB.UI and R.RB.UI.ToggleBossBar then R.RB.UI.ToggleBossBar() end; return
        elseif low == "zu" or low == "进组" or low == "進組" then
            local R = load(); if R and R.AI and R.AI.Toggle then R.AI.Toggle() end; return
        elseif low == "sonya" or low == "索尼娅" or low == "索尼婭" then
            local R = load(); local RC = R and R.CMD and R.CMD.Load and R.CMD.Load(); if RC and RC.ShowBossTip then RC.ShowBossTip("deeps_sonya", "deeps", true) end; return
        elseif cmCmd == "curse" or cmCmd == "诅咒" or cmCmd == "詛咒" then
            local R = load(); if R and R.CM and R.CM.Slash then R.CM.Slash(cmRest) end; return
        end
        return origSlash(msg, ...)
    end
end
