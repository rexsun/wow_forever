-- 帐篷蹭露营（11-08 用户截图「能不能构思一个看到帐篷自动检测，弹出，选择是否密语，自动请求加入队伍蹭露营的功能」
--   +「蹭完以后自动感谢」）。
--   1. 发现：插件拿不到世界物体列表 → 鼠标指到帐篷时读提示框（第 1 行带「帐篷」、某行「由 XXX 放置」）认出帐篷和主人
--   2. 弹一条：「附近有 XXX 放的帐篷，密他求组蹭露营？」[密语求组] [不用]；⛔ 不点不发（不主动给陌生人发密语），
--      同一个主人 30 分钟只问一次；自己的帐篷 / 已在他队里 / 已有露营效果 / 战斗中 / 副本里都不弹
--   3. 点「请求加入」→ 发系统的入队申请（C_PartyInfo.RequestInviteFromUnit）+ 密一句；⛔ 不自动接受任何邀请（11-08 用户：
--      「不要自动接收，都是等对方同意，咱们可以自动请求加入」），对方同意了才进队；进队后提示在帐篷旁坐下 60 秒
--   4. 感谢：跟主人同队过、之后离队 → 自动密一句谢谢（每个主人一次）；12-15 起默认关，/gi camp thank on 或设置页「帐篷蹭露营」勾上才发
--   5. 探针：提示框原文 + 帐篷附近增益变化记进存档，/gi camp probe 弹框复制（露营增益是哪个、英文客户端格式都等它定）
local _, ns = ...
local L = ns.L

local CP = {}
ns.Camp = CP

CP.ASK_CD = 1800       -- 同一个主人多久再问
CP.NEAR = 180          -- 见到帐篷后多久内记增益变化（探针）
CP.TENT = { "帐篷", "帳篷", "[Tt]ent" }
CP.OWNER = { "由%s*(.-)%s*放置", "[Pp]laced by%s+([^>]-)%s*>?$" }
CP.BUFF = { "露营", "露營", "帐篷", "帳篷", "[Cc]amp" }   -- 露营增益名字关键词（只当线索：名字对上还得提示里写着经验才算）
-- 11-09 用户截图：「强化休息」1229451 = 1 小时内不能再从营地帐篷拿充分休息经验 → 有它就别弹（蹭了也白蹭）
CP.LOCK_IDS = { [1229451] = true }
CP.LOCK = { "强化休息", "強化休息" }
-- 11-09 /gi xp probe：帐篷经验加成 = 露营增益 1229741（30 分钟，和强化休息同时挂）
CP.TENT_IDS = { [1229741] = true }
-- GI-234 玩家「在帐篷里获得了露营增益，但是没有经验加成，再指帐篷一直提示已有帐篷增益」：
--   没进主人队伍时站在帐篷里也会挂一个「露营」类效果，名字撞上关键词就被当成「已有帐篷经验」→ 永远不弹。
--   → 只有真带经验加成的才算：ID 1229741（提示读得到却没写经验也不算）/ 名字像露营且提示里写着经验；
--     读不到、保密值一律不算已有（宁可多弹一次，也不能挡住蹭帐篷）
CP.XP_WORDS = { "经验", "經驗", "[Ee]xperience", "XP" }
-- 11-11 用户截图「营火在附近」1283391（营火的增益，英文 Campfire 会撞上 [Cc]amp）：不是露营效果，有它照样弹
CP.BUFF_SKIP_IDS = { [1283391] = true }
CP.BUFF_SKIP = { "营火", "營火", "[Cc]ampfire" }
-- GI-309 玩家「帐篷强化休息剩余一分钟就可以允许M人」：强化休息 / 帐篷经验加成只剩 CP.SOON 秒以内 = 当成快没了，照常弹
--   （密人、等同意、进队、走过去坐下要一会儿，等坐下时冷却已经过了）；剩余时间读不到 / 保密值 = 照旧当有
CP.SOON = 60

CP.asked, CP.whispered, CP.thanked = {}, {}, {}
CP.joined = nil        -- { who, at }
CP.reqOut = nil        -- GI-483：{ who, at } 未回应的系统入队申请（RequestInviteFromUnit）
CP.seenAt = 0

local function now() return GetTime and GetTime() or 0 end
local function secret(v) return ns.Secret(v) end
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
function CP.DB()
    ns.db.camp = ns.db.camp or {}
    return ns.db.camp
end
local function on(k) return CP.DB()[k] ~= false end
function CP.Enabled() return on("on") end
function CP.BlockWhy()
    if not CP.Enabled() then return L("已关闭", "Closed") end
    if ns.QuietToday and ns.QuietToday() then return L("今天已静音（点过「今天不弹」，明天恢复）", "Muted today (resumes tomorrow)") end
    local d = CP.DB()
    if not d.maxLv and (tonumber(UnitLevel and UnitLevel("player")) or 0) >= CP.MAX_LV then return L("满级默认不弹（需勾「满级也弹」）", "Off at max level (enable at 60)") end
    if d.ctrlOnly then return L("需按住 Ctrl 指帐篷才弹", "Hold Ctrl + mouseover tent") end
    if not CP.Show and ns.ModuleAvailable and not ns.ModuleAvailable("gate") then return L("缺少子插件 GearInsight_Forever_Gate", "Missing GearInsight_Forever_Gate") end
    return nil
end
function CP.SetOn(v)
    CP.DB().on = v and true or false
    if not v then if CP.pop then CP.pop:Hide() end return end
    CP.whyNoted, CP.quietSaid = {}, nil
    local why = CP.BlockWhy()
    if why then ns.Print(L("帐篷弹窗已开，但当前仍不会自动弹：", "Tent prompt is on, but currently blocked: ") .. why) end
end
-- 11-24 GI-347「改成按 ctrl+鼠标指向弹窗，不然主城门口一直弹很烦；满级角色能不能就别弹了」：
--   ctrl（11-25 用户「按ctrl是配置项，不是都改」「默认还是直接光标移上去就是」：true = 只按 Ctrl 才弹；nil = 默认鼠标路过就弹）：原 nil = 默认开，只在按住 Ctrl 指帐篷时弹 —— 主城门口帐篷一片，路过就弹正是投诉点；第一次没按 Ctrl 路过帐篷时聊天框说一次怎么用
--   maxLv（nil = 默认满级不弹，true = 满级也弹）：60 级拿不到经验，弹了没用
--   12-07 群友截图「咋就不弹窗口了」（勾了只按 Ctrl）→ 用户「这个删了吧，不需要这个配置」「只要有开关就行」：「只按 Ctrl 才弹」整项去掉，老存档 ctrl 不再读
--   12-09 GI-444 玩家「之前有按下 ctrl 然后点击帐篷出现弹窗的选项，这次更新之后没有了，希望恢复」→ 用户：恢复，换新存档键、默认关：
--     ctrlOnly（true = 只按 Ctrl 才弹；nil = 默认路过就弹）；老键 ctrl 继续不读（12-07 前勾过的老存档不会又自己生效）
--   设置页 camp.maxLv / camp.ctrlOnly 直接读写这两个键（内核内存紧，不另包函数）
CP.MAX_LV = 60
local function short(n) n = str(n); return n and (n:match("^([^%-]+)") or n) or nil end

local function anyMatch(s, pats)
    for _, p in ipairs(pats) do if s:find(p) then return true end end
    return false
end

-- 提示框几行 → 是不是帐篷、主人是谁
function CP.Parse(lines)
    local first = str(lines[1])
    if not first or not anyMatch(first, CP.TENT) then return false end
    for i = 1, #lines do
        local s = str(lines[i])
        if s then
            for _, p in ipairs(CP.OWNER) do
                local who = s:match(p)
                who = who and who:gsub("^[<%s]+", ""):gsub("[>%s]+$", "")
                if who and who ~= "" then return true, who end
            end
        end
    end
    return true, nil
end

-- 自己的全名（《无限》名字带姓：GetUnitName("player", true) 回「名 姓」）
local function isMe(who)
    local me = str(UnitName and UnitName("player"))
    if not me then return false end
    if who == me then return true end
    if GetUnitName then
        local ok, full = pcall(GetUnitName, "player", true)
        full = ok and short(full)
        if full and who == full then return true end
    end
    return false
end

-- 跟谁同队（名字可能带姓 / 带服务器）
function CP.InGroupWith(who)
    if not who or not (IsInGroup and IsInGroup()) then return false end
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, n do
        local u = raid and ("raid" .. i) or ("party" .. i)
        local nm
        if GetUnitName then
            local ok, v = pcall(GetUnitName, u, true)
            nm = ok and short(v)
        end
        if not nm and UnitName then nm = short(UnitName(u)) end
        if nm and (nm == who or who:sub(1, #nm + 1) == nm .. " " or nm:sub(1, #who + 1) == who .. " ") then return true end
    end
    return false
end

-- 身上有没有露营效果
local function eachBuff(fn, filter)
    filter = filter or "HELPFUL"
    for i = 1, 40 do
        local name, sid, exp
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, filter)
            if not ok or not a then break end
            name, sid, exp = a.name, a.spellId, a.expirationTime
        elseif UnitBuff then
            local ok, n, _, _, _, _, e, _, _, s = pcall(filter == "HARMFUL" and UnitDebuff or UnitBuff, "player", i)
            if not ok or not n then break end
            name, sid, exp = n, s, e
        else break end
        exp = (exp ~= nil and not secret(exp)) and tonumber(exp) or nil
        if fn(str(name), (sid ~= nil and not secret(sid)) and tonumber(sid) or nil, i, filter, exp) then return true end
    end
    return false
end

-- 增益的鼠标提示原文（读不到 / 保密值 → nil）
function CP.AuraTip(i, filter)
    if not (C_TooltipInfo and C_TooltipInfo.GetUnitAura) then return nil end
    local ok, d = pcall(C_TooltipInfo.GetUnitAura, "player", i, filter)
    if not ok or type(d) ~= "table" or type(d.lines) ~= "table" then return nil end
    local t = {}
    for _, ln in ipairs(d.lines) do
        local s = type(ln) == "table" and str(ln.leftText)
        if s then t[#t + 1] = s end
    end
    return #t > 0 and table.concat(t, " ") or nil
end

-- 这个增益算哪类：lockout（强化休息冷却）/ xp（真带经验的帐篷加成）/ nonxp（名字像露营但没经验）/ nil（不相干）
--   tip = 鼠标提示原文；nil = 读不到
function CP.TentKind(name, sid, tip)
    if (sid and CP.BUFF_SKIP_IDS[sid]) or (name and anyMatch(name, CP.BUFF_SKIP)) then return nil end
    if (sid and CP.LOCK_IDS[sid]) or (name and anyMatch(name, CP.LOCK)) then return "lockout" end
    local byId = sid and CP.TENT_IDS[sid]
    if not byId and not (name and anyMatch(name, CP.BUFF)) then return nil end
    local xp = tip and anyMatch(tip, CP.XP_WORDS)
    if byId then
        if tip and not xp then return "nonxp" end   -- 提示读到了却没写经验：不当成加成
        return "xp"
    end
    return xp and "xp" or "nonxp"                   -- 只靠名字的：提示里得写着经验（读不到不算）
end

-- 返回 has, 效果名, 原因（"xp" 已有帐篷经验 / "lockout" 强化休息冷却）, 名字像露营但没经验的那个效果名
function CP.HasCampBuff()
    local found, kind, nonxp
    CP.soon = nil
    local function hit(name, sid, i, filter, exp)
        local tentish = (sid and (CP.TENT_IDS[sid] or CP.LOCK_IDS[sid])) or (name and (anyMatch(name, CP.BUFF) or anyMatch(name, CP.LOCK)))
        if not tentish then return false end
        local k = CP.TentKind(name, sid, CP.AuraTip(i, filter))
        if k == "xp" or k == "lockout" then
            local left = exp and exp > 0 and exp - now()
            if left and left <= CP.SOON then CP.soon = { name = name or tostring(sid), left = math.max(0, math.ceil(left)) }; return false end
            found, kind = name or tostring(sid), k; return true
        end
        if k == "nonxp" then nonxp = nonxp or name or tostring(sid) end
        return false
    end
    -- 强化休息这类冷却可能挂成减益，两边都看
    if eachBuff(hit) or eachBuff(hit, "HARMFUL") then return true, found, kind end
    return false, nil, nil, nonxp
end

-- ---------- 探针 ----------
local function probeAdd(line)
    local d = CP.DB()
    d.probe = d.probe or {}
    for _, l in ipairs(d.probe) do if l == line then return end end
    if #d.probe >= 60 then table.remove(d.probe, 1) end
    d.probe[#d.probe + 1] = line
end
local lastBuffs
function CP.OnAura()
    local cur = {}
    eachBuff(function(name, sid) if name or sid then cur[(sid or 0) .. ":" .. (name or "?")] = true end; return false end)
    if lastBuffs and now() - CP.seenAt < CP.NEAR then
        for k in pairs(cur) do if not lastBuffs[k] then probeAdd("buff+ " .. k .. (IsInGroup and IsInGroup() and " grp" or " solo")) end end
        for k in pairs(lastBuffs) do if not cur[k] then probeAdd("buff- " .. k) end end
    end
    lastBuffs = cur
    CP.LockWatch()
end

-- 12-03 GI-413「帐篷经验冷却好了，最好能提示，有的时候可能打怪的时候就给忘了」：
--   看得见强化休息时记下到期时间，定时到点再看一眼 —— 没了就屏幕中间 + 聊天框 + 提示音一次（ns.LootNotice）
--   ⛔ 不按「这次 UNIT_AURA 看不见」判结束：战斗中增益可能是保密值读不到，会误报；满级 / 设置「强化休息冷却好了提醒我」关掉不提示
local function isLock(n, s, _, _, exp)
    if (s and CP.LOCK_IDS[s]) or (n and anyMatch(n, CP.LOCK)) then CP.lockExp = exp; return true end
    return false
end
function CP.LockWatch()
    CP.lockExp = nil
    if not (eachBuff(isLock) or eachBuff(isLock, "HARMFUL")) then return end
    local e = CP.lockExp
    if e and e > now() and e ~= CP.lockAt and C_Timer then
        CP.lockAt = e   -- 强化休息被刷新（又蹭了一次）：换新的到期时间，旧定时到点对不上就不管
        C_Timer.After(e - now() + 1, function() if CP.lockAt == e then CP.lockAt = nil; pcall(CP.LockDone) end end)
    end
end
function CP.LockDone()
    if CP.DB().ready == false or (tonumber(UnitLevel and UnitLevel("player")) or 0) >= CP.MAX_LV then return end
    if eachBuff(isLock) or eachBuff(isLock, "HARMFUL") then return end
    if ns.LootNotice then ns.LootNotice(L("帐篷经验冷却好了（强化休息结束）：现在放帐篷 / 蹭帐篷又有经验加成了", "Empowered Rest is over: tents give bonus XP again")) end
end

-- 11-09 用户截图「为啥不弹了？」：不弹时第二个返回值说原因（ReadTooltip 在聊天框提示一次，免得以为坏了）
function CP.CanOffer(who)
    if not who or isMe(who) then return false end
    if not on("on") then return false, "off" end
    local d = CP.DB()
    if not d.maxLv and (tonumber(UnitLevel and UnitLevel("player")) or 0) >= CP.MAX_LV then return false, "max" end   -- GI-409：满级不弹也说一句
    if d.ctrlOnly and not (CP.ctrlHeld or (IsControlKeyDown and IsControlKeyDown())) then return false, "ctrl" end   -- GI-444
    if InCombatLockdown and InCombatLockdown() then return false end
    if IsInInstance then local inst = IsInInstance(); if inst then return false end end
    -- GI-384 / GI-407：求组窗正开着（提示框会连着刷好几次）不再说「问过」；经验页自己点「附近 XX 的帐篷」不受 30 分钟限制
    if CP.pop and CP.pop.owner == who and CP.pop:IsShown() then return false end
    if not CP.click and now() - (CP.asked[who] or -1e9) < CP.ASK_CD then return false, "asked" end
    if CP.InGroupWith(who) then return false end
    local has, buff, kind, nonxp = CP.HasCampBuff()
    if has then return false, (kind == "lockout") and "lockout" or "buff", buff end
    CP.nonxp = nonxp   -- 身上有「露营」但没经验：照样弹，弹窗里说一句
    return true
end

-- GI-227 玩家「关了之后一直在聊天频道提示，太烦人了」：原来按「原因+主人」各 10 分钟一次，帐篷多的地方就刷屏
-- → 只按原因算：自己关掉的（off）本次登录只说一次；buff / asked 不分主人 30 分钟一次
CP.WHY_CD = 1800
CP.whyNoted = {}
function CP.NoteWhy(who, why, extra)
    if not why then return end
    if why == "off" or why == "max" or why == "ctrl" or why == "gate" then
        if CP.whyNoted[why] then return end
    elseif now() - (CP.whyNoted[why] or -1e9) < CP.WHY_CD then return end
    CP.whyNoted[why] = now()
    local slash = ns.SlashHint or "/gi"
    local msg
    if why == "off" then
        msg = string.format(L("看到 %s 的帐篷，但帐篷蹭露营提示是关的（点过「不再提示」）：设置页「界面」栏或 %s camp on 打开（本次登录不再说）",
            "Saw %s's tent, but tent prompts are off - turn on in Settings or with %s camp on (won't repeat this session)"), who, slash)
    elseif why == "ctrl" then
        -- GI-444：勾了「只按 Ctrl 才弹」的人路过帐篷没弹，说一次（12-07 群友勾了以为插件坏了）
        msg = string.format(L("看到 %s 的帐篷，没弹：你勾了「只按 Ctrl 才弹」，按住 Ctrl 再指就弹（帐篷设置里可取消；本次登录不再说）",
            "Saw %s's tent: you chose Ctrl-only - hold Ctrl and point again"), who)
    elseif why == "max" then
        -- GI-409 玩家「1.8.0 鼠标移动到帐篷上没有蹭帐篷提示，设置里已经打开了」：满级默认不弹原来一声不吭，像坏了
        msg = string.format(L("看到 %s 的帐篷，没弹：满级拿不到帐篷经验，默认不弹（「升级 · 经验加成」页的帐篷设置里勾「满级（60 级）也弹」；本次登录不再说）",
            "Saw %s's tent, not prompting: no tent XP at max level (Settings: \"Also at max level\"; won't repeat this session)"), who)
    elseif why == "buff" then
        msg = string.format(L("看到 %s 的帐篷，没弹：你身上已有带经验加成的帐篷效果「%s」（不用再蹭）",
            "Saw %s's tent, not prompting: you already have the tent XP bonus \"%s\""), who, extra or "?")
    elseif why == "lockout" then
        msg = string.format(L("看到 %s 的帐篷，没弹：你身上有「%s」（1 小时内帐篷给不了经验，蹭了也白蹭）",
            "Saw %s's tent, not prompting: you have \"%s\" (no tent XP for 1 hour)"), who, extra or "?")
    elseif why == "gate" then
        msg = L("看到帐篷，没弹：缺少或未启用子插件 GearInsight_Forever_Gate（人物选择界面插件列表里勾上它）",
            "Saw a tent, not prompting: GearInsight_Forever_Gate sub-addon is missing or disabled")
    elseif why == "asked" then
        local left = math.ceil((CP.ASK_CD - (now() - (CP.asked[who] or 0))) / 60)
        msg = string.format(L("看到 %s 的帐篷，没弹：30 分钟内弹过这个主人的求组窗（还有 %d 分钟）",
            "Saw %s's tent, not prompting: already prompted for this owner (%d min left)"), who, left)
    end
    if msg then ns.Print(msg) end
end

-- 11-24 内核减肥：弹窗 / 求组密语 / /who 查图 / 离队感谢 / /gi camp 搬进按需加载的 GearInsight_Forever_Gate（CampAsk.lua）。
--   这里只判断弹不弹（不弹的原因照旧在聊天框说），真要弹才加载；子插件加载不上 = 不弹（登录时 LazyModule 已提示安装不完整）
function CP.Load()
    if not CP.Show and ns.ModLoad then ns.ModLoad("gate") end
    return CP.Show ~= nil
end
function CP.Offer(who)
    local can, why, extra = CP.CanOffer(who)
    if not can then CP.NoteWhy(who, why, extra); return false end
    if not CP.Load() then CP.NoteWhy(who, "gate"); return false end
    -- GI-384 / GI-407 玩家「所有新发现的帐篷都报 30 分钟内已经问过这个主人」「显示 30 分钟问过，但是并没有」：
    --   原来先记「问过」再弹，窗没弹出来（今天点过「今天不弹」）也记上了 → 之后每顶新帐篷都说问过。真弹出来才记
    if not CP.Show(who) then return false end
    CP.asked[who] = now()
    return true
end


-- ---------- 读提示框 ----------
function CP.ReadTooltip(tt, data)
    tt = tt or GameTooltip
    if tt ~= GameTooltip or not tt.NumLines then return end
    -- 自己插件的提示（经验加成提醒条的「帐篷经验」图标）不是世界里的帐篷，别当成帐篷记探针
    local owner = tt.GetOwner and tt:GetOwner()
    local oname = owner and owner.GetName and str(owner:GetName())
    if oname and oname:find("^GearInsight") then return end
    local p = owner and owner.GetParent and owner:GetParent()
    local pname = p and p.GetName and str(p:GetName())
    if pname and pname:find("^GearInsight") then return end
    local n = tonumber(tt:NumLines()) or 0
    local lines = {}
    for i = 1, math.min(n, 6) do
        local fs = _G["GameTooltipTextLeft" .. i]
        lines[i] = fs and fs.GetText and fs:GetText() or nil
    end
    local tent, who = CP.Parse(lines)
    if (not tent or not who) and type(data) == "table" and type(data.lines) == "table" then
        local dl = {}
        for i = 1, math.min(#data.lines, 6) do
            local ln = data.lines[i]
            dl[i] = type(ln) == "table" and ln.leftText or nil
        end
        local t2, w2 = CP.Parse(dl)
        if t2 and (not tent or w2) then tent, who, lines = t2, w2, dl end
    end
    if not tent then return end
    CP.seenAt = now()
    CP.seenWho = who   -- 11-17 经验加成「附近有 XX 的帐篷」用（XpCheck.lua）
    local raw = {}
    for i = 1, #lines do raw[#raw + 1] = str(lines[i]) or "?" end
    probeAdd("tip " .. table.concat(raw, " | "))
    if who then CP.Offer(who) end
end

table.insert(ns.modules, function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
        local t = TooltipDataProcessor.AllTypes or (Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object)
        if t then TooltipDataProcessor.AddTooltipPostCall(t, function(tt, data) pcall(CP.ReadTooltip, tt, data) end) end
    end
    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnShow", function(tt) pcall(CP.ReadTooltip, tt) end)
    end
end)

-- ---------- 别人申请加入我的队伍（我放帐篷时一堆人「申请加入」）----------
-- 11-09 用户「增加一个单人（没组队的情况下）自动接收的选项，默认关闭, 自动拒绝……，默认关闭」→ 实测「自动拒绝能用」
--   → 「错了，只主动拒绝露营申请的人」「不是所有的」：拒绝只针对来蹭露营的申请。怎么认：
--     · 对方用本插件「请求加入」：除了那句密语，还发一个插件暗号（GIFCAMP ask）；
--     · 没装插件的：申请前后 2 分钟内密过我带「帐篷 / 露营 / 营地 / tent / camp」的话；
--     · 什么都没说直接申请的：分不清来意 → 不动，系统弹框留给玩家。
--   单人自动同意不分来意（没组队时谁申请都同意）；同一个人两个都命中时拒绝优先。只处理「申请加入」这一种确认。
--   官方接口：GROUP_INVITE_CONFIRMATION → GetNextPendingInviteConfirmation → GetInviteConfirmationInfo → RespondToInviteConfirmation
--   （11-09 用户实测无限客户端里插件能调）。调失败就留着系统弹框让玩家自己点，并只提示一次
CP.PREFIX = "GIFCAMP"
CP.CAMP_WORDS = { "帐篷", "帳篷", "露营", "露營", "营地", "營地", "[Tt]ent", "[Cc]amp" }
CP.ASK_WIN = 120       -- 秒：申请前后多久内的密语 / 暗号算「来蹭露营」
CP.REQ_NOTE_CD = 600   -- 同一个人的「已自动处理」聊天提示多久一次（被刷屏时别跟着刷）
CP.reqNoted, CP.campAsk, CP.reqWait = {}, {}, {}
local function sameName(a, b)
    a, b = short(a), short(b)
    if not a or not b then return false end
    if a == b then return true end
    return a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end
function CP.NoteCampAsk(sender)
    local s = short(sender)
    if s then CP.campAsk[s] = now() end
end
function CP.IsCampAsk(name)
    local t = now()
    for k, at in pairs(CP.campAsk) do
        if t - at > CP.ASK_WIN then CP.campAsk[k] = nil
        elseif sameName(k, name) then return true end
    end
    return false
end
function CP.OnWhisper(text, sender)
    text = str(text)
    if text and anyMatch(text, CP.CAMP_WORDS) then CP.NoteCampAsk(sender) end
end
local function confirmInfo(guid)
    local f = (C_PartyInfo and C_PartyInfo.GetInviteConfirmationInfo) or GetInviteConfirmationInfo
    if not f then return nil end
    local ok, ctype, name = pcall(f, guid)
    if not ok then return nil end
    return ctype, str(name)
end
-- 这条申请怎么处理：decline / accept / wait（像是来蹭露营但暗号 / 密语还没到，等一下再看）/ nil（不动）
function CP.ReqAction(name, waited)
    local d = CP.DB()
    if d.reqDecline then
        if CP.IsCampAsk(name) then return "decline" end
        if not waited then return "wait" end   -- 申请先到、密语后到：等 3 秒再看一次
    end
    if d.reqAcceptSolo and not (IsInGroup and IsInGroup()) then return "accept" end
    return nil
end
function CP.OnInviteConfirmation(waited)
    local d = CP.DB()
    if not (d.reqDecline or d.reqAcceptSolo) then return end
    local nextF = GetNextPendingInviteConfirmation or (C_PartyInfo and C_PartyInfo.GetNextPendingInviteConfirmation)
    local respond = RespondToInviteConfirmation or (C_PartyInfo and C_PartyInfo.RespondToInviteConfirmation)
    if not (nextF and respond) then return end
    local REQ = _G.LE_INVITE_CONFIRMATION_REQUEST or (Enum and Enum.InviteConfirmationType and Enum.InviteConfirmationType.Request) or 1
    for _ = 1, 10 do   -- 一次可能排着好几个
        local okG, guid = pcall(nextF)
        if not okG or not guid then break end
        local ctype, name = confirmInfo(guid)
        if ctype ~= REQ then break end   -- 不是「申请加入」：留给玩家自己处理
        local act = CP.ReqAction(name, waited or CP.reqWait[guid])
        if act == "wait" then
            if not CP.reqWait[guid] and C_Timer and C_Timer.After then
                CP.reqWait[guid] = true
                C_Timer.After(3, function() pcall(CP.OnInviteConfirmation, true) end)
            end
            break
        end
        if not act then break end   -- 不是来蹭露营的、也不自动同意：系统弹框留着
        CP.reqWait[guid] = nil
        local accept = act == "accept"
        local ok = pcall(respond, guid, accept)
        if not ok then
            if not CP.reqFailNoted then
                CP.reqFailNoted = true
                ns.Print(L("自动处理入队申请失败（这个客户端不让插件代点），请手动点同意 / 拒绝", "Couldn't auto-handle the join request - please click it yourself"))
            end
            break
        end
        if StaticPopup_Hide then pcall(StaticPopup_Hide, "GROUP_INVITE_CONFIRMATION") end
        local who = short(name) or "?"
        if now() - (CP.reqNoted[who] or -1e9) > CP.REQ_NOTE_CD then
            CP.reqNoted[who] = now()
            ns.Print(string.format(accept and L("已自动同意 %s 的入队申请（单人时自动同意，设置里可关）", "Auto-accepted %s's join request")
                or L("已自动拒绝 %s 的蹭露营申请（设置里可关）", "Auto-declined %s's tent request"), who))
        end
        if accept then break end   -- 同意一个就进了队，后面的按「有队伍」处理（留给玩家）
    end
end

-- GI-483：清理客户端因前一次 RequestInviteFromUnit 未回应卡住的假组队状态（仅非真队伍时调 LeaveParty）
CP.SYS_DONE = { "拒绝", "拒絕", "declined", "取消", "canceled", "cancelled", "已经在", "已經在", "already in", "未找到", "No player", "无法加入", "無法加入" }
function CP.ClearReq()
    local had = CP.reqOut ~= nil
    CP.reqOut = nil
    if IsInGroup and IsInGroup() then return false end
    local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
    if leave then
        local ok = pcall(leave)
        return ok and had
    end
    return false
end

local ev = CreateFrame("Frame")
CP._ev = ev
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, CP.PREFIX) end
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "GROUP_INVITE_CONFIRMATION", "PARTY_INVITE_REQUEST", "CHAT_MSG_SYSTEM", "CHAT_MSG_WHISPER", "CHAT_MSG_ADDON", "WHO_LIST_UPDATE", "MODIFIER_STATE_CHANGED" }) do
    local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
    if valid then pcall(ev.RegisterEvent, ev, e) end
end
if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player") else pcall(ev.RegisterEvent, ev, "UNIT_AURA") end
ev:SetScript("OnEvent", function(_, e, a1, a2, a3, a4)
    if not ns.db then return end
    if e == "UNIT_AURA" then if a1 == "player" then pcall(CP.OnAura) end
    elseif e == "GROUP_INVITE_CONFIRMATION" then pcall(CP.OnInviteConfirmation)
    elseif e == "PARTY_INVITE_REQUEST" then
        -- GI-483：之前发过系统入队申请且对方未回应时，收到新邀请先尝试清理残留申请状态，避免后续邀请无法进队
        if CP.reqOut and not (IsInGroup and IsInGroup()) then
            local cleared = CP.ClearReq()
            if not cleared then
                ns.Print(L("提示：之前蹭帐篷的入队申请尚未回应，若点接受无法进队，请输入 /gi camp clear 清理后再进", "Note: a prior tent join request had no reply; if accepting fails, type /gi camp clear first"))
            end
        end
    elseif e == "CHAT_MSG_SYSTEM" then
        if CP.reqOut then
            local s = str(a1)
            if s and anyMatch(s, CP.SYS_DONE) then CP.reqOut = nil end
        end
    elseif e == "CHAT_MSG_WHISPER" then pcall(CP.OnWhisper, a1, a2)
    elseif e == "CHAT_MSG_ADDON" then if a1 == CP.PREFIX and a2 == "ask" then pcall(CP.NoteCampAsk, a4) end
    elseif e == "WHO_LIST_UPDATE" then if CP.pendingWho then pcall(CP.OnWho) end
    elseif e == "MODIFIER_STATE_CHANGED" then
        -- GI-444：已经指着帐篷再按下 Ctrl → 世界物体的提示框不会重画，这里重读一次（ReadTooltip 只认帐篷）
        if a2 == 1 and (a1 == "LCTRL" or a1 == "RCTRL") and CP.DB().ctrlOnly and GameTooltip and GameTooltip:IsShown() then CP.ctrlHeld = true; pcall(CP.ReadTooltip, GameTooltip); CP.ctrlHeld = nil end
    else
        if IsInGroup and IsInGroup() then CP.reqOut = nil end
        if CP.OnRoster then pcall(CP.OnRoster) end
    end
end)

-- ---------- /gi camp：真处理函数在 _Gate 的 CampAsk.lua，第一次敲时加载 ----------
ns.ExtraSlash = ns.ExtraSlash or {}
local campSlash
campSlash = function(rest, rawRest)
    local f = CP.Load() and ns.ExtraSlash.camp
    if f and f ~= campSlash then return f(rest, rawRest) end
end
ns.ExtraSlash.camp = campSlash

-- 11-17「这些弹出的功能都确保能永久关闭」：弹窗「不再提示」关掉的从设置页「窗口与提醒」找回（和功能中心「帐篷蹭露营」同一个存档键 camp.on）
if ns.RegisterWindow then ns.RegisterWindow({ key = "campPop", order = 35, title = function() return L("帐篷蹭露营弹窗", "Tent prompt") end,
    state = function()
        return CP.BlockWhy() or L("鼠标指到别人的帐篷时弹出", "Pops up when you mouse over someone's tent")
    end,
    actions = function()
        local on = CP.Enabled()
        local list = { { text = on and L("关闭", "Turn off") or L("打开", "Turn on"), fn = function() CP.SetOn(not on) end } }
        if on then
            local d = CP.DB()
            if not d.maxLv and (tonumber(UnitLevel and UnitLevel("player")) or 0) >= CP.MAX_LV then
                list[#list + 1] = { text = L("满级也弹", "Enable at 60"), fn = function() d.maxLv = true end }
            elseif d.ctrlOnly then
                list[#list + 1] = { text = L("取消按Ctrl", "Disable Ctrl-only"), fn = function() d.ctrlOnly = nil end }
            end
        end
        return list
    end }) end
