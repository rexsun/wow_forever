-- 无限「团本」页签：战斗日志 · 进团本自动录制 + 自动打开高级战斗日志（12-09 起，HOLD）
-- 12-09 用户：「战斗日志分析功能，暂时只有检查是否打开高级战斗日志，如果是团本弹出，可以永久关闭」→ 当时只弹框、不替人开录制
-- 12-10 用户：「帮我优化插件确保以后每一把都记录」（12-10 海加尔 1 团本机 13:07 才开始记，老 1 和前面几把全没了；
--       另一个团 ADVANCED_LOG_ENABLED,0 = 没开高级日志，没有 COMBATANT_INFO，看不到开打时的药剂 / 装备）→ 推翻「不帮人开 /combatlog」：
--   · 进团本副本（instanceType == "raid"）→ 没在记就 LoggingCombat(true)（已经在记不重复调）；ENCOUNTER_START 再兜底一次（中途被关 / 掉线重进）
--   · ⛔ 在团本里绝不自动关；离开团本是否停：设置「离开团本自动停止记录」（raidCLog.stop，默认关 = 宁可多记），而且只停插件自己开的
--   · 高级战斗日志：进团本没开 → 脱战时 SetCVar advancedCombatLogging = 1（⛔ 战斗中不改 CVar，等 PLAYER_REGEN_ENABLED）；
--     原来的弹框去掉，改成聊天框一行「已自动帮你打开」；设置「进团本自动打开高级战斗日志」（raidCLog.on，默认开）可关
--   · 先开高级日志再开录制（日志开头一行 COMBAT_LOG_VERSION 里的 ADVANCED_LOG_ENABLED 是开录那一刻写的）；
--     战斗中进本只能先录、脱战再开高级日志 → 这时插件自己开的录制、又不在首领战里，就停一下再开一次（新文件头 = ADVANCED_LOG_ENABLED,1）
--   · 聊天框提示：同一个副本（instanceID）8 小时内只提示一次
--   · 进团本的判断在内核桩 RaidStub.lua（PLAYER_ENTERING_WORLD / ZONE_CHANGED_NEW_AREA 时 GetInstanceInfo）首次加载时调 CLCheck；
--     加载以后这里自己也听这两个事件（离开团本要判断停不停）
--   · ⛔ 不注册 COMBAT_LOG_EVENT_UNFILTERED；⛔ 不建 OnUpdate（只听 进出世界 / 换区 / ENCOUNTER_START / ENCOUNTER_END / PLAYER_REGEN_ENABLED）
-- 存档：ns.db.raidCLog = { on（进团本自动打开高级战斗日志，nil = 开）, rec（进团本自动开始记录，nil = 开）, stop（离开团本自动停止，nil = 关）,
--   list（团本页签显示日志列表，CombatLogList.lua）, mine（录制是插件开的）, tipI / tipT（上次提示的副本 id + 时间）}
local _, ns = ...; ns = _G.GearInsightForever or ns
local API = ns.Raid.API
local L = function(a, b) return ns.L(a, b) end

local CL = {}
ns.Raid.CL = CL
CL.CVAR = "advancedCombatLogging"
CL.TIP_SEC = 8 * 3600

function CL.DB()
    local d = ns.db.raidCLog
    if type(d) ~= "table" then d = {}; ns.db.raidCLog = d end
    return d
end
function CL.Enabled() return CL.DB().on ~= false end     -- 进团本自动打开高级战斗日志
function CL.RecOn() return CL.DB().rec ~= false end      -- 进团本自动开始记录
function CL.StopOn() return CL.DB().stop == true end     -- 离开团本自动停止记录
local function getCV() local f = (C_CVar and C_CVar.GetCVar) or GetCVar; return f and tostring(f(CL.CVAR) or "") or nil end
function CL.IsOn() return getCV() == "1" end
function CL.Instance()
    if not GetInstanceInfo then return nil end
    local ok, name, it, _, _, _, _, _, iid = pcall(GetInstanceInfo)
    if not ok then return nil end
    return it, tonumber(iid), name
end
function CL.InRaid() return (CL.Instance()) == "raid" end

-- 高级战斗日志 CVar：⛔ 战斗中不改（记着，脱战再来）；返回 true / false, 原因
function CL.TurnOn()
    if API.inCombat() then CL.wait = true; return false, "combat" end
    local f = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not f then return false, "noapi" end
    pcall(f, CL.CVAR, "1")
    return CL.IsOn(), nil
end
function CL.TurnOff()
    if API.inCombat() then return false, "combat" end
    local f = (C_CVar and C_CVar.SetCVar) or SetCVar
    if f then pcall(f, CL.CVAR, "0") end
    return not CL.IsOn()
end

-- 录制（/combatlog 同一个开关）
function CL.Logging()
    if not LoggingCombat then return false end
    local ok, v = pcall(LoggingCombat)
    return ok and v and true or false
end
function CL.StartLog()
    if not LoggingCombat then return false, "noapi" end
    if CL.Logging() then return true, "already" end
    pcall(LoggingCombat, true)
    if not CL.Logging() then return false, "fail" end
    CL.DB().mine = true
    return true, nil
end
function CL.StopLog()
    if not LoggingCombat then return false end
    if CL.Logging() then pcall(LoggingCombat, false) end
    CL.DB().mine = nil
    return not CL.Logging()
end

local function tipDue(iid)
    local d = CL.DB()
    return not (d.tipI == (iid or 0) and API.now() - (tonumber(d.tipT) or 0) < CL.TIP_SEC)
end
local function tipDone(iid) local d = CL.DB(); d.tipI, d.tipT = iid or 0, API.now() end
local PATH = "World of Warcraft\\_forever_\\Logs\\WoWCombatLog-*.txt"

-- 离开团本：只有设置「离开团本自动停止记录」开着、录制又是插件开的才停
function CL.Leave()
    CL.boss = false
    local d = CL.DB()
    if not (CL.StopOn() and d.mine) then return false end
    if not CL.Logging() then d.mine = nil; return false end
    CL.StopLog()
    ns.Raid.Print(L("已离开团本，停止记录战斗日志（设置 → 通用「团本」里能改成不自动停）", "Left the raid: stopped combat logging (change in Settings → General → Raids)"))
    return true
end

-- 进世界 / 换区 / 脱战 / 设置改了时调：在团本 → 先开高级日志（脱战才动 CVar）再开录制；不在团本 → Leave
function CL.CLCheck()
    local it, iid = CL.Instance()
    if it ~= "raid" then CL.Leave(); return false end
    local d = CL.DB()
    local adv = false
    if CL.Enabled() and not CL.IsOn() then
        if API.inCombat() then CL.wait = true else adv = CL.TurnOn() and true or false end
    end
    if not CL.RecOn() then
        if adv then ns.Raid.Print(L("进团本了：已自动帮你打开「高级战斗日志」（WCL 分析要它）。录制没开，输入 /combatlog 开始", "Advanced Combat Logging turned on. Recording is off: type /combatlog")) end
        return adv
    end
    local was = CL.Logging()
    local ok, why = CL.StartLog()
    -- 战斗中先开的录制、现在才开上高级日志：插件自己开的 + 不在首领战里 → 重开一次，让新文件头写 ADVANCED_LOG_ENABLED,1
    if adv and was and d.mine and not CL.boss then pcall(LoggingCombat, false); pcall(LoggingCombat, true) end
    if not ok then
        if tipDue(iid) then tipDone(iid); ns.Raid.Print(L("|cffff6060没能自动开始记录战斗日志：请手动输入 /combatlog|r", "|cffff6060Couldn't start combat logging: type /combatlog|r")) end
        return false
    end
    if not tipDue(iid) then
        if adv then ns.Raid.Print(L("已自动帮你打开「高级战斗日志」（WCL 分析要它），战斗日志照常在记录", "Turned on Advanced Combat Logging; still recording")) end
        return true
    end
    tipDone(iid)
    local s = (why == "already") and L("战斗日志正在记录", "Combat log is recording") or L("已自动开始记录战斗日志（团本每一把首领都会记下）", "Started combat logging (every raid boss pull is recorded)")
    if adv then s = s .. L("，并已帮你打开「高级战斗日志」（WCL 分析要它）", ", and turned on Advanced Combat Logging") end
    ns.Raid.Print(s .. L("。文件在 " .. PATH, ". File: " .. PATH))
    return true
end
ns.Raid.CLCheck = CL.CLCheck

-- 首领战开打：兜底（中途被关 / 掉线重进 / 别的插件关了）。战斗中 CVar 不动，记着脱战再开
function CL.OnEncounter()
    CL.boss = true
    if not CL.InRaid() then return false end
    if CL.Enabled() and not CL.IsOn() then CL.wait = true end
    if not CL.RecOn() or CL.Logging() then return false end
    local ok = CL.StartLog()
    if ok then ns.Raid.Print(L("首领战开始时战斗日志没在记录：已重新开始记录", "Combat log was off at boss pull: restarted logging"))
    else ns.Raid.Print(L("|cffff6060首领战开始了但没能开始记录战斗日志：请手动输入 /combatlog|r", "|cffff6060Boss pull but couldn't start logging: type /combatlog|r")) end
    return ok
end

-- 设置开关（团本页「战斗日志」段按钮用；设置页走内核桩的同一个存档键）
function CL.SetEnabled(v) CL.DB().on = v and true or false; if v then pcall(CL.CLCheck) end end
function CL.SetRec(v) CL.DB().rec = v and true or false; if v then pcall(CL.CLCheck) end end
function CL.Hide() end   -- 旧弹框已去掉；留着给老调用
function CL.Shown() return false end

function CL.Init()
    CL.DB()
    local fr = CreateFrame("Frame")
    CL.frame = fr
    API.regEvents(fr, { "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" })
    fr:SetScript("OnEvent", function(_, e)
        if e == "ENCOUNTER_START" then pcall(CL.OnEncounter)
        elseif e == "ENCOUNTER_END" then CL.boss = false
        elseif e == "PLAYER_REGEN_ENABLED" then if CL.wait then CL.wait = false; pcall(CL.CLCheck) end
        else pcall(CL.CLCheck) end
    end)
end
