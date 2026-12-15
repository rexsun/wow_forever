-- HOLD：右侧「公会」下第三个子页签「找团」（11-29 用户「GearInsight（无限）公会页签下增加找团选项，带用户信息上传到网站、绑定人物，
--   须小程序手机号验证注册后才能投递简历」「公会招募和 RAID 团招募是两个独立板块」）。
-- 插件这边只做一件事：把「我自己」的角色信息打成 GIFP1 串（Report.lua 的 ns.Report.Build / Encode，资讯子插件按需加载），
--   加可选键 rs（期望职责，如 "tank,heal"），拼成 https://gearinsight.app/wow/forever/raid/seek#<串>，弹复制框。
--   认领 / 绑定人物 / 手机号验证 / 投递都在网站和小程序上做（插件不联网、不发言）。
-- ⛔ 只导出玩家自己：Report 的 pa（队友职业等级）/ qm（附近组队人数）/ gu 里的公会人数分布去掉，公会只留名字和是否会长
-- ⛔ 不显示任何他人数据 / 评价 / 处罚；不自动发言；无付费 / 会员字样
-- 不在包里（HOLD 剔除）时 GuildHome.lua 看不到 ns.GuildRaid → 没有这个子页签，行为和原来一样
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = ns.L

local GR = {}
ns.GuildRaid = GR

-- 12-02 用户「国服默认用 .cn 不要 .app」：中文客户端走 .cn
GR.BASE = (ns.zh and "https://gearinsight.cn" or "https://gearinsight.app") .. "/wow/forever/raid/seek#"
-- 12-02 用户「把报名链接放到插件内，直接带信息」：报名链接走中转页 —— 公会开了「团本活动排团调研」就直接打开调研页并自动读这条链接，没开就去找团页
GR.JOIN = (ns.zh and "https://gearinsight.cn" or "https://gearinsight.app") .. "/wow/forever/join#"
-- 12-03 用户「第二个按钮改成刷新快照」：同一条串走 /wow/forever/refresh，网站登录后逐部位对比、确认后刷新装备快照
GR.REFRESH = (ns.zh and "https://gearinsight.cn" or "https://gearinsight.app") .. "/wow/forever/refresh#"
local DW = 430
GR.ROLES = { { "tank", L("坦克", "Tank") }, { "heal", L("治疗", "Healer") }, { "dps", L("输出", "DPS") } }
-- 经典三系天赋的顺序：点数最多的那一系 → 职责（没列的职业只能输出）
local TREE = { WARRIOR = { "dps", "dps", "tank" }, PALADIN = { "heal", "tank", "dps" }, PRIEST = { "heal", "heal", "dps" },
    DRUID = { "dps", "tank", "heal" }, SHAMAN = { "dps", "dps", "heal" } }

local function try(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if r[1] then return unpack(r, 2) end
end

-- 12-15 用户截图「报名活动」弹框：45 级圣骑士显示「当前天赋：未加点（0/0/0）」→《无限》天赋走 C_Traits，经典 GetTalentTabInfo 读到 0。
--   先按插件自己的配点码（ns.CurrentTalentCode → ns.ParseTalentCode，同天赋页 / 小程序）算每系点数，读不到再退回经典接口
-- → { 系1点数, 系2, 系3 }, { 系名… }（系名可能缺）
function GR.TreePts()
    local pts, names = { 0, 0, 0 }, {}
    local code = ns.CurrentTalentCode and select(2, pcall(ns.CurrentTalentCode))
    local plan = type(code) == "string" and ns.ParseTalentCode and ns.ParseTalentCode(code)
    if type(plan) == "table" and (plan.total or 0) > 0 then
        local trees = ns.TalentTrees and ns.TalentTrees(plan.cls)
        for ti, row in ipairs(plan.pts) do
            local n = 0
            for _, v in ipairs(row) do n = n + v end
            pts[ti] = n
            local tr = trees and trees[ti]
            if tr then names[ti] = ns.L(tr.c, tr.n) end
        end
        return pts, names
    end
    for i = 1, 3 do
        local r = { try(GetTalentTabInfo, i) }
        pts[i] = tonumber(r[3]) or tonumber(r[5]) or 0   -- 经典客户端第 3 个返回值是已投点数（新版接口在第 5 个）
        names[i] = (type(r[1]) == "string" and r[1]) or (type(r[2]) == "string" and r[2]) or nil
    end
    return pts, names
end
-- 按当前天赋推断职责（一个）
function GR.Guess()
    local _, cls = try(UnitClass, "player")
    local t = type(cls) == "string" and TREE[cls] or nil
    if not t then return "dps" end
    local best, bi = 0, nil
    local pts = GR.TreePts()
    for i = 1, 3 do
        if pts[i] > best then best, bi = pts[i], i end
    end
    if not bi then return cls == "PRIEST" and "heal" or "dps" end
    return t[bi]
end

-- 选中的职责 → "tank,heal"（固定顺序；一个没选 = 空串，不带 rs）
function GR.RS(sel)
    local out = {}
    for _, r in ipairs(GR.ROLES) do
        if sel and sel[r[1]] then out[#out + 1] = r[1] end
    end
    return table.concat(out, ",")
end

function GR.Sel()
    if not GR.sel then GR.sel = { [GR.Guess()] = true } end
    return GR.sel
end

-- 只留自己的：去掉队友 / 附近的人 / 公会人数分布
function GR.Strip(doc)
    doc.pa, doc.qm = nil, nil
    local gu = doc.gu
    if type(gu) == "table" then doc.gu = { name = gu.name, lead = gu.lead } end
    return doc
end

-- 12-01 配方 rc：[[profKey, [配方法术 ID 升序]], …]（契约见 docs/forever-report-protocol.md §8）。
--   放公会子插件不放 Report.lua：Report 在合并包里登录就加载，内存阈值卡着；这里按需加载、HOLD。
--   ⛔ 只读本角色自己扫到的（存档里按「名 姓-服务器」分角色存，别的角色一律不读）：
--   ① GI 的 GearInsight_Forever_GuildProf（开专业窗口时扫）→ ns.db.gprof.chars[全名].profs[key] = { ids = {升序}, at }
--   ② 装了 GuildInsight 时 GI 不扫，它存 GuildInsightDB.myProfs[全名][key] = { ids = {[id]=true}, at }
--   两边都有同一门 → 取 at 新的；pr 里有专业时只带 pr 里有的（丢掉的专业不带旧配方）。都没有 = 不带 rc
local function secret(v) return ns.Secret and ns.Secret(v) or false end
local function okStr(v) return type(v) == "string" and v ~= "" and not secret(v) end

function GR.MyKeys()
    local base = try(GetUnitName, "player", true)
    if not okStr(base) then base = try(UnitName, "player") end
    if not okStr(base) then return {} end
    local out = {}
    if base:find("-", 1, true) then out[1] = base; base = base:gsub("%-.*$", "") end
    for _, f in ipairs({ GetNormalizedRealmName, GetRealmName }) do
        local r = try(f)
        if okStr(r) then out[#out + 1] = base .. "-" .. r:gsub(" ", "") end   -- ⛔ 别用 %s（区域设置下会吃汉字高位字节）
    end
    -- 12-02 实测：无限取不到服务器名（报告 who =「枫叶海狸 洞察-」）→ 上面一个都没加，配方一个都读不到；不带服务器的全名也要
    out[#out + 1] = base
    return out
end

local function idList(ids)   -- 升序数组 或 {[id]=true} 都认；去重、升序
    local seen, out = {}, {}
    for k, v in pairs(type(ids) == "table" and ids or {}) do
        local id = (v == true and tonumber(k)) or tonumber(v)
        if id and id >= 1 and id < 10000000 and id == math.floor(id) and not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

-- 12-01 用户「配方改紧凑，都要带上」：升序 ID 差分 + 小写 base36，"." 连（[2330,2332,1230564] → "1ki.2.qbmxe"）
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    if n == 0 then return "0" end
    local s = ""
    while n > 0 do local r = n % 36; s = B36:sub(r + 1, r + 1) .. s; n = (n - r) / 36 end
    return s
end
function GR.Pack(ids)
    local t, prev = {}, 0
    for i, id in ipairs(ids) do t[i] = b36(id - prev); prev = id end
    return table.concat(t, ".")
end

local function collect()   -- 本角色各专业读到的配方：{ [profKey] = { ids = {升序}, at } }
    local best = {}
    local function take(key, e)
        if type(key) ~= "string" or not key:find("^[a-z]+$") or type(e) ~= "table" then return end
        local ids, at = idList(e.ids), tonumber(e.at) or 0
        if #ids > 0 and (not best[key] or at > best[key].at) then best[key] = { ids = ids, at = at } end
    end
    local gp, gins = ns.db and ns.db.gprof, rawget(_G, "GuildInsightDB")
    -- 12-02 用户实测「找团报名」链接没带配方：GuildInsight 存的键是「枫叶海狸-洞察」，GetUnitName 给的是「枫叶海狸 洞察」→ 对不上。
    --   键一律去掉空格 / 横杠再比（「名 姓」「名-姓」「名 姓-服务器」都认）
    local want = {}
    for _, me in ipairs(GR.MyKeys()) do   -- 带服务器 / 不带服务器两种都认（GuildInsight 存的是「名-姓」，没服务器）
        want[(me:gsub("[ %-]", ""))] = true
        want[(me:gsub("%-[^%-]*$", ""):gsub("[ %-]", ""))] = true
    end
    local function mine(t, f)
        if type(t) ~= "table" then return end
        for who, v in pairs(t) do
            if type(who) == "string" and want[(who:gsub("[ %-]", ""))] then f(v) end
        end
    end
    mine(type(gp) == "table" and gp.chars, function(c) if type(c) == "table" and type(c.profs) == "table" then for k, e in pairs(c.profs) do take(k, e) end end end)
    mine(type(gins) == "table" and gins.myProfs, function(m) if type(m) == "table" then for k, e in pairs(m) do take(k, e) end end end)
    return best
end

function GR.Recipes(pr)
    local best = collect()
    local keys, out = {}, {}
    for _, p in ipairs(type(pr) == "table" and pr or {}) do keys[#keys + 1] = p[1] end
    if #keys == 0 then
        for k in pairs(best) do keys[#keys + 1] = k end
        table.sort(keys)
    end
    for _, k in ipairs(keys) do
        if best[k] then out[#out + 1] = { k, GR.Pack(best[k].ids) }; best[k] = nil end
    end
    return out
end

-- 12-02 1.7.1 玩家反馈「读取不到专业」：1.7.0 只读 GuildInsight 存的配方，而带配方存档的 GuildInsight 0.3.12 没发平台 →
--   没装它的人清单永远 0 / N。这里自己扫（照搬 GuildInsight Professions.lua 的 Scan / ScanCraft），存 ns.db.gprof.chars[全名].profs[key]
local PROF_KEY = {}
for k, names in pairs({ alchemy = { 171, "炼金术", "鍊金術", "Alchemy", "炼金" }, blacksmithing = { 164, "锻造", "鍛造", "Blacksmithing" },
    enchanting = { 333, "附魔", "附魔術", "Enchanting" }, engineering = { 202, "工程学", "工程學", "Engineering", "工程" },
    leatherworking = { 165, "制皮", "製皮", "Leatherworking" }, tailoring = { 197, "裁缝", "裁縫", "Tailoring" },
    jewelcrafting = { 755, "珠宝加工", "珠寶設計", "Jewelcrafting" }, inscription = { 773, "铭文", "銘文學", "Inscription", "铭文学" },
    mining = { 186, "采矿", "採礦", "Mining" }, cooking = { 185, "烹饪", "烹飪", "Cooking" }, firstaid = { 129, "急救", "First Aid" } }) do
    for _, n in ipairs(names) do PROF_KEY[n] = k; if type(n) == "string" then PROF_KEY[n:lower()] = k end end
end
local function profKey(v)
    if v == nil then return nil end
    return PROF_KEY[tonumber(v) or v] or (type(v) == "string" and PROF_KEY[v:lower()]) or nil
end
local function linkId(l)
    if type(l) ~= "string" or secret(l) then return nil end
    return tonumber(l:match("enchant:(%d+)") or l:match("spell:(%d+)"))   -- item: 是成品，不是配方法术 ID
end
local function scanTrade()
    if try(IsTradeSkillLinked) then return nil end   -- 看的是别人链接过来的专业
    local T = rawget(_G, "C_TradeSkillUI")
    if T and (try(T.IsTradeSkillLinked) or try(T.IsTradeSkillGuild) or try(T.IsNPCCrafting)) then return nil end
    local name, key, ids, n = nil, nil, {}, 0
    if GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo then
        name = try(GetTradeSkillLine)
        for i = 1, tonumber(try(GetNumTradeSkills)) or 0 do
            local ok, rn, kind = pcall(GetTradeSkillInfo, i)
            if ok and rn and kind ~= "header" and kind ~= "subheader" then
                local id = linkId(try(GetTradeSkillRecipeLink, i)) or linkId(try(GetTradeSkillItemLink, i))
                if id then ids[id] = true; n = n + 1 end
            end
        end
    end
    if (not okStr(name) or name == "UNKNOWN" or n == 0) and T and T.GetAllRecipeIDs then
        local info = try(T.GetBaseProfessionInfo)
        if type(info) == "table" then
            name = info.professionName or name
            key = profKey(info.professionID) or profKey(info.parentProfessionID)
        end
        for _, rid in ipairs(try(T.GetAllRecipeIDs) or {}) do
            local r = try(T.GetRecipeInfo, rid)
            if type(r) == "table" and r.learned then
                local id = tonumber(r.spellID) or tonumber(r.recipeID) or tonumber(rid)   -- 新接口 recipeID 就是配方法术 ID
                if id then ids[id] = true; n = n + 1 end
            end
        end
    end
    if not okStr(name) then return nil end
    return key or profKey(name), ids, n
end
local function scanCraft()   -- 经典客户端附魔走 Craft 接口
    if not (GetCraftDisplaySkillLine and GetNumCrafts and GetCraftInfo) then return nil end
    local name = try(GetCraftDisplaySkillLine)
    if not okStr(name) then return nil end
    local ids, n = {}, 0
    for i = 1, tonumber(try(GetNumCrafts)) or 0 do
        local ok, rn, _, kind = pcall(GetCraftInfo, i)
        if ok and rn and kind ~= "header" then
            local id = linkId(try(GetCraftRecipeLink, i)) or linkId(try(GetCraftItemLink, i))
            if id then ids[id] = true; n = n + 1 end
        end
    end
    return profKey(name) or "enchanting", ids, n
end
function GR.SelfScan(craft)
    local key, ids, n
    if craft then key, ids, n = scanCraft() else key, ids, n = scanTrade() end
    if not key or not n or n == 0 or type(ns.db) ~= "table" then return false end
    local me = try(GetUnitName, "player", true)
    if not okStr(me) then me = try(UnitName, "player") end
    if not okStr(me) then return false end
    local list = {}
    for id in pairs(ids) do list[#list + 1] = id end
    table.sort(list)
    ns.db.gprof = type(ns.db.gprof) == "table" and ns.db.gprof or {}
    local g = ns.db.gprof
    g.chars = type(g.chars) == "table" and g.chars or {}
    local c = type(g.chars[me]) == "table" and g.chars[me] or {}
    g.chars[me] = c
    c.profs = type(c.profs) == "table" and c.profs or {}
    c.profs[key] = { ids = list, at = time and time() or 0 }
    return true
end
do   -- 子插件一加载就挂（开过一次「公会 → 找团报名」后，本次登录开专业窗口都会扫）
    local f = CreateFrame("Frame")
    for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "CRAFT_SHOW", "CRAFT_UPDATE" }) do
        pcall(f.RegisterEvent, f, ev)
    end
    f:SetScript("OnEvent", function(_, e)
        local craft = e == "CRAFT_SHOW" or e == "CRAFT_UPDATE"
        local ok, got = pcall(GR.SelfScan, craft)
        if ok and got and GR.drawer and GR.drawer:IsShown() and GR.DrawChecklist then pcall(GR.DrawChecklist, GR.drawer) end
    end)
end

-- 12-02 用户「插件提示先打开，打开读取到后打钩」：找团报名页列出本角色的专业，读到配方的打钩，没读到的提示先打开专业窗口
-- 12-02 用户「急救烹饪钓鱼都不需要」：清单只列主专业里能做东西的（链接里的配方照带）
local NO_RECIPE = { herbalism = true, skinning = true, fishing = true, cooking = true, firstaid = true }
local PROF_ZH = { alchemy = "炼金术", blacksmithing = "锻造", enchanting = "附魔", engineering = "工程学", leatherworking = "制皮",
    tailoring = "裁缝", cooking = "烹饪", firstaid = "急救", mining = "采矿（熔炼）", jewelcrafting = "珠宝加工", inscription = "铭文" }
local PROF_EN = { alchemy = "Alchemy", blacksmithing = "Blacksmithing", enchanting = "Enchanting", engineering = "Engineering", leatherworking = "Leatherworking",
    tailoring = "Tailoring", cooking = "Cooking", firstaid = "First Aid", mining = "Mining (smelting)", jewelcrafting = "Jewelcrafting", inscription = "Inscription" }
function GR.RecipeStatus()
    local R = ns.Report
    local build = R and R.Build
    local ok, doc = false, nil
    if type(build) == "function" then ok, doc = pcall(build) end
    local pr = ok and type(doc) == "table" and type(doc.pr) == "table" and doc.pr or {}
    local okc, best = pcall(collect)
    best = okc and best or {}
    local out = {}
    for _, p in ipairs(pr) do
        local k = p[1]
        if type(k) == "string" and not NO_RECIPE[k] then
            out[#out + 1] = { key = k, name = L(PROF_ZH[k] or k, PROF_EN[k] or k), n = best[k] and #best[k].ids or 0 }
        end
    end
    return out
end

local function drawChecklist(d)
    if not d or not d.rcList then return end
    local st = GR.RecipeStatus()
    local lines, done = {}, 0
    for _, x in ipairs(st) do
        if x.n > 0 then
            done = done + 1
            lines[#lines + 1] = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t " .. x.name .. "  |cff999999" .. L("已读到 ", "") .. x.n .. L(" 个配方", " recipes") .. "|r"
        else
            lines[#lines + 1] = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14|t " .. x.name .. "  |cffffaa33" .. L("打开一次这个专业窗口", "open this profession window once") .. "|r"
        end
    end
    if #st == 0 then lines[1] = "|cff999999" .. L("这个角色没有能做东西的专业", "No crafting professions on this character") .. "|r" end
    d.rcHead:SetText(#st > 0 and (L("专业配方：", "Recipes: ") .. done .. " / " .. #st
        .. (done < #st and L("（先把没打钩的专业窗口都打开一次，再复制链接）", " (open each unchecked profession once, then copy the link)") or L("（都读到了，可以复制链接）", " (all read - copy the link)")))
        or L("专业配方", "Recipes"))
    d.rcList:SetText(table.concat(lines, "\n"))
end
GR.DrawChecklist = drawChecklist

-- 12-08 用户「增加选项：是否参与团本活动，加上休闲选项，然后是否可以承担团长，是否可以承担指挥」：
--   按角色存 ns.db.raidPref[全名] = { act = "j" 参加 / "c" 休闲 / "n" 不参加（没选 = nil）, lead = true, cmd = true }，
--   随报名链接带可选键 ra / rl（没选不带，旧网站忽略）
GR.ACTS = { { "j", L("参加", "Join") }, { "c", L("休闲", "Casual") }, { "n", L("不参加", "Not now") } }
function GR.Pref()
    local db = ns.db
    if type(db) ~= "table" then GR._pref = GR._pref or {}; return GR._pref end
    db.raidPref = type(db.raidPref) == "table" and db.raidPref or {}
    local keys = GR.MyKeys()
    local k = keys[#keys] or "?"
    if type(db.raidPref[k]) ~= "table" then db.raidPref[k] = {} end
    return db.raidPref[k]
end

-- 12-07 网友截图「生成刷新链接出错：noreport」：发行包是合并包，Report.lua 在主插件里，但正文挂在功能开关「我的升级报告」上 ——
--   玩家把它关了，正文就没跑、ns.Report 不存在 → 刷新快照 / 复制报名链接 / 找团名片 / 扫码同步全报 noreport。
--   正文只定义函数和 /gi report（不注册事件、不在后台跑）→ 要用时临时当它开着、补跑一次正文，开关原样放回（玩家的设置不动）
function GR.Report()
    local R = ns.Report
    if type(R and R.Build) == "function" then return R end
    local db = ns.db
    if ns.FeatureRunLate and type(db) == "table" then
        db.feat = type(db.feat) == "table" and db.feat or {}
        local was = db.feat.report
        db.feat.report = true
        pcall(ns.FeatureRunLate, "report")
        db.feat.report = was
    end
    return ns.Report
end

-- 返回 完整链接 或 nil, 原因；这次的配方情况记在 GR.last = { pr = 专业数, rc = 带上配方没有, rcCut = 有配方但超长被裁 }
function GR.URL(sel)
    local R = GR.Report()
    local build, enc = R and R.Build, R and R.Encode   -- 占位表：读字段时才加载资讯子插件
    if type(build) ~= "function" or type(enc) ~= "function" then return nil, "noreport" end
    local ok, doc = pcall(build)
    if not ok or type(doc) ~= "table" then return nil, tostring(doc) end
    GR.Strip(doc)
    local rs = GR.RS(sel or GR.Sel())
    if rs ~= "" then doc.rs = rs end
    local okp, pf = pcall(GR.Pref)
    if okp and type(pf) == "table" then
        if pf.act == "j" or pf.act == "c" or pf.act == "n" then doc.ra = pf.act end
        local rl = (pf.lead and "lead" or "") .. ((pf.lead and pf.cmd) and "," or "") .. (pf.cmd and "cmd" or "")
        if rl ~= "" then doc.rl = rl end
    end
    if doc.rc == nil then
        local okr, rc = pcall(GR.Recipes, doc.pr)
        if okr and type(rc) == "table" and #rc > 0 then doc.rc = rc end
    end
    local had = doc.rc ~= nil
    -- 12-01「配方都要带上」：报名 / 意向登记 / 找团用不到升级记录、死亡、心愿单 → 带配方时先清掉（原地清空，保住数组标记），
    --   免得 Encode 的裁剪先把附魔 ge 舍了
    if had then
        for _, k in ipairs({ "lv", "d", "w" }) do
            local t = doc[k]
            if type(t) == "table" then for i = #t, 1, -1 do t[i] = nil end end
        end
    end
    local ok2, code = pcall(enc, doc)
    if not ok2 or type(code) ~= "string" then return nil, tostring(code) end
    GR.last = { pr = type(doc.pr) == "table" and #doc.pr or 0, rc = doc.rc ~= nil, rcCut = had and doc.rc == nil, g = type(doc.g) == "table" and #doc.g or 0 }
    return GR.BASE .. code
end

function GR.Make()
    local url, why = GR.URL()
    if not url then
        if why == "noreport" then
            ns.Print(L("生成找团名片要用到资讯模块（GearInsight_Forever_Info）里的升级报告，没能加载上：请重新安装插件。",
                "The raid card needs the leveling report in GearInsight_Forever_Info, which couldn't be loaded. Please reinstall the addon."))
        else
            ns.Print(L("生成找团名片出错：", "Couldn't build the raid card: ") .. tostring(why))
        end
        return nil
    end
    if ns.ShowBox then
        ns.ShowBox(L("我的找团名片", "My raid card"),
            L("已选中，Ctrl+C 复制整条，到浏览器打开（或发到手机）完成认领与投递",
                "Already selected - Ctrl+C to copy the whole line, open it in a browser (or on your phone) to claim and apply"), url)
    else
        ns.Print(url)
    end
    return url
end

-- 12-02 用户「公会那里可以上传信息的地方，只有指定公会的人可以看到，当前只有 gearinsight」：
--   「公会报名 / 团本活动排团调研」这一块（复制报名链接 / 扫码同步角色 / 配方清单）只给名单里的公会显示；上面的找团名片照旧人人能用
--   名单按公会名比，只把 ASCII 字母转小写（同 Layer.lua InGIGuild；lower() 在部分区域设置下会碰中文 UTF-8 字节）；公会名还没读到 = 不显示
-- 12-03 用户「没有的公会，提示让会长申请开通团本组织功能」「根据游戏内公会信息判断」：这一块人人都显示，
--   公会开没开通由网站按链接里的游戏内公会名判断（没开通 → 提示会长申请；没公会 → 提示先进公会）；名单只留着给 InSignupGuild 用
GR.SIGNUP_GUILDS = { gearinsight = true }
function GR.SignupOK() return true end
function GR.InSignupGuild()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return false end
    local ok, name = pcall(GetGuildInfo, "player")
    if not ok or type(name) ~= "string" or name == "" or (ns.Secret and ns.Secret(name)) then return false end
    name = name:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)
    return GR.SIGNUP_GUILDS[name] == true
end

-- 12-01 公会报名 / 组团意向登记页的角色链接：同一条名片链接（不带期望职责；装备 + 专业 + 配方 rc），换个标题和说明
function GR.Gear()
    if not GR.SignupOK() then return nil end
    local url, why = GR.URL({})
    local info = GR.last
    if not url then
        ns.Print(L("报名活动出错：", "Couldn't build the sign-up link: ") .. tostring(why))
        return nil
    end
    local cut = url:find("#", 1, true)
    if cut then url = GR.JOIN .. url:sub(cut + 1) end
    if ns.ShowBox then
        -- 12-11 会长「复制报名链接 改成 报名本周活动，面向全服务器的，不需要在本公会」：网站按链接把没开通团本报名的公会 / 没公会的人都带进本周活动
        local hint = L("已选中，Ctrl+C 复制，到浏览器里打开：直接进活动报名、登记入池（全服开放，不需要在本公会），自动带上角色信息",
            "Already selected - Ctrl+C to copy and open it in a browser: it opens event sign-up and the pool (open to the whole server, no guild needed) with your character filled in")
        if info and info.rcCut then
            hint = hint .. "\n" .. L("配方太多，链接超长没带上（装备和专业照带）", "Too many recipes to fit - left out (gear and professions are included)")
        elseif info and not info.rc and (info.pr or 0) > 0 then
            hint = hint .. "\n" .. L("打开一次专业窗口后再复制，配方才会带上", "Open your profession window once, then copy again to include your recipes")
        end
        if info and (info.g or 0) == 0 then   -- 12-09 装备是报名必带的：一件都没读到就直说
            hint = hint .. "\n" .. L("没读到身上的装备：穿好装备后再点一次", "No equipped gear found - put your gear on and click again")
        end
        ns.ShowBox(L("报名活动（装备 + 专业 + 配方）", "Event sign-up (gear + professions + recipes)"), hint, url)
    else
        ns.Print(url)
    end
    return url
end

-- 12-09 会长「点击后自动带上装备数据，提示换装，切天赋，给链接」：点「复制报名链接」先弹一句提示（当前天赋 + 平均装等），
--   点「生成链接」才生成（链接照旧带装备 + 专业 + 配方）。设置 → 公会「生成报名链接前提示换装 / 切天赋」可关（存 ui.signupAsk = false，默认开）
function GR.AskOn()
    local u = type(ns.db) == "table" and ns.db.ui
    return not (type(u) == "table" and u.signupAsk == false)
end
-- 「当前天赋：防护（5/10/36） · 平均装等 62」：天赋取点数最多那一系的名字，装等优先 GetAverageItemLevel（已装备的那个值）
function GR.Now()
    local pts, names = GR.TreePts()
    local best, nm = -1, nil
    for i = 1, 3 do
        if pts[i] > best then best, nm = pts[i], names[i] end
    end
    local out = L("当前天赋：", "Current talents: ") .. (best > 0 and (nm or "") or L("未加点", "none")) .. "（" .. table.concat(pts, "/") .. "）"
    local a, e = try(GetAverageItemLevel)
    local il = tonumber(e) or tonumber(a)
    if il and il > 0 then out = out .. " · " .. L("平均装等 ", "Avg item level ") .. math.floor(il * 10 + 0.5) / 10 end
    return out
end
-- 12-09 会长「注册完成，扫描附魔并提示」：提示框里顺便列出身上没附魔的部位（只看物品链接里的附魔 id，不查推荐；
--   推荐附魔在网站报名成功页 / BiS 页）。查：披风 胸 护腕 手 腿 脚 主手，副手是盾 / 武器才查（同 GearPlan.Unenchanted 口径）
GR.ENCH = { { 15, L("披风", "Back") }, { 5, L("胸", "Chest") }, { 9, L("护腕", "Wrist") }, { 10, L("手", "Hands") }, { 7, L("腿", "Legs") },
    { 8, L("脚", "Feet") }, { 16, L("主手", "Main hand") }, { 17, L("副手", "Off hand") } }
local OFF_OK = { INVTYPE_SHIELD = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }
function GR.NoEnch()
    local out = {}
    for _, x in ipairs(GR.ENCH) do
        local link = try(GetInventoryItemLink, "player", x[1])
        local id, e
        if type(link) == "string" then id, e = link:match("item:(%d+):(%d*)") end   -- ⛔ 别写 x and s:match()：and 只留第一个返回值
        if id and (tonumber(e) or 0) == 0 then
            local ok = x[1] ~= 17
            if not ok then
                local _, _, _, loc = try((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, tonumber(id))
                ok = OFF_OK[loc] or false
            end
            if ok then out[#out + 1] = x[2] end
        end
    end
    return out
end
function GR.GearAsk()
    if not GR.AskOn() or not ns.ShowBox then return GR.Gear() end
    local ne = GR.NoEnch()
    ns.ShowBox(L("报名活动", "Sign up for events"),
        L("先换上团本要穿的装备、切到团本要用的天赋，再生成链接", "Put on your raid gear and switch to your raid talents first, then generate the link")
        .. (#ne > 0 and ("\n|cffff6060" .. L("没附魔：", "Not enchanted: ") .. table.concat(ne, L("、", ", ")) .. "|r") or "")
        .. "\n" .. L("（不想每次都问：设置 → 公会 关掉）", "(Turn this off in Settings > Guild)"),
        GR.Now(), function()   -- ShowBox 点确定后会把框收起 → 下一帧再弹链接框
            if C_Timer and C_Timer.After then C_Timer.After(0, GR.Gear) else GR.Gear() end
        end, L("生成链接", "Generate link"))
end

-- 12-03 用户「第二个按钮改成刷新快照，然后给个链接，放到浏览器」：同一条串（装备 + 专业 + 配方）换成 /wow/forever/refresh#
function GR.Refresh()
    local url, why = GR.URL({})
    if not url then
        ns.Print(L("生成刷新链接出错：", "Couldn't build the refresh link: ") .. tostring(why))
        return nil
    end
    local cut = url:find("#", 1, true)
    if cut then url = GR.REFRESH .. url:sub(cut + 1) end
    if ns.ShowBox then
        ns.ShowBox(L("刷新装备快照", "Refresh gear snapshot"),
            L("已选中，Ctrl+C 复制，到浏览器打开（登录状态）：会逐部位对比网站上的旧快照，确认后刷新",
                "Already selected - Ctrl+C to copy and open it in a browser (signed in): compare slot by slot with the snapshot on the site, then confirm to refresh"), url)
    else
        ns.Print(url)
    end
    return url
end

local function syncRoles(d)
    local sel = GR.Sel()
    for k, b in pairs(d.roleBtn) do
        if ns.SegSelect then ns.SegSelect(b, sel[k] and true or false) end
    end
    local g = GR.Guess()
    for _, r in ipairs(GR.ROLES) do
        if r[1] == g then d.guess:SetText(L("按当前天赋推断：", "From your current talents: ") .. r[2]) end
    end
end

local function syncPref(d)
    if not (d and d.actBtn and ns.SegSelect) then return end
    local pf = GR.Pref()
    for k, b in pairs(d.actBtn) do ns.SegSelect(b, pf.act == k) end
    ns.SegSelect(d.leadBtn, pf.lead and true or false)
    ns.SegSelect(d.cmdBtn, pf.cmd and true or false)
end

local function tip(b, title, body)
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine(body, 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function build(host)
    local W = ns.W
    local d = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
    d:SetSize(DW, 698)   -- 12-02 加配方清单，加高；12-08 加团本活动意向两行（+58）
    if W and W.SkinPanel then W.SkinPanel(d) elseif d.SetBackdrop then
        d:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        d:SetBackdropColor(0.04, 0.05, 0.07, 0.96)
    end
    d:SetFrameStrata("HIGH"); d:EnableMouse(true)
    d.title = d:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"); d.title:SetPoint("TOPLEFT", 14, -14)
    d.title:SetPoint("RIGHT", -40, 0); d.title:SetJustifyH("LEFT")
    d.title:SetText(L("找团 · 团本报名", "Find a raid · Raid signup"))
    local close = W and W.CloseButton and W.CloseButton(d) or nil
    if close then close:SetPoint("TOPRIGHT", -8, -8); close:SetScript("OnClick", function() if ns.GuildHome then ns.GuildHome.Hide() else d:Hide() end end) end
    -- 12-14 会员登记（GuildMemReg.lua，HOLD）：右上角「会员登记」按钮；模块不在包里就没有这个按钮
    if ns.GuildMemReg and ns.GuildMemReg.Attach then pcall(ns.GuildMemReg.Attach, d) end
    -- 12-14 组团（GuildGroups.lua，HOLD）：右上角「临时团」「固定团」按钮 → 二维码 + 网址到网页组团；模块不在包里就没有
    if ns.GuildGroups and ns.GuildGroups.Attach then pcall(ns.GuildGroups.Attach, d) end
    -- 12-15 三个按钮点开 = 插件内页面（GuildRaidPages.lua，HOLD）：盖在本面板上；模块不在 = 按钮照旧直接弹码
    if ns.GuildRaidPages and ns.GuildRaidPages.Attach then pcall(ns.GuildRaidPages.Attach, d) end
    local function text(font, y, s, r, g, b)
        local fs = d:CreateFontString(nil, "OVERLAY", font)
        fs:SetPoint("TOPLEFT", 14, y); fs:SetPoint("RIGHT", -14, 0)
        fs:SetJustifyH("LEFT"); fs:SetWordWrap(true)
        if r then fs:SetTextColor(r, g, b) end
        fs:SetText(s)
        fs._giY = y
        return fs
    end
    d.sub = text("GameFontHighlightSmall", -40, L("找 RAID 团：把你自己的角色信息做成名片，到网站认领后投递给团长。和「公会招募」是两个板块。",
        "Looking for a raid team: turn your own character into a card, claim it on the website and apply to raid leaders. Separate from guild recruitment."), 0.7, 0.7, 0.7)
    d.steps = text("GameFontHighlight", -84,
        L("① 微信小程序里验证手机号（注册）", "1. Verify your phone number in the WeChat mini program (sign up)") .. "\n\n"
        .. L("② 点下面「生成找团名片」", "2. Click \"Make raid card\" below") .. "\n\n"
        .. L("③ 把链接贴到 gearinsight 网站 /wow/forever/raid/seek（或扫码进小程序），完成认领与投递",
            "3. Paste the link on the gearinsight website /wow/forever/raid/seek (or scan into the mini program) to claim and apply"))
    d.roleHead = text("GameFontNormal", -200, L("期望职责（可多选）", "Preferred roles (pick any)"))
    d.roleBtn = {}
    for i, r in ipairs(GR.ROLES) do
        local k = r[1]
        local b = (ns.SegButton or ns.Button)(d, r[2], 90, 24, function()
            local sel = GR.Sel()
            sel[k] = not sel[k] or nil
            syncRoles(d)
        end)
        b:SetPoint("TOPLEFT", 14 + (i - 1) * 96, -222)
        d.roleBtn[k] = b
    end
    d.guess = text("GameFontDisableSmall", -254, "")
    d.make = ns.Button(d, L("生成找团名片", "Make raid card"), 180, 28, function() GR.Make() end)
    d.make:SetPoint("TOPLEFT", 14, -282)
    -- 12-07 用户「如果是 gearinsight 公会的，隐藏找团名片」：会员扫了找团码以为在报公会团本 → 本公会只留下面的团本报名
    d.sk = { d.sub, d.steps, d.roleHead, d.guess, d.make }
    for _, b in pairs(d.roleBtn) do d.sk[#d.sk + 1] = b end
    -- 12-07 用户「这里在 gearinsight 公会时，把如何报名团本活动放上来」：顶上换成公会团本报名步骤
    d.giHow = text("GameFontHighlight", -42,
        "|cffffd100" .. L("怎么报名公会团本活动", "How to sign up for guild raids") .. "|r\n"
        .. L("① 新人先点下面「扫码绑定」，微信扫码，小程序里点「验证手机号并绑定」", "1. New here? Click \"Scan to bind\" below, scan with WeChat and tap \"Verify phone & bind\"") .. "\n"
        .. L("② 点下面「报名活动」，粘到电脑浏览器打开，直接进活动报名、登记入池", "2. Click \"Sign up\" below and open the link in a browser - it goes straight to event sign-up and the pool") .. "\n"
        .. L("③ 把调研每一项填完（专精职责、能来的时间等，标红的是没填的），勾「我已知晓并同意」点提交", "3. Fill in every field (red = missing), tick the consent box and submit") .. "\n"
        .. L("④ AI 排团排到你，会发站内信和服务通知，在小程序里点「接受」就报上了", "4. When the AI roster picks you, you'll get a notice - tap \"Accept\" in the mini program") .. "\n"
        .. L("提交后小程序「我的团本报名」能看到记录；换了装备点「刷新快照」", "After submitting, check \"My raid signups\" in the mini program; changed gear? click \"Refresh snapshot\""))
    d.giHow:SetSpacing(5)
    d.giHow:Hide()
    -- 12-01 用户「都放到公会下面吧」：公会团本报名页「上传装备」要的链接也在这复制（同一个 GIFP1 串，报名页整条链接照收）
    -- 12-01 组团前的人物倾向统计：同一条链接加专业配方 rc，改名「复制角色链接」，组团意向登记页也收
    d.sv = {}   -- 12-02 只给指定公会显示的这一块（syncSignup 按 GR.SignupOK 显示 / 藏起）
    -- 12-11 会长「报名本周活动，面向全服务器的，不需要在本公会」：标题 / 说明改成本周活动（全服开放）
    -- 12-14 会长「本周也拿掉，就报名活动，登记入池」：按钮 / 标题 / 说明统一「报名活动」
    d.sv[#d.sv + 1] = text("GameFontNormal", -334, L("报名活动 · 登记入池（全服开放，不需要在本公会）", "Event sign-up - join the pool (open to the whole server, no guild needed)"))
    d.sv[#d.sv + 1] = text("GameFontHighlightSmall", -356, L("装备、专业、配方一条链接带上，浏览器打开直接进活动报名页",
        "Gear, professions and recipes in one link - open it in a browser to go straight to event sign-up"), 0.7, 0.7, 0.7)
    -- 12-08 团本活动意向两行（按角色记住，随下面的报名链接带上）：参加 / 休闲 / 不参加（再点一次 = 不选）；愿意承担团长 / 指挥（可都选）
    local function label(s, y)
        local fs = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 14, y); fs:SetJustifyH("LEFT"); fs:SetText(s)
        fs._giX, fs._giY = 14, y
        d.sv[#d.sv + 1] = fs
    end
    local function seg(s, x, y, fn)
        local b = (ns.SegButton or ns.Button)(d, s, 70, 24, fn)
        b:SetPoint("TOPLEFT", x, y)
        b._giX, b._giY = x, y
        d.sv[#d.sv + 1] = b
        return b
    end
    local ACT_TIP = {
        j = L("想参加公会的团本活动，排团时会考虑你。", "You want to join guild raids; the roster will consider you."),
        c = L("休闲：不进固定团，有空才来；缺人时可以叫你补位。", "Casual: no fixed team, you come when free and can fill in when a team is short."),
        n = L("暂时不参加团本活动，排团不用考虑你。以后想参加，改选后重新复制链接提交。", "Not raiding for now; the roster skips you. Change it and submit the link again whenever you like."),
    }
    label(L("参加团本活动", "Guild raids"), -390)
    d.actBtn = {}
    for i, a in ipairs(GR.ACTS) do
        local k = a[1]
        d.actBtn[k] = seg(a[2], 104 + (i - 1) * 74, -384, function()
            local pf = GR.Pref()
            pf.act = pf.act ~= k and k or nil
            syncPref(d)
        end)
        tip(d.actBtn[k], a[2], ACT_TIP[k])
    end
    local DEAL = L("具体的福利和职责，和会长协商确定；选了不等于一定安排你当。", "Benefits and duties are agreed with the guild leader; picking this doesn't guarantee the job.")
    label(L("愿意承担", "Willing to be"), -420)
    d.leadBtn = seg(L("团长", "Raid lead"), 104, -414, function() local pf = GR.Pref(); pf.lead = not pf.lead or nil; syncPref(d) end)
    tip(d.leadBtn, L("可以当团长", "Can be raid lead"), L("组织开团、管分配和记账。", "Runs the raid, handles loot and the ledger.") .. "\n" .. DEAL)
    d.cmdBtn = seg(L("指挥", "Shot-caller"), 178, -414, function() local pf = GR.Pref(); pf.cmd = not pf.cmd or nil; syncPref(d) end)
    tip(d.cmdBtn, L("可以当指挥", "Can be shot-caller"), L("在语音里讲打法、指挥战斗。", "Explains tactics and calls the fight in voice.") .. "\n" .. DEAL)
    label(L("福利和职责与会长协商", "Benefits & duties: ask the leader"), -420)
    d.sv[#d.sv]:SetPoint("TOPLEFT", 256, -420); d.sv[#d.sv]._giX = 256; d.sv[#d.sv]:SetTextColor(0.6, 0.6, 0.6)
    -- 12-08 用户「小程序注册简化，直接跟游戏绑定」：一排三个按钮 —— 扫码绑定（GuildQRSync，新人先点）/ 复制报名链接 / 刷新快照
    --   GuildQRSync 不在包里（HOLD 剔除）时没有扫码绑定按钮，另外两个按原来的位置
    local qs = ns.GuildQRSync
    local bx, bw = 14, (qs and 130 or 180)
    if qs then
        d.qrBind = ns.Button(d, L("扫码绑定", "Scan to bind"), bw, 28, function() if ns.GuildQRSync then ns.GuildQRSync.Show() end end)
        d.qrBind:SetPoint("TOPLEFT", bx, -448)
        d.qrBind._giX, d.qrBind._giY = bx, -448
        d.sv[#d.sv + 1] = d.qrBind
        tip(d.qrBind, L("扫码绑定", "Scan to bind"), L("弹出二维码，微信扫一扫打开 GearInsight 小程序，点「验证手机号并绑定」：角色、装备、专业一次绑到你的微信，公会自动认出你。新人报名团本先做这一步。",
            "Shows a QR code. Scan it with WeChat, open the GearInsight mini program and tap \"Verify phone & bind\" - your character, gear and professions are bound and your guild recognizes you."))
        bx = bx + bw + 4
    end
    d.gear = ns.Button(d, L("报名活动", "Sign up"), bw, 28, function() GR.GearAsk() end)   -- 12-11 原「复制报名链接」
    d.gear:SetPoint("TOPLEFT", bx, -448)
    d.gear._giX, d.gear._giY = bx, -448
    d.sv[#d.sv + 1] = d.gear
    bx = bx + bw + (qs and 4 or 10)
    -- 12-03 用户「第二个按钮改成刷新快照」：原「扫码同步角色」（GuildQRSync，HOLD）的位置换成「刷新快照」，人人都有
    d.refresh = ns.Button(d, L("刷新快照", "Refresh snapshot"), bw, 28, function() GR.Refresh() end)
    d.refresh:SetPoint("TOPLEFT", bx, -448)
    d.refresh._giX, d.refresh._giY = bx, -448
    d.rfHint = text("GameFontHighlightSmall", -484, L("换了装备：点「刷新快照」，浏览器打开后逐部位对比，确认就更新网站上的装备",
        "Changed gear? Click \"Refresh snapshot\", open it in a browser, compare slot by slot and confirm to update the site"), 0.55, 0.85, 0.55)
    d.sv[#d.sv + 1] = d.refresh; d.sv[#d.sv + 1] = d.rfHint
    d.rcHead = text("GameFontNormal", -514, "")
    d.rcList = text("GameFontHighlightSmall", -534, "")
    d.rcList:SetSpacing(3)
    d.sv[#d.sv + 1] = d.rcHead; d.sv[#d.sv + 1] = d.rcList
    for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "CRAFT_SHOW", "CRAFT_CLOSE", "SKILL_LINES_CHANGED", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE" }) do pcall(d.RegisterEvent, d, ev) end
    d:SetScript("OnEvent", function(self, ev)   -- 专业窗口开 / 关后 GuildInsight / GuildProf 才扫完，稍等再刷
        if not self:IsShown() then return end
        if ev == "PLAYER_GUILD_UPDATE" or ev == "GUILD_ROSTER_UPDATE" then GR.SyncSignup(self); return end
        if C_Timer and C_Timer.After then C_Timer.After(1, function() if self:IsShown() then drawChecklist(self) end end) else drawChecklist(self) end
    end)
    d:HookScript("OnShow", function(self) GR.SyncSignup(self); drawChecklist(self) end)
    d.note = d:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); d.note:SetPoint("BOTTOMLEFT", 14, 12); d.note:SetPoint("RIGHT", -14, 0)
    d.note:SetJustifyH("LEFT"); d.note:SetWordWrap(true)
    d.note:SetText(L("名片只含你自己的角色（等级 / 天赋 / 装备 / 专业 / 公会名），不含其他玩家；插件不会替你在聊天里说话。",
        "The card only has your own character (level / talents / gear / professions / guild name), nobody else's; the addon never talks in chat for you."))
    d:Hide()
    return d
end

-- 指定公会：整块显示、框高 640；别的公会 / 没公会：整块藏起、框收到找团名片下面
-- 12-07 Gearinsight 公会（GR.InSignupGuild）：藏起上面整块找团名片，换成「怎么报名公会团本活动」步骤，团本报名块接在步骤下面
local SV_TOP = 334   -- 团本报名块原来的顶（d.sv 第一行 y=-334）
function GR.SyncSignup(d)
    if not (d and d.sv) then return end
    local on = GR.SignupOK()
    local gi = on and GR.InSignupGuild() or false
    for _, el in ipairs(d.sk or {}) do if gi then el:Hide() else el:Show() end end
    local dy = 0
    if d.giHow then
        if gi then
            d.giHow:Show()
            local h = d.giHow:GetStringHeight() or 0
            if h < 60 then h = 150 end   -- 刚建好还没排版时量不出高，先按 6 行估
            dy = math.max(0, SV_TOP - (42 + math.floor(h + 0.5) + 22))
        else
            d.giHow:Hide()
        end
    end
    for _, el in ipairs(d.sv) do
        if on then el:Show() else el:Hide() end
        if el._giY then
            el:ClearAllPoints()
            el:SetPoint("TOPLEFT", el._giX or 14, el._giY + dy)
            if not el._giX then el:SetPoint("RIGHT", -14, 0) end
        end
    end
    d.title:SetText(gi and L("团本报名", "Raid signup") or L("找团 · 团本报名", "Find a raid · Raid signup"))
    d:SetHeight((on and 698 or 380) - dy)
end

function GR.Shown() return GR.drawer and GR.drawer:IsShown() or false end
function GR.Hide() if GR.drawer then GR.drawer:Hide() end end

-- GuildHome.ShowRaid 调：建好 / 刷新后把框交回去（摆位置、选页签由 GuildHome 管）
function GR.Frame(host)
    pcall(GR.AddSetting)
    GR.drawer = GR.drawer or build(host)
    syncRoles(GR.drawer)
    syncPref(GR.drawer)
    GR.SyncSignup(GR.drawer)
    drawChecklist(GR.drawer)
    -- 「组队」抽屉在同一个位置：组队页签点开时把找团收起（QuestMatesUI 只认本公会 / 招募抽屉）
    local qt = host and rawget(host, "_giQmTab")
    if qt and qt.HookScript and not rawget(qt, "_giRaidHooked") then
        qt._giRaidHooked = true
        qt:HookScript("OnClick", function()
            local qm = ns.QM
            if GR.Shown() and qm and qm.drawer and qm.drawer:IsShown() then
                GR.Hide()
                local gt = rawget(host, "_giGuildTab")
                if gt and ns.W and ns.W.SelectTab then ns.W.SelectTab(gt, false) end
                if ns.GuildHome then pcall(ns.GuildHome.SyncSubTabs) end
            end
        end)
    end
    return GR.drawer
end

-- 12-09 设置 → 公会：「生成报名链接前提示换装 / 切天赋」（公会子插件加载后补进内核的「公会」组，不占内核内存；同 EpicBrag）
--   合并包里本文件比「公会」设置组先执行（组在 ns.modules 里才登记）→ 那时排进 ns.modules 等组建好再补；打开找团抽屉时也补一次（重复调用无害）
function GR.AddSetting()
    local g = ns.SettingsGroup and ns.SettingsGroup("guild")
    local all = ns._SettingsItems
    if not (g and g.items) or (all and all["guild.signupAsk"]) or GR._setAdded then return GR._setAdded or false end
    GR._setAdded = true
    local it = { type = "check", id = "guild.signupAsk", group = g, keys = "报名 链接 换装 天赋 signup",
        text = L("「报名活动」前提示换装 / 切天赋", "Remind me to switch gear / talents before \"Sign up\""),
        get = function() return GR.AskOn() end,
        set = function(v) if type(ns.db) ~= "table" then return end; ns.db.ui = ns.db.ui or {}; if v then ns.db.ui.signupAsk = nil else ns.db.ui.signupAsk = false end end }
    g.items[#g.items + 1] = it
    if all then all[it.id] = it end
    return true
end
if not GR.AddSetting() and type(ns.modules) == "table" then table.insert(ns.modules, GR.AddSetting) end
