-- 11-28 副本组队面板的按需子插件 GearInsight_Forever_GroupRec（用户拍板「拆成按需子插件，不调 _GroupUI 阈值」）：
--   G团（识别 / 组队页设置那一排 / 悬停表）、满级装等（识别 / 平均装等）、职业职责数量 → 缺口 → 自动回复（完整版 DC.AskText）、
--   组队页选副本弹层、面板按窗口宽高重排。DungeonChat.lua 打开副本组队面板时 DC.LoadRec() 才 C_AddOns.LoadAddOn；
--   网易DD 包并进主文件夹（排在 _GroupUI 后面，登录就在）。这里把 DungeonChat.lua 里的桩换成完整版，最后置 DC.recReady
local _, ns = ...; ns = _G.GearInsightForever or ns
local DC = ns.DungeonChat
if not (DC and DC._ui) then return end   -- 组队界面（_GroupUI）没加载：什么都不做
local L = function(cn, en) return ns.L(cn, en) end
local CL = function(cn, en) return ns.ChatL(cn, en) end   -- 对外说的话
local clean, lowerAscii, strip, has = DC._clean, DC.LowerAscii, DC.StripCodes, DC.HasWord
local U = DC._ui
local seg, sel, tip, popFrame = U.seg, U.sel, U.tip, U.popFrame
local PURE_DPS = { MAGE = true, WARLOCK = true, ROGUE = true, HUNTER = true }
local CLS_CN = DC.CLS_TC   -- 只拿来认职业键
local function trimS(v) return (tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- ---------- 11-28 G团（金币拍卖团 / GDKP）识别：纯函数，只认喊话里写了的，认不出的字段留空（不瞎填）----------
--   → nil（不是 G团）或 { entry = 开门费, floor = 地板价, other = 其它起拍, items = { { 名, 价 }… }（物品名原样，多是玩家简称）, rule = 「流拍…」}
local GK_WORDS = { "g团", "金团", "gdkp" }
local GK_SKIP = { ["开门"] = 1, ["开门费"] = 1, ["地板"] = 1, ["地板价"] = 1, ["其它"] = 1, ["其他"] = 1, ["门票"] = 1, ["拍"] = 1,
    entry = 1, fee = 1, floor = 1, bid = 1, min = 1, other = 1, others = 1, rest = 1, lv = 1, lvl = 1, ["lv."] = 1 }
local function m1(s, ...) for _, pat in ipairs({ ... }) do local v = s:match(pat); if v then return tonumber(v) end end end
function DC.ParseGdkp(msg)
    local t = lowerAscii(DC.StripTag(strip(clean(msg) or "")))
    if type(t) ~= "string" or t == "" then return nil end
    -- ⛔ 只用 [ ] / [0-9] 字节范围，别用 %s / %d：跟区域设置走，中文的续字节（如 0xA0）可能被当成空白
    local s = t:gsub("：", " "):gsub("，", " "):gsub("、", " "):gsub("。", " "):gsub("[,:;/|\t]", " ")
    local tight = s:gsub(" ", "")
    if not (has(tight, GK_WORDS) or tight:find("开门[0-9]") or tight:find("开门费[0-9]") or tight:find("地板[0-9]") or tight:find("地板价[0-9]") or tight:find("[0-9]g起")) then return nil end
    local g = { items = {} }
    g.entry = m1(s, "开门费 *([0-9]+)", "开门 *([0-9]+)", "门票 *([0-9]+)", "fee *([0-9]+)", "entry *([0-9]+)")
    g.floor = m1(s, "地板价 *([0-9]+)", "地板 *([0-9]+)", "min *bid *([0-9]+)", "floor *([0-9]+)")
    g.other = m1(s, "其它 *([0-9]+)", "其他 *([0-9]+)", "others? *([0-9]+)", "rest *([0-9]+)")
    g.rule = s:match("(流拍[^ ]*)") or s:match("(unsold[a-z >%-]*[a-z])")
    for name, num in s:gmatch("([^ 0-9]+) *([0-9]+)") do
        name = name:gsub("^g", ""):gsub("^起", ""):gsub("^起", "")
        num = tonumber(num)
        -- 人数（缺T1 / 4=1 / 等级 58-60）不是物品：价 ≤ 4、「缺 / 来 / 差」开头、没字母汉字的都跳过
        if num and num > 4 and not GK_SKIP[name] and name:find("[a-z\128-\255]") and not name:find("[=%-%+%.]")
            and not (name:find("^缺") or name:find("^来") or name:find("^差") or name:find("开门") or name:find("地板") or name:find("其它") or name:find("其他") or name:find("门票")) then
            g.items[#g.items + 1] = { name, num }
        end
    end
    return g
end
-- 求组列表一行里的短写：「开门10G 地板20」；悬停表格：每个解析到的字段一行（解析不出的不写）
function DC.GdkpBrief(g)
    local o = {}
    if g.entry then o[#o + 1] = string.format(L("开门%dG", "Entry %dg"), g.entry) end
    if g.floor then o[#o + 1] = string.format(L("地板%d", "Min bid %d"), g.floor) end
    return table.concat(o, " ")
end
function DC.GdkpTip(g)
    local o = {}
    local function add(k, v) if v then o[#o + 1] = "|cffffcc66" .. k .. "|r  " .. v end end
    add(L("开门费", "Entry fee"), g.entry and (g.entry .. "G"))
    add(L("地板价", "Min bid"), g.floor and (g.floor .. "G"))
    local it = {}
    for _, x in ipairs(g.items or {}) do it[#it + 1] = x[1] .. " " .. x[2] end
    add(L("起拍", "Start bids"), #it > 0 and table.concat(it, "  ·  ") or nil)
    add(L("其它", "Others"), g.other and (g.other .. L("G起", "g+")) or nil)
    add(L("规则", "Rule"), g.rule)
    return o
end




-- 11-28 用户「组队页要支持 G团」：rec.gdkp[副本名] = { on, entry, floor, rules, pass }（按副本记住；只做喊话，不记账不收钱）
--   公开接口（_RaidComp 等也用）：DC.Gdkp(key, make) → 设置表（key = 副本名，缺省 = 当前组队副本）；DC.GdkpText(key) → 话术片段，没开 = ""
local GK_PASS = { floor = { "流拍算地板", "unsold = min bid" }, lead = { "流拍归团长", "unsold to leader" }, rebid = { "流拍重拍", "unsold re-bid" } }
local GK_ORDER = { "floor", "lead", "rebid" }
function DC.Gdkp(key, make)
    if not key then local d = DC.RecDungeon(); key = d and d.n end
    local r = DC.DB().rec
    if not key then return nil end
    if make then r.gdkp = r.gdkp or {}; r.gdkp[key] = r.gdkp[key] or {} end
    return r.gdkp and r.gdkp[key] or nil
end
function DC.CycleGkPass()
    local g = DC.Gdkp(nil, true)
    local cur = g.pass or "floor"
    for i, k in ipairs(GK_ORDER) do if k == cur then g.pass = GK_ORDER[i % #GK_ORDER + 1]; break end end
    return g.pass
end
function DC.GdkpText(key)
    local g = DC.Gdkp(key)
    if type(g) ~= "table" or not g.on then return "" end
    local function n(v) return (trimS(v):gsub("[gG]$", "")) end
    local out = { CL("G团", "GDKP") }
    if n(g.entry) ~= "" then out[#out + 1] = string.format(CL("开门%sG", "entry %sg"), n(g.entry)) end
    if n(g.floor) ~= "" then out[#out + 1] = string.format(CL("地板%s起", "min bid %sg"), n(g.floor)) end
    if trimS(g.rules) ~= "" then out[#out + 1] = trimS(g.rules) end
    local p = GK_PASS[g.pass or "floor"]
    if p then out[#out + 1] = CL(p[1], p[2]) end
    return table.concat(out, " ")
end
-- ---------- 11-28 用户「可以先选目前要什么职业，数量」：按副本记 职业数量 + 职责数量 → 缺口（= 设定 − 队伍里已有）----------
--   存档 rec.need[副本名] = { class = { MAGE = 1… }, role = { tank = 2 | true | false… } }
--   role：数字 = 要几个，true = 要（不限数），false = 不要，nil = 跟老的「需要」开关（rec.roles）
--   公开接口（_RaidComp 用，挂 ns.DC = ns.DungeonChat）：key = 副本名，缺省 = 当前组队副本
--     DC.Needs(key) → 还缺几个 { class = { MAGE = 1… }, role = { tank = 1, heal = 0, dps = 2 } }（= 设定 − 队里已有；「要（不限数）」算 1）
--     DC.SetNeeds(key, tbl) ← 团长要的总数（同结构；role 也可给 true / false），写入后界面重算缺口
--     DC.NeedSet(key) → 设定原样（不建档）；DC.Gaps(set, party, legacy) → 缺口（纯函数）
local RK = { TANK = "tank", HEALER = "heal", DAMAGER = "dps" }
local ROLES3 = { "TANK", "HEALER", "DAMAGER" }
local function mainRole(c) return (PURE_DPS[c or ""] and "DAMAGER") or (c == "PRIEST" and "HEALER") or nil end
local function recKey(key) if key then return key end local d = DC.RecDungeon(); return d and d.n end
function DC.NeedSet(key)
    key = recKey(key)
    local r = DC.DB().rec
    local n = key and r.need and r.need[key]
    return { class = n and n.class or {}, role = n and n.role or {}, x = n and n.x or nil }
end
function DC.SetNeeds(key, t)
    key = recKey(key)
    if not key or type(t) ~= "table" then return false end
    local c, ro = {}, {}
    for k, v in pairs(type(t.class) == "table" and t.class or {}) do v = tonumber(v); if CLS_CN[k] and v and v ~= 0 then c[k] = v < 0 and -1 or math.min(9, math.floor(v)) end end   -- 12-06 -1 = 不要
    for k, v in pairs(type(t.role) == "table" and t.role or {}) do
        if k == "tank" or k == "heal" or k == "dps" then
            if type(v) == "boolean" then ro[k] = v else v = tonumber(v); if v then ro[k] = v > 0 and math.min(9, math.floor(v)) or false end end
        end
    end
    local r = DC.DB().rec
    r.need = r.need or {}
    -- x = 团长在这个副本明确设过（点过职业数量 / 「需要」按钮，或 SetNeeds 写过）：只有设过才会回「XX已满」
    r.need[key] = (next(c) or next(ro)) and { class = c, role = ro, x = true } or nil
    if DC.panel then pcall(DC.Render) end
    return true
end
-- 11-29 用户「黑石塔上10人，别乱说，5人判断是错误的」「包括反问」：副本人数上限（默认 5；黑石塔上层 10）→ 满员判断 / 「现在N/M」/ 自动反问 / 集合石都按它
local SIZE = { ["黑石塔上层"] = 10 }
function DC.GroupMax(d)
    d = d or (DC.RecDungeon and DC.RecDungeon())
    return type(d) == "table" and SIZE[d.n] or 5
end
-- 队伍里的人（含自己）：{ { cls, role（分配了才有）}… }；团队（10 人本）按 raid1..N（⛔ 别给 DC 加键：过 256 哈希部分翻倍）
function DC.PartyList()
    local o, us = {}, { "player", "party1", "party2", "party3", "party4" }
    if IsInRaid and clean(select(2, pcall(IsInRaid))) then us = {}; for i = 1, DC.PartyCount() do us[i] = "raid" .. i end end
    for _, u in ipairs(us) do
        local ok, e = pcall(UnitExists or function() end, u)
        if u == "player" or (ok and clean(e)) then
            local c, ro
            if UnitClass then local _; _, c = UnitClass(u) end
            if UnitGroupRolesAssigned then local okR, v = pcall(UnitGroupRolesAssigned, u); ro = okR and clean(v) or nil end
            o[#o + 1] = { cls = clean(c), role = RK[ro or ""] and ro or nil }
        end
    end
    return o
end
-- 缺口（纯函数）→ { class = { MAGE = 缺几 }, role = { TANK = 缺几 | true（要，不限数）| 0 }, classOn = 设了职业数量, derived = { 职业带出来的职责 } }
--   队友的职责：分配了用分配的；没分配按职业猜（纯输出 → 输出，牧师 → 治疗；德 / 骑 / 萨 / 战猜不了不算）
function DC.Gaps(set, party, legacy)
    local have, hr = {}, {}
    for _, m in ipairs(party or {}) do
        if m.cls then have[m.cls] = (have[m.cls] or 0) + 1 end
        local rr = m.role or mainRole(m.cls)
        if rr then hr[rr] = (hr[rr] or 0) + 1 end
    end
    local g = { class = {}, role = {}, classOn = false, derived = {}, explicit = set.x and true or false, ban = {} }
    for c, n in pairs(set.class or {}) do n = tonumber(n) or 0; if n > 0 then g.classOn = true; g.class[c] = math.max(0, n - (have[c] or 0)) elseif n < 0 then g.ban[c] = true end end
    for _, R in ipairs(ROLES3) do
        local v = (set.role or {})[RK[R]]
        if v == nil and legacy and not g.classOn then v = legacy[R] and true or false end
        if type(v) == "number" then g.role[R] = math.max(0, v - (hr[R] or 0)) else g.role[R] = v and true or 0 end
    end
    -- 联动：还缺的职业只能打一个职责（纯输出 / 牧师）→ 这个职责也算要（别出现「缺法师1」却「输出已满」）
    for c, n in pairs(g.class) do local mr = mainRole(c); if n > 0 and mr and g.role[mr] == 0 then g.role[mr] = true; g.derived[mr] = true end end
    return g
end
local function needOn(v) return v == true or (tonumber(v) or 0) > 0 end
-- 对方要不要（纯函数）：g = DC.Gaps；cls = 他的职业（nil = 不知道）；stated = 他说了的职责；n = 队伍人数；pick = 老的职业「要 / 不要」
--   → "full"（满员）/ "no"（已满，第二个返回 = 满了的职业 / 职责名）/ "ask"（要问）/ "ok"（要他）；第三个返回 = 他能补的职责
--   能打多个职责的职业没说职责：只要还缺任一他能打的就不算满（回话里问职责）
function DC.Verdict(g, cls, stated, n, pick)
    if (n or 0) >= DC.GroupMax() then return "full" end
    if cls and g.ban and g.ban[cls] then return "no", DC.ClsName(cls, nil, true), nil, true end   -- 12-06 右键设了「不要」
    -- 11-28 用户「会把人赶走」：团长没在这个副本明确设过数量 = 只问缺的信息，不说谁满了、不标灰
    if not g.explicit then return "ask" end
    if g.classOn then
        if not cls then return "ask" end
        if (g.class[cls] or 0) <= 0 then return "no", DC.ClsName(cls, nil, true) end
    elseif pick and cls then
        local want = false
        for _, v in pairs(pick) do if v == "want" then want = true end end
        if pick[cls] == "no" or (want and pick[cls] ~= "want") then return "no", DC.ClsName(cls, nil, true) end
    end
    local need, any = {}, false
    for _, R in ipairs(ROLES3) do if needOn(g.role[R]) then need[R] = true; any = true end end
    if not any and not g.classOn then need = { TANK = true, HEALER = true, DAMAGER = true } end
    local said = stated and next(stated) ~= nil
    local can, fit = {}, {}
    for _, R in ipairs(ROLES3) do
        if (said and stated[R]) or (not said and (not cls or DC.CanRole(R, cls))) then can[#can + 1] = R end
    end
    for _, R in ipairs(can) do if need[R] then fit[#fit + 1] = R end end
    if #fit == 0 and not g.classOn then
        local nm = {}
        for _, R in ipairs(can) do nm[#nm + 1] = DC.RoleName(R, true) end
        return "no", table.concat(nm, CL("、", "/"))
    end
    if not cls or (not said and #fit > 1) then return "ask", nil, fit end
    return "ok", nil, fit
end
-- 「现在缺输出（法师1），坦克、治疗已满」（对外说的话）；什么都没设 = ""
function DC.NeedLine(g)
    local need, full, cl = {}, {}, {}
    for _, R in ipairs(ROLES3) do
        local v, nm = g.role[R], DC.RoleShout(R)
        if v == true then need[#need + 1] = nm elseif needOn(v) then need[#need + 1] = nm .. v else full[#full + 1] = nm end
    end
    for _, c in ipairs(DC.CLS_ORDER) do local k = g.class[c]; if k and k > 0 then cl[#cl + 1] = DC.ClsShout(c) .. k end end
    if #need == 0 and #cl == 0 then return "" end
    local s = CL("现在缺", "need ") .. table.concat(need, CL("、", "/")) .. (#cl > 0 and (CL("（", " (") .. table.concat(cl, CL("、", "/")) .. CL("）", ")")) or "")
    if #full > 0 and g.explicit then s = s .. CL("，", ", ") .. table.concat(full, CL("、", "/")) .. CL("已满", " full") end
    return s
end
-- 喊话里的「缺法师1 术士1 治疗1」（有数量才用；职业带出来的职责不重复写）；没设数量 = nil（走老的「缺坦克、治疗」）
function DC.NeedShout(set, g)
    local pos = next(set.role) ~= nil
    for _, v in pairs(set.class) do if (tonumber(v) or 0) > 0 then pos = true end end
    if not pos then return nil end   -- 12-06 只设了「不要」：老喊话 DC.ClsText 写「不要盗贼」
    local it, cl, kk, sum, by = {}, {}, {}, 0, {}
    for _, c in ipairs(DC.CLS_ORDER) do local k = g.class[c]; if k and k > 0 then cl[#cl + 1] = DC.ClsShout(c); kk[#cl] = k; sum = sum + k; by[mainRole(c) or 0] = true end end
    -- 12-04 用户截图（4=1 还喊「缺FS1 SS1 DPS」）「bug了」：空位比还缺的职业少 → 「缺FS/SS1」（哪个来都行）；
    --   只缺一个职业也不超过空位；还缺的职业本来就只能打输出（法 / 术 / 猎 / 贼）就不再跟一个「DPS」
    local open = math.max(0, DC.GroupMax() - DC.PartyCount())
    if #cl > 1 and open > 0 and sum > open then it[1] = table.concat(cl, "/") .. open
    else for i, n in ipairs(cl) do it[i] = n .. (open > 0 and math.min(kk[i], open) or kk[i]) end end
    for _, R in ipairs(ROLES3) do
        local v = g.role[R]
        if v == true and not g.derived[R] and not by[R] then it[#it + 1] = DC.RoleShout(R) elseif type(v) == "number" and v > 0 then it[#it + 1] = DC.RoleShout(R) .. v end
    end
    return #it > 0 and (CL("缺", "LF ") .. table.concat(it, " ")) or CL("缺人", "LF more")
end
function DC.CurGaps(key) return DC.Gaps(DC.NeedSet(key), DC.PartyList(), DC.DB().rec.roles) end
function DC.Needs(key)
    local g = DC.CurGaps(key)
    local o = { class = {}, role = {} }
    for c, n in pairs(g.class) do if n > 0 then o.class[c] = n end end
    for R, k in pairs(RK) do local v = g.role[R]; o.role[k] = v == true and 1 or (tonumber(v) or 0) end
    return o
end
-- 界面：职业图标 左键 +1 / 右键 -1（0 = 不设，再右键 = 不要 -1）；「需要」按钮 左键往后 / 右键往前：不要 → 要 → 1 → 2 → 3
function DC.AddClsNeed(c, d)
    local s = DC.NeedSet()
    local cl = {}
    for k, v in pairs(s.class) do cl[k] = v end
    -- 12-04 用户截图（法师角上 1，喊话里却没有 FS）「这里有FS，为啥不算下面」：角上数字改成「还缺几个」（= 设定 − 队里已有，和喊话一致），
    --   点一下按还缺的 ±1：左键 = 再多要一个；右键 = 少要一个，还缺 0 时再点 = 不设
    local have, cur = 0, cl[c] or 0
    for _, m in ipairs(DC.PartyList()) do if m.cls == c then have = have + 1 end end
    --   12-06 用户「点右键不能设置不要？」：不设（0）再右键 = 不要（-1，叠红 ×、自动回复「这次不要盗贼」）；不要时左键 = 回到不设
    if d > 0 then cl[c] = cur < 0 and 0 or math.min(DC.GroupMax(), math.max(cur, have) + 1)
    else cl[c] = (cur > have and cur - 1) or (cur > 0 and 0) or -1 end
    DC.DB().rec.cls = nil   -- 老的「要 / 不要」换成数量后不再用
    return DC.SetNeeds(nil, { class = cl, role = s.role })
end
local RSEQ = { false, true, 1, 2, 3 }
function DC.RoleVal(R)
    local v = DC.NeedSet().role[RK[R]]
    if v == nil then v = DC.DB().rec.roles[R] and true or false end
    return v
end
function DC.StepRole(R, d)
    local s, v, i = DC.NeedSet(), DC.RoleVal(R), 1
    for j, x in ipairs(RSEQ) do if x == v then i = j end end
    v = RSEQ[(i - 1 + d) % #RSEQ + 1]
    local ro = {}
    for k, x in pairs(s.role) do ro[k] = x end
    ro[RK[R]] = v
    DC.DB().rec.roles[R] = (v ~= false) or nil   -- 老开关跟着（复制到聊天群 / 筛选也读它）
    return DC.SetNeeds(nil, { class = s.class, role = ro })
end


-- 11-28 用户截图「满级问装等」：组队副本建议上限 60（或最低等级拉到 60）= 满级本 → 喊话尾巴「M我带职责装等」、自动反问问装等、「报均级」变「报装等」
-- DC.MaxLv 定义在 _GroupUI DungeonChat.lua（11-28 挪回，_GroupRec 没加载时也要问装等）
-- 平均装等（纯函数）：get(槽位) → 装等, 是不是双手；1-17 号槽去掉衬衣(4)（战袍 19 不在里面），双手武器副手空着按两格算，总数按 16 格平均（空槽算 0）
-- 12-15 和内核 ItemLevel.lua 的 IL.Average 对齐官方口径：远程 / 圣物格(18) 不进平均（实测官方 640/16 = 40.00，旧 /17 写成 37.6）
function DC.CalcIlvl(get)
    local sum, two = 0, false
    for s = 1, 17 do
        if s ~= 4 then
            local il, t2 = get(s)
            il = tonumber(il) or 0
            if s == 16 then two = t2 and true or false end
            if s == 17 and il <= 0 and two then il = tonumber((get(16))) or 0 end
            sum = sum + math.max(0, il)
        end
    end
    return math.floor(sum / 16 + 0.5)
end
-- 12-15「报装等」和角色面板顶上 / 发给队长同一个数：先调内核 IL.Average（官方 GetAverageItemLevel 第二返回值优先，兜底 16 格）
function DC.MyIlvl()
    local IL = ns.ItemLevel
    if IL and IL.Average then
        local ok, v = pcall(IL.Average)
        v = ok and tonumber(v)
        if v and v > 0 then return math.floor(v + 0.5) end
    end
    if GetAverageItemLevel then
        local ok, a, e = pcall(GetAverageItemLevel)
        local v = ok and tonumber(e)
        if v and v > 0 then return math.floor(v + 0.5) end
    end
    if not (GetInventoryItemLink and ns.ItemInfo) then return nil end
    local v = DC.CalcIlvl(function(s)
        local link = GetInventoryItemLink("player", s)
        if not link then return nil end
        local _, _, _, il, _, _, _, _, loc = ns.ItemInfo(link)
        if GetDetailedItemLevelInfo then il = GetDetailedItemLevelInfo(link) or il end
        return il, loc == "INVTYPE_2HWEAPON"
    end)
    return v > 0 and v or nil
end
-- 密语里的装等（纯函数）：「装等58」「58装」「61装等」「物品等级大部分都是60+」「ilvl 60」→ 只认 20–120（无限 60 级装备的合理范围）；
--   「gs 1200」装备评分照收；「60级」「lv60」「111」不算
local IL_MIN, IL_MAX = 20, 120   -- ⛔ 只在这个文件用的常量一律 local：DC 表的键过 256 哈希部分翻倍（+10 KB）
function DC.TextIlvl(text)
    if type(text) ~= "string" then return nil end
    local t = lowerAscii(text)
    local x = tonumber(t:match("装等 *([0-9]+)") or t:match("([0-9]+) *装") or t:match("物品等级[^0-9]*([0-9]+)") or t:match("i *lvl *([0-9]+)")
        or t:match("([0-9]+) *ilvl") or t:match("ilv *([0-9]+)"))
    if x then return (x >= IL_MIN and x <= IL_MAX) and x or nil end
    x = tonumber(t:match("%f[a-z]gs *([0-9]+)") or t:match("([0-9]+) *gs%f[^a-z]"))
    if x and x >= IL_MIN and x < 10000 then return x end
end
-- 11-28 用户截图「等级和装等分开列」：按他说过的每一句（旧到新）拆 等级 / 装等（纯函数）
--   texts = 说过的话；askIl = 问过他装等（满级本）；lv0 = 公会 / 附近读到的等级 → 等级, 装等
--   「60.56」「60/56」= 60 级 56 装等；「装等58」「58装」= 装等；「60本地DZ」「25级」= 等级（DC.TextLevel）；
--   「1」「11」「111」「1111」= 我来（不是等级也不是装等）；问过装等后光回一个数：≤60 且跟已知等级一样 = 等级，否则在 20–120 = 装等
function DC.ParseLvIl(texts, askIl, lv0)
    local lv, il = lv0, nil
    for _, t in ipairs(texts or {}) do
        local s = lowerAscii(tostring(t or ""))
        if not s:find("^ *1+ *$") then
            local a, b = s:match("^ *([0-9][0-9]?) *[%./] *([0-9][0-9]?[0-9]?)")
            a, b = tonumber(a), tonumber(b)
            local x = DC.TextIlvl(s)
            local n = tonumber(s:match("^ *([0-9][0-9]?[0-9]?) *$"))
            if a and b and a >= 1 and a <= 60 and b >= IL_MIN and b <= IL_MAX then lv, il = a, b
            elseif x then il = x
            elseif n then
                if askIl and not (n <= 60 and n == lv) and n >= IL_MIN and n <= IL_MAX then il = n end
            elseif not (s:find("装", 1, true) or s:find("ilv", 1, true) or s:find("物品等级", 1, true)) then   -- 说的是装等但数不对（「装等5」）：也别当等级
                lv = DC.TextLevel(s) or lv
            end
        end
    end
    return lv, il
end
-- 一行的人 → 等级, 装等（DungeonChat.lua DC.LevelOf 调；集合石散人不从话里认，用集合石读到的等级）
function DC.LvIl(p, lv0)
    if p.ch then return lv0 or rawget(p, "lv"), nil end
    local askIl = rawget(p, "asked") and DC.MaxLv()
    -- 记下的等级（小核：问等级后光回一个数 / 上回认出来的）当已知等级；问装等时不用（那时光回的数可能是装等）
    local lv, il = DC.ParseLvIl(p.hist or { p.text }, askIl, lv0 or (not askIl and rawget(p, "lv")) or nil)
    return lv, il
end
-- 11-28 用户「所在位置单独一列」：只用已有的 —— 集合石读到的地区、公会 / 同队名单里的地区、他话里说的「本地」「在XX」；读不到 = nil
local POS_NO = { "线", "吗", "不", "的", "这", "哪", "呢", "我", "打", "做", "刷", "等", "路", "外", "忙", "弄", "家", "上", "下", "队", "组", "吧" }
local function textPos(text)
    local s = tostring(text or "")
    if s:find("本地", 1, true) then return L("本地", "local") end
    local a = s:find("在", 1, true)
    if not a then return nil end
    local z = s:sub(a + 3):match("^([\228-\233][\128-\191][\128-\191][\228-\233][\128-\191][\128-\191][\228-\233]?[\128-\191]?[\128-\191]?[\228-\233]?[\128-\191]?[\128-\191]?)")
    if not z then return nil end
    for _, w in ipairs(POS_NO) do if z:sub(1, #w) == w then return nil end end
    for i = 7, #z, 3 do   -- 第 3 个字起碰到语气 / 动作字就截（「在暴风城等你」→ 暴风城）
        for _, w in ipairs(POS_NO) do if z:sub(i, i + 2) == w then return z:sub(1, i - 1) end end
    end
    return z
end
function DC.PosOf(p)
    local e = rawget(p, "lfg")
    if type(e) == "table" and e.area then return e.area end
    local GL = ns.GuildChatLevel
    if GL and GL.Info and p.author then local ok, _, z = pcall(GL.Info, p.author); if ok and type(z) == "string" and z ~= "" then return z end end
    if p.ch then return nil end
    local hist = p.hist or { p.text }
    for i = #hist, 1, -1 do local z = textPos(hist[i]); if z then return z end end
end


-- 11-28 用户「根据设置自动汇报职业 已满」：按组队页的 职业 / 职责数量 + 队伍现有人算缺口（DC.Verdict）→
--   满员「已满员，谢谢」/ 他的职业职责已满「抱歉老哥，输出已满，下次一起~」/ 缺信息「老哥报下等级和职责哈…，现在缺输出（法师1），坦克、治疗已满」/ 都齐了「收到老哥，稍等~」（不自动邀请，不许诺拉人）
--   满级本问装等不问等级；问话里一律带「报下」（对方插件认得出、不来回问）。集合石散人（p.lfg，打招呼用）只要问话那部分
function DC.AskText(p, g)
    local r = DC.DB().rec
    g = g or DC.CurGaps()
    local kind, why, fit, ban = DC.Verdict(g, p.cls, p.roles, DC.PartyCount(), r.cls)
    local lfgRow = rawget(p, "lfg")
    if kind == "full" and not lfgRow then return CL("老哥抱歉，已满员，谢谢~", "Sorry, we're full - thanks!"), kind end
    if kind == "no" and ban and not lfgRow then return string.format(CL("抱歉老哥，这次不要%s，下次一起~", "Sorry, no %s this time - next time!"), why or ""), kind end
    if kind == "no" and not lfgRow then return string.format(CL("抱歉老哥，%s已满，下次一起~", "Sorry, %s full - next time!"), why or ""), kind end
    local max = DC.MaxLv()
    local dd = DC.RecDungeon()
    local noLv = not (dd and dd.raid) and not (max and DC.IlvlOf(p) or (not max and DC.LevelOf(p)))   -- 12-14 团本只问职责，不问等级 / 装等
    local noRole = #(DC.RolesOf(p)) == 0 or (fit and #fit > 1 and not next(p.roles or {})) or false
    local it = {}
    if not p.cls and g.classOn then it[#it + 1] = CL("职业", "class") end
    if noLv then it[#it + 1] = max and CL("装等", "iLvl") or CL("等级", "level") end
    if noRole then it[#it + 1] = CL("职责", "role") end
    if #it == 0 then
        if lfgRow or not g.explicit then return nil end   -- 没明确设过数量：信息齐了就和以前一样不回
        return CL("收到老哥，稍等~", "Got it - one sec!"), "ok"   -- 11-28 用户「这是什么BUG」：插件不自动邀请，别说「马上拉你」
    end
    local s = #it == 3 and (it[1] .. CL("、", ", ") .. it[2] .. CL("和", " and ") .. it[3]) or table.concat(it, CL("和", " and "))
    local ex = (noLv and noRole) and (max and CL("（比如 58装 奶 / 60装 T）", " (e.g. 58 ilvl healer)") or CL("（比如 25奶 / 28T / 30输出）", " (e.g. 25 healer / 28 tank / 30 dps)"))
        or ((noRole and #it == 1) and CL("（T / 奶 / 输出）", " (tank / healer / dps)")) or ""
    local nl = lfgRow and "" or DC.NeedLine(g)
    return CL("老哥报下", "Hi, what's your ") .. s .. CL("哈", "?") .. ex .. (nl ~= "" and (CL("，", " - ") .. nl) or ""), "ask"
end


-- 11-28 组队页「副本：」下拉（单选）：全部副本按等级排，适合你等级的绿字、当前的金框；点了别的副本 = 换副本 + 清空「来密我的人」
function DC.RenderRecMenu()
    local R = DC.panel and DC.panel.rec
    if not R then return end
    local f = rawget(R, "recPop")
    if not f then f = popFrame(R, -26, L("选副本（换副本会清空下面「来密我的人」）", "Pick a dungeon (switching clears the whisper list)")); rawset(R, "recPop", f) end
    local btns, W = rawget(f, "_btns"), (rawget(R, "w") or 380) - 16
    local cols = W >= 560 and 3 or 2
    local cw = math.floor((W - 6 * (cols - 1)) / cols)
    local lv = tonumber(clean(UnitLevel and UnitLevel("player"))) or 0
    local _, cur = DC.RecDungeon()
    local items = {}
    for i, d in ipairs(DC.Dungeons()) do
        local b = btns[i]
        if not b then b = seg(f, "", cw, nil); b:SetHeight(20); btns[i] = b end
        b:SetWidth(cw)
        local c = (i - 1) % cols
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8 + c * (cw + 6), -30 - math.floor((i - 1) / cols) * 22); b:Show()
        local fit = DC.FitsLevel(d, lv)
        b:SetText((fit and "|cff33ff99" or "") .. (ns.zh and ns.TD(d.n) or d.en or d.n) .. " " .. d.lo .. "-" .. d.hi .. (fit and "|r" or ""))
        sel(b, i == cur)
        b:SetScript("OnClick", function() DC.PickRecDungeon(i); f:Hide(); DC.Render() end)
        items[#items + 1] = { n = d.n, fit = fit, cur = i == cur }
    end
    f:SetHeight(36 + math.ceil(#DC.Dungeons() / cols) * 22)
    rawset(f, "items", items)
end
function DC.ToggleRecMenu()
    DC.RenderRecMenu()
    local f = DC.panel and rawget(DC.panel.rec, "recPop")
    if f then f:SetShown(not f:IsShown()) end
end


-- 11-28 用户「窗口可以展开点，放大点」「多展现一些信息」：组队窗口能拖宽高 → 面板按实际宽高重排（列表 / 说的话列吃掉多出来的宽，列表吃掉多出来的高）
function DC.Relayout(P)
    local w = tonumber(P.GetWidth and P:GetWidth()) or 0
    local h = tonumber(P.GetHeight and P:GetHeight()) or 0
    if w < 300 then w = rawget(P, "bw") or 400 end
    if h < 300 then h = rawget(P, "bh") or 498 end
    if rawget(P, "lw") == w and rawget(P, "lh") == h then return end
    rawset(P, "lw", w); rawset(P, "lh", h)
    local iw, S, R = w - 20, P.seek, P.rec
    local lw = iw - 24
    S:SetSize(iw, h - 40); rawset(S, "w", iw); S.listW = lw
    S.dgBtn:SetWidth(iw - 74 - 98 - 60); S.sf:SetSize(lw, h - 122 - 12); S.list:SetWidth(lw)
    S.empty:SetWidth(iw - 30); S.status:SetWidth(iw - 104)
    for _, r in ipairs(rawget(S.list, "_rows") or {}) do r:SetWidth(lw) end
    local f = rawget(S, "dgPop"); if f then f:SetWidth(iw) end
    R:SetSize(iw, h - 40); R.w, R.listW = iw, lw
    local sw = math.floor((iw - 148) / 2)
    R.sLo:SetWidth(sw); R.sHi:SetWidth(sw)
    R.hiTxt:ClearAllPoints(); R.hiTxt:SetPoint("TOPLEFT", sw + 82, -32)
    R.sHi:ClearAllPoints(); R.sHi:SetPoint("TOPLEFT", sw + 148, -30)
    R.chanBox:SetWidth(iw - 50); R.lower:SetSize(iw, h - 40 - R.lowY); R.ebg:SetWidth(iw - 98)
    R.gkRuleBg:SetWidth(math.max(80, iw - 340)); R.gk:SetWidth(iw)
    R.rf:SetWidth(lw); R.repHead:SetWidth(lw); R.rsf:SetWidth(lw); R.rep:SetWidth(lw); R.repEmpty:SetWidth(iw - 32)
    f = rawget(R, "recPop"); if f then f:SetWidth(iw) end
    for _, r in ipairs(rawget(R.rep, "_trows") or {}) do r:SetWidth(lw); r.full:SetWidth(lw - 12) end
    DC.SetNameW(lw)   -- 列宽跟着表宽（表头 / 各行在 renderRecruit 里按 DC.COLV 挪）
end

-- 组队页「职业」那排最右的 G团开关 + 开了才出的 开门 / 地板 / 起拍 / 流拍 一排（ns.BuildDungeonPanel 里调）
function DC.BuildRecExtras(R, innerW)
    -- 11-28 G团（金币拍卖团）：「职业」这排最右开关；开了下面多一排 开门费 / 地板价 / 起拍规则 / 流拍（按副本记）
    R.gkBtn = seg(R, L("G团", "GDKP"), 56, function() local g = DC.Gdkp(nil, true); g.on = (not g.on) or nil; DC.Render() end)
    R.gkBtn:SetPoint("TOPRIGHT", 0, -82)
    tip(R.gkBtn, L("G团（金币拍卖团）", "GDKP"), L("开了喊话里带「G团 开门10G 地板20起 主手100 其它10G起 流拍算地板」。插件只帮你把规则写进喊话，拍卖和分金由团长自己安排", "Adds your GDKP terms to the shout. Auctions and payouts are up to the raid leader"))
    R.gk = CreateFrame("Frame", nil, R); R.gk:SetPoint("TOPLEFT", 0, -110); R.gk:SetSize(innerW, 22); R.gk:Hide()
    R.gkEdits = {}
    local gx = 0
    for _, it in ipairs({ { "entry", L("开门", "Entry"), 44 }, { "floor", L("地板", "Min bid"), 44 }, { "rules", L("起拍", "Bids"), 0 } }) do
        local lab = R.gk:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); lab:SetPoint("TOPLEFT", gx, -4); lab:SetText(it[2])
        local bw = it[3] > 0 and it[3] or 200
        local bg = CreateFrame("Frame", nil, R.gk, BackdropTemplateMixin and "BackdropTemplate" or nil)
        bg:SetPoint("TOPLEFT", gx + 40, 0); bg:SetSize(bw, 20)
        if bg.SetBackdrop then
            bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
            bg:SetBackdropColor(0, 0, 0, 0.5); bg:SetBackdropBorderColor(0.3, 0.3, 0.32, 1)
        end
        local e = CreateFrame("EditBox", nil, bg)
        e:SetPoint("TOPLEFT", 4, 0); e:SetPoint("BOTTOMRIGHT", -4, 0)
        e:SetAutoFocus(false); e:SetFontObject(GameFontHighlightSmall); e:SetMaxLetters(it[3] > 0 and 6 or 80)
        local k = it[1]
        local function save(self) local g = DC.Gdkp(nil, true); local v = self:GetText(); g[k] = (v ~= "" and v) or nil; self:ClearFocus(); DC.Render() end
        e:SetScript("OnEnterPressed", save); e:SetScript("OnEditFocusLost", save)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); DC.Render() end)
        R.gkEdits[k] = e
        if k == "rules" then R.gkRuleBg = bg end
        gx = gx + 40 + bw + 10
    end
    tip(R.gkRuleBg, L("起拍规则", "Start bids"), L("原样写进喊话，例如「主手100 副手50 其它10G起」；回车保存", "Goes into the shout as typed, e.g. 'MH 100 OH 50 rest 10g+'; Enter to save"))
    R.gkPass = seg(R.gk, "", 104, function() DC.CycleGkPass(); DC.Render() end)
    R.gkPass:SetPoint("TOPRIGHT", 0, 0)
    tip(R.gkPass, L("流拍", "Unsold"), L("点一下切换：流拍算地板 → 流拍归团长 → 流拍重拍", "Click: unsold = min bid -> to leader -> re-bid"))
end
-- 画那一排；返回下面要往下挪多少（开了 26，没开 0）
function DC.RenderRecExtras(P)
    local gk = DC.Gdkp() or {}
    sel(P.gkBtn, gk.on and true or false)
    P.gk:SetShown(gk.on and true or false)
    if gk.on then
        for k, e in pairs(P.gkEdits) do if not e:HasFocus() then e:SetText(gk[k] or "") end end
        local ps = GK_PASS[gk.pass or "floor"]
        P.gkPass:SetText(L(ps[1], ps[2]) .. " |TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-3|t")
    end
    return gk.on and 26 or 0
end

DC.recReady = true
