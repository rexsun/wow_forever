-- HOLD（11-13 写、11-28 重做）：副本组队「求组」列表并进集合石（游戏原生「寻求组队」，C_LFGList，按 I 那个）里的地下城队伍。
-- 用户 11-28（求组页截图：黑石塔上层只列 1 条频道消息，「10 分钟内从各频道识别到 28 条组队消息」）：「没拿集合石信息啊」
--   之前没有 = 11-13 写的这个文件一直在 HOLD 分支（feat/forever-lfg-scan-1113），从没合进 master，用户游戏里根本没有。
-- 无限 1.60.1（70790）实测（LfgSolo.lua 头注释同一份）：Search(2) 可用；GetSearchResultInfo 读得到 leaderName / numMembers / age / activityIDs /
--   isDelisted / hasSelf，name / comment 是空串；有 GetSearchResultPlayerInfo / LeaderInfo / MemberCounts；activityIDs 可能整张是保密表（先过 clean）；
--   ⛔ 计时器里搜会被游戏拦 → 只在玩家点击里搜：点「求组」页签 / 点「副本组队」/ 点右侧「组队」页签打开时 / 「刷新」（ns.LfgScan.Search(true)）/ 空态「搜索集合石」
--   暴雪集合石窗口开着不抢它的搜索，只读它的结果；招人页 LfgSolo 刚搜过也不重复搜（结果共用，两边各读各的）
-- 列表：紫色「[集合石]」（单人挂单 =「[集合石·单人]」）+ 副本 + 建议等级 + 人数「3/5人」；第二行 缺什么（读得到 *_REMAINING 才写「缺 T1 奶1」）·
--   队长全名（名 姓-服务器）+ 等级职业（读得到才写）· 挂了多久。「私聊」= 打开对队长的私聊框；「申请」= 同一次点击里 ApplyToGroup（我的职责）
--   + 私聊队长一句（和频道条目一样，10 分钟内他邀请自动进队）；游戏拦了 ApplyToGroup 记 lfgNoApply，以后只私聊。单人挂的给「邀请」
--   同一个队长频道里也喊了 → 只留频道那条，后面挂「[集合石 3/5人]」，「申请」顺带提交集合石申请。下架 / 自己 / 满员 / 非地下城不列
--   「适合我等级」/ 按副本筛选 / 我的职责（读得到还差几个时，我的职责已满不列）同样管集合石；底部统计接一句「集合石 N 条（x 秒前搜的，点刷新再搜）」
-- 挂法：包一层 DC.SeekList（把集合石队伍接在频道消息后面）；DungeonChat.lua 只在求组列表每行画完后调 Decorate、底部统计后面接 Note(P)。
--   这个文件被 HOLD 剔掉 = ns.LfgScan 不存在，求组页和以前一样
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end

local DC, SO = ns.DungeonChat, ns.LfgSolo
if not (DC and SO and SO._api) then return end
local A = SO._api
local fn, tcall, num, str, ACT2DG = A.fn, A.tcall, A.num, A.str, A.ACT2DG
local clean, short = DC._clean, DC.Short
local isMe = DC._isMe or function() return false end
local function now() return (GetTime and GetTime()) or 0 end

local S = { list = {} }
ns.LfgScan = S
ns.LfgListScan = S   -- LfgSolo.Search 认这个名字（这边刚搜过，招人页不重复搜）

S.CAT = 2            -- 集合石「地下城」分类
S.CLICK_GAP = 3      -- 两次搜索最短间隔（秒）
S.KEEP = 600         -- 结果留多久（和频道消息一样 10 分钟；不自动搜，旧了点「刷新」）
S.PURPLE = "|cffcc88ff"
local GOLD, DIM, WHITE = "|cffffd100", "|cff9a9a9a", "|cffffffff"
local ROLES = { "TANK", "HEALER", "DAMAGER" }
local ROLE_S = { TANK = { "T", "T" }, HEALER = { "奶", "H" }, DAMAGER = { "输出", "DPS" } }

local actMax = {}
local function maxOf(act, dn)
    if actMax[act] == nil then
        local a = tcall("GetActivityInfoTable", act)
        actMax[act] = a and num(a.maxNumPlayers) or false
    end
    local m = actMax[act]
    if not m or m <= 0 then m = (dn == "黑石塔上层") and 10 or 5 end
    return m
end

-- ---------- 一条结果 → 求组列表的一项（和频道消息同样的字段 + src = "lfgl"）；第二个返回值 = 这条是不是地下城 ----------
function S.Parse(id, t)
    local r = tcall("GetSearchResultInfo", id)
    if not r then return nil end
    local ids, one = clean(r.activityIDs), clean(r.activityID)
    local acts = ids or (one and { one }) or {}
    if type(acts) ~= "table" then acts = { acts } end
    local dn, act
    for _, x in ipairs(acts) do
        x = num(x)
        if x and ACT2DG[x] then dn, act = ACT2DG[x], x; break end
    end
    if not dn then return nil end
    if clean(r.isDelisted) or clean(r.hasSelf) then return nil, true end
    local di, d
    for i, x in ipairs(DC.Dungeons()) do if x.n == dn then di, d = i, x; break end end
    local leader = str(r.leaderName)
    if not di or not leader or isMe(leader) then return nil, true end
    local rid = num(r.searchResultID) or id
    local e = { src = "lfgl", id = rid, act = act, d = di, author = leader, short = short(leader), t = (t or now()) - (num(r.age) or 0),
        ch = L("集合石", "Group Finder"), roles = {}, text = d.n }
    local n = num(r.numMembers)
    local mc = tcall("GetSearchResultMemberCounts", rid)
    if mc then
        local sum, got = 0, false
        for _, k in ipairs({ "TANK", "HEALER", "DAMAGER", "NOROLE" }) do
            local c = num(mc[k])
            if c then sum, got = sum + c, true end
            local rem = k ~= "NOROLE" and num(mc[k .. "_REMAINING"]) or nil
            if rem then
                e.rem = e.rem or {}
                e.rem[k], e.rolesKnown = rem, true
                if rem > 0 then e.roles[k] = true end
            end
        end
        if n == nil and got then n = sum end
    end
    local max = maxOf(act, dn)
    if n and n >= max then return nil, true end   -- 满了申请不进去
    e.num, e.max, e.lfg = n, n and max or nil, n == 1
    local okM, m = pcall(SO.Member, rid)   -- 队长（第 1 个人）的职业 / 等级，读不到空着
    if okM and m then e.cls, e.clsName, e.lv = m.cls, m.clsName, m.lv end
    return e, true
end

-- 读当前搜索结果。force = 我自己搜的结果回来了（结果里没有地下城也换）
function S.Read(force)
    local g = fn("GetSearchResults")
    if not g then return false end
    local ok, a, b = pcall(g)
    a, b = ok and clean(a) or nil, ok and clean(b) or nil
    local ids = (type(a) == "table" and a) or (type(b) == "table" and b) or nil
    if not ids then return false end
    local out, t, dg, seen = {}, now(), 0, {}
    pcall(function()
        for _, id in ipairs(ids) do
            local okP, e, isDg = pcall(S.Parse, id, t)
            if okP and isDg then dg = dg + 1 end
            if okP and e and not seen[e.short] then seen[e.short] = true; out[#out + 1] = e end
        end
    end)
    -- 暴雪集合石窗口里在搜别的分类（任务 / 自定义）：结果里一个地下城都没有，别把上一轮清空
    if not force and dg == 0 and #ids > 0 then S.stale = nil; return false end
    table.sort(out, function(x, y) return x.t > y.t end)
    S.list, S.readAt, S.stale = out, t, nil
    DC.dirty = true
    return true
end

function S.Entries()
    if S.stale and now() - (S.staleAt or 0) >= 1 then S.Read(false) end
    if not S.readAt or now() - S.readAt > S.KEEP then return {} end
    return S.list
end

-- ---------- 并进求组列表（包 DC.SeekList：频道消息照旧筛，集合石队伍筛完接在后面）----------
function S.Mix(out, all, lv)
    local es = S.Entries()
    local by, used = {}, {}
    for _, e in ipairs(es) do by[e.short] = e end
    for _, p in ipairs(all or {}) do
        if p.src ~= "lfgl" then
            local e = p.short and by[p.short] or nil
            p.lfgl = e   -- 同一个队长频道里也喊了：只留频道那条，挂上集合石这条
            if e then used[e] = true end
        end
    end
    local onlyMine, my = DC.DB().fitLv ~= false, DC.MyRole()
    local cut = { lv = 0, dg = 0, role = 0 }
    for _, e in ipairs(es) do
        if not used[e] then
            local d = DC.Dungeons()[e.d]
            if onlyMine and not DC.FitsLevel(d, tonumber(lv) or 0) then cut.lv = cut.lv + 1
            elseif not DC.DgPass(e) then cut.dg = cut.dg + 1
            elseif e.rolesKnown and not e.lfg and not e.roles[my] then cut.role = cut.role + 1
            else
                e.guild = DC.IsGuild(e.author)
                out[#out + 1] = e
            end
        end
    end
    S.cut = cut
end
local seek0 = DC.SeekList
if type(seek0) == "function" then
    DC.SeekList = function(lv, ...)
        local function after(out, all, ...)
            if type(out) == "table" then pcall(S.Mix, out, all, lv) end
            return out, all, ...
        end
        return after(seek0(lv, ...))
    end
end

-- ---------- 申请（玩家点击里）----------
-- wp = 私聊用哪一条（频道那条挂了集合石时传频道那条）；不传 = 集合石这条
function S.Apply(e, wp)
    if not (e and e.author) then return false end
    local native, why = false, nil
    local f = fn("ApplyToGroup")
    if DC.DB().lfgNoApply then why = L("游戏不让插件提交集合石申请", "the game blocks addon applications")
    elseif not f then why = L("客户端没有申请接口", "no apply API")
    else
        local role = DC.MyRole()
        local tk, hl, dd = role == "TANK", role == "HEALER", role == "DAMAGER"
        S.applyAt, S.applyBlocked = now(), nil
        local ok, r = pcall(f, e.id, tk, hl, dd)                    -- (编号, 坦, 治, 输出)
        if not ok then ok, r = pcall(f, e.id, "", tk, hl, dd) end   -- 老写法 (编号, 留言, 坦, 治, 输出)
        native = ok and r ~= false and not S.applyBlocked
        if not native then why = S.applyBlocked and L("被游戏拦下了", "blocked by the game") or L("游戏没接受", "rejected") end
    end
    local wok = DC.Apply(wp or e)   -- 私聊队长 + 他 10 分钟内邀请自动进队（DC.Apply 自己说一行）
    if ns.Print then
        if native then
            ns.Print(L("集合石申请已提交（职责：", "Group Finder application sent (role: ") .. DC.RoleName(DC.MyRole()) .. L("）", ")"))
        else
            ns.Print(L("集合石申请没提交（", "Group Finder application not sent (") .. tostring(why) .. L("）", ")")
                .. (wok and L("，已私聊队长申请", "; whispered the leader instead") or ""))
        end
    end
    return native or wok
end

-- ---------- 搜索：只在玩家点击里（click 必须是 true）----------
local function visible(f)
    if not f then return false end
    local v = f.IsVisible and f:IsVisible()
    if v == nil then v = f.IsShown and f:IsShown() end
    return v and true or false
end
function S.Search(click)
    local f = fn("Search")
    if not f then S.last = L("这个客户端没有集合石接口", "this client has no Group Finder API"); return false, "noapi" end
    if click ~= true then return false, "noclick" end
    if SO.BlizzOpen() then return false, "blizz" end
    local t = now()
    if S.searchAt and t - S.searchAt < S.CLICK_GAP then return false, "gap" end
    local other = tonumber(rawget(SO, "searchAt"))
    if other and t - other < S.CLICK_GAP then return false, "shared" end   -- 招人页刚搜过：结果回来这边也读
    S.tryAt, S.pending, S.last = t, true, nil
    local ok, err = pcall(f, S.CAT)   -- 被拦时 ADDON_ACTION_BLOCKED 在这一下里就来了（事件里写 S.last）
    S.searchAt = t
    if not ok then
        S.pending = nil
        S.last = L("集合石搜索失败：", "Group Finder search failed: ") .. tostring(err):sub(1, 80)
        return false, "err"
    end
    return S.last == nil
end
-- 打开求组页（点击里）：求组页真看得见才搜
function S.Kick()
    local P = DC.panel
    if DC.view == "seek" and P and visible(P) then pcall(S.Search, true) end
end

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
local function refresh()
    if DC.panel and DC.panel.IsShown and DC.panel:IsShown() and DC.view == "seek" then DC.dirty = false; pcall(DC.Render) end
end
ev:SetScript("OnEvent", function(_, e, a1)
    if e == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
        local mine = S.pending
        S.pending = nil
        if S.Read(mine) then refresh() end
    elseif e == "LFG_LIST_SEARCH_RESULT_UPDATED" then
        if not S.stale then S.stale, S.staleAt = true, now() end   -- 一次来几十个：只记脏，下次重画时重读（下架的就没了）
    elseif e == "LFG_LIST_SEARCH_FAILED" then
        if S.pending then
            S.pending = nil
            S.last = L("集合石搜索失败：", "Group Finder search failed: ") .. tostring(clean(a1) or "?")
        end
    elseif e == "ADDON_ACTION_BLOCKED" or e == "ADDON_ACTION_FORBIDDEN" then
        if not tostring(clean(a1) or ""):find("GearInsight_Forever", 1, true) then return end
        local t = now()
        if S.applyAt and t - S.applyAt < 3 then
            S.applyBlocked = true
            DC.DB().lfgNoApply = true   -- 以后点「申请」只私聊
        elseif S.tryAt and t - S.tryAt < 3 then
            S.pending = nil
            S.last = L("集合石搜索被游戏拦下了，点「刷新」再试", "Group Finder search was blocked; click Refresh")
        end
    end
end)
-- ⛔ GI-499：不注册受限事件 ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN
for _, e in ipairs({ "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_RESULT_UPDATED", "LFG_LIST_SEARCH_FAILED" }) do pcall(ev.RegisterEvent, ev, e) end
S._event = ev:GetScript("OnEvent")   -- 测试用

-- ---------- 打开求组页时搜一次：「求组」页签 /「副本组队」按钮 / 右侧「组队」页签（都是玩家点击）----------
function S.HookPanel()
    local P = DC.panel
    if not P or rawget(P, "_lfgsHooked") then return end
    rawset(P, "_lfgsHooked", true)
    local vs = rawget(P, "vSeek")
    if vs and vs.HookScript then vs:HookScript("OnClick", S.Kick) end
    local d = ns.QM and ns.QM.drawer
    local mb = d and rawget(d, "modeBtns")
    local b = mb and mb.dungeon
    if b and b.HookScript then
        b:HookScript("OnClick", S.Kick)
        if b.IsMouseOver and b:IsMouseOver() then S.Kick() end   -- 第一次点「副本组队」时面板才建：这一下点击里也搜
    end
end
local build0 = ns.BuildDungeonPanel
if type(build0) == "function" then
    ns.BuildDungeonPanel = function(...)
        local function after(...) pcall(S.HookPanel); return ... end
        return after(build0(...))
    end
end
local QM = ns.QM
if QM and type(QM.TabClick) == "function" then
    local tc0 = QM.TabClick
    QM.TabClick = function(...)
        local function after(...) S.Kick(); return ... end
        return after(tc0(...))
    end
end
-- 11-28 1.6.2 搬进按需子插件：加载时求组页多半已经建好了 → 直接挂（BuildDungeonPanel 的包装只管以后重建）
if DC.panel then pcall(S.HookPanel) end

-- ---------- 列表里的样子（DungeonChat.lua renderSeek 每行画完后调 Decorate）----------
function S.CountText(e)
    if not (e and e.num and e.max) then return "" end
    return string.format(L("%d/%d人", "%d/%d"), e.num, e.max)
end
function S.MergedTag(e)
    local c = S.CountText(e)
    return S.PURPLE .. "[" .. L("集合石", "LFG") .. (c ~= "" and (" " .. c) or "") .. "]|r"
end
local function agoText(t)
    local s = math.max(0, math.floor(now() - (t or now())))
    if s < 60 then return string.format(L("挂了 %d 秒", "listed %ds ago"), s) end
    if s < 3600 then return string.format(L("挂了 %d 分钟", "listed %dm ago"), math.floor(s / 60)) end
    return string.format(L("挂了 %d 小时", "listed %dh ago"), math.floor(s / 3600))
end
-- 「缺 T1 奶1」（读得到还差几个才写）/ 单人找队 / 读不到
function S.NeedText(e)
    if e.lfg then return L("单人找队", "Solo, looking for group") end
    if not e.rolesKnown then return L("集合石不显示缺什么", "roles not shown") end
    local parts = {}
    for _, r in ipairs(ROLES) do
        local n = e.rem and e.rem[r]
        if n and n > 0 then parts[#parts + 1] = L(ROLE_S[r][1], ROLE_S[r][2]) .. n end
    end
    if #parts == 0 then return L("职责都齐了", "roles filled") end
    return L("缺 ", "need ") .. table.concat(parts, " ")
end
-- 队长：全名（名 姓-服务器，按职业上色）+ 等级 + 职业
function S.WhoText(e)
    local col = e.cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.cls]
    local hex = col and (col.colorStr or (col.r and string.format("ff%02x%02x%02x", col.r * 255, col.g * 255, col.b * 255))) or nil
    local s = hex and ("|c" .. hex .. e.author .. "|r") or e.author
    if e.lv then s = s .. " " .. string.format(L("%d级", "Lv%d"), e.lv) end
    if e.clsName then s = s .. " " .. e.clsName end
    return s
end
function S.FillRow(r, e, d)
    local c = S.CountText(e)
    r.t:SetText(S.PURPLE .. (e.lfg and L("[集合石·单人]", "[LFG solo]") or L("[集合石]", "[Group Finder]")) .. "|r " .. GOLD .. d.n .. "|r  "
        .. DIM .. string.format(L("建议 %d-%d 级", "Lv %d-%d"), d.lo, d.hi) .. "|r" .. (c ~= "" and ("  " .. WHITE .. c .. "|r") or ""))
    r.s:SetText(S.NeedText(e) .. "  ·  " .. L("队长 ", "Leader ") .. S.WhoText(e) .. (e.guild and (" " .. DC.GuildTag()) or "") .. "  ·  " .. agoText(e.t))
    local tip = { S.PURPLE .. L("集合石（按 I 的寻求组队）", "Group Finder (the I window)") .. "|r", L("队长：", "Leader: ") .. e.author }
    if c ~= "" then tip[#tip + 1] = L("人数：", "Members: ") .. c end
    if e.guild then tip[#tip + 1] = DC.GuildTip() end
    tip[#tip + 1] = DIM .. (e.lfg and L("他一个人挂在集合石里找队：点「邀请」拉他进你的队", "Solo listing: Invite pulls them into your group")
        or L("「申请」= 在集合石里提交申请（带你的职责）+ 私聊队长一句；10 分钟内他邀请你会自动进队",
            "Apply = Group Finder application (your role) + a whisper to the leader; their invite within 10 min is auto-accepted")) .. "|r"
    r.tip = tip
    r.w:SetScript("OnClick", function() DC.Tell(e.author) end)
    if e.lfg then
        r.b:SetText(L("邀请", "Invite")); r.b:SetEnabled(true)
        r.b:SetScript("OnClick", function() DC.Invite(e.author) end)
    else
        local applied = DC.Applied(e.author)
        r.b:SetText(applied and L("已申请", "Applied") or L("申请", "Apply")); r.b:SetEnabled(not applied)
        r.b:SetScript("OnClick", function() S.Apply(e); DC.Render() end)
    end
end
-- r = 求组列表一行（r.t 标题 / r.s 第二行 / r.b 右按钮 / r.w 私聊 / r.tip），p = 这行的条目，d = GI 副本
function S.Decorate(r, p, d)
    if p.src == "lfgl" then return S.FillRow(r, p, d) end
    local e = p.lfgl
    if not e then return end
    r.t:SetText(tostring(r.t:GetText() or "") .. "  " .. S.MergedTag(e))
    if type(r.tip) == "table" then r.tip[#r.tip + 1] = S.MergedTag(e) .. " " .. L("他在集合石里也挂了这队", "also listed in Group Finder") end
    if not p.lfg and not e.lfg then
        r.b:SetScript("OnClick", function() S.Apply(e, p); DC.Render() end)   -- 顺带提交集合石申请（私聊只发频道那条的一句）
    end
end

-- ---------- 底部统计后面那半句 + 空态「搜索集合石」（DungeonChat.lua renderSeek 最后调，P = 求组页）----------
local function placeBtn(P)
    if type(P) ~= "table" or not P.empty then return end
    local b = rawget(P, "lfgsBtn")
    if not b then
        b = ns.Button(P, L("搜索集合石", "Search Group Finder"), 96, 22, function() S.Search(true); DC.Render() end)
        b:SetPoint("TOPLEFT", P.empty, "BOTTOMLEFT", 0, -8)
        rawset(P, "lfgsBtn", b)
    end
    b:SetShown(P.empty:IsShown() and true or false)
end
function S.Note(P)
    pcall(placeBtn, P)
    if S.pending then return L("；集合石搜索中…", "; searching Group Finder...") end
    if S.last then return "；" .. S.last end
    if not S.readAt then
        if SO.BlizzOpen() then return L("；暴雪集合石窗口开着，读它的结果", "; reading the open Group Finder window") end
        return L("；集合石还没搜（点「求组」或「刷新」搜一次）", "; Group Finder not searched yet (click Find group or Refresh)")
    end
    local s = math.max(0, math.floor(now() - S.readAt))
    local ago = s < 60 and string.format(L("%d 秒", "%ds"), s) or string.format(L("%d 分钟", "%dm"), math.floor(s / 60))
    local out = string.format(L("；集合石 %d 条（%s前搜的，点刷新再搜）", "; Group Finder %d (searched %s ago, click Refresh to search again)"), #S.Entries(), ago)
    local c = S.cut or {}
    local n = (c.lv or 0) + (c.dg or 0) + (c.role or 0)
    if n > 0 then
        out = out .. string.format(L("，其中 %d 条不合（等级 %d / 副本 %d / 职责已满 %d）", ", %d filtered (level %d / dungeon %d / role filled %d)"),
            n, c.lv or 0, c.dg or 0, c.role or 0)
    end
    return out
end
