-- 位面「互助额度」（11-21 用户「增加位面切换概率，是不是帮助别人才能获得 额度」「然后gearinsight工会的，可以不受这个限制」，HOLD）
--   规则（数值依据见下面常量注释）：
--   · 向「公会外」（同图公共频道）的人求换层要额度；本公会内互相拉不要、不扣；GearInsight 公会成员不要、不扣（LY.InGIGuild，同 1.3.0「Gearinsight 公会位面三项默认开」）
--   · 每人每天送 FREE 次（11-21 用户「不送」→ 0；11-22「每天」送 1）；帮别人拉成一次（对方回执「到了」）+1，攒下的最多 MAX 次，IDLE（3 天）没动就清空
--   · 只在真被「公会外的人」拉过去时才扣 1（先扣当天赠送的，再扣攒下的）；没人拉 / 被公会会员拉 = 不扣
--   · 额度用完：「我想换一层」自动改成只找公会会员（不在公会 = 不发，说清楚怎么攒）；公会外玩家那块的「过去」灰掉写原因
--   · 「增加切换概率」：求助消息带上自己累计帮过几次（hn），帮手弹框写「他帮过别人 N 次」、正弹着的帮得多的不被后来的顶掉（主插件 LayerHop.lua）；
--     自己帮得多，一轮自动换人最多请的人数从 3 位加到 4 / 5 位（LH.CHAIN_MAX）
--   ⛔ 隐私：只存自己的计数（存档 layer.cr = { d 日期, u 今天用了几次赠送, b 攒下的, n 累计帮过 }），不存别人的档、不收集额外数据；hn 是客户端自报，不做反作弊
--   ⛔ 主插件只留最小钩子：LayerHop.lua 的 LH.gOnly（只发公会）、D 回执里 +1、R 里读 hn、弹框显示 / 优先；PageLayer.lua 的 okMsg / askWho 两处。
--     这个文件 HOLD 剔掉时：没人设 gOnly、R 不带 hn → 钩子全不生效，只剩存档里一个帮人计数在涨（攒着，上线这功能时直接能用）
local _, ns = ...; ns = _G.GearInsightForever or ns
local LY, LH = ns.Layer, ns.LayerHop
if not (LY and LH) then return end
local LC = {}
ns.LayerCredit = LC
local function L(cn, en) return ns.L(cn, en) end
local function now() return (GetTime and GetTime()) or 0 end

LC.FREE = 3       -- 每天送几次：11-21 用户「不送」→ 0；11-22「每天」送 1；11-23 用户「默认次数没有，也就没有帮忙的机会」「每天给3次默认」→ 3（当天不用不攒，先扣赠送再扣攒下的）
-- 11-23 用户「但是强提醒，只有帮了才能积累额度」：卡片第二行橙字写在最前；每用掉一次屏幕中间橙字提醒 + 聊天框一句
LC.MAX = 5        -- 攒下的上限：11-21 用户「最多攒5次，3天不用清空」（原定 10）
LC.IDLE = 3 * 86400   -- 攒下的额度 3 天没动（没帮人也没用掉）就清空
LC.BASE_CHAIN = 3 -- 和 LayerHop.lua LH.CHAIN_MAX 原值一样
LC.CHAIN = { { 20, 5 }, { 5, 4 } }   -- 累计帮过 ≥20 次：一轮最多请 5 位；≥5 次：4 位（每多一位最多多等 30 秒，也多打扰一个人 → 用帮人换）

local function today() return (date and date("%Y-%m-%d")) or "?" end
-- 自己的计数（跨天清零当天用掉的赠送；攒下的夹到上限）
function LC.State()
    local d = LY.DB()
    local c = type(d.cr) == "table" and d.cr or {}
    d.cr = c
    local td = today()
    if c.d ~= td then c.d, c.u = td, 0 end
    c.u = tonumber(c.u) or 0
    c.b = math.max(0, math.min(LC.MAX, tonumber(c.b) or 0))
    c.n = math.max(0, tonumber(c.n) or 0)
    -- 3 天不用清空：攒下的 / 累计帮过 有变化（帮人 +1 在主插件 LayerHop.lua 里加，这里看到变化才记时间，只会算得更宽）就重新计时
    local t = (time and time()) or 0
    if c.lb ~= c.b or c.ln ~= c.n or not c.t then c.t, c.lb, c.ln = t, c.b, c.n end
    if c.b > 0 and t - c.t >= LC.IDLE then c.b, c.lb, c.t = 0, 0, t end
    return c
end
-- ---------- 12-13 GI-460 互惠优先：近 7 天帮成几次 / 谁拉成过我（都只存自己的档）----------
LC.WEEK = 7 * 86400
local function wnow() return (time and time()) or 0 end
-- 近 7 天帮成的次数（cr.hl = 帮成的 time() 列表，主插件 LayerHop.lua D 回执 +1 时这里记一笔，见下面 D 的包装）
function LC.H7()
    local c = LC.State()
    local l, t = type(c.hl) == "table" and c.hl or {}, wnow()
    for i = #l, 1, -1 do if t - (tonumber(l[i]) or 0) > LC.WEEK then table.remove(l, i) end end
    c.hl = l
    return #l
end
-- 近 7 天拉成过我的人 { 名字 = time() }（最多留 40 个）
function LC.HM()
    local c = LC.State()
    local m, t, n = type(c.hm) == "table" and c.hm or {}, wnow(), 0
    for k, v in pairs(m) do if t - (tonumber(v) or 0) > LC.WEEK then m[k] = nil else n = n + 1 end end
    if n > 40 then local o; for k, v in pairs(m) do if not o or v < m[o] then o = k end end; if o then m[o] = nil end end
    c.hm = m
    return m
end
function LC.HelpedMe(name)
    if type(name) ~= "string" or name == "" or (ns.Secret and ns.Secret(name)) then return false end
    local s = LY.Short(name)
    for k in pairs(LC.HM()) do if k == s or LH.SameName(k, s) then return true end end
    return false
end
function LC.PrioOn() return LY.DB().recipPrio ~= false end   -- 设置「帮人多的人求助优先」nil = 开
-- 我自己求助时的优先级：2 高（近 7 天帮过 ≥5 次）/ 1 普通 / 0 低（近 7 天没帮过、也没开帮忙）
function LC.MyTier()
    local n, d = LC.H7(), LY.DB()
    if n >= 5 then return 2 end
    return (n > 0 or d.on and d.helper) and 1 or 0
end
-- 还剩几次（赠送剩余 + 攒下的）, 赠送剩余, 攒下的, 累计帮过
function LC.Left()
    local c = LC.State()
    local free = math.max(0, LC.FREE - c.u)
    return free + c.b, free, c.b, c.n
end
-- GearInsight 公会成员：不扣、不限（公会名还没读到 = 先按普通人算）
-- 11-21 用户「我想测试下别的工会的互助次数」：/run GearInsightForever.db.layer.asOther=true 假装不在 Gearinsight 公会（=nil 恢复）
-- 12-13 GI-460 用户拍板「关掉帮忙的取消公会不限」：Gearinsight 公会成员要开着「帮别人换层」才不限；关着 = 和公会外一样（每天送 3 次、帮人才攒）
function LC.InGI() return not (ns.db and ns.db.layer and ns.db.layer.asOther) and LY.InGIGuild and LY.InGIGuild() == true or false end
function LC.Unlimited()
    return LC.InGI() and LY.DB().helper and true or false
end
-- 公会外的额度用完了（GearInsight 公会成员永远 false）
function LC.Blocked() return not LC.Unlimited() and LC.Left() <= 0 end
function LC.ChainMax()
    local n = LC.State().n
    for _, r in ipairs(LC.CHAIN) do if n >= r[1] then return r[2] end end
    return LC.BASE_CHAIN
end
local function syncChain() LH.CHAIN_MAX = LC.ChainMax() end

-- 拉我的人是不是本公会的（公会名单会阶 / 公会心跳还新鲜）
function LC.IsGuildmate(who)
    if type(who) ~= "string" or (ns.Secret and ns.Secret(who)) or who == "" then return false end
    local s = LY.Short(who)
    local LG = ns.LayerGuild
    if LG and type(LG.ranks) == "table" then
        if LG.ranks[s] ~= nil then return true end
        for k in pairs(LG.ranks) do if LH.SameName(k, s) then return true end end
    end
    local pe = LH.PeerByName(s)
    local g = pe and pe.via and pe.via.guild
    return (g and now() - g <= LY.EXPIRE) and true or false
end

-- 扣 1：先扣当天赠送的，再扣攒下的
-- 12-15 GI-471「开自动拉人在线时间够了不加次数」：在线计时只往「攒下的」里加、攒满 MAX 就停，可扣的时候总先扣当天赠送的 →
--   攒下的一直是满的，在线多久都不再 +1（卡片上的数一直往下掉）。开着自动帮别人且攒满了：先扣攒下的（10 分钟后在线计时补回来），赠送的留着
function LC.Spend()
    if LC.Unlimited() then return false end
    local c = LC.State()
    if c.b >= LC.MAX and LC.AhOn() then c.b = c.b - 1; return "b" end
    if c.u < LC.FREE then c.u = c.u + 1; return "u" end   -- 11-23 返回扣的是哪种（赠送 u / 攒下的 b），回弹时原样退
    if c.b > 0 then c.b = c.b - 1; return "b" end
    return false
end
-- 11-23 用户「同意」：帮手拉了却没换成（回弹）不扣额度 → 主插件 LayerHop.lua undo 调：这一轮扣过就原样退回（扣的赠送退赠送、扣的攒下的退攒下的）
LH.OnUndo = function(who)
    local l = LC.last
    if not (l and l.k and LH.SameName(l.who, who) and now() - l.t < 900) then return end
    local c = LC.State()
    if l.k == "u" then c.u = math.max(0, c.u - 1) else c.b = math.min(LC.MAX, c.b + 1) end
    LC.last = nil
    ns.Print(L("刚才没换成：退回 1 次公会外额度", "Move didn't stick - credit refunded"))
end

function LC.Text(kind)
    local left, free, bank = LC.Left()
    if kind == "gonly" then
        return L("没有公会外换层额度：这次只向公会会员求助（公会内互拉不扣额度）。想找公会外的人：先帮别人拉一次 +1",
            "No out-of-guild layer credits: asked guildmates only this time. Help someone move first (+1) to ask outside your guild")
    elseif kind == "none" then
        return L("没有公会外换层额度，你又没在公会里，这次没发求助。办法：① 去帮别人：位面页勾着「我愿意帮…换层」，别人求你时点「邀请」，拉成一次 +1；② 加入公会，公会内互拉不限",
            "No out-of-guild layer credits and you're not in a guild - nothing sent. Help someone move (+1) or join a guild (guildmates are free)")
    elseif kind == "card" then
        return L("没有公会外换层额度：这块是公会外的玩家，要额度才能请。帮别人拉一次 +1（别人求你时点「邀请」）；上面公会会员那块不扣额度",
            "No out-of-guild credits: these players aren't in your guild. Help someone move (+1); guildmates above are free")
    elseif kind == "spent" then
        return string.format(L("用掉 1 次公会外额度，还剩 %d 次；只有帮别人才能攒（帮拉成一次 +1）", "Used 1 credit (%d left) - only helping others earns more"), left)
    end
    return ""
end

-- ---------- 包住 LayerHop 的几个入口（只包我们自己的函数表字段，不碰暴雪全局）----------
-- 「我想换一层」/「换过去」：同时发公会 + 同图公共频道。公共频道关着 = 本来就只找公会，不要额度
-- 原样返回（返回值个数不变）；成功就把这一轮记成「发过公会外」，要是被公会外的人拉过去，收尾时扣 1（LH.Finish）
local function tag(ok, ...)
    if ok and LH.round then LH.round.cr = true end
    return ok, ...
end
LH._crReq0 = LH._crReq0 or LH.Request
LH.Request = function(z)
    syncChain()
    local d = LY.DB()
    if not (d.pub and d.on) or LC.Unlimited() then return LH._crReq0(z) end
    if LC.Left() > 0 then return tag(LH._crReq0(z)) end
    if IsInGuild and IsInGuild() then
        LH.gOnly = true
        local ok, why, txt = LH._crReq0(z)
        LH.gOnly = nil
        if ok then return true, nil, LC.Text("gonly") end
        return ok, why, txt
    end
    return false, "nocredit", LC.Text("none")
end
-- 「过去」：公会外玩家那块（LayerPub.lua，名单带 byRecent 标记）要额度；公会会员那块 / 别的图的公会会员不要
LH._crAsk0 = LH._crAsk0 or LH.AskChain
LH.AskChain = function(list, far, z)
    syncChain()
    local pub = (type(list) == "table" and rawget(list, "byRecent")) or (type(far) == "table" and rawget(far, "byRecent"))
    if not pub or LC.Unlimited() then return LH._crAsk0(list, far, z) end
    if LC.Left() <= 0 then return nil, "nocredit", LC.Text("card") end
    return tag(LH._crAsk0(list, far, z))
end
-- 一轮换好了（主插件 receipt / 手动接了邀请都走这里，一轮只一次）：这轮发过公会外、拉我的人不是本公会的 → 扣 1
LH._crFin0 = LH._crFin0 or LH.Finish
LH.Finish = function(ok, who)
    LC.rcUntil = nil
    -- 12-13 GI-460：记下拉成过我的人（只存自己的档 cr.hm = {名字 = 时间}，留 7 天）→ 他求助时我优先拉；我没开帮忙时心跳带 rb（可被请回报）
    if ok and type(who) == "string" and who ~= "" and not (ns.Secret and ns.Secret(who)) then LC.HM()[LY.Short(who)] = wnow() end
    local r = LH.round
    local k = ok and r and not r.done and r.cr and not LC.IsGuildmate(who) and LC.Spend()
    if k then
        local text = LC.Text("spent")
        ns.Print(text)
        if UIErrorsFrame and UIErrorsFrame.AddMessage then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, text, 1, 0.6, 0.2) end   -- 11-23 强提醒
        LC.last = { t = now(), who = who, k = k }
    end
    return LH._crFin0(ok, who)
end
-- 求助消息 R 带上自己累计帮过几次（hn，帮手弹框显示 / 优先；老版本帮手不认这个字段，忽略）
LY._crEnc0 = LY._crEnc0 or LY.Encode
LY.Encode = function(kind, t)
    if kind == "R" and type(t) == "table" then
        if t.hn == nil then t.hn = math.min(999, LC.State().n) end
        -- 12-13 GI-460：h7 = 近 7 天帮成几次 · hp = 我开着帮别人换层 · rc = 帮人多、群发没人接后的点名（请对方回报）
        if t.h7 == nil then t.h7 = math.min(99, LC.H7()) end
        local d = LY.DB()
        if t.hp == nil and d.on and d.helper then t.hp = 1 end
        if t.to and LC.rcUntil and now() < LC.rcUntil then t.rc = 1 end
    end
    return LY._crEnc0(kind, t)
end

-- ---------- 12-13 GI-460 互惠优先：帮手这边（用户「我每天帮至少十几二十个，我想换的时候根本没人拉我」）----------
--   原来开了自动帮人的人收到求助一律随机 0~1.5 秒抢答，帮人多的人求助没有任何优先（hn 只排弹框，默认自动拉几乎不弹框）。现在按求助里的 h7 分档：
--   · 拉成过我的人 / 近 7 天帮过 ≥5 次 → 0~0.3 秒（高）；帮过 1~4 次、或开着帮忙 → 0.3~1.5 秒（普通）；近 7 天没帮过、也没开帮忙 → 晚 5~6 秒（低，期间被别人认领就不拉）
--   · 我 10 分钟内的帮人名额（LH.HELP_MAX）最后一个只留给帮过人的（h7 ≥ 1 或拉成过我）
--   · 老版本插件发的求助没有 h7 → 照原样随机 0~1.5 秒；设置里关掉「帮人多的人求助优先」也照原样
local rq, rqN = {}, 0   -- 请求号 → { h7, hp, me 拉成过我, rc, hi, low }
function LH.Delay(t, s, can)
    if type(t) ~= "table" or not t.n then return nil end
    if rqN > 60 then rq, rqN = {}, 0 end
    local h7, me = tonumber(t.h7), LC.HelpedMe(s)
    local i = { h7 = h7, hp = t.hp == "1", me = me, rc = t.rc == "1" }
    rq[t.n], rqN = i, rqN + 1
    if not LC.PrioOn() or (h7 == nil and not me) then return nil end
    h7 = h7 or 0
    i.hi = me or h7 >= 5
    i.low = not me and h7 == 0 and not i.hp
    if can and not me and h7 == 0 then
        local tn, n = now(), 0
        for _, x in ipairs(LH.helped) do if tn - x <= LH.HELP_WIN then n = n + 1 end end
        if n >= LH.HELP_MAX - 1 then LY.Log("名额留给帮过人的 " .. tostring(s)); return false end
    end
    if i.hi then return math.random() * 0.3 end
    if i.low then return 5 + math.random() end
    return 0.3 + math.random() * 1.2
end
function LC.High(n) local i = rq[n]; return i and i.hi and LC.PrioOn() or false end   -- LayerLx.lua：高档不再按公会档晚拉
-- 弹框：「他帮过你 / 近 7 天帮过别人 N 次 / 最近没帮过别人」；高档排前面（正弹着的不被低档顶掉）
LH._rcPop0 = LH._rcPop0 or LH.ShowPopup
LH.ShowPopup = function(n)
    local p, i = LH.popups and LH.popups[n], rq[n]
    if p and i then
        local v = LC.PrioOn() and ((i.me and 2) or (i.hi and 1)) or 0
        if v > 0 then p.pr = (p.pr or p.hn or 0) + v * 10000 end   -- 名单 / 公会档（LayerLx.lua，×100000）照旧在前，同档里拉过我 / 帮得多的在前
        local x
        if p.hn then x = string.format(L(" · 他帮过别人 %d 次", " - helped others %d"), math.min(999, p.hn)) end
        if i.me then x = (x or "") .. L(" · 拉过你", " - helped you")
        elseif i.h7 then x = (x or "") .. string.format(L("（近 7 天 %d）", " (%d/wk)"), i.h7) end
        if i.rc then x = (x or "") .. L(" · 你也被人拉过，帮一把？", " - return the favor?") end
        p.x = x and ("|cff88ccff" .. x .. "|r") or nil
    end
    return LH._rcPop0(n)
end
-- rc 点名：我没开帮忙、但近 7 天被别人拉成过 → 路人点名也弹框（主插件 LayerHop.lua R；POP_MAX 限流 / 今天不弹 / 不再弹照旧）
function LH.RcOK(t)
    local d = LY.DB()
    return type(t) == "table" and t.rc == "1" and d.rcPop ~= false and not d.helper and next(LC.HM()) ~= nil or false
end
-- 求助方：近 7 天帮过 ≥5 次、群发 30 秒没人接 → 自动点名那一轮带 rc，名单里也加上「没开帮忙但最近被拉过」的人（LayerPub.lua LH.AutoChain）
function LC.RcAsk() return LC.PrioOn() and LC.H7() >= 5 end
-- 帮成一次：主插件 D 回执把 cr.n +1 → 这里记时间（近 7 天）
local D0 = LY.handlers.D
if D0 then
    LY.handlers.D = function(t, s, ...)
        local n0 = LC.State().n
        local a, b = D0(t, s, ...)
        local c = LC.State()
        if c.n > n0 then
            LC.H7()
            c.hl[#c.hl + 1] = wnow()
            while #c.hl > 200 do table.remove(c.hl, 1) end
        end
        return a, b
    end
end
-- 心跳带 h7（近 7 天帮过几次）/ rb（我没开帮忙、但最近被别人拉过）；收到别人的记进 peer
LY.AddFields(function(base)
    local h, d = LC.H7(), LY.DB()
    if h > 0 then base.h7 = math.min(99, h) end
    if not d.helper and next(LC.HM()) ~= nil then base.rb = 1 end
end)
local H0 = LY.handlers.H
if H0 then
    LY.handlers.H = function(t, s, ...)
        local a, b = H0(t, s, ...)
        local pe = type(t) == "table" and s and LY.peers[s]
        if pe then pe.h7, pe.rb = tonumber(t.h7), t.rb == "1" or nil end
        return a, b
    end
end
-- ---------- 12-15 GI-471「自动拉人总是失败不知道为什么」：我发出的换层邀请失败了，系统消息翻成本地一句（原因 + 怎么办）----------
--   原来只说「已自动邀请」，之后系统只回一句「X已经加入了别的队伍」/「X拒绝了你的组队邀请」/「找不到玩家」，看不出是怎么回事。
--   · 已在别的队伍：多个帮手同时自动拉，别人先一步（或他本来就在队里）—— 不是你的问题，也不扣额度
--   · 拒绝 / 没点：12-08 起换层邀请默认要对方自己点「接受」，他没看到 / 已被别人拉走
--   · 找不到名字：《无限》名字是「名 姓」，换写法（带 / 不带服务器）自动再邀一次；还不行 = 对方下线了
--   · 不是队长：你在别人的队里，邀请不了（自动拉只在单人没组队时拉）
--   只认我 2 分钟内为换层发出的邀请（LH.HelpInvite 包一层记下全名），别的邀请的系统消息不管；同一个人 30 秒只说一次
LC.inv = {}
LH._f471 = LH._f471 or LH.HelpInvite
LH.HelpInvite = function(n)
    local p = LH.popups and LH.popups[n]
    local full = p and (p.full or p.from)
    local ok = LH._f471(n)
    if ok and type(full) == "string" then LC.inv[LY.Short(full)] = { full = full, t = now() } end
    return ok
end
local function pat(f)
    return type(f) == "string" and f:find("%s", 1, true) and ("^" .. f:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%%d?%%?%$?s", "(.-)") .. "$") or nil
end
-- 返回 kind, 名字：busy 已在别的队伍 / decl 拒绝 / nf 找不到 / lead 不是队长；不认识 = nil
function LC.SysKind(msg)
    if type(msg) ~= "string" or (ns.Secret and ns.Secret(msg)) then return nil end
    for _, x in ipairs({ { "ERR_ALREADY_IN_GROUP_S", "busy", "^(.-)已经加入了别的队伍" }, { "ERR_DECLINE_GROUP_S", "decl", "^(.-)拒绝了你的组队邀请" },
        { "ERR_BAD_PLAYER_NAME_S", "nf", "未找到名为(.-)的" }, { "ERR_CHAT_PLAYER_NOT_FOUND_S", "nf" } }) do
        local p = pat(_G[x[1]])
        local who = p and msg:match(p) or x[3] and msg:match(x[3])
        if who then who = who:gsub("“", ""):gsub("”", ""):gsub("\"", "") end   -- ⛔ 全角引号按整串去，别塞进 [] 字符集
        if who and who ~= "" then return x[2], who end
    end
    local nl = _G.ERR_NOT_LEADER
    if (type(nl) == "string" and msg == nl) or msg == "你不是队长。" or msg == "You are not the party leader." then return "lead" end
    return nil
end
function LC.InvFail(msg)
    if not next(LC.inv) then return nil end
    local k, who = LC.SysKind(msg)
    if not k then return nil end
    local t, x, key = now(), nil, nil
    for nm, v in pairs(LC.inv) do
        if t - v.t > 120 then LC.inv[nm] = nil
        elseif k == "lead" or LH.SameName(nm, LY.Short(who)) then x, key = v, nm end
    end
    if not x then return nil end
    if k == "nf" and not x.alt then
        -- 换写法再邀一次：带服务器 ↔ 去掉服务器（同 _Raid 的 RaidAutoInv.lua）
        local f = x.full
        local r = GetNormalizedRealmName and select(2, pcall(GetNormalizedRealmName))
        local alt = f:find("-", 1, true) and LY.Short(f) or (type(r) == "string" and r ~= "" and (f .. "-" .. r)) or nil
        x.alt = true
        if alt and alt ~= f and LY.Invite(alt) then x.full = alt; LY.Log("找不到 " .. tostring(f) .. "，换写法再邀 " .. alt); return "retry" end
    end
    LC.inv[key] = nil
    if t - (LC.said or -1e9) < 30 and LC.saidK == k .. key then return k end
    LC.said, LC.saidK = t, k .. key
    local nm = ns.EnSafe and ns.EnSafe(key) or key
    local s
    if k == "busy" then
        s = L("换层拉人：%s 已经进了别人的队（几个帮手同时拉，别人快了一步，或他本来就在队里）。不是你的问题，不扣额度，不用管",
            "Layer invite: %s is already in another group (another helper was faster) - nothing to do")
    elseif k == "decl" then
        s = L("换层拉人：%s 没接受邀请（换层邀请默认要对方自己点「接受」，他可能没看到，或已被别人拉走）。不扣额度",
            "Layer invite: %s didn't accept (they must click Accept; may have missed it or moved already)")
    elseif k == "nf" then
        s = L("换层拉人：找不到 %s（对方可能下线了，或名字写法对不上）。这次没拉成，不扣额度",
            "Layer invite: %s not found (offline or name mismatch) - not pulled")
    else
        s = L("换层拉人：你在别人的队里、不是队长，邀请不了 %s。自动拉只在你单人没组队时拉：先退队，或请队长拉",
            "Layer invite: you're not the group leader, can't invite %s - leave the group first")
    end
    ns.Print(string.format(s, nm))
    LY.Log("邀请失败 " .. k .. " " .. tostring(key))
    return k
end
LY.OnEvent("CHAT_MSG_SYSTEM", function(msg) pcall(LC.InvFail, msg) end)

-- 位面页卡片 / 鼠标提示：「近 7 天帮过 N 次 · 求助优先级：高」
function LC.PrioText()
    local tr = LC.MyTier()
    local w = tr == 2 and L("|cff33ff66高|r", "|cff33ff66high|r") or tr == 1 and L("普通", "normal") or L("|cffff7766低|r", "|cffff7766low|r")
    return string.format(L("近 7 天帮过 %d 次 · 求助优先级：%s", "Helped %d this week - request priority: %s"), LC.H7(), w)
end

-- ---------- 11-22 换层成功率统计（计数在主插件 Layer.lua 的 LY.Stat，存档 layer.st[日期]，只留 14 天）----------
--   求助方 r 发出求助 / i 有人拉（进了帮手的队）/ o 换成 / f 没换成 / t 没人邀请 / u 进队后确认不了 / b 换成后读回原层（11-23 回弹）；帮手 p 弹框 / a 自动拉 / c 手动拉 / k 对方回执到了
local SK = "riofutbpack"
-- 近 days 天（含今天）各键合计；days = nil → 存档里留着的全部（最多 14 天）
function LC.Sum(days)
    local st, s = LY.DB().st, {}
    local cut = days and date("%Y-%m-%d", time() - (days - 1) * 86400) or ""
    for c in SK:gmatch(".") do s[c] = 0 end
    for d, b in pairs(type(st) == "table" and st or {}) do
        if type(b) == "table" and d >= cut then for c in SK:gmatch(".") do s[c] = s[c] + (tonumber(b[c]) or 0) end end
    end
    return s
end
-- 「近 7 天换层：求助 N 次 · 有人拉 M 次 · 换成 K 次（成功率 X%）」；成功率 = 换成 / 求助，没求助过不写百分比
function LC.StatLine(s, head)
    return string.format(L("%s换层：求助 %d 次 · 有人拉 %d 次 · 换成 %d 次", "%s layer moves: asked %d - pulled %d - moved %d"), head or L("近 7 天", "Last 7 days"), s.r, s.i, s.o)
        .. (s.r > 0 and string.format(L("（成功率 %d%%）", " (%d%% success)"), math.floor(s.o * 100 / s.r + 0.5)) or "")
end
function LC.StatTip(s, head)
    return LC.StatLine(s, head) .. "\n"
        .. string.format(L("没换成的：没人邀请 %d · 进队了没换成 %d · 确认不了 %d · 回弹 %d", "Failed: no invite %d - same layer %d - unconfirmed %d - bounced %d"), s.t, s.f, s.u, s.b) .. "\n"
        .. string.format(L("我帮别人：弹框 %d 次 · 拉人 %d 次（自动 %d · 手动 %d）· 对方确认到了 %d 次", "Helping: prompts %d - invites %d (auto %d/manual %d) - arrived %d"), s.p, s.a + s.c, s.a, s.c, s.k)
end
-- /gi layer stat：近 7 天 + 存档里全部（最多 14 天）
function ns.LayerStatText()
    return LC.StatTip(LC.Sum(7)) .. "\n" .. LC.StatTip(LC.Sum(), L("近 14 天（存档只留 14 天）", "Last 14 days"))
end
-- 11-13 三个自动行为改完说的那句（1.5.0 内核减肥 11-24：从主插件 Layer.lua 的 AUTO_TEXT 原样搬来，LY.SetAuto 调）
local AUTO_TEXT = {
    autoHelp = function(on) return on and L("换层求助：自动拉（没组队时，不弹框）", "Layer requests: auto-invite when solo") or L("换层求助：每次弹框问我", "Layer requests: ask each time") end,
    autoAccept = function(on) return on and L("会长 / 官员的组队邀请：自动接受", "Leader/officer invites: auto-accept") or L("会长 / 官员的组队邀请：不再自动接受", "Leader/officer invites: manual") end,
    autoLeave = function(on) return on and L("换过去后：自动退队", "After the move: leave the group") or L("换过去后：不自动退队", "After the move: stay in the group") end,
}
function LC.AutoText(key, on) return AUTO_TEXT[key](on) .. L("（右侧『位面』页签 → 设置里也能改）", " (also in the Layers tab -> Settings)") end
-- /gi layer 帮助（11-22 从主插件 Layer.lua 搬来省登录内存）+ /gi layer stat
-- 1.5.0 内核减肥（11-24）：/gi layer 的各个子命令也从主插件 Layer.lua 的 ns.ExtraSlash.layer 原样搬来（主插件只留「不带参数 = 打开位面页」）。
--   sub = 第一个词（小写），rawArg = 后面原样（口令保留大小写），arg = 后面小写
function ns.LayerSlash(sub, rawArg, arg)
    rawArg = rawArg or ""
    arg = arg or rawArg
    local d = LY.DB()
    if sub == "lead" or sub == "join" then
        if rawArg == "" then return ns.LayerSlash() end
        LY.SetGather(rawArg, sub == "lead")
        return ns.Print(sub == "lead" and L("集合频道已建，口令「" .. rawArg .. "」发到群里让会员 /gi layer join " .. rawArg, "Gather channel up; members: /gi layer join " .. rawArg)
            or L("已加入集合频道「" .. rawArg .. "」", "Joined gather channel " .. rawArg))
    elseif sub == "leave" then LY.SetGather(nil); return ns.Print(L("已退出集合频道", "Left gather channel"))
    elseif sub == "accept" and (arg == "on" or arg == "off") then return LY.SetAuto("autoAccept", arg == "on")
    elseif sub == "autohelp" and (arg == "on" or arg == "off") then return LY.SetAuto("autoHelp", arg == "on")
    elseif sub == "autoleave" and (arg == "on" or arg == "off") then return LY.SetAuto("autoLeave", arg == "on")
    elseif sub == "auto" and (arg == "on" or arg == "off") then
        for _, k in ipairs(LY.ASK_KEYS) do LY.SetAuto(k, arg == "on") end
        return
    elseif sub == "helper" and (arg == "on" or arg == "off") then
        d.helper = (arg == "on"); LY.Beat(true)
        return ns.Print(d.helper and L("已打开「帮别人换到我这层」：收到请求会弹提示，点了才邀请", "Helping others hop: on (you click to invite)") or L("已关闭「帮别人换层」", "Helping others hop: off"))
    elseif sub == "pub" and (arg == "on" or arg == "off") then
        LY.SetPub(arg == "on")
        return ns.Print(LY.PubMsg(d.pub))
    elseif sub == "probe" and ns.LayerProbe then return ns.LayerProbe.Toggle()
    elseif sub == "log" then
        return ns.ShowBox(L("换层记录", "Layer log"), L("复制全部发给开发者", "Copy all and send to the developer"), table.concat(d.log or {}, "\n"))
    elseif sub == "off" or sub == "on" then
        d.on = (sub == "on"); LY.SyncPub(); return ns.Print(d.on and L("位面识别已打开", "Layer detection on") or L("位面识别已关闭", "Layer detection off"))
    end
    if sub == "stat" then return ns.Print(ns.LayerStatText()) end
    if sub == "pub" then local a, b = LC.Pub(); return ns.Print(a .. "\n" .. b) end
    -- 文字里写死 /gi，打印时换成实际的命令前缀（少一串拼接；繁体表也能按整句查到）
    local C = (ns.SlashHint or "/gi"):gsub("%%", "%%%%")
    for _, t in ipairs({
        L("位面：/gi layer 打开面板 · /gi layer lead 口令（会长：开服当晚还没公会时建集合频道）· /gi layer join 口令（会员加入）· /gi layer leave · /gi layer helper on|off 帮别人换层 · /gi layer pub on|off 按地图的公共频道 · /gi layer stat 换层成功率 · /gi layerprobe 开服探针",
            "Layers: /gi layer panel · /gi layer lead CODE · /gi layer join CODE · /gi layer leave · /gi layer helper on|off · /gi layer pub on|off · /gi layer stat · /gi layerprobe"),
        -- 11-13 玩家「哪里关😳」：三个自动行为单独一行列清楚（右侧「位面」页签 → 设置 里也能勾）
        L("位面自动行为（第一次碰到时会问你一次）：/gi layer autohelp on|off 会员求助自动拉 · /gi layer accept on|off 会长 / 官员邀请自动接受 · /gi layer autoleave on|off 换过去后自动退队 · /gi layer auto on|off 三个一起；右侧『位面』页签 → 设置里也能改",
            "Layer automation (asked once the first time): /gi layer autohelp on|off · /gi layer accept on|off · /gi layer autoleave on|off · /gi layer auto on|off (all three); also in the Layers tab -> Settings"),
    }) do ns.Print((t:gsub("/gi", C))) end
end

-- 11-23 用户截图冬泉谷「同图其他玩家 0 人」：/gi layer pub（不带 on/off）打印公共频道诊断；位面页 0 人时那行也带第一句（LayerPub.lua LP.EmptyText）
--   备用名换的时间在 LY.pubAlt[-地图]、收到的公共频道心跳条数在 LY.pubAlt.rx（主插件 Layer.lua，不给 LY 加字段）
-- 返回 第一行（频道名 + 已加入几号 / 未加入的原因）, 第二行（备用名 · 收到几条心跳 · 本图几人）
function LC.Pub()
    local w, a, m, t, n, o = LY.PubChannel(), LY.pubAlt, LY.Mine(), now(), 0, 0
    for _, pe in pairs(LY.peers) do if pe.via.pub and t - pe.via.pub <= LY.EXPIRE then if pe.m == m then n = n + 1 else o = o + 1 end end end
    local id, r, i = w and LY.ChanIndex(w), (not LY.DB().pub and 1) or (not LY.ChanReady() and 2) or (not LY.ChanRoom() and 3) or 4, 0
    for x in L("开关关着|刚上线 30 秒内|聊天频道满了|等服务器回话 / 换图 5 秒后再加", "off|just logged in|channels full|waiting"):gmatch("[^|]+") do i = i + 1; if i == r then r = x end end
    return string.format(L("频道 %s：%s", "Channel %s: %s"), tostring(w), id and string.format(L("已加入（%d 号）", "joined (#%d)"), id) or (L("未加入 · ", "not joined - ") .. r)),
        string.format(L("备用名 x%d · 本次登录收到公共频道心跳 %d 条 · 最近 2.5 分钟：本图 %d 人（含公会会员）、别的图 %d 人 · 发送结果 %s", "alt x%d - %d heartbeats - last 2.5 min: %d here (incl. guild), %d elsewhere - send %s"), m and a[m] or 0, a.rx or 0, n, o, tostring(a.res))
end

-- ---------- 位面页：「我想换一层」下面一行额度说明（鼠标悬停看完整规则）----------
-- 11-21 用户「UI，更明显点」：原来两行小字没底色、第二行折行压到下面标题 → 改成带边框的卡片 + 右侧大号剩余次数，块高按三行留足
-- 11-22 卡片里第二块再加一行「近 7 天换层」成功率（细分在鼠标提示里），卡片高 58 → 72、块高 66 → 80
-- 11-22 用户截图「优化UI」：加了成功率一行后左边 4 行字（72 高）压出下边框、压到右下「公会外还能换」→ 加高到 88，
--   右侧改成独立一栏（竖线隔开）：大号次数 + 下面一行小字，都按卡片竖直居中；左边字宽让出这一栏
-- 11-22 用户又截图「UI优化」：「怎么攒」一行太长自动折成两行，成功率那行又压出下边框 → 关掉自动折行（只按 \n 分行），
--   左边固定 1 + 3 行，每行文字缩短到一行装得下
-- 11-22 用户再截图「字多，还错位，不用都展示」：关了折行后 \n 也不换行，后两行被吞、框里空一大块 → 卡片只留两行
--   （剩几次 / 怎么攒），成功率和帮过几次只放鼠标提示；卡片 88 → 56 高
local CARD_W, BOX_H, BOX_IN, COL_W = 596, 64, 56, 118
local BD = { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }
function LC.Tip()
    local _, free, bank, n = LC.Left()
    return table.concat({
        L("互助额度：帮别人换层攒，向公会外的人求换层用", "Help credits: earn by helping, spend outside your guild"),
        string.format(L("· 帮别人拉成一次 +1（别人求你时点「邀请」，或公会会员求助自动拉），最多攒 %d 次，现在 %d；3 天没帮人也没用就清空", "- +1 per pull (max %d, now %d); cleared after 3 idle days"), LC.MAX, bank),
        L("· 只在真被公会外的人拉过去时扣 1；没人拉、被公会会员拉都不扣", "- Charged only when a non-guildie moves you"),
        L("· 开着「自动帮别人」：在线每 10 分钟 +1（攒满就不加）", "- Auto-help ON: +1 every 10 min online (until max)") .. (LC.AhLeft() or ""),
        L("· 每天送的当天用不完不攒", "- Daily free credits don't carry over"),
        L("· 本公会内互相拉：不限、不扣", "- Guildmates: unlimited, free"),
        "|cff88ccff" .. LC.PrioText() .. L("（帮 ≥5 次 = 高：先被拉；没帮过也没开帮忙 = 低：晚 5 秒）", " (5+ = first, none = 5s later)") .. "|r",
        string.format(L("· 你累计帮过别人 %d 次：求助时对方会看到；帮过 5 次一轮自动换人最多请 4 位，20 次 5 位（现在 %d 位）", "- You've helped %d times (shown to helpers); 5+ = up to 4 asks per round, 20+ = 5 (now %d)"), n, LC.ChainMax()),
        L("· 没有额度时：「我想换一层」只找公会会员", "- Out of credits: \"Switch layer\" asks guildmates only"),
        "", LC.StatTip(LC.Sum(7)),   -- 11-22 换层成功率细分（卡片上不再写，只在这里）
    }, "\n") .. (ns.LayerOrb and not ns.LayerOrb.Shown() and ("\n\n" .. ns.LayerOrb.GUIDE()) or "")   -- 11-24 小球默认不显示：引导一句
end
-- 11-24 用户「打开自动帮助，每10分钟加一次，最多次数总数不变」：计时在主插件 LayerHop.lua（存档 cr.s 累计秒数），这里只写规则 / 进度
LC.AH_SEC = 600
-- 12-15 GI-471：「这次登录全自动」（LH.autoAll）也算开着（同小球 O.AutoOn、主插件 LayerHop.lua 的在线计时）
function LC.AhOn() local d = LY.DB(); return d.on and d.helper and (d.autoHelp == true or LH.autoAll) and true or false end
-- 12-15 GI-471 在线满 10 分钟 +1（主插件 LayerHop.lua 计时调）：每次登录第一次 +1、攒满时聊天框各说一句（别的时候不刷屏）
function LC.OnAh(b)
    b = tonumber(b) or 0
    if b >= LC.MAX then
        ns.Print(string.format(L("自动帮别人：在线计时额度攒满 %d 次（公会外换层先用攒下的，用掉一次 10 分钟后补回）", "Auto-help: online credits full (%d) - spent first, refilled 10 min later"), LC.MAX))
    elseif not LC.ahSaid then
        ns.Print(string.format(L("自动帮别人：在线满 10 分钟，公会外换层额度 +1（攒下 %d / %d，之后每 10 分钟 +1）", "Auto-help: 10 min online, +1 credit (%d/%d banked, +1 every 10 min)"), b, LC.MAX))
    end
    LC.ahSaid = true
end
-- 开着时：「再过 N 分钟 +1」/「攒满了」；关着 = nil
function LC.AhLeft()
    if not LC.AhOn() then return nil end
    local c = LC.State()
    if c.b >= LC.MAX then return string.format(L("  （攒满 %d 次了，用掉再接着算）", "  (at max %d - resumes after you spend one)"), LC.MAX) end
    return string.format(L("  （开着：再在线 %d 分钟 +1）", "  (ON: +1 in %d min)"), math.ceil((LC.AH_SEC - (tonumber(c.s) or 0)) / 60))
end
-- 位面页「自动帮别人」按钮的鼠标提示（PageLayer.lua 调；每条单独一行、长的折行，锚在按钮正下方不出屏）
function LC.AhTip(tt)
    tt:AddLine(LC.AhOn() and L("自动帮别人：开", "Auto-help: ON") or L("自动帮别人：关", "Auto-help: OFF"), 1, 0.82, 0)
    tt:AddLine(L("开着：在线每 10 分钟公会外换层额度 +1（最多攒 ", "ON: +1 out-of-guild credit every 10 min online (max ") .. LC.MAX .. L(" 次，攒满不加）", ")"), 0.2, 1, 0.4, true)
    local s = LC.AhLeft()
    if s then tt:AddLine(s, 0.2, 1, 0.4, true) end
    tt:AddLine(L("我没组队时，别人求换层直接邀请（不弹框）", "When solo, invite layer requests without a popup"), 1, 1, 1, true)
    tt:AddLine(L("队伍 / 战斗 / 副本里不拉", "Not while grouped, in combat or in instances"), 1, 1, 1, true)
    tt:AddLine(L("帮拉成一次另外 +1", "+1 more per successful pull"), 1, 1, 1, true)
    tt:AddLine(L("攒满后用额度先扣攒下的，10 分钟后在线补回（每天送的留着）", "When full, banked credits are spent first and refill in 10 min"), 1, 1, 1, true)   -- 12-15 GI-471
end
-- 插一行到「我想换一层」和「XX 的位面」标题之间：标题和公会卡片整体下移 BOX_H（PageLayer.lua 每次刷新从 p.cardsY 往下排）
function LC.Mount(p)
    if not p or rawget(p, "crBox") or not (p.body and p.gHd and p.cardsY) then return end
    local y = p.cardsY + 20   -- PageLayer.lua：gHd 在 y，cardsY = y - 20
    local f = CreateFrame("Frame", nil, p.body, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(CARD_W, BOX_IN)
    f:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y + 2)
    if f.SetBackdrop then pcall(f.SetBackdrop, f, BD) end
    f.bar = f:CreateTexture(nil, "ARTWORK"); f.bar:SetPoint("TOPLEFT", 1, -1); f.bar:SetPoint("BOTTOMLEFT", 1, 1); f.bar:SetWidth(4)
    local tw = CARD_W - COL_W - 24
    f.a = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); f.a:SetPoint("TOPLEFT", 14, -9); f.a:SetWidth(tw); f.a:SetJustifyH("LEFT")
    f.a:SetWordWrap(false)
    f.b = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.b:SetPoint("TOPLEFT", 14, -32); f.b:SetWidth(tw); f.b:SetJustifyH("LEFT")
    f.b:SetWordWrap(false)
    f.sep = f:CreateTexture(nil, "ARTWORK"); f.sep:SetWidth(1); f.sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", -COL_W, -10); f.sep:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -COL_W, 10)
    local cx = -COL_W / 2   -- 右栏中线（相对卡片右边）
    f.n = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"); f.n:SetPoint("CENTER", f, "RIGHT", cx - 8, 7); f.n:SetJustifyH("CENTER")
    f.u = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.u:SetPoint("BOTTOMLEFT", f.n, "BOTTOMRIGHT", 3, 2)
    f.h = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); f.h:SetPoint("TOP", f, "RIGHT", cx, -5); f.h:SetWidth(COL_W - 8); f.h:SetJustifyH("CENTER")
    if f.EnableMouse then f:EnableMouse(true) end
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(LC.Tip(), 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.crBox = f
    p.gHd:ClearAllPoints(); p.gHd:SetPoint("TOPLEFT", p.body, "TOPLEFT", 12, y - BOX_H)
    p.cardsY = p.cardsY - BOX_H
end
-- 三行字（各一行、不折行）：今天还剩几次 / 怎么攒 / 帮过几次（LayerPub.lua 的 LP.Refresh 每次刷新调）
function LC.Lines()
    if LC.Unlimited() then
        return "|cff33ff66" .. (LC.InGI() and L("互助额度：Gearinsight 公会 · 开着帮忙不限次数", "Help credits: Gearinsight guild, helping on - unlimited") or L("互助额度：换层不限次数", "Help credits: unlimited")) .. "|r", LC.PrioText()
    end
    local left, free, bank, n = LC.Left()
    local a
    if left > 0 then
        a = string.format(L("公会外换层额度：还剩 |cffffd100%d|r 次（每天送 %d 次 · 最多攒 %d 次）", "Out-of-guild layer credits: |cffffd100%d|r left (%d free daily - max %d)"), left, LC.FREE, LC.MAX)
    else
        a = "|cffff7766" .. string.format(L("公会外换层额度用完了：只找公会会员，明天再送 %d 次", "No credits: guild only, %d more tomorrow"), LC.FREE) .. "|r"
    end
    -- 12-13 GI-460：Gearinsight 公会但关了帮忙 → 第二行写清楚怎么恢复不限
    if LC.InGI() then return a, "|cffffaa33" .. L("开着「帮别人换层」就不限", "Turn on helping for unlimited") .. "|r · " .. LC.PrioText() end
    -- 11-24 加「开着自动帮别人每 10 分钟 +1」；「每天送的当天不攒」挪进鼠标提示（一行装不下）
    return a, L("|cffffaa33只有帮别人才能攒额度：帮拉成一次 +1|r · 开自动帮人每 10 分钟 +1 · 指这里看规则", "|cffffaa33Only helping earns: +1 per pull|r - auto-help ON: +1 / 10 min - hover for rules")
end
function LC.Paint(p)
    if not p then return end
    LC.Mount(p)
    local f = rawget(p, "crBox")
    if not f then return end
    syncChain()
    local d = LY.DB()
    if not d.on then f:Hide(); return end
    local a, b = LC.Lines()
    f.a:SetText(ns.EnSafe and ns.EnSafe(a) or a)
    f.b:SetText(ns.EnSafe and ns.EnSafe(b) or b)
    -- 右侧大号：剩几次（不限 = 绿，用完 = 红，其余金色）；左边竖条 / 边框同色
    local col, num, unit
    if LC.Unlimited() then col, num, unit = { 0.2, 1, 0.4 }, L("不限", "∞"), ""
    else
        local left = LC.Left()
        col = left > 0 and { 1, 0.82, 0 } or { 1, 0.4, 0.35 }
        num, unit = tostring(left), L("次", "left")
    end
    f.n:SetText(num); f.n:SetTextColor(col[1], col[2], col[3]); f.u:SetText(unit)
    f.h:SetText(L("公会外还能换", "outside guild"))
    f.bar:SetColorTexture(col[1], col[2], col[3], 1)
    f.sep:SetColorTexture(col[1], col[2], col[3], 0.35)
    if f.SetBackdropColor then
        f:SetBackdropColor(col[1] * 0.14, col[2] * 0.14, col[3] * 0.14, 0.92); f:SetBackdropBorderColor(col[1], col[2], col[3], 0.75)
    end
    f:Show()
end

-- 11-23 用户「原则上一个人，在2小时内，只请求一个人邀请一次」：LayerHop 的 askedAt（我请过谁）/ askedBy（谁点名过我）只在内存里，
--   /reload 就清零 → 存进存档 layer.ask = { a = {名字 = 墙钟秒}, b = {…} }，加载时还原、退出 / reload 时写回；过了 REASK 的丢掉
function LC.AskRestore()
    local d = LY.DB(); local s = d.ask
    if type(s) ~= "table" then return end
    local tw, tn = time(), now()
    for k, tb in pairs({ a = LH.askedAt, b = LH.askedBy }) do
        for name, w in pairs(type(s[k]) == "table" and s[k] or {}) do
            local ago = tw - w
            if ago >= 0 and ago < LH.REASK and (tb[name] or -1e9) < tn - ago then tb[name] = tn - ago end
        end
    end
end
function LC.AskSave()
    local d = LY.DB(); local tw, tn = time(), now()
    local s = { a = {}, b = {} }
    for k, tb in pairs({ a = LH.askedAt, b = LH.askedBy }) do
        for name, t in pairs(tb) do if tn - t < LH.REASK then s[k][name] = math.floor(tw - (tn - t)) end end
    end
    d.ask = (next(s.a) or next(s.b)) and s or nil
end
pcall(LC.AskRestore)
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function() pcall(LC.AskSave) end)
end

-- 子插件是位面页第一次刷新时才加载的（PageLayer.lua refreshView 开头）：这时页面已建好、公会卡片还没排 → 现在就插行，这一次刷新就排对
do
    local LG = ns.LayerGuild
    if LG and LG.page then pcall(LC.Mount, LG.page) end
end
