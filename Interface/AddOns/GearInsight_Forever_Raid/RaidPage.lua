-- 无限「团本」页签（12-09，HOLD）：页头分段按钮 团队扫描 · 金团账本 · 战斗日志，三块各管各的（RaidScanUI / GoldRunUI / 下面的战斗日志区）
--   页 key = "raid"，和内核占位 RaidStub.lua 同一个 → ns.RegisterPage 就地顶替占位（12-09 起是主面板右侧「团本」页签，hiddenTab 沿用占位页的、左栏不出）
--   设置：页右上角「本页设置」= 设置 → 通用「团本」组（内核常驻 6 个开关 + 这里加载后追加的团队扫描细项）；「团队扫描」「金团账本」关掉 = 这一段不出
--   12-09 加第 4 段「死亡记录」（DeathLogUI.lua）
--   ⛔ 这一页不建 OnUpdate、不注册战斗日志事件（CLEU 只在 DeathLog.lua、只在团本副本里）；所有发言都在按钮上、默认关
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local R = ns.Raid
local CL = R.CL
local P = {}
R.Page = P

local SEGS = {
    { key = "scan", zh = "团队扫描", en = "Raid scan", w = 58, on = function() return ns.RaidScan.Opt("on") and true or false end, ui = function() return ns.RaidScan.UI end },
    { key = "gold", zh = "金团账本", en = "Gold run", w = 58, on = function() return ns.GoldRun.On() end, ui = function() return ns.GoldRun.UI end },
    { key = "clog", zh = "战斗日志", en = "Combat log", w = 58, on = function() return true end },
    -- 12-09 死亡记录（DeathLog / DeathLogUI）：总开关关了也照样能看已记下的（段一直在，页头写「已关」）
    { key = "death", zh = "死亡记录", en = "Deaths", w = 58, on = function() return true end, ui = function() return R.DL and R.DL.UI end },
    -- 12-10 任务分配（RaidAssign / RaidAssignUI）：设置里关了「任务分配」= 这一段不出
    { key = "asg", zh = "任务分配", en = "Assign", w = 58, on = function() return R.ASG ~= nil and R.ASG.On() end, ui = function() return R.ASG and R.ASG.UI end },
    -- 12-11 团长指挥（RaidCmdStub.lua → 按需子插件 _RaidCmd + 副本模块）：设置里关了「团长指挥」= 这一段不出；点开才加载引擎
    { key = "cmd", zh = "指挥", en = "Command", w = 40, on = function() return R.CMD ~= nil and R.CMD.On() end, ui = function() return R.CMD and R.CMD.UI end },
    -- 12-15 开团 · 8 队模板视图（RaidBuild / RaidBuildUI，HOLD；排在 toc 的本文件后面，加载后 R.RB 才有）：设置里关了「开团视图」/ HOLD 没进包 = 这一段不出
    { key = "build", zh = "开团", en = "Builder", w = 40, on = function() return R.RB ~= nil and R.RB.On() end, ui = function() return R.RB and R.RB.UI end },
    -- 12-20 团员 · 开团前一天备战自检（RaidPrep / RaidPrepUI）：随时点开核对包/银行/耐久/空格/门任务
    { key = "prep", zh = "备战", en = "Prep", w = 40, on = function() return R.Prep ~= nil end, ui = function() return R.Prep and R.Prep.UI end },
    -- 12-22 团队工具总控（RaidTools.lua）：统一收纳术士诅咒 / BOSS切队 / 海山监控 / 全团状态浮条 + 进海山自动放上
    { key = "tools", zh = "工具", en = "Tools", w = 44, on = function() return R.Tools ~= nil end, ui = function() return R.Tools and R.Tools.UI end },
}
local frame, host, clF

local function clBuild()
    if clF then return clF end
    local f = CreateFrame("Frame", nil, host)
    f:SetSize(650, 432); f:SetPoint("TOPLEFT", 0, 0)
    local function line(y, tmpl)
        local s = f:CreateFontString(nil, "OVERLAY", tmpl or "GameFontHighlight")
        s:SetPoint("TOPLEFT", 4, y); s:SetWidth(640); s:SetJustifyH("LEFT")
        if s.SetWordWrap then s:SetWordWrap(true) end
        return s
    end
    -- 12-10 用户「确保以后每一把都记录」：进团本自动录制 + 自动开高级日志；这里显示两样的状态 + 手动开关 + 两个「进团本自动」开关（和设置同一个存档）
    f.st = line(-6, "GameFontNormal")
    f.rec = ns.Button(f, "", 160, 24); f.rec:SetPoint("TOPLEFT", 4, -30)
    f.rec:SetScript("OnClick", function()
        if CL.Logging() then CL.StopLog() else CL.StartLog() end
        P.Refresh()
    end)
    f.tog = ns.Button(f, "", 160, 24); f.tog:SetPoint("TOPLEFT", 172, -30)
    f.tog:SetScript("OnClick", function()
        local ok, why
        if CL.IsOn() then ok, why = CL.TurnOff() else ok, why = CL.TurnOn() end
        if why == "combat" then R.Print(L("战斗中改不了，脱战再点", "Not in combat")) end
        P.Refresh()
    end)
    f.chk = line(-64)
    f.auto = ns.Button(f, "", 200, 24); f.auto:SetPoint("TOPLEFT", 4, -86)
    f.auto:SetScript("OnClick", function() CL.SetRec(not CL.RecOn()); P.Refresh() end)
    f.ask = ns.Button(f, "", 200, 24); f.ask:SetPoint("TOPLEFT", 212, -86)
    f.ask:SetScript("OnClick", function() CL.SetEnabled(not CL.Enabled()); P.Refresh() end)
    f.inst = line(-120, "GameFontHighlightSmall")
    f.note = line(-140, "GameFontHighlightSmall")
    f.note:SetText(L("|cff999999· 进团本副本自动开始记录（同 /combatlog），首领战开打时再兜底检查一次；团本里绝不自动停。日志在 World of Warcraft\\_forever_\\Logs\\WoWCombatLog-*.txt。\n"
        .. "· 高级战斗日志（系统 → 网络）：WCL 分析要它，不开就没有开打时的药剂 / BUFF / 装备。进团本没开会在脱战时自动帮你打开（战斗中不改）。\n"
        .. "· 离开团本要不要停：设置 → 通用「团本」→「离开团本自动停止记录」（默认不停，宁可多记）。|r",
        "|cff999999Combat logging starts automatically in raid instances and is re-checked at every boss pull; never stopped inside a raid. File: Logs\\WoWCombatLog-*.txt.\n"
        .. "Advanced Combat Logging (needed by WarcraftLogs) is turned on out of combat. Stop-on-leave: Settings → General → Raids.|r"))
    clF = f
    return f
end
local function clRefresh()
    local f = clBuild()
    local on, lg = CL.IsOn(), CL.Logging()
    f.st:SetText(L("战斗日志：", "Combat log: ") .. (lg and L("|cff33ff99正在记录|r", "|cff33ff99recording|r") or L("|cffff6060没在记录|r", "|cffff6060not recording|r"))
        .. L("　　高级战斗日志：", "    Advanced: ") .. (on and L("|cff33ff99已开|r", "|cff33ff99on|r") or L("|cffff6060没开|r", "|cffff6060off|r")))
    f.rec:SetText(lg and L("停止记录", "Stop logging") or L("开始记录", "Start logging"))
    f.tog:SetText(on and L("关掉高级战斗日志", "Turn off advanced") or L("打开高级战斗日志", "Turn on advanced"))
    local ra, en = CL.RecOn(), CL.Enabled()
    local function yn(v) return v and L("|cff33ff99开|r", "|cff33ff99on|r") or L("|cff999999关|r", "|cff999999off|r") end
    f.chk:SetText(L("进团本自动开始记录：", "Auto-log in raids: ") .. yn(ra) .. L("　　进团本自动打开高级日志：", "    Auto advanced: ") .. yn(en)
        .. L("　　离开团本自动停止：", "    Stop on leave: ") .. yn(CL.StopOn()))
    f.auto:SetText(ra and L("关掉进团本自动记录", "Turn off auto-log") or L("打开进团本自动记录", "Turn on auto-log"))
    f.ask:SetText(en and L("关掉自动打开高级日志", "Turn off auto advanced") or L("打开自动打开高级日志", "Turn on auto advanced"))
    local it, iid, name = CL.Instance()
    f.inst:SetText(it == "raid" and string.format(L("现在在团本：%s（%s）", "In raid: %s (%s)"), tostring(name or ""), tostring(iid or "")) or L("|cff999999现在不在团本副本里|r", "|cff999999Not in a raid instance|r"))
    if R.CLI then local ok, err = pcall(R.CLI.Draw, f); if not ok then R.CLI.lastErr = err end end   -- 12-10 本机可上传的团本日志（CombatLogList.lua）
end

function P.Show(key)
    if not frame then return end
    local avail = {}
    for _, s in ipairs(SEGS) do if s.on() then avail[s.key] = true end end
    if not avail[key] then key = avail.scan and "scan" or avail.gold and "gold" or "clog" end
    P.cur = key
    if ns.db then ns.db.raidTab = key end
    for _, b in ipairs(frame.segs) do
        b:SetShown(avail[b.key] == true)
        if ns.SegSelect then ns.SegSelect(b, b.key == key) end
    end
    for _, s in ipairs(SEGS) do
        local ui = s.ui and s.ui()
        if ui then if s.key == key then pcall(ui.Show, host) else pcall(ui.Hide) end end
    end
    if key == "clog" then clBuild():Show(); clRefresh() elseif clF then clF:Hide() end
end
-- 打开团本页的某一段（设置里「模拟一次」用）：已经在团本页就直接切，不然先打开主面板到团本页
function P.Open(key)
    if ns.db then ns.db.raidTab = key end
    local m = _G.GearInsightForeverMain
    if not (m and m:IsShown() and ns.db and ns.db.ui and ns.db.ui.page == "raid") and ns.ToggleMain then pcall(ns.ToggleMain, "raid") end
    if frame then P.Show(key) end
end
function P.Refresh()
    if not (frame and frame:IsShown()) then return end
    P.Show(P.cur or (ns.db and ns.db.raidTab) or "scan")
end

local function build(f)
    frame = f
    local hd = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    hd:SetPoint("TOPLEFT", 12, -10); hd:SetText(L("团本", "Raids"))
    if hd.SetTextColor then hd:SetTextColor(1, 0.82, 0) end
    f.segs = {}
    local x = 60
    for _, s in ipairs(SEGS) do
        local sw = s.w or 66
        local b = ns.SegButton and ns.SegButton(f, L(s.zh, s.en), sw, 22) or ns.Button(f, L(s.zh, s.en), sw, 22)
        b:SetPoint("TOPLEFT", x, -7)
        b.key = s.key
        b:SetScript("OnClick", function() P.Show(s.key) end)
        f.segs[#f.segs + 1] = b
        x = x + sw + 4   -- 12-22 9 段（5×58 + 3×40 + 44 + 8×4 = 486 → 60+486 = 546，宽裕让开右上角「本页设置」570~662）
    end
    local ln = f:CreateTexture(nil, "ARTWORK")
    if ln.SetColorTexture then ln:SetColorTexture(0.3, 0.3, 0.3, 0.6) end
    ln:SetPoint("TOPLEFT", 8, -34); ln:SetPoint("TOPRIGHT", -8, -34); ln:SetHeight(1)
    host = CreateFrame("Frame", nil, f)
    host:SetPoint("TOPLEFT", 10, -40); host:SetSize(650, 432)
    f:HookScript("OnShow", function() P.Refresh() end)
    P.Show((ns.db and ns.db.raidTab) or "scan")
end

ns.RegisterPage({ key = "raid", order = 1.16, title = L("团本", "Raids"), icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", build = build, refresh = function() P.Refresh() end })
R.Init()
