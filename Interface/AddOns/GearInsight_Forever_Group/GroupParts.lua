-- 组队子插件的「按需加载调度」（11-13 界面重构第 5 期）：
--   GearInsight_Forever_Group（登录加载）= 信标 QuestMates.lua + 副本组队小核 DungeonChatCore.lua + 本文件
--   GearInsight_Forever_GroupUI（按需）  = 任务组队抽屉 QuestMatesUI.lua + 副本组队面板 DungeonChat.lua（+ HOLD 的 GroupLFG / PageGroup / LfgProbe）
--   GearInsight_Forever_GroupMage（按开关）= 法师吃喝 MageWater.lua
-- 法师吃喝什么时候登录就加载（GroupMageWanted）：招人页「法师吃喝」总开关开着；或者不是法师、且「野外碰到法师弹框」/「交易完成道谢」有一个开着（野外弹框默认开；交易道谢 12-15 起默认关）。
--   是法师但总开关关着：法师那一半（自动回话 / 提醒条 / 一键放入）全挂在总开关上，登录不加载，打开「法师吃喝」子页签 / /gi 吃喝 时再加载。
--   加载以后由 MageWater.lua 的 MW.SyncEvents 按同样的开关只注册用得上的那一半事件；开关一改（细项面板 / 招人页按钮 / 窗口与提醒）就调 ns.GroupSync 重算。
local _, ns = ...; ns = _G.GearInsightForever or ns

-- GI-371「弹窗太多了」：任意自动弹框点「今天不弹」= 今天所有自动弹框都不弹（账号级存档 ns.db.quietDay = 日期，明天自动恢复）
--   ns.QuietToday() = 今天静音了没有；ns.QuietToday(true / false) = 静音 / 恢复（合成一个函数省内存）
--   ⛔ 内核登录内存 / 「全加载比拆分前省」都没余量 → 函数放在登录就加载的组队信标里；信标没加载（设置里改成点了才加载）时
--   ns.QuietToday 为 nil，各处一律照常弹（调用处都写 ns.QuietToday and ns.QuietToday()）
function ns.QuietToday(set)
    local d, t = ns.db, (date or os.date)("%Y-%m-%d")
    if set == nil then return d ~= nil and d.quietDay == t end
    if d then d.quietDay = set and t or nil end
    if set ~= nil then ns.Print(set and ns.L("今天弹框都不弹了，明天恢复；现在恢复：/gi 弹框", "Pop-ups muted today. Undo: /gi 弹框") or ns.L("弹框已恢复", "Pop-ups back")) end
end
-- 12-06 群友「帐篷弹窗不小心关了，怎么能打开，非要等到明天才能开吗」：/gi 弹框 = 马上恢复（Core.lua 斜杠链里直接认，不占 ExtraSlash 表项：
--   多一个键会让那张表扩容，+5 KB 记到 _BuffCheck 头上）
-- 弹框上的「今天不弹」按钮（只建一次）：hide = 怎么收（不给 = f:Hide()）；... = SetPoint 参数
function ns.QuietBtn(f, hide, ...)
    local b = rawget(f, "quiet") or ns.Button(f, ns.L("今天不弹", "Not today"), 70, 22, function() ns.QuietToday(true); if hide then hide() else f:Hide() end end)
    b:ClearAllPoints(); b:SetPoint(...)
    f.quiet = b
    return b
end
ns.RegisterWindow({ key = "quietToday", order = 1, title = function() return ns.L("所有自动弹框", "All pop-ups") end,
    state = function() return ns.QuietToday() and ns.L("今天已静音所有弹框（明天自动恢复）", "Muted for today") or ns.L("照常弹出", "On") end,
    actions = function() local q = ns.QuietToday(); return { { text = q and ns.L("恢复", "Restore") or ns.L("今天不弹", "Not today"), fn = function() ns.QuietToday(not q) end } } end })
-- 主插件里的自动弹框（被杀 / 击杀 / 升级播报 / 天赋、换层求助、密语要水）在各自文件里直接查 ns.QuietToday

local QM, DC = ns.QM, ns.DungeonChat
if not (QM and DC) then return end

local function myClass()
    if not UnitClass then return nil end
    local ok, _, cls = pcall(UnitClass, "player")
    if not ok or (ns.Secret and ns.Secret(cls)) then return nil end
    return cls
end
-- 只看存档（法师吃喝没加载时也能判断）；口径和 MageWater.lua 的 MW.DEFAULTS / MW.Opt 一致：nil = 默认开，false = 关
function ns.GroupMageWanted()
    local d = ns.db and ns.db.dchat
    if d and d.rec and d.rec.mageAsk then return true end
    if myClass() == "MAGE" then return false end
    local o = d and d.mw
    return not (o and o.fieldAsk == false) or (o ~= nil and o.thank == true)   -- 12-15 交易道谢改默认关（true = 开）
end
-- force = 玩家要用（子页签 / 命令 / 设置里点「摆出来」）：不管开关都加载
function ns.GroupLoadMage(force)
    if ns.MageWater then return true end
    if not ns.LoadModule then return false end
    if not force then
        if not ns.db or not ns.GroupMageWanted() then return false end
        if not (ns.ModuleAvailable and ns.ModuleAvailable("mage")) then return false end
    end
    local ok, loaded = pcall(ns.LoadModule, "mage", not force)   -- 自动加载：插件列表里关了就静默跳过
    return (ok and loaded and ns.MageWater ~= nil) and true or false
end
-- 开关变了 / 登录：该加载的加载上，事件按开关重注册
function ns.GroupSync()
    if not ns.db then return end
    if not ns.MageWater then ns.GroupLoadMage(false) end
    local MW = ns.MageWater
    if MW and MW.SyncEvents then pcall(MW.SyncEvents) end
    if DC.SyncCore then pcall(DC.SyncCore) end
    local ai = ns.db.autoInv
    if ai and (ai.on or ai.bar or (ai.radar and ai.radar.on)) then pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_AutoInv") end
end

-- 斜杠命令占位：命令在按需加载的那两个子插件里注册，没加载时先加载再转过去
--   （主插件 UI.lua 也有一层占位：先加载本子插件 → 转到这里 → 再加载对应的那一块）
ns.ExtraSlash = ns.ExtraSlash or {}
local function slashStub(c, part, fallback)
    local stub
    stub = function(rest, rawRest)
        if part == "mage" then ns.GroupLoadMage(true) else QM.EnsureUI() end
        local f = ns.ExtraSlash[c]
        if f and f ~= stub then return f(rest, rawRest) end
        if fallback then return fallback() end
    end
    ns.ExtraSlash[c] = stub
end
for _, c in ipairs({ "吃喝", "water", "mw" }) do slashStub(c, "mage") end
slashStub("组队", "ui", function() return ns.OpenGroupDrawer("dungeon") end)
-- /gi lfg 不在这里挂：没有真处理函数，主插件 UI.lua 的占位直接 ns.OpenGroupDrawer()（信标会先加载界面）
for _, c in ipairs({ "lfg2", "lfgprobe" }) do slashStub(c, "ui", function() return ns.OpenGroupDrawer(nil) end) end

-- 登录：本子插件整个载完（ADDON_LOADED）再按开关加载法师吃喝、注册副本组队小核的事件
--   ⛔ 别在文件执行中途 LoadAddOn 依赖本插件的子插件（那时本插件还不算「已加载」）
-- 11-15 网易DD 单文件夹包（gi_forever_pack.dd_variant）：这个文件并进主插件 → 认的是主插件自己的 ADDON_LOADED（名字取文件的 ...）
local ME = ...
if type(ME) ~= "string" then ME = "GearInsight_Forever_Group" end
local pev = CreateFrame("Frame")
pcall(pev.RegisterEvent, pev, "ADDON_LOADED")
pev:SetScript("OnEvent", function(self, _, name)
    if name ~= ME then return end
    pcall(self.UnregisterEvent, self, "ADDON_LOADED")
    -- 并进主插件时和 Core.lua 读存档是同一个 ADDON_LOADED：存档还没读好就下一帧再同步
    if not ns.db and C_Timer and C_Timer.After then C_Timer.After(0, function() pcall(ns.GroupSync) end); return end
    pcall(ns.GroupSync)
end)
-- 兜底：个别情况下没收到自己的 ADDON_LOADED（按需加载已经在登录之后）→ 1 秒后再同步一次（重复调用无害：已加载就直接返回）
local function selfLoaded()
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not f then return false end
    local ok, yes = pcall(f, ME)
    return ok and yes and true or false
end
if IsLoggedIn and IsLoggedIn() and C_Timer and C_Timer.After then C_Timer.After(1, function() if selfLoaded() then pcall(ns.GroupSync) end end) end
