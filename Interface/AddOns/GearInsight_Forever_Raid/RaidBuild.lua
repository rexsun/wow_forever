-- 无限「团本」页签：开团 · 8 队模板视图（RB，12-15，HOLD）—— 逻辑（模板 / 职责识别 / 对模板排坑位 / 统计 / 职责同步 / 设置）；界面在 RaidBuildUI.lua
-- 用户 12-15：「继续扩展开团功能，读取模版配置，视图是8队伍配置，第一期做黑龙，然后标记坑位是坦克还是dps还是治疗，上面有当前的动态统计，各种甲，
--   进展数量，远程数量，对比，类似排团页，进来以后可以选是否自动分组，这样可以直接看差啥职业」
--   · 「黑龙」= 奥妮克希亚的巢穴（用户 12-15 确认）。无限服 40 人（Data.lua 团本表 size="40 人"，12-10 开放）
--   · 「进展数量」按「近战数量」理解（语音转写；网站排团页团头就是「近战 : 远程」）
--   · 模板（RB.Template）三个来源，按优先级：① 导入的模板串 GIRT1（设置里 / 页面上贴）② 「从当前名单生成」：GIRP2 名单每人的坑位（网站 /raid-plan 的
--     slot：mt* / ot = 坦，h:职业:n = 治疗，d:… = 输出）+ 建议小队（grp）——没小队的按 RaidGroups.lua 的 GR.Plan 排 ③ 内置 奥妮克希亚 40 人
--   · 内置模板配比：坦 / 治 / 输出 = 4 / 10 / 26（用户 12-12 拍板，同 _GroupUI/LfgRaids.lua ROLE_DEF[40]）；
--     职业按网站 40 人模板（services/dashboard/wow_raid_pool_solver.py _HEAL[40] / _DPS[40]：狂暴战 6 法师 6 盗贼 5 术士 3 猎人 3 暗牧 / 惩戒 / 增强各 1），
--     治疗 11 → 10（牧师 4 德鲁伊 2 圣骑士 2 萨满 2），双修猫德位换成第 4 个坦（熊德）；分队沿用 GR.Plan 的思路（每队 1 治疗、近战队带增强萨、猎人同队、法系同队）
--   · 模板串 GIRT1|标题|1队/2队/…/8队，每队 5 个坑位逗号分开，坑位 = 职责[:职业[:专精]]；职责 T 坦 / H 治疗 / M 近战 / R 远程 / D 输出（近远不限）/ * 任意
--     例：GIRT1|奥妮克希亚 40 人|T:WARRIOR:防护,T:PALADIN:防护,H:PRIEST,H:PALADIN,M:PALADIN:惩戒/…
--   · 职责识别（RB.KindOf）：手动改的（团长右键）> 天赋同步（自己直接读 ns.MyMainTree；队友装了插件的进团时发一条插件消息 GIRaidBld「S|职责|系」）
--     > 团队职责（UnitGroupRolesAssigned / 主坦克）> 名单里的职责 / 专精 > 按职业猜（标「猜」）
--   · 自动分组：按模板排坑位（RB.Match）→ key → 队号 → 复用 RaidGroups.lua 的 GR.Apply（团长 / 助理才动、⛔ 战斗中排队等脱战、每 0.25 秒一步复核、最多 120 步）
-- ⛔ 红线（团本招募治理公告）：只看职业 / 职责 / 护甲类型这些游戏原生信息；不看装等、不打分、不排序、不分级；插件消息只带职责和天赋系，不发言
-- ⛔ 不改 RaidCore.lua 的 R.Init（另一分支在修 ns.db 为 nil）：本文件排在 toc 的 RaidPage.lua 后面，自己初始化、自己登记设置；ns.db 为 nil 也不报错
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(cn, en) return ns.L(cn, en) end
local R = ns.Raid
if type(R) ~= "table" then return end
local API = R.API
local S = ns.RaidScan

local RB = {}
R.RB = RB
RB.PREFIX = "GIRaidBld"
RB.SEND_GAP = 5          -- 秒：自己的职责最多 5 秒发一次
RB.ASK_GAP = 15          -- 秒：「问团员天赋」最多 15 秒一次
RB.OV_MAX = 200          -- 手动改的职责最多记多少人
RB.REFRESH = 0.5         -- 秒：事件合并刷新

local KINDS = { "tank", "heal", "melee", "ranged" }
RB.KINDS = KINDS
local ROLE_CODE = { T = "tank", H = "heal", M = "melee", R = "ranged", D = "dps", ["*"] = "any", ["-"] = "none" }
local CODE_OF = { tank = "T", heal = "H", melee = "M", ranged = "R", dps = "D", any = "*", none = "-" }
RB.ROLE_CODE = ROLE_CODE
RB.ARMOR = { MAGE = "cloth", WARLOCK = "cloth", PRIEST = "cloth", ROGUE = "leather", DRUID = "leather", HUNTER = "mail", SHAMAN = "mail", WARRIOR = "plate", PALADIN = "plate" }
RB.ARMORS = { "cloth", "leather", "mail", "plate" }
RB.CLASSES = { "WARRIOR", "PALADIN", "SHAMAN", "HUNTER", "ROGUE", "MAGE", "WARLOCK", "PRIEST", "DRUID" }
-- 天赋系（经典顺序 = TalentIdx 顺序）→ 职责；野性战斗记 feral，再按团队职责定坦 / 近战（默认坦）
local TREE_KIND = {
    WARRIOR = { "melee", "melee", "tank" }, PALADIN = { "heal", "tank", "melee" }, HUNTER = { "ranged", "ranged", "ranged" },
    ROGUE = { "melee", "melee", "melee" }, PRIEST = { "heal", "heal", "ranged" }, SHAMAN = { "ranged", "melee", "heal" },
    MAGE = { "ranged", "ranged", "ranged" }, WARLOCK = { "ranged", "ranged", "ranged" }, DRUID = { "ranged", "feral", "heal" },
}
RB.TREE_KIND = TREE_KIND
local TREE_CN = {
    WARRIOR = { "武器", "狂怒", "防护" }, PALADIN = { "神圣", "防护", "惩戒" }, HUNTER = { "野兽控制", "射击", "生存" }, ROGUE = { "刺杀", "战斗", "敏锐" },
    PRIEST = { "戒律", "神圣", "暗影" }, SHAMAN = { "元素", "增强", "恢复" }, MAGE = { "奥术", "火焰", "冰霜" }, WARLOCK = { "痛苦", "恶魔学识", "毁灭" },
    DRUID = { "平衡", "野性战斗", "恢复" },
}
-- 只知道职责不知道专精时，职业 + 职责能推出来的专精（坑位要求专精时用）
local IMPLIED = {
    WARRIOR = { tank = "防护" }, PALADIN = { tank = "防护", heal = "神圣", melee = "惩戒" }, PRIEST = { ranged = "暗影", heal = "神圣 戒律" },
    SHAMAN = { ranged = "元素", melee = "增强", heal = "恢复" }, DRUID = { tank = "野性战斗", melee = "野性战斗", ranged = "平衡", heal = "恢复" },
}
-- 按职业猜（同 RaidScan.lua CLASS_GUESS：四个能奶的职业猜治疗）
local GUESS = { PRIEST = "heal", PALADIN = "heal", SHAMAN = "heal", DRUID = "heal", MAGE = "ranged", WARLOCK = "ranged", HUNTER = "ranged", ROGUE = "melee", WARRIOR = "melee" }
local function has(s, w) return type(s) == "string" and type(w) == "string" and w ~= "" and s:find(w, 1, true) ~= nil end

-- ---------- 存档（账号级 ns.db.raidBuild；ns.db 还没有时用临时表，别报错）----------
local DEF = { on = true, ask = true, sync = true }
RB._tmp = {}
function RB.DB()
    local db = type(ns.db) == "table" and ns.db or nil
    local d
    if db then
        if type(db.raidBuild) ~= "table" then db.raidBuild = {} end
        d = db.raidBuild
    else d = RB._tmp end
    for k, v in pairs(DEF) do if type(d[k]) ~= "boolean" then d[k] = v end end
    if type(d.ov) ~= "table" then d.ov = {} end
    return d
end
function RB.On() return RB.DB().on and true or false end
function RB.Set(k, v)
    RB.DB()[k] = v
    if R.OnSetting then pcall(R.OnSetting, "raid.rb") end
end

-- ---------- 模板 ----------
-- 12-15 只去 ASCII 空白（空格 / \t / \r / \n）：⛔ 别用 %s —— 部分环境 Lua 把 0xA0 / 0x85 字节当空白，
--   「元素」的「素」UTF-8 末字节正是 0xA0，会被截掉半个字（网站模板导出在 lupa 里复现过）
local function trim(s) return (tostring(s or ""):gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")) end
RB.Trim = trim
local function slot(code)
    local r, c, s = trim(code):match("^([^:]*):?([^:]*):?(.*)$")
    r, c, s = trim(r), trim(c), trim(s)
    r = (r or ""):upper()
    if not ROLE_CODE[r] then r = "*" end
    c = (c or ""):upper():gsub("[^A-Z]", "")
    return { r = r, c = c ~= "" and c or nil, s = (s or "") ~= "" and s or nil }
end
RB.Slot = slot
-- 内置：奥妮克希亚的巢穴 40 人（见文件头）
RB.BUILTIN = "GIRT1|奥妮克希亚 40 人|"
    .. "T:WARRIOR:防护,T:PALADIN:防护,H:PRIEST,H:PALADIN,M:PALADIN:惩戒/"
    .. "T:WARRIOR:防护,T:DRUID:野性,H:PRIEST,H:DRUID,M:WARRIOR/"
    .. "M:WARRIOR,M:WARRIOR,M:WARRIOR,M:SHAMAN:增强,H:SHAMAN/"
    .. "M:WARRIOR,M:WARRIOR,M:ROGUE,M:ROGUE,H:SHAMAN/"
    .. "M:ROGUE,M:ROGUE,M:ROGUE,R:HUNTER,H:PALADIN/"
    .. "R:HUNTER,R:HUNTER,R:PRIEST:暗影,R:WARLOCK,H:PRIEST/"
    .. "R:WARLOCK,R:WARLOCK,R:MAGE,R:MAGE,H:PRIEST/"
    .. "R:MAGE,R:MAGE,R:MAGE,R:MAGE,H:DRUID"
-- 12-20 内置：20 人团通用模板（海加尔山 / 深穴：2 坦 5 治疗 5 近战 8 远程；5 队为最多 5 人替补）
RB.BUILTIN20 = "GIRT1|海加尔山 20人团|"
    .. "T:WARRIOR:防护,H:PALADIN:神圣,M:WARRIOR:狂怒,M:SHAMAN:增强,H:DRUID:恢复/"
    .. "M:ROGUE,M:ROGUE,R:HUNTER,M:PALADIN:惩戒,H:SHAMAN:恢复/"
    .. "H:PRIEST:神圣,H:DRUID:恢复,R:PRIEST:暗影,R:WARLOCK,R:MAGE/"
    .. "T:PALADIN:防护,R:MAGE,R:HUNTER,R:WARLOCK,R:MAGE/"
    .. "*,*,*,*,*/*,*,*,*,*/*,*,*,*,*/*,*,*,*,*"

-- 12-20 判定是否为 20 人团视图（1~4 队正式 20 人 + 5 队最多 5 人替补；6~8 队隐藏）
--   优先级：手动选过 sizeMode（20 / 40）> 自动判定（标题含 20人/海加尔/深穴 且 6~8 队无指定坑，或 1~4 队有指定坑且 5~8 队全为 */-）
function RB.SizeMode()
    local m = RB.DB().sizeMode
    return (m == 20 or m == 40) and m or "auto"
end
function RB.SetSizeMode(m)
    RB.DB().sizeMode = (m == 20 or m == 40) and m or nil
    RB.layout = nil
end
function RB.Is20Man(tpl)
    local mode = RB.SizeMode()
    if mode == 20 then return true end
    if mode == 40 then return false end
    tpl = tpl or RB.Template()
    if not (tpl and type(tpl.slots) == "table") then return false end
    local g14, g5, g68 = 0, 0, 0
    for i = 1, 40 do
        local sl = tpl.slots[i]
        local r = sl and sl.r or "*"
        if r ~= "*" and r ~= "-" then
            if i <= 20 then g14 = g14 + 1
            elseif i <= 25 then g5 = g5 + 1
            else g68 = g68 + 1 end
        end
    end
    if g68 > 0 then return false end
    if g14 > 0 and g5 == 0 then return true end
    local title = tostring(tpl.title or "")
    if title:find("20人", 1, true) or title:find("20 人", 1, true) or title:find("海加尔", 1, true) or title:find("海加爾", 1, true) or title:find("深穴", 1, true) then
        return true
    end
    return false
end
function RB.UseBuiltin20()
    local d = RB.DB()
    d.tpl, d.src, d.sizeMode = RB.BUILTIN20, "import", nil
    RB.pureTpl = nil
    RB.layout = nil
end

-- 模板串 → { title, slots = { {g, n, r, c, s} × 40 } }；不认识 = nil
function RB.Parse(text)
    text = trim(text)
    if text:find("^GIRT1||") then text = text:gsub("||", "|") end
    local title, body = text:match("^GIRT1|([^|]*)|(.*)$")
    if not title then return nil end
    local t = { title = title, slots = {} }
    local g, any = 0, false
    for grp in (body .. "/"):gmatch("([^/]*)/") do
        g = g + 1
        if g > 8 then break end
        local n = 0
        for code in (grp .. ","):gmatch("([^,]*),") do
            if n < 5 and code:find("[^ \t\r\n]") then
                n = n + 1
                local x = slot(code)
                x.g, x.n = g, n
                t.slots[(g - 1) * 5 + n] = x
                any = true
            end
        end
    end
    if not any then return nil end
    for i = 1, 40 do   -- 空的 / 不足 5 个的队补「任意」，保证 8 × 5
        if not t.slots[i] then t.slots[i] = { r = "*", g = math.floor((i - 1) / 5) + 1, n = (i - 1) % 5 + 1 } end
    end
    return t
end
function RB.Export(t)
    local gs = {}
    for g = 1, 8 do
        local one = {}
        for n = 1, 5 do
            local x = t.slots[(g - 1) * 5 + n]
            one[n] = x.r .. ((x.c or x.s) and (":" .. (x.c or "")) or "") .. (x.s and (":" .. x.s) or "")
        end
        gs[g] = table.concat(one, ",")
    end
    return "GIRT1|" .. tostring(t.title or "") .. "|" .. table.concat(gs, "/")
end

-- 网站名单坑位（GIRP2 slot）→ 模板坑位
local function fromSite(p)
    local sl = tostring(p.slot or ""):lower()
    local cls = p.cls or p.c
    local k = RB.KindOf({ cls = cls, r = p.r, spec = p.spec, slot = p.slot })
    local r = CODE_OF[k] or "*"
    if sl:sub(1, 2) == "mt" or sl:sub(1, 2) == "ot" then r = "T" end
    local s
    if p.spec and IMPLIED[cls or ""] then s = p.spec end
    return { r = r, c = cls, s = s }
end
-- 从当前名单（GIRP2 带坑位 / 小队）生成模板：返回模板或 nil, why（nolist / noslot）
function RB.FromList(list)
    local J = ns.RaidScanRoster
    list = list or (J and J.Current())
    if not (list and type(list.ppl) == "table") then return nil, "nolist" end
    local ppl, anySlot = {}, false
    for _, p in ipairs(list.ppl) do
        if type(p) == "table" and p.n and p.st ~= "bench" and #ppl < 40 then
            ppl[#ppl + 1] = p
            if p.slot or (p.grp or 0) > 0 then anySlot = true end
        end
    end
    if not anySlot then return nil, "noslot" end
    local people = {}
    for i, p in ipairs(ppl) do people[i] = { key = "p" .. i, name = p.n, cls = p.cls or p.c, listed = true, grp = p.grp or 0, r = p.r, slot = p.slot, spec = p.spec } end
    local plan = (R.GR and R.GR.Plan) and R.GR.Plan(people) or {}
    local t = { title = (list.title and list.title ~= "" and list.title or L("名单", "List")), slots = {} }
    local fill = {}
    for g = 1, 8 do fill[g] = 0 end
    local function put(x, g)
        fill[g] = fill[g] + 1
        x.g, x.n = g, fill[g]
        t.slots[(g - 1) * 5 + fill[g]] = x
    end
    local late = {}
    for i, p in ipairs(ppl) do
        local g = plan["p" .. i]
        if g and fill[g] < 5 then put(fromSite(p), g) else late[#late + 1] = p end
    end
    for _, p in ipairs(late) do
        for g = 1, 8 do if fill[g] < 5 then put(fromSite(p), g); break end end
    end
    for i = 1, 40 do
        if not t.slots[i] then t.slots[i] = { r = "*", g = math.floor((i - 1) / 5) + 1, n = (i - 1) % 5 + 1 } end
    end
    return t
end
-- 当前用的模板：导入的串 > 名单生成（RB.src = "list" 时）> 内置
function RB.Template()
    local d = RB.DB()
    if d.src == "list" then
        local t = RB.FromList()
        if t then t.from = "list"; return t end
    end
    if type(d.tpl) == "string" and d.tpl ~= "" then
        local t = RB.Parse(d.tpl)
        if t then t.from = "import"; return t end
    end
    local t = RB.Parse(RB.BUILTIN)
    t.from = "builtin"
    return t
end
-- 导入模板串：成功 = 模板，失败 = nil（存档不动）
function RB.Import(text)
    local t = RB.Parse(text)
    if not t then return nil end
    local d = RB.DB()
    d.tpl, d.src = RB.Export(t), "import"
    RB.layout = nil
    return t
end
function RB.UseBuiltin() local d = RB.DB(); d.tpl, d.src, d.sizeMode = nil, nil, nil; RB.pureTpl = nil; RB.layout = nil end
-- 保存修改后的模板对象到存档（用于清空模板 / 格子点击自选职业与职责）
function RB.SaveTpl(t)
    if not (t and type(t.slots) == "table") then return nil end
    local d = RB.DB()
    d.tpl, d.src = RB.Export(t), "import"
    RB.layout = nil
    return t
end
-- 清空全部 40 个坑位（设为空坑「-」），不在团里时同时隐藏旧名单预览人名，只做纯职业专精模板
function RB.ClearTemplate(title)
    RB.pureTpl = true
    local t = { title = (type(title) == "string" and title ~= "") and title or L("自定义模板", "Custom"), slots = {} }
    for i = 1, 40 do
        t.slots[i] = { r = "-", g = math.floor((i - 1) / 5) + 1, n = (i - 1) % 5 + 1 }
    end
    return RB.SaveTpl(t)
end
-- 编辑单个坑位（i = 1..40；r = T/H/M/R/D/*/-，c = 职业 token 或 nil，s = 专精名或 nil）
function RB.SetSlot(i, r, c, s)
    i = tonumber(i)
    if not i or i < 1 or i > 40 then return nil end
    local t = RB.Template()
    local sl = t.slots[i]
    if not sl then return nil end
    r = tostring(r or "-"):upper()
    if not ROLE_CODE[r] then r = "-" end
    if r == "-" then sl.r, sl.c, sl.s = "-", nil, nil
    else
        sl.r = r
        sl.c = (type(c) == "string" and c ~= "") and c:upper() or nil
        sl.s = (type(s) == "string" and s ~= "") and s or nil
    end
    if t.from == "builtin" then t.title = L("自定义模板", "Custom") end
    return RB.SaveTpl(t)
end
function RB.UseList()
    local t, why = RB.FromList()
    if not t then return nil, why end
    RB.DB().src = "list"
    RB.pureTpl = nil
    RB.layout = nil
    return t
end

-- ---------- 职责识别 ----------
RB.spec = {}   -- 队友同步来的：key → { k = 职责, t = 天赋系序号, at }
local function kindFromTree(cls, t, role)
    local k = TREE_KIND[cls or ""] and TREE_KIND[cls][tonumber(t) or 0]
    if k == "feral" then k = (role == "DAMAGER") and "melee" or "tank" end
    return k
end
RB.KindFromTree = kindFromTree
local function dpsKind(cls, spec)
    if cls == "HUNTER" or cls == "MAGE" or cls == "WARLOCK" or cls == "PRIEST" then return "ranged" end
    if cls == "SHAMAN" then return has(spec, "元素") and "ranged" or "melee" end
    if cls == "DRUID" then return (has(spec, "野性") or has(spec, "猫")) and "melee" or "ranged" end
    return "melee"
end
RB.DpsKind = dpsKind
local function specKind(spec)
    if has(spec, "防护") or has(spec, "守护") then return "tank" end
    if has(spec, "神圣") or has(spec, "戒律") or has(spec, "恢复") then return "heal" end
end
-- x = { key, cls, r, spec, slot, role, mt, me } → 职责, 来源（ov / sync / role / list / guess）, 专精名
function RB.KindOf(x)
    local cls = x.cls
    local ov = x.key and RB.DB().ov[x.key]
    if ov and ROLE_CODE[CODE_OF[ov] or ""] then return ov, "ov", x.spec end
    local sp = x.key and RB.spec[x.key]
    if x.me then
        local okT, t = pcall(ns.MyMainTree or error)
        if okT and t then sp = { k = kindFromTree(cls, t, x.role), t = t } end
    end
    if sp and sp.k then
        local name = TREE_CN[cls or ""] and TREE_CN[cls][tonumber(sp.t) or 0]
        return sp.k, "sync", name or x.spec
    end
    if x.role == "TANK" or x.mt then return "tank", "role", x.spec end
    if x.role == "HEALER" then return "heal", "role", x.spec end
    if x.role == "DAMAGER" then return dpsKind(cls, x.spec), "role", x.spec end
    local sl = tostring(x.slot or ""):lower()
    if x.r == "tank" or sl:sub(1, 2) == "mt" or sl:sub(1, 2) == "ot" then return "tank", "list", x.spec end
    if x.r == "heal" then return "heal", "list", x.spec end
    local k = specKind(x.spec)
    if k then return k, "list", x.spec end
    if x.r == "dps" or (x.spec and x.spec ~= "") then return dpsKind(cls, x.spec), "list", x.spec end
    return GUESS[cls or ""] or "melee", "guess", nil
end
-- 团长手动改职责：nil = 恢复自动
function RB.SetOverride(key, k)
    if not key then return end
    local ov = RB.DB().ov
    ov[key] = (k and CODE_OF[k]) and k or nil
    local n = 0
    for _ in pairs(ov) do n = n + 1 end
    if n > RB.OV_MAX then for kk in pairs(ov) do if kk ~= key then ov[kk] = nil; break end end end
end
-- 右键轮换：自动 → 坦 → 治 → 近战 → 远程 → 自动
function RB.CycleOverride(key)
    local cur = RB.DB().ov[key]
    local nxt
    if not cur then nxt = "tank" else
        for i, k in ipairs(KINDS) do if k == cur then nxt = KINDS[i + 1] end end
    end
    RB.SetOverride(key, nxt)
    return nxt
end

-- ---------- 对模板排坑位（纯函数）----------
-- 合不合：0 = 职责不合；1 = 职责合；2 = 职责 + 职业合；3 = 再加专精合（坑位没要求专精也算）
function RB.Fit(sl, p)
    local want = ROLE_CODE[sl.r or "*"] or "any"
    if want == "none" then return 0 end
    local k = p.kind
    local roleOk = want == "any" or want == k or (want == "dps" and (k == "melee" or k == "ranged"))
    if not roleOk then return 0 end
    if sl.c and sl.c ~= p.cls then return 1 end
    if not sl.c then return want == "any" and 1 or 2 end
    if not sl.s then return 3 end
    local spec = p.spec
    if (not spec or spec == "") and IMPLIED[p.cls or ""] then spec = IMPLIED[p.cls][k] end
    return has(spec, sl.s) and 3 or 2
end
-- slots = 模板坑位（40 个）；people = { {key, cls, kind, spec, cur} }；opt.keep = 只在自己现在的队里排（「只看」模式）；
-- opt.fixed = key → 坑位序号（手动拖过的先占住）。返回 at（坑位序号 → key）, of（key → 坑位序号）
function RB.Match(slots, people, opt)
    opt = opt or {}
    local at, of = {}, {}
    local by = {}
    for _, p in ipairs(people) do if p.key then by[p.key] = p end end
    if opt.fixed then
        for key, i in pairs(opt.fixed) do
            if by[key] and slots[i] and not at[i] and not of[key] then at[i], of[key] = key, i end
        end
    end
    local function eligible(p, sl) return not opt.keep or (tonumber(p.cur) or 0) == sl.g end
    -- 每一档先只在「本来就在这队」的人里挑（少挪人），再放开跨队
    for lvl = 3, 1, -1 do
        for pass = 1, 2 do
            for i, sl in ipairs(slots) do
                if not at[i] then
                    for _, p in ipairs(people) do
                        if p.key and not of[p.key] and eligible(p, sl) and (pass == 2 or (tonumber(p.cur) or 0) == sl.g) and RB.Fit(sl, p) >= lvl then
                            at[i], of[p.key] = p.key, i
                            break
                        end
                    end
                end
            end
        end
    end
    -- 剩下的人：放进空坑位（先自己现在的队）；「只看」模式只放自己的队
    for _, p in ipairs(people) do
        if p.key and not of[p.key] then
            local pick
            for i, sl in ipairs(slots) do
                if not at[i] and (tonumber(p.cur) or 0) == sl.g then pick = i; break end
            end
            if not pick and not opt.keep then
                for i in ipairs(slots) do if not at[i] then pick = i; break end end
            end
            if pick then at[pick], of[p.key] = p.key, pick end
        end
    end
    return at, of
end

-- ---------- 统计（纯函数）----------
-- 返回 { n, need, kind = {cur, need}, armor, cls, miss = { {kind, n, cls = {职业 = 个数}, any} }（缺的职责）,
--   swap = { {want, have, kind} }（职责对、职业不是模板要的）, extra = { {cls, kind, name} }（没有职责合得上的坑位）}
function RB.Stats(slots, people)
    local st = { n = #people, need = 0, kind = {}, armor = {}, cls = {}, miss = {}, extra = {}, swap = {} }
    local function inc(t, k, f) if not k then return end t[k] = t[k] or { cur = 0, need = 0 }; t[k][f] = t[k][f] + 1 end
    for _, k in ipairs({ "tank", "heal", "melee", "ranged", "dps" }) do st.kind[k] = { cur = 0, need = 0 } end
    for _, a in ipairs(RB.ARMORS) do st.armor[a] = { cur = 0, need = 0 } end
    for _, c in ipairs(RB.CLASSES) do st.cls[c] = { cur = 0, need = 0 } end
    local anyNonNone = false
    for _, sl in ipairs(slots) do
        local want = ROLE_CODE[sl.r or "*"]
        if want ~= "none" then anyNonNone = true end
        if want ~= "any" and want ~= "none" then st.need = st.need + 1 end
        if want == "tank" or want == "heal" or want == "melee" or want == "ranged" then inc(st.kind, want, "need") end
        if want == "melee" or want == "ranged" or want == "dps" then inc(st.kind, "dps", "need") end
        if sl.c then inc(st.cls, sl.c, "need"); inc(st.armor, RB.ARMOR[sl.c], "need") end
    end
    if st.need == 0 and anyNonNone then st.need = #slots end
    for _, p in ipairs(people) do
        inc(st.kind, p.kind, "cur")
        if p.kind == "melee" or p.kind == "ranged" then inc(st.kind, "dps", "cur") end
        if p.cls then inc(st.cls, p.cls, "cur"); inc(st.armor, RB.ARMOR[p.cls], "cur") end
    end
    -- 差什么：按模板自由排一次（不管现在在哪队），没排上合适人的坑位 = 缺；没坑位合得上的人 = 多
    local at, of = RB.Match(slots, people, {})
    local by = {}
    for _, p in ipairs(people) do by[p.key] = p end
    local miss, order = {}, {}
    for i, sl in ipairs(slots) do
        local p = at[i] and by[at[i]]
        local want = ROLE_CODE[sl.r or "*"]
        local fit = p and RB.Fit(sl, p) or 0
        if want ~= "any" and want ~= "none" and fit == 0 then   -- 空着 / 职责不合 = 缺这个职责
            if not miss[want] then miss[want] = { kind = want, n = 0, cls = {}, any = 0 }; order[#order + 1] = want end
            local m = miss[want]
            m.n = m.n + 1
            if sl.c then m.cls[sl.c] = (m.cls[sl.c] or 0) + 1 else m.any = m.any + 1 end
        elseif sl.c and fit == 1 then        -- 职责对、职业不是模板要的
            st.swap[#st.swap + 1] = { want = sl.c, have = p.cls, kind = want }
        end
    end
    local KO = { tank = 1, heal = 2, melee = 3, ranged = 4, dps = 5 }
    table.sort(order, function(a, b) return (KO[a] or 9) < (KO[b] or 9) end)
    for _, k in ipairs(order) do st.miss[#st.miss + 1] = miss[k] end
    for _, p in ipairs(people) do
        local i = of[p.key]
        if not i or RB.Fit(slots[i], p) == 0 then st.extra[#st.extra + 1] = { cls = p.cls, kind = p.kind, name = p.name } end
    end
    return st
end

-- 检查一个候选人（cls, kind, spec）是否正好填上当前模板的一个空缺（extraPeople = 已发邀请在途的候选人，避免同一缺口被重复拉爆）
-- 返回 匹配分（3 专精全合 / 2 职业职责合 / 1 仅职责合 / 0 不缺）, 命中的坑位序号
function RB.NeedFit(cls, kind, spec, extraPeople)
    local tpl = RB.Template()
    local ppl = RB.People()
    if type(extraPeople) == "table" then
        for _, x in ipairs(extraPeople) do ppl[#ppl + 1] = x end
    end
    local at = RB.Match(tpl.slots, ppl, {})
    local cand = { cls = cls, kind = kind, spec = spec }
    local maxIdx = RB.Is20Man(tpl) and 25 or 40
    local best, bestI = 0, nil
    for i = 1, maxIdx do
        local sl = tpl.slots[i]
        local want = ROLE_CODE[sl and sl.r or "*"]
        -- 20 人团模式：5 队（21~25）为替补位，只有显式设了职业/职责才自动招；1~4 队（1~20）为正式坑位
        local allowAny = (i <= 20) or (maxIdx == 40)
        if sl and not at[i] and want ~= "none" and (want ~= "any" or allowAny) then
            local f = RB.Fit(sl, cand)
            -- 坑位指定了职业时，只招模板要求的职业（f >= 2）；未指定职业时 f >= 1 即可
            local ok = sl.c and (f >= 2) or (not sl.c and f >= 1)
            if ok and f > best then best, bestI = f, i end
        end
    end
    return best, bestI
end

-- ---------- 当前状态：人 + 模板 + 坑位 ----------
-- 人：仅在真正进团（API.inRaid()）时读取团里的人；不在团里时一律返回空表，只展示纯职责/职业坑位（12-18 用户「这里模版，不要人名，就要职责坑位」）
function RB.People()
    local list = {}
    if not API.inRaid() then return list end
    if R.GR and R.GR.People then
        local ok, ppl = pcall(R.GR.People)
        if ok and type(ppl) == "table" then list = ppl end
    end
    local me = API.me and S.Key(API.me()) or nil
    for _, x in ipairs(list) do
        x.me = me ~= nil and x.key == me
        local k, src, spec = RB.KindOf(x)
        x.kind, x.src, x.specName = k, src, spec
        x.spec0 = x.spec
        x.spec = spec or x.spec
    end
    return list
end
-- mode：auto = 按模板自由排（预览，点「执行调整」才换队）；view = 照现在的小队对照模板
RB.mode = "view"
function RB.Rebuild(keepManual)
    local tpl = RB.Template()
    local people = RB.People()
    local by = {}
    for _, p in ipairs(people) do by[p.key] = p end
    local fixed
    if keepManual and RB.layout and RB.layout.manual then
        fixed = {}
        for i, key in pairs(RB.layout.at) do if by[key] then fixed[key] = i end end
    end
    local inRaid = API.inRaid()
    local keep = RB.mode == "view" and inRaid and not fixed
    local at, of = RB.Match(tpl.slots, people, { keep = keep, fixed = fixed })
    RB.layout = { tpl = tpl, people = people, by = by, at = at, of = of, manual = fixed ~= nil, inRaid = inRaid }
    RB.stats = RB.Stats(tpl.slots, people)
    return RB.layout
end
-- 坑位 → 队号的计划（给 GR.Apply）；pending = 要挪的人数
function RB.Plan(layout)
    layout = layout or RB.layout
    local plan, pending = {}, 0
    if not layout then return plan, 0 end
    for i, key in pairs(layout.at) do
        local sl = layout.tpl.slots[i]
        plan[key] = sl.g
        local p = layout.by[key]
        if p and p.cur and p.cur ~= sl.g then pending = pending + 1 end
    end
    return plan, pending
end
-- 手动换坑位：a、b 两个坑位序号互换（空坑位 = 挪过去）
function RB.Swap(a, b)
    local lay = RB.layout
    if not (lay and a and b and a ~= b) then return false end
    local ka, kb = lay.at[a], lay.at[b]
    if not ka and not kb then return false end
    lay.at[a], lay.at[b] = kb, ka
    if ka then lay.of[ka] = b end
    if kb then lay.of[kb] = a end
    lay.manual = true
    return true
end
-- 自动分组：按模板排 + 换队。返回 ok, why（noraid / notlead / combat）
function RB.AutoGroup()
    RB.mode = "auto"
    local lay = RB.Rebuild(false)
    if not (R.GR and R.GR.Apply) then return false, "nogr" end
    local plan = RB.Plan(lay)
    lay.manual = true   -- 调完之前保住这个排法（别被下一次刷新按现在的队洗掉）
    return R.GR.Apply(plan)
end
function RB.ApplyLayout()
    if not (R.GR and R.GR.Apply) then return false, "nogr" end
    return R.GR.Apply((RB.Plan()))
end

-- ---------- 职责同步（插件消息，不发言）----------
local function clock() return (GetTime and GetTime()) or API.now() end
local function sendAddon(msg)
    local CI = C_ChatInfo
    local f = (CI and CI.SendAddonMessage) or SendAddonMessage
    if not f or not API.inRaid() then return false end
    return (pcall(f, RB.PREFIX, msg, "RAID"))
end
function RB.MyPayload()
    local okc, _, file = pcall(UnitClass or error, "player")
    local cls = okc and file or nil
    local okT, t = pcall(ns.MyMainTree or error)
    if not (okT and t and cls) then return nil end
    local okR, role = pcall(UnitGroupRolesAssigned or error, "player")
    local k = kindFromTree(cls, t, okR and role or nil)
    if not k then return nil end
    return "S|" .. k .. "|" .. tostring(t)
end
function RB.SendMine(force)
    if not RB.DB().sync then return false end
    local now = clock()
    if not force and RB.lastSend and now - RB.lastSend < RB.SEND_GAP then return false end
    local m = RB.MyPayload()
    if not m then return false end
    RB.lastSend = now
    return sendAddon(m)
end
function RB.AskAll()
    local now = clock()
    if RB.lastAsk and now - RB.lastAsk < RB.ASK_GAP then return false end
    RB.lastAsk = now
    return sendAddon("Q")
end
function RB.OnAddon(prefix, msg, chan, sender)
    if prefix ~= RB.PREFIX or type(msg) ~= "string" or type(sender) ~= "string" then return end
    if msg == "Q" then RB.SendMine(false); return end
    local k, t = msg:match("^S|([a-z]+)|([1-3])$")
    if k and CODE_OF[k] and k ~= "dps" and k ~= "any" then
        RB.spec[S.Key(sender)] = { k = k, t = tonumber(t), at = API.now() }
        RB.RefreshSoon()
    end
end

-- ---------- 刷新 / 事件 ----------
function RB.RefreshSoon()
    if not (RB.UI and RB.UI.IsShown and RB.UI.IsShown()) then return end
    if RB.armed then return end
    RB.armed = true
    local function go() RB.armed = false; if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end end
    if C_Timer and C_Timer.After then C_Timer.After(RB.REFRESH, go) else go() end
end
function RB.OnRoster()
    local inRaid = API.inRaid()
    if inRaid and not RB.wasRaid then
        RB.session = (RB.session or 0) + 1   -- 新进一个团：再问一次「是否自动分组」
        RB.spec = {}
        RB.SendMine(true)
    elseif not inRaid and RB.wasRaid then
        RB.mode, RB.layout = "view", nil
    end
    RB.wasRaid = inRaid
    RB.RefreshSoon()
end
function RB.Init()
    if RB.inited then return end
    RB.inited = true
    local CI = C_ChatInfo
    if CI and CI.RegisterAddonMessagePrefix then pcall(CI.RegisterAddonMessagePrefix, RB.PREFIX)
    elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, RB.PREFIX) end
    local fr = CreateFrame("Frame")
    RB.frame = fr
    local evs = { "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "CHAT_MSG_ADDON" }
    for _, e in ipairs(ns.TALENT_EVENTS or {}) do evs[#evs + 1] = e end
    API.regEvents(fr, evs)
    fr:SetScript("OnEvent", function(_, e, a1, a2, a3, a4)
        if e == "CHAT_MSG_ADDON" then pcall(RB.OnAddon, a1, a2, a3, a4)
        elseif e == "GROUP_ROSTER_UPDATE" or e == "PLAYER_ROLES_ASSIGNED" then pcall(RB.OnRoster)
        else
            if C_Timer and C_Timer.After then C_Timer.After(2, function() pcall(RB.SendMine, false) end) end
            RB.RefreshSoon()
        end
    end)
    RB.wasRaid = false
    pcall(RB.OnRoster)
end

-- ---------- 设置（追加进「团本」组，排在 R.Init 登记的细项后面）----------
function RB.AppendSettings()
    if RB.setDone or not ns.AddSettingItem then return end
    RB.setDone = true
    local add = function(it) ns.AddSettingItem("raid", it) end
    local function chk(id, k, ind, cn, en, kw)
        add({ type = "check", id = id, indent = ind, keys = kw, text = function() return L(cn, en) end,
            get = function() return RB.DB()[k] and true or false end, set = function(v) RB.Set(k, v and true or false) end })
    end
    -- 总开关单独写成一行 type = "check"（版本更新弹窗的新功能开关 raid.rb 要能在源码里认出是勾选项）
    add({ type = "check", id = "raid.rb", keys = "开团 模板 小队 分组 坑位 黑龙 奥妮克希亚 护甲 近战 远程 builder template onyxia",
        text = function() return L("开团视图：8 个小队按模板标坑位（坦 / 治疗 / 近战 / 远程）+ 人数 / 护甲 / 职业对比", "Raid builder: 8 groups vs template (tank / healer / melee / ranged) with live counts") end,
        get = function() return RB.DB().on and true or false end, set = function(v) RB.Set("on", v and true or false) end })
    chk("raid.rbask", "ask", 18, "打开时问一次：要不要按模板自动分组", "Ask whether to auto-arrange groups when opened", "开团 自动分组 调队 询问 auto group")
    chk("raid.rbsync", "sync", 18, "进团把自己的天赋职责告诉团员的插件（插件消息，不发言）", "Share my talent role with raid members' addon (addon message, no chat)", "开团 天赋 职责 同步 专精 sync role")
    add({ type = "edit", id = "raid.rbtpl", indent = 18, w = 300, keys = "开团 模板 导入 GIRT1 template import",
        text = function() return L("模板串（GIRT1，贴进来回车导入）：", "Template (GIRT1, paste + Enter):") end,
        get = function() return RB.Export(RB.Template()) end,
        set = function(v)
            if v == nil or v == "" then return end
            if RB.Import(v) then R.Print(L("开团模板已导入", "Template imported")) else R.Print(L("|cffff6060模板串不认识（要以 GIRT1| 开头）|r", "|cffff6060Not a GIRT1 template|r")) end
            if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end
        end })
    add({ type = "button", id = "raid.rbbuiltin", indent = 18, w = 240, keys = "开团 模板 恢复 内置 奥妮克希亚 黑龙",
        text = function() return L("恢复内置模板（奥妮克希亚 40 人）", "Use built-in template (Onyxia 40)") end,
        click = function() RB.UseBuiltin(); if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end end })
    add({ type = "button", id = "raid.rbclr", indent = 18, w = 240, keys = "开团 职责 手动 清空",
        text = function() return L("清空手动改过的职责", "Clear manual role changes") end,
        click = function() RB.DB().ov = {}; if RB.UI and RB.UI.Refresh then pcall(RB.UI.Refresh) end end })
    add({ type = "button", id = "raid.rbopen", indent = 18, w = 240, keys = "开团 打开 视图",
        text = function() return L("打开开团视图", "Open raid builder") end,
        click = function() if R.Page and R.Page.Open then R.Page.Open("build") end end })
end

-- ---------- 12-21 BOSS 一键切队（点击 BOSS 名直接改 1~4 队分组；支持右键存当前分组 + GIRB1 批量导入/导出 + 双修提醒）----------
RB.HYJAL_BOSSES = {
    "#1 班达拉尔", "#2 腐朽古树", "#3 时光迷失营", "#4 眷歌",
    "#5 老暮暗潜伏者", "#6 深渊加拉利斯", "#7 鬼魅凯瑟里斯",
    "#8 阿娜拉·寒风", "#9 长老明德雷尔", "#10 追踪者静风",
    "#11 荆棘议会", "#12 梦缚尼苏斯", "#13 荒野之王",
}
local function bgStore()
    local d = RB.DB()
    if type(d.bossGrps) ~= "table" then d.bossGrps = { title = L("海加尔山", "Hyjal"), order = nil, map = {} } end
    if type(d.bossGrps.map) ~= "table" then d.bossGrps.map = {} end
    return d.bossGrps
end
function RB.BossList()
    local bg = bgStore()
    if type(bg.order) == "table" and #bg.order > 0 then return bg.order end
    return RB.HYJAL_BOSSES
end
function RB.BossGroup(name)
    local bg = bgStore()
    return name and bg.map[name] or nil
end
local function normName(s)
    s = trim(s)
    return s:gsub("%-.*$", "")
end
-- 把当前团队（或开团页预览）的 1~5 队人名存到指定 BOSS
function RB.SaveBossGroup(name)
    name = trim(name)
    if name == "" then return false, "noname" end
    local gs = { {}, {}, {}, {}, {} }
    local total = 0
    if API.inRaid() then
        for _, m in ipairs(S.Units()) do
            local g = m.group or 1
            if gs[g] and #gs[g] < 5 then gs[g][#gs[g] + 1] = m.name; total = total + 1 end
        end
    elseif RB.layout and RB.layout.tpl then
        for i, key in pairs(RB.layout.at or {}) do
            local p = RB.layout.by and RB.layout.by[key]
            local sl = RB.layout.tpl.slots[i]
            if p and sl and gs[sl.g] and #gs[sl.g] < 5 then gs[sl.g][#gs[sl.g] + 1] = p.name; total = total + 1 end
        end
    end
    if total == 0 then
        R.Print(L("存 BOSS 分组：当前不在团里且没有已排团员", "Save boss groups: not in a raid and no roster arranged"))
        return false, "empty"
    end
    local bg = bgStore()
    local prev = bg.map[name]
    bg.map[name] = { g = gs, spec = prev and prev.spec or nil, note = prev and prev.note or nil }
    RB.activeBoss = name
    R.Print(L("已保存【", "Saved [") .. name .. L("】分组（共 ", "] groups (") .. total .. L(" 人：1队", " players: G1:") .. #gs[1] .. " · " .. L("2队", "G2:") .. #gs[2] .. " · " .. L("3队", "G3:") .. #gs[3] .. " · " .. L("4队", "G4:") .. #gs[4] .. L("）", ")"))
    if RB.UI and RB.UI.RefreshBossBar then pcall(RB.UI.RefreshBossBar) end
    return true, total
end
function RB.ClearBossGroup(name)
    local bg = bgStore()
    if name and bg.map[name] then bg.map[name] = nil; if RB.activeBoss == name then RB.activeBoss = nil end end
    if RB.UI and RB.UI.RefreshBossBar then pcall(RB.UI.RefreshBossBar) end
end
-- GIRB1|标题|BOSS1=1队人名,人名/2队/3队/4队;BOSS2=... （人名后可选 @双修专精 :个人任务）
function RB.ImportBossGroups(text)
    local s = trim(text)
    if s:sub(1, 6) ~= "GIRB1|" then return false end
    local title, body = s:match("^GIRB1|([^|]*)|(.*)$")
    if not body or body == "" then return false end
    local order, map, n = {}, {}, 0
    for seg in (body .. ";"):gmatch("([^;\r\n]+);") do
        local bn, rhs = seg:match("^[ \t]*([^=]+)[ \t]*=[ \t]*(.-)[ \t]*$")
        if bn and bn ~= "" and rhs ~= "" then
            local gs, sp, nt = { {}, {}, {}, {}, {} }, {}, {}
            local gi = 0
            for gstr in (rhs .. "/"):gmatch("([^/]*)/") do
                gi = gi + 1
                if gi <= 5 then
                    for tok in (gstr .. ","):gmatch("([^,]*),") do
                        local t = trim(tok)
                        if t ~= "" then
                            local base, note = t:match("^(.-):(.+)$")
                            if not base then base = t end
                            local nm, spec = base:match("^(.-)@(.+)$")
                            if not nm then nm = base end
                            nm = trim(nm)
                            if nm ~= "" and #gs[gi] < 5 then
                                gs[gi][#gs[gi] + 1] = nm
                                if spec and trim(spec) ~= "" then sp[nm] = trim(spec) end
                                if note and trim(note) ~= "" then nt[nm] = trim(note) end
                            end
                        end
                    end
                end
            end
            if #gs[1] + #gs[2] + #gs[3] + #gs[4] + #gs[5] > 0 then
                if not map[bn] then order[#order + 1] = bn end
                map[bn] = { g = gs, spec = next(sp) and sp or nil, note = next(nt) and nt or nil }
                n = n + 1
            end
        end
    end
    if n == 0 then return false end
    local bg = bgStore()
    bg.title = trim(title) ~= "" and trim(title) or L("海加尔山", "Hyjal")
    bg.order = order
    bg.map = map
    RB.activeBoss = order[1]
    R.Print(L("已导入 ", "Imported ") .. n .. L(" 个 BOSS 分组方案（", " boss group presets (") .. bg.title .. L("）：点 BOSS 名直接改分组", "): click any boss to switch"))
    if RB.UI and RB.UI.RefreshBossBar then pcall(RB.UI.RefreshBossBar) end
    return true, n
end
function RB.ExportBossGroups()
    local bg = bgStore()
    local parts = {}
    for _, bn in ipairs(RB.BossList()) do
        local e = bg.map[bn]
        if e and type(e.g) == "table" then
            local gs = {}
            local lastG = 4
            if e.g[5] and #e.g[5] > 0 then lastG = 5 end
            for g = 1, lastG do
                local ns2 = {}
                for _, nm in ipairs(e.g[g] or {}) do
                    local s = nm
                    if e.spec and e.spec[nm] then s = s .. "@" .. e.spec[nm] end
                    if e.note and e.note[nm] then s = s .. ":" .. e.note[nm] end
                    ns2[#ns2 + 1] = s
                end
                gs[g] = table.concat(ns2, ",")
            end
            parts[#parts + 1] = bn .. "=" .. table.concat(gs, "/")
        end
    end
    if #parts == 0 then return nil end
    return "GIRB1|" .. tostring(bg.title or L("海加尔山", "Hyjal")) .. "|" .. table.concat(parts, ";")
end
-- 把保存的人名对到团里真成员（支持全名或无限双字名前缀匹配）
local function matchUnit(savedName, units, used)
    local sk = S.Key(savedName)
    for _, m in ipairs(units) do
        if not used[m.key] and m.key == sk then return m end
    end
    local base = normName(savedName)
    local first = base:match("^([^ \t]+)") or base
    for _, m in ipairs(units) do
        if not used[m.key] then
            local mn = normName(m.name)
            local mf = mn:match("^([^ \t]+)") or mn
            if mn == base or mf == first or mn:sub(1, #base) == base or base:sub(1, #mn) == mn then return m end
        end
    end
end
RB._MatchUnit = matchUnit
-- 点击 BOSS 名：立刻按该 BOSS 分组调用 R.GR.Apply(plan) 改小队！
function RB.ApplyBossGroup(name)
    local e = RB.BossGroup(name)
    if not e or type(e.g) ~= "table" then
        R.Print(L("【", "[") .. tostring(name) .. L("】还没存分组：右键点该 BOSS 名可保存当前 1~4 队，或粘贴 GIRB1 串导入",
            "] has no saved groups yet: right-click it to save current G1-4, or import GIRB1"))
        return false, "empty"
    end
    RB.activeBoss = name
    if RB.UI and RB.UI.RefreshBossBar then pcall(RB.UI.RefreshBossBar) end
    if not API.inRaid() then
        R.Print(L("【", "[") .. name .. L("】已选中（不在团里，进团后点即可直接换队）", "] selected (not in a raid)"))
        return false, "noraid"
    end
    local units = S.Units()
    local plan, used, matched, needMove, specs = {}, {}, 0, 0, {}
    for g = 1, 5 do
        for _, nm in ipairs(e.g[g] or {}) do
            local m = matchUnit(nm, units, used)
            if m then
                used[m.key] = true
                plan[m.key] = g
                matched = matched + 1
                if (m.group or 1) ~= g then needMove = needMove + 1 end
                if e.spec and e.spec[nm] then specs[#specs + 1] = m.name .. "(" .. e.spec[nm] .. ")" end
            end
        end
    end
    if matched == 0 then
        R.Print(L("【", "[") .. name .. L("】分组里没有人匹配到当前团员", "] matched 0 current raid members"))
        return false, "nomatch"
    end
    if #specs > 0 then
        R.Print("|cffffd200" .. L("【", "[") .. name .. L("】需切双修：|r", "] Dual-spec: |r") .. table.concat(specs, L("、", ", ")))
    end
    if needMove == 0 then
        R.Print(L("【", "[") .. name .. L("】小队已全部到位（匹配 ", "] groups already in place (") .. matched .. L(" 人，无需换队）", " matched)"))
        return true, "same"
    end
    if not R.GR then return false, "nogr" end
    local ok, why = R.GR.Apply(plan)
    if ok then
        R.Print(L("【", "[") .. name .. L("】开始自动调整分组（需挪 ", "] applying groups (") .. needMove .. L(" 人）", " to move)"))
    end
    return ok, why
end
-- 显式点击「通知双修」：转给 RaidBuildRecruit（RaidBuild 自身不发任何聊天）
function RB.WhisperBossSpecs(name)
    if RB.Rec and RB.Rec.WhisperBossSpecs then return RB.Rec.WhisperBossSpecs(name) end
    return 0
end

pcall(RB.Init)
-- 12-15 1.14.11 合版：网易DD 单文件夹包里 R.Init 会因 ns.db 未就绪推迟（排进 ns.modules），这里也排在它后面，
--   否则开团 7 项会抢在团队扫描等细项前面，DD 和常规包「设置 → 团本」顺序不一致（gi_forever_dd_raid_settings_test）
--   不另往 ns.modules 塞一条（R.Init 那条是 function() R.Init() end，调用时才取 R.Init）：包一层 R.Init，真正跑完再登记
if R and R.deferred and not R.inited and type(R.Init) == "function" then
    local init0 = R.Init
    R.Init = function(...)
        local r = init0(...)
        if R.inited then pcall(RB.AppendSettings) end
        return r
    end
else
    pcall(RB.AppendSettings)
end
