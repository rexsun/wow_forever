-- HOLD（11-13）：副本组队「招人」顺带挂集合石（游戏原生「寻求组队」预创建队伍，C_LFGList，按 I 那个）。
-- 用户（招人页截图：诺莫瑞根 建议 29-38 级 …「一键发到勾选的频道」）：「能自动挂集合石吗」。
-- 证据：
--   · 10-16 Beta 70374 /gi lfgprobe 存档：C_LFGList 88 个函数（正式服那套 CreateListing / UpdateListing / RemoveListing / GetActiveEntryInfo …）；
--     按钮里 CreateListing({activityIDs={1064}, isAutoAccept=false, newPlayerFriendly=false}) → ok true + LFG_LIST_ACTIVE_ENTRY_UPDATE true，
--     RemoveListing ok，没有 ADDON_ACTION_BLOCKED；旧原生版 GroupLFG 也挂成功过（存档 lfg.lastPublish = 领主大厅 1984）。
--     计时器里调 CreateListing 没测过 → ⛔ 只在「一键发到勾选的频道」那次点击里调（硬件事件），不后台定时挂。
--   · 标题 / 留言是暴雪自己的输入框（有 ClearCreationTextFields / CopyActiveEntryInfoToCreationFields，没有 SetComment），插件写不进去；
--     集合石也没有「等级范围」「需要什么职责」这两项 → 集合石上只挂副本（别人看到的是副本 + 队长 + 队伍现有职业），
--     喊话文案 / 等级 / 缺什么照常发频道。/gi lfgprobe ⑥ 会测「带说明字段挂单」游戏收不收。
--   · 副本 → 活动编号：DB2 GroupFinderActivity（1.60.1.70790，分类 2 = 地下城）；游戏里能挂的以 GetAvailableActivities(2) 为准
--     （怒焰裂谷 798 只有部落能挂）。GI 有、集合石没有的 5 个：沉没之城 / 克罗多克要塞 / 奥卡兹监狱 / 塑造者之台 / 黑喉要塞 → 跳过，聊天框说一句。
-- 开关：DC.DB().rec.lfgList（nil = 开，false = 关）= 招人页「发到」那排最后一个「集合石」；挂着时它写「集合石·已挂」，「复制到聊天群」右边出「下架」。
-- 满 5 人自动下架（只在我挂着时注册 GROUP_ROSTER_UPDATE）。失败（不是队长 / 战斗中 / 被拦 / 游戏没收）不弹错，聊天框一行说原因。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end

local DC = ns.DungeonChat
if not DC then return end
local clean = DC._clean or function(v) return v end
local function now() return (GetTime and GetTime()) or 0 end

local A = { mine = false }
ns.LfgListAuto = A

A.CAT = 2          -- 集合石「地下城」分类
A.FULL = 5
function A.Full() return DC.GroupMax and DC.GroupMax() or A.FULL end   -- 11-29 黑石塔上层 10 人
-- GI 副本名（ns.Data.leveling.dungeons 的 n）→ 集合石活动编号（GroupFinderActivity 1.60.1.70790）；分区的副本挂全部分区
A.ACTS = {
    ["怒焰裂谷"] = { 798 }, ["领主大厅"] = { 1984 }, ["洛丹伦废墟"] = { 1982 }, ["哀嚎洞穴"] = { 796 }, ["死亡矿井"] = { 799 },
    ["影牙城堡"] = { 800 }, ["黑暗深渊"] = { 801 }, ["暴风城监狱"] = { 802 }, ["挖掘场"] = { 1981 },
    ["血色修道院"] = { 805, 829, 827, 828 }, ["达拉然城"] = { 1983 }, ["诺莫瑞根"] = { 803 }, ["剃刀沼泽"] = { 804 },
    ["剃刀高地"] = { 806 }, ["奥达曼"] = { 807 }, ["祖尔法拉克"] = { 808 }, ["玛拉顿"] = { 809 }, ["沉没的神庙"] = { 810 },
    ["黑石深渊"] = { 811 }, ["厄运之槌"] = { 813, 814, 815 }, ["黑石塔下层"] = { 812 }, ["黑石塔上层"] = { 837 },
    ["通灵学院"] = { 797 }, ["斯坦索姆"] = { 816, 1603 },
}

local function api() return type(C_LFGList) == "table" and C_LFGList or nil end
local function fn(name)
    local t = api()
    local f = t and t[name]
    return type(f) == "function" and f or nil
end
local function say(msg) if msg and ns.Print then ns.Print(msg) end end
local function refresh() if DC.Render then pcall(DC.Render) end end

function A.On() return DC.DB().rec.lfgList ~= false end
function A.Toggle()
    local r = DC.DB().rec
    if r.lfgList == false then r.lfgList = nil else r.lfgList = false end
end

-- 游戏里地下城分类现在能挂哪些（读不到 = nil，按上面的表走）
local function available()
    local f = fn("GetAvailableActivities")
    if not f then return nil end
    local ok, list = pcall(f, A.CAT)
    if not ok or type(list) ~= "table" or #list == 0 then return nil end
    local s = {}
    for _, id in ipairs(list) do
        local v = tonumber(clean(id))
        if v then s[v] = true end
    end
    return s
end

function A.ActName(id)
    local f = fn("GetActivityInfoTable")
    if f then
        local ok, a = pcall(f, id)
        if ok and type(a) == "table" then
            local n = clean(a.fullName) or clean(a.shortName)
            if type(n) == "string" and n ~= "" then return n end
        end
    end
    f = fn("GetActivityFullName")
    if f then
        local ok, n = pcall(f, id)
        n = ok and clean(n) or nil
        if type(n) == "string" and n ~= "" then return n end
    end
    for dn, ids in pairs(A.ACTS) do
        for _, x in ipairs(ids) do if x == id then return dn end end
    end
    return "#" .. tostring(id)
end

-- 副本名 → 这次要挂的活动编号（游戏说挂不了的去掉；表里没有的按游戏里的活动名开头找）
function A.ActsFor(name)
    local out = {}
    if type(name) ~= "string" or name == "" then return out end
    local av = available()
    for _, id in ipairs(A.ACTS[name] or {}) do
        if not av or av[id] then out[#out + 1] = id end
    end
    if #out == 0 and av and not A.ACTS[name] then
        local ids = {}
        for id in pairs(av) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local n = A.ActName(id)
            if n:sub(1, #name) == name then out[#out + 1] = id end
        end
    end
    return out
end

local function joinNames(acts)
    local names = {}
    for _, id in ipairs(acts or {}) do names[#names + 1] = A.ActName(id) end
    return table.concat(names, L("、", ", "))
end

-- 现在挂着的（不管是不是插件挂的）：{ acts, name }；没挂 = nil
function A.Active()
    local has = fn("HasActiveEntryInfo")
    if has then
        local ok, v = pcall(has)
        if ok and not clean(v) then return nil end
    end
    local g = fn("GetActiveEntryInfo")
    if not g then return nil end
    local ok, e = pcall(g)
    if not ok or type(e) ~= "table" then
        if has then return { acts = {}, name = "?" } end
        return nil
    end
    local acts = e.activityIDs or (e.activityID and { e.activityID }) or {}
    return { acts = acts, name = joinNames(acts) }
end

function A.Status()
    local act = A.Active()
    return { listed = act ~= nil, name = act and act.name or nil, mine = A.mine, on = A.On(), last = A.last }
end

local function bool(f, ...)
    if not f then return false end
    local ok, v = pcall(f, ...)
    return ok and clean(v) and true or false
end
local function inGroup() return bool(IsInGroup) or DC.PartyCount() > 1 end
local function isLeader()
    if not inGroup() or not UnitIsGroupLeader then return true end
    return bool(UnitIsGroupLeader, "player")
end
A._isLeader = isLeader

-- 现在挂不了的原因（能挂 = nil）
function A.Blocker()
    if not fn("CreateListing") then return L("这个客户端没有集合石接口", "This client has no Group Finder API") end
    if bool(InCombatLockdown) then return L("战斗中挂不了集合石，脱战后再点一次", "Can't list in combat; click again after combat") end
    if bool(IsInRaid) and A.Full() <= 5 then return L("团队里不挂 5 人本集合石", "Not listing a 5-player dungeon from a raid") end
    if not isLeader() then return L("你不是队长，集合石只有队长能挂", "Only the party leader can list in Group Finder") end
    if DC.PartyCount() >= A.Full() then return L("队伍已满，不挂集合石", "Party is full; not listing") end
    return nil
end

local ev = CreateFrame("Frame")
A._ev = ev
local function reg(e) pcall(ev.RegisterEvent, ev, e) end
local function unreg(e) pcall(ev.UnregisterEvent, ev, e) end
-- 满 5 人自动下架：只在插件挂着时听队伍变化
function A.SyncRoster()
    if A.mine then reg("GROUP_ROSTER_UPDATE") else unreg("GROUP_ROSTER_UPDATE") end
    A.rosterOn = A.mine and true or false
end

-- 挂 / 更新。d = DC.RecDungeon()；返回 ok, 聊天框那一行（不带「只发了频道」）
function A.Publish(d)
    local why = A.Blocker()
    if why then A.last = why; return false, why end
    local name = d and d.n or "?"
    local acts = A.ActsFor(name)
    if #acts == 0 then
        why = string.format(A.ACTS[name] and L("%s：你这个阵营在集合石里挂不了这个副本", "%s: your faction can't list this dungeon in Group Finder")
            or L("%s……集合石里没有这个副本", "%s... this dungeon isn't in Group Finder"), name)
        A.last = why
        return false, why
    end
    local act = A.Active()
    local fname = act and "UpdateListing" or "CreateListing"
    local f = fn(fname)
    if not f then
        A.last = L("这个客户端没有集合石接口", "This client has no Group Finder API")
        return false, A.last
    end
    -- 11-30 实测：带 comment 字段挂单游戏照收但说明丢掉（读回空）；往暴雪 EntryCreation 写又会污染（GuildInsight Compat.lua 10-09）
    --   无限的寻求组队也没有自由说明框（只有游戏风格选项，挂上后不能编辑，用户 11-30 实测）→ 集合石上只挂副本
    local data = { activityIDs = acts, isAutoAccept = false, newPlayerFriendly = false }
    A.tryAt, A.blocked, A.inPublish = now(), nil, true
    local ok, r = pcall(f, data)
    if (not ok or r == false) and #acts > 1 and not A.blocked then   -- 几个分区一起挂游戏不收：只挂第一个
        data.activityIDs = { acts[1] }
        ok, r = pcall(f, data)
    end
    A.inPublish = nil
    if A.blocked then
        A.last = L("集合石被游戏拦下了（要亲手点按钮才能挂）", "Group Finder blocked the addon")
        return false, A.last
    end
    if ok and r ~= false then
        A.mine, A.mineActs, A.mineName, A.last = true, data.activityIDs, name, nil
        A.SyncRoster()
        if act then return true, string.format(L("集合石已更新：%s", "Group Finder listing updated: %s"), name) end
        return true, string.format(L("集合石已挂上：%s（别人按 I 打开寻求组队就能看到）", "Listed in Group Finder: %s (others see it under I)"), name)
    end
    A.last = ok and L("集合石没挂上：游戏没接受", "Group Finder rejected the listing")
        or (L("集合石没挂上：", "Group Finder listing failed: ") .. tostring(r):sub(1, 80))
    return false, A.last
end

-- 「一键发到勾选的频道」那次点击里调（DungeonChat.lua 挂钩）。n = 这次发出去的频道数。
-- 返回 true = 开关开着、集合石这边处理过了（挂上 / 更新 / 说了原因）；开关关着返回 false（DungeonChat 照旧提示）
function A.OnSend(n)
    if not A.On() then return false end
    local ok, msg = A.Publish(DC.RecDungeon())
    if not ok and (n or 0) > 0 then msg = msg .. L("，只发了频道", "; sent to chat channels only") end
    say(msg)
    refresh()
    return true, ok
end

function A.Remove()
    local f = fn("RemoveListing")
    if not f then return false end
    local ok, r = pcall(f)
    ok = ok and r ~= false
    if ok then A.mine = false; A.SyncRoster() end
    return ok
end

function A.OnRoster()
    if not A.mine then return end
    if not A.Active() then A.mine = false; A.SyncRoster(); return end
    if DC.PartyCount() >= A.Full() and A.Remove() then
        say(L("队伍满员，集合石已自动下架", "Party full - Group Finder listing removed"))
    end
end

local function mineAddon(a1) return tostring(a1 or ""):find("GearInsight_Forever", 1, true) ~= nil end
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if e == "GROUP_ROSTER_UPDATE" then
        A.OnRoster()
    elseif e == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        if A.mine and not A.Active() then A.mine = false; A.SyncRoster() end
    elseif e == "ADDON_ACTION_BLOCKED" or e == "ADDON_ACTION_FORBIDDEN" then
        local recent = A.tryAt and now() - A.tryAt < 3
        if not (recent and mineAddon(a1)) then return end
        local later = not A.inPublish
        A.blocked, A.mine = true, false
        A.last = L("集合石被游戏拦下了（要亲手点按钮才能挂）", "Group Finder blocked the addon")
        A.SyncRoster()
        if later then say(A.last) end   -- 调用当时就拦下的 Publish 自己会说，这里只补「事后才拦」的
    elseif e == "LFG_LIST_ENTRY_CREATION_FAILED" then
        if not (A.tryAt and now() - A.tryAt < 10) then return end
        A.mine = false
        A.last = L("集合石没挂上：游戏没接受这条队伍", "Group Finder rejected the listing")
        A.SyncRoster()
        if not ns.GroupLFG then say(A.last) end   -- 旧原生版（HOLD）载入时它也会说一句，别说两遍
    else
        return
    end
    refresh()
end)
-- ⛔ GI-499：不注册受限事件 ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN（12.0 注册即报错）
for _, e in ipairs({ "LFG_LIST_ACTIVE_ENTRY_UPDATE", "LFG_LIST_ENTRY_CREATION_FAILED" }) do reg(e) end

-- ---------- 招人页上的两个控件（首次进招人页才编译，省 _GroupUI 内存）----------
local uiSrc = [=[
local A,DC,ns,L,say,refresh=...
local function sel(b,on) if ns.SegSelect and rawget(b,"_segFs") then ns.SegSelect(b,on) end end
local function tip(self)
 GameTooltip:SetOwner(self,"ANCHOR_TOP")
 GameTooltip:AddLine(L("集合石（按 I 的寻求组队）","Group Finder (the I window)"),1,0.82,0)
 GameTooltip:AddLine(L("勾上后点「一键发到勾选的频道」，同时把这个副本挂进集合石；队伍满 5 人自动下架。只有队长能挂，战斗中挂不了。","When ticked, Send also lists this dungeon in Group Finder; removed automatically at 5 players. Leader only, not in combat."),1,1,1,true)
 GameTooltip:AddLine(L("集合石上只有副本名：喊话文字、等级范围、缺什么职责游戏不让插件写进去，照常发到频道。","Group Finder only shows the dungeon: the shout text, level range and roles can't be set by addons and still go to chat."),0.7,0.7,0.7,true)
 local st=A.Status()
 if st.listed then GameTooltip:AddLine(L("现在挂着：","Listed now: ")..tostring(st.name),0.25,1,0.25,true)
 elseif st.last then GameTooltip:AddLine(L("上次：","Last time: ")..tostring(st.last),1,0.5,0.3,true) end
 GameTooltip:Show()
end
return function(P,x,y)
 local b=rawget(P,"lfgChip")
 if not b then
  b=(ns.SegButton or ns.Button)(P.chanBox,"",96,22,function() A.Toggle();refresh() end)
  b:SetScript("OnEnter",tip);b:SetScript("OnLeave",function() GameTooltip:Hide() end)
  rawset(P,"lfgChip",b)
 end
 local st=A.Status()
 b:SetText(st.listed and L("集合石·已挂","LFG: listed") or L("集合石","Group Finder"))
 sel(b,st.on)
 if x==0 and y==0 and #DC.Channels()==0 then x=120 end
 if x+100>(P.w or 380)-24 then x,y=0,y-26 end
 b:ClearAllPoints();b:SetPoint("TOPLEFT",x,y);b:Show()
 x=x+100
 local off,copy=rawget(P,"lfgOff"),rawget(P,"copy")
 if not off and copy then
  off=ns.Button(rawget(P,"lower") or P,L("下架","Delist"),40,26,function()
   if A.Remove() then say(L("集合石已下架","Group Finder listing removed"))
   else say(L("集合石下架失败（只有队长能下架）","Couldn't remove the listing (leader only)")) end
   refresh()
  end)
  off:SetPoint("LEFT",copy,"RIGHT",4,0);rawset(P,"lfgOff",off)
 end
 if off then off:SetShown(st.listed) end
 return x,y
end
]=]
local mkPlace
function A.Place(P, x, y)
    if not mkPlace then
        local fn = uiSrc and (loadstring or load)(uiSrc, "=LfgListAutoUI")
        uiSrc = nil
        if fn then mkPlace = fn(A, DC, ns, L, say, refresh) end
    end
    if mkPlace then return mkPlace(P, x, y) end
    return x, y
end
