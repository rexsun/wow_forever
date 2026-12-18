-- 12-16 战场助手：系统消息 / 传令官喊话解析（纯文本逻辑，不碰框体；离线测试 gi_forever_pvpbg_test.py 逐条喂中 / 繁 / 英原文）
--   数据源只有游戏发给客户端的文字：CHAT_MSG_BG_SYSTEM_ALLIANCE / _HORDE / _NEUTRAL（战歌旗子、阿拉希据点）+ CHAT_MSG_MONSTER_YELL（奥山传令官）。
--   ⛔ 不读战斗日志（《无限》不给插件读）；⛔ 不参考 / 不读取任何第三方插件的数据或代码，文本按暴雪原文写。
--   文本模式：三种客户端（简体 / 繁体 / 英文）的写法都列出来，一条消息挨个试；英文只把 ASCII 字母转小写再比（⛔ 中文字节不过 lower()），
--     名字 / 地名用位置捕获 () 回原文截取（大小写原样）。
--   各种叫法（拔起 / 拔掉、扔掉 / 丢下 / 丟棄 ……）都收：服务器措辞以实测为准，认不出的消息记进 T.miss（/gipvp diag 能看到），方便补。
local _, ns = ...; ns = _G.GearInsightForever or ns
local T = {}
ns.PvPBGText = T

function T.Clean(s)
    if type(s) ~= "string" then return nil end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
    return s
end
function T.Low(s) return (s:gsub("[A-Z]", function(c) return c:lower() end)) end
local function trim(s)
    s = tostring(s or "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    -- 句尾标点 / 引号（全角「！」「。」是 3 字节，按整串去）
    local again = true
    while again do
        again = false
        for _, p in ipairs({ "!", ".", "！", "。", "\"", "“", "”", "「", "」", "【", "】" }) do
            if s:sub(-#p) == p then s = s:sub(1, -#p - 1); again = true end
            if s:sub(1, #p) == p then s = s:sub(#p + 1); again = true end
        end
        s = s:gsub("^%s+", ""):gsub("%s+$", "")
    end
    return s
end
T.Trim = trim
-- 按一串模式试：每个模式两个位置捕获 () 夹住要的名字；在小写副本上找、回原文截（长度一样）
local function grab(orig, low, pats)
    for _, p in ipairs(pats) do
        local a, b = low:match(p)
        if a and b and b > a then
            local s = trim(orig:sub(a, b - 1))
            if s ~= "" then return s end
        elseif a and b then
            return ""
        end
    end
end
T.Grab = grab
local function has(low, list)
    for _, w in ipairs(list) do if low:find(w, 1, true) then return true end end
    return false
end
T.Has = has

-- 阵营词：哪一方
local ALLI = { "联盟", "聯盟", "alliance", "雷矛", "stormpike" }
local HORDE = { "部落", "horde", "霜狼", "frostwolf" }
function T.EvFaction(ev)
    if ev == "CHAT_MSG_BG_SYSTEM_ALLIANCE" then return "Alliance" end
    if ev == "CHAT_MSG_BG_SYSTEM_HORDE" then return "Horde" end
end
local function other(f) if f == "Alliance" then return "Horde" elseif f == "Horde" then return "Alliance" end end
T.Other = other

-- ---------- 旗子（战歌峡谷；风暴之眼那种中立旗只认拔起 / 掉落 / 夺旗）----------
--   暴雪原文（AzerothCore broadcast_text 三语对照 + 1.12 国服老插件同文印证；简中另有时光服「X 的旗帜被 Y 拔起了！」写法，两种都收）：
--     拔起  The Alliance Flag was picked up by $n! · 联盟的旗帜被$n拔起了！· $n拾起了部落军旗！ · 聯盟的旗幟被$n拔掉了! · 部落的旗幟被$n拔起了!
--     掉落  The Horde Flag was dropped by $n! · 联盟的旗帜被$n丢掉了！· $n掉落了部落军旗！ · 部落的旗幟被$n丟掉了!
--     放回  The Alliance Flag was returned to its base by $n! · $n将联盟军旗放回到旗座上了！· 的旗帜被 $n 还到了它的基地中！ · 聯盟的旗幟被$n歸還到它的基地了!
--     夺旗  $n captured the Horde Flag! · $n获得了部落军旗！· $n 夺取了 联盟 的旗帜！ · $n奪取了部落的旗幟!
--     重置  The flags are now placed at their bases. · 旗帜被重新放置在了它们的基地中。· 联盟军旗现在被放在旗座上。 · 聯盟的旗幟現被放置在它的基地中。
local FLAG_WORD = { "旗", "flag" }
T.FLAG = {
    reset = { keys = { "placed at", "重新放置", "现在被放", "現被放置", "放在旗座上" } },
    capture = { keys = { "captured the", "获得了", "獲得了", "夺取了", "奪取了", "夺得了", "奪得了" },
        pats = { "^().-() captured the ", "^().-()获得了", "^().-()獲得了", "^().-()夺取了", "^().-()奪取了", "^().-()夺得了", "^().-()奪得了" } },
    ["return"] = { keys = { "returned to its base by", "放回", "歸還", "归还", "还到", "還到", "送回" },
        pats = { "returned to its base by ()", "被().-()歸還", "被().-()归还", "被().-()还到", "被().-()還到", "被().-()放回", "被().-()送回", "^().-()将", "^().-()將", "^().-()把" } },
    drop = { keys = { "dropped by", "丢掉", "丟掉", "扔掉", "掉落了", "丢下", "丟下" },
        pats = { "dropped by ()", "被().-()丢掉", "被().-()丟掉", "被().-()扔掉", "被().-()丢下", "被().-()丟下", "^().-()掉落了" } },
    pickup = { keys = { "picked up by", "拔起", "拔掉", "拾起了", "拿起了" },
        pats = { "picked up by ()", "被().-()拔起", "被().-()拔掉", "^().-()拾起了", "^().-()拿起了" } },
    -- 中立旗（风暴之眼；经典客户端没有，留着防《无限》加图）
    npick = { "^().-() has taken the flag", "^().-()夺走了旗", "^().-()已經奪走了旗", "^().-()奪走了旗" },
    ndrop = { "flag has been dropped", "旗帜被扔掉", "旗幟已經掉落", "旗幟被丟" },
    ncap = { "captured the flag", "夺得了旗帜", "已奪得旗幟", "奪得了旗幟" },
}
local KIND_ORDER = { "capture", "return", "drop", "pickup" }
-- 英文「by X!」：名字到句尾
local function enTail(orig, low, key)
    local _, e = low:find(key, 1, true)
    if not e then return nil end
    return trim(orig:sub(e + 1))
end
local SIDE = {
    Alliance = { "联盟的旗", "联盟军旗", "聯盟的旗", "聯盟軍旗", "alliance flag" },
    Horde = { "部落的旗", "部落军旗", "部落軍旗", "horde flag" },
}
local function flagSide(low)
    local ns_ = low:gsub("%s+", "")
    local a, h = has(ns_, SIDE.Alliance), has(ns_, SIDE.Horde)
    if a and not h then return "Alliance" end
    if h and not a then return "Horde" end
    if a and h then return nil end
    a, h = has(low, { "联盟", "聯盟", "alliance" }), has(low, { "部落", "horde" })
    if a and not h then return "Alliance" end
    if h and not a then return "Horde" end
end
-- 返回 { kind = pickup / drop / return / capture / reset, side = 哪方的旗（Alliance / Horde / Neutral / nil = 全部）, who = 名字 }；不是旗子消息 = nil
function T.Flag(msg, ev)
    local orig = T.Clean(msg)
    if not orig or orig == "" then return nil end
    local low = T.Low(orig)
    if not has(low, FLAG_WORD) then return nil end
    local side = flagSide(low)
    local evf = T.EvFaction(ev)
    if has(low, T.FLAG.reset.keys) then return { kind = "reset", side = side } end
    if not side and not has(low, { "联盟", "聯盟", "alliance", "部落", "horde" }) or has(low, { "has taken the flag", "夺走了旗", "奪走了旗" }) then
        local who = grab(orig, low, T.FLAG.npick)
        if who and who ~= "" then return { kind = "pickup", side = "Neutral", who = who, by = evf } end
        if has(low, T.FLAG.ndrop) then return { kind = "drop", side = "Neutral" } end
    end
    if has(low, T.FLAG.ncap) then return { kind = "capture", side = "Neutral", by = evf or side } end
    for _, kind in ipairs(KIND_ORDER) do
        local k = T.FLAG[kind]
        if has(low, k.keys) then
            -- 第一个模式是「… by ()」（名字到句尾）的英文句：在小写副本里找到就截句尾；否则其余模式（两个位置捕获夹住名字）挨个试
            local first = k.pats[1]
            local who
            if first:sub(-2) == "()" and low:find(first:sub(1, -3), 1, true) then who = enTail(orig, low, first:sub(1, -3))
            else
                local rest = {}
                for i = (first:sub(-2) == "()" and 2 or 1), #k.pats do rest[#rest + 1] = k.pats[i] end
                who = grab(orig, low, rest)
            end
            -- 「X 的旗帜被 Y 拔起了」这类：名字前可能还粘着「的旗帜」之类 → 截到的是「被」之后，干净
            -- 阵营旗：拔起 / 掉落 / 夺旗 = 拿旗的是对面（旗是 side 的）；放回 = 旗主自己（side）
            local s = side or (kind == "return" and evf or other(evf))
            if kind == "return" and (who == nil or who == "") then return { kind = "reset", side = s } end
            if who and who ~= "" then return { kind = kind, side = s, who = who } end
        end
    end
    return nil
end

-- ---------- 据点 / 烧塔（阿拉希盆地据点、奥山塔楼 / 碉堡 / 墓地 / 急救站）----------
--   暴雪原文（同上出处）：
--   阿拉希  $n claims the mine!  If left unchallenged, the Alliance will control it in 1 minute! · $n突袭了矿洞！如果不赶快采取行动的话，联盟将在1分钟内占据它！
--             · $n攻佔了礦坑!如果沒有其他人採取行動的話，聯盟將在1分鐘內控制它!
--           $n has assaulted the mine! · $n突袭了矿洞！ · $n突襲了礦坑!       $n has defended the mine! · $n守住了矿洞！ · $n守住了礦坑!
--           The Alliance has taken the mine! · 联盟夺取了矿洞！（个别句「部落占领了农场」「联盟占据了伐木场」）· 聯盟奪取了礦坑!
--   奥山    The Icewing Bunker is under attack!  If left unchecked, the Horde will destroy it! · 冰翼碉堡受到攻击！如果我们不尽快采取措施，部落会摧毁它的！
--             · 冰翼碉堡受到攻擊!如果不採取措施的話，部落將佔領這片土地!（繁中塔楼也写「佔領」→ 塔 / 碉堡按地名判烧塔）
--           The Dun Baldar South Bunker was destroyed by the Horde! · 丹巴达尔南部碉堡被部落摧毁了！ · 丹巴達爾南部碉堡被部落佔領了!
--           The Iceblood Graveyard was taken by the Horde! · 冰血墓地被部落占领了！ · 冰血墓地被部落佔領了!
--   start = 开始占（返回地名 / 哪方在占 / 消息里写的时长）；done = 占下 / 烧掉；defend = 被守住 / 夺回
T.BASE = {
    assault = { "claims the ().-()!", "claims the ().-()%.", "has assaulted the ().-()!", "has assaulted the ().-()$",
        "突袭了().-()！", "突袭了().-()!", "突襲了().-()！", "突襲了().-()!", "攻佔了().-()！", "攻佔了().-()!", "攻占了().-()！", "攻占了().-()!", "攻击了().-()！", "攻擊了().-()！" },
    defend = { "has defended the ().-()!", "has defended the ().-()$", "守住了().-()！", "守住了().-()!", "保卫了().-()！", "保衛了().-()！" },
    taken = { "has taken the ().-()!", "has taken the ().-()$", "夺取了().-()！", "奪取了().-()！", "夺取了().-()!", "奪取了().-()!",
        "占领了().-()！", "佔領了().-()！", "占领了().-()!", "佔領了().-()!", "占据了().-()！", "佔據了().-()！", "占据了().-()!", "佔據了().-()!" },
    attack = { "^the ().-() is under attack", "^().-() is under attack", "^().-()受到攻击", "^().-()遭到攻击", "^().-()受到攻擊", "^().-()遭到攻擊",
        "^().-()正在遭受攻击", "^().-()正在遭受攻擊", "^().-()正在受到攻击", "^().-()正在受到攻擊", "^().-()遭受攻擊" },
    destroyed = { "^the ().-() was destroyed", "^().-() was destroyed", "^().-()已被().-()摧毁", "^().-()已被().-()摧毀", "^().-()被().-()摧毁", "^().-()被().-()摧毀",
        "^().-()已被摧毁", "^().-()已被摧毀", "^().-()被摧毁", "^().-()被摧毀", "^().-()被().-()烧毁", "^().-()被().-()燒毀" },
    takenBy = { "^the ().-() was taken by", "^().-() was taken by", "^().-()被().-()占领", "^().-()被().-()佔領", "^().-()被().-()攻占", "^().-()被().-()攻佔", "^().-()被().-()夺取", "^().-()被().-()奪取" },
}
-- 不是据点的「受到攻击」：将军 / 首领被打（奥山模块管）
local NOT_PLACE = { "general", "将军", "將軍", "soldiers of", "士兵" }
-- 塔楼 / 碉堡：会被烧（繁中消息写「佔領」，按地名判）
local TOWER = { "tower", "bunker", "哨塔", "碉堡" }
local CN_NUM = { ["一"] = 1, ["二"] = 2, ["两"] = 2, ["兩"] = 2, ["三"] = 3, ["五"] = 5 }
local function minutes(low)
    local n = low:match("in (%d+) minute") or low:match("(%d+) minute") or low:match("(%d+)%s*分钟") or low:match("(%d+)%s*分鐘")
    if n then return tonumber(n) * 60 end
    for cn, v in pairs(CN_NUM) do
        if low:find(cn .. "分钟", 1, true) or low:find(cn .. "分鐘", 1, true) then return v * 60 end
    end
    local s = low:match("(%d+) second") or low:match("(%d+)%s*秒")
    if s then return tonumber(s) end
end
T.Minutes = minutes
local function factionIn(low)
    local a, h = has(low, { "联盟", "聯盟", "alliance" }), has(low, { "部落", "horde" })
    if a and not h then return "Alliance" end
    if h and not a then return "Horde" end
end
T.FactionIn = factionIn
local function strip(place)
    if not place then return nil end
    place = trim(place)
    if place:sub(1, 4):lower() == "the " then place = place:sub(5) end
    return place
end
T.Strip = strip
function T.IsTower(place) return place and has(T.Low(place), TOWER) or false end
-- 返回 { kind = start / done / defend, place, by = 哪方在占 / 占下, secs = 消息里写的时长（没写 = nil）, destroy = 塔楼会被烧 }；不是据点消息 = nil
function T.Base(msg, ev)
    local orig = T.Clean(msg)
    if not orig or orig == "" then return nil end
    local low = T.Low(orig)
    if has(low, FLAG_WORD) then return nil end
    if has(low, NOT_PLACE) then return nil end
    local evf = T.EvFaction(ev)
    local p = grab(orig, low, T.BASE.attack)
    if p then
        -- 「如果放任不管，部落将摧毁它 / 占领它」：哪方 = 后半句里的阵营
        local tail = low:match("under attack(.*)$") or low:match("攻击(.*)$") or low:match("攻擊(.*)$") or low
        p = strip(p)
        local destroy = has(low, { "destroy", "摧毁", "摧毀" }) or T.IsTower(p)
        return { kind = "start", place = p, by = factionIn(tail) or evf, secs = minutes(low), destroy = destroy or nil }
    end
    p = grab(orig, low, T.BASE.assault)
    if p then
        -- 阿拉希「突袭了」：后半句「如果不赶快…1分钟内占据它」= 第一个点（claims），没有 = 从对面手里抢；都是开始占
        local tail = low:match("如果(.*)$") or low:match("if left(.*)$")
        return { kind = "start", place = strip(p), by = evf or factionIn(tail or low), secs = minutes(low) }
    end
    p = grab(orig, low, T.BASE.defend)
    if p then return { kind = "defend", place = strip(p), by = evf or factionIn(low) } end
    p = grab(orig, low, T.BASE.destroyed)
    if p then return { kind = "done", place = strip(p), by = factionIn(low) or evf, destroy = true } end
    p = grab(orig, low, T.BASE.takenBy)
    if p then return { kind = "done", place = strip(p), by = factionIn(low:match("taken by(.*)$") or low:match("被(.*)$") or low) or evf } end
    p = grab(orig, low, T.BASE.taken)
    if p then
        -- 「联盟夺取了矿洞」：主语是阵营（不是玩家名）→ 后半截「！」之后的补充句（矿洞增援）不算地名
        return { kind = "done", place = strip(p), by = factionIn(low:match("^(.-)has taken") or low:match("^(.-)夺取了") or low:match("^(.-)奪取了") or low:match("^(.-)占") or low:match("^(.-)佔") or low) or evf }
    end
    return nil
end

-- ---------- 开局倒计时 ----------
--   1 minute until the battle for Alterac Valley begins. · 奥特兰克山谷的战斗将在1分钟之后开始。 · 奧特蘭克山谷一分鐘後開始戰鬥。
--   The battle for Warsong Gulch begins in 1 minute. · 战歌峡谷战斗将在1分钟内开始。 · 戰歌峽谷戰鬥將在1分鐘內開始。
--   The battle for Alterac Valley has begun! · 奥特兰克山谷的战斗开始了！ · 奧特蘭克山谷的戰鬥開始了!
function T.Start(msg)
    local orig = T.Clean(msg)
    if not orig then return nil end
    local low = T.Low(orig)
    if low:find("has begun", 1, true) or has(low, { "战斗开始了", "戰鬥開始了", "战斗已经开始", "戰鬥已經開始" }) then return 0 end
    if not (low:find("begin", 1, true) or has(low, { "开始", "開始" })) then return nil end
    return minutes(low)
end

-- 解析奥山 NPC 对话里的全团收集进度（护甲碎片 x/500、召唤水晶/血 x/200）
function T.AVProgress(text)
    local orig = T.Clean(text)
    if not orig or orig == "" then return nil end
    local low = T.Low(orig)
    local cur, tot = low:match("(%d+)%s*/%s*(%d+)")
    if cur and tot and tonumber(tot) >= 50 then return tonumber(cur), tonumber(tot) end
    local need = low:match("还需要%s*(%d+)") or low:match("還需要%s*(%d+)") or low:match("还差%s*(%d+)") or low:match("還差%s*(%d+)") or low:match("need%s+(%d+)%s+more")
    if need then
        local n = tonumber(need)
        local t = (has(low, { "护甲", "護甲", "armor", "scrap" }) and 500) or (has(low, { "水晶", "血", "crystal", "blood", "伊弗斯", "洛克霍拉", "ivus", "lokholar" }) and 200) or nil
        if t and n <= t then return t - n, t end
    end
    local got = low:match("已收集%s*(%d+)") or low:match("收集了%s*(%d+)") or low:match("已经收集了?%s*(%d+)") or low:match("collected%s+(%d+)")
    if got then
        local g = tonumber(got)
        local t = (has(low, { "护甲", "護甲", "armor", "scrap" }) and 500) or (has(low, { "水晶", "血", "crystal", "blood", "伊弗斯", "洛克霍拉", "ivus", "lokholar" }) and 200) or nil
        if t and g <= t then return g, t end
    end
    return nil
end

-- 记下认不出的系统消息（最多 20 条，/gipvp diag 看），方便按实测补措辞
T.miss = {}
function T.Miss(ev, msg)
    local m = T.miss
    m[#m + 1] = tostring(ev):gsub("CHAT_MSG_", "") .. ": " .. tostring(T.Clean(msg) or "")
    while #m > 20 do table.remove(m, 1) end
end
