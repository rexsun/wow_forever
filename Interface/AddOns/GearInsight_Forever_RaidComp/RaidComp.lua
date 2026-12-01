-- 副本配置助手 · 逻辑（11-28 用户「做，框架通用，数据先黑上」）—— 尽量写成纯函数（lupa 测：scripts/gi_forever_raidcomp_test.py）
--   数据 ns.RCData（RaidCompData.lua，生成器写）：caps = 能力（BUFF / 功能），dg[组队页副本名] = 人数 / 职责 / 缺口权重 / 首领 / 前置
--   流程：Members()（队伍 / 团队成员：职业 + 全名 + 职责）→ GuessRoles（没分配职责的按职业猜，标「？」）→ Eval（人数位置 / 覆盖表 / 配置分 / 下一个该招）
--     → ShoutText（招人话术）/ SeekText（求组：我能补的）
--   ⛔ 不发言：话术只填进组队页「会发」框（DC.SaveCustom）或给复制，玩家自己点发送；话里不带插件名
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or ns.RaidComp then return end
local RC = {}
ns.RaidComp = RC

local function CL(zh, en) return (ns.ChatL and ns.ChatL(zh, en)) or zh end
local function ask(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b = pcall(f, ...)
    if not ok or (a ~= nil and ns.Secret and ns.Secret(a)) then return nil end
    return a, b
end

RC.ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
RC.CAN = { WARRIOR = { T = 1, D = 1 }, PALADIN = { T = 1, H = 1, D = 1 }, DRUID = { T = 1, H = 1, D = 1 }, SHAMAN = { H = 1, D = 1 },
    PRIEST = { H = 1, D = 1 }, MAGE = { D = 1 }, WARLOCK = { D = 1 }, ROGUE = { D = 1 }, HUNTER = { D = 1 } }
-- 11-28 真数据：《无限》九职业两阵营都有（部落圣骑士、联盟萨满都常见）→ 不写死阵营职业；只按数据 providers.faction 走（false = 两边都算）
RC.SIDE = {}   -- 职业 → 只在这个阵营有（现在空；以后数据要按阵营限职业再填）
RC.ROLES = { "T", "H", "D" }
local ROLE_OF = { TANK = "T", HEALER = "H", DAMAGER = "D" }
RC.ROLE_OF = ROLE_OF
local NEED_ROLE = { T = "tank", H = "heal", D = "dps" }   -- 团长设定 DC.Needs(...).role 的键
RC.NEED_ROLE = NEED_ROLE

function RC.Data() return ns.RCData end
function RC.Dg(name) local d = ns.RCData; return d and d.dg and d.dg[name] or nil end
function RC.Has(name) return RC.Dg(name) ~= nil end
function RC.Cap(key) local d = ns.RCData; return d and d.caps and d.caps[key] or nil end
-- short = 短名（格子 / 话术：「耐力（真言术：韧）」→「耐力」；数据第 5、6 项），不给 = 全名（悬停）
function RC.CapName(key, chat, short)
    local c = RC.Cap(key)
    if not c then return key end
    local f = chat and CL or ns.L or CL
    if short and c[5] then return f(c[5], c[6] or c[5]) end
    return f(c[1], c[2])
end

-- 职业能不能给这个阵营提供这个能力 → nil / "y"（直接有）/ "q"（要天赋，不确定）
function RC.Gives(cap, cls, faction)
    local best
    for _, p in ipairs(cap and cap[4] or {}) do
        if p[1] == cls and (not p[2] or p[2] == faction) then
            if not p[3] then return "y" end
            best = "q"
        end
    end
    return best
end
-- 这个阵营有没有人能提供（没有 = 这一项不显示、不计分，比如部落的圣骑士祝福）
function RC.Possible(cap, faction)
    if cap and cap[3] == "key" then return true end
    for _, p in ipairs(cap and cap[4] or {}) do if not p[2] or p[2] == faction then return true end end
    return false
end
function RC.SideOk(cls, faction) return not RC.SIDE[cls] or not faction or RC.SIDE[cls] == faction end

-- 没分配职责的按职业猜（m.guess = true，界面标「？」）：只能打输出的职业算确定；混合职业先补坦克（战士 → 德鲁伊 → 圣骑士），再补治疗（牧师 → 萨满 → 德鲁伊 → 圣骑士），剩下算输出
function RC.GuessRoles(members, dg)
    local have = { T = 0, H = 0, D = 0 }
    local open = {}
    for _, m in ipairs(members) do
        local can = RC.CAN[m.cls or ""] or { D = 1 }
        if m.role and can[m.role] then
            m.guess = nil
        elseif not can.T and not can.H then
            m.role, m.guess = "D", nil
        else
            m.role = nil
            open[#open + 1] = m
        end
        if m.role then have[m.role] = have[m.role] + 1 end
    end
    local function pick(role, order)
        local want = dg and dg.r and dg.r[role] and dg.r[role][2] or 1
        for _, c in ipairs(order) do
            for _, m in ipairs(open) do
                if have[role] >= want then return end
                if not m.role and m.cls == c then m.role, m.guess = role, true; have[role] = have[role] + 1 end
            end
        end
    end
    pick("T", { "WARRIOR", "DRUID", "PALADIN" })
    pick("H", { "PRIEST", "SHAMAN", "DRUID", "PALADIN" })
    for _, m in ipairs(open) do if not m.role then m.role, m.guess = "D", true end end
    return members
end

-- 队伍 / 团队成员（含自己）：{ name, full, cls, role, me }；职责先读 UnitGroupRolesAssigned，自己没分配就用组队页「我的职责」
function RC.Members()
    local out = {}
    local function add(u, me)
        local _, cls = ask(UnitClass, u)
        if not cls then return end
        local full = ask(GetUnitName, u, true) or ask(UnitName, u) or "?"
        local role = ROLE_OF[ask(UnitGroupRolesAssigned, u) or ""]
        if me and not role then
            local DC = ns.DungeonChat
            local r = DC and DC.DB and rawget(DC.DB(), "role")
            role = ROLE_OF[r or ""]
        end
        out[#out + 1] = { name = (full:gsub("%-.*$", "")), full = full, cls = cls, role = role, me = me or nil }
    end
    add("player", true)
    if ask(IsInRaid) then
        for i = 1, 40 do
            local u = "raid" .. i
            if ask(UnitExists, u) and not ask(UnitIsUnit, u, "player") then add(u) end
        end
    else
        for i = 1, 4 do if ask(UnitExists, "party" .. i) then add("party" .. i) end end
    end
    return out
end

-- 钥匙：只认 dg.key（生成器取 kind=key 能力的 item / 第一条前置）；⛔ 别把所有前置都当钥匙（召唤瓦塔拉克的火盆不是）
function RC.HaveKey(dg)
    local id = dg and (dg.key or (dg.pre and dg.pre[1] and dg.pre[1][3]))
    local n = type(id) == "number" and id > 0 and ask(GetItemCount, id)
    return type(n) == "number" and n > 0
end
function RC.Boss(dg, key) for _, b in ipairs(dg and dg.b or {}) do if b[1] == key then return b end end end
-- 「WCL 590 场通关 · 11-18~11-26」（样例数据 → nil）
function RC.SampleText(dg)
    local w = dg and dg.w
    if not w then return nil end
    return string.format((ns.L or CL)("WCL %d 场通关 · %s~%s", "WCL %d clears · %s~%s"), w[1], w[2] or "", w[3] or "")
end

-- 核心：dg + 成员（已带 role）+ 阵营 + ctx{ key = 自己有没有钥匙 } →
--   { slots = { T/H/D = { have, min, rec, max, names = {m...} } }, free, cover = { { cap, w, st = y/q/n, who = {名字}, can = {职业} , why } },
--     score = 0-100, recs = { { cls, v, role, caps = {cap...} } } }
function RC.Eval(dg, members, faction, ctx)
    ctx = ctx or {}
    local res = { slots = {}, cover = {}, recs = {} }
    local size = dg.n or 5
    res.free = math.max(0, size - #members)
    for _, r in ipairs(RC.ROLES) do
        local v = dg.r and dg.r[r] or { 0, 0, 0 }
        res.slots[r] = { have = 0, min = v[1], rec = v[2], max = v[3], names = {} }
    end
    for _, m in ipairs(members) do
        local s = res.slots[m.role or "D"]
        s.have = s.have + 1
        s.names[#s.names + 1] = m
    end
    -- 覆盖表
    local sumW, gotW = 0, 0
    for _, n in ipairs(dg.need or {}) do
        local key, w = n[1], n[2] or 1
        local cap = RC.Cap(key)
        if cap and RC.Possible(cap, faction) then
            local row = { cap = key, w = w, why = { n[3], n[4] }, who = {}, can = {}, kind = cap[3], boss = {} }
            for i = 5, #n do row.boss[#row.boss + 1] = n[i] end
            local st = "n"
            if cap[3] == "key" then
                if ctx.key then st = "y"; row.who[1] = (members[1] and members[1].name) or "" elseif #members > 1 then st = "q" end
            elseif cap[3] == "offtank" then
                local cnt = 0
                for _, m in ipairs(members) do
                    if m.role ~= "H" and (RC.Gives(cap, m.cls, faction) or m.role == "T") then cnt = cnt + 1; row.who[#row.who + 1] = m.name end
                end
                st = cnt >= 2 and "y" or (cnt == 1 and "q" or "n")
            else
                for _, m in ipairs(members) do
                    local g = RC.Gives(cap, m.cls, faction)
                    if g then
                        row.who[#row.who + 1] = m.name .. (g == "q" and "?" or "")
                        if g == "y" then st = "y" elseif st ~= "y" then st = "q" end
                    end
                end
            end
            for _, c in ipairs(RC.ORDER) do if RC.SideOk(c, faction) and RC.Gives(cap, c, faction) then row.can[#row.can + 1] = c end end
            row.st = st
            res.cover[#res.cover + 1] = row
            sumW = sumW + w
            gotW = gotW + w * (st == "y" and 1 or st == "q" and 0.5 or 0)
        end
    end
    -- 配置分 = 40 × 职责到位比例 + 60 × 覆盖权重比例
    local recSum, recGot = 0, 0
    for _, r in ipairs(RC.ROLES) do
        local s = res.slots[r]
        recSum = recSum + s.rec
        recGot = recGot + math.min(s.have, s.rec)
    end
    local rf = recSum > 0 and recGot / recSum or 1
    local cf = sumW > 0 and gotW / sumW or 1
    res.score = math.floor(40 * rf + 60 * cf + 0.5)
    -- 下一个该招：职责缺口（低于最少 12 / 低于建议 8）+ Σ 能补的缺口权重（✗ 全算、？ 算一半；要天赋的再减半）
    if res.free > 0 then
        local must = 0
        for _, r in ipairs(RC.ROLES) do local s = res.slots[r]; must = must + math.max(0, s.min - s.have) end
        for oi, c in ipairs(RC.ORDER) do
            if RC.SideOk(c, faction) then
                local bestR, bestV = nil, -1
                local lr = ctx.needs and type(ctx.needs.role) == "table" and ctx.needs.role or nil
                for _, r in ipairs(RC.ROLES) do
                    local s = res.slots[r]
                    if RC.CAN[c][r] and s.have < s.max then
                        local v
                        if lr then v = (tonumber(lr[NEED_ROLE[r]]) or 0) > 0 and 12 or 0   -- 团长设了职责数量：只认团长要的职责
                        else v = (s.have < s.min and 12) or (s.have < s.rec and 8) or 0 end
                        if v > bestV then bestR, bestV = r, v end
                    end
                end
                -- 副坦没齐、这个职业能当副坦、坦克位还有空 → 按坦克招（副坦本来就是第二个坦克位）
                if bestR and bestR ~= "T" and RC.CAN[c].T and res.slots.T.have < res.slots.T.max and not (lr and (tonumber(lr.tank) or 0) <= 0) then
                    for _, row in ipairs(res.cover) do
                        if row.kind == "offtank" and row.st ~= "y" and RC.Gives(RC.Cap(row.cap), c, faction) then bestR = "T"; break end
                    end
                end
                local blocked = bestR and must >= res.free and not (res.slots[bestR].have < res.slots[bestR].min)
                if bestR and not blocked then
                    local v, caps = bestV, {}
                    local lc = ctx.needs and type(ctx.needs.class) == "table" and tonumber(ctx.needs.class[c]) or 0
                    if lc > 0 then v = v + 20 end   -- 团长设定要的职业排最前（高于职责缺口 12），再按覆盖表补
                    for _, row in ipairs(res.cover) do
                        if row.st ~= "y" and row.kind ~= "key" then
                            local g = RC.Gives(RC.Cap(row.cap), c, faction)
                            if g then
                                v = v + row.w * (row.st == "n" and 1 or 0.5) * (g == "q" and 0.5 or 1)
                                caps[#caps + 1] = row.cap
                            end
                        end
                    end
                    if v > 0 then res.recs[#res.recs + 1] = { cls = c, v = v, role = bestR, caps = caps, o = oi, lead = lc > 0 or nil } end
                end
            end
        end
        table.sort(res.recs, function(a, b)
            if a.v ~= b.v then return a.v > b.v end
            if #a.caps ~= #b.caps then return #a.caps > #b.caps end
            return a.o < b.o
        end)
    end
    return res
end

local CLS = { WARRIOR = { "战士", "Warrior" }, PALADIN = { "圣骑士", "Paladin" }, HUNTER = { "猎人", "Hunter" }, ROGUE = { "盗贼", "Rogue" },
    PRIEST = { "牧师", "Priest" }, SHAMAN = { "萨满", "Shaman" }, MAGE = { "法师", "Mage" }, WARLOCK = { "术士", "Warlock" }, DRUID = { "德鲁伊", "Druid" } }
function RC.ClsName(c, chat) local t = CLS[c] or { c, c }; return (chat and CL or ns.L or CL)(t[1], t[2]) end
local ROLE_SHOUT = { T = { "T", "T" }, H = { "奶", "Heal" }, D = { "DPS", "DPS" } }

-- G 团话术片段（组队页 G 团设置，DungeonChat 那边提供 DC.GdkpText(副本key, 副本名)；没有这个接口 / 没开 G 团 = nil）
function RC.Gdkp(dg, name)
    local DC = ns.DungeonChat or ns.DC
    local f = DC and DC.GdkpText
    if type(f) ~= "function" then return nil end
    local ok, s = pcall(f, dg and dg.k, name)
    if ok and type(s) == "string" and s:match("%S") then return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    return nil
end

-- 团长设定（组队页「要什么职业、几个」，DungeonChat 那边提供 DC.Needs(副本key, 副本名) → { class = { MAGE = 1 }, role = { tank = 1, heal = 0, dps = 2 } } 或 nil）
--   数量按「还缺几个」理解（同招人喊话「缺T1」）；没有这个接口 / 没设 = nil
function RC.Needs(dg, name)
    local DC = ns.DungeonChat or ns.DC
    local f = DC and DC.Needs
    if type(f) ~= "function" then return nil end
    local ok, t = pcall(f, dg and dg.k, name)
    if not ok or type(t) ~= "table" then return nil end
    local any = false
    for _, k in ipairs({ "class", "role" }) do
        if type(t[k]) == "table" then for _, v in pairs(t[k]) do if (tonumber(v) or 0) > 0 then any = true end end end
    end
    return any and t or nil
end
function RC.CanSetNeeds()
    local DC = ns.DungeonChat or ns.DC
    return DC ~= nil and type(DC.SetNeeds) == "function"
end
-- 「团长设定：法师1 牧师1 · T1 奶1 DPS2」
function RC.NeedsText(t)
    if not t then return nil end
    local p, r = {}, {}
    for _, c in ipairs(RC.ORDER) do local n = tonumber(type(t.class) == "table" and t.class[c]) or 0; if n > 0 then p[#p + 1] = RC.ClsName(c) .. n end end
    for _, k in ipairs(RC.ROLES) do
        local n = tonumber(type(t.role) == "table" and t.role[NEED_ROLE[k]]) or 0
        if n > 0 then r[#r + 1] = (ns.L or CL)(ROLE_SHOUT[k][1], ROLE_SHOUT[k][2]) .. n end
    end
    local s = table.concat(p, " ")
    if #r > 0 then s = s .. (s ~= "" and " · " or "") .. table.concat(r, " ") end
    return s ~= "" and s or nil
end
-- 按推荐生成团长设定：职责 = 建议人数还差几个；职业 = 推荐前 3（各 1 个，不超过空位）
function RC.SuggestNeeds(res)
    local t = { class = {}, role = {} }
    for _, k in ipairs(RC.ROLES) do local s = res.slots[k]; t.role[NEED_ROLE[k]] = math.max(0, math.min(s.rec, s.max) - s.have) end
    for i = 1, math.min(3, #res.recs, res.free) do t.class[res.recs[i].cls] = 1 end
    return t
end
function RC.ApplyNeeds(dg, name, res)
    local DC = ns.DungeonChat or ns.DC
    if not RC.CanSetNeeds() then return false end
    local ok = pcall(DC.SetNeeds, dg and dg.k, RC.SuggestNeeds(res), name)
    if ok and DC.Render then pcall(DC.Render) end
    return ok
end

-- 招人话术：「【黑石塔上层】10人 [G团片段] 缺T1 奶1(德鲁伊优先) AoE，有钥匙」；满员 / 什么都不缺 → nil
--   opts = { key = 带「有钥匙」, gdkp = G 团片段（nil = 不带）, caps = 最多带几个功能缺口（默认 2）, needs = 团长设定（职责数量照它） }
function RC.ShoutText(dg, res, opts)
    opts = opts or {}
    if res.free <= 0 then return nil end
    local top = res.recs[1]
    local parts, topUsed = {}, false
    for _, r in ipairs(RC.ROLES) do
        local s = res.slots[r]
        local lr = opts.needs and type(opts.needs.role) == "table" and opts.needs.role or nil
        local g = lr and (tonumber(lr[NEED_ROLE[r]]) or 0) or math.max(0, s.rec - s.have)   -- 团长设了职责数量就照团长的
        if g > 0 then
            local t = CL(ROLE_SHOUT[r][1], ROLE_SHOUT[r][2]) .. g
            if top and top.role == r and not topUsed then
                t = t .. string.format(CL("(%s优先)", " (%s pref)"), RC.ClsName(top.cls, true)); topUsed = true
            end
            parts[#parts + 1] = t
        end
    end
    local topCaps = {}
    if topUsed then for _, k in ipairs(top.caps) do topCaps[k] = true end end
    local miss = {}
    for _, row in ipairs(res.cover) do
        if row.st == "n" and row.kind ~= "key" and not topCaps[row.cap] then miss[#miss + 1] = row end
    end
    table.sort(miss, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.cap < b.cap end)
    for i = 1, math.min(opts.caps or 2, #miss) do parts[#parts + 1] = RC.CapName(miss[i].cap, true, true) end
    if #parts == 0 then parts[1] = CL("来人", "LFM") end
    local head = CL("【", "[") .. CL(dg.zh, dg.en) .. CL("】", "] ") .. string.format(CL("%d人", "%d-man"), dg.n or 5)
    local t = head .. (opts.gdkp and (" " .. opts.gdkp) or "") .. " " .. CL("缺", "LF ") .. table.concat(parts, " ")
    if opts.key then t = t .. CL("，有钥匙", ", key ready") end
    return t
end

-- 求组：我（这个职业）能补的缺口 → { cap... }, 话术片段「能补：爪子、战复」（没有 → nil）
function RC.MyFills(res, cls, faction)
    local out = {}
    for _, row in ipairs(res.cover) do
        if row.st ~= "y" and row.kind ~= "key" and RC.Gives(RC.Cap(row.cap), cls, faction) then out[#out + 1] = row.cap end
    end
    return out
end
function RC.SeekText(res, cls, faction, key)
    local caps = RC.MyFills(res, cls, faction)
    local names = {}
    for _, k in ipairs(caps) do names[#names + 1] = RC.CapName(k, true, true) end
    local t = #names > 0 and (CL("能补：", "Can bring: ") .. table.concat(names, CL("、", ", "))) or nil
    if key then t = (t and (t .. CL("，", ", ")) or "") .. CL("有钥匙", "have key") end
    return t
end

-- 填进组队页「会发」框（现有接口 DC.SaveCustom：按当前选的副本存一句自定义话术；「默认」按钮还原）→ true / false, 原因
function RC.Fill(text, name)
    local DC = ns.DungeonChat
    if not (DC and DC.SaveCustom and DC.RecDungeon and type(text) == "string" and text ~= "") then return false, "api" end
    local d = DC.RecDungeon()
    if name and not (d and d.n == name) then return false, "dungeon" end
    DC.SaveCustom(text)
    if DC.Render then pcall(DC.Render) end
    return true
end
