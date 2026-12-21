-- 12-04 满级装备提升规划（设计稿 docs/forever/gear-plan-design.md §2 / §3 / §5）：按需子插件，HOLD
--   内核桩 GearInsight_Forever/GearPlanStub.lua：60 级打开角色面板「角色」页签时 LoadAddOn 这里（底条整个在这）；这个角色有生效中的计划时登录后也加载（消费点要用）。
--   ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns
--
-- ========== 导出（复制链接）：游戏 → 网站 ==========
--   https://gearinsight.cn/wow/forever/plan?d=<D>&s=<S>
--   D = base64url(JSON{n, rg, gh, cls, lvl, fac, t})   —— 和扫码同步 GuildQRSync.lua / /gif bind 同一个身份段（网站 wow_fv_bind.parse_bind_d 照解）
--   S = "1.<装备>.<天赋>.<插件版本>.<校验>"           —— 全是 [0-9a-z._-]，URL 里不用转义；比 QRSync 少一段「专业」
--     装备：和 QRSync 完全一样 —— 固定 17 格，背包槽号 1 2 3 5 6 … 18（去衬衣 4 / 战袍 19）按顺序「-」连，
--           每格 <物品ID base36>[_<附魔ID base36>]，空格子留空，末尾的空格子省略
--     天赋：三系已花点数 base36「-」连（一点没点 = 空）
--     插件版本：toc Version，去掉末尾的「.」后「.」换「_」（1.10.2 → 1_10_2）
--     校验：djb（h = h*33 + 字节，% 2^24）的 %06x 小写，算的是 D .. "." .. S 去掉最后一段（"1.<装备>.<天赋>.<版本>"）
--   例（网站 forever_gearplan.py 文件头同一组，测试对拍）：d=eyJuIjoi6ZOBIOWjgSIs…&s=1.fu1_1gd--cwq_l62u.5-v-f.1_10_1.0bb123
--   网站解码 = wow_fv_qrsync.parse_s(d, s, plan=True) / parse_plan；对拍：scripts/gi_forever_gear_plan_test.py（Python 参考编解码 + 网站代码在时直接调它）
--
-- ========== 导入（计划码）：网站 → 游戏 ==========
--   GIGP1.<职业>.<专精>.<17 格>.<名字>.<校验>
--     职业：英文大写职业（WARRIOR / PALADIN …，UnitClass 第二个返回值；解码不分大小写）；和当前角色不一样 → 拒绝「这是 战士 的计划」
--     专精：WCL 专精键（Arms / Fury / Protection …，= wcl60 specs[].k / BisData.map 右边的值），可空
--     17 格：同上面装备段（槽号顺序、base36、物品_附魔），网站恒写满 17 段（少于 17 段也认），空段 = 这格不设（照旧用默认 WCL）
--     名字：计划名 UTF-8 的 base64url（不补 =），可空；导入时同网站：去控制字符和 < > . \ |、最多 24 个字
--     校验：djb 同上，算的是前五段 "GIGP1.<职业>.<专精>.<17 格>.<名字>"；对不上 → 拒绝
--   认不出的物品 ID（客户端 GetItemInfoInstant 查不到、BiS 数据里也没有）→ 那一格忽略并提示
--   预览「将把 BiS 参考改成：头部 XX + 附魔 YY …」→ 确认才存 ns.db.gearPlan[名-服务器]
--
-- ========== 消费点（设计稿 §5.2；计划生效时）==========
--   角色面板底条 + 角标换件（这里包 BC.Compute / BC.Update，见下面「角色面板底条」段）· 角标悬停加一行「我的计划」（包 BC.OnEnter）
--   60 级 BiS 页（_Bis）：每格按计划那件、汇总行前加「我的计划：<名字>」；附魔：计划那个排第一（包 ns.Bis60Render，不改 _Bis 文件、不占它的内存线）
--   物品提示：「GI 你计划里要的（头部）」· 商人：开商人时这个商人卖你计划里的装备 → 聊天框一行
local _, ns = ...; ns = _G.GearInsightForever or ns
local GP = ns.GearPlan
if not GP then return end
local L = ns.L
local UI = {}
function GP.Me() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?") end
function GP.Raw() local t = ns.db and ns.db.gearPlan; return t and t[GP.Me()] end
-- 12-06 用户「加个永久关闭的按钮，加个设置」：两条底条的开关（整个账号，ns.db.ui.gearPlanBar / talentBar，false = 关；内核桩 / Talents.lua 判关着就不加载这里）
function GP.On(k) return ns.db.ui and ns.db.ui[k] == true or false end   -- 12-06 用户「很丑，先给隐藏了吧」「默认隐藏」：true = 开，没设 = 关
-- 12-06 用户「点了X以后咋就不显示了」「永久关闭和关闭一次区分」：× 左键 = 这次先关（GP.hid，不存档；面板关掉再开就回来），右键 = 永久关（GP.Set）
GP.hid = {}
function GP.Shown(k) return GP.On(k) and not GP.hid[k] end
function GP.Set(k, v)
    ns.db.ui = ns.db.ui or {}
    ns.db.ui[k] = v and true or nil
    pcall(GP.Refresh)
    if GP.TB then pcall(GP.TB.Changed) end
    if ns.RefreshSettings then pcall(ns.RefreshSettings) end
end
-- 设置 → 通用「角色 / 天赋面板底条」（内核卡上限放不下：设置页第一次打开时内核桩经 ns._LateSettings 加载这里；全部设置 / 搜索照样有）
local function chk(k, zh, en) return { type = "check", id = "gpbar." .. k, text = function() return L(zh, en) end, get = function() return GP.On(k) end, set = function(v) GP.Set(k, v) end } end
ns.RegisterSettings({ key = "gearplan", order = 26.2, data = "general",
    title = function() return L("角色 / 天赋面板底条", "Character / talent panel bars") end,
    items = { chk("gearPlanBar", "角色面板下方显示「装备提升规划」底条（导出 / 导入配装、配装广场）", "Show the gear plan bar under the character panel"),
        chk("talentBar", "天赋面板下方显示「天赋参考」底条（导出 / 导入配点、天赋广场）", "Show the talent reference bar under the talent panel") } })

local SLOT_IDS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local KEY_OF = { [1] = "head", [2] = "neck", [3] = "shoulder", [5] = "chest", [6] = "waist", [7] = "legs", [8] = "feet", [9] = "wrist",
    [10] = "hands", [11] = "finger1", [12] = "finger2", [13] = "trinket1", [14] = "trinket2", [15] = "back", [16] = "main", [17] = "off", [18] = "ranged" }
local SLOT_CN = { head = { "头部", "Head" }, neck = { "颈部", "Neck" }, shoulder = { "肩部", "Shoulder" }, back = { "背部", "Back" },
    chest = { "胸部", "Chest" }, wrist = { "手腕", "Wrist" }, hands = { "手", "Hands" }, waist = { "腰部", "Waist" }, legs = { "腿部", "Legs" },
    feet = { "脚", "Feet" }, finger1 = { "戒指 1", "Ring 1" }, finger2 = { "戒指 2", "Ring 2" }, trinket1 = { "饰品 1", "Trinket 1" },
    trinket2 = { "饰品 2", "Trinket 2" }, main = { "主手", "Main hand" }, off = { "副手", "Off hand" }, ranged = { "远程", "Ranged" } }
local CLS_CN = { WARRIOR = { "战士", "Warrior" }, PALADIN = { "圣骑士", "Paladin" }, HUNTER = { "猎人", "Hunter" }, ROGUE = { "盗贼", "Rogue" },
    PRIEST = { "牧师", "Priest" }, SHAMAN = { "萨满祭司", "Shaman" }, MAGE = { "法师", "Mage" }, WARLOCK = { "术士", "Warlock" }, DRUID = { "德鲁伊", "Druid" } }
UI.SLOT_IDS, UI.KEY_OF = SLOT_IDS, KEY_OF
UI.BASE = "https://gearinsight.cn/wow/forever/plan?d="
local function slotName(k) local n = SLOT_CN[k]; return n and L(n[1], n[2]) or k end
local function clsName(c) local n = CLS_CN[tostring(c or ""):upper()]; return n and L(n[1], n[2]) or tostring(c) end
UI.SlotName = slotName

-- ---------- 编码小件 ----------
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor(tonumber(n) or 0)
    if n < 0 then n = 0 end
    local s = ""
    repeat
        local d = n % 36
        s = B36:sub(d + 1, d + 1) .. s
        n = math.floor(n / 36)
    until n == 0
    return s
end
function UI.Checksum(s)
    local h = 5381
    s = tostring(s or "")
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 16777216 end
    return string.format("%06x", h)
end
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
function UI.B64dec(s)
    local v, bits, out = 0, 0, {}
    for i = 1, #s do
        local p = B64:find(s:sub(i, i), 1, true)
        if not p then return nil end
        v, bits = v * 64 + (p - 1), bits + 6
        if bits >= 8 then
            bits = bits - 8
            local c = math.floor(v / 2 ^ bits)
            out[#out + 1] = string.char(c)
            v = v - c * 2 ^ bits
        end
    end
    return table.concat(out)
end
-- 名字：同网站 forever_gearplan._clean_plan_name —— 去控制字符和 < > . \ |（「|」是游戏转义），去首尾空白，最多 24 个字
local function clean(s)
    s = tostring(s or ""):gsub("[%z\1-\31<>%.\\|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    local out, n = "", 0
    for ch in s:gmatch("[%z\1-\127\192-\253][\128-\191]*") do
        if n >= 24 then break end
        out, n = out .. ch, n + 1
    end
    return out
end
UI.Clean = clean

-- 17 格 → 「-」连的串；get(槽号) → 物品 ID, 附魔 ID；full = 恒写满 17 段（计划码，同网站 encode_code），否则末尾空格子省略（链接，同 QRSync）
local function gearStr(get, full)
    local toks = {}
    for i, sid in ipairs(SLOT_IDS) do
        local id, e = get(sid)
        id, e = tonumber(id), tonumber(e)
        toks[i] = (id and id > 0) and (b36(id) .. ((e and e > 0) and ("_" .. b36(e)) or "")) or ""
    end
    local n = #SLOT_IDS
    while not full and n > 0 and toks[n] == "" do toks[n] = nil; n = n - 1 end
    return table.concat(toks, "-", 1, n)
end
UI.GearStr = gearStr
local function wornSlot(sid)
    local link = GetInventoryItemLink and GetInventoryItemLink("player", sid)
    if type(link) == "string" and not ns.Secret(link) then
        local a, e = link:match("item:(%d+):?(%-?%d*)")
        return tonumber(a), tonumber(e)
    end
    local id = GetInventoryItemID and GetInventoryItemID("player", sid)
    if id and not ns.Secret(id) then return id, nil end
end

-- ---------- 导出 ----------
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return string.format("%08x", h)
end
local function jstr(s)
    s = tostring(s or ""):gsub('[%z\1-\31"\\]', function(ch)   -- ⛔ 别用 %c（随 C 库 locale 变，会把汉字续字节当控制字符）—— 同 GuildQRSync.lua
        if ch == '"' then return '\\"' end
        if ch == "\\" then return "\\\\" end
        return string.format("\\u%04x", ch:byte())
    end)
    return '"' .. s .. '"'
end
-- 身份（同 GuildQRSync.lua identity / Stats.lua d.bind 记录）
function UI.Identity()
    if ns.CurrentChar then pcall(ns.CurrentChar) end
    local guid = UnitGUID and UnitGUID("player")
    local rec = guid and not ns.Secret(guid) and type(ns.db.bind) == "table" and ns.db.bind[hash(guid)]
    if not rec or type(rec.n) ~= "string" or rec.n == "" then return nil end
    local _, cls = UnitClass("player")
    local fac = tostring(rec.fac or ""):sub(1, 1):upper()
    local parts = { '"n":' .. jstr(rec.n), '"rg":' .. jstr(rec.rg or "cn"), '"gh":' .. jstr(rec.gh or ""), '"cls":' .. jstr(cls or rec.cls),
        '"lvl":' .. string.format("%d", tonumber(UnitLevel("player")) or tonumber(rec.lvl) or 0) }
    if fac == "A" or fac == "H" then parts[#parts + 1] = '"fac":' .. jstr(fac) end
    parts[#parts + 1] = '"t":' .. string.format("%d", time())
    return "{" .. table.concat(parts, ",") .. "}"
end
function UI.Pts()
    local p, n = {}, 0
    -- 12-15 用户「装备规划导出天赋也修一下」：《无限》天赋走 C_Traits，经典 GetTalentTabInfo 点数全 0 → 先按配点码（同天赋页）算每系点数
    local okc, code = pcall(ns.CurrentTalentCode or error)
    local plan = okc and type(code) == "string" and ns.ParseTalentCode and ns.ParseTalentCode(code)
    if type(plan) == "table" and (plan.total or 0) > 0 then
        for ti = 1, 3 do
            local t = 0
            for _, v in ipairs(plan.pts[ti] or {}) do t = t + v end
            p[ti] = t
            n = n + t
        end
    else
        for i = 1, 3 do
            local ok, _, _, spent = pcall(GetTalentTabInfo or error, i)
            p[i] = ok and math.max(0, math.floor(tonumber(spent) or 0)) or 0
            n = n + p[i]
        end
    end
    return n > 0 and (b36(p[1]) .. "-" .. b36(p[2]) .. "-" .. b36(p[3])) or ""
end
function UI.Av()
    local av = tostring(ns.AddonVersion and ns.AddonVersion() or ""):match("^(%d+[%d%.]*)") or ""
    return (av:gsub("%.$", ""):gsub("%.", "_"))
end
function UI.S(d, gear, pts, av)
    local body = "1." .. gear .. "." .. pts .. "." .. av
    return body .. "." .. UI.Checksum(d .. "." .. body)
end
function UI.URL()
    local j = UI.Identity()
    if not j then return nil end
    local d = ns.B64url(j)
    -- 12-06 配装广场卡片同天赋广场：n=角色名 f=阵营 rm=服务器 r=种族（ns.RouteRace）g=UnitSex，同 TalentBar.lua；不进 s 校验，网站白名单
    return UI.BASE .. d .. "&s=" .. UI.S(d, gearStr(wornSlot), UI.Pts(), UI.Av()) .. "&n=" .. GetUnitName("player", true):gsub(" ", "+")
        .. "&f=" .. (UnitFactionGroup("player") or "") .. "&rm=" .. GetRealmName():gsub(" ", "+") .. "&r=" .. (ns.RouteRace and ns.RouteRace() or "") .. "&g=" .. UnitSex("player")
end

function UI.Copy()
    local url = UI.URL()
    if not url then ns.Print(L("读不到角色名，进游戏后再试", "Can't read your character name yet, try again in game")); return end
    ns.ShowBox(L("装备提升规划 · 配装分享", "Gear plan · share"),
        L("Ctrl+C 复制，到浏览器打开：带着身上这套，每格都能点开改，改好发到配装广场。\n也能看离 BiS 还差哪几格；改好目标点「导出计划码」，回来点「导入配装」粘贴。",
            "Ctrl+C, open in a browser to see what's left to BiS and share.\nCopy the plan code back with \"Import plan\"."), url)
    return url
end

-- ---------- 导入 ----------
local function known(id)
    if ns.BisItemInfo and ns.BisItemInfo(id) then return true end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return true end   -- 没这个接口的客户端：不拦
    local ok, r = pcall(f, id)
    return ok and r ~= nil
end
UI.Known = known

-- 计划码 → 计划表, nil, 忽略的格子 { {槽位键, 物品 ID}… }；不合规 → nil, 中文原因
function UI.Parse(code, myCls)
    code = tostring(code or ""):gsub("%s", "")
    local parts = {}
    for seg in (code .. "."):gmatch("([^.]*)%.") do parts[#parts + 1] = seg end
    if #parts ~= 6 or parts[1] ~= "GIGP1" then
        return nil, L("这不是计划码：应该是网站「导出计划码」复制的 GIGP1.… 一整串", "Not a plan code: paste the whole GIGP1.… string from the website")
    end
    if UI.Checksum(table.concat(parts, ".", 1, 5)) ~= parts[6]:lower() then
        return nil, L("计划码校验不对：没复制全或者被改过，请回网站重新复制", "Plan code checksum mismatch: copy it again from the website")
    end
    local cls, spec, slots, nm = parts[2], parts[3], parts[4], parts[5]
    if not cls:match("^%a+$") or not spec:match("^%a*$") then return nil, L("计划码格式不对，请回网站重新复制", "Bad plan code, copy it again") end
    if myCls and cls:upper() ~= tostring(myCls):upper() then
        return nil, string.format(L("这是 %s 的计划，你现在是 %s，不能导入", "This plan is for a %s, you're a %s"), clsName(cls), clsName(myCls))
    end
    local toks, out, skip = {}, {}, {}
    for t in (slots .. "-"):gmatch("([^-]*)%-") do toks[#toks + 1] = t end
    if #toks > #SLOT_IDS then return nil, L("计划码格式不对，请回网站重新复制", "Bad plan code, copy it again") end
    for i, t in ipairs(toks) do
        if t ~= "" then
            local a, e = t:match("^([0-9a-z]+)_?([0-9a-z]*)$")
            local id, en = a and tonumber(a, 36), (e ~= "" and e) and tonumber(e, 36) or nil
            if not id or id < 1 or id >= 10000000 or (en and en >= 1000000) then return nil, L("计划码格式不对，请回网站重新复制", "Bad plan code, copy it again") end
            local key = KEY_OF[SLOT_IDS[i]]
            if known(id) then out[key] = { id = id, e = (en and en > 0) and en or nil } else skip[#skip + 1] = { key, id } end
        end
    end
    if not next(out) then return nil, L("计划码里没有能用的装备", "No usable items in this plan code"), skip end
    local name = nm ~= "" and UI.B64dec(nm) or ""
    if not name then return nil, L("计划码格式不对，请回网站重新复制", "Bad plan code, copy it again") end
    return { name = clean(name), cls = cls:sub(1, 1):upper() .. cls:sub(2):lower(), spec = spec, at = time(), slots = out }, nil, skip
end

-- 计划表 → 计划码（测试对拍 / 以后「复制我的计划码」用）
function UI.Code(p)
    local s = p.slots or {}
    local body = table.concat({ "GIGP1", tostring(p.cls or ""):upper(), p.spec or "", gearStr(function(sid) local x = s[KEY_OF[sid]]; if x then return x.id, x.e end end, true),
        (p.name and p.name ~= "") and ns.B64url(p.name) or "" }, ".")
    return body .. "." .. UI.Checksum(body)
end

-- 名字：物品（BiS 数据 / 客户端）、附魔（只认无限的附魔表 EnchantData，读不到写「附魔 #id」，不编）
function UI.ItemName(id)
    local n = (ns.BisItemName and ns.BisItemName(id)) or (ns.BisCuratedName and ns.BisCuratedName({ id = id })) or (ns.ItemInfo and ns.ItemInfo(id))
    return (type(n) == "string" and n ~= "") and n or ("#" .. id)
end
function UI.EnchSpell(e)
    local d = e and ns.EnchantData and ns.EnchantData.d
    return d and tonumber(d:match("\nP(%d+)\t" .. e .. "\t"))
end
function UI.EnchName(e)
    if ns.BisLoad then pcall(ns.BisLoad) end
    local sp = UI.EnchSpell(e)
    local inf = sp and ns.BisEnchInfo and ns.BisEnchInfo(sp)
    if inf then
        local nm = ns.SpellNm and ns.SpellNm(inf.spell, inf.zh ~= "" and inf.zh or nil, nil)
        if type(nm) ~= "string" or nm == "" or nm == "?" then nm = inf.zh end
        if nm and nm ~= "" then return nm .. ((inf.eff ~= "" and inf.eff ~= nm) and (L("（", " (") .. inf.eff .. L("）", ")")) or "") end
    end
    return L("附魔 #", "Enchant #") .. e
end

-- WCL 专精键（计划码里的）→ 插件天赋键（BisData.map 反查：Fury → fury，牧师 Holy → heal）；没有 → nil
function UI.SpecKey(cls, ws)
    local m = ns.BisData and ns.BisData.map and ns.BisData.map[cls]
    for k, v in pairs(m or {}) do
        if v == ws then return k end
        if type(v) == "table" then for _, x in pairs(v) do if x == ws then return k end end end
    end
end

function UI.Preview(p, skip)
    local t = { string.format(L("将把 BiS 参考改成「%s」：", "Set your BiS reference to \"%s\":"), p.name ~= "" and p.name or L("我的计划", "My plan")) }
    if p.spec ~= "" then
        local c = ns.BisSpecRaw and ns.BisSpecRaw(p.cls .. "/" .. p.spec)
        t[#t + 1] = c and (L("专精：", "Spec: ") .. L(c.zh, p.spec)) or string.format(L("！专精 %s 插件里没有，BiS 页照旧按你当前天赋", "! Unknown spec %s, BiS page keeps your talents"), p.spec)
    end
    for _, sid in ipairs(SLOT_IDS) do
        local k = KEY_OF[sid]
        local s = p.slots[k]
        if s then t[#t + 1] = slotName(k) .. L("：", ": ") .. UI.ItemName(s.id) .. (s.e and (" + " .. UI.EnchName(s.e)) or "") end
    end
    t[#t + 1] = L("没设的格子照旧用默认 WCL。", "Unset slots keep the WCL default.")
    for _, x in ipairs(skip or {}) do
        t[#t + 1] = string.format(L("！%s：物品 #%d 游戏里查不到，已忽略", "! %s: item #%d not found in game, skipped"), slotName(x[1]), x[2])
    end
    return table.concat(t, "\n")
end

function UI.Save(p)
    ns.db.gearPlan = ns.db.gearPlan or {}
    ns.db.gearPlan[GP.Me()] = p
    UI.Changed()
    ns.Print(string.format(L("已导入配装「%s」并锚定为 BiS：角色面板角标、BiS 页、物品提示都按它算（底条右上角可切回默认 WCL）", "Plan \"%s\" imported: BiS icons, BiS page and tooltips now follow it"), p.name ~= "" and p.name or L("我的计划", "My plan")))
end

function UI.TryImport(text)
    local _, my = UnitClass("player")
    local p, err, skip = UI.Parse(text, my)
    if not p then ns.Print("|cffff5555" .. err .. "|r"); return nil, err end
    if ns.PlanLoad then pcall(ns.PlanLoad) end
    p.specKey = UI.SpecKey(p.cls, p.spec)
    local txt = UI.Preview(p, skip)
    C_Timer.After(0, function()   -- 输入框的确定键先 onOk 再 Hide：同一个框换成预览要等它关完
        ns.ShowBox(L("导入配装 · 预览", "Import plan · preview"), L("确认后锚定为这个角色的 BiS：角标、BiS 页、物品提示都按它算", "Confirm to make it this character's BiS reference"), txt,
            function() UI.Save(p) end, L("确认导入", "Import"))
    end)
    return p, nil, skip
end

function UI.Import()
    ns.ShowBox(L("导入配装", "Import plan code"), L("粘贴计划码（GIGP1.…，网站「我的提升单」或配装广场里复制），含装备和附魔。导入后锚定为这个角色的 BiS", "Paste a GIGP1.… plan code from the website (your BiS reference)"), "",
        function(text) UI.TryImport(text) end, L("下一步", "Next"))
end

-- 12-05 用户「查看配装广场」：网站页（插件不联网，同导出给链接）。带职业 / 专精，页面上挑一套复制计划码回来「导入配装」
UI.SQUARE = "https://gearinsight.cn/wow/forever/gear/square"
function UI.Square()
    local cls = ns.MyClass()
    local full = ns.BisChosen and ns.BisChosen(cls)
    local url = UI.SQUARE .. "?cls=" .. cls .. (full and ("&spec=" .. (full:match("/(.+)$") or "")) or "")
    ns.ShowBox(L("配装广场", "Gear square"), L("Ctrl+C 复制，到浏览器打开：看本职业大家分享的配装（含附魔），挑一套复制计划码，回来点「导入配装」粘贴。",
        "Ctrl+C, open in a browser: shared sets for your class. Copy one, then \"Import\"."), url)
    return url
end

function UI.Changed()
    if ns.BisCorner then pcall(ns.BisCorner.Update) end
    pcall(GP.Refresh)
    local F = ns._BisFrame and ns._BisFrame()
    if F and F.IsShown and F:IsShown() and ns.RefreshGearPage then pcall(ns.RefreshGearPage) end
end

-- 12-06 用户截图「点两次消失」（不到 60 级时下拉写「现在：练级推荐」）：原来弹出来只有「✓ 默认 WCL / 导入配装…」——
--   不到 60 级角标恒按练级推荐，选「默认 WCL」改的是 60 级以后的锚定、眼前什么都不变 → 玩家看到的就是「点开、点一下、没了」；
--   而且再点下拉不会收起（每次都重弹同一份），只能点 ×。现在：不到 60 级第一行灰字写现状（点了不关），选项写明「60 级起」+ 选完聊天框回一句；
--   再点下拉 = 收起（GP.Pop）
function UI.Menu(b)
    local raw = GP.Raw()
    local cur = ns.GearPlanGet()
    local lo = (GP.Lv() or 0) < 60
    local mk = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "
    local function pick(off, nm)
        return function()
            if raw then raw.off = off end
            UI.Changed()
            if lo then ns.Print(string.format(L("已选：60 级起按「%s」锚定 BiS（现在不到 60 级，角标仍按练级推荐）", "Selected: \"%s\" from level 60 (leveling picks until then)"), nm)) end
        end
    end
    local items = {}
    if lo then items[1] = { text = mk .. "|cffa8a8a8" .. L("现在：练级推荐（不到 60 级自动）", "Now: leveling picks (auto below 60)") .. "|r" } end
    local pre = lo and L("60 级起：", "From 60: ") or ""
    local wcl = L("默认 WCL", "WCL default")
    local sel = L("（已选）", " (selected)")
    items[#items + 1] = { text = ((cur or lo) and "   " or mk) .. pre .. wcl .. ((lo and not cur) and sel or ""), fn = pick(true, wcl) }
    if raw then
        local nm = raw.name ~= "" and raw.name or L("（未命名）", "(unnamed)")
        items[#items + 1] = { text = ((cur and not lo) and mk or "   ") .. pre .. L("我的计划：", "My plan: ") .. nm .. ((lo and cur) and sel or ""), fn = pick(nil, nm) }
        items[#items + 1] = { text = "|cffff7070" .. L("清除我的计划", "Delete my plan") .. "|r", fn = function()
            ns.db.gearPlan[GP.Me()] = nil; UI.Changed(); ns.Print(L("已清除这个角色的计划，BiS 参考回到默认 WCL", "Plan deleted, back to the WCL default"))
        end }
    end
    items[#items + 1] = { text = L("导入配装…", "Import plan code..."), fn = UI.Import }
    return GP.Pop(b, L("BiS 锚定", "BiS reference"), items)
end

-- ---------- 消费点 ----------
-- 这件在计划里的哪几格（「头部」「戒指 1、戒指 2」）；没计划 / 不在 → nil
function UI.SlotsOf(id)
    local p = ns.GearPlanGet()
    if not (p and id) then return nil end
    local out
    for _, sid in ipairs(SLOT_IDS) do
        local k = KEY_OF[sid]
        local s = p.slots[k]
        if s and s.id == id then out = (out and (out .. L("、", ", ")) or "") .. slotName(k) end
    end
    return out
end
local gpTip = setmetatable({}, { __mode = "k" })   -- GI-499：弱表记提示去重，不往暴雪 GameTooltip 写字段
UI._tip = gpTip
local function tipAdd(tt, id)
    if not tt or not id or gpTip[tt] == id or not tt.AddLine then return end
    local w = UI.SlotsOf(tonumber(id))
    if not w then return end
    gpTip[tt] = id
    tt:AddLine("|cff33ff99GI|r " .. L("你计划里要的（", "In your gear plan (") .. w .. L("）", ")"), 1, 0.82, 0)
    tt:Show()
end
UI.TipAdd = tipAdd
local function hookTip()
    local TDP, T = TooltipDataProcessor, Enum and Enum.TooltipDataType
    if TDP and TDP.AddTooltipPostCall and T and T.Item then
        TDP.AddTooltipPostCall(T.Item, function(tt, data)
            local id = data and data.id
            if id and not ns.Secret(id) then pcall(tipAdd, tt, id) end
        end)
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript then
            tt:HookScript("OnTooltipCleared", function(self) gpTip[self] = nil end)
            if not (TDP and TDP.AddTooltipPostCall) and tt:HasScript("OnTooltipSetItem") then
                tt:HookScript("OnTooltipSetItem", function(self)
                    local _, link = self:GetItem()
                    if link and not ns.Secret(link) then pcall(tipAdd, self, tonumber(link:match("item:(%d+)"))) end
                end)
            end
        end
    end
end

-- 角标悬停：计划那格加一行「我的计划」+ 附魔对不对
local function wrapCorner()
    local BC = ns.BisCorner
    if not BC or UI.cornerWrapped then return end
    UI.cornerWrapped = true
    local enter = BC.OnEnter
    function BC.OnEnter(m)
        enter(m)
        local e = m and m._e
        local p = e and e.plan and ns.GearPlanGet()
        if not p then return end
        GameTooltip:AddLine("|cffffd100GI " .. L("我的计划：", "My plan: ") .. (p.name ~= "" and p.name or L("（未命名）", "(unnamed)")) .. "|r")
        if e.plan.e then
            local _, mine = GP.Worn(e.inv)
            GameTooltip:AddLine(L("计划附魔：", "Plan enchant: ") .. UI.EnchName(e.plan.e) .. (mine == e.plan.e and L("（已附）", " (done)") or ("|cffff5040" .. L("（还没附）", " (missing)") .. "|r")), 1, 1, 1, true)
        end
        GameTooltip:Show()
    end
end

-- 60 级 BiS 页：每格按计划那件；附魔把计划那个排第一（这一次渲染临时换掉 EnchantData 的那一格榜单，格子留着换过的那份）；汇总行前加「我的计划」
local function planTop(old, e)
    local sp = UI.EnchSpell(e)
    if not sp then return old end
    local top = { { spell = sp, n = 0, pct = 0, pctE = 0, rank = 1, plan = true } }
    for _, x in ipairs(old and old.top or {}) do
        if x.spell == sp then for k, v in pairs(x) do top[1][k] = v end; top[1].rank, top[1].plan = 1, true
        else top[#top + 1] = x end
    end
    return { k = old and old.k or 0, top = top }
end
UI.PlanTop = planTop
local function wrapBis()
    if UI.bisWrapped or not ns.Bis60Render then return end
    UI.bisWrapped = true
    local render = ns.Bis60Render
    ns.Bis60Render = function(gp, tgt)
        local p = ns.GearPlanGet()
        if not p or (ns._BisViewState and ns._BisViewState()) then return render(gp, tgt) end
        local cls = ns.MyClass()
        local full = ns.BisChosen and ns.BisChosen(cls)
        local es = full and ns.BisEnchSpec and ns.BisEnchSpec(full)
        local saved = {}
        if es then
            for k, s in pairs(p.slots) do
                local ek = k:gsub("%d$", "")
                if s.e and saved[ek] == nil then saved[ek] = es[ek] or false; es[ek] = planTop(es[ek], s.e) end
            end
        end
        local picks = ns.BisPicks
        ns.BisPicks = function(cur, c)
            local r = picks(cur, c)
            for k, s in pairs(p.slots) do r[k] = ns.BisCurItem(cls, { id = s.id }, k:gsub("%d$", "")) end
            local m = r.main
            if m and (m.two or (ns.BisItemInfo and (ns.BisItemInfo(m.id) or {}).two)) and not p.slots.off then r.off = nil end
            return r
        end
        local ok, res = pcall(render, gp, tgt)
        ns.BisPicks = picks
        for k, v in pairs(saved) do es[k] = v or nil end
        if not ok then error(res, 0) end
        local F = res and ns._BisFrame and ns._BisFrame()
        if F and F.sum then
            F.sum:SetText("|cffffd100" .. L("我的计划：", "My plan: ") .. (p.name ~= "" and p.name or L("（未命名）", "(unnamed)")) .. "|r · " .. (F.sum:GetText() or ""))
        end
        return res
    end
end
UI.WrapBis = wrapBis

-- 商人：这个商人卖计划里的装备 → 聊天框一行（拍卖行 / 附魔材料没做，见设计稿 §5.2）
function UI.Merchant()
    if not (ns.GearPlanGet() and GetMerchantNumItems) then return nil end
    local hit = {}
    for i = 1, (GetMerchantNumItems() or 0) do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        if not id and GetMerchantItemLink then local l = GetMerchantItemLink(i); id = l and tonumber(l:match("item:(%d+)")) end
        local w = id and UI.SlotsOf(id)
        if w then hit[#hit + 1] = UI.ItemName(id) .. L("（", " (") .. w .. L("）", ")") end
    end
    if #hit > 0 then ns.Print("|cff33ff99GI|r " .. L("这个商人卖你计划里的：", "This vendor sells items from your plan: ") .. table.concat(hit, L("、", ", "))) end
    return #hit
end

-- ---------- 角色面板底条 + 角标按计划换件（12-04 二改：整个在这里，内核桩开角色页签 60 级时加载；⛔ 不为底条加载 _Bis）----------
--   底条：贴角色面板（PaperDollFrame =「角色」页签，声望 / 技能页签藏）下沿外侧，60 级才出：
--     「GI 装备提升规划 · 专精 / 离 BiS 还差 N 格 · 缺附魔 M」+ [参考 ▾] [复制链接] [导入计划码]（扫码 b 期再开）
--     差几格 = BiS 角标没打勾的格数（角标关着 / _Plan 没加载 = 不写这半句，不为它拉 _Plan）
--     附魔：有计划 = 计划里设了目标附魔的格子附的不是它 →「缺附魔 M」；没计划 = 能附魔的部位穿着装备却一个附魔都没有 →「未附魔 M 格」
--       （具体推荐哪个附魔要 _Bis 的数据：点进推荐装备页再加载）
--   角标：计划里设了的格子换成计划那件（ns.BisCurItem）；计划附魔没附上 → 角标角上一个小「附」（只在有计划时才加载本子插件 → 内核 BisCorner.lua 不用改）
local BC = ns.BisCorner
local INV = {}
for sid, k in pairs(KEY_OF) do INV[k] = sid end
local ENCH = { "head", "shoulder", "back", "chest", "wrist", "hands", "legs", "feet", "main", "off" }
local OFF_OK = { INVTYPE_SHIELD = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }
local PAIR = { finger1 = "finger2", finger2 = "finger1", trinket1 = "trinket2", trinket2 = "trinket1" }
local function worn(k)
    local id, e = wornSlot(INV[k])
    return id, tonumber(e) or 0
end
GP.Worn = function(inv) return worn(KEY_OF[BC and BC._SlotId(inv) or 0] or "") end
UI.WornKey = worn

-- 没计划时：能附魔的部位穿着装备、却没附魔的格数（副手只算盾 / 武器）
function UI.Unenchanted()
    local m = 0
    for _, k in ipairs(ENCH) do
        local id, e = worn(k)
        if id and e == 0 then
            local ok = k ~= "off"
            if not ok then
                local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
                local r = f and { pcall(f, id) }
                ok = r and r[1] and OFF_OK[r[5]] or false
            end
            if ok then m = m + 1 end
        end
    end
    return m
end
-- 有计划时：设了目标附魔、身上那格附的不是它
function UI.PlanEnchMiss(p)
    local m = 0
    for k, s in pairs(p.slots) do
        if s.e then local _, e = worn(k); if e ~= s.e then m = m + 1 end end
    end
    return m
end

if BC then
    local compute = BC.Compute
    function BC.Compute(lv)
        local out, spec, l = compute(lv or (ns.db.ui and ns.db.ui.gpTest and 60) or nil)   -- 12-05 /gi gptest：按 60 级算
        local p = (l or 0) >= 60 and ns.GearPlanGet()
        local cls = ns.MyClass()
        for _, s in ipairs(p and BC.SLOTS or {}) do
            local key = s[1]
            local ps = p.slots[key]
            local it = ps and ns.BisCurItem and ns.BisCurItem(cls, { id = ps.id }, key:gsub("%d$", ""))
            if it then
                local old = out[key]
                local eq, en = worn(key)
                local e = { it = it, eq = eq, key = key, inv = s[2], plan = ps, wcl = old and old.it }
                e.state = (eq == it.id or (PAIR[key] and worn(PAIR[key]) == it.id)) and "check" or "icon"
                e.why = e.state == "check" and "worn" or nil
                e.encMiss = (ps.e and en ~= ps.e) or nil
                out[key] = e
            end
        end
        BC.list = out
        return out, spec, l
    end
    local update = BC.Update
    function BC.Update(lv)
        update(lv)
        for _, m in pairs(BC.marks) do
            local e = m:IsShown() and m._e
            local on = e and e.plan and e.encMiss
            local fs = rawget(m, "gpE")
            if on and not fs then
                fs = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                fs:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", 3, -3); fs:SetText("|cffff5040" .. L("附", "E") .. "|r")
                rawset(m, "gpE", fs)
            end
            if fs then fs:SetShown(on and true or false) end
        end
        pcall(GP.Refresh)
    end
end

-- 12-05 用户截图「UI不太美观，看看怎么设计合适」「这里也要好好设计」：装备 / 天赋两条底条共用一张卡片
-- 12-06 用户截图「有点丑，然后加个永久关闭的按钮，加个设置」：卡片第三版
--   去掉左侧 3 像素绿条和绿边（太跳）→ 深底 + 1 像素暗灰边，和暴雪面板 / 本插件设置页一个调子；
--   标题单独一行（金色 GameFontNormal），右边只让着「锚定」下拉，下拉按字宽收窄（原来固定 150 宽，标题被挤成「防护…」）；
--   状态单独一行灰色小字占满整宽；按钮 20 高、卡片 86 → 70 高；右上角小 ×：永久关掉这一条（存 ns.db.ui，整个账号），聊天框说一句怎么找回
local WHITE = "Interface\\Buttons\\WHITE8x8"
local function tipOn(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText(s:GetText(), 1, 0.82, 0); GameTooltip:AddLine(s._tip, 1, 1, 1, true); GameTooltip:Show()
end
local function tipOff() GameTooltip:Hide() end
function GP.CardLayout(b, w)
    if b._w == w then return end
    b._w = w
    b:SetSize(w, 70)
    local n = #b.btns
    local bw = math.floor((w - 20 - 6 * (n - 1)) / n)
    for i, x in ipairs(b.btns) do
        x:SetSize(bw, 20); x:ClearAllPoints()
        if i == 1 then x:SetPoint("BOTTOMLEFT", 10, 8) else x:SetPoint("LEFT", b.btns[i - 1], "RIGHT", 6, 0) end
    end
end
-- 下拉文字 + 按字宽收窄（90 ~ 170）
function GP.SetRef(b, s)
    b.ref:SetText(s .. "   ")   -- 12-05「▾」游戏字体没有 → 方框，换暴雪箭头贴图（留出箭头的位置）
    local ok, tw = pcall(b.ref.GetTextWidth, b.ref)
    tw = ok and tonumber(tw) or 0
    b.ref:SetWidth(math.max(90, math.min(170, tw + 20)))
end
-- 开 / 关一条底条 + 聊天框一行（k = gearPlanBar / talentBar）：右上角 ×（这时一定开着 → 关）和 /gi gp、/gi tbar 共用
--   关掉时告诉玩家怎么找回：设置 → 通用「角色 / 天赋面板底条」或再输一次命令
ns.ExtraSlash = ns.ExtraSlash or {}
local NAME = { gearPlanBar = { "角色面板「装备提升规划」底条", "Gear plan bar", "gp" }, talentBar = { "天赋面板「天赋参考」底条", "Talent reference bar", "tbar" } }
function GP.Toggle(k)
    local n = NAME[k]
    GP.Set(k, not GP.On(k))
    ns.Print(GP.On(k) and (L(n[1], n[2]) .. L("：已开", ": on")) or string.format(L("已关闭%s。要再打开：设置 → 通用 →「角色 / 天赋面板底条」打勾，或输入 /gi %s",
        "%s closed. Turn it back on in Settings or with /gi %s"), L(n[1], n[2]), n[3]))
end
for k, n in pairs(NAME) do ns.ExtraSlash[n[3]] = function() GP.Toggle(k) end end
-- 12-05 /gi gptest（12-06 从内核桩搬来：内核卡上限，桩里只留转发）：不到 60 级也按 60 级出底条和 BiS 角标；再输一次关
ns.ExtraSlash.gptest = function()
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.gpTest = not ns.db.ui.gpTest or nil
    pcall(GP.Refresh)
    if ns.BisCorner then pcall(ns.BisCorner.Update) end
    ns.Print(ns.db.ui.gpTest and L("装备提升规划测试模式：开（不到 60 级也按 60 级出底条和 BiS 角标；/gi gptest 关）", "Gear plan test mode: on (/gi gptest to turn off)")
        or L("装备提升规划测试模式：关", "Gear plan test mode: off"))
end
-- 下拉弹窗（内核 ns.PopMenu 那一个共用框）：再点同一个下拉 = 收起；没有 fn 的行 = 说明行，点了不关；弹窗右边对齐下拉
function GP.Pop(b, title, items)
    local m = ns._PopMenu
    if m and m:IsShown() and GP.popB == b and m.t:GetText() == title then m:Hide(); return m end
    m = ns.PopMenu(b, title, items)
    GP.popB = b
    for i, it in ipairs(items) do if not it.fn then m.rows[i]:SetScript("OnClick", nil) end end
    m:ClearAllPoints(); m:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -2)
    return m
end
-- defs = { { 字段, 文字, 点击, 提示 }, ... }；k = 开关键（右上角 × 关的是它）
function GP.Card(host, w, onRef, defs, k)
    local b = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if b.SetBackdrop then
        b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        b:SetBackdropColor(0.03, 0.03, 0.04, 0.92); b:SetBackdropBorderColor(0.32, 0.32, 0.34, 0.9)
    end
    local x = CreateFrame("Button", nil, b, "UIPanelCloseButton"); x:SetSize(20, 20); x:SetPoint("TOPRIGHT", 0, 0)
    x:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    x:SetScript("OnClick", function(_, btn)   -- 直接关（原生红叉走 HideUIPanel，战斗中被拦）
        if btn == "RightButton" then GP.Toggle(k); return end
        GP.hid[k] = true
        pcall(GP.Refresh)
        if GP.TB then pcall(GP.TB.Changed) end
        if not GP.told then GP.told = true; ns.Print(L("底条这次先关，下次开面板还在；右键 × = 永久关闭", "Hidden for now; right-click × to close for good")) end
    end)
    if host and host.HookScript then host:HookScript("OnHide", function() GP.hid[k] = nil end) end   -- 面板关掉 = 「这次」结束
    b.x = x
    b.ref = ns.Button(b, "", 120, 18, onRef); b.ref:SetPoint("RIGHT", x, "LEFT", -2, 0)
    -- 下拉箭头单独一张贴图靠右（原来拼在字里，换皮按钮上飘到右上角）
    local arw = b.ref:CreateTexture(nil, "OVERLAY")
    arw:SetTexture("Interface\\Buttons\\Arrow-Down-Up"); arw:SetSize(10, 10); arw:SetPoint("RIGHT", -5, -3); arw:SetVertexColor(1, 0.82, 0); b.ref.arw = arw
    b.t = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.t:SetPoint("TOPLEFT", 10, -8); b.t:SetPoint("RIGHT", b.ref, "LEFT", -6, 0); b.t:SetJustifyH("LEFT"); b.t:SetWordWrap(false)
    b.s = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.s:SetPoint("TOPLEFT", 10, -27); b.s:SetPoint("RIGHT", b, "RIGHT", -10, 0); b.s:SetJustifyH("LEFT"); b.s:SetWordWrap(false)
    b.btns = {}
    for i, d in ipairs(defs) do
        local bt = ns.Button(b, d[2], 100, 20, d[3])
        bt._tip = d[4]; bt:HookScript("OnEnter", tipOn); bt:HookScript("OnLeave", tipOff)
        b[d[1]] = bt; b.btns[i] = bt
    end
    GP.CardLayout(b, w)
    return b
end

-- 卡片宽 = 角色面板的宽（页签左边到面板右边），不到 360 按 360
local function barW()
    local cf, tab = _G.CharacterFrame, _G.CharacterFrameTab1
    local r, l = cf and cf.GetRight and cf:GetRight(), tab and tab.GetLeft and tab:GetLeft()
    local w = (type(r) == "number" and type(l) == "number") and math.floor(r - l) or 0
    return w > 360 and w or 360
end
function GP.Build()
    local host = _G.PaperDollFrame
    local anchor = _G.CharacterFrameTab1 or _G.CharacterFrame or host
    local b = GP.Card(host, barW(), function(s) UI.Menu(s) end, {
        { "copy", L("配装分享", "Share"), function() UI.Copy() end, L("把身上这套（装备 + 附魔）带到网站：每格都能点开改，改好发到配装广场；也能看离 BiS 还差哪几格。", "Take what you wear to the website: edit any slot, then share it.") },
        { "imp", L("导入配装", "Import"), function() UI.Import() end, L("粘贴计划码（GIGP1.…）。导入后锚定为这个角色的 BiS：角标、BiS 页、物品提示都按它算，右上角可随时切回默认 WCL。", "Paste a plan code; it becomes this character's BiS reference.") },
        { "sq", L("配装广场", "Gear square"), function() UI.Square() end, L("看本职业大家分享的配装（含附魔），挑一套复制计划码回来导入。", "Browse gear sets shared by other players.") },
    }, "gearPlanBar")
    b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    GP.bar = b
    return b
end

-- 差几格（角标没算 = nil）、附魔数、附魔是不是按计划
function GP.Count()
    local n
    if BC and BC.list and BC.Enabled() then
        n = 0
        for _, s in ipairs(BC.SLOTS) do local e = BC.list[s[1]]; if e and e.state ~= "check" then n = n + 1 end end
    end
    local p = ns.GearPlanGet()
    if p then return n, UI.PlanEnchMiss(p), true end
    return n, UI.Unenchanted(), false
end

function GP.Refresh()
    local f = _G.PaperDollFrame
    local lv = GP.Lv() or 0
    if not (f and f:IsShown() and GP.Shown("gearPlanBar") and lv >= 10) then   -- 12-05 用户「练级的角色只要有天赋点，开始都可以看」：10 级起就出（原 60）；不到 60 角标仍按练级推荐，导入的配装 60 级起锚定
        if GP.bar then GP.bar:Hide() end
        return
    end
    local b = GP.bar or GP.Build()
    GP.CardLayout(b, barW())
    local p, cls = ns.GearPlanGet(), ns.MyClass()
    local full = p and (cls .. "/" .. (p.spec or "")) or (ns.BisChosen and ns.BisChosen(cls))
    local c = full and ns.BisSpecRaw and ns.BisSpecRaw(full)
    local n, m, planE = GP.Count()
    b.t:SetText("|cff33ff99GI|r " .. L("装备提升规划", "Gear plan") .. ((c and c.zh ~= "") and (" · " .. L(c.zh, full:match("/(.+)$"))) or ""))
    b.s:SetText("|cffa8a8a8" .. (n and string.format(lv < 60 and L("离 %d 级推荐还差 |cffffffff%d|r 格 · ", "Lv %d picks: |cffffffff%d|r slots left · ") or L("离 BiS 还差 |cffffffff%d|r 格 · ", "|cffffffff%d|r slots to BiS · "), lv < 60 and lv or n, n) or "")
        .. string.format(planE and L("缺附魔 |cffffffff%d|r", "|cffffffff%d|r plan enchants missing") or L("未附魔 |cffffffff%d|r 格", "|cffffffff%d|r unenchanted"), m) .. "|r")
    GP.SetRef(b, p and (lv < 60 and L("60 级锚定：我的配装", "At 60: my plan") or L("锚定：我的配装", "Ref: my plan")) or lv < 60 and L("现在：练级推荐", "Now: leveling picks") or L("锚定：默认 WCL", "Ref: WCL"))
    b:Show()
end

do
    local f = _G.PaperDollFrame
    if f and f.HookScript then
        f:HookScript("OnShow", function() pcall(GP.Refresh); C_Timer.After(0, function() pcall(GP.Refresh) end) end)
        f:HookScript("OnHide", function() if GP.bar then GP.bar:Hide() end end)
    end
    pcall(GP.Refresh)   -- 内核桩是在打开角色页签时加载的：当场出
end

-- 12-06 /gi gp 挪到上面卡片段（和 /gi tbar 一起走 GP.Set）

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("MERCHANT_SHOW")
ev:SetScript("OnEvent", function(_, e, a)
    if e == "MERCHANT_SHOW" then pcall(UI.Merchant)
    elseif a == "GearInsight_Forever_Bis" then pcall(wrapBis) end
end)
pcall(hookTip)
pcall(wrapCorner)
pcall(wrapBis)

GP.UI = UI
