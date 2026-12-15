-- 11-10 用户（截图右侧「组队」抽屉）：「组队」下面两个子页签：任务组队（原来的附近同任务）+ 副本组队（这里）。
--   副本组队 = 读聊天频道（综合 / 交易 / 寻求组队 / 大脚世界频道……所有加入的频道）里的组队消息：
--   求组：最上面选我的职责（坦克 / 治疗 / 伤害输出；只能打输出的职业另外两个置灰、自动选输出）→
--         下面列出识别到的组队消息：副本名 + 建议等级 + 缺什么职责（没写就写「没写职责」）+ 谁 · 多久前 → 「申请」=
--         自动私聊队长（带我的职业 / 等级 / 职责）；之后 10 分钟内只自动接受这个队长的组队邀请（用户 11-10 选「只自动接我密过的队长」）
--   组队（11-27 原「招人」页签改名）：选副本（显示建议等级）+ 等级范围拖动条（最低 / 最高）+ 需要的职责多选 + 发到哪些频道 → 一键发到勾选的频道；
--         发完 15 分钟内密我的人列在下面，点「邀请」；11-13 起这份名单存进存档一直留着（重新喊话 / 重载不清），「清空」/ 行尾 × 才删
--   ⛔ 发频道 / 私聊 / 邀请都只在按钮点击里调（硬件事件）；读聊天只注册 CHAT_MSG_CHANNEL / CHAT_MSG_WHISPER，不碰暴雪聊天框
--   界面挂进 QuestMates 抽屉的 d.lfg 盖板（ns.BuildDungeonPanel），没加载这个文件 = 抽屉和以前一样
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local CL = function(cn, en) return ns.ChatL(cn, en) end   -- 11-19 对外说的话（喊话 / 申请 / 反问 / 复制到群）走对外说话语言

-- 11-13 界面重构第 5 期：DC 表本身、存档、前缀、名字 / 人数小工具、满员通知、交易法师要吃喝搬进登录加载的
--   GearInsight_Forever_Group/DungeonChatCore.lua（法师吃喝也要用）；这里是面板 + 读频道 + 来密我的人 + 自动反问，打开副本组队才加载
local DC = ns.DungeonChat
if not DC then return end
local now, clean, short, lowerAscii = DC._now, DC._clean, DC.Short, DC.LowerAscii
local me, fullName, isMe = DC._me, DC.FullName, DC._isMe
-- 11-28 鼠标提示共用（QuestMatesUI.lua 的 ns.GTip / ns.TipHide，省内存）；那边没加载就退回最简单的
local HIDE = ns.TipHide or function() GameTooltip:Hide() end
local tip = ns.GTip or function(b, head, body)
    b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(head, 1, 0.82, 0); GameTooltip:AddLine(type(body) == "string" and body or "", 1, 1, 1, true); GameTooltip:Show() end)
    b:SetScript("OnLeave", HIDE)
end

-- ---------- 副本表：名字 + 建议等级（ns.Data.leveling.dungeons）+ 常用叫法 ----------
-- 叫法照国服聊天习惯；英文缩写按整词认（%f 边界；⛔ 用 a-z0-9 字节范围，别用 %a / %w：跟区域设置走，中文字节可能被当成字母），「DM」死亡矿井 / 厄运之槌两边都有人叫，不认
local ALIAS = {
    ["怒焰裂谷"] = { "怒焰", "rfc" }, ["哀嚎洞穴"] = { "哀嚎", "wc", "哀嚎洞" }, ["死亡矿井"] = { "死矿", "死亡矿井", "vc" },
    ["影牙城堡"] = { "影牙", "sfk", "sk" }, ["黑暗深渊"] = { "黑暗深渊", "黑暗", "深渊", "bfd" }, ["暴风城监狱"] = { "监狱", "stockade", "stocks" },
    ["血色修道院"] = { "血色", "sm", "smgy", "smlib", "smarm", "smcath", "墓地", "图书馆", "军械库", "武器库", "大教堂", "教堂" },
    ["诺莫瑞根"] = { "诺莫瑞根", "诺莫", "矮子", "gnomer", "gnome" }, ["剃刀沼泽"] = { "剃刀沼泽", "沼泽", "rfk" }, ["剃刀高地"] = { "剃刀高地", "高地", "rfd" },
    ["奥达曼"] = { "奥达曼", "uld", "ulda" }, ["祖尔法拉克"] = { "祖尔", "zf", "zul" }, ["玛拉顿"] = { "玛拉顿", "玛拉", "mara" },
    ["沉没的神庙"] = { "神庙", "阿塔哈卡", "st" }, ["黑石深渊"] = { "黑石深渊", "brd" },
    ["厄运之槌"] = { "厄运", "dme", "dmw", "dmn" }, ["黑石塔下层"] = { "黑下", "黑石塔下", "lbrs" },
    ["黑石塔上层"] = { "黑上", "黑石塔上", "ubrs" }, ["通灵学院"] = { "通灵", "scholo", "scholomance", "通灵学院" },
    ["斯坦索姆"] = { "斯坦索姆", "斯坦", "stsm", "strat", "strath" },
}
local WINGS = { "墓地", "图书馆", "军械库", "武器库", "大教堂", "东区", "西区", "北区", "正门", "主门", "侧门", "后门" }

local function range(s)
    local a, b = tostring(s or ""):match("(%d+)%D+(%d+)")
    if a then return tonumber(a), tonumber(b) end
    local x = tonumber(tostring(s or ""):match("(%d+)"))
    return x, x
end

function DC.Dungeons()
    if DC._dungeons then return DC._dungeons end
    local out = {}
    local src = ns.Data and ns.Data.leveling and ns.Data.leveling.dungeons or {}
    for _, d in ipairs(src) do
        local lo, hi = range(d.lv)
        local keys = { d.n }
        for _, a in ipairs(ALIAS[d.n] or {}) do keys[#keys + 1] = a end
        if d.nEn and d.nEn ~= "" then keys[#keys + 1] = lowerAscii(d.nEn) end
        out[#out + 1] = { n = d.n, en = d.nEn or d.n, lo = lo or 1, hi = hi or 60, keys = keys }
    end
    DC._dungeons = out
    return out
end

-- ---------- 识别一条聊天 ----------
-- 11-10 用户截图「SK 有吗」：「有吗 / 有没有」也算求组（问有没有队）
local LFG_WORDS = { "求组", "求带", "求队", "找队", "有队吗", "带一个", "带个", "有吗", "有没有", "组我", "带我", "算我", "lfg", "lookingforgroup" }
local LFM_WORDS = { "缺", "差", "来个", "来一个", "来位", "招", "速来", "组人", "密我", "m我", "lfm", "+1", "来人",
    -- 11-10 用户截图「大脚和组队频道都要看啊」：大脚世界频道常见「黑暗深渊来T奶」「深渊任务队来TN」「血色4本 清任务来DPS」「N4=1」
    "来t", "来n", "来奶", "来坦", "来d", "来治疗", "来输出", "来法", "来猎", "来战", "来骑", "来牧", "来萨", "来术", "来贼", "来德", "来aa",
    "来两", "来俩", "来三", "来1", "来2", "来3", "任务队", "队来", "清任务",
    -- 11-19 外服英文招人（认词时已去空格）：LF1M / LF tank / need heal
    "lf1m", "lf2m", "lf3m", "lf4m", "lftank", "lfheal", "lfdps", "needtank", "needheal", "needdps" }
-- 职责词 / 去颜色码 / 认词：11-13 搬进小核（DungeonChatCore.lua，来密我的人在那边收），这里照旧用
local ROLE_WORDS, strip, has = DC.ROLE_WORDS, DC.StripCodes, DC.HasWord

local function matchDungeon(lower)
    local best, bestLen, bestKey
    for i, d in ipairs(DC.Dungeons()) do
        for _, k in ipairs(d.keys) do
            local hit
            if k:find("^[a-z0-9 ']+$") then
                hit = lower:find("%f[a-z0-9]" .. k:gsub("([^a-z0-9])", "%%%1") .. "%f[^a-z0-9]")
            else
                hit = lower:find(k, 1, true)
            end
            if hit and (not bestLen or #k > bestLen) then best, bestLen, bestKey = i, #k, k end
        end
    end
    return best, bestKey
end

-- → { d = 副本序号, wing, lfg = 是不是求组（不是招人）, roles = { TANK = true… }, lo, hi } 或 nil（不是组队消息）
-- 「适合我等级」：低 2 级以内可以跟着去；超过建议上限就不算（11-10 用户「我20级了，为啥还有13-18的」）
function DC.FitsLevel(d, lv)
    return lv >= d.lo - 2 and lv <= d.hi
end
-- 12-12 团本（HOLD 的 LfgRaids.lua 往副本表后面追加 raid = true / size = 人数）：「建议 X-Y 级」换成「60 级 · 20 人团本」；没有团本时和以前一样
local function lvText(d)
    if d.size then return string.format(L("%d 级 · %d 人团本", "Lv %d - %d-player raid"), d.lo, d.size) end
    return string.format(L("建议 %d-%d 级", "Lv %d-%d"), d.lo, d.hi)
end

-- ---------- 11-28 按需子插件 GearInsight_Forever_GroupRec（_GroupUI 内存卡 600 KB 放不下）----------
--   G团识别 / 设置、满级装等、职业职责数量 → 缺口 → 自动回复、组队页选副本弹层、面板按窗口宽高重排都在那边；
--   打开副本组队面板时（ns.BuildDungeonPanel）DC.LoadRec() 才 C_AddOns.LoadAddOn；网易DD 包并进主文件夹 = 登录就在。
--   下面是它没加载时的桩（= 以前的行为），它加载后换成完整版
local EMPTY = {}
local REC_ADDON = "GearInsight_Forever_GroupRec"
function DC.LoadRec()
    if DC.recReady then return true end
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if load then pcall(load, REC_ADDON) end
    return DC.recReady and true or false
end
DC.ParseGdkp = DC.ParseGdkp or function() return nil end
-- 11-28 用户「60级就是装等，不是等级」：满级判断留在 _GroupUI（_GroupRec 没加载时也得对）
-- 12-14 团本（d.raid，HOLD 的 LfgRaids.lua 追加）不算满级本：不问 / 不报装等（11-25 团本招募治理：不以装等筛人），喊话尾巴改「M我带职责专精」
function DC.MaxLv()
    local d = DC.RecDungeon()
    if d and d.raid then return false end
    return (d and (d.hi or 0) >= 60) or ((DC.RecRange()) or 0) >= 60
end
DC.TextIlvl = DC.TextIlvl or function() return nil end
-- 等级 / 装等：_GroupRec 的 DC.LvIl 按他说过的每一句拆（「60.56」「58装」「111」…）；没加载 = 老办法只认等级
DC.LvIl = DC.LvIl or function(p, lv0) return lv0 or rawget(p, "lv") or (not p.ch and DC.TextLevel(p.text)) or nil, nil end
DC.PosOf = DC.PosOf or function(p) local e = rawget(p, "lfg"); return type(e) == "table" and e.area or nil end
DC.NeedSet = DC.NeedSet or function() return { class = EMPTY, role = EMPTY } end
DC.RoleVal = DC.RoleVal or function(R) return DC.DB().rec.roles[R] and true or false end
DC.StepRole = DC.StepRole or function(R) local rr = DC.DB().rec.roles; rr[R] = not rr[R] or nil end
DC.AddClsNeed = DC.AddClsNeed or function(c) DC.CycleCls(c) end
DC.Relayout = DC.Relayout or function() end
DC.ToggleRecMenu = DC.ToggleRecMenu or function()
    if DC.LoadRec() then return DC.ToggleRecMenu() end
    local _, i = DC.RecDungeon(); DC.PickRecDungeon(i + 1); DC.Render()   -- 子插件不在：退回一个个往后翻
end
-- 公开接口（_RaidComp 用，挂 ns.DC）：先加载 _GroupRec 再调它的完整版；加载不上回安全默认值
--   DC.Needs(key) → 还缺几个 { class = {…}, role = { tank, heal, dps } }；DC.SetNeeds(key, 总数)；DC.GdkpText(key) → 话术片段 / ""
DC.Needs = DC.Needs or function(key) if DC.LoadRec() then return DC.Needs(key) end return { class = {}, role = { tank = 0, heal = 0, dps = 0 } } end
DC.SetNeeds = DC.SetNeeds or function(key, t) if DC.LoadRec() then return DC.SetNeeds(key, t) end return false end
DC.GdkpText = DC.GdkpText or function(key) if DC.LoadRec() then return DC.GdkpText(key) end return "" end
ns.DC = ns.DC or DC

function DC.Parse(msg)
    msg = clean(msg)
    if type(msg) ~= "string" or msg == "" then return nil end
    -- 别人的 GI 插件喊的话照样认（那是真组队消息），只是先去掉前缀再识别
    local text = DC.StripTag(strip(msg))
    local lower = lowerAscii(text)
    local di, key = matchDungeon(lower)
    if not di then return nil end
    -- 认职责前先去掉副本名：「斯坦索姆」里的「坦」不是缺坦克
    local roleText = lower:gsub(key:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"), " ")
    -- 去空格再认（「来 T奶」）；「4=1」「N4==1」「3=2」这种人数也算招人
    local tight = lower:gsub("%s+", "")
    local lfg, lfm = has(tight, LFG_WORDS), has(tight, LFM_WORDS) or tight:find("%d=+%d") ~= nil
    local gk = DC.ParseGdkp(text)   -- 11-28 G团喊话（「黑上G团 开门10G 地板20起…」）没写「缺 / 来」也算招人
    if gk then lfm = true end
    if not lfg and not lfm then return nil end
    local p = { d = di, lfg = lfg and not lfm, roles = {}, text = text, gk = gk }
    for _, w in ipairs(WINGS) do if text:find(w, 1, true) then p.wing = w; break end end
    for role, words in pairs(ROLE_WORDS) do
        if has(roleText, words) then p.roles[role] = true end
    end
    local a, b = text:match("(%d%d?)%s*[%-~到]%s*(%d%d?)")
    if a then p.lo, p.hi = tonumber(a), tonumber(b)
    else
        local x = text:match("(%d%d?)%s*级") or text:match("(%d%d?)%+")
        if x then p.lo = tonumber(x) end
    end
    return p
end

-- 11-10 用户截图「人的等级职业列出来」：职业从聊天事件带的 GUID 读（GetPlayerInfoByGUID，陌生人也有）；
--   等级聊天里没有 → 公会名单 / 同队 / 好友能查到就显示（GuildChatLevel.Info），查不到不写
--   DC.WhoOf / DC.TextLevel 11-13 搬进小核（DungeonChatCore.lua）
-- 11-11 用户截图「来密我的人」「这里为啥没显示等级」：陌生人不在公会 / 队伍 / 好友里，聊天事件不带等级 →
--   ① 附近能看到的（目标 / 鼠标 / 焦点 / 姓名板）直接读 UnitLevel；② 他话里写了等级（「20 LR求组」「25级」）就用；都没有才空着
local function nearbyLevel(s)
    if not (s and UnitExists and UnitName and UnitLevel) then return nil end
    local units = { "target", "mouseover", "focus" }
    for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
    for _, u in ipairs(units) do
        if UnitExists(u) and (not UnitIsPlayer or UnitIsPlayer(u)) then
            local n = clean(UnitName(u))
            if n and (n == s or fullName(u) == s) then
                local l = tonumber(clean(UnitLevel(u)))
                if l and l > 0 then return l end
            end
        end
    end
end
DC.NearbyLevel = nearbyLevel
-- → 等级, 装等（11-28 拆两列；DC.LevelOf 只回等级）。文字里的等级只认私聊（频道招人消息里的「18-25级」是招人范围，不是他自己的等级）
local function lvIl(p)
    local GL = ns.GuildChatLevel
    local lv
    if GL and GL.Info then local ok, l = pcall(GL.Info, p.author); if ok then lv = l end end
    local il
    lv, il = DC.LvIl(p, lv or nearbyLevel(p.short))
    if lv then rawset(p, "lv", lv) end   -- 看到过一次就记住（走远了也还显示）
    return lv, il
end
function DC.LevelOf(p) return (lvIl(p)) end
function DC.IlvlOf(p) return (select(2, lvIl(p))) end
-- 私聊的人的职责：他说了的（蓝）> 纯输出职业推出来的（灰，法师 / 术士 / 盗贼 / 猎人只能输出）
local PURE_DPS = { MAGE = true, WARLOCK = true, ROGUE = true, HUNTER = true }
function DC.RolesOf(p)
    local rs = {}
    for _, r in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if p.roles and p.roles[r] then rs[#rs + 1] = r end end
    if #rs > 0 then return rs, false end
    if p.cls and PURE_DPS[p.cls] then return { "DAMAGER" }, true end
    return rs, false
end
function DC.WhoText(p)
    local lv = DC.LevelOf(p)
    local col = p.cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.cls]
    local hex = col and (col.colorStr or (col.r and string.format("ff%02x%02x%02x", col.r * 255, col.g * 255, col.b * 255))) or nil
    local name = hex and ("|c" .. hex .. p.short .. "|r") or p.short
    local extra = {}
    if lv then extra[#extra + 1] = string.format(L("%d级", "Lv%d"), lv) end
    if p.clsName then extra[#extra + 1] = p.clsName end
    -- 11-12 私聊里说了职责（「奶」「T」「dps」）→ 标出来；职业是招人时选了「要 / 不要」的也标
    if p.reply then
        local rs = {}
        for _, r in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if p.roles and p.roles[r] then rs[#rs + 1] = DC.RoleName(r) end end
        if #rs > 0 then extra[#extra + 1] = "|cff66ccff" .. table.concat(rs, "/") .. "|r" end
        local pick = p.cls and DC.ClsPick(p.cls)
        if pick == "want" then extra[#extra + 1] = "|cff33ff99" .. L("要的职业", "wanted") .. "|r"
        elseif pick == "no" then extra[#extra + 1] = "|cffff5555" .. L("不要的职业", "not wanted") .. "|r" end
    end
    return name .. (#extra > 0 and (" " .. table.concat(extra, " ")) or "")
end

function DC.OnChannel(msg, author, channelBase, guid)
    author = clean(author)
    if not author or isMe(author) then return false end
    local p = DC.Parse(msg)
    if not p then return false end
    p.author, p.short, p.t, p.ch = author, short(author), now(), clean(channelBase)
    p.cls, p.clsName = DC.WhoOf(guid)
    -- 同一个人只留最新一条
    for i = #DC.posts, 1, -1 do if DC.posts[i].short == p.short then table.remove(DC.posts, i) end end
    table.insert(DC.posts, 1, p)
    DC.lastPost = p.t   -- 11-28 状态行「最后收到组队消息：x秒前」
    while #DC.posts > DC.MAX_POSTS do table.remove(DC.posts) end
    DC.dirty = true
    return true
end

-- 11-12 用户截图（招人页「来密」列表）「公会的在这里打个标记」：跟我同公会的人（不含自己）。
--   名单走 GuildChatLevel 的缓存（GUILD_ROSTER_UPDATE 只记脏、最多 5 秒重建一次，按短名比 → 「名字-服务器」也认）；不在公会 = 恒 false
function DC.IsGuild(name)
    local GL = ns.GuildChatLevel
    if type(name) ~= "string" or not (GL and GL.IsGuildmate) then return false end
    local ok, yes = pcall(GL.IsGuildmate, name)
    return ok and yes == true
end
-- 列表里统一的绿色「[公会]」标签 + 悬停提示那一行（求组列表 / 来密我的人 共用）
function DC.GuildTag() return "|cff40ff40[" .. L("公会", "Guild") .. "]|r" end
function DC.GuildTip() return "|cff40ff40" .. L("同公会", "Guildmate") .. "|r" end

function DC.Live()
    local out, t = {}, now()
    for _, p in ipairs(DC.posts) do
        if t - p.t <= DC.TTL then
            p.guild = DC.IsGuild(p.author)
            out[#out + 1] = p
        end
    end
    -- 11-10 用户「公会的人，特别标注」：公会的排前面，其余照新到旧
    local ord = {}
    for i, p in ipairs(out) do ord[p] = i end
    table.sort(out, function(a, b)
        if a.guild ~= b.guild then return a.guild end
        return ord[a] < ord[b]
    end)
    return out
end

-- ---------- 求组页：按副本筛选（11-13 用户截图「怎么加按副本筛选」）----------
--   存档 DC.DB().dgFilter = { [副本名] = true, … }；nil = 全部副本（一个都没选也存 nil）。按副本名存（数据表顺序变了也不串）
--   分区（血色修道院·图书馆 / 墓地…）不单独筛：识别时 p.d 就是大副本，选「血色修道院」= 所有分区都算
--   「招人」页下面「来密我的人」是密我的玩家、不分副本 → 不共用这个筛选
function DC.DgFilter()
    local f = DC.DB().dgFilter
    if type(f) == "table" and next(f) ~= nil then return f end
    return nil
end
function DC.DgOn(name) local f = DC.DgFilter(); return f ~= nil and f[name] == true end
function DC.SetDg(name, on)
    local db = DC.DB()
    local f = type(db.dgFilter) == "table" and db.dgFilter or {}
    if on then f[name] = true else f[name] = nil end
    if next(f) ~= nil then db.dgFilter = f else db.dgFilter = nil end
end
function DC.ClearDg() DC.DB().dgFilter = nil end
function DC.DgCount()
    local n, f = 0, DC.DgFilter()
    for _ in pairs(f or {}) do n = n + 1 end
    return n
end
function DC.DgPass(p)
    local f = DC.DgFilter()
    if not f then return true end
    local d = DC.Dungeons()[p.d]
    return d ~= nil and f[d.n] == true
end
-- 12-13 GI-453 繁体端副本名原样出简体（d.n 是数据里的简体名）：界面显示统一过这里 —— 英文界面给英文名，繁体过 ns.TD（台服名）
--   ⛔ 用局部函数，别挂到 DC 上：DC 多一个键会让 _GroupRec 往 DC 里加函数时整表扩容（离线量 +10 KB）
local function dname(n)
    if type(n) ~= "string" then return "?" end
    if not ns.zh then
        for _, d in ipairs(DC.Dungeons()) do if d.n == n then return d.en or n end end
        return n
    end
    return ns.TD and ns.TD(n) or n
end
-- 按钮上的字：全部副本 / 血色修道院 / 已选 3 个副本
function DC.DgLabel()
    local f = DC.DgFilter()
    if not f then return L("全部副本", "All dungeons") end
    local n = DC.DgCount()
    if n == 1 then return dname((next(f))) end
    return string.format(L("已选 %d 个副本", "%d dungeons"), n)
end
-- 求组列表：先「适合我等级」再按副本 → 列出的, 全部, 等级筛掉几条, 副本筛掉几条
function DC.SeekList(lv)
    local all = DC.Live()
    local onlyMine = DC.DB().fitLv ~= false
    local out, lvOut, dgOut, gkOut = {}, 0, 0, 0
    local gf = DC.DB().gkF
    for _, p in ipairs(all) do
        local d = DC.Dungeons()[p.d]
        if d then
            if onlyMine and not DC.FitsLevel(d, lv) then lvOut = lvOut + 1
            elseif not DC.DgPass(p) then dgOut = dgOut + 1
            elseif (gf == "only" and not p.gk) or (gf == "no" and p.gk) then gkOut = gkOut + 1
            else out[#out + 1] = p end
        end
    end
    return out, all, lvOut, dgOut, gkOut
end
-- 11-28 求组页「G团」筛选：全部 → 只看G团 → 不看G团 → 全部（存档 gkF）
function DC.CycleGkF() local d = DC.DB(); d.gkF = (d.gkF == nil and "only") or (d.gkF == "only" and "no") or nil; return d.gkF end
-- 下拉里的副本 → seen（频道里有人组的，条数多的在前）, idle（适合我等级但暂时没人组的 + 选了但现在没消息的，条数 0 灰显）
--   条数跟着「适合我等级」走：开着时只数等级合适的（= 选上后列表里真能看到几条）
--   每项 { n, lo, hi, cnt, on, fit }
function DC.DgMenu(lv)
    local onlyMine = DC.DB().fitLv ~= false
    local cnt = {}
    for _, p in ipairs(DC.Live()) do
        local d = DC.Dungeons()[p.d]
        if d and (not onlyMine or DC.FitsLevel(d, lv)) then cnt[d.n] = (cnt[d.n] or 0) + 1 end
    end
    local seen, idle, order, raid = {}, {}, {}, {}
    for i, d in ipairs(DC.Dungeons()) do
        local it = { n = d.n, lo = d.lo, hi = d.hi, size = d.size, cnt = cnt[d.n] or 0, on = DC.DgOn(d.n), fit = DC.FitsLevel(d, lv) }
        order[it] = i
        -- 12-12 团本单独一段（第三个返回值；有人组的带条数，适合等级 / 选上的也列）
        if d.raid then if it.cnt > 0 or it.fit or it.on then raid[#raid + 1] = it end
        elseif it.cnt > 0 then seen[#seen + 1] = it elseif it.fit or it.on then idle[#idle + 1] = it end
    end
    table.sort(seen, function(a, b)
        if a.cnt ~= b.cnt then return a.cnt > b.cnt end
        return order[a] < order[b]
    end)
    return seen, idle, raid
end

-- ---------- 我的职责（职业能打什么）----------
local CAN = { TANK = { WARRIOR = true, PALADIN = true, DRUID = true }, HEALER = { PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true } }
function DC.MyClass()
    if not UnitClass then return nil end
    local _, c = UnitClass("player")   -- ⛔ 别写 UnitClass and UnitClass(...)：and 只留第一个返回值，职业英文名就丢了
    return clean(c)
end
function DC.CanRole(role, cls)
    cls = cls or DC.MyClass()
    if role == "DAMAGER" then return true end
    return CAN[role] and CAN[role][cls or ""] or false
end
function DC.MyRole()
    local r = DC.DB().role
    if r and DC.CanRole(r) then return r end
    return "DAMAGER"
end
function DC.SetRole(r) if DC.CanRole(r) then DC.DB().role = r end end

local ROLE_NAME = { TANK = { "坦克", "Tank" }, HEALER = { "治疗", "Healer" }, DAMAGER = { "伤害输出", "Damage" } }
function DC.RoleName(r, chat) local t = ROLE_NAME[r] or ROLE_NAME.DAMAGER; return (chat and CL or L)(t[1], t[2]) end

-- 这条消息缺的职责 → 「缺 坦克、治疗」/「没写职责」
function DC.NeedText(p)
    local n = {}
    for _, r in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if p.roles[r] then n[#n + 1] = DC.RoleName(r) end end
    if #n == 0 then return L("没写职责", "roles not stated") end
    return L("缺 ", "needs ") .. table.concat(n, L("、", ", "))
end

-- ---------- 申请：私聊队长 + 记下来（这个队长 10 分钟内邀请自动接）----------
-- 11-10 用户「不像真人」「直接说 20 LR求组 【副本名】」：职业用玩家打字的拼音缩写
local CLS_ABBR = { HUNTER = "LR", PALADIN = "QS", DRUID = "XD", WARRIOR = "ZS", PRIEST = "MS", MAGE = "FS",
    WARLOCK = "SS", ROGUE = "DZ", SHAMAN = "SM" }
DC.CLS_ABBR = CLS_ABBR
-- 11-12 用户「职业要啥不要啥，也可以选」：招人时每个职业点一下切 不限 → 要 → 不要（存 rec.cls[职业] = "want" / "no"）
DC.CLS_TC = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
    DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
    PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 } }
DC.CLS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLS_CN = { WARRIOR = { "战士", "Warrior", "战" }, PALADIN = { "圣骑士", "Paladin", "骑" }, HUNTER = { "猎人", "Hunter", "猎" },
    ROGUE = { "盗贼", "Rogue", "贼" }, PRIEST = { "牧师", "Priest", "牧" }, SHAMAN = { "萨满", "Shaman", "萨" },
    MAGE = { "法师", "Mage", "法" }, WARLOCK = { "术士", "Warlock", "术" }, DRUID = { "德鲁伊", "Druid", "德" } }
function DC.ClsName(c, shortOne, chat)
    local t = CLS_CN[c or ""]
    if not t then return c or "?" end
    if shortOne then return L(t[3], t[2]:sub(1, 3)) end
    return (chat and CL or L)(t[1], t[2])
end
function DC.ClsPick(c)
    local n = DC.NeedSet().class   -- 11-28 设了职业数量：要几个 > 0 = 要，其余 = 不要（集合石散人 / 名字着色也跟着）
    local pos = false   -- 12-06 -1 = 右键设的「不要」：只设了不要时其余职业仍是不限
    for _, v in pairs(n) do if v > 0 then pos = true end end
    if pos then return (n[c] or 0) > 0 and "want" or "no" end
    if (n[c] or 0) < 0 then return "no" end
    local r = DC.DB().rec
    return r.cls and r.cls[c] or nil
end
function DC.CycleCls(c)
    local r = DC.DB().rec
    r.cls = r.cls or {}
    local cur = r.cls[c]
    r.cls[c] = (cur == nil and "want") or (cur == "want" and "no") or nil
end
-- 11-12 用户「加一个简称选项，T N DPS这样，职业也可以加」：勾上「简称」喊话里职责写 T / N / DPS、职业写 ZS / FS 这类拼音缩写（记住选择）
local ROLE_ABBR = { TANK = "T", HEALER = "N", DAMAGER = "DPS" }
-- 11-19 对外说英文：简称用英文玩家的叫法（T / H / DPS；Hunt / Pala / Lock…），拼音缩写外服看不懂
local ROLE_ABBR_EN = { TANK = "T", HEALER = "H", DAMAGER = "DPS" }
DC.CLS_ABBR_EN = { HUNTER = "Hunt", PALADIN = "Pala", DRUID = "Druid", WARRIOR = "War", PRIEST = "Priest", MAGE = "Mage",
    WARLOCK = "Lock", ROGUE = "Rogue", SHAMAN = "Sham" }
function DC.ChatAbbr(c) return (ns.ChatLang() == "en" and DC.CLS_ABBR_EN or CLS_ABBR)[c or ""] end
function DC.AbbrOn() return DC.DB().rec.abbr and true or false end
function DC.RoleShout(r) return DC.AbbrOn() and ((ns.ChatLang() == "en" and ROLE_ABBR_EN or ROLE_ABBR)[r] or "DPS") or DC.RoleName(r, true) end
function DC.ClsShout(c) return DC.AbbrOn() and (DC.ChatAbbr(c) or DC.ClsName(c, nil, true)) or DC.ClsName(c, nil, true) end
-- 副本名对外：英文 → nEn，繁体 → 转繁
function DC.ChatDungeon(d) return d and ns.ChatName(d.n, d.en) or "?" end
-- 「要法师、牧师 不要盗贼」；都没选 = 空
function DC.ClsText()
    local want, no = {}, {}
    for _, c in ipairs(DC.CLS_ORDER) do
        local v = DC.ClsPick(c)
        if v == "want" then want[#want + 1] = DC.ClsShout(c) elseif v == "no" then no[#no + 1] = DC.ClsShout(c) end
    end
    local out = {}
    if #want > 0 then out[#out + 1] = CL("要", "want ") .. table.concat(want, CL("、", "/")) end
    if #no > 0 then out[#out + 1] = CL("不要", "no ") .. table.concat(no, CL("、", "/")) end
    return table.concat(out, " ")
end

-- 12-14 群友东方云逸「组队里已经选了坦克治疗还是伤害输出，但密别人的时候不会说自己是什么，总有人回来问我是什么专精」：
--   申请私聊带上 专精 + 职业 + 职责（「60级 防护战士（坦克）求组 斯坦索姆」）；专精 = 天赋投点最多那系（ns.MyMainTree，读不到只写职业）
--   设置 → 组队「密语里带上我的职责和专精」，默认开（关 = dchat.noRoleSpec）；只改玩家点「申请」发的那句，不加自动发言
local function mySpec(cls)
    local ok, ti = pcall(ns.MyMainTree or function() end)
    local tr = ok and ti and ns.TalentTrees and ns._ClassKey and (ns.TalentTrees(ns._ClassKey()) or EMPTY)[ti]
    local sp = tr and CL(tr.c or tr.n or "", tr.n or tr.c or "") or ""
    if sp == "" then return cls end
    return sp .. (ns.ChatLang() == "en" and " " or "") .. cls
end
function DC.ApplyText(p)
    local d = DC.Dungeons()[p.d] or {}
    local lv = tonumber(clean(UnitLevel and UnitLevel("player"))) or 0
    local cls = DC.MyClass() and DC.ClsName(DC.MyClass(), nil, true) or clean(UnitClass and UnitClass("player")) or ""
    local rs = not DC.DB().noRoleSpec
    local my = DC.MyRole()
    local role, spec = my == "DAMAGER" and CL("伤害输出", "DPS") or DC.RoleName(my, true), rs and mySpec(cls) or ""   -- 英文说 DPS（外服叫法）
    local mine = ns.MyWhisper and ns.MyWhisper("lfg", { ["活动"] = DC.ChatDungeon(d), ["职业"] = cls, ["等级"] = lv > 0 and lv or nil })
    if mine then
        -- 自己写的话术：{职责} {专精} 占位照换；没写占位又开着开关 → 句尾补「（防护战士·坦克）」
        local had = mine:find("{职责}", 1, true) or mine:find("{专精}", 1, true)
        mine = mine:gsub("{职责}", function() return rs and role or "" end):gsub("{专精}", function() return spec end)
        if rs and not had then mine = mine .. CL("（", " (") .. spec .. CL("·", ", ") .. role .. CL("）", ")") end
        return mine
    end
    if rs then return string.format(CL("%d级 %s（%s）求组 %s", "Lv%d %s (%s) LFG %s"), lv, spec, role, DC.ChatDungeon(d)) end
    return string.format(CL("%d %s求组 %s", "%d %s LFG %s"), lv, DC.ChatAbbr(DC.MyClass()) or cls, DC.ChatDungeon(d))
end

function DC.Apply(p)
    if not p or not p.author then return false end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    local ok = pcall(send, DC.Whisper(DC.ApplyText(p), DC.MAX_BYTES), "WHISPER", nil, p.author)   -- 11-19 私聊不带标识
    if ok then
        DC.applied[p.short] = { t = now(), d = p.d }
        local d = DC.Dungeons()[p.d] or {}
        ns.Print(string.format(L("已密 %s 申请「%s」：他 10 分钟内邀请你会自动进队", "Whispered %s for %s - their invite within 10 min is auto-accepted"), p.short, dname(d.n)))
    end
    return ok
end

function DC.Applied(name)
    local a = DC.applied[short(name) or ""]
    return a and now() - a.t <= DC.APPLY_WIN and a or nil
end

-- 收到邀请：只接我申请过、10 分钟内的那个队长（别人的邀请照常弹框）
function DC.OnInvite(inviter)
    inviter = clean(inviter)
    local a = inviter and DC.Applied(inviter)
    if not a or not AcceptGroup then return false end
    local LY = ns.Layer   -- 11-24 GI-330：刚放了帐篷不自动进队（会被拉到别的位面，帐篷留原层）
    if LY and LY.TentHold and LY.TentHold(inviter) then return false end
    local ok = pcall(AcceptGroup)
    if ok and StaticPopup_Hide then pcall(StaticPopup_Hide, "PARTY_INVITE") end
    if ok then
        DC.applied[short(inviter)] = nil
        local d = DC.Dungeons()[a.d] or {}
        ns.Print(string.format(L("已自动进 %s 的队（你申请了「%s」）", "Auto-joined %s's group (you applied for %s)"), short(inviter), dname(d.n)))
    end
    return ok
end

-- ---------- 招人 ----------
function DC.RecDungeon()
    local list, r = DC.Dungeons(), DC.DB().rec
    for i, d in ipairs(list) do if d.n == r.dungeon then return d, i end end
    local lv = tonumber(clean(UnitLevel and UnitLevel("player"))) or 1
    for i, d in ipairs(list) do if lv >= d.lo and lv <= d.hi then return d, i end end
    return list[1], 1
end
function DC.SetRecDungeon(i)
    local list = DC.Dungeons()
    local d = list[((i - 1) % #list) + 1]
    if not d then return end
    local r = DC.DB().rec
    r.dungeon, r.lo, r.hi = d.n, d.lo, d.hi   -- 换副本：等级范围跟着换成建议等级
end
-- 11-28 用户「副本改成根据菜单选择…换副本自动清除下面的信息」：下拉里点了别的副本 → 换副本 + 清空「来密我的人」（和「清空」按钮同一套）；
--   点的就是当前副本 = 什么都不动（返回 false）。会发话术本来就按副本各存（手改过的只留在那个副本，换过去显示新副本自己的）
function DC.PickRecDungeon(i)
    local _, cur = DC.RecDungeon()
    if i == cur or not DC.Dungeons()[i] then return false end
    DC.SetRecDungeon(i)
    DC.ClearReplies()
    if ns.LfgSolo and ns.LfgSolo.HideAll then pcall(ns.LfgSolo.HideAll) end
    DC.expanded = {}
    return true
end
function DC.RecRange()
    local d, r = DC.RecDungeon(), DC.DB().rec
    local lo, hi = r.lo or (d and d.lo) or 1, r.hi or (d and d.hi) or 60
    if lo > hi then lo, hi = hi, lo end
    return lo, hi
end
function DC.SetRange(lo, hi)
    local r = DC.DB().rec
    lo, hi = math.max(1, math.min(60, math.floor(lo or 1))), math.max(1, math.min(60, math.floor(hi or 60)))
    if lo > hi then if r.lo ~= lo then hi = lo else lo = hi end end
    r.lo, r.hi = lo, hi
end

function DC.CountText()
    local cnt, d = DC.PartyCount(), DC.RecDungeon()
    local mx = d and d.size or 5   -- 12-12 团本按团本人数（「15=5」）；副本照旧按 5 人
    return (cnt > DC.CNT_MIN and cnt < mx) and (cnt .. "=" .. (mx - cnt)) or ""
end
-- 11-15 用户「设置语音给个位置，让玩家自己打 工具：xxxx，号码：xxxx」「频道xxxx（选填）」：招人喊话末尾带上语音
--   rec.voice = { tool, num, chan }，rec.voiceOn = 带不带；工具 / 号码都填了才带。自定义话术里存成「{语音}」占位，改了号码自动跟着变
local function trimS(v) return (tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
function DC.Voice()
    local r = DC.DB().rec
    local v = type(r.voice) == "table" and r.voice or {}
    return trimS(v.tool), trimS(v.num), trimS(v.chan)
end
function DC.SetVoice(tool, num, chan)
    local r = DC.DB().rec
    tool, num, chan = trimS(tool), trimS(num), trimS(chan)
    if tool == "" and num == "" and chan == "" then r.voice = nil else r.voice = { tool = tool, num = num, chan = chan } end
end
function DC.VoiceText()
    local r = DC.DB().rec
    if not r.voiceOn then return "" end
    local tool, num, chan = DC.Voice()
    if tool == "" or num == "" then return "" end
    return tool .. CL("：", ": ") .. num .. (chan ~= "" and (CL(" 频道", " ch ") .. chan) or "")
end
-- 11-27 用户「招人改名组队，加一个要求上语音，可选 KK 或 YY」：rec.needVoice = "KK" | "YY" | nil，喊话带「要求上KK语音」
--   和「语音」号码一起开：工具一样合成一句「要求上语音 KK：号码」，工具不一样两句都带；自定义话术里同样走「{语音}」占位
function DC.NeedVoice()
    local v = DC.DB().rec.needVoice
    return (v == "KK" or v == "YY") and v or nil
end
function DC.CycleNeedVoice()   -- 不要求 → KK → YY → 不要求
    local r, v = DC.DB().rec, DC.NeedVoice()
    r.needVoice = (v == nil and "KK") or (v == "KK" and "YY") or nil
    return r.needVoice
end
function DC.VoiceFull()
    local nv, vt = DC.NeedVoice(), DC.VoiceText()
    if not nv then return vt end
    local need = string.format(CL("要求上%s语音", "%s voice required"), nv)
    if vt == "" then return need end
    if (DC.Voice()):upper() == nv then return CL("要求上语音 ", "Voice required - ") .. vt end
    return need .. CL("，", ", ") .. vt
end
function DC.Custom()
    local d = DC.RecDungeon()
    local c = DC.DB().rec.custom
    return d and c and c[d.n] or nil
end
function DC.SaveCustom(text)
    local d = DC.RecDungeon()
    if not d then return false end
    local r = DC.DB().rec
    -- 编辑框里显示的是带前缀的最终文字：存之前去掉前缀（前缀由开关管，不进话术）
    text = type(text) == "string" and DC.StripTag(text):gsub("^%s+", ""):gsub("%s+$", "") or ""
    local def = DC.RecDefaultText()
    if text == "" or text == def then
        if r.custom then r.custom[d.n] = nil end
        return false
    end
    local vf, vt = DC.VoiceFull(), DC.VoiceText()
    local a, b
    if vf ~= "" then a, b = text:find(vf, 1, true) end
    if not a and vt ~= "" then a, b = text:find(vt, 1, true) end
    if a then text = text:sub(1, a - 1) .. "{语音}" .. text:sub(b + 1) end
    local ct = DC.CountText()
    if ct ~= "" then
        local a, b = text:find(ct, 1, true)
        if a then text = text:sub(1, a - 1) .. "{人数}" .. text:sub(b + 1) end
    end
    r.custom = r.custom or {}
    r.custom[d.n] = text
    return true
end
function DC.RecText()
    local c = DC.Custom()
    if c then
        local ct = DC.CountText()
        local vt = DC.VoiceFull()
        local t = c
        if t:find("{语音}", 1, true) then
            if vt ~= "" then t = t:gsub("{语音}", function() return vt end) else t = t:gsub("，%s*{语音}", ""):gsub(",%s*{语音}", ""):gsub("{语音}", "") end   -- 「，」是 3 字节，别写成「，?」
        elseif vt ~= "" then
            t = t .. CL("，", ", ") .. vt
        end
        t = t:gsub("{人数}", ct):gsub("  +", " "):gsub("】 ", "】")
        return (t:gsub("^%s+", ""):gsub("%s+$", ""))
    end
    return DC.RecDefaultText()
end
-- 招人喊话真正发出去的（带前缀、裁到 255 字节）；「会发」框里显示的也是这个
function DC.SendText() return DC.Tagged(DC.RecText(), DC.MAX_BYTES) end
-- 11-12 用户「加一个默认关闭当前平均等级报告」：自己 + 队友的平均等级（四舍五入）；读不到等级的队友不算
function DC.AvgLevel()
    local sum, n = 0, 0
    local function add(u)
        if not UnitLevel then return end
        local ok, v = pcall(UnitLevel, u)
        v = ok and tonumber(clean(v)) or nil
        if v and v > 0 then sum = sum + v; n = n + 1 end
    end
    add("player")
    for i = 1, 4 do
        local ok, e = pcall(UnitExists or function() end, "party" .. i)
        if ok and clean(e) then add("party" .. i) end
    end
    if n == 0 then return nil end
    return math.floor(sum / n + 0.5), n
end
-- 11-28 用户截图「满级问装等」：组队副本建议上限 60（或最低等级拉到 60）= 满级本（DC.MaxLv 等在 _GroupRec）
-- 「报均级」：普通本报队伍平均等级；满级本报自己的平均装等
function DC.AvgPart(r)
    local d = DC.RecDungeon()
    if not r.avg or (d and d.raid) then return "" end   -- 12-14 团本不报等级 / 装等
    if DC.MaxLv() then local il = DC.MyIlvl(); return il and string.format(CL("，装等%d", ", iLvl %d"), il) or "" end
    local a = DC.AvgLevel()
    return a and string.format(CL("，当前平均%d级", ", avg Lv%d"), a) or ""
end
function DC.RecDefaultText()
    local d = DC.RecDungeon()
    local lo, hi = DC.RecRange()
    local r = DC.DB().rec
    local need = {}
    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if r.roles[role] then need[#need + 1] = DC.RoleShout(role) end end
    local lv = lo == hi and string.format(CL("%d级", "Lv%d"), lo) or string.format(CL("%d-%d级", "Lv%d-%d"), lo, hi)
    local set = DC.NeedSet()
    local ns_ = DC.NeedShout and DC.NeedShout(set, DC.Gaps(set, DC.PartyList(), r.roles))   -- 11-28 设了职业 / 职责数量：「缺法师1 术士1 治疗1」（按缺口）
    local needTxt = ns_ or (#need > 0 and (CL("缺", "LF ") .. table.concat(need, CL("、", "/"))) or CL("缺人", "LF more"))
    -- 11-10 用户「？=？也说一下，注意是超过3个人发」：队里超过 3 人（4 人）才带「4=1」（有几个 = 还差几个，按 5 人本）
    -- 12-14 团本：【海加尔峰】20人团 12=8 缺坦克2 治疗5 伤害输出13，M我带职责专精（不喊等级范围）
    local cc = DC.CountText()
    local head = CL("【", "[") .. DC.ChatDungeon(d) .. CL("】", "] ") .. (d.raid and string.format(CL("%d人团 ", "%d-man raid "), d.size or 10) or "") .. (cc ~= "" and (cc .. " ") or "")
    -- 11-10 用户截图「等级可以不喊」：关了「喊等级」就不带等级范围
    -- 11-11 用户「加一个选项，有SS可拉」：队里有术士能拉人，勾上就带一句（记住选择）
    -- 11-12 用户「带职责等级M，加这个」：结尾改「M我带职责等级」（回的人写上职责 / 等级，下面「来密我的人」直接认出来）
    local ct = ns_ and "" or DC.ClsText()
    local gk = DC.recReady and DC.GdkpText() or ""   -- 11-28 G团：「G团 开门10G 地板20起 主手100 其它10G起 流拍算地板」紧跟副本名
    return head .. (gk ~= "" and (gk .. " ") or "") .. ((r.noLv or d.raid) and "" or (lv .. " ")) .. needTxt .. (ct ~= "" and (" " .. ct) or "") .. (r.ss and CL("，有SS可拉", ", warlock summons") or "")
        .. DC.AvgPart(r)
        .. (DC.VoiceFull() ~= "" and (CL("，", ", ") .. DC.VoiceFull()) or "")
        .. (d.raid and CL("，M我带职责专精", " - whisper me your role & spec") or DC.MaxLv() and CL("，M我带职责装等", " - whisper me your role & iLvl") or CL("，M我带职责等级", " - whisper me your role & level"))
end

-- 加入的频道（去掉插件自己的隐藏频道）：{ { id, name } … }
function DC.Channels()
    local out = {}
    if not GetChannelList then return out end
    local t = { GetChannelList() }
    local step = (type(t[3]) == "boolean") and 3 or 2
    for i = 1, #t, step do
        local id, name = tonumber(t[i]), clean(t[i + 1])
        local ours = name and ns.Layer and ns.Layer.IsOurChannel and ns.Layer.IsOurChannel(name)
        if id and type(name) == "string" and not ours then out[#out + 1] = { id = id, name = name } end
    end
    -- 11-10 用户截图「发到」一排后写「公会」：有公会就多一个「公会」（走 GUILD，不是编号频道）
    if IsInGuild and IsInGuild() then out[#out + 1] = { name = L("公会", "Guild"), guild = true } end
    return out
end
function DC.ChanOn(name) return DC.DB().rec.chans[name] ~= false end
function DC.SetChan(name, on) if on then DC.DB().rec.chans[name] = nil else DC.DB().rec.chans[name] = false end end

function DC.ShoutLeft() return math.max(0, math.ceil(DC.SHOUT_CD - (now() - DC.lastShout))) end
function DC.Shout()
    if DC.ShoutLeft() > 0 then return 0, "cooldown" end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return 0, "nosend" end
    local text, n = DC.SendText(), 0
    for _, c in ipairs(DC.Channels()) do
        local ok = DC.ChanOn(c.name) and (c.guild and pcall(send, text, "GUILD") or (not c.guild and pcall(send, text, "CHANNEL", nil, c.id)))
        if ok then n = n + 1 end
    end
    -- 11-13 用户「记录在这里不要老清除」：重新喊话不再清空「来密我的人」（DC.MarkShout 只记时刻，存档里也记一份）
    if n > 0 then DC.MarkShout() end
    return n, n == 0 and "nochan" or nil
end

-- 喊完 15 分钟内密我的人：DC.OnWhisper 11-13 搬进小核（DungeonChatCore.lua）——面板没加载也收、记进存档、不再被清掉

-- 自动反问：没报等级 / 职责 → 密他一句（每人一次；开关在「来密我的人」右边，默认开）
-- 11-30 删掉没人用的 DC.ASK_TAG，给下面 DC.WithNote 腾位置（DC 键数过 2 的幂哈希翻倍，_GroupRec +10 KB）
function DC.AskOn() return DC.DB().rec.autoAsk2 == true end   -- 12-15 默认关（新键 autoAsk2：true = 开）
-- 11-30 用户「集合石没说明 → 加到M语里，回复的时候加上说明」：自己改过喊话文案才带（去掉开头【副本】）；已满 / 职责满的拒绝不带
function DC.WithNote(t, kind)
    if not t or kind == "full" or kind == "no" or not DC.Custom() then return t end
    local n = DC.RecText():gsub("^【.-】%s*", "")
    return n ~= "" and (t .. CL("｜说明：", " | Note: ") .. n) or t
end
-- 自动反问的简版（面板没开过时）；11-28 打开过副本组队面板 = _GroupRec 换成按职业 / 职责数量判「已满 / 马上拉」的完整版
function DC.AskText(p)
    local d = DC.RecDungeon()
    local noLv = not (d and d.raid) and not DC.LevelOf(p)   -- 12-14 团本只问职责
    local rs = DC.RolesOf(p)
    local noRole = #rs == 0
    if noLv and noRole then return CL("老哥报下等级和职责哈（比如 25奶 / 28T / 30输出）", "Hi, what's your level and role? (e.g. 25 healer / 28 tank / 30 dps)") end
    if noLv then return CL("老哥报下等级哈", "Hi, what's your level?") end
    if noRole then return CL("老哥报下职责哈（T / 奶 / 输出）", "Hi, what's your role? (tank / healer / dps)") end
    return nil
end
function DC.MaybeAsk(p)
    if not DC.AskOn() or rawget(p, "asked") then return false end
    -- 对方也是插件自动发的（「报下……」/ 招人喊话）就不回，免得两边插件来回问
    if DC.IsAutoText(p.text) then return false end   -- 「报下」/「M我」/ 11-19 英文的 what's your / whisper me your
    -- 11-12 对方插件发来的「[GI组队助手]…」：上面已按去掉前缀后的文字判过（反问里有「报下」不回）；
    --   带前缀的申请私聊（「20 QS求组」没职责）照常问一次——那是真人点的申请，对方插件收到「报下…」不会再回，不会来回刷
    if not DC.AskText(p) then return false end
    p.asked = true
    local function go()
        -- 这一会儿他可能已经补上了：发之前再看一眼（用最新那一行）
        local cur
        for _, x in ipairs(DC.replies) do if x.short == p.short then cur = x; break end end
        local t, kind = DC.AskText(cur or p)
        if not t then return end
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if send then pcall(send, DC.Whisper(DC.WithNote(t, kind), DC.MAX_BYTES), "WHISPER", nil, p.author) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(2, go) else go() end
    return true
end

-- 打开对这个人的私聊输入框（玩家自己写、自己按回车；插件不代发）
function DC.Tell(name)
    if not name then return false end
    if ChatFrame_SendTell then return (pcall(ChatFrame_SendTell, name)) end
    if ChatFrameUtil and ChatFrameUtil.SendTell then return (pcall(ChatFrameUtil.SendTell, name)) end
    return false
end

-- 11-28 用户「组队点私聊，就是问来不，并且带上目前团队情况」：
--   「老哥来不？【斯坦索姆后门】现在3/5：战士(T)、牧师(奶)、法师，缺DPS」；第一次点直接密（玩家点击才发），15 分钟内再点 = 打开私聊框
function DC.InviteAskText()
    local d = DC.RecDungeon()
    local mem = {}
    for _, m in ipairs(DC.PartyList and DC.PartyList() or {}) do   -- 11-29 黑石塔上层 10 人：团队也列全（_GroupRec 的 PartyList）
        mem[#mem + 1] = DC.ClsName(m.cls, false, true) .. ((m.role == "TANK" and "(T)") or (m.role == "HEALER" and CL("(奶)", "(heal)")) or "")
    end
    -- 「缺…」截到下一个逗号（按字节找整串，别用 [^，] 字符类——会把中文切半）
    local s, need = tostring(DC.RecText() or ""), ""
    local a = s:find("缺", 1, true)
    if a then local rest = s:sub(a); local e = rest:find("，", 1, true) or rest:find(",", 1, true); need = e and rest:sub(1, e - 1) or rest end
    local st = #mem > 1 and (string.format(CL("现在%d/%d：", "now %d/%d: "), #mem, DC.GroupMax and DC.GroupMax(d) or 5) .. table.concat(mem, CL("、", ", "))) or CL("刚开组", "just started")
    -- 12-07 用户截图「邀请的时候集成设定的信息啊」：喊话里自己写的「9元帅+钥匙路线」、有SS可拉、语音、G团规矩也带上
    --   喊话按逗号分段：第一段是【副本】人数 等级 缺…（上面已经换成队伍情况），「缺…」段和「M我带职责…」段不要，其余照抄
    local extra, gk = {}, DC.GdkpText and DC.recReady and DC.GdkpText() or ""
    if gk ~= "" then extra[1] = gk end
    local i = 0
    for seg in (s:gsub(",", "，") .. "，"):gmatch("(.-)，") do
        i = i + 1
        seg = seg:gsub("^%s+", ""):gsub("%s+$", "")
        if i > 1 and seg ~= "" and seg ~= gk and not (need ~= "" and seg:find(need, 1, true)) and not seg:find("^M我") and not seg:find("^whisper me") then extra[#extra + 1] = seg end
    end
    return CL("老哥来不？", "Want to join? ") .. CL("【", "[") .. DC.ChatDungeon(d) .. CL("】", "] ") .. st .. (need ~= "" and (CL("，", ", ") .. need) or "")
        .. (#extra > 0 and (CL("，", ", ") .. table.concat(extra, CL("，", ", "))) or "")
end
DC.asked = DC.asked or {}
function DC.AskJoin(p)
    if not (p and p.author) then return false end
    local t = DC.asked[p.author]
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if (t and GetTime() - t <= 900) or not send then return DC.Tell(p.author) end
    local text = (DC.Whisper or DC.Tagged)(DC.InviteAskText(), DC.MAX_BYTES)
    local ok = pcall(send, text, "WHISPER", nil, p.author)
    if ok then DC.asked[p.author] = GetTime() end
    return ok
end

function DC.Invite(name)
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not fn or not name then return false end
    return (pcall(fn, name))
end


-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
DC.ev = ev
-- 11-13 第 5 期：TRADE_SHOW 挪到小核的事件框（DC.SyncCore，用得上才注册），这里不注册（下面那行处理留着给测试直接喂）
for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_GUILD", "CHAT_MSG_WHISPER", "PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1, a2, _, a4, _, _, _, _, a9, _, _, a12)
    if e == "CHAT_MSG_CHANNEL" then pcall(DC.OnChannel, a1, a2, a9 or a4, a12)
    elseif e == "CHAT_MSG_GUILD" then pcall(DC.OnChannel, a1, a2, L("公会", "Guild"), a12)
    elseif e == "CHAT_MSG_WHISPER" then
        pcall(DC.OnWhisper, a1, a2, a12)
        -- 11-28 用户截图：G团团长常直接密人（「悄悄地说：黑上G团 开门10G…」）→ G团的私聊也进求组列表（频道写「密语」）
        local okG, gk = pcall(DC.ParseGdkp, a1)
        if okG and gk then pcall(DC.OnChannel, a1, a2, L("密语", "Whisper"), a12) end
    elseif e == "PARTY_INVITE_REQUEST" then pcall(DC.OnInvite, a1)
    elseif e == "TRADE_SHOW" then pcall(DC.OnTradeShow)
    elseif e == "GROUP_ROSTER_UPDATE" then   -- 人数变了：招人预览的「4=1」跟着变
        DC.dirty = true
        if not DC.coreFull then pcall(DC.CheckFull) end   -- 满员通知开着时小核的事件框已经在管（别算两遍）
    end
    if DC.dirty and DC.panel and DC.panel:IsShown() then DC.dirty = false; pcall(DC.Render) end
end)
DC._event = ev:GetScript("OnEvent")   -- 测试用
-- 11-13 面板加载了：私聊由这里的事件框收，小核那边（喊完 /reload 时临时注册的）注销掉，别记两遍
if DC.SyncWhisper then pcall(DC.SyncWhisper) end

-- ---------- 界面（QuestMates 抽屉 d.lfg 盖板里）----------
local GOLD, DIM = "|cffffd100", "|cff9a9a9a"
local function ago(t)
    local s = math.max(0, math.floor(now() - t))
    if s < 60 then return string.format(L("%d 秒前", "%ds ago"), s) end
    return string.format(L("%d 分钟前", "%dm ago"), math.floor(s / 60))
end

-- 11-12 用户截图「优化展示」：表格里时间列太窄，「10 秒前」折成三行 → 表格用短写「10秒」「3分」，不换行
local function agoShort(t)
    local s = math.max(0, math.floor(now() - t))
    if s < 60 then return string.format(L("%d秒", "%ds"), s) end
    if s < 3600 then return string.format(L("%d分", "%dm"), math.floor(s / 60)) end
    return string.format(L("%d时", "%dh"), math.floor(s / 3600))
end
DC.AgoShort = agoShort
-- 11-13「来密我的人」留到下次登录：行上「多久前」按 time() 秒算（存档里的 at），写全「3分钟前 / 2小时前」
function DC.AgoAt(at)
    local s = math.max(0, math.floor((DC._epoch() - (tonumber(at) or 0))))
    if s < 60 then return L("刚刚", "now") end
    if s < 3600 then return string.format(L("%d分钟前", "%dm ago"), math.floor(s / 60)) end
    if s < 86400 then return string.format(L("%d小时前", "%dh ago"), math.floor(s / 3600)) end
    return string.format(L("%d天前", "%dd ago"), math.floor(s / 86400))
end
-- 表格里的短写（按存档时间）：「刚刚」「3分」「2时」「1天」
function DC.AgoShortAt(at)
    local s = math.max(0, math.floor((DC._epoch() - (tonumber(at) or 0))))
    if s < 60 then return L("刚刚", "now") end
    if s < 3600 then return string.format(L("%d分", "%dm"), math.floor(s / 60)) end
    if s < 86400 then return string.format(L("%d时", "%dh"), math.floor(s / 3600)) end
    return string.format(L("%d天", "%dd"), math.floor(s / 86400))
end
-- 11-28 用户截图「时间列只剩 1… 2… 看不出几分钟前」：表格时间列改「刚刚 / 3分钟前」，一小时以上写钟点「12:05」，隔天「11-27」
function DC.AgoCol(at)
    at = tonumber(at) or 0
    local s = math.max(0, math.floor(DC._epoch() - at))
    if s < 60 then return L("刚刚", "now") end
    if s < 3600 then return string.format(L("%d分钟前", "%dm ago"), math.floor(s / 60)) end
    if not date then return DC.AgoShortAt(at) end
    return date(s < 86400 and "%H:%M" or "%m-%d", at)
end
-- 这人已经在我队伍里（标「已在队」，不删）
function DC.InMyGroup(name)
    local s = short(name)
    if not s or not UnitExists then return false end
    local raid = false
    if IsInRaid then local ok, v = pcall(IsInRaid); raid = ok and clean(v) and true or false end
    local n = raid and 40 or 4
    for i = 1, n do
        local u = (raid and "raid" or "party") .. i
        local ok, e = pcall(UnitExists, u)
        if ok and clean(e) then
            local okN, un = pcall(UnitName or function() end, u)
            un = okN and short(clean(un)) or nil
            if un == s or fullName(u) == s then return true end
        end
    end
    return false
end

local function seg(parent, text, w, fn)
    local b = (ns.SegButton or ns.Button)(parent, text, w, 22, fn)
    return b
end
local function sel(b, on) if ns.SegSelect and rawget(b, "_segFs") then ns.SegSelect(b, on) end end

-- 职业图标按钮（招人页「职业：」那排 + 11-15「来密我的人」职业筛选弹层共用）：
--   11-12 用户「换成职业图标」：职业图标图集（CLASS_ICON_TCOORDS，没有就用内置坐标）+ 「不要」叠红 ×
local function clsIconBtn(parent, c, w, fn)
    local b = seg(parent, "", w, fn)
    local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetSize(18, 18); ic:SetPoint("CENTER")
    ic:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    local tc = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[c]) or DC.CLS_TC[c]
    if tc then ic:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
    local no = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); no:SetPoint("CENTER", 0, 0); no:SetText("|cffff3333×|r")
    rawset(b, "_ic", ic); rawset(b, "_no", no)
    return b
end
-- v = nil（不限，灰）/ "want"（要，亮）/ "no"（不要，叠红 ×）
local function paintCls(b, c, v)
    local ic, no = rawget(b, "_ic"), rawget(b, "_no")
    if ic then
        b:SetText("")
        if ic.SetDesaturated then ic:SetDesaturated(v ~= "want") end
        ic:SetAlpha(v == "want" and 1 or (v == "no" and 0.45 or 0.6))
        no:SetShown(v == "no")
    else
        local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
        local hex = col and (col.colorStr or (col.r and string.format("ff%02x%02x%02x", col.r * 255, col.g * 255, col.b * 255))) or "ffffffff"
        b:SetText(v == "no" and ("|cffff5555×" .. DC.ClsName(c, true) .. "|r") or ("|c" .. hex .. DC.ClsName(c, true) .. "|r"))
    end
    sel(b, v == "want")
end

local function slider(parent, w)
    local s = CreateFrame("Slider", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    s:SetSize(w, 16)
    if s.SetOrientation then s:SetOrientation("HORIZONTAL") end
    if s.SetBackdrop then
        pcall(s.SetBackdrop, s, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        s:SetBackdropColor(0.08, 0.08, 0.1, 1); s:SetBackdropBorderColor(0.4, 0.4, 0.42, 1)
    end
    if s.SetThumbTexture then s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal") end
    s:SetMinMaxValues(1, 60)
    if s.SetValueStep then s:SetValueStep(1) end
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouse(true)
    return s
end

local function rowFrame(parent, i, w)
    local rows = rawget(parent, "_rows")   -- ⛔ 懒建的字段一律 rawget：框体的元表可能给没设过的键返回方法
    if not rows then rows = {}; rawset(parent, "_rows", rows) end
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, parent)
    r:SetSize(w, 40)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 42)
    local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06)
    r.t = r:CreateFontString(nil, "OVERLAY", "GameFontNormal"); r.t:SetPoint("TOPLEFT", 6, -4); r.t:SetPoint("RIGHT", -134, 0); r.t:SetJustifyH("LEFT")
    r.s = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); r.s:SetPoint("TOPLEFT", 6, -22); r.s:SetPoint("RIGHT", -134, 0); r.s:SetJustifyH("LEFT")
    if r.t.SetWordWrap then r.t:SetWordWrap(false); r.s:SetWordWrap(false) end
    r.b = ns.Button(r, "", 64, 22); r.b:SetPoint("RIGHT", -4, 0)
    -- 11-10 用户「可以私聊，可以邀请」：每行都多一个「私聊」（打开对他的私聊输入框，自己写）
    r.w = ns.Button(r, L("私聊", "Whisper"), 56, 22); r.w:SetPoint("RIGHT", r.b, "LEFT", -4, 0)
    r:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine(self.tip[1], 1, 0.82, 0)
        for k = 2, #self.tip do GameTooltip:AddLine(self.tip[k], 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", HIDE)
    rows[i] = r
    return r
end

-- 11-12 「来密我的人」表格：名字 | 职业 | 等级 | 职责 | 说的话 | 多久前 | 私聊 / 邀请（一人一行，悬停看他说过的全部）
-- 11-13 用户截图「这里有一些信息被缩略掉了，可以展开点不」：「说的话」只露两三个字 → 列宽重分（378 宽的表）：
--   名字列带职业图标（职业名进悬停 / 展开），等级职责合成一列（「25 奶」「30 坦/奶」），时间短写（「3分」），按钮收窄；
--   说的话还放不下 → 点这一行展开成多行完整原文（全名-服务器 + 他说过的每一句），再点收起；悬停也给全文
-- 11-28 用户截图「名字被截断（燕知春…）」「时间只剩 1…」：窗口加宽后名字列跟着宽（全名「名 姓」放得下），时间列写「3分钟前 / 12:05」
-- 11-28 用户截图「等级和装等分开列」「所在位置单独一列」：名字 | 等级 | 装等（满级本才有）| 职责 | 位置 | 说的话 | 时间 | 按钮；
--   { 键, x, 宽 }，宽 0 = 这列藏起来；「说的话」(txt) 吃剩下的宽；窗口窄了先压「说的话」，压到 120 以下再藏「位置」
DC.TCOL = { { "name", 4, 120 }, { "lv", 128, 26 }, { "il", 158, 0 }, { "role", 158, 40 }, { "pos", 202, 0 }, { "txt", 202, 0 } }
DC.ROW_H, DC.ROW_GAP, DC.LINE_H, DC.AGO_W = 22, 1, 13, 54
local colV, colSig = 0, nil   -- 列宽变了才 +1（各行 / 表头按它挪）
function DC.SetNameW(listW)
    listW = tonumber(listW) or 376
    local nw = math.max(90, math.min(150, math.floor(listW * 0.19)))
    local w = { name = nw, lv = 26, il = DC.MaxLv() and 30 or 0, role = 40, pos = 0 }
    local x = 4 + nw + 4 + 26 + 4 + (w.il > 0 and w.il + 4 or 0) + 40 + 4
    local free = listW - 155 - x   -- 155 = 时间 + 私聊 / 邀请 / ×
    if free - 94 >= 120 then w.pos = math.min(110, math.max(90, math.floor(free * 0.25))) end
    local sig, cx = "", 4
    for _, c in ipairs(DC.TCOL) do
        c[2], c[3] = cx, w[c[1]] or 0
        if c[3] > 0 then cx = cx + c[3] + 4 end
        sig = sig .. c[2] .. ":" .. c[3] .. ","
    end
    if sig ~= colSig then colSig, colV = sig, colV + 1 end
    return nw
end
function DC.PlaceCols(r)
    if rawget(r, "colv") == colV then return end
    rawset(r, "colv", colV)
    for _, c in ipairs(DC.TCOL) do
        local fs = r.c[c[1]]
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", c[2], -5)
        if c[1] == "txt" then fs:SetPoint("RIGHT", r.ago, "LEFT", -4, 0); fs:Show() else fs:SetWidth(c[3]); fs:SetShown(c[3] > 0) end
    end
end
-- 表头跟着列：能排序的列（名字 / 等级 / 装等 / 职责）是按钮，「位置」「说的话」是字
local function placeHead(R)
    if rawget(R, "headv") == colV then return end
    rawset(R, "headv", colV)
    for _, c in ipairs(DC.TCOL) do
        local h = R.sortBtns[c[1]] or rawget(R, "hd_" .. c[1])
        if h then
            h:ClearAllPoints(); h:SetPoint("LEFT", R.repHead, "LEFT", c[2], 0)
            if c[1] == "txt" then h:SetPoint("RIGHT", R.repHead, "RIGHT", -153, 0) else h:SetWidth(math.max(1, c[3])); h:SetShown(c[3] > 0) end
        end
    end
end
DC.REP_TOP = 118   -- 11-15 列表顶边（「来密我的人」那行下面多了一行筛选条：筛选条 -80、表头 -100、列表 -118）
DC.expanded = DC.expanded or {}
local function smallFont(b)
    if b.SetNormalFontObject then pcall(b.SetNormalFontObject, b, "GameFontNormalSmall") end
    if b.SetHighlightFontObject then pcall(b.SetHighlightFontObject, b, "GameFontHighlightSmall") end
    if b.SetDisabledFontObject then pcall(b.SetDisabledFontObject, b, "GameFontDisableSmall") end
end
local function repRow(parent, i, w)
    local rows = rawget(parent, "_trows")
    if not rows then rows = {}; rawset(parent, "_trows", rows) end
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, parent)
    r:SetSize(w, DC.ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * (DC.ROW_H + DC.ROW_GAP))
    local bg = r:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.07)
    r.bg, r.alt = bg, i % 2 == 0 and 0.03 or 0.07
    -- 11-13 行尾「×」= 只删这一个人（列表不再自己清，用户自己删）；按钮都钉在第一行高度（展开后不跟着往下跑）
    r.x = ns.Button(r, "×", 16, 20, function(self) local s = rawget(self, "who"); if s then DC.RemoveReply(s); if ns.LfgSolo then ns.LfgSolo.Hide(s) end; DC.Render() end end); r.x:SetPoint("TOPRIGHT", -2, -1)
    r.b = ns.Button(r, L("邀请", "Inv"), 40, 20); r.b:SetPoint("RIGHT", r.x, "LEFT", -2, 0)
    r.w = ns.Button(r, L("私聊", "Tell"), 32, 20); r.w:SetPoint("RIGHT", r.b, "LEFT", -2, 0)
    smallFont(r.x); smallFont(r.b); smallFont(r.w)
    r.ago = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); r.ago:SetPoint("RIGHT", r.w, "LEFT", -3, 0); r.ago:SetWidth(DC.AGO_W); r.ago:SetJustifyH("RIGHT")
    if r.ago.SetWordWrap then r.ago:SetWordWrap(false) end
    r.c = {}
    for _, col in ipairs(DC.TCOL) do
        local fs = r:CreateFontString(nil, "OVERLAY", col[1] == "name" and "GameFontNormalSmall" or "GameFontHighlightSmall")
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        r.c[col[1]] = fs
    end
    DC.PlaceCols(r)
    -- 展开后的完整原文（整行宽，按钮下面）
    r.full = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.full:SetPoint("TOPLEFT", 6, -DC.ROW_H); r.full:SetWidth(w - 12); r.full:SetJustifyH("LEFT")
    if r.full.SetJustifyV then r.full:SetJustifyV("TOP") end
    if r.full.SetWordWrap then r.full:SetWordWrap(true) end
    r.full:Hide()
    r:SetScript("OnClick", function(self)
        local s = rawget(self, "who")
        if not s then return end
        DC.expanded[s] = (not DC.expanded[s]) or nil
        DC.Render()
    end)
    r:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine(self.tip[1], 1, 0.82, 0)
        for k = 2, #self.tip do GameTooltip:AddLine(self.tip[k], 1, 1, 1, true) end
        -- 11-14 BIS 撞装（BisShare.lua，HOLD；拍板 ④ 招人列表显示撞装，只给信息）：信标没加载 = 没有这几行
        local pp, BSx = rawget(self, "pp"), ns.BisShare
        if pp and BSx and BSx.RecruitTip and DC.view == "recruit" then
            local rd = DC.RecDungeon and DC.RecDungeon()
            pcall(BSx.RecruitTip, GameTooltip, pp.short, pp.author, pp.cls, DC.LevelOf and DC.LevelOf(pp), rd and rd.n)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", HIDE)
    rows[i] = r
    return r
end
-- 展开那几行的文字：全名-服务器 · 职业，下面他说过的每一句
function DC.ReplyFullText(p)
    local lines = { "|cffffd100" .. tostring(p.author or p.short) .. "|r" .. (p.clsName and ("  " .. p.clsName) or "") }
    for _, t in ipairs(p.hist or { p.text }) do lines[#lines + 1] = "· " .. tostring(t) end
    return table.concat(lines, "\n"), #lines
end
function DC.LvRoleText(lv, rs, guessed, asked)
    local ONE = { TANK = L("坦", "T"), HEALER = L("奶", "H"), DAMAGER = L("输", "D") }
    local rn = {}
    for _, r in ipairs(rs or {}) do rn[#rn + 1] = ONE[r] end
    local role = #rn > 0 and ((guessed and "|cff9a9a9a" or "|cff66ccff") .. table.concat(rn, "/") .. "|r") or nil
    if lv and role then return tostring(lv) .. " " .. role end
    if lv then return tostring(lv) end
    -- 11-15 用户开着「隐藏自发」看不到反问：问过、等级还空着 → 等级位置一律橙色「问了」（职责是职业推出来的灰「输」也照样标，原来只有两样都空才标）
    if asked then return "|cffffaa33" .. L("问了", "asked") .. "|r" .. (role and (" " .. role) or "") end
    if role then return role end
    return "|cff777777-|r"
end
function DC.ReplyCells(p)
    local col = p.cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.cls]
    local hex = col and (col.colorStr or (col.r and string.format("ff%02x%02x%02x", col.r * 255, col.g * 255, col.b * 255))) or "ffffffff"
    local lv, il = lvIl(p)
    local rs, guessed = DC.RolesOf(p)
    local rn = {}
    -- 一个职责写全（坦克 / 治疗 / 输出）；能打多个就用单字（坦/奶/输），不然这一列被截成「坦克/…」
    local ONE = { TANK = L("坦", "T"), HEALER = L("奶", "H"), DAMAGER = L("输", "D") }
    for _, r in ipairs(rs) do rn[#rn + 1] = #rs > 1 and ONE[r] or DC.RoleName(r):gsub(L("伤害输出", "Damage"), L("输出", "DPS")) end
    local pick = p.cls and DC.ClsPick(p.cls)
    local clsTxt = p.cls and DC.ClsName(p.cls, true) or (p.clsName or "?")
    local tc = p.cls and ((CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[p.cls]) or DC.CLS_TC[p.cls])
    local icon = tc and string.format("|TInterface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES:14:14:0:0:256:256:%d:%d:%d:%d|t",
        tc[1] * 256, tc[2] * 256, tc[3] * 256, tc[4] * 256) or ""
    if pick == "no" then clsTxt = "|cffff5555×" .. clsTxt .. "|r" elseif pick == "want" then clsTxt = "|cff33ff99" .. clsTxt .. "|r"
    else clsTxt = "|c" .. hex .. clsTxt .. "|r" end
    local guild = DC.IsGuild(p.author)
    local asked = rawget(p, "asked") and ("|cffffaa33" .. L("问了", "asked") .. "|r") or "|cff777777—|r"
    -- 11-28「说的话」开头别重复已经抽成列的：只挂了集合石的散人，原话是「在集合石单人求组 · 在暴风城」→ 地区进「位置」列
    local txt = p.text
    local e = rawget(p, "lfgOnly") and rawget(p, "lfg")
    if type(e) == "table" and not e.comment and not e.title then txt = "" end   -- 开头的「[集合石]」标签就够了
    return {
        guild = guild,
        name = icon .. "|c" .. hex .. p.short .. "|r",
        cls = icon .. clsTxt,
        lv = lv and tostring(lv) or ((not DC.MaxLv()) and asked or "|cff777777—|r"),
        il = il and tostring(il) or (DC.MaxLv() and asked or "|cff777777—|r"),
        pos = DC.PosOf(p) or "",
        role = #rn > 0 and ((guessed and "|cff9a9a9a" or "|cff66ccff") .. table.concat(rn, "/") .. "|r")
            or (rawget(p, "asked") and "|cffffaa33" .. L("问了", "asked") .. "|r" or "|cff777777-|r"),
        -- 名字列只有 92 宽，标签放「说的话」开头（一直看得见，不挤名字）
        txt = guild and (DC.GuildTag() .. " " .. txt) or txt,
    }
end

-- ---------- 11-15「来密我的人」点表头排序 + 筛选条（用户「点击排序功能做一下」「筛选功能做一下」）----------
--   排序：表头「名字 / 等级 / 职责 / 时间」点一下按这一列排，再点一下反过来；记存档 rec.rsort = { k, desc }，默认按时间最新在上
--     没报等级 / 职责未知的不管正反都排最后；职责按 坦 → 奶 → 输 → 未知（能打几样的按排最前的那样算）
--   筛选：只影响显示，不删数据；记存档 rec.rfilter = { roles = {TANK=true…}, lvAny, unasked, full, cls = {MAGE="want"/"no"} }
--     等级默认跟招人的最低 / 最高级走（没报等级的照常显示），lvAny = 不限
DC.RSORT_KEYS = { name = true, lv = true, il = true, role = true, time = true }
DC.ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }
function DC.RepSort()
    local s = DC.DB().rec.rsort
    if type(s) == "table" and DC.RSORT_KEYS[s.k] then return s.k, s.desc and true or false end
    return "time", true
end
function DC.ClickSort(k)
    if not DC.RSORT_KEYS[k] then return end
    local cur, desc = DC.RepSort()
    if cur == k then desc = not desc else desc = (k == "time") end   -- 换列：时间第一下最新在上，别的第一下从小到大
    DC.DB().rec.rsort = { k = k, desc = desc or nil }
end
function DC.RoleRank(p)
    local best = 4
    for _, r in ipairs((DC.RolesOf(p))) do local n = DC.ROLE_RANK[r]; if n and n < best then best = n end end
    return best
end
function DC.SortReplies(list)
    local k, desc = DC.RepSort()
    local items = {}
    for i, p in ipairs(list) do
        local v
        if k == "name" then v = DC.LowerAscii(tostring(p.short or ""))
        elseif k == "lv" then v = DC.LevelOf(p)
        elseif k == "il" then v = DC.IlvlOf(p)
        elseif k == "role" then v = DC.RoleRank(p); if v >= 4 then v = nil end
        else v = tonumber(p.at) end
        items[#items + 1] = { p = p, i = i, v = v }
    end
    table.sort(items, function(a, b)
        local va, vb = a.v, b.v
        if va ~= nil and vb == nil then return true end   -- 没值的（没报等级 / 职责未知）不管正反都在最后
        if va == nil and vb ~= nil then return false end
        if va ~= nil and va ~= vb then if desc then return va > vb end return va < vb end
        return a.i < b.i   -- 一样的保持原来顺序（最新密我的在前）
    end)
    local out = {}
    for n, it in ipairs(items) do out[n] = it.p end
    return out
end
function DC.RepFilter()
    local r = DC.DB().rec
    if type(r.rfilter) ~= "table" then r.rfilter = {} end
    return r.rfilter
end
function DC.RfRoleOn(role) local f = DC.RepFilter(); return (f.roles and f.roles[role]) == true end
function DC.SetRfRole(role, on)
    local f = DC.RepFilter()
    f.roles = f.roles or {}
    f.roles[role] = on and true or nil
    if next(f.roles) == nil then f.roles = nil end
end
function DC.ClearRfRoles() DC.RepFilter().roles = nil end
-- 等级筛选范围：跟招人设置走；「不限」返回 nil
function DC.RfLvRange()
    if DC.RepFilter().lvAny then return nil end
    if DC.DB().rec.noLv then return nil end   -- 关了「喊等级」（等级拖动条灰掉）：招人不限等级，列表也不按等级筛
    return DC.RecRange()
end
function DC.ToggleRfLv() local f = DC.RepFilter(); f.lvAny = (not f.lvAny) or nil end
function DC.ToggleRf(key) local f = DC.RepFilter(); f[key] = (not f[key]) or nil end
function DC.RfCls(c) local f = DC.RepFilter(); return f.cls and f.cls[c] or nil end
function DC.CycleRfCls(c)   -- 不限 → 要 → 不要 → 不限（跟招人页职业图标一样）
    local f = DC.RepFilter()
    local v = DC.RfCls(c)
    f.cls = f.cls or {}
    f.cls[c] = (v == nil and "want") or (v == "want" and "no") or nil
    if next(f.cls) == nil then f.cls = nil end
end
function DC.RfClsCount() local n = 0; for _ in pairs(DC.RepFilter().cls or {}) do n = n + 1 end; return n end
function DC.ClearRfCls() DC.RepFilter().cls = nil end
-- 清除筛选：职责 / 没问过 / 报全 / 职业都清掉，等级切到「不限」= 全部显示
function DC.ClearRf() DC.DB().rec.rfilter = { lvAny = true } end
function DC.RfPass(p)
    local f = DC.RepFilter()
    local rs = DC.RolesOf(p)
    if f.roles then
        local hit = false
        for _, r in ipairs(rs) do if f.roles[r] then hit = true end end
        if not hit then return false end
    end
    local lv = DC.LevelOf(p)
    local lo, hi = DC.RfLvRange()
    if lo and lv and (lv < lo or lv > hi) then return false end
    if f.unasked and rawget(p, "asked") then return false end
    if f.full and not (lv and #rs > 0) then return false end   -- 报全 = 等级 + 职责都有（职业推出来的「输」也算）
    if f.cls then
        local v = p.cls and f.cls[p.cls] or nil
        if v == "no" then return false end
        local want = false
        for _, x in pairs(f.cls) do if x == "want" then want = true end end
        if want and v ~= "want" then return false end
    end
    return true
end
-- 列表要显示的：筛过、排过序的人 + 筛掉几人 + 一共几人
function DC.ViewReplies()
    local all = DC.PruneReplies()
    -- 11-15 集合石散人（LfgSolo.lua，HOLD）：先合进来（同一个人合成一行），再跟密我的人一起过筛选、排序；没加载 = 和以前一样
    if ns.LfgSolo then local okS, l = pcall(ns.LfgSolo.Rows, all); if okS and type(l) == "table" then all = l end end
    local keep, cut = {}, 0
    for _, p in ipairs(all) do if DC.RfPass(p) then keep[#keep + 1] = p else cut = cut + 1 end end
    return DC.SortReplies(keep), cut, #all
end

-- 「副本：」下拉弹层（插件没有通用下拉控件 → 简单的弹出按钮列表）：顶上「全部副本」，
--   下面两段两列按钮：「频道里有人组」（带条数）/「适合你等级 · 暂时没人组」（条数 0 灰显，也能先选上等人）；点一下选上 / 取消，可多选
-- 弹层外框（求组页按副本筛选 / 11-28 组队页选副本 共用）：深底金边 + 标题 + 右上「关闭」
local function popFrame(host, y, title)
    local f = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetPoint("TOPLEFT", 0, y)
    f:SetWidth(rawget(host, "w") or 380)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.045, 0.06, 0.98); f:SetBackdropBorderColor(1, 0.82, 0, 0.8)
    end
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", 8, -8)
    t:SetText(title)
    f.close = ns.Button(f, L("关闭", "Close"), 52, 20, function() f:Hide() end)
    f.close:SetPoint("TOPRIGHT", -6, -5)
    rawset(f, "_btns", {})
    f:Hide()
    return f
end
local function dgPop()
    local S = DC.panel and DC.panel.seek
    if not S then return nil end
    local f = rawget(S, "dgPop")
    if f then return f end
    f = popFrame(S, -50, L("按副本筛选（可多选）", "Filter by dungeon (multi-select)"))
    f.all = seg(f, L("全部副本", "All dungeons"), 120, function() DC.ClearDg(); DC.Render() end)
    f.all:SetPoint("TOPLEFT", 8, -30)
    f.h1 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.h2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.h3 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.none = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.none:SetText(L("还没识别到组队消息，也没有适合你等级的副本", "No group posts yet and no dungeon fits your level"))
    rawset(S, "dgPop", f)
    return f
end
function DC.RenderDgMenu(lv)
    local f = dgPop()
    if not f then return end
    lv = lv or tonumber(clean(UnitLevel and UnitLevel("player"))) or 0
    local seen, idle, raid = DC.DgMenu(lv)
    raid = raid or {}
    sel(f.all, DC.DgFilter() == nil)
    local btns = rawget(f, "_btns")
    local W = (rawget(DC.panel.seek, "w") or 380) - 16
    local colW = math.floor((W - 6) / 2)
    local y, k = -58, 0
    local items = {}   -- 测试用：这一次画出来的 { n, cnt, on, idle }
    local function section(head, list, isIdle)
        if #list == 0 then head:Hide(); return end
        head:ClearAllPoints(); head:SetPoint("TOPLEFT", 8, y); head:Show()
        y = y - 16
        for i, it in ipairs(list) do
            k = k + 1
            local b = btns[k]
            if not b then b = seg(f, "", colW, nil); b:SetHeight(20); btns[k] = b end
            local col = (i - 1) % 2
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8 + col * (colW + 6), y); b:Show()
            if col == 1 or i == #list then y = y - 22 end
            local txt = dname(it.n) .. (it.size and (" " .. it.size .. L("人", "p")) or "") .. " (" .. it.cnt .. ")"
            if it.cnt == 0 and not it.on then txt = "|cff808080" .. txt .. "|r" end
            b:SetText(txt)
            sel(b, it.on)
            local name, lvt = it.n, lvText(it)
            b:SetScript("OnClick", function() DC.SetDg(name, not DC.DgOn(name)); DC.Render() end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(dname(name), 1, 0.82, 0)
                GameTooltip:AddLine(lvt, 1, 1, 1)
                GameTooltip:AddLine(L("点一下选上 / 取消，可多选；副本里的各个区（如图书馆 / 墓地）都算在这个副本里", "Click to toggle (multi-select); all wings count"), 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", HIDE)
            items[#items + 1] = { n = it.n, cnt = it.cnt, on = it.on, idle = isIdle }
        end
        y = y - 4
    end
    f.h1:SetText(L("频道里有人组", "Posted in channels"))
    f.h2:SetText(L("适合你等级 · 暂时没人组", "Fits your level - no posts yet"))
    section(f.h1, seen, false)
    section(f.h2, idle, true)
    f.h3:SetText(L("团本", "Raids"))
    section(f.h3, raid, true)
    for i = k + 1, #btns do btns[i]:Hide() end
    if #seen == 0 and #idle == 0 and #raid == 0 then
        f.none:ClearAllPoints(); f.none:SetPoint("TOPLEFT", 8, y); f.none:Show(); y = y - 18
    else f.none:Hide() end
    f:SetHeight(-y + 6)
    rawset(f, "items", items)
end
function DC.ToggleDgMenu()
    local f = dgPop()
    if not f then return end
    if f:IsShown() then f:Hide(); return end
    f:Show()
    DC.RenderDgMenu()
end
-- 11-28 用户「如何能刷新」：状态行第二行「最后收到组队消息：x秒前 · 正在监听：综合 / 交易 / 寻求组队…」（就是 DC.Channels 那份加入的频道）
DC.LFG_CHANS = { "寻求组队", "lookingforgroup", "世界", "world" }
function DC.HasLfgChan()
    for _, c in ipairs(DC.Channels()) do
        if not c.guild and has(lowerAscii(c.name), DC.LFG_CHANS) then return true end
    end
    return false
end
function DC.ListenText()
    local n = {}
    for _, c in ipairs(DC.Channels()) do n[#n + 1] = (c.name:gsub("%s*%-.*$", "")) end
    local s = (DC.lastPost and string.format(L("最后收到组队消息：%s", "Last group post: %s"), ago(DC.lastPost)) or L("还没收到组队消息", "No group posts yet"))
        .. "  ·  " .. (#n > 0 and (L("正在监听：", "Listening: ") .. table.concat(n, " / ")) or L("没加入任何频道", "Not in any channel"))
    local LS = ns.LfgScan
    if LS and LS.Status then local ok, t = pcall(LS.Status); if ok and type(t) == "string" and t ~= "" then s = s .. "  ·  " .. t end end
    return s
end
function DC.JoinLfg()   -- 只在玩家点「加入寻求组队」时调
    if not JoinChannelByName then return false end
    return (pcall(JoinChannelByName, L("寻求组队", "LookingForGroup")))
end

local function renderSeek(P)
    local my = DC.MyRole()
    for role, b in pairs(P.roleBtns) do
        local can = DC.CanRole(role)
        sel(b, role == my)
        if b.SetEnabled then b:SetEnabled(can) end
        b:SetAlpha(can and 1 or 0.4)
    end
    local lv = tonumber(clean(UnitLevel and UnitLevel("player"))) or 0
    local onlyMine = DC.DB().fitLv ~= false
    sel(P.fit, onlyMine)
    local picked, list, lvOut, dgOut, gkOut = DC.SeekList(lv)
    local shown = 0
    local gf = DC.DB().gkF
    if rawget(P, "gkBtn") then
        P.gkBtn:SetText(gf == "only" and L("只看G团", "GDKP only") or gf == "no" and L("不看G团", "No GDKP") or L("G团", "GDKP"))
        sel(P.gkBtn, gf ~= nil)
    end
    local filtered = DC.DgFilter() ~= nil
    if rawget(P, "dgBtn") then
        P.dgBtn:SetText(DC.DgLabel() .. " |TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-3|t")
        sel(P.dgBtn, filtered)
        sel(P.dgAll, not filtered)
        local pop = rawget(P, "dgPop")
        if pop and pop:IsShown() then DC.RenderDgMenu(lv) end
    end
    for _, p in ipairs(picked) do
        local d = DC.Dungeons()[p.d]
        do
            shown = shown + 1
            local r = rowFrame(P.list, shown, P.listW)
            r:Show()
            -- 11-10 用户「区分是求组，还是组人」：开头标签，组人（队长在招人）橙色、求组（散人找队）蓝色
            r.t:SetText((p.lfg and ("|cff66ccff[" .. L("求组", "LFG") .. "]|r ") or ("|cffff9933[" .. L("组人", "LFM") .. "]|r "))
                .. (p.gk and ("|cffff66cc[" .. L("G团", "GDKP") .. "]|r ") or "")   -- 11-28 G团（金币拍卖团）粉色标签
                .. GOLD .. dname(d.n) .. (p.wing and ("·" .. ns.TD(p.wing)) or "") .. "|r  " .. DIM .. lvText(d) .. "|r")
            r.w:SetScript("OnClick", function() DC.Tell(p.author) end)
            -- 11-10 用户「公会的人，特别标注」：名字后绿色「公会」，排在前面
            local gb = p.gk and DC.GdkpBrief and DC.GdkpBrief(p.gk) or ""
            r.s:SetText((gb ~= "" and ("|cffff99dd" .. gb .. "|r  ·  ") or "") .. DC.NeedText(p) .. "  ·  " .. DC.WhoText(p) .. (p.guild and (" " .. DC.GuildTag()) or "") .. "  ·  " .. ago(p.t))
            r.tip = { p.short .. (p.ch and ("（" .. p.ch .. "）") or ""), p.text }
            if p.guild then r.tip[3] = DC.GuildTip() end
            -- G团：悬停先列解析出来的（开门费 / 地板价 / 起拍 / 其它 / 规则，认不出的不写），下面是原话
            if p.gk and DC.GdkpTip then
                local gt = DC.GdkpTip(p.gk)
                table.insert(gt, 1, "|cffff66cc" .. L("G团（金币拍卖团）", "GDKP") .. "|r")
                for k = #gt, 1, -1 do table.insert(r.tip, 2, gt[k]) end
            end
            local applied = DC.Applied(p.author)
            if p.lfg then
                r.b:SetText(L("邀请", "Invite")); r.b:SetEnabled(true)
                r.b:SetScript("OnClick", function() DC.Invite(p.author) end)
            else
                r.b:SetText(applied and L("已申请", "Applied") or L("申请", "Apply")); r.b:SetEnabled(not applied)
                r.b:SetScript("OnClick", function() DC.Apply(p); DC.Render() end)
            end
            if ns.GearApplyRow then pcall(ns.GearApplyRow, r, p) end   -- 12-15 「附装备」（_Group 的 GearApplyHook.lua → _GearApply，HOLD）：组人消息「申请」旁一键把装等 + 装备链接密给队长
            if ns.LfgScan then pcall(ns.LfgScan.Decorate, r, p, d) end   -- 11-28 集合石（LfgListScan.lua，HOLD）：集合石队伍整行重画 / 频道那条挂「[集合石 3/5人]」
        end
    end
    local rows = rawget(P.list, "_rows") or {}
    for i = shown + 1, #rows do rows[i]:Hide() end
    P.list:SetHeight(math.max(10, shown * 42))
    -- 选了副本却一条都没有：空态写明是筛选筛的，别让人以为插件没读到
    if filtered and shown == 0 then
        P.empty:SetText(L("选的副本暂时没人组，点「全部副本」看其它", "Nobody is grouping for the picked dungeons yet - click All dungeons to see the rest"))
    else
        P.empty:SetText(rawget(P, "emptyDef") or "")
    end
    P.empty:SetShown(shown == 0)
    local st = string.format(L("10 分钟内从各频道识别到 %d 条组队消息，列出 %d 条", "%d group posts from channels in the last 10 min, %d shown"), #list, shown)
    if onlyMine and lvOut > 0 then
        st = st .. string.format(L("（另 %d 条不在你的等级，点「适合我等级」看全部）", " (%d more outside your level: untick My level)"), lvOut)
    end
    if filtered then
        st = st .. string.format(L("；已按副本筛选，筛掉 %d 条（点「全部副本」看全部）", "; dungeon filter on, %d hidden (click All dungeons)"), dgOut)
    end
    if gkOut > 0 then st = st .. string.format(L("；G团筛选挡住 %d 条", "; GDKP filter hid %d"), gkOut) end
    if ns.LfgScan and ns.LfgScan.Note then local okN, nt = pcall(ns.LfgScan.Note, P); if okN and type(nt) == "string" and nt ~= "" then st = st .. nt end end   -- 11-28 集合石（LfgListScan.lua，HOLD）「；集合石 N 条（x 秒前搜的，点刷新再搜）」；Note(P) 顺带放空态「搜索集合石」按钮
    P.status:SetText(st .. "\n" .. DC.ListenText())
    if rawget(P, "joinBtn") then P.joinBtn:SetShown(not DC.HasLfgChan()) end
end

local function renderRecruit(P)
    local d = DC.RecDungeon()
    local lo, hi = DC.RecRange()
    P.dname:SetText(GOLD .. (d and dname(d.n) or "?") .. "|r  " .. DIM .. (d and lvText(d) or "") .. "|r |TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-3|t")
    rawset(P, "busy", true)
    P.sLo:SetValue(lo); P.sHi:SetValue(hi)
    rawset(P, "busy", false)
    P.loTxt:SetText(string.format(L("最低 %d 级", "Min Lv %d"), lo)); P.hiTxt:SetText(string.format(L("最高 %d 级", "Max Lv %d"), hi))
    local r = DC.DB().rec
    -- 11-28「需要」按钮：不要 / 要 / 要几个（「坦克×2」）；职业图标角上数字 = 要几个
    for role, b in pairs(P.needBtns) do
        local v = DC.RoleVal(role)
        b:SetText(DC.RoleName(role) .. (type(v) == "number" and ("×" .. v) or ""))
        sel(b, v ~= false)
    end
    local need = DC.NeedSet()
    local gd = DC.RenderRecExtras and DC.RenderRecExtras(P) or 0   -- 11-28 开了 G团多一排（_GroupRec）
    P.cl:ClearAllPoints(); P.cl:SetPoint("TOPLEFT", 0, -118 - gd)
    P.chanBox:ClearAllPoints(); P.chanBox:SetPoint("TOPLEFT", 50, -114 - gd)
    P.noChan:ClearAllPoints(); P.noChan:SetPoint("TOPLEFT", 50, -118 - gd)
    if P.avgBtn then P.avgBtn:SetText(DC.MaxLv() and L("报装等", "Say iLvl") or L("报均级", "Avg lvl")) end
    local pop = rawget(P, "recPop")
    if pop and pop:IsShown() and DC.RenderRecMenu then DC.RenderRecMenu() end
    sel(P.lvBtn, not r.noLv)
    sel(P.ssBtn, r.ss and true or false)
    if P.voiceBtn then sel(P.voiceBtn, DC.VoiceText() ~= "") end
    if P.nvBtn then
        local nv = DC.NeedVoice()
        P.nvBtn:SetText(nv == "KK" and L("要求KK语音", "Need KK") or nv == "YY" and L("要求YY语音", "Need YY") or L("要求语音", "Need voice"))
        sel(P.nvBtn, nv ~= nil)
    end
    if P.abbrBtn then sel(P.abbrBtn, r.abbr and true or false) end
    if P.avgBtn then sel(P.avgBtn, r.avg and true or false) end
    -- 12-04 角上数字 = 还缺几个（和喊话一致）；设了但队里已经够了 = 绿勾
    local gp = next(need.class) and DC.CurGaps and DC.CurGaps() or nil
    for c, b in pairs(P.clsBtns or {}) do
        local n = need.class[c]
        local k = gp and gp.class[c] or n
        paintCls(b, c, (n and n > 0) and "want" or DC.ClsPick(c))
        if rawget(b, "_n") then b._n:SetText(n and n > 0 and ((k and k > 0) and k or "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t") or "") end
    end
    for _, w in ipairs({ P.sLo, P.sHi, P.loTxt, P.hiTxt }) do w:SetAlpha((r.noLv or (d and d.raid)) and 0.35 or 1) end   -- 12-14 团本不喊等级：拖动条变灰
    -- 频道按钮：按当前加入的频道重排
    local chans = DC.Channels()
    if not rawget(P, "chanBtns") then rawset(P, "chanBtns", {}) end
    local x, y = 0, 0
    for i, c in ipairs(chans) do
        local b = P.chanBtns[i]
        if not b then
            b = seg(P.chanBox, "", 96, nil)
            P.chanBtns[i] = b
        end
        local label = c.name:gsub("%s*%-.*$", "")
        b:SetText(label)
        b:SetScript("OnClick", function() DC.SetChan(c.name, not DC.ChanOn(c.name)); DC.Render() end)
        sel(b, DC.ChanOn(c.name))
        if x + 100 > P.w - 24 then x, y = 0, y - 26 end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, y); b:Show()
        x = x + 100
    end
    for i = #chans + 1, #P.chanBtns do P.chanBtns[i]:Hide() end
    if ns.LfgListAuto then x, y = ns.LfgListAuto.Place(P, x, y) end   -- 11-13 集合石（LfgListAuto.lua，HOLD）：「发到」那排最后一个 +「下架」
    if ns.LfgSolo then pcall(ns.LfgSolo.Place, P) end   -- 11-15 读取集合石散人（LfgSolo.lua，HOLD）：「复制到聊天群」那排最右「集合石散人」+「刷新」
    local extra = math.max(0, math.floor(-y / 26 + 0.5) - 1) * 26 + gd   -- 第 3 行起每多一行往下挪 26；开了 G团多一行
    if rawget(P, "lower") then P.lower:ClearAllPoints(); P.lower:SetPoint("TOPLEFT", 0, -(P.lowY + extra)) end
    DC.FitRepList(P, extra)
    P.noChan:SetShown(#chans == 0)
    if not P.edit:HasFocus() then P.edit:SetText(DC.SendText()); P.edit:SetCursorPosition(0) end
    if rawget(P, "tagBtn") then sel(P.tagBtn, DC.TagOn()) end
    if rawget(P, "ownBtn") then sel(P.ownBtn, DC.HideOwnOn and DC.HideOwnOn() or false) end
    if rawget(P, "fullSayBtn") then sel(P.fullSayBtn, r.fullSay and true or false) end
    if rawget(P, "fullTellBtn") then sel(P.fullTellBtn, r.fullTell and true or false) end
    if rawget(P, "mageBtn") then sel(P.mageBtn, r.mageAsk and true or false) end
    P.def:SetEnabled(DC.Custom() ~= nil)
    local left = DC.ShoutLeft()
    P.send:SetText(left > 0 and string.format(L("%d 秒后可再发", "Wait %ds"), left) or L("一键发到勾选的频道", "Send to ticked channels"))
    P.send:SetEnabled(left == 0)
    local shown, y = 0, 0
    local view, cut, total = DC.ViewReplies()   -- 11-15 筛过、排过序的（只影响显示）
    local g, pc = DC.CurGaps and DC.CurGaps(), DC.PartyCount()
    DC.SetNameW(P.listW); placeHead(P)   -- 11-28 列宽（满级本多一列装等、窄了藏位置）
    for _, p in ipairs(view) do
        shown = shown + 1
        local row = repRow(P.rep, shown, P.listW)
        row:Show()
        DC.PlaceCols(row)
        local cells = DC.ReplyCells(p)
        if p.lfg and ns.LfgSolo then pcall(ns.LfgSolo.Cells, p, cells) end   -- 「说的话」开头灰色「[集合石]」
        -- 11-28 按缺口判：已满的整行灰 +「[已满]」，正缺的金底；装了 GI 插件的标「GI」
        local kind = g and DC.Verdict(g, p.cls, p.roles, pc, r.cls) or nil
        rawset(row, "verdict", kind)
        if kind == "no" or kind == "full" then cells.txt = "|cff888888[" .. L("已满", "Full") .. "]|r " .. cells.txt end
        if rawget(p, "gi") then cells.txt = "|cff33ccff[GI]|r " .. cells.txt end
        row:SetAlpha((kind == "no" or kind == "full") and 0.55 or 1)
        for k, fs in pairs(row.c) do fs:SetText(cells[k] or "") end
        -- 时间列「刚刚 / 3分钟前 / 12:05」，悬停给完整时间
        row.ago:SetText(p.at and DC.AgoCol(p.at) or agoShort(p.t))
        rawset(row, "who", p.short)
        rawset(row, "pp", p)   -- 11-14 BIS 撞装：鼠标提示里要他的职业 / 等级
        -- 点行展开 / 收起
        local open = DC.expanded[p.short] and true or false
        local hh = DC.ROW_H
        if open then
            local txt, n = DC.ReplyFullText(p)
            row.full:SetText(txt); row.full:Show()
            local sh = row.full.GetStringHeight and tonumber(row.full:GetStringHeight()) or nil
            local est = n * DC.LINE_H
            if not sh or sh <= 0 or sh > est * 4 then sh = est end   -- 量不到（或量出离谱的数）按行数估
            hh = DC.ROW_H + math.ceil(sh) + 4
        else
            row.full:Hide()
        end
        rawset(row, "open", open)
        row:SetHeight(hh)
        row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -y)
        y = y + hh + DC.ROW_GAP
        -- 同公会：整行淡绿底 + 「说的话」开头绿色 [公会] + 悬停第二行「同公会」
        rawset(row, "guild", cells.guild)
        if row.bg then
            if cells.guild then row.bg:SetColorTexture(0.25, 1, 0.25, 0.14)
            elseif kind == "ok" then row.bg:SetColorTexture(1, 0.82, 0.2, 0.14)
            else row.bg:SetColorTexture(1, 1, 1, row.alt or 0.05) end
        end
        -- 悬停：全名-服务器 · 职业、等级 / 装等、来自哪、他说过的每一句（全文，自动换行）、多久前 + 钟点；点一下展开 / 收起
        local tip = { tostring(p.author or p.short) .. (p.clsName and (" · " .. p.clsName) or "") }
        if cells.guild then tip[#tip + 1] = DC.GuildTip() end
        local lv, il = lvIl(p)
        tip[#tip + 1] = (lv and string.format(L("%d级", "Lv%d"), lv) or L("等级没报", "Level ?")) .. "  ·  " .. (il and (L("装等 ", "iLvl ") .. il) or L("装等没报", "iLvl ?"))
            .. (cells.pos ~= "" and ("  ·  " .. L("在 ", "in ") .. cells.pos) or "")
            .. "  ·  " .. (p.lfg and L("来自：集合石", "From: group finder") or L("来自：密语", "From: whisper")) .. (rawget(p, "gi") and ("  ·  |cff33ccff" .. L("装了 GI 插件", "has GI addon") .. "|r") or "")
        if kind == "no" or kind == "full" then tip[#tip + 1] = "|cff888888" .. L("按组队页设的职业 / 职责数量，他这个已经满了", "Already full per your class / role counts") .. "|r" end
        for _, t in ipairs(p.hist or { p.text }) do tip[#tip + 1] = t end
        if p.at then tip[#tip + 1] = "|cff9a9a9a" .. DC.AgoAt(p.at) .. (date and ("  " .. date("%H:%M", p.at)) or "") .. "|r" end
        row.tip = tip
        -- 11-13 已经进了我的队：按钮写「已在队」、点不了（不删这一行）
        local inGrp = DC.InMyGroup(p.author)
        row.b:SetText(inGrp and L("已在队", "In group") or L("邀请", "Inv"))
        if row.b.SetEnabled then row.b:SetEnabled(not inGrp) end
        rawset(row, "inGroup", inGrp)
        rawset(row.x, "who", p.short)
        if p.firstAt and p.at and p.at - p.firstAt >= 60 then tip[#tip + 1] = "|cff9a9a9a" .. L("第一次密你：", "First whispered: ") .. DC.AgoAt(p.firstAt) .. "|r" end
        tip[#tip + 1] = "|cff9a9a9a" .. (open and L("点一下收起", "Click to collapse") or L("点一下展开完整的话", "Click to expand")) .. "|r"
        row.b:SetScript("OnClick", function() DC.Invite(p.author) end)
        row.w:SetScript("OnClick", function() DC.AskJoin(p) end)
        if p.lfg and ns.LfgSolo then pcall(ns.LfgSolo.Decorate, row, p) end   -- 集合石的悬停几行 /「私聊」发招呼
    end
    local rrows = rawget(P.rep, "_trows") or {}
    for i = shown + 1, #rrows do rrows[i]:Hide() end
    P.rep:SetHeight(math.max(10, y))
    -- 11-15 有人但全被筛掉：空态写明是筛选筛的；表头 / 筛选条只要有人就留着（好改筛选、换排序）
    if total > 0 and shown == 0 then
        P.repEmpty:SetText(string.format(L("%d 人全被筛选挡住了，点右上「已筛掉 %d 人」清除筛选", "All %d hidden by the filter - click 'hidden' to clear it"), total, cut))
    else
        local hint = ""
        if ns.LfgSolo and ns.LfgSolo.EmptyHint then local okH, h = pcall(ns.LfgSolo.EmptyHint); if okH and type(h) == "string" then hint = h end end
        P.repEmpty:SetText((rawget(P, "repEmptyDef") or "") .. hint)
    end
    P.repEmpty:ClearAllPoints(); P.repEmpty:SetPoint("TOPLEFT", 4, total > 0 and -(DC.REP_TOP + 4) or -84)
    P.repEmpty:SetShown(shown == 0)
    P.repHead:SetShown(total > 0)
    if rawget(P, "clearBtn") then P.clearBtn:SetShown(total > 0) end
    rawset(P, "repView", { shown = shown, cut = cut, total = total })   -- 测试用
    DC.RenderRepTools(P, total, cut)
    sel(P.askBtn, DC.AskOn())
end

-- 11-15 表头排序箭头 + 筛选条的选中状态 +「已筛掉 N 人」
DC.RSORT_HEAD = { name = { "名字", "Name" }, lv = { "等级", "Lv" }, il = { "装等", "iLvl" }, role = { "职责", "Role" }, time = { "时间", "Time" } }
function DC.RenderRepTools(P, total, cut)
    local k, desc = DC.RepSort()
    for key, b in pairs(rawget(P, "sortBtns") or {}) do
        local t = DC.RSORT_HEAD[key]
        local txt = L(t[1], t[2])
        if key == k then txt = "|cffffd100" .. txt .. (desc and L("▼", "v") or L("▲", "^")) .. "|r" end
        b.fs:SetText(txt)
        rawset(b, "label", txt)
    end
    local F = rawget(P, "rf")
    if not F then return end
    F:SetShown(total > 0)
    local f = DC.RepFilter()
    sel(F.all, f.roles == nil)
    for role, b in pairs(F.roles) do sel(b, DC.RfRoleOn(role)) end
    local lo, hi = DC.RfLvRange()
    F.lv:SetText(lo and string.format(L("%d-%d级", "Lv%d-%d"), lo, hi) or L("不限等级", "Any lv"))
    sel(F.lv, lo ~= nil)
    sel(F.unasked, f.unasked and true or false)
    sel(F.full, f.full and true or false)
    local nc = DC.RfClsCount()
    F.cls:SetText(nc > 0 and string.format(L("职业·%d", "Class·%d"), nc) or L("职业", "Class"))
    sel(F.cls, nc > 0)
    F.cut:SetText(string.format(L("已筛掉 %d 人 · 清除", "%d hidden · clear"), cut))
    F.cut:SetShown(cut > 0)
    rawset(F.cut, "n", cut)
    local pop = rawget(F, "pop")
    if pop and pop:IsShown() then DC.RenderRfCls() end
end
-- 职业筛选弹层：九个职业图标（跟招人页一样），点一下 不限 → 要 → 不要
local function rfClsPop()
    local F = DC.panel and DC.panel.rec and rawget(DC.panel.rec, "rf")
    if not F then return nil end
    local f = rawget(F, "pop")
    if f then return f end
    f = CreateFrame("Frame", nil, F, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetPoint("TOPRIGHT", F.cls, "BOTTOMRIGHT", 0, -2)
    f:SetSize(#DC.CLS_ORDER * 32 + 14, 62)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        f:SetBackdropColor(0.04, 0.045, 0.06, 0.98); f:SetBackdropBorderColor(1, 0.82, 0, 0.8)
    end
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); t:SetPoint("TOPLEFT", 8, -7)
    t:SetText(L("按职业筛选：点一下 不限 → 要 → 不要", "Class filter: any -> want -> not"))
    f.close = ns.Button(f, "×", 18, 16, function() f:Hide() end); f.close:SetPoint("TOPRIGHT", -4, -4)
    f.clear = ns.Button(f, L("清除", "Clear"), 40, 16, function() DC.ClearRfCls(); DC.Render() end)
    f.clear:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    f.btns = {}
    for i, c in ipairs(DC.CLS_ORDER) do
        local b = clsIconBtn(f, c, 30, function() DC.CycleRfCls(c); DC.Render() end)
        b:SetHeight(26)
        b:SetPoint("TOPLEFT", 7 + (i - 1) * 32, -28)
        tip(b, DC.ClsName(c), L("点一下切换：不限 → 只看这些（要）→ 不看（不要）；只影响列表显示", "Click: any -> only these -> hide; display only"))
        f.btns[c] = b
    end
    rawset(F, "pop", f)
    f:Hide()
    return f
end
function DC.RenderRfCls()
    local f = rfClsPop()
    if not f then return end
    for c, b in pairs(f.btns) do paintCls(b, c, DC.RfCls(c)) end
end
function DC.ToggleRfCls()
    local f = rfClsPop()
    if not f then return end
    if f:IsShown() then f:Hide(); return end
    f:Show()
    DC.RenderRfCls()
end

-- 11-13 用户「只露 5 行就要滚」：列表高度 = 面板底边到表头下面剩下的全部（组队窗口跟着主面板变高时也吃满），上面的控件不动
function DC.FitRepList(R, extra)
    if not (rawget(R, "rsf") and rawget(R, "h")) then return end
    local ph = DC.panel and DC.panel.GetHeight and tonumber(DC.panel:GetHeight()) or nil
    if not ph or ph < R.h then ph = R.h end
    local hh = math.floor(ph - 40 - (R.lowY + (extra or 0)) - DC.REP_TOP - 6)
    hh = math.max(DC.ROW_H * 3, hh)
    R.rsf:SetHeight(hh)
    rawset(R, "repH", hh)
    return hh
end

function DC.Render()
    local P = DC.panel
    if not P then return end
    DC.Relayout(P)   -- _GroupRec（没加载 = 桩，什么都不做）
    sel(P.vSeek, DC.view == "seek"); sel(P.vRec, DC.view == "recruit")
    P.seek:SetShown(DC.view == "seek"); P.rec:SetShown(DC.view == "recruit")
    if DC.view == "seek" then renderSeek(P.seek) else renderRecruit(P.rec) end
end

-- ---------- 复制到聊天群（11-10 用户「有个可以发到聊天群的功能，弹出来直接复制，可以介绍目前队伍情况（可勾选）」
--   「职业，等级，位置情况都行」「弹出可复制框」）：生成一段文字，弹框 Ctrl+C，贴到 QQ / 微信群 ----------
DC.COPY_OPTS = {
    { "cnt", L("人数", "Count") }, { "lv", L("等级范围", "Level range") }, { "need", L("缺什么", "Needs") },
    { "cls", L("队员职业", "Classes") }, { "mlv", L("队员等级", "Levels") }, { "zone", L("队员位置", "Zones") },
    { "tell", L("密我名字", "Whisper me") },
}
function DC.CopyOpts()
    local r = DC.DB().rec
    r.cp = r.cp or {}
    return r.cp
end
function DC.CopyOn(k) return DC.CopyOpts()[k] ~= false end
function DC.SetCopyOn(k, on) if on then DC.CopyOpts()[k] = nil else DC.CopyOpts()[k] = false end end   -- ⛔ 别写 (not on) and false or nil：恒为 nil

local function zoneOfUnit(u)
    if u == "player" then
        local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText())
        return clean(z) ~= "" and clean(z) or nil
    end
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo) then return nil end
    local ok, mid = pcall(C_Map.GetBestMapForUnit, u)
    mid = ok and clean(mid) or nil
    if not mid then return nil end
    local ok2, mi = pcall(C_Map.GetMapInfo, mid)
    return ok2 and type(mi) == "table" and clean(mi.name) or nil
end

-- 自己 + 队友：{ name, cls（本地化职业名）, lv, zone }
function DC.Members()
    local out = {}
    local units = { "player" }
    if IsInRaid and IsInRaid() then   -- 12-14 团本：团队里按 raid1..N 列（raidN 里含自己，不重复放 player）
        units = {}
        for i = 1, DC.PartyCount() do units[i] = "raid" .. i end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, u in ipairs(units) do
        if u == "player" or (UnitExists and UnitExists(u)) then
            local name = fullName(u)
            if name then
                local cls, tok
                if UnitClass then cls, tok = UnitClass(u) end
                out[#out + 1] = { name = name, cls = clean(cls), tok = clean(tok), lv = tonumber(clean(UnitLevel and UnitLevel(u))), zone = zoneOfUnit(u) }
            end
        end
    end
    return out
end

function DC.CopyText()
    local d = DC.RecDungeon()
    local lo, hi = DC.RecRange()
    local r = DC.DB().rec
    local mem = DC.Members()
    local cnt = #mem
    local head = CL("【无限·", "[Forever ") .. DC.ChatDungeon(d) .. CL("】", "] ")
    if DC.CopyOn("cnt") then head = head .. cnt .. "=" .. math.max(0, 5 - cnt) .. " " end
    if DC.CopyOn("lv") then head = head .. (lo == hi and string.format(CL("%d级", "Lv%d"), lo) or string.format(CL("%d-%d级", "Lv%d-%d"), lo, hi)) .. " " end
    if DC.CopyOn("need") then
        local need = {}
        for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do if r.roles[role] then need[#need + 1] = DC.RoleShout(role) end end
        head = head .. (#need > 0 and (CL("缺", "LF ") .. table.concat(need, CL("、", "/"))) or CL("缺人", "LF more"))
    end
    local lines = { (head:gsub("%s+$", "")) }
    if DC.CopyOn("cls") or DC.CopyOn("mlv") or DC.CopyOn("zone") then
        lines[#lines + 1] = CL("队伍：", "Party:")
        for i, m in ipairs(mem) do
            local parts = { i .. ". " .. m.name }
            if DC.CopyOn("cls") and m.cls then parts[#parts + 1] = m.tok and DC.ClsName(m.tok, nil, true) or m.cls end
            if DC.CopyOn("mlv") and m.lv then parts[#parts + 1] = string.format(CL("%d级", "Lv%d"), m.lv) end
            if DC.CopyOn("zone") and m.zone and ns.ChatZone(m.zone) then parts[#parts + 1] = m.zone end   -- 地区名是客户端语言：和对外语言不一样就不写
            lines[#lines + 1] = table.concat(parts, " ")
        end
    end
    if DC.CopyOn("tell") and mem[1] then lines[#lines + 1] = CL("游戏里密我：", "Whisper in game: ") .. mem[1].name end
    -- 贴到 QQ / 微信群，不受 255 字节限制：只加前缀不裁
    return DC.Tagged(table.concat(lines, "\n"), nil)
end

local copyBox
-- 11-15 用户截图「语音功能去哪里了，可以直接喊YY或者KK的」：弹层顶上一排「快捷」——本公会的 YY / KK 一点就带进喊话
--   YY：公会模块 GuildHome.Voice（公会助手同步包 / 内置，公会名 + 阵营对上才有）→ 没加载公会模块时读同步包 GuildInsightSync
--   KK：公会助手「公会科普」里会长填的邀请码（GuildInsightDB.guide[公会名].kk）→ 内置默认
--   都只认自己所在的公会；内置默认只有用户自己的公会 Gearinsight（YY 网站库 gi_guild_recruit id 11，KK 见 GuildInsight Guide.lua G.DEFAULTS）
DC.GUILD_VOICE = { gearinsight = { yy = "91162686", yyFaction = "Alliance", kk = "riG7OG", kkName = "Gearinsight公会频道" } }
local function myGuild()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return nil end
    local ok, g = pcall(GetGuildInfo, "player")
    if not ok or type(g) ~= "string" or g == "" or (issecretvalue and issecretvalue(g)) then return nil end
    return g
end
function DC.GuildVoices()
    local out = {}
    local g = myGuild()
    if not g then return out end
    local def = DC.GUILD_VOICE[g:lower()]
    -- YY
    local yy
    local GH = ns.GuildHome
    if GH and GH.Voice then local ok, v = pcall(GH.Voice); if ok and type(v) == "string" and v ~= "" then yy = v end end
    if not yy then
        local d = rawget(_G, "GuildInsightSync")
        local sg = type(d) == "table" and type(d.guild) == "table" and d.guild or nil
        if sg and tostring(sg.name or ""):lower() == g:lower() and (sg.game or "forever") == "forever" then
            local v = tostring(sg.yy or ""):gsub("%D", "")
            if #v >= 4 then yy = v end
        end
    end
    if not yy and def and def.yy then
        local fac = UnitFactionGroup and UnitFactionGroup("player")
        if type(fac) == "string" and not (issecretvalue and issecretvalue(fac)) and fac == def.yyFaction then yy = def.yy end
    end
    if yy then out[#out + 1] = { tool = "YY", num = yy, chan = "", label = L("公会YY", "Guild YY") } end
    -- KK
    local kk, kkName
    local gdb = rawget(_G, "GuildInsightDB")
    local gc = type(gdb) == "table" and type(gdb.guide) == "table" and gdb.guide[g] or nil
    if type(gc) == "table" and type(gc.kk) == "string" and gc.kk ~= "" then kk, kkName = gc.kk, gc.kkName end
    if not kk and def and def.kk then kk, kkName = def.kk, def.kkName end
    if kk then out[#out + 1] = { tool = "KK", num = kk, chan = type(kkName) == "string" and kkName or "", label = L("公会KK", "Guild KK") } end
    return out
end

-- 11-15 用户截图「优化UI，然后我要发到指定频道，你给个按钮啊」「小队，公会 团队」：
--   弹层改成不透明 + 标题栏 + 右上角 ×；分三段：快捷 / 工具·号码·频道 / 「喊话里」带不带 + 「直接发」小队 / 公会 / 团队（只发语音这一句）
function DC.VoiceLine(tool, num, chan)
    if tool == nil then tool, num, chan = DC.Voice() end
    tool, num, chan = trimS(tool), trimS(num), trimS(chan)
    if tool == "" or num == "" then return nil end
    return CL("语音 ", "Voice ") .. tool .. CL("：", ": ") .. num .. (chan ~= "" and (CL(" 频道", " ch ") .. chan) or "")
end
-- 直接发语音这一句：chan = "PARTY" | "GUILD" | "RAID"；返回 true = 交给游戏发了
function DC.SendVoice(chan, tool, num, cname)
    local line = DC.VoiceLine(tool, num, cname)
    if not line then ns.Print(L("语音：工具和号码都要填", "Voice: fill in both app and number")); return false, "empty" end
    if chan == "GUILD" and not (IsInGuild and IsInGuild()) then ns.Print(L("你不在公会里", "Not in a guild")); return false, "noguild" end
    if chan == "PARTY" and not (IsInGroup and IsInGroup()) then ns.Print(L("你不在小队里", "Not in a group")); return false, "nogroup" end
    if chan == "RAID" and not (IsInRaid and IsInRaid()) then ns.Print(L("你不在团队里", "Not in a raid")); return false, "noraid" end
    if InCombatLockdown and InCombatLockdown() then ns.Print(L("战斗中先不发，脱战再点", "In combat - try after combat")); return false, "combat" end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false, "nosend" end
    local ok = pcall(send, line, chan)
    if ok then ns.Print(string.format(L("已发到%s：%s", "Sent to %s: %s"), ({ PARTY = L("小队", "party"), GUILD = L("公会", "guild"), RAID = L("团队", "raid") })[chan] or chan, line)) end
    return ok
end

-- 语音弹层
local voiceBox
local function vbg(fr, r, g, b, a, er, eg, eb)
    if not fr.SetBackdrop then return end
    fr:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    fr:SetBackdropColor(r, g, b, a); fr:SetBackdropBorderColor(er or 0.3, eg or 0.3, eb or 0.32, 1)
end
function DC.ShowVoice(anchor)
    if not voiceBox then
        local W, H = 330, 226
        local f = CreateFrame("Frame", "GearInsightForeverDCVoice", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(W, H); f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:EnableMouse(true); f:SetClampedToScreen(true)
        f:SetMovable(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        vbg(f, 0.035, 0.04, 0.055, 1, 0.75, 0.6, 0.22)
        -- 标题栏
        local hd = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
        hd:SetPoint("TOPLEFT", 1, -1); hd:SetPoint("TOPRIGHT", -1, -1); hd:SetHeight(26)
        vbg(hd, 0.16, 0.12, 0.04, 1, 0.16, 0.12, 0.04)
        local t = hd:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("LEFT", 10, 0); t:SetText(L("语音", "Voice"))
        local st = hd:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); st:SetPoint("LEFT", t, "RIGHT", 8, 0)
        st:SetText(L("填好后可以带进喊话，也可以单独发一句", "Add to your shout or send it on its own"))
        local x = ns.Button(hd, "×", 22, 20, function() f:Hide() end); x:SetPoint("RIGHT", -3, 0)
        local function label(text, y)
            local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); fs:SetPoint("TOPLEFT", 12, y); fs:SetWidth(52); fs:SetJustifyH("RIGHT"); fs:SetText(text)
            return fs
        end
        -- 快捷
        label(L("快捷", "Quick"), -40)
        -- 工具 / 号码 / 频道
        f.boxes = {}
        for i, row in ipairs({ { L("工具", "App"), L("YY / KK / QQ", "YY / KK / Discord") }, { L("号码", "Number"), L("频道号 / 邀请码", "channel / invite code") }, { L("频道", "Channel"), L("选填", "optional") } }) do
            local y = -68 - (i - 1) * 26
            label(row[1], y - 4)
            local bg = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
            bg:SetPoint("TOPLEFT", 72, y); bg:SetSize(W - 72 - 12, 20)
            vbg(bg, 0, 0, 0, 0.7)
            local e = CreateFrame("EditBox", nil, bg)
            e:SetPoint("TOPLEFT", 5, 0); e:SetPoint("BOTTOMRIGHT", -5, 0)
            e:SetAutoFocus(false); e:SetFontObject(GameFontHighlightSmall); e:SetMaxLetters(24)
            local ph = bg:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); ph:SetPoint("LEFT", 5, 0); ph:SetText(row[2])
            e:SetScript("OnTextChanged", function(self) ph:SetShown((self:GetText() or "") == "") end)
            e:SetScript("OnEscapePressed", function() f:Hide() end)
            e:SetScript("OnTabPressed", function() local nx = f.boxes[i % 3 + 1]; if nx then nx:SetFocus() end end)
            e:SetScript("OnEditFocusGained", function(self) bg:SetBackdropBorderColor(0.75, 0.6, 0.22, 1) end)
            e:SetScript("OnEditFocusLost", function(self) bg:SetBackdropBorderColor(0.3, 0.3, 0.32, 1) end)
            f.boxes[i] = e
        end
        local sep = f:CreateTexture(nil, "ARTWORK"); sep:SetColorTexture(0.75, 0.6, 0.22, 0.35); sep:SetHeight(1)
        sep:SetPoint("TOPLEFT", 10, -146); sep:SetPoint("TOPRIGHT", -10, -146)
        local function save(on)
            DC.SetVoice(f.boxes[1]:GetText(), f.boxes[2]:GetText(), f.boxes[3]:GetText())
            local tool, num = DC.Voice()
            if on and (tool == "" or num == "") then ns.Print(L("语音：工具和号码都要填", "Voice: fill in both app and number")); return false end
            DC.DB().rec.voiceOn = on or nil
            f:Hide(); DC.Render()
            return true
        end
        f.save = save
        for _, e in ipairs(f.boxes) do e:SetScript("OnEnterPressed", function() save(true) end) end
        -- 喊话里
        label(L("喊话里", "Shout"), -162)
        local ok = ns.Button(f, L("带进喊话", "Add to shout"), 110, 22, function() save(true) end); ok:SetPoint("TOPLEFT", 72, -157)
        local off = ns.Button(f, L("不带", "Don't add"), 70, 22, function() save(false) end); off:SetPoint("LEFT", ok, "RIGHT", 6, 0)
        f.okBtn, f.offBtn = ok, off
        -- 直接发（只发语音这一句，不改喊话）
        label(L("直接发", "Send"), -192)
        f.sendBtns = {}
        local px = 72
        for _, c in ipairs({ { "PARTY", L("小队", "Party") }, { "GUILD", L("公会", "Guild") }, { "RAID", L("团队", "Raid") } }) do
            local b = ns.Button(f, c[2], 70, 22, function()
                DC.SetVoice(f.boxes[1]:GetText(), f.boxes[2]:GetText(), f.boxes[3]:GetText())
                DC.SendVoice(c[1], f.boxes[1]:GetText(), f.boxes[2]:GetText(), f.boxes[3]:GetText())
            end)
            b:SetPoint("TOPLEFT", px, -187); px = px + 76
            tip(b, string.format(L("把语音发到%s", "Send the voice line to %s"), c[2]), function() return DC.VoiceLine(f.boxes[1]:GetText(), f.boxes[2]:GetText(), f.boxes[3]:GetText()) or L("（先填工具和号码）", "(fill in app and number first)") end)
            f.sendBtns[c[1]] = b
        end
        -- 快捷一排：本公会 YY / KK（一点就填好并带进喊话）+ 只填工具名的 YY / KK / QQ
        f.quick = {}
        for i = 1, 5 do
            local b = ns.Button(f, "", 50, 20, function(self)
                local q = rawget(self, "_q")
                if not q then return end
                if q.num then
                    f.boxes[1]:SetText(q.tool); f.boxes[2]:SetText(q.num); f.boxes[3]:SetText(q.chan or "")
                    save(true)
                else
                    f.boxes[1]:SetText(q.tool); f.boxes[2]:SetFocus()
                end
            end)
            b:Hide()
            f.quick[i] = b
        end
        f.layoutQuick = function()
            local list = {}
            for _, q in ipairs(DC.GuildVoices()) do list[#list + 1] = q end
            for _, tt in ipairs({ "YY", "KK", "QQ" }) do list[#list + 1] = { tool = tt, label = tt } end
            local qx = 72
            for i, b in ipairs(f.quick) do
                local q = list[i]
                if q then
                    rawset(b, "_q", q)
                    b:SetText(q.label); b:SetWidth(q.num and 66 or 40)
                    b:ClearAllPoints(); b:SetPoint("TOPLEFT", qx, -36); qx = qx + (q.num and 70 or 44)
                    b:SetScript("OnEnter", function(self)
                        GameTooltip:SetOwner(self, "ANCHOR_TOP")
                        if q.num then
                            GameTooltip:AddLine(q.label, 1, 0.82, 0)
                            GameTooltip:AddLine(q.tool .. L("：", ": ") .. q.num .. ((q.chan or "") ~= "" and (L(" 频道", " ch ") .. q.chan) or ""), 1, 1, 1, true)
                            GameTooltip:AddLine(L("点一下就填好并带进喊话", "Click to fill in and add to the shout"), 0.7, 0.7, 0.7, true)
                        else
                            GameTooltip:AddLine(L("工具填「", "App: \"") .. q.tool .. L("」，再填号码", "\", then the number"), 1, 1, 1, true)
                        end
                        GameTooltip:Show()
                    end)
                    b:SetScript("OnLeave", HIDE)
                    b:Show()
                else
                    rawset(b, "_q", nil); b:Hide()
                end
            end
        end
        voiceBox = f
    end
    local f = voiceBox
    local tool, num, chan = DC.Voice()
    f.boxes[1]:SetText(tool); f.boxes[2]:SetText(num); f.boxes[3]:SetText(chan)
    if f.layoutQuick then pcall(f.layoutQuick) end
    f:ClearAllPoints()
    if anchor then f:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4) else f:SetPoint("CENTER") end
    f:Show()
    f.boxes[tool == "" and 1 or 2]:SetFocus()
    return f
end
DC._VoiceBox = function() return voiceBox end   -- 测试用

function DC.ShowCopy()
    if not copyBox then
        local f = CreateFrame("Frame", "GearInsightForeverDCCopy", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        f:SetSize(440, 330); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG")
        f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            f:SetBackdropColor(0.04, 0.045, 0.06, 0.97); f:SetBackdropBorderColor(0.6, 0.5, 0.2, 1)
        end
        local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", 12, -10)
        t:SetText(L("复制到聊天群", "Copy for group chat"))
        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("TOPRIGHT", -12, -12)
        hint:SetText(L("Ctrl+C 复制，粘到 QQ / 微信群", "Ctrl+C to copy"))
        f.opts = {}
        local x, y = 12, -34
        for _, o in ipairs(DC.COPY_OPTS) do
            local key = o[1]
            local b = seg(f, o[2], 96, function() DC.SetCopyOn(key, not DC.CopyOn(key)); DC.RefreshCopy() end)
            if x + 100 > 430 then x, y = 12, y - 26 end
            b:SetPoint("TOPLEFT", x, y); x = x + 102
            f.opts[key] = b
        end
        local bg = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
        bg:SetPoint("TOPLEFT", 12, -92); bg:SetPoint("BOTTOMRIGHT", -12, 44)
        if bg.SetBackdrop then
            bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            bg:SetBackdropColor(0, 0, 0, 0.6); bg:SetBackdropBorderColor(0.3, 0.3, 0.32, 1)
        end
        local e = CreateFrame("EditBox", nil, bg)
        e:SetPoint("TOPLEFT", 6, -6); e:SetPoint("BOTTOMRIGHT", -6, 6)
        if e.SetMultiLine then e:SetMultiLine(true) end
        e:SetAutoFocus(false); e:SetFontObject(ChatFontNormal or GameFontHighlight)
        e:SetScript("OnEscapePressed", function() f:Hide() end)
        -- 只给复制：改了就还原
        e:SetScript("OnTextChanged", function(self, user) if user then self:SetText(rawget(f, "text") or ""); self:HighlightText() end end)
        e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        f.edit = e
        local close = ns.Button(f, L("关闭", "Close"), 90, 24, function() f:Hide() end)
        close:SetPoint("BOTTOMRIGHT", -12, 12)
        local again = ns.Button(f, L("刷新队伍", "Refresh"), 90, 24, function() DC.RefreshCopy() end)
        again:SetPoint("RIGHT", close, "LEFT", -8, 0)
        if UISpecialFrames then table.insert(UISpecialFrames, "GearInsightForeverDCCopy") end
        copyBox = f
        DC.copyBox = f
    end
    copyBox:Show()
    DC.RefreshCopy()
end
function DC.RefreshCopy()
    local f = copyBox
    if not f then return end
    for k, b in pairs(f.opts) do sel(b, DC.CopyOn(k)) end
    local text = DC.CopyText()
    rawset(f, "text", text)
    f.edit:SetText(text)
    f.edit:SetFocus(); f.edit:HighlightText()
end

function ns.BuildDungeonPanel(host, w, h)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints(host)
    DC.panel = P
    DC.LoadRec()   -- 11-28 _GroupRec 先加载（选副本弹层 / G团那一排 / 重排都在那边）
    rawset(P, "bw", w); rawset(P, "bh", h)   -- 量不到实际宽高时按建的时候的算（DC.Relayout）
    P.vSeek = seg(P, L("求组", "Find group"), 96, function() DC.view = "seek"; DC.Render() end)
    P.vSeek:SetPoint("TOPLEFT", 10, -6)
    P.vRec = seg(P, L("组队", "Recruit"), 96, function() DC.view = "recruit"; if ns.LfgSolo and ns.LfgSolo.Kick then ns.LfgSolo.Kick() end; DC.Render() end)
    P.vRec:SetPoint("LEFT", P.vSeek, "RIGHT", 6, 0)
    local innerW = w - 20

    -- 求组
    local S = CreateFrame("Frame", nil, P); S:SetPoint("TOPLEFT", 10, -34); S:SetSize(innerW, h - 40)
    P.seek = S
    local lab = S:CreateFontString(nil, "OVERLAY", "GameFontNormal"); lab:SetPoint("TOPLEFT", 0, -4); lab:SetText(L("我的职责：", "My role: "))
    S.roleBtns = {}
    local x = 74
    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        local b = seg(S, DC.RoleName(role), role == "DAMAGER" and 84 or 64, function() DC.SetRole(role); DC.Render() end)
        b:SetPoint("TOPLEFT", x, 0); x = x + (role == "DAMAGER" and 88 or 68)
        tip(b, DC.RoleName(role), DC.CanRole(role) and L("申请时私聊里写这个职责和你的专精（设置 → 组队「密语里带上我的职责和专精」可关）", "Your role and spec go into the apply whisper (toggle in Settings > Group)") or L("你的职业只能打伤害输出", "Your class can only deal damage"), "ANCHOR_RIGHT")
        S.roleBtns[role] = b
    end
    S.fit = seg(S, L("适合我等级", "My level"), 92, function() local d = DC.DB(); d.fitLv = (d.fitLv == false); DC.Render() end)
    S.fit:SetPoint("TOPRIGHT", 0, 0)
    -- 11-13 第二行「副本：」[全部副本 ▼] 下拉（多选，记存档 dgFilter）……[全部副本] 一键清空（没筛选时亮金）
    rawset(S, "w", innerW)
    local dl = S:CreateFontString(nil, "OVERLAY", "GameFontNormal"); dl:SetPoint("TOPLEFT", 0, -30); dl:SetText(L("副本：", "Dungeon: "))
    S.dgBtn = seg(S, "", innerW - 74 - 98, function() DC.ToggleDgMenu() end)
    S.dgBtn:SetPoint("TOPLEFT", 74, -26)
    tip(S.dgBtn, L("按副本筛选", "Filter by dungeon"), L("点开选副本（可多选）：列出频道里有人组的副本（带条数）和适合你等级的副本；只看选上的副本，副本里的各个区都算", "Pick dungeons (multi-select); wings count as their dungeon"), "ANCHOR_RIGHT")
    S.dgAll = seg(S, L("全部副本", "All"), 92, function() DC.ClearDg(); DC.Render() end)
    S.dgAll:SetPoint("TOPRIGHT", 0, -26)
    -- 11-28 用户「如何能刷新」：「全部副本」左边「刷新」（集合石那边要点击里搜，顺带叫一下）+ 第一排「G团」筛选
    S.refresh = seg(S, L("刷新", "Refresh"), 56, function(self)
        if ns.LfgScan and ns.LfgScan.Search then pcall(ns.LfgScan.Search, true) end
        DC.Render()
        self:SetText(L("已刷新", "Done"))
        if C_Timer and C_Timer.After then C_Timer.After(1.5, function() self:SetText(L("刷新", "Refresh")) end) end
    end)
    S.refresh:SetPoint("RIGHT", S.dgAll, "LEFT", -4, 0)
    tip(S.refresh, L("刷新", "Refresh"), L("列表本来每 5 秒自动更新。只收你已加入的频道里 10 分钟内的组队喊话（登录前的喊话收不到）；想看更多就加入「寻求组队」/ 世界频道（如大脚世界频道）",
        "The list refreshes every 5 s by itself. Only group posts from channels you're in, from the last 10 min (nothing from before you logged in); join LookingForGroup / a world channel to see more"))
    S.gkBtn = seg(S, L("G团", "GDKP"), 64, function() DC.CycleGkF(); DC.Render() end)
    S.gkBtn:SetPoint("RIGHT", S.fit, "LEFT", -4, 0)
    tip(S.gkBtn, L("G团筛选", "GDKP filter"), L("点一下切换：全部 → 只看G团（金币拍卖团）→ 不看G团", "Click: all -> GDKP only -> no GDKP"))
    S.joinBtn = seg(S, L("加入寻求组队", "Join LFG"), 100, function() DC.JoinLfg(); DC.Render() end)
    S.joinBtn:SetHeight(18); S.joinBtn:SetPoint("BOTTOMRIGHT", 0, 4)
    tip(S.joinBtn, L("加入寻求组队", "Join LookingForGroup"), L("你还没加入「寻求组队」或世界频道：点一下加入「寻求组队」，之后那里的组队喊话也会列进来", "You're not in LookingForGroup or a world channel: click to join, its posts will show up here"))
    if S.HookScript then S:HookScript("OnHide", function() local f = rawget(S, "dgPop"); if f then f:Hide() end end) end
    S.listW = innerW - 24
    local sf, child = ns.Scroll(S, 0, -56, innerW - 24, h - 40 - 56 - 26)
    S.sf, S.list = sf, child
    S.empty = S:CreateFontString(nil, "OVERLAY", "GameFontDisable"); S.empty:SetPoint("TOPLEFT", 4, -66); S.empty:SetWidth(innerW - 30)
    S.empty:SetJustifyH("LEFT")
    rawset(S, "emptyDef", L("还没识别到组队消息：插件会读你加入的所有频道（综合 / 交易 / 寻求组队 / 大脚世界频道……），有人喊「死矿缺T」这类就会列在这里",
        "No group posts yet: the addon reads every channel you're in and lists posts like 'Deadmines LF tank' here"))
    S.empty:SetText(rawget(S, "emptyDef"))
    S.status = S:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); S.status:SetPoint("BOTTOMLEFT", 0, 4); S.status:SetWidth(innerW)
    S.status:SetJustifyH("LEFT")

    -- 招人
    local R = CreateFrame("Frame", nil, P); R:SetPoint("TOPLEFT", 10, -34); R:SetSize(innerW, h - 40)
    P.rec, R.w, R.listW = R, innerW, innerW - 24
    -- 11-28 用户「副本改成根据菜单选择，不是一个个点」：左右箭头换成「副本：」下拉（单选，弹层同求组页）；换了副本清空下面「来密我的人」
    rawset(R, "w", innerW)
    local rdl = R:CreateFontString(nil, "OVERLAY", "GameFontNormal"); rdl:SetPoint("TOPLEFT", 0, -4); rdl:SetText(L("副本：", "Dungeon: "))
    R.dgBtn = seg(R, "", 230, function() DC.ToggleRecMenu() end)
    R.dgBtn:SetPoint("TOPLEFT", 50, 0)
    R.dname = R.dgBtn
    tip(R.dgBtn, L("选副本", "Pick dungeon"), L("点开选副本（适合你等级的绿字）；换了副本会清空下面「来密我的人」（那些回复是冲着上一个副本的），选同一个不清。会发的话按副本各存一句", "Pick a dungeon (green = fits your level). Switching clears the whisper list; picking the same one doesn't"))
    if R.HookScript then R:HookScript("OnHide", function() local f = rawget(R, "recPop"); if f then f:Hide() end end) end
    R.lvBtn = seg(R, L("喊等级", "Say level"), 80, function() local rr = DC.DB().rec; rr.noLv = not rr.noLv or nil; DC.Render() end)
    R.lvBtn:SetPoint("TOPRIGHT", 0, 0)
    R.ssBtn = seg(R, L("有SS可拉", "Warlock summon"), 80, function() local rr = DC.DB().rec; rr.ss = not rr.ss or nil; DC.Render() end)
    R.ssBtn:SetPoint("RIGHT", R.lvBtn, "LEFT", -4, 0)
    -- 11-15 语音：点开填 工具 / 号码 / 频道（选填）；亮 = 喊话里带着
    R.voiceBtn = seg(R, L("语音", "Voice"), 56, function() DC.ShowVoice(R.voiceBtn) end)
    R.voiceBtn:SetPoint("RIGHT", R.ssBtn, "LEFT", -4, 0)
    R.voiceBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("语音", "Voice"), 1, 0.82, 0)
        local vt = DC.VoiceText()
        GameTooltip:AddLine(vt ~= "" and (L("喊话里会带：", "Shouts include: ") .. vt) or L("点开填语音工具和号码（YY / KK / QQ…），喊话末尾带上；本公会登记的 YY / KK 点「快捷」一下就带上", "Fill in your voice app and number; your guild's YY / KK are one click under Quick"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    R.voiceBtn:SetScript("OnLeave", HIDE)
    -- 11-28 最低 / 最高两条拖动条并成一排（省一行给列表；宽度 DC.Relayout 按窗口分）
    R.loTxt = R:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); R.loTxt:SetPoint("TOPLEFT", 0, -32)
    R.sLo = slider(R, 160); R.sLo:SetPoint("TOPLEFT", 66, -30)
    R.hiTxt = R:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); R.hiTxt:SetPoint("TOPLEFT", 242, -32)
    R.sHi = slider(R, 160); R.sHi:SetPoint("TOPLEFT", 308, -30)
    R.sLo:SetScript("OnValueChanged", function(_, v) if rawget(R, "busy") then return end local _, hi = DC.RecRange(); DC.SetRange(v, math.max(hi, v)); DC.Render() end)
    R.sHi:SetScript("OnValueChanged", function(_, v) if rawget(R, "busy") then return end local lo = DC.RecRange(); DC.SetRange(math.min(lo, v), v); DC.Render() end)
    local nl = R:CreateFontString(nil, "OVERLAY", "GameFontNormal"); nl:SetPoint("TOPLEFT", 0, -58); nl:SetText(L("需要：", "Need: "))
    R.needBtns = {}
    x = 50
    -- 11-28 用户「可以先选目前要什么职业，数量」：左键往后 / 右键往前：不要 → 要 → 要1个 → 2 → 3（按副本记）
    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        local b = seg(R, DC.RoleName(role), role == "DAMAGER" and 92 or 70, nil)
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetScript("OnClick", function(_, btn) local k = (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1; DC.StepRole(role, btn == "RightButton" and -k or k); DC.Render() end)   -- 12-14 团本数量大：Shift 一次跳 5
        b:SetPoint("TOPLEFT", x, -54); x = x + (role == "DAMAGER" and 96 or 74)
        tip(b, DC.RoleName(role), L("左键往后、右键往前：不要 → 要（不限数）→ 要 1 个 → 2 → 3（团本一直数到团本人数，按住 Shift 一次跳 5）。按副本记住；有数量时喊话写「缺治疗1」，自动回复按缺口判已满", "Left / right click: off -> any -> 1 -> 2 -> 3 (raids up to the raid size; Shift = 5 at a time; per dungeon); counts drive the shout and auto-replies"))
        R.needBtns[role] = b
    end
    R.abbrBtn = seg(R, L("简称", "Short"), 60, function() local rr = DC.DB().rec; rr.abbr = not rr.abbr or nil; DC.Render() end)
    R.abbrBtn:SetPoint("TOPRIGHT", 0, -54)
    tip(R.abbrBtn, L("简称", "Short names"), L("勾上后喊话里职责写 T / N / DPS，职业写 ZS、FS、MS 这类缩写", "Shout roles as T / N / DPS and classes as short codes"))
    R.avgBtn = seg(R, L("报均级", "Avg lvl"), 64, function() local rr = DC.DB().rec; rr.avg = not rr.avg or nil; DC.Render() end)
    R.avgBtn:SetPoint("RIGHT", R.abbrBtn, "LEFT", -4, 0)
    tip(R.avgBtn, L("报当前平均等级", "Report average level"), L("勾上后喊话里带一句「当前平均××级」（你和队友的平均等级）。默认不带。", "Adds your party's current average level to the shout. Off by default."))
    -- 11-27 要求上语音：点一下 不要求 → KK → YY（「需要」这排 输出 和 报均级 之间，宽 80 不压两边）
    R.nvBtn = seg(R, L("要求语音", "Need voice"), 80, function() DC.CycleNeedVoice(); DC.Render() end)
    R.nvBtn:SetPoint("RIGHT", R.avgBtn, "LEFT", -4, 0)
    R.nvBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("要求上语音", "Voice required"), 1, 0.82, 0)
        GameTooltip:AddLine(L("点一下切换：不要求 → 要求KK → 要求YY；开了喊话里带一句「要求上KK语音」", "Click: off -> KK -> YY; adds \"KK voice required\" to the shout"), 1, 1, 1, true)
        local vf = DC.NeedVoice() and DC.VoiceFull() or ""
        GameTooltip:AddLine(vf ~= "" and (L("喊话里会带：", "Shouts include: ") .. vf) or L("现在：不要求", "Now: off"), 0.6, 1, 0.6, true)
        GameTooltip:AddLine(L("「语音」里填了同一个工具的号码会合成一句「要求上语音 KK：号码」", "With a matching number under Voice it becomes one line"), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    R.nvBtn:SetScript("OnLeave", HIDE)
    local kl = R:CreateFontString(nil, "OVERLAY", "GameFontNormal"); kl:SetPoint("TOPLEFT", 0, -86); kl:SetText(L("职业：", "Class: "))
    R.clsBtns = {}
    x = 50
    -- 11-28 职业图标改「要几个」：左键 +1、右键 -1（0 = 不设），角上数字；设了数量 = 只要这些职业，按缺口回复（按副本记）
    for _, c in ipairs(DC.CLS_ORDER) do
        local b = clsIconBtn(R, c, 36, nil)
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetScript("OnClick", function(_, btn) DC.AddClsNeed(c, btn == "RightButton" and -1 or 1); DC.Render() end)
        local n = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal"); n:SetPoint("BOTTOMRIGHT", -2, 2); rawset(b, "_n", n)
        b:SetPoint("TOPLEFT", x, -82); x = x + 38
        tip(b, DC.ClsName(c), L("左键 +1、右键 -1：还缺几个这个职业（角上数字 = 还缺几个，队里已经有的不算；绿勾 = 要的已经齐了，再右键 = 不设；不设时再右键 = 不要，叠红 ×）。设了数量就只要这些职业，喊话写「缺法师1」；自动回复按缺口判已满，不要的职业回「这次不要」", "Left +1 / right -1: how many more of this class you need (corner = still missing; green check = filled, right-click again to clear; right-click once more = not wanted, red X). Counts drive the shout and auto-replies"))
        R.clsBtns[c] = b
    end
    if DC.BuildRecExtras then DC.BuildRecExtras(R, innerW) end   -- 11-28 G团开关 + 开门 / 地板 / 起拍 / 流拍一排（_GroupRec）
    local cl = R:CreateFontString(nil, "OVERLAY", "GameFontNormal"); cl:SetPoint("TOPLEFT", 0, -118); cl:SetText(L("发到：", "Send to: "))
    R.cl = cl
    R.chanBox = CreateFrame("Frame", nil, R); R.chanBox:SetPoint("TOPLEFT", 50, -114); R.chanBox:SetSize(innerW - 50, 52)
    R.noChan = R:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); R.noChan:SetPoint("TOPLEFT", 50, -118)
    R.noChan:SetText(L("还没加入任何频道", "Not in any channel"))
    -- 11-10 用户截图：频道多（加了「公会」）换到第三行压住「会发」→ 下半截装进 R.lower，按频道行数往下挪
    local LOW = 172   -- 11-12 多了「职业」一排 +28；11-28 选副本改下拉 + 两条拖动条并一排 -24
    R.lower = CreateFrame("Frame", nil, R); R.lower:SetPoint("TOPLEFT", 0, -LOW); R.lower:SetSize(innerW, h - 40 - LOW)
    R.lowY = LOW
    local LR = R.lower
    local pl = LR:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); pl:SetPoint("TOPLEFT", 0, -3); pl:SetText(L("会发：", "Will send: "))
    local ebg = CreateFrame("Frame", nil, LR, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ebg:SetPoint("TOPLEFT", 40, 2); ebg:SetSize(innerW - 40 - 58, 20)
    R.ebg = ebg
    if ebg.SetBackdrop then
        ebg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        ebg:SetBackdropColor(0, 0, 0, 0.5); ebg:SetBackdropBorderColor(0.3, 0.3, 0.32, 1)
    end
    local e = CreateFrame("EditBox", nil, ebg)
    e:SetPoint("TOPLEFT", 4, 0); e:SetPoint("BOTTOMRIGHT", -4, 0)
    e:SetAutoFocus(false); e:SetFontObject(GameFontHighlightSmall); e:SetMaxLetters(255)
    local function save(self)
        DC.SaveCustom(self:GetText())
        self:ClearFocus(); DC.Render()
    end
    e:SetScript("OnEnterPressed", save)
    e:SetScript("OnEditFocusLost", function(self) DC.SaveCustom(self:GetText()); DC.Render() end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); DC.Render() end)
    e:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        -- 11-13 用户「信息被缩略掉了」：框里一行放不下 → 悬停先给完整一句
        GameTooltip:AddLine(L("会发：", "Will send: "), 1, 0.82, 0)
        GameTooltip:AddLine(DC.SendText(), 1, 1, 1, true)
        GameTooltip:AddLine(L("点进去改，回车保存（每个副本各存一句）", "Click to edit, Enter to save (one per dungeon)"), 1, 0.82, 0)
        GameTooltip:AddLine(L("队伍人数「4=1」会跟着队伍自动变", "The party count (4=1) keeps updating"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    e:SetScript("OnLeave", HIDE)
    R.edit = e
    R.def = ns.Button(LR, L("默认", "Reset"), 52, 20, function()
        local d = DC.RecDungeon(); local rr = DC.DB().rec
        if d and rr.custom then rr.custom[d.n] = nil end
        e:ClearFocus(); DC.Render()
    end)
    R.def:SetPoint("TOPRIGHT", 0, 2)
    R.send = ns.Button(LR, "", 200, 26, function()
        local n, why = DC.Shout()
        if n > 0 then ns.Print(string.format(L("已发到 %d 个频道：%s", "Sent to %d channel(s): %s"), n, DC.SendText())) end
        local lfg = ns.LfgListAuto and ns.LfgListAuto.OnSend(n)   -- 11-13 同一次点击里顺带挂集合石（LfgListAuto.lua，HOLD）
        if n == 0 and why == "nochan" and not lfg then ns.Print(L("没有勾选的频道", "No channel ticked")) end
        DC.Render()
    end)
    R.send:SetPoint("TOPLEFT", 0, -22)
    R.copy = ns.Button(LR, L("复制到聊天群", "Copy for chat"), 130, 26, function() DC.ShowCopy() end)
    R.copy:SetPoint("LEFT", R.send, "RIGHT", 8, 0)
    local rl = LR:CreateFontString(nil, "OVERLAY", "GameFontNormal"); rl:SetPoint("TOPLEFT", 0, -58); rl:SetText(L("来密我的人", "Whispers to me"))
    R.askBtn = seg(LR, L("自动反问", "Auto-ask"), 80, function() local rr = DC.DB().rec; rr.autoAsk2 = (not rr.autoAsk2) or nil; rr.autoAsk = nil; DC.Render() end)
    R.askBtn:SetPoint("TOPRIGHT", 0, -54)
    tip(R.askBtn, L("自动反问", "Auto-ask"), L("密你的人没报等级（60 级本问装等）或职责，插件过 2 秒自动密他问一句，每人只问一次；他补的会合进同一行。默认关", "Whisper back once asking for level (iLvl in level-60 dungeons) / role if missing. Off by default"))
    -- 11-12 前缀开关（默认开）：管招人喊话 / 申请私聊 / 自动反问 / 复制到聊天群
    R.tagBtn = seg(LR, L("带标识", "Tag"), 64, function() local rr = DC.DB().rec; rr.noTag = (not rr.noTag) or nil; DC.Render(); if DC.copyBox and DC.copyBox:IsShown() then DC.RefreshCopy() end end)
    R.tagBtn:SetPoint("RIGHT", R.askBtn, "LEFT", -4, 0)
    R.tagBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("带标识 ", "Tag ") .. DC.TAG, 1, 0.82, 0)
        GameTooltip:AddLine(L("插件发出去的话开头加「", "Prefix everything the addon sends with \"") .. DC.TAG
            .. L("」：组队喊话、申请私聊、自动反问、复制到聊天群", "\": recruit shouts, apply whispers, auto-ask, chat copy"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    R.tagBtn:SetScript("OnLeave", HIDE)
    -- 11-12 满员自动通知（两个都默认关）
    local function fullBtn(key, zh, en, w, tipZh, tipEn, anchor)
        local b = seg(LR, L(zh, en), w, function()
            local rr = DC.DB().rec; rr[key] = (not rr[key]) or nil
            if ns.GroupSync then pcall(ns.GroupSync) end   -- 11-13 第 5 期：满员通知 / 法师吃喝总开关一改，重算该加载的、该注册的
            DC.Render()
        end)
        b:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
        tip(b, L(zh, en), L(tipZh, tipEn))
        return b
    end
    R.fullTellBtn = fullBtn("fullTell", "满员私聊", "Full: tell", 72,
        "队伍满 5 人的那一下，自动分别私聊另外四个人「人员已满，立刻发车」（你是队长才发，每次满员只发一次；默认关，不带插件名）",
        "When the party hits 5, whisper each member once (leader only)", R.tagBtn)
    R.fullSayBtn = fullBtn("fullSay", "满员喊话", "Full: party", 72,
        "队伍满 5 人的那一下，自动在队伍频道说「人员已满，立刻发车」（你是队长才发，每次满员只发一次；默认关，不带插件名）",
        "When the party hits 5, say it once in party chat (leader only)", R.fullTellBtn)
    -- 11-12 副本里跟法师交易自动要吃喝（默认关）
    -- 11-14 用户「需要隐藏这个的开关，默认开启」：插件自动发出去的私聊，自己聊天框里那行「发送给…」不显示（DungeonChatCore.lua DC.OwnFilter）
    R.ownBtn = seg(LR, L("隐藏自发", "Hide sent"), 72, function() local rr = DC.DB().rec; rr.showOwn = (not rr.showOwn) or nil; DC.Render() end)
    R.ownBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("隐藏自发", "Hide sent"), 1, 0.82, 0)
        GameTooltip:AddLine(L("插件替你自动发的私聊（要水、申请、自动反问、道谢、满员私聊，开头带 ", "Hide your own chat echo of whispers the addon sends for you (they start with ") .. DC.TAG
            .. L("），自己聊天框里那行「发送给…」不显示，对方照常收到。默认开；关了「带标识」时分不出来，照常显示", "); the other player still gets them. On by default"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    R.ownBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    R.mageBtn = fullBtn("mageAsk", "法师吃喝", "Mage food", 72,
        "在副本里跟法师一打开交易窗，自动密他「求水和面包，谢谢」（没蓝的职业只要面包；同一个法师 3 分钟内只密一次）",
        "Inside a dungeon, opening a trade with a mage whispers them asking for water / food (once per 3 min per mage)", R.fullSayBtn)
    -- 11-12 自动要水 / 自动发水（MageWater.lua，HOLD）：右键 = 细项设置，鼠标提示换成完整说明；不在就跟 1.0.0 一样
    R.ownBtn:SetPoint("RIGHT", R.mageBtn, "LEFT", -4, 0)
    if R.mageBtn.RegisterForClicks then R.mageBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    local mageClick, mageTip = R.mageBtn:GetScript("OnClick"), R.mageBtn:GetScript("OnEnter")
    R.mageBtn:SetScript("OnClick", function(self, btn, ...)
        if btn == "RightButton" and ns.MageWater and ns.MageWater.OpenSettings then ns.MageWater.OpenSettings(self); return end
        if mageClick then mageClick(self, btn, ...) end
        if ns.MageWater and ns.MageWater.RefreshSettings then pcall(ns.MageWater.RefreshSettings) end
    end)
    -- 11-27 完整说明从 MageWater.lua 的 MW.Tip 搬来（_GroupMage 内存要给战场要水），文字同原来 + 战场
    R.mageBtn:SetScript("OnEnter", function(self)
        local MW = ns.MageWater
        if not MW then if mageTip then mageTip(self) end; return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("法师吃喝", "Mage food & water") .. (MW.On() and L("（开）", " (on)") or L("（关）", " (off)")), 1, 0.82, 0)
        GameTooltip:AddLine(L("左键：开 / 关　右键：细项设置（/gi 吃喝 也行）", "Left-click: on / off   Right-click: options (/gi water)"), 0.6, 0.9, 1, true)
        local mage = MW.IsMage()
        GameTooltip:AddLine(L("不是法师 → 帮你要", "Not a mage - asks for you") .. ((not mage) and L("（当前角色）", " (this character)") or ""), 1, 0.82, 0)
        GameTooltip:AddLine(L("副本 / 战场里跟法师开交易，或进副本 / 战场 / 队伍满 5 人时队里有法师，背包吃喝不到一组就私聊他要，按你的等级报能吃的水和面包；战士 / 盗贼只要面包；每个法师 10 分钟最多一次", "Whispers the mage for the right tier when you trade them, enter a dungeon / battleground or the party fills - only if you're short, max once per 10 min per mage"), 1, 1, 1, true)
        GameTooltip:AddLine(L("野外 / 战场遇到法师（不受这个开关管，默认开）", "Out in the world / battlegrounds (separate from this switch, on by default)"), 1, 0.82, 0)
        GameTooltip:AddLine(L("不在副本时（战场里也算）碰到同阵营法师、你的水（战士 / 盗贼看面包）不到一组，弹个小框问要不要密他；点「要水 / 要面包 / 都要」才发（不报数量）。战场里敲 /gi 要水 = 在战场频道喊一句。关：右键细项里取消「野外 / 主城碰到法师、背包水不够时弹框…」", "When a mage is nearby and you're short, a small prompt asks if you want to whisper them - nothing is sent unless you click. In a battleground /gi askwater asks in battleground chat. Turn off in the options (right-click)"), 1, 1, 1, true)
        GameTooltip:AddLine(L("是法师 → 帮你发", "Mage - hands it out") .. (mage and L("（当前角色）", " (this character)") or ""), 1, 0.82, 0)
        GameTooltip:AddLine(L("队友要水自动回一句并弹提醒条（带造水 / 造食按钮）；开交易时交易窗下面出「一键放入」，点一下放好水和面包，你再点「交易」确认", "Auto-replies and pops a request bar with Conjure buttons; a one-click button under the trade window puts the right stacks in - then you click Trade"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    -- 11-15 筛选条（「来密我的人」下面一行）：[全部][坦][奶][输] 职责多选 · [15-25级 / 不限等级] · [没问过] · [报全] · [职业 ▸弹层] ……… 最右「已筛掉 N 人 · 清除」
    --   只影响显示，不删数据；全记存档（DC.RepFilter）
    local RW = innerW - 24
    local F = CreateFrame("Frame", nil, LR); F:SetPoint("TOPLEFT", 0, -80); F:SetSize(RW, 18)
    rawset(R, "rf", F)
    local function rfBtn(text, w, x, fn, tipT, tipB)
        local b = seg(F, text, w, fn)
        b:SetHeight(18); smallFont(b)
        local fs = rawget(b, "_segFs")
        if fs and fs.SetFontObject then pcall(fs.SetFontObject, fs, "GameFontNormalSmall") end
        b:SetPoint("TOPLEFT", x, 0)
        tip(b, tipT, tipB)
        return b
    end
    local roleTip = L("只看能打这些职责的人（可多选，职业推出来的「输」也算）；只影响列表显示", "Only show these roles (multi-select); display only")
    F.all = rfBtn(L("全部", "All"), 34, 0, function() DC.ClearRfRoles(); DC.Render() end, L("全部职责", "All roles"), roleTip)
    F.roles = {}
    local rx = 38
    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        local one = ({ TANK = L("坦", "T"), HEALER = L("奶", "H"), DAMAGER = L("输", "D") })[role]
        F.roles[role] = rfBtn(one, 26, rx, function() DC.SetRfRole(role, not DC.RfRoleOn(role)); DC.Render() end, DC.RoleName(role), roleTip)
        rx = rx + 28
    end
    F.lv = rfBtn("", 70, rx + 4, function() DC.ToggleRfLv(); DC.Render() end, L("等级筛选", "Level filter"),
        L("默认跟组队页设置的最低 / 最高级走（没报等级的照常显示）；点一下切到「不限等级」，再点切回来", "Follows the recruit min / max level (unknown levels still shown); click for any level"))
    F.unasked = rfBtn(L("没问过", "Not asked"), 50, rx + 78, function() DC.ToggleRf("unasked"); DC.Render() end, L("只看没问过的", "Not asked yet"),
        L("插件自动反问过的人（等级那格橙色「问了」）先不显示", "Hide people the addon already auto-asked"))
    F.full = rfBtn(L("报全", "Complete"), 40, rx + 132, function() DC.ToggleRf("full"); DC.Render() end, L("只看报全了的", "Complete only"),
        L("等级和职责都有的才显示（职业推出来的灰色「输」算有职责）", "Only people with both level and role known"))
    F.cls = rfBtn(L("职业", "Class"), 50, rx + 176, function() DC.ToggleRfCls() end, L("按职业筛选", "Class filter"),
        L("点开选职业（跟组队页一样的职业图标）：要 = 只看这些，不要 = 不看", "Pick classes: want = only these, not = hide"))
    -- 「已筛掉 N 人 · 清除」：点一下清掉全部筛选（等级切到不限）
    F.cut = CreateFrame("Button", nil, F)
    F.cut:SetSize(110, 18); F.cut:SetPoint("RIGHT", F, "RIGHT", 0, 0)
    F.cut.fs = F.cut:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); F.cut.fs:SetPoint("RIGHT", -2, 0); F.cut.fs:SetJustifyH("RIGHT")
    if F.cut.SetFontString then F.cut:SetFontString(F.cut.fs) end
    F.cut.SetText = function(self, t) self.fs:SetText("|cffffaa33" .. t .. "|r") end
    local chl = F.cut:CreateTexture(nil, "HIGHLIGHT"); chl:SetAllPoints(); chl:SetColorTexture(1, 0.82, 0, 0.12)
    F.cut:SetScript("OnClick", function() DC.ClearRf(); DC.Render() end)
    tip(F.cut, L("清除筛选", "Clear filters"), L("被筛掉的人只是先不显示，没删；点一下全部显示（等级切到「不限等级」）", "Hidden people are not deleted; click to show everyone"))
    F.cut:Hide()
    if LR.HookScript then LR:HookScript("OnHide", function() local pp = rawget(F, "pop"); if pp then pp:Hide() end end) end
    -- 表头（11-15 名字 / 等级 / 职责 / 时间 点一下排序，再点反过来，▲▼ 标当前那列；时间列对齐行里的「刚刚」，按钮列不动）
    local hd = CreateFrame("Frame", nil, LR); hd:SetPoint("TOPLEFT", 0, -100); hd:SetSize(RW, 16)
    R.sortBtns = {}
    local function sortHead(key, w, x, right)
        local b = CreateFrame("Button", nil, hd)
        b:SetSize(w, 16)
        b.fs = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        if right then
            b:SetPoint("RIGHT", hd, "RIGHT", x, 0); b.fs:SetPoint("RIGHT", 0, 0); b.fs:SetJustifyH("RIGHT")
        else
            b:SetPoint("LEFT", x, 0); b.fs:SetPoint("LEFT", 0, 0); b.fs:SetJustifyH("LEFT")
        end
        if b.fs.SetWordWrap then b.fs:SetWordWrap(false) end
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.10)
        b:SetScript("OnClick", function() DC.ClickSort(key); DC.Render() end)
        b:SetScript("OnEnter", function(self)
            local t = DC.RSORT_HEAD[key]
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(string.format(L("按%s排序", "Sort by %s"), L(t[1], t[2])), 1, 0.82, 0)
            GameTooltip:AddLine(({
                name = L("点一下按名字排，再点一下反过来", "Click to sort, click again to reverse"),
                lv = L("点一下从低到高，再点一下从高到低；没报等级的总在最后", "Low to high, click again to reverse; unknown always last"),
                il = L("点一下从低到高，再点一下从高到低；没报装等的总在最后", "Low to high, click again to reverse; unknown always last"),
                role = L("点一下 坦 → 奶 → 输，再点一下反过来；职责未知的总在最后", "Tank > healer > dps, click again to reverse; unknown last"),
                time = L("点一下最新在上，再点一下最早在上", "Newest first, click again for oldest first"),
            })[key] .. L("（下次打开还记得）", " (remembered)"), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", HIDE)
        R.sortBtns[key] = b
        return b
    end
    sortHead("name", 82, 4)
    sortHead("lv", 26, 89)
    sortHead("il", 30, 119)   -- 11-28 装等单独一列（满级本才显示）
    sortHead("role", 40, 153)
    local ph = hd:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); ph:SetJustifyH("LEFT"); ph:SetText(L("位置", "Where"))
    rawset(R, "hd_pos", ph)
    -- 时间列：行里「刚刚」右边贴着私聊按钮（× 18 + 邀请 42 + 私聊 34 + 3 = 97）
    sortHead("time", DC.AGO_W, -97, true)
    local said = hd:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); said:SetPoint("LEFT", 142, 0)
    said:SetPoint("RIGHT", hd, "RIGHT", -153, 0); said:SetJustifyH("LEFT")
    R.said = said
    rawset(R, "hd_txt", said)   -- 11-28 表头跟着列走（placeHead）
    if said.SetWordWrap then said:SetWordWrap(false) end
    said:SetText(L("说的话（点行展开）", "Said (click a row)"))
    R.repHead = hd
    -- 11-13 用户「记录在这里不要老清除」：列表不再自己清，表头这一行最右边给个「清空」
    R.clearBtn = ns.Button(hd, L("清空", "Clear"), 44, 16, function() DC.ClearReplies(); if ns.LfgSolo then ns.LfgSolo.HideAll() end; DC.Render() end)
    R.clearBtn:SetPoint("RIGHT", hd, "RIGHT", 0, 0)
    tip(R.clearBtn, L("清空「来密我的人」", "Clear the list"), string.format(L("列表不会自己清：重新喊话、/reload、重新登录都还在；最多留 %d 人、%d 小时，超出丢最旧的。只删一个人点那一行最右边的 ×", "The list is kept across shouts, /reload and relogs (max %d people, %d h; oldest dropped). Use x on a row to remove one"), DC.REC_MAX, math.floor(DC.REC_AGE / 3600)))
    local rsf, rchild = ns.Scroll(LR, 0, -DC.REP_TOP, innerW - 24, h - 40 - 246 - 6 - 52 - 28 - 18 - (DC.REP_TOP - 96))
    R.rsf, R.rep = rsf, rchild
    R.h = h
    R.repEmpty = LR:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); R.repEmpty:SetPoint("TOPLEFT", 4, -84)
    R.repEmpty:SetWidth(innerW - 32); R.repEmpty:SetJustifyH("LEFT")
    rawset(R, "repEmptyDef", L("喊完 15 分钟内密你的人会一直列在这里（/reload、重新登录也在），点「邀请」拉进队，点「清空」清掉",
        "Anyone who whispers you within 15 min of a shout stays listed here (even after /reload). Invite them, or Clear the list"))
    R.repEmpty:SetText(rawget(R, "repEmptyDef"))

    -- 开着时每 5 秒刷一下「多久前」/ 冷却
    local acc = 0
    P:SetScript("OnUpdate", function(_, el) acc = acc + (el or 0); if acc >= 5 then acc = 0; pcall(DC.Render) end end)
    P:SetScript("OnShow", function() pcall(DC.Render) end)
    P:SetScript("OnSizeChanged", function() pcall(DC.Render) end)   -- 11-28 拖窗口宽高：跟着重排
    DC.Render()
    return true
end
function ns.RefreshDungeonPanel() pcall(DC.Render) end
DC._ui = { seg = seg, sel = sel, tip = tip, popFrame = popFrame }   -- 11-28 _GroupRec 用的界面小工具
