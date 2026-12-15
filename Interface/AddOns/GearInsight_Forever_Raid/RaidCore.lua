-- 「团本」页签子插件的公共部分（12-09，HOLD）：游戏接口小封装（API）· 和 GuildInsight 团队扫描并存的约定 · 设置细项 · 各模块初始化
-- 用户 12-09：「Gearinsight增加团本页签，里面整和团队扫描功能，金团表格上传记录功能，上传的时候进网站勾选说明，知晓并同意，
--   数据供公会自查询和统计数据，不用于任何商业目的，还有战斗日志分析功能，暂时只有检查是否打开高级战斗日志，如果是团本弹出，可以永久关闭」
-- ⛔ 红线：不打分、不排名、不查装等、不按花费给人排序（无限团本招募治理公告）；自动发言一律没有（按钮默认关、只在玩家点时发、不带插件名）；
--   不注册 COMBAT_LOG_EVENT_UNFILTERED、不建 OnUpdate、不 /who
--   12-09 唯一例外：苍穹之怒监控（BossWarn.lua）中了自动发言——用户明确要求「出了以后直接M语」；不带插件名、设置里能改频道 / 关闭
--   12-09 第二处例外：真菌感染（FungalMark.lua）中了自动团队通知 + 自动标记——用户明确要求「团队通知，自动的，然后自动标记」；不带插件名、
--     只由一位执行者（开着的团长 > 助理）发 / 标，设置里能分别关
--   12-09 CLEU 唯一例外：死亡记录（DeathLog.lua）只在团本副本 + 开关开着时注册 COMBAT_LOG_EVENT_UNFILTERED，出团本注销；不发言
-- 和 GuildInsight（公会插件）的团队扫描（addon-guild/GuildInsight/RaidScan*.lua，同一套逻辑，也 HOLD）同时装着时：
--   · 两边面板各管各的（GuildInsight 在公会页签 → 团本，这里在团本页签），都只在玩家点开 / 点按钮时动，不会各发一遍
--   · 唯一会「自己冒出来」的是名单上线提示：名单来源是「同步包这场」（= GuildInsight 的 RaidEv 那一场）时只让 GuildInsight 提示，这边不重复；
--     这边自己导入的名单 GuildInsight 不知道，照常由这边提示
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end

local R = ns.Raid or {}
if type(R) ~= "table" then R = {} end
ns.Raid = R
local API = {}
R.API = API

local function pass(ok, ...) if ok then return ... end end
local function call(f, ...) if type(f) ~= "function" then return nil end return pass(pcall(f, ...)) end
local function short(s) s = tostring(s or ""); return (s:gsub("%-[^%-]*$", "")) end
R.Short = short
function API.inRaid() return call(IsInRaid) and true or false end
function API.inGroup() return (call(IsInGroup) or call(IsInRaid)) and true or false end
function API.inCombat() return call(InCombatLockdown) and true or false end
function API.isLeader() return call(UnitIsGroupLeader, "player") and true or false end
function API.now() return (time and time()) or 0 end
-- 《无限》角色名是「名 姓」，UnitName 只回名 → 一律 GetUnitName(u, true) 去掉「-服务器」
function API.me()
    local n = call(GetUnitName, "player", true)
    if type(n) ~= "string" or n == "" or (ns.Secret and ns.Secret(n)) then n = call(UnitName, "player") end
    return short(n)
end
function API.zoneName() return call(GetRealZoneText) end
function API.whisper(name, text)
    if type(name) ~= "string" or name == "" or not SendChatMessage then return false end
    return (pcall(SendChatMessage, text, "WHISPER", nil, name))
end
function API.invite(name)
    local f = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not f then error("no InviteUnit") end
    f(name)
end
function API.convertToRaid()
    local f = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
    if f then pcall(f) end
end
-- 公会名册：{ {name = 全名, online} }（拿不到 / 没公会 = 空）
function API.roster()
    local out = {}
    -- ⛔ GetNumGuildMembers 回 3 个值（总数, 在线, 在线含手机）：必须用括号只取第一个，
    --   否则第二个值被 tonumber 当进制 → 在线 >36 人「bad argument #2 to 'tonumber' (base out of range)」，名单页整页空白（12-10 实测）
    local n = tonumber((call(GetNumGuildMembers))) or 0
    for i = 1, math.min(n, 1000) do
        local name, _, _, _, _, _, _, _, online = call(GetGuildRosterInfo, i)
        if type(name) == "string" and name ~= "" and not (ns.Secret and ns.Secret(name)) then out[#out + 1] = { name = short(name), online = online and true or false } end
    end
    return out
end
function API.requestRoster()
    local f = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
    if f then pcall(f) end
end
function API.regEvents(fr, list) for _, e in ipairs(list) do pcall(fr.RegisterEvent, fr, e) end end

-- GuildInsight 装着时：它的排团 / 报名「同步包这场」（RaidEv）和它自己的团队扫描
-- 「只让一个人干活」的选举（真菌感染自动标记 / 团长指挥的自动标记共用，12-12 从 FungalMark 抽出来）：
--   able(全名, 是不是我) → 这个人装了并且开着吗。执行者 = 开着的团长；没有 → 开着的助理按全名排序取第一个；都没有 = nil。
--   各人按同一规则各自算，不来回协商。名字 = 「名 姓」全名（GetUnitName(u, true) 去掉服务器）
function R.Elect(able)
    local me, lead, as = API.me(), nil, {}
    local okN, cnt = pcall(GetNumGroupMembers or error)
    for i = 1, math.min(okN and tonumber(cnt) or 0, 40) do
        local u = "raid" .. i
        local ok, n = pcall(GetUnitName, u, true)
        if ok and type(n) == "string" and n ~= "" and not (ns.Secret and ns.Secret(n)) then
            n = short(n)
            local okA, on = pcall(able, n, n == me)
            if okA and on then
                local ok1, l = pcall(UnitIsGroupLeader, u)
                local ok2, a = pcall(UnitIsGroupAssistant or error, u)
                if ok1 and l then lead = n elseif ok2 and a then as[#as + 1] = n end
            end
        end
    end
    if lead then return lead end
    table.sort(as)
    return as[1]
end
-- 场上已经被占用的标记：团员 / 团员的目标 / 我的目标 / 焦点 / 鼠标指向 / 首领
function R.MarksUsed()
    local used = {}
    local function add(u)
        local ok, i = pcall(GetRaidTargetIndex or error, u)
        i = ok and not (ns.Secret and ns.Secret(i)) and tonumber(i) or 0
        if i > 0 then used[i] = true end
    end
    local okN, cnt = pcall(GetNumGroupMembers or error)
    for i = 1, math.min(okN and tonumber(cnt) or 0, 40) do add("raid" .. i); add("raid" .. i .. "target") end
    for _, u in ipairs({ "player", "target", "focus", "mouseover", "boss1", "boss2", "boss3", "boss4", "boss5" }) do add(u) end
    return used
end

function R.GI() local g = _G.GuildInsight; return type(g) == "table" and g or nil end
function R.Ev() local g = R.GI(); return g and type(g.RaidEv) == "table" and g.RaidEv or nil end
function R.GIScanOn()
    local g = R.GI()
    local S = g and g.RaidScan
    if type(S) ~= "table" or type(S.Opt) ~= "function" then return false end
    local ok, on = pcall(S.Opt, "on")
    return ok and on and true or false
end

-- 设置（内核 RaidStub.lua 的同一组 "raid" 里追加团队扫描的细项；读写同一个存档 ns.db.raidScan）
function R.AppendSettings()
    local g = ns.SettingsGroup and ns.SettingsGroup("raid")
    local S = ns.RaidScan
    if not (g and g.items and S) or g.scanOpts then return end
    g.scanOpts = true
    local items = ns._SettingsItems
    for _, o in ipairs(S.OPTS) do
        if o.k ~= "on" and o.k ~= "remind" then
            local k = o.k
            local it
            if o.num then
                it = { type = "button", id = "raid.s." .. k, indent = o.sub and 36 or 18, w = 300, dyn = true, keys = o.kw,
                    text = function() return L((o.cn:gsub("^　· ", "")), (o.en:gsub("^  · ", ""))) .. L("：", ": ") .. tostring(S.DB()[k]) end,
                    click = function()
                        local d, nxt = S.DB(), o.num[1]
                        for i, v in ipairs(o.num) do if v == d[k] then nxt = o.num[i % #o.num + 1] end end
                        d[k] = nxt
                        if ns.RefreshSettings then pcall(ns.RefreshSettings) end
                    end }
            else
                it = { type = "check", id = "raid.s." .. k, indent = o.sub and 36 or 18, keys = o.kw,
                    text = function() return L((o.cn:gsub("^　· ", "")), (o.en:gsub("^  · ", ""))) end,
                    get = function() return S.DB()[k] and true or false end,
                    set = function(v) S.Set(k, v and true or false); pcall(R.OnSetting, "raid.s." .. k) end }
            end
            it.group = g
            g.items[#g.items + 1] = it
            if items then items[it.id] = it end
        end
    end
end

-- 设置改了：页面开着就重画；战斗日志几个开关（raid.cl 高级日志 / raid.clrec 自动录制 / raid.clstop 离开停）改了 = 按现在在不在团本重判一次
function R.OnSetting(id)
    if (id == "raid.cl" or id == "raid.clrec" or id == "raid.clstop") and R.CL and R.CL.CLCheck then pcall(R.CL.CLCheck) end
    if type(id) == "string" and id:sub(1, 7) == "raid.bw" and R.BW and R.BW.Zone then pcall(R.BW.Zone) end
    if type(id) == "string" and id:sub(1, 7) == "raid.fm" and R.FM and R.FM.Zone then pcall(R.FM.Zone) end
    if type(id) == "string" and id:sub(1, 7) == "raid.dl" and R.DL and R.DL.Zone then pcall(R.DL.Zone); pcall(R.DL.Save) end
    if type(id) == "string" and id:sub(1, 8) == "raid.cmd" and R.CMD and R.CMD.Zone then pcall(R.CMD.Zone) end
    if R.Page and R.Page.Refresh then pcall(R.Page.Refresh) end
end

-- 行内小按钮（「改」「删」「邀请」「+」「-」）：只有字、悬停变亮。⛔ 别用 ns.Button（换皮按钮一个好几层贴图，行里几十个太占内存）
function R.TextButton(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 40, h or 18)
    local s = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    s:SetPoint("CENTER", 0, 0)
    if b.SetFontString then b:SetFontString(s) end
    if b.SetHighlightFontObject then b:SetHighlightFontObject("GameFontHighlightSmall") end
    b:SetText(text or "")
    return b
end

function R.Print(msg) if ns.Print then ns.Print(msg) end end

-- 各模块初始化（文件都跑完后，由 RaidPage.lua 末尾调；每个 pcall，一个出错不连累别的）
-- 12-15 BUG：网易DD 单文件夹包（gi_forever_pack DD_FOLD）把这个子插件的文件并进主插件 toc → 文件在主插件 ADDON_LOADED（ns.InitDB）之前就执行，
--   RaidPage.lua 末尾调到这里时 ns.db 还是 nil → GoldRun / CombatLog / BossWarn / FungalMark / DeathLog 的 Init 全报「attempt to index field 'db'」，
--   而且 R.inited 已置 true、以后再也不补跑 = DD 用户这几个模块整局失效。
--   修法：ns.db 没就绪 = 推迟（排进主插件 ns.modules，ADDON_LOADED 里 InitDB 之后按顺序 pcall；没有 ns.modules 时兜底 PLAYER_LOGIN），不置 inited。
--   ⛔ 别在各模块 Init 里各自 `ns.db or {}` 打补丁（写进临时表 = 存档丢）
function R.Init()
    if R.inited then return end
    if not ns.db then
        if R.deferred then return end
        R.deferred = true
        if type(ns.modules) == "table" then
            table.insert(ns.modules, function() R.Init() end)
        elseif CreateFrame then
            local f = CreateFrame("Frame")
            f:RegisterEvent("PLAYER_LOGIN")
            f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); if ns.db then R.Init() end end)
        end
        return
    end
    R.inited = true
    for _, m in ipairs({ ns.RaidScan, ns.RaidScanRoster, ns.GoldRun, R.CL, R.BW, R.FM, R.DL, R.ASG, R.AI, R.CMD }) do
        if type(m) == "table" and m.Init then
            local ok, err = pcall(m.Init)
            if not ok then R.Print("|cffff6060团本 init: " .. tostring(err) .. "|r") end
        end
    end
    pcall(R.AppendSettings)
    if R.ASG and R.ASG.AppendSettings then pcall(R.ASG.AppendSettings) end   -- 12-10 任务分配（RaidAssign.lua）的设置排在团队扫描细项后面
    if R.AI and R.AI.AppendSettings then pcall(R.AI.AppendSettings) end   -- 12-10 自动进组 / 调小队（RaidAutoInv.lua）
    if R.CMD and R.CMD.AppendSettings then pcall(R.CMD.AppendSettings) end   -- 12-11 团长指挥（RaidCmdStub.lua）
end
