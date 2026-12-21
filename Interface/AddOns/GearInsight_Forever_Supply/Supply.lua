-- 团本物资（12-14 用户「按推荐，开工」第一批）：打开拍卖行时侧边小窗「团本物资 · <专精>（<团本>）」
--   数据：SupplyData.lua（scripts/gi_forever_raid_supply.py 生成；新团本 WCL 排行前 25 名，开打瞬间身上的合剂 / 药剂 / 食物 / 卷轴 / 武器油 + 施法表里的药水 / 符文 / 炸药）
--   每行：图标、名、高手使用率、这次带 N、包 + 银行已有、缺 N（红）、拍卖价（读 Auctionator，没扫过不显示）、「搜」
--   三档：省钱 = 必备（≥60%）· 标准 = 必备 + 推荐（30%~60%，默认）· 冲榜 = 再加「按首领」（只在某几个首领用，例：火焰抗性药水）
--   专精：当前天赋点数最多的系（BiS 页手选过 WCL 专精的照它）；标题上点一下可换本职业别的专精（按角色记住）。团本默认海加尔峰，可切深穴 / 奥妮克希亚（12-15 加；按钮按 海加尔峰 → 深穴 → 奥妮克希亚 轮换，跳过本专精没数据的）
--   ⛔ 只搜不买：不下单、不改写暴雪拍卖行任何函数；搜 = Auctionator 公开接口（MultiSearchExact）或暴雪搜索框 + 搜索按钮
--   ⛔ 「生成 Auctionator 购物清单」只在 Auctionator.API.v1.CreateShoppingList + ConvertToSearchString 都在时才显示（没有就整个按钮不出）
--   购物清单（12-15 用户「为啥没有带入所有的药剂」）：默认放这一档全部物品（设置 listAll，默认开）—— 缺的带数量 = 缺几个；
--     不缺的不写数量（Auctionator 的数量 = 要买几个，写「带」的数会让人以为还要买那么多；不写 = 只看行情、顺手补货）。关掉 = 只放缺的
--   设置：设置 → 通用 → 界面「团本物资（拍卖行）」：开拍卖行自动弹 / 默认档位（本子插件加载时追加，存档键 ns.db.supply）
local _, ns = ...; ns = _G.GearInsightForever or ns
if type(ns) ~= "table" or not ns.L then return end
local L = function(cn, en) return ns.L(cn, en) end
local SP = {}
ns.Supply = SP
local RAW = ns.SupplyRaw or {}

local function none() end
local function secret(v) return ns.Secret and ns.Secret(v) end
local function call(f, ...) if type(f) ~= "function" then return nil end local ok, a, b, c = pcall(f, ...); if ok then return a, b, c end end

-- ---------- 设置（ns.db.supply：auto 开拍卖行自动弹 · tier 默认档位 1/2/3 · raid 默认团本 · spec[角色] 手选专精 · listAll 购物清单放全部 · buf 备货档 1刚好/2稳妥/3屯货 · classMat 职业特有材料）----------
SP.DEF = { auto = true, tier = 2, raid = "hyjal", listAll = true, buf = 2, classMat = true }
local function db()
    ns.db.supply = ns.db.supply or {}
    return ns.db.supply
end
function SP.Opt(k)
    local d = ns.db and ns.db.supply
    local v = d and d[k]
    if v == nil then return SP.DEF[k] end
    return v
end
function SP.SetOpt(k, v)
    if not ns.db then return end
    if v == SP.DEF[k] then db()[k] = nil else db()[k] = v end
    if k == "tier" then SP.tier = nil end
    if k == "buf" then SP.buf = nil end
    if SP.f and SP.f:IsShown() then SP.Refresh() end
end

-- ---------- 专精 ----------
local TREES = {
    WARRIOR = { "Arms", "Fury", "Protection" }, PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER = { "BeastMastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
    PRIEST = { "Discipline", "Holy", "Shadow" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
    MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID = { "Balance", "Feral", "Restoration" },
}
local SPEC_ZH = { Arms = "武器", Fury = "狂怒", Protection = "防护", Holy = "神圣", Retribution = "惩戒", BeastMastery = "野兽控制",
    Marksmanship = "射击", Survival = "生存", Assassination = "刺杀", Combat = "战斗", Subtlety = "敏锐", Discipline = "戒律",
    Shadow = "暗影", Elemental = "元素", Enhancement = "增强", Restoration = "恢复", Arcane = "奥术", Fire = "火焰", Frost = "冰霜",
    Affliction = "痛苦", Demonology = "恶魔学识", Destruction = "毁灭", Balance = "平衡", Feral = "野性", Guardian = "守护" }
local SPEC_EN = { BeastMastery = "Beast Mastery" }
function SP.SpecName(s) return L(SPEC_ZH[s] or s, SPEC_EN[s] or s) end
local RAID_ZH = { hyjal = { "海加尔峰", "Hyjal Summit" }, deeps = { "深穴", "Barrow Deeps" }, onyxia = { "奥妮克希亚", "Onyxia" } }
SP.RAIDS = { "hyjal", "deeps", "onyxia" }   -- 12-15 奥妮克希亚的巢穴（WCL zone 3001）；切换按钮按这个顺序轮换
function SP.RaidName(r) local t = RAID_ZH[r]; return t and L(t[1], t[2]) or tostring(r) end
local KIND = { flask = { "合剂", "Flask" }, elixir = { "药剂", "Elixir" }, food = { "食物", "Food" }, scroll = { "卷轴", "Scroll" },
    weapon = { "武器油", "Weapon" }, potion = { "药水", "Potion" }, rune = { "符文", "Rune" }, explosive = { "炸药", "Explosive" },
    bandage = { "绷带", "Bandage" }, reagent = { "职业材料", "Class Reagent" }, ammo = { "弹药", "Ammo" }, other = { "其他", "Other" } }
function SP.KindName(k) local t = KIND[k] or KIND.other; return L(t[1], t[2]) end

-- ---------- 12-19 职业特有消耗材料（DB2 1.60.1.71427 实核物品 ID；按团本给足宽裕用量）----------
--   noAH = true：绑定自备品（灵魂碎片 / 盗贼毒药），仍统计已有/缺口并提示，但不进拍卖行搜索与购物清单
--   src = "vendor" 施法材料商/拍卖行可补 · "self" 野外吸取/自制 · "ah" 拍卖行/专业制作
local CLASS_ITEM_META = {
    [274387] = { kind = "ammo", zh = "迅捷羽毛箭", en = "Swiftfeather Arrow" },
    [274388] = { kind = "ammo", zh = "迅捷打击弹", en = "Swiftstrike Shot" },
    [18042]  = { kind = "ammo", zh = "瑟银之箭", en = "Thorium Headed Arrow" },
    [15997]  = { kind = "ammo", zh = "瑟银弹", en = "Thorium Shells" },
    [19316]  = { kind = "ammo", zh = "冰线箭矢", en = "Ice Threaded Arrow" },
    [19317]  = { kind = "ammo", zh = "冰线枪弹", en = "Ice Threaded Bullet" },
    [11285]  = { kind = "ammo", zh = "锯齿箭", en = "Jagged Arrow" },
    [10513]  = { kind = "ammo", zh = "秘银螺旋弹", en = "Mithril Gyro-Shot" },
    [8928]   = { kind = "reagent", zh = "速效毒药 VI", en = "Instant Poison VI" },
    [20844]  = { kind = "reagent", zh = "致命毒药 V", en = "Deadly Poison V" },
    [5140]   = { kind = "reagent", zh = "闪光粉", en = "Flash Powder" },
    [5530]   = { kind = "reagent", zh = "致盲粉", en = "Blinding Powder" },
    [17020]  = { kind = "reagent", zh = "魔粉", en = "Arcane Powder" },
    [17031]  = { kind = "reagent", zh = "传送符文", en = "Rune of Teleportation" },
    [17032]  = { kind = "reagent", zh = "传送门符文", en = "Rune of Portals" },
    [17056]  = { kind = "reagent", zh = "轻羽毛", en = "Light Feather" },
    [17029]  = { kind = "reagent", zh = "神圣蜡烛", en = "Sacred Candle" },
    [17026]  = { kind = "reagent", zh = "野生棘根草", en = "Wild Thornroot" },
    [17038]  = { kind = "reagent", zh = "铁木种子", en = "Ironwood Seed" },
    [21177]  = { kind = "reagent", zh = "王者印记", en = "Symbol of Kings" },
    [17033]  = { kind = "reagent", zh = "神圣符印", en = "Symbol of Divinity" },
    [17030]  = { kind = "reagent", zh = "十字章", en = "Ankh" },
    [6265]   = { kind = "reagent", zh = "灵魂碎片", en = "Soul Shard" },
    [5565]   = { kind = "reagent", zh = "地狱火石", en = "Infernal Stone" },
    [16583]  = { kind = "reagent", zh = "恶魔雕像", en = "Demonic Figurine" },
    [8952]   = { kind = "food", zh = "烤鹌鹑（宠粮）", en = "Roasted Quail (Pet)" },
    [8957]   = { kind = "food", zh = "刺脊比目鱼", en = "Spinefin Halibut" },
    [8950]   = { kind = "food", zh = "自制樱桃馅饼", en = "Homemade Cherry Pie" },
    [14530]  = { kind = "bandage", zh = "厚符文布绷带", en = "Heavy Runecloth Bandage" },
    [3387]   = { kind = "potion", zh = "有限无敌药水", en = "Limited Invulnerability Potion" },
    [5634]   = { kind = "potion", zh = "自由行动药剂", en = "Free Action Potion" },
}

-- 六大主城「附近商人」坐标兜底（1453暴风/1455铁炉/1457达纳/1454奥格/1456雷霆/1458幽暗；优先用内核 ReagentSrc 精确表）
local CITY_VENDORS = {
    reagent = {
        [1453] = { 53.0, 65.8, "欧文·沃弗（施法材料商）", "Owen Vaughn (Reagents)" },
        [1455] = { 42.0, 52.8, "巴瑞姆·石锤（施法材料商）", "Barim Jurgenstaad (Reagents)" },
        [1457] = { 41.2, 49.4, "凯德蕾妮（施法材料商）", "Kyndri (Reagents)" },
        [1454] = { 47.4, 53.8, "哈格鲁斯（施法材料商）", "Hagrus (Reagents)" },
        [1456] = { 41.8, 53.6, "希尔瓦（施法材料商）", "Chepi (Reagents)" },
        [1458] = { 62.2, 44.6, "汉娜·阿克尔（施法材料商）", "Hannah Akeley (Reagents)" },
    },
    poison = {
        [1453] = { 78.2, 57.6, "斯琳娜（毒药商）", "Sly Garrett (Poison Supplies)" },
        [1455] = { 53.6, 15.0, "托萨尔（毒药商）", "Tansy Puddlefizz (Poison Supplies)" },
        [1457] = { 33.4, 15.8, "阿兰娜（毒药商）", "Andrus (Poison Supplies)" },
        [1454] = { 42.6, 49.2, "雷克库尔（毒药商）", "Rekkul (Poison Supplies)" },
        [1458] = { 84.4, 73.2, "伊泽基尔·格雷夫斯（毒药商）", "Ezekiel Graves (Poison Supplies)" },
    },
    inn = {
        [1453] = { 60.4, 75.2, "旅店老板奥里森（宠物肉食）", "Innkeeper Allison (Food)" },
        [1455] = { 18.6, 51.6, "旅店老板火须（宠物肉食）", "Innkeeper Firebrew (Food)" },
        [1457] = { 67.4, 15.6, "旅店老板塞琳（宠物肉食）", "Innkeeper Saelienne (Food)" },
        [1454] = { 54.0, 68.4, "旅店老板格雷什卡（宠物肉食）", "Innkeeper Gryshka (Food)" },
        [1456] = { 45.6, 64.4, "旅店老板帕拉（宠物肉食）", "Innkeeper Pala (Food)" },
        [1458] = { 67.8, 38.2, "旅店老板诺曼（宠物肉食）", "Innkeeper Norman (Food)" },
    },
}

function SP.PinVendor(id, vKind)
    local mid = C_Map and C_Map.GetBestMapForUnit and call(C_Map.GetBestMapForUnit, "player")
    if secret(mid) then mid = nil end
    -- 1. 优先查内核 ReagentSrc 里当前地图的同名商人
    local R = ns.ReagentSrc
    local d = R and R.items and R.items[id]
    if d and d.v and mid and C_Map and C_Map.GetMapInfo then
        local info = call(C_Map.GetMapInfo, mid)
        local zname = info and not secret(info.name) and info.name or nil
        if zname then
            for _, v in ipairs(d.v) do
                if (v[3] == zname or v[4] == zname) and v[5] and v[6] and v[5] > 0 then
                    local nm = L(v[1], v[2])
                    if ns.ShowOnMap then pcall(ns.ShowOnMap, mid, { { v[5], v[6] } }, nm)
                    elseif C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
                        pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mid, v[5] / 100, v[6] / 100))
                    end
                    ns.Print(string.format(L("已标出附近商人：%s（%s %.1f, %.1f）", "Pinned nearby vendor: %s (%s %.1f, %.1f)"), nm, zname, v[5], v[6]))
                    return true
                end
            end
        end
    end
    -- 2. 主城常用施法材料商 / 毒药商 / 旅店兜底
    local tbl = CITY_VENDORS[vKind or "reagent"] or CITY_VENDORS.reagent
    local hit = mid and tbl[mid]
    if hit then
        local nm = L(hit[3], hit[4])
        if ns.ShowOnMap then pcall(ns.ShowOnMap, mid, { { hit[1], hit[2] } }, nm)
        elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
            pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mid, hit[1] / 100, hit[2] / 100))
        end
        ns.Print(string.format(L("已标出附近商人：%s（%.1f, %.1f，小地图箭头指路）", "Pinned nearby vendor: %s (%.1f, %.1f)"), nm, hit[1], hit[2]))
        return true
    end
    ns.Print(L("当前不在六大主城内：回主城点「指路」或问城内卫兵找施法材料商 / 毒药商", "Not in a capital city: click Find Vendor in a capital or ask a city guard"))
    return false
end

local function hunterUsesGun()
    local iid = GetInventoryItemID and call(GetInventoryItemID, "player", 18)
    if not iid then return false end
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(fn) ~= "function" then return false end
    local ok, _, _, _, _, _, classID, subClassID = pcall(fn, iid)
    return ok and classID == 2 and subClassID == 3
end

-- 每个职业特有消耗品清单：
--   buyWhere = "ah" 拍卖行可买 · "vendor" 附近商人可买（施法材料商/毒药商/旅店，不走拍卖行防被宰）· "self" 职业自备（自制/吸取）
--   vPrice = DB2 实核商店单价（铜）；vKind = "reagent"|"poison"|"inn"
local CLASS_SUPPLIES = {
    HUNTER = {
        { id = "AMMO", tier = 1, qty = { hyjal = 3200, deeps = 2400, onyxia = 1000 }, buyWhere = "ah",
          noteCN = "按当前远程武器自动选箭/弹（同效计入瑟银/冰线/锯齿/秘银）", noteEN = "Auto-matched to your ranged weapon (Thorium/Ice/Jagged counted)" },
        { id = 8952, tier = 1, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, alt = { 8957, 8950 }, buyWhere = "vendor", vKind = "inn", vPrice = 800,
          noteCN = "团本宠物口粮（旅店/肉商直买，同效计入鱼肉/馅饼，防宠物掉快乐降伤害）", noteEN = "Pet food from nearby innkeeper/butcher (prevents pet happiness drop)" },
        { id = 14530, tier = 2, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, buyWhere = "ah",
          noteCN = "脱战/假死应急回血，减轻治疗压力", noteEN = "Emergency self-heal after Feign Death" },
    },
    ROGUE = {
        { id = 5140, tier = 1, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, buyWhere = "vendor", vKind = "poison", vPrice = 25,
          noteCN = "消失保命/清仇恨必备（附近毒药商 25铜直买，无需拍卖行）", noteEN = "Required for Vanish (25c at nearby poison vendor)" },
        { id = 8928, tier = 1, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, alt = { 8927 }, buyWhere = "self",
          noteCN = "盗贼核心主副手毒药（毒药商买原料后自行制作）", noteEN = "Core Rogue poison (self-crafted from poison vendor mats)" },
        { id = 20844, tier = 2, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, alt = { 8985 }, buyWhere = "self",
          noteCN = "长时间首领战副手毒药（自行制作）", noteEN = "Boss off-hand poison (self-crafted)" },
        { id = 5530, tier = 2, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, buyWhere = "ah",
          noteCN = "致盲控场材料（草药制作/拍卖行可买）", noteEN = "Required for Blind (AH / crafted)" },
        { id = 14530, tier = 2, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, buyWhere = "ah",
          noteCN = "消失/脱战应急回血", noteEN = "Emergency self-heal" },
    },
    MAGE = {
        { id = 17020, tier = 1, qty = { hyjal = 60, deeps = 40, onyxia = 20 }, buyWhere = "vendor", vKind = "reagent", vPrice = 1000,
          noteCN = "奥术光辉（全团群体智力）施法材料，附近材料商 10银直买", noteEN = "Arcane Brilliance reagent (10s at nearby reagent vendor)" },
        { id = 17032, tier = 1, qty = { hyjal = 10, deeps = 10, onyxia = 5 }, buyWhere = "vendor", vKind = "reagent", vPrice = 2000,
          noteCN = "团本结束开主城传送门必备（附近材料商 20银直买）", noteEN = "Portal reagent (20s at nearby reagent vendor)" },
        { id = 17031, tier = 2, qty = { hyjal = 10, deeps = 10, onyxia = 5 }, buyWhere = "vendor", vKind = "reagent", vPrice = 1000,
          noteCN = "个人传送主城补货/回城（附近材料商 10银直买）", noteEN = "Teleport reagent (10s at nearby reagent vendor)" },
        { id = 17056, tier = 2, qty = { hyjal = 20, deeps = 15, onyxia = 10 }, buyWhere = "ah",
          noteCN = "缓落术（跳台/防摔伤）材料，拍卖行可买", noteEN = "Slow Fall reagent (AH)" },
    },
    PRIEST = {
        { id = 17029, tier = 1, qty = { hyjal = 60, deeps = 40, onyxia = 20 }, buyWhere = "vendor", vKind = "reagent", vPrice = 1000,
          noteCN = "坚韧/精神/暗抗全团祷言必备（附近材料商 10银直买）", noteEN = "Prayer raid buff reagent (10s at nearby reagent vendor)" },
        { id = 17056, tier = 2, qty = { hyjal = 10, deeps = 10, onyxia = 5 }, buyWhere = "ah",
          noteCN = "漂浮术材料（拍卖行可买）", noteEN = "Levitate reagent (AH)" },
    },
    DRUID = {
        { id = 17026, tier = 1, qty = { hyjal = 60, deeps = 40, onyxia = 20 }, buyWhere = "vendor", vKind = "reagent", vPrice = 1000,
          noteCN = "野性赐福（全团群体爪子）材料，附近材料商 10银直买", noteEN = "Gift of the Wild reagent (10s at nearby reagent vendor)" },
        { id = 17038, tier = 1, qty = { hyjal = 20, deeps = 15, onyxia = 5 }, buyWhere = "vendor", vKind = "reagent", vPrice = 2000,
          noteCN = "复生（战复队友）核心材料，附近材料商 20银直买", noteEN = "Rebirth combat-res reagent (20s at nearby reagent vendor)" },
    },
    PALADIN = {
        { id = 21177, tier = 1, qty = { hyjal = 100, deeps = 80, onyxia = 40 }, buyWhere = "vendor", vKind = "reagent", vPrice = 150,
          noteCN = "强效祝福（全团王者/力量/智慧/拯救）材料，附近材料商 30银/20个直买", noteEN = "Greater Blessings reagent (30s/20 at nearby reagent vendor)" },
        { id = 17033, tier = 2, qty = { hyjal = 10, deeps = 10, onyxia = 5 }, buyWhere = "vendor", vKind = "reagent", vPrice = 2000,
          noteCN = "神圣干涉保治疗防跑尸（附近材料商 20银直买）", noteEN = "Divine Intervention reagent (20s at nearby reagent vendor)" },
    },
    SHAMAN = {
        { id = 17030, tier = 1, qty = { hyjal = 10, deeps = 10, onyxia = 5 }, buyWhere = "vendor", vKind = "reagent", vPrice = 2000,
          noteCN = "复生（原地自起救团）核心材料，附近材料商 20银直买", noteEN = "Reincarnation reagent (20s at nearby reagent vendor)" },
    },
    WARLOCK = {
        { id = 6265, tier = 1, qty = { hyjal = 32, deeps = 28, onyxia = 16 }, buyWhere = "self", maxCap = 36,
          noteCN = "发糖 / 灵魂石 / 拉人 / 暗影灼烧核心消耗（进本前野外吸满）", noteEN = "Healthstones / Soulstone / Summons (farm before raid)" },
        { id = 5565, tier = 2, qty = { hyjal = 5, deeps = 5, onyxia = 2 }, buyWhere = "vendor", vKind = "reagent", vPrice = 5000,
          noteCN = "地狱火召唤材料（附近材料商 50银直买）", noteEN = "Inferno reagent (50s at nearby reagent vendor)" },
        { id = 16583, tier = 2, qty = { hyjal = 5, deeps = 5, onyxia = 2 }, buyWhere = "vendor", vKind = "reagent", vPrice = 10000,
          noteCN = "末日仪式召唤材料（附近材料商 1金直买）", noteEN = "Ritual of Doom reagent (1g at nearby reagent vendor)" },
    },
    WARRIOR = {
        { id = 14530, tier = 1, qty = { hyjal = 20, deeps = 20, onyxia = 10 }, buyWhere = "ah",
          noteCN = "无治疗/脱战间隙自救回血必备", noteEN = "Essential emergency self-heal for Warriors" },
        { id = 3387, tier = 2, qty = { hyjal = 10, deeps = 8, onyxia = 5 }, buyWhere = "ah",
          noteCN = "群嘲 / AOE 爆发 OT 保命神药", noteEN = "LIP: AoE taunt / threat-dump lifesaver" },
        { id = 5634, tier = 2, qty = { hyjal = 5, deeps = 5, onyxia = 3 }, buyWhere = "ah",
          noteCN = "免疫昏迷与定身控场", noteEN = "Stun & movement-impairing immunity" },
    },
}

-- ---------- 备货倍率与宽裕取整（1=刚好×1.0 · 2=稳妥×1.5默认 · 3=屯货×2.0）----------
SP.BUF_BTN = { { "刚好", "Exact" }, { "稳妥", "Safe" }, { "屯货", "Stock" } }
local function roundUp(n, step)
    step = step or 1
    return math.max(step, math.ceil(n / step) * step)
end
local MIN_SAFE = {
    flask = { hyjal = 3, deeps = 2, onyxia = 2 },
    elixir = { hyjal = 10, deeps = 8, onyxia = 4 },
    food = { hyjal = 20, deeps = 15, onyxia = 5 },
    weapon = { hyjal = 10, deeps = 6, onyxia = 4 },
}
local MIN_STOCK = {
    flask = { hyjal = 4, deeps = 3, onyxia = 2 },
    elixir = { hyjal = 15, deeps = 12, onyxia = 6 },
    food = { hyjal = 30, deeps = 20, onyxia = 10 },
    weapon = { hyjal = 15, deeps = 10, onyxia = 6 },
}
function SP.ScaleQty(basePer, kind, raid, tier, bufIdx, isClassMat, maxCap)
    basePer = math.max(1, tonumber(basePer) or 1)
    bufIdx = bufIdx or SP.buf or SP.Opt("buf") or 2
    local q
    if isClassMat then
        -- 职业特有材料基数已按实战宽裕设定：刚好=0.7×，稳妥=1.0×，屯货=1.5×
        local step = (kind == "ammo") and 200 or (basePer >= 20 and 10 or (basePer >= 10 and 5 or 1))
        if bufIdx == 1 then q = roundUp(math.ceil(basePer * 0.7), step)
        elseif bufIdx == 3 then q = roundUp(math.ceil(basePer * 1.5), step)
        else q = basePer end
        if maxCap and q > maxCap then q = maxCap end
        return math.max(1, q)
    end
    if bufIdx == 1 then return basePer end
    local mult = (bufIdx == 3) and 2.0 or 1.5
    local raw = math.ceil(basePer * mult - 1e-9)
    local floors = (bufIdx == 3) and MIN_STOCK or MIN_SAFE
    local fl = floors[kind] and floors[kind][raid]
    if tier == 3 then
        q = math.max(bufIdx == 3 and 5 or 3, raw)
    elseif kind == "food" or kind == "potion" or kind == "rune" or kind == "explosive" or kind == "scroll" or kind == "bandage" or kind == "other" then
        q = roundUp(math.max(fl or 5, raw), 5)
    else
        q = math.max(fl or 1, raw)
    end
    return q
end

function SP.ClassItems(cls, raid, tier, bufIdx)
    local list = CLASS_SUPPLIES[cls]
    if not list then return {} end
    local out = {}
    for _, def in ipairs(list) do
        if def.tier <= tier then
            local id, alt = def.id, def.alt
            if id == "AMMO" then
                if hunterUsesGun() then id, alt = 274388, { 15997, 19317, 10513 }
                else id, alt = 274387, { 18042, 19316, 11285 } end
            end
            local base = (def.qty and def.qty[raid]) or (def.qty and def.qty.deeps) or 10
            local per = SP.ScaleQty(base, (CLASS_ITEM_META[id] and CLASS_ITEM_META[id].kind) or "reagent", raid, def.tier, bufIdx, true, def.maxCap)
            local bw = def.buyWhere or "ah"
            out[#out + 1] = {
                id = id, tier = def.tier, pct = 100, per = per, alt = alt,
                classMat = true, buyWhere = bw, noAH = (bw ~= "ah") or nil,
                vKind = def.vKind, vPrice = def.vPrice,
                noteCN = def.noteCN, noteEN = def.noteEN,
            }
        end
    end
    return out
end

function SP.MyClass()
    local ok, _, c = pcall(UnitClass or none, "player")
    return ok and type(c) == "string" and not secret(c) and c or nil
end
local function charKey()
    local n = UnitName and UnitName("player") or "?"
    return tostring(n) .. "-" .. tostring((GetRealmName and GetRealmName()) or "")
end
-- 自动：BiS 页手选的 WCL 专精（_Plan 加载了才有 ns.BisChosen）> 天赋点数最多的系 > 本职业第一个有数据的专精
function SP.AutoSpec(cls)
    if ns.BisChosen then
        local full = call(ns.BisChosen, cls)
        local ws = type(full) == "string" and full:match("/(%a+)$")
        if ws and SP.Specs(cls)[ws] then return ws end
    end
    local t = ns.MyMainTree and call(ns.MyMainTree)
    local ws = t and TREES[cls] and TREES[cls][t]
    if ws and SP.Specs(cls)[ws] then return ws end
    local order = SP.SpecOrder(cls)
    return order[1]
end
function SP.Spec(cls)
    local d = ns.db and ns.db.supply and ns.db.supply.spec
    local ws = d and d[charKey()]
    if ws and SP.Specs(cls)[ws] then return ws, false end
    return SP.AutoSpec(cls), true
end
function SP.SetSpec(ws)
    if not ns.db then return end
    local d = db()
    d.spec = d.spec or {}
    d.spec[charKey()] = ws
    if SP.f and SP.f:IsShown() then SP.Refresh() end
end

-- ---------- 数据（每职业一串字，只拆本职业；行格式见 gi_forever_raid_supply.py write_lua）----------
local parsed = {}
function SP.Specs(cls)
    if parsed[cls] then return parsed[cls] end
    local out, order = {}, {}
    local s = cls and RAW[cls]
    if type(s) == "string" then
        for spec, raid, n, rows in s:gmatch("\n(%a+)\t(%a+)\t(%d+)\t([^\n]*)") do
            local sp = out[spec]
            if not sp then sp = {}; out[spec] = sp; order[#order + 1] = spec end
            local list = {}
            for row in rows:gmatch("[^;]+") do
                local id, tier, pct, per, bs, al = row:match("^(%d+),(%d+),(%d+),(%d+),?([%d:]*),?([%d:]*)$")
                if id then
                    local bosses, alt
                    if bs ~= "" then
                        bosses = {}
                        for b in bs:gmatch("%d+") do bosses[#bosses + 1] = tonumber(b) end
                    end
                    if al ~= "" then   -- 同效物品（同一个光环 / 武器附魔的别的物品，例：几种同属性的食物）：「已有」一起数
                        alt = {}
                        for a in al:gmatch("%d+") do alt[#alt + 1] = tonumber(a) end
                    end
                    list[#list + 1] = { id = tonumber(id), tier = tonumber(tier), pct = tonumber(pct), per = tonumber(per), bosses = bosses, alt = alt }
                end
            end
            sp[raid] = { n = tonumber(n), items = list }
        end
    end
    out._order = order
    parsed[cls] = out
    return out
end
function SP.SpecOrder(cls) return SP.Specs(cls)._order or {} end
-- 物品：{ kind, zh, en }（只查用到的那几件）
local imeta = {}
function SP.Item(id)
    if imeta[id] then return imeta[id] end
    local cm = CLASS_ITEM_META[id]
    if cm then imeta[id] = cm; return cm end
    local s = RAW.item
    local kind, zh, en
    if type(s) == "string" then kind, zh, en = s:match("\n" .. id .. "\t(%a+)\t([^\t\n]*)\t([^\n]*)") end
    local m = { kind = kind or "other", zh = zh or "", en = en or "" }
    imeta[id] = m
    return m
end
function SP.BossName(enc)
    local s = RAW.boss
    local zh, en
    -- ⛔ 别写成 `local zh, en = x and s:match(...)`：and 只留第一个返回值（插件老坑 #1）
    if type(s) == "string" then zh, en = s:match("\n" .. enc .. "\t%a+\t([^\t\n]*)\t([^\n]*)") end
    if not zh then return "#" .. tostring(enc) end
    return L(zh, en ~= "" and en or zh)
end

-- ---------- 游戏接口：名字 / 图标 / 数量 / 拍卖价 / 钱 ----------
function SP.Name(id)
    local n = (C_Item and C_Item.GetItemNameByID) and call(C_Item.GetItemNameByID, id)
    if type(n) ~= "string" or n == "" or secret(n) then n = call(GetItemInfo or none, id) end
    if type(n) == "string" and n ~= "" and not secret(n) then return n, true end
    if C_Item and C_Item.RequestLoadItemDataByID then call(C_Item.RequestLoadItemDataByID, id) end
    local m = SP.Item(id)
    return L(m.zh ~= "" and m.zh or ("#" .. id), m.en ~= "" and m.en or (m.zh ~= "" and m.zh or ("#" .. id))), false
end
function SP.Icon(id)
    local ic = (C_Item and C_Item.GetItemIconByID) and call(C_Item.GetItemIconByID, id)
    if not ic and GetItemIcon then ic = call(GetItemIcon, id) end
    if ic and not secret(ic) then return ic end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- 包 + 银行（includeBank；《无限》客户端优先 C_Item.GetItemCount，没有全局 GetItemCount 的时候也能用）
function SP.Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = f and call(f, id, true)
    n = (not secret(n)) and tonumber(n) or 0
    return n
end
local function auctionatorApi()
    local A = rawget(_G, "Auctionator")
    local api = type(A) == "table" and type(A.API) == "table" and A.API.v1
    return type(api) == "table" and api or nil
end
SP.Api = auctionatorApi
-- 拍卖价（铜）：Auctionator 扫过才有；没装 / 没扫过 = nil（不显示）。读法同主插件 BagStub.lua 的「拍卖比商店」
function SP.Price(id)
    local api = auctionatorApi()
    if not (api and api.GetAuctionPriceByItemID) then return nil end
    local p = call(api.GetAuctionPriceByItemID, "GearInsight", id)
    p = tonumber(p)
    if p and p > 0 then return p end
    return nil
end
function SP.Money()
    local m = GetMoney and call(GetMoney)
    return (not secret(m)) and tonumber(m) or 0
end
function SP.MoneyText(c)
    c = math.floor(tonumber(c) or 0)
    local g, s, b = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = {}
    if g > 0 then t[#t + 1] = string.format(L("%d金", "%dg"), g) end
    if s > 0 then t[#t + 1] = string.format(L("%d银", "%ds"), s) end
    if (b > 0 and g == 0) or #t == 0 then t[#t + 1] = string.format(L("%d铜", "%dc"), b) end
    return table.concat(t, "")
end

-- ---------- 清单（纯计算，测试直接调）----------
-- tier：1 省钱（必备）/ 2 标准（必备 + 推荐）/ 3 冲榜（全部含按首领）
-- bufIdx：1 刚好(×1) / 2 稳妥(×1.5+取整，默认) / 3 屯货(×2)；withClass：是否附加本职业特有消耗材料（默认按设置）
-- → rows = { { id, tier, pct, per, basePer, bosses, kind, have, miss, price, cost, classMat, noAH } }, sum = { n, miss, cost, noPrice, money, short, selfMiss }
function SP.Rows(cls, spec, raid, tier, count, price, bufIdx, withClass)
    count, price = count or SP.Count, price or SP.Price
    bufIdx = bufIdx or SP.buf or SP.Opt("buf") or 2
    if withClass == nil then withClass = SP.Opt("classMat") end
    local sp = SP.Specs(cls)[spec]
    local d = sp and sp[raid]
    local ahRows, vendRows, selfRows, seen = {}, {}, {}, {}
    local sum = { n = d and d.n or 0, miss = 0, ahMiss = 0, vendorMiss = 0, selfMiss = 0, cost = 0, vendorCost = 0, noPrice = 0, money = SP.Money() }
    local function push(it)
        if seen[it.id] then return end
        seen[it.id] = true
        local kind = SP.Item(it.id).kind
        local bw = it.buyWhere or "ah"
        local noAH = (bw ~= "ah") or it.noAH or nil
        local per = it.classMat and it.per or SP.ScaleQty(it.per, kind, raid, it.tier, bufIdx, false)
        local have = count(it.id) or 0
        for _, a in ipairs(it.alt or {}) do have = have + (count(a) or 0) end
        local miss = per - have
        if miss < 0 then miss = 0 end
        local p = (bw == "ah") and price(it.id) or ((bw == "vendor") and it.vPrice or nil)
        local r = {
            id = it.id, tier = it.tier, pct = it.pct, per = per, basePer = it.per, bosses = it.bosses, alt = it.alt,
            kind = kind, have = have, miss = miss, price = p, cost = p and p * miss or nil,
            classMat = it.classMat, buyWhere = bw, noAH = noAH, vKind = it.vKind, vPrice = it.vPrice,
            noteCN = it.noteCN, noteEN = it.noteEN,
        }
        if bw == "vendor" then vendRows[#vendRows + 1] = r
        elseif bw == "self" then selfRows[#selfRows + 1] = r
        else ahRows[#ahRows + 1] = r end
        if miss > 0 then
            sum.miss = sum.miss + 1
            if bw == "vendor" then
                sum.vendorMiss = sum.vendorMiss + 1
                if p then sum.vendorCost = sum.vendorCost + p * miss end
            elseif bw == "self" then
                sum.selfMiss = sum.selfMiss + 1
            else
                sum.ahMiss = sum.ahMiss + 1
                if p then sum.cost = sum.cost + p * miss else sum.noPrice = sum.noPrice + 1 end
            end
        end
    end
    for _, it in ipairs(d and d.items or {}) do
        if it.tier <= tier then push(it) end
    end
    if withClass then
        for _, it in ipairs(SP.ClassItems(cls, raid, tier, bufIdx)) do push(it) end
    end
    -- 按渠道分三大段排好：拍卖行可买 → 附近商人可买 → 职业自备
    local rows = {}
    for _, r in ipairs(ahRows) do rows[#rows + 1] = r end
    for _, r in ipairs(vendRows) do rows[#rows + 1] = r end
    for _, r in ipairs(selfRows) do rows[#rows + 1] = r end
    sum.ahCount, sum.vendorCount, sum.selfCount = #ahRows, #vendRows, #selfRows
    sum.short = (sum.cost + sum.vendorCost) > sum.money
    return rows, sum
end

-- ---------- 拍卖行：搜（⛔ 只搜不买）----------
local function ahFrame()
    for _, n in ipairs({ "AuctionHouseFrame", "AuctionFrame" }) do
        local f = rawget(_G, n)
        if type(f) == "table" and f.IsShown and f:IsShown() then return f, n end
    end
end
SP.AHFrame = ahFrame
local function blizzSearch(name)
    local ah = rawget(_G, "AuctionHouseFrame")
    local bar = type(ah) == "table" and ah.IsShown and ah:IsShown() and ah.SearchBar
    if bar and bar.SearchBox and bar.SearchButton then
        bar.SearchBox:SetText(name)
        bar.SearchButton:Click()
        return true, "blizzard"
    end
    local box, btn = rawget(_G, "BrowseName"), rawget(_G, "BrowseSearchButton")
    if box and btn then
        local br, tab = rawget(_G, "AuctionFrameBrowse"), rawget(_G, "AuctionFrameTab1")
        if br and br.IsShown and not br:IsShown() and tab and tab.Click then tab:Click() end
        box:SetText(name)
        btn:Click()
        return true, "classic"
    end
    return false, "nobox"
end
-- names = 一个名字或一串名字；Auctionator 在 = 一次精确多搜；不在 = 暴雪搜索框搜第一个
function SP.Search(names)
    if type(names) == "string" then names = { names } end
    if not names or #names == 0 then return false, "empty" end
    if not ahFrame() then return false, "closed" end
    local api = auctionatorApi()
    local f = api and (api.MultiSearchExact or api.MultiSearch)
    if f and pcall(f, "GearInsight", names) then return true, "auctionator" end
    return blizzSearch(names[1])
end
-- 「搜全部缺的」：有 Auctionator 一次搜完；没有 = 每点一次搜下一个（自动跳过绑定自备品如灵魂碎片/盗贼毒药）
function SP.SearchMissing(rows)
    local names = {}
    for _, r in ipairs(rows or {}) do
        if r.miss > 0 and not r.noAH then names[#names + 1] = (SP.Name(r.id)) end
    end
    if #names == 0 then return false, "none" end
    local api = auctionatorApi()
    if api and (api.MultiSearchExact or api.MultiSearch) then return SP.Search(names) end
    SP.seq = ((SP.seq or 0) % #names) + 1
    local ok, why = SP.Search(names[SP.seq])
    return ok, why, SP.seq, #names
end
-- Auctionator 购物清单：两个接口都在才算有（实测见 project 记忆 forever-raid-supply-1214）
function SP.CanList()
    local api = auctionatorApi()
    return api ~= nil and type(api.CreateShoppingList) == "function" and type(api.ConvertToSearchString) == "function"
end
SP.LIST_NAME = "GearInsight 团本物资"
-- 清单里会放几样：listAll 开 = 这一档全部可拍卖物品；关 = 只数缺的可拍卖物品（自动排除绑定自备品）
function SP.ListCount(rows, all)
    if all == nil then all = SP.Opt("listAll") end
    local n = 0
    for _, r in ipairs(rows or {}) do if not r.noAH and (all or r.miss > 0) then n = n + 1 end end
    return n
end
-- all：nil = 按设置 listAll。缺的 quantity = 缺几个；不缺的不写 quantity（自动排除灵魂碎片/毒药等非拍卖物品）
-- → ok, 件数, 其中缺的件数
function SP.MakeList(rows, all)
    if not SP.CanList() then return false, "noapi" end
    if all == nil then all = SP.Opt("listAll") end
    local api, list, nMiss = auctionatorApi(), {}, 0
    for _, r in ipairs(rows or {}) do
        if not r.noAH and (all or r.miss > 0) then
            local q = r.miss > 0 and r.miss or nil
            local s = call(api.ConvertToSearchString, "GearInsight", { searchString = (SP.Name(r.id)), isExact = true, quantity = q })
            if type(s) == "string" then
                list[#list + 1] = s
                if q then nMiss = nMiss + 1 end
            end
        end
    end
    if #list == 0 then return false, "none" end
    local ok = pcall(api.CreateShoppingList, "GearInsight", SP.LIST_NAME, list)
    return ok, #list, nMiss
end
local function listText(rows)
    local all, n = SP.Opt("listAll"), SP.ListCount(rows)
    if n == 0 then return L("生成购物清单", "Shopping list") end
    if all then return string.format(L("生成购物清单（全部 %d 样）", "Shopping list (all %d)"), n) end
    return string.format(L("生成购物清单（缺的 %d 样）", "Shopping list (%d missing)"), n)
end

-- ---------- 小窗 ----------
local W, ROWH = 472, 20
local C_TIER = { "|cffff8040", "|cffffd100", "|cff80c0ff" }
local function tierTag(t)
    if t == 1 then return C_TIER[1] .. L("必备", "Must") .. "|r" end
    if t == 2 then return C_TIER[2] .. L("推荐", "Rec") .. "|r" end
    return C_TIER[3] .. L("按首领", "Boss") .. "|r"
end
SP.TierTag = tierTag
local TIER_BTN = { { "省钱", "Budget" }, { "标准", "Standard" }, { "冲榜", "Parse" } }
local function curTier() return SP.tier or SP.Opt("tier") end
local function curRaid() return SP.raid or SP.Opt("raid") end
local function curBuf() return SP.buf or SP.Opt("buf") or 2 end
-- 下一个团本（12-15 三个团本轮换）：have(r) 为真才算（本专精有数据）；一个都没有就按顺序给下一个
function SP.NextRaid(r, have)
    local list, at = SP.RAIDS, 0
    for i, k in ipairs(list) do if k == r then at = i end end
    for d = 1, #list - 1 do
        local k = list[(at + d - 1) % #list + 1]
        if not have or have(k) then return k end
    end
    return list[at % #list + 1]
end
-- plain = 不套 ns.SkinButton（每行的「搜」：皮肤每个按钮多建一套贴图，行多了内存涨得快）
local function btn(parent, w, h, text, fn, plain)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    if ns.SkinButton and not plain then pcall(ns.SkinButton, b) end
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end
local function fs(parent, font, justify)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    t:SetJustifyH(justify or "LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    return t
end
local function tipHide() if GameTooltip then GameTooltip:Hide() end end

local function rowTip(self)
    local r = self.data
    if not (r and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    -- ⛔ SetItemByID（不用 SetHyperlink：Auctionator 给它的物品走异步等加载，会把别的提示价格一起卡住）
    if GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, r.id) else GameTooltip:AddLine((SP.Name(r.id)), 1, 1, 1) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(string.format(L("GI 团本物资：%s · %s", "GI raid supplies: %s · %s"), tierTag(r.tier), SP.KindName(r.kind)), 1, 0.82, 0)
    if r.classMat then
        local srcTxt = (r.buyWhere == "self") and L("职业自备（野外吸取 / 自制，非拍卖行购买）", "Self-prepared class item (not on AH)")
            or ((r.buyWhere == "vendor") and L("附近商人可买（施法材料商 / 毒药商 / 旅店直买，不走拍卖行防溢价）", "Nearby vendor item (buy at vendor, cheaper than AH)")
            or L("拍卖行可买 · 职业特有消耗品", "AH buyable · class consumable"))
        GameTooltip:AddLine(srcTxt, 0.45, 0.95, 0.72, true)
        if r.noteCN then GameTooltip:AddLine(L(r.noteCN, r.noteEN or r.noteCN), 1, 1, 1, true) end
    else
        GameTooltip:AddLine(string.format(L("高手使用率 %d%%（WCL 新团本排行，本专精 %d 人）", "Used by %d%% of top players (WCL raid rankings, %d players)"), r.pct, SP.cur and SP.cur.n or 0), 1, 1, 1, true)
    end
    local bufNote = (not r.classMat and r.basePer and r.per ~= r.basePer) and string.format(L("（WCL均值 %d → 含开荒/灭团余量）", " (WCL avg %d + wipe buffer)"), r.basePer) or ""
    GameTooltip:AddLine(string.format(L("这次团本建议带 %d 个%s · 包和银行已有 %d · 缺 %d", "Bring %d this raid%s · have %d (bags + bank) · need %d"), r.per, bufNote, r.have, r.miss), 1, 1, 1, true)
    if r.bosses then
        local t = {}
        for _, b in ipairs(r.bosses) do t[#t + 1] = SP.BossName(b) end
        GameTooltip:AddLine(L("只在这些首领用：", "Only for: ") .. table.concat(t, L("、", ", ")), 0.5, 0.75, 1, true)
    end
    if r.alt then
        local t = {}
        for i, a in ipairs(r.alt) do if i <= 4 then t[#t + 1] = (SP.Name(a)) end end
        GameTooltip:AddLine(L("同效果的也算已有：", "Same effect, counted as owned: ") .. table.concat(t, L("、", ", ")) .. (#r.alt > 4 and "…" or ""), 0.7, 0.7, 0.7, true)
    end
    if r.buyWhere == "vendor" and r.price then
        GameTooltip:AddLine(string.format(L("商店参考价 %s / 个（点击「指路」在地图标出附近商人）", "Vendor price ~%s each (click Pin for nearby vendor)"), SP.MoneyText(r.price)), 0.45, 0.90, 1, true)
    elseif r.price then
        GameTooltip:AddLine(string.format(L("拍卖价 %s / 个（Auctionator）", "AH price %s each (Auctionator)"), SP.MoneyText(r.price)), 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

function SP.Build()
    if SP.f then return SP.f end
    local f = CreateFrame("Frame", "GearInsightForeverSupply", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(W, 120)
    f:SetFrameStrata("HIGH")
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    if f.SetBackdrop then
        pcall(f.SetBackdrop, f, { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        if f.SetBackdropColor then f:SetBackdropColor(0.05, 0.06, 0.08, 0.95) end
        if f.SetBackdropBorderColor then f:SetBackdropBorderColor(1, 0.82, 0, 0.6) end
    end
    -- 标题：「团本物资 · 平衡（海加尔峰）」，点专精名换专精
    f.title = btn(f, 250, 18, "", function(self) SP.SpecMenu(self) end)
    f.title:SetPoint("TOPLEFT", 6, -5)
    f.title:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("团本物资", "Raid supplies"), 1, 0.82, 0)
        GameTooltip:AddLine(L("按 WCL 新团本排行前 25 名同专精高手实际带的消耗品；点这里换本职业别的专精", "Consumables the top 25 of your spec actually brought to the new raids (WCL); click to pick another spec"), 1, 1, 1, true)
        if ns.AHPanel and ns.AHPanel.TIP then GameTooltip:AddLine(ns.AHPanel.TIP(), 0.6, 0.8, 1, true) end
        GameTooltip:Show()
    end)
    f.title:SetScript("OnLeave", tipHide)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetSize(20, 20); close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() SP.Hide() end)
    f.off = btn(f, 56, 16, L("不再弹", "Never"), function()
        SP.SetOpt("auto", false)
        SP.Hide()
        ns.Print(L("团本物资不再自动弹；拍卖行右上角「团本物资」按钮照样能打开，设置 → 界面 可以改回",
            "Raid supplies won't pop up anymore - the Raid supplies button on the AH still opens it; Settings > Interface to turn it back on"))
    end)
    f.off:SetPoint("RIGHT", close, "LEFT", -2, 0)
    f.raid = btn(f, 76, 18, "", function()
        SP.raid = SP.nextRaid or SP.NextRaid(curRaid())
        SP.Refresh()
    end)
    f.raid:SetPoint("TOPLEFT", 6, -26)
    f.tiers = {}
    for i, t in ipairs(TIER_BTN) do
        local b = btn(f, 52, 18, L(t[1], t[2]), function() SP.tier = i; SP.Refresh() end)
        b:SetPoint("LEFT", i == 1 and f.raid or f.tiers[i - 1], "RIGHT", 4, 0)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(L(t[1], t[2]), 1, 0.82, 0)
            GameTooltip:AddLine(({ L("只带必备（≥60% 高手在用 + 职业核心材料）", "Must-haves only (60%+ of top players + core class reagents)"),
                L("必备 + 推荐（30%~60% + 职业常用材料）", "Must-haves + recommended (30-60% + class items)"),
                L("全部，含只在某几个首领用的（抗性药水等）", "Everything, incl. boss-specific (resistance potions etc.)") })[i], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", tipHide)
        f.tiers[i] = b
    end
    -- 12-19 备货倍率切换按钮（稳妥 ×1.5 默认 → 屯货 ×2 → 刚好 ×1）+ 职业材料快捷开关
    f.buf = btn(f, 84, 18, "", function()
        local nx = (curBuf() % 3) + 1
        SP.SetOpt("buf", nx)
    end)
    f.buf:SetPoint("LEFT", f.tiers[3], "RIGHT", 6, 0)
    f.buf:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("备货宽裕度（点击切换）", "Stock buffer (click to cycle)"), 1, 0.82, 0)
        GameTooltip:AddLine(L("稳妥（默认）：在 WCL 均值上加约 1.5 倍灭团/小怪余量并整组取整\n屯货：约 2 倍双周屯货量\n刚好：按 WCL 单次过本均值（无灭团余量）",
            "Safe (default): ~1.5x WCL avg with wipe/trash buffer & stack rounding\nStock: ~2x double-lockout stock\nExact: raw WCL boss-only avg"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.buf:SetScript("OnLeave", tipHide)
    f.cmat = btn(f, 68, 18, "", function()
        SP.SetOpt("classMat", not SP.Opt("classMat"))
    end)
    f.cmat:SetPoint("LEFT", f.buf, "RIGHT", 4, 0)
    f.cmat:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("职业特有消耗材料", "Class-specific consumables"), 1, 0.82, 0)
        GameTooltip:AddLine(L("包含当前职业专属材料：猎人箭弹、盗贼毒药/闪光粉、法师魔粉/符文、牧师蜡烛、德鲁伊棘根草/铁木种子、骑士王者印记、萨满十字章、术士灵魂碎片、战士绷带/有限无敌等",
            "Includes class items: ammo, Rogue poisons/powders, Mage powder/runes, Priest candles, Druid thornroot/seeds, Paladin symbols, Shaman ankhs, Warlock shards, Warrior bandages/LIP"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.cmat:SetScript("OnLeave", tipHide)
    -- 列头（加宽适配 4 位数猎人箭弹）
    local hy = -48
    f.h = {}
    local cols = { { "物品", "Item", 30, "LEFT" }, { "来源", "Top", 232, "RIGHT" }, { "建议", "Bring", 272, "RIGHT" },
        { "已有", "Have", 312, "RIGHT" }, { "缺", "Need", 350, "RIGHT" }, { "拍卖价", "AH", 412, "RIGHT" } }
    for i, c in ipairs(cols) do
        local t = fs(f, "GameFontDisableSmall", c[4])
        t:SetText(L(c[1], c[2]))
        if c[4] == "LEFT" then t:SetPoint("TOPLEFT", c[3], hy) else t:SetPoint("TOPRIGHT", f, "TOPLEFT", c[3], hy) end
        f.h[i] = t
    end
    f.rows = {}
    f.secs = {}   -- 分组标题（拍卖行可买 / 附近商人可买 / 职业自备）
    f.empty = fs(f, "GameFontDisableSmall")
    f.empty:SetPoint("TOPLEFT", 10, hy - 18)
    f.sum = fs(f, "GameFontHighlightSmall")
    f.all = btn(f, 110, 20, L("搜全部缺的", "Search missing"), function()
        local ok, why, i, n = SP.SearchMissing(SP.rows)
        if why == "none" then ns.Print(L("这一档的东西都带够了", "You already have everything on this list"))
        elseif not ok then ns.Print(L("先打开拍卖行的浏览 / 搜索页再点", "Open the Auction House browse / search tab first"))
        elseif i then f.all:SetText(string.format(L("搜下一个 %d/%d", "Next %d/%d"), i % n + 1, n)) end
    end)
    f.all:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("搜全部缺的", "Search missing"), 1, 0.82, 0)
        GameTooltip:AddLine(auctionatorApi() and L("用 Auctionator 一次精确搜出所有缺的（只搜不买）", "One exact Auctionator search for everything missing (search only, never buys)")
            or L("没装 Auctionator：每点一次用暴雪搜索框搜下一个缺的（只搜不买）", "No Auctionator: each click searches the next missing item (search only, never buys)"), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.all:SetScript("OnLeave", tipHide)
    f.list = btn(f, 190, 20, L("生成购物清单", "Shopping list"), function()
        local ok, n, nMiss = SP.MakeList(SP.rows)
        if ok and SP.Opt("listAll") then
            ns.Print(string.format(L("已生成 Auctionator 购物清单「%s」：全部 %d 件（缺的 %d 件带数量 = 缺几个；不缺的不写数量，看行情、顺手补货）",
                "Auctionator shopping list \"%s\" created: all %d items (%d missing with qty = missing; the rest without qty, for prices / top-ups)"), SP.LIST_NAME, n, nMiss))
        elseif ok then ns.Print(string.format(L("已生成 Auctionator 购物清单「%s」：%d 件（只放缺的，数量 = 缺几个）", "Auctionator shopping list \"%s\" created: %d items (missing only, qty = missing)"), SP.LIST_NAME, n))
        elseif n == "none" then ns.Print(SP.Opt("listAll") and L("这一档没有要带的", "Nothing on this list") or L("这一档的东西都带够了", "You already have everything on this list"))
        else ns.Print(L("Auctionator 购物清单接口用不了", "Auctionator shopping-list API not available")) end
    end)
    f.list:SetPoint("LEFT", f.all, "RIGHT", 6, 0)
    f.list:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(L("生成 Auctionator 购物清单", "Make Auctionator shopping list"), 1, 0.82, 0)
        if SP.Opt("listAll") then
            GameTooltip:AddLine(L("当前：放这一档全部物品。缺的带数量（= 缺几个）；不缺的不写数量，方便一起看行情、顺手补货",
                "Now: every item on this list. Missing ones with qty (= missing); the rest without qty, to check prices / top up"), 1, 1, 1, true)
        else
            GameTooltip:AddLine(L("当前：只放缺的，数量 = 缺几个", "Now: missing items only, qty = missing"), 1, 1, 1, true)
        end
        GameTooltip:AddLine(L("设置 → 界面「购物清单包含全部物品（不只缺的）」可切换；只搜不买", "Toggle in Settings > Interface \"Shopping list includes every item\"; search only, never buys"), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    f.list:SetScript("OnLeave", tipHide)
    f:Hide()
    SP.f = f
    return f
end

local function buildRow(f, i)
    local r = CreateFrame("Button", nil, f)
    r:SetSize(W - 12, ROWH)
    r.ic = r:CreateTexture(nil, "ARTWORK"); r.ic:SetSize(18, 18); r.ic:SetPoint("LEFT", 0, 0)
    r.t = fs(r); r.t:SetPoint("LEFT", r.ic, "RIGHT", 4, 0); r.t:SetWidth(176)
    r.pct = fs(r, nil, "RIGHT"); r.pct:SetPoint("RIGHT", r, "LEFT", 226, 0)
    r.per = fs(r, nil, "RIGHT"); r.per:SetPoint("RIGHT", r, "LEFT", 266, 0)
    r.have = fs(r, nil, "RIGHT"); r.have:SetPoint("RIGHT", r, "LEFT", 306, 0)
    r.miss = fs(r, nil, "RIGHT"); r.miss:SetPoint("RIGHT", r, "LEFT", 344, 0)
    r.price = fs(r, nil, "RIGHT"); r.price:SetPoint("RIGHT", r, "LEFT", 406, 0)
    r.b = btn(r, 40, 18, L("搜", "Find"), function(self)
        local d = self:GetParent().data
        if not d then return end
        if d.buyWhere == "vendor" then
            SP.PinVendor(d.id, d.vKind)
            return
        end
        if d.noAH then
            ns.Print(L(d.noteCN or "该物品为职业绑定自备品，无法在拍卖行购买", d.noteEN or "This class item is self-prepared and not sold on the AH"))
            return
        end
        local nm, real = SP.Name(d.id)
        if not real then ns.Print(L("这件东西的名字游戏还没读到，过一秒再点一次", "Item info is still loading - click again in a second")); return end
        if not SP.Search(nm) then ns.Print(L("先打开拍卖行的浏览 / 搜索页再点", "Open the Auction House browse / search tab first")) end
    end, true)
    r.b:SetPoint("RIGHT", 0, 0)
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", tipHide)
    r:SetPoint("TOPLEFT", 6, -64 - (i - 1) * (ROWH + 1))
    f.rows[i] = r
    return r
end

function SP.Refresh()
    local f = SP.Build()
    local cls = SP.MyClass()
    local spec = cls and SP.Spec(cls)
    local raid, tier = curRaid(), curTier()
    local mine = spec and (SP.Specs(cls)[spec] or {}) or {}
    local function have(k) return mine[k] ~= nil end
    if spec and not mine[raid] then
        raid = SP.NextRaid(raid, have)
    end
    local d = spec and (SP.Specs(cls)[spec] or {})[raid]
    SP.cur = d
    f.title:SetText(string.format(L("团本物资 · %s（%s）▼", "Raid supplies · %s (%s) ▼"), spec and SP.SpecName(spec) or "?", SP.RaidName(raid)))
    SP.nextRaid = SP.NextRaid(raid, spec and have or nil)
    f.raid:SetText(SP.RaidName(SP.nextRaid))
    for i, b in ipairs(f.tiers) do
        local t = TIER_BTN[i]
        b:SetText((i == tier) and ("|cff33ff99" .. L(t[1], t[2]) .. "|r") or L(t[1], t[2]))
    end
    local bi = curBuf()
    if f.buf then
        local bt = SP.BUF_BTN[bi] or SP.BUF_BTN[2]
        f.buf:SetText(string.format(L("量:%s", "Qty:%s"), "|cff33ff99" .. L(bt[1], bt[2]) .. "|r"))
    end
    if f.cmat then
        local on = SP.Opt("classMat")
        f.cmat:SetText(on and ("|cff33ff99" .. L("职业材料", "Class") .. "|r") or ("|cff808080" .. L("职业材料", "Class") .. "|r"))
    end
    local SECH = 16
    local SEC_LABEL = {
        ah = { "|cffffd100", "拍卖行可买（AH）", "Auction House" },
        vendor = { "|cff44e5c0", "附近商人可买（材料商 / 毒药商 / 旅店，不走AH）", "Nearby Vendor (Reagents / Poison / Inn)" },
        self = { "|cffc090ff", "职业自备（自制 / 吸取）", "Self-Prepared" },
    }
    local function secHdr(idx, y, kind)
        local h = f.secs[idx]
        if not h then
            h = CreateFrame("Frame", nil, f)
            h:SetSize(W - 12, SECH)
            local bg = h:CreateTexture(nil, "BACKGROUND")
            bg:SetTexture("Interface\\Buttons\\WHITE8x8")
            bg:SetAllPoints(h)
            bg:SetVertexColor(0.10, 0.12, 0.16, 0.85)
            h.t = fs(h, "GameFontNormalSmall", "LEFT")
            h.t:SetPoint("LEFT", 4, 0)
            f.secs[idx] = h
        end
        local meta = SEC_LABEL[kind] or SEC_LABEL.ah
        h.t:SetText(meta[1] .. L(meta[2], meta[3]) .. "|r")
        h:ClearAllPoints(); h:SetPoint("TOPLEFT", 6, y)
        h:Show()
        return y - (SECH + 1)
    end
    local rows, sum = {}, nil
    if spec then rows, sum = SP.Rows(cls, spec, raid, tier) end
    SP.rows = rows
    local y, secIdx, lastSec = -64, 0, nil
    local multiSec = sum and ((sum.vendorCount or 0) > 0 or (sum.selfCount or 0) > 0)
    for i, d0 in ipairs(rows) do
        local bw = d0.buyWhere or "ah"
        if multiSec and bw ~= lastSec then
            secIdx = secIdx + 1
            y = secHdr(secIdx, y, bw)
            lastSec = bw
        end
        local r = f.rows[i] or buildRow(f, i)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 6, y)
        y = y - (ROWH + 1)
        r.data = d0
        r.ic:SetTexture(SP.Icon(d0.id))
        local nm = SP.Name(d0.id)
        local tag = d0.tier == 3 and (" " .. C_TIER[3] .. "·" .. L("首领", "boss") .. "|r") or ""
        r.t:SetText(nm .. tag)
        if d0.classMat then
            local ctag = (bw == "vendor") and ("|cff44e5c0" .. L("商人", "Shop") .. "|r")
                or ((bw == "self") and ("|cffc090ff" .. L("自备", "Self") .. "|r")
                or ("|cff44e5a0" .. L("职业", "Cls") .. "|r"))
            r.pct:SetText(ctag)
        else
            r.pct:SetText((d0.tier == 1 and C_TIER[1] or (d0.tier == 2 and C_TIER[2] or C_TIER[3])) .. d0.pct .. "%|r")
        end
        r.per:SetText(tostring(d0.per))
        r.have:SetText(d0.have > 0 and ("|cff33ff99" .. d0.have .. "|r") or "|cff8080800|r")
        r.miss:SetText(d0.miss > 0 and ("|cffff3333" .. d0.miss .. "|r") or "|cff33ff99-|r")
        if bw == "vendor" then
            r.price:SetText(d0.price and ("|cff66ddff" .. SP.MoneyText(d0.price) .. "|r") or ("|cff66ddff" .. L("商店", "Shop") .. "|r"))
            r.b:SetText(L("指路", "Pin"))
        elseif bw == "self" then
            r.price:SetText("|cff808080" .. L("自备", "Self") .. "|r")
            r.b:SetText(L("自备", "Self"))
        else
            r.price:SetText(d0.price and SP.MoneyText(d0.price) or "")
            r.b:SetText(L("搜", "Find"))
        end
        r:Show()
    end
    for i = #rows + 1, #f.rows do f.rows[i]:Hide(); f.rows[i].data = nil end
    for i = secIdx + 1, #f.secs do f.secs[i]:Hide() end
    if #rows == 0 then
        f.empty:SetText(spec and L("这一档没有要带的（换个档位 / 团本看看）", "Nothing on this list - try another level / raid")
            or L("没找到你这个专精的数据", "No data for your spec"))
        f.empty:Show()
        y = y - 18
    else
        f.empty:Hide()
    end
    -- 预计花费 vs 身上的钱（清晰区分 AH 与附近商人缺口）
    local line
    if sum and sum.miss == 0 then
        line = "|cff33ff99" .. L("都带够了", "All set") .. "|r"
    elseif sum then
        local money = SP.MoneyText(sum.money)
        local extra = ""
        if (sum.vendorMiss or 0) > 0 then extra = extra .. string.format(L(" · 附近商人缺%d", " · Vendor %d"), sum.vendorMiss) end
        if (sum.selfMiss or 0) > 0 then extra = extra .. string.format(L(" · 自备缺%d", " · Self %d"), sum.selfMiss) end
        line = string.format(L("AH缺%d 约%s%s%s · 身上 %s", "AH %d ~%s%s%s · Gold %s"), sum.ahMiss or sum.miss,
            (sum.short and "|cffff3333" or "|cffffffff") .. SP.MoneyText(sum.cost) .. "|r",
            sum.noPrice > 0 and string.format(L("(+%d无价)", "(+%d?)"), sum.noPrice) or "", extra, money)
    else
        line = ""
    end
    f.sum:ClearAllPoints(); f.sum:SetPoint("TOPLEFT", 8, y - 4); f.sum:SetText(line)
    f.all:ClearAllPoints(); f.all:SetPoint("TOPLEFT", 6, y - 22)
    f.all:SetText(L("搜全部缺的", "Search missing"))
    SP.seq = nil
    f.list:SetText(listText(rows))
    if SP.CanList() then f.list:Show() else f.list:Hide() end
    f:SetHeight(-(y - 22) + 26)
    return rows, sum
end

-- 12-15 用户截图「这俩最好别重合」：原来只在「专业路线 · 拍卖行找」先开着时排到它下面，后开的专业小窗照样贴拍卖行右边 → 整块叠住；
--   改由内核 ns.AHPanel 统一摆（ProfStub.lua：贴拍卖行右边，压住另一个小窗才贴它外侧；Shift 拖动存位置；关一个另一个不跳）
local function anchor(f)
    local host = ahFrame()
    if ns.AHPanel then return ns.AHPanel.Place(f, "supply", host, { f.title }) end
    f:ClearAllPoints()
    if host then f:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, -24) else f:SetPoint("CENTER") end
end
SP.Anchor = anchor
function SP.Show()
    if not ns.db then return false end
    SP.InjectTW()
    local f = SP.Build()
    SP.Refresh()   -- 先定好行数和高度、显示出来，再摆位（要量自己多高才知道下面放不放得下）
    f:Show()
    anchor(f)
    return true
end
function SP.Hide() if SP.f then SP.f:Hide() end; tipHide() end
function SP.Toggle() if SP.f and SP.f:IsShown() then SP.Hide() else SP.Show() end end

function SP.SpecMenu(anchorBtn)
    local cls = SP.MyClass()
    if not cls then return end
    local cur, auto = SP.Spec(cls)
    local items = {}
    items[#items + 1] = { text = (auto and "|cff33ff99> |r" or "   ") .. string.format(L("自动（%s）", "Auto (%s)"), SP.SpecName(SP.AutoSpec(cls) or "?")),
        fn = function() SP.SetSpec(nil) end }
    for _, ws in ipairs(SP.SpecOrder(cls)) do
        items[#items + 1] = { text = ((not auto and ws == cur) and "|cff33ff99> |r" or "   ") .. SP.SpecName(ws), fn = function() SP.SetSpec(ws) end }
    end
    if ns.PopMenu then
        ns.PopMenu(anchorBtn, L("按哪个专精看团本物资", "Which spec"), items)
    else   -- 没有菜单：轮换
        local order, nx = SP.SpecOrder(cls), nil
        for i, ws in ipairs(order) do if ws == cur then nx = order[i % #order + 1] end end
        SP.SetSpec(nx or order[1])
    end
end

-- ---------- 拍卖行上的「团本物资」按钮（自动弹关了也能打开）+ 事件 ----------
local supplyBtns = setmetatable({}, { __mode = "k" })   -- GI-499：不往暴雪拍卖行框体写字段
SP._supplyBtns = supplyBtns
local function attachBtn()
    local host = ahFrame() or rawget(_G, "AuctionHouseFrame") or rawget(_G, "AuctionFrame")
    if type(host) ~= "table" or supplyBtns[host] or not host.GetFrameLevel then return end
    local b = btn(host, 96, 22, L("团本物资", "Raid supplies"), function() SP.Toggle() end)
    b:SetFrameLevel((host:GetFrameLevel() or 1) + 20)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("GearInsight · " .. L("团本物资", "Raid supplies"), 1, 0.82, 0)
        GameTooltip:AddLine(L("本专精高手进新团本带什么、你还缺几个、拍卖价；开拍卖行自动弹可在 设置 → 界面 关", "What top players of your spec bring to the new raids, what you're missing, AH prices; auto-popup toggle in Settings > Interface"), 1, 1, 1, true)
        if ns.AHBtn and ns.AHBtn.TIP then GameTooltip:AddLine(ns.AHBtn.TIP(), 0.6, 0.8, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", tipHide)
    supplyBtns[host] = b
    -- 12-15 用户截图「冲专业」被无限副本手册的「扫描行情」压住：位置交给内核 ProfStub.lua 统一排（避开别的插件按钮 + Shift 拖动 + 设置里恢复默认）
    if ns.AHBtnAdd then ns.AHBtnAdd(host, b, "supply") else b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -162, -2) end
end
SP.AttachBtn = attachBtn

local ev = CreateFrame("Frame")
SP._ev = ev
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "PLAYER_MONEY" }) do
    pcall(ev.RegisterEvent, ev, e)
end
local pending = false
local function later(fn, sec)
    if C_Timer and C_Timer.After then C_Timer.After(sec or 0.3, fn) else fn() end
end
local function refreshSoon()
    if pending or not (SP.f and SP.f:IsShown()) then return end
    pending = true
    later(function() pending = false; if SP.f and SP.f:IsShown() then SP.Refresh() end end, 0.4)
end
function SP.OnAHShow()
    pcall(attachBtn)
    if ns.db and SP.Opt("auto") then SP.Show() end
end
ev:SetScript("OnEvent", function(_, e)
    if e == "AUCTION_HOUSE_SHOW" then
        later(SP.OnAHShow, 0.2)   -- 等拍卖行框体先摆好（和专业路线小窗一样贴在右边）
    elseif e == "AUCTION_HOUSE_CLOSED" then
        SP.Hide()
    else
        refreshSoon()
    end
end)
-- Auctionator 扫完价格库更新 → 刷新拍卖价
do
    local api = auctionatorApi()
    if api and api.RegisterForDBUpdate then pcall(api.RegisterForDBUpdate, "GearInsight", refreshSoon) end
end

-- ---------- 繁体：本子插件的界面文案（SupplyTW.lua 生成的对照）并进繁体表（繁体客户端 / 选了繁體才有 ns.TW_PHRASE）----------
function SP.InjectTW()
    local P, T = ns.TW_PHRASE, ns.SupplyTW
    if SP.twDone or type(P) ~= "table" or type(T) ~= "table" then return end
    for k, v in pairs(T) do if P[k] == nil then P[k] = v end end
    SP.twDone = true
end

-- ---------- 设置 → 通用 → 界面：末尾追加「团本物资（拍卖行）」（照 TrinketWin.lua：往现成的组里加，不另登记新组）----------
do
    local g = ns.SettingsGroup and ns.SettingsGroup("ui")
    local have = false
    for _, it in ipairs(g and g.items or {}) do if it.id == "supply.auto" then have = true end end
    if g and g.items and not have then
        local KEYS = "团本物资 物资 消耗品 合剂 药剂 药水 拍卖行 购物清单 Auctionator raid supplies consumables flask potion"
        local list = {
            { type = "head", id = "supply.head", text = function() return L("团本物资（拍卖行）", "Raid supplies (Auction House)") end },
            { type = "check", id = "supply.auto", keys = KEYS,
              text = function() return L("打开拍卖行时自动弹出「团本物资」小窗（本专精高手带什么 / 你缺几个 / 拍卖价）", "Pop up Raid supplies when opening the Auction House (what top players bring / what you need / AH prices)") end,
              get = function() return SP.Opt("auto") and true or false end, set = function(v) SP.SetOpt("auto", v and true or false) end },
            { type = "check", id = "supply.listall", keys = KEYS,
              text = function() return L("购物清单包含全部物品（不只缺的）", "Shopping list includes every item (not just missing)") end,
              get = function() return SP.Opt("listAll") and true or false end, set = function(v) SP.SetOpt("listAll", v and true or false) end },
            { type = "check", id = "supply.classmat", keys = KEYS,
              text = function() return L("包含本职业特有消耗材料（箭弹 / 毒药 / 施法材料 / 灵魂碎片 / 绷带等）", "Include class-specific reagents & consumables (ammo / poisons / reagents / shards)") end,
              get = function() return SP.Opt("classMat") and true or false end, set = function(v) SP.SetOpt("classMat", v and true or false) end },
            { type = "label", id = "supply.tierlabel", w = 70, text = function() return L("默认档位：", "Default:") end },
        }
        for i, t in ipairs(TIER_BTN) do
            list[#list + 1] = { type = "check", radio = true, inline = true, id = "supply.tier" .. i, keys = KEYS, step = 70,
                text = function() return L(t[1], t[2]) end,
                get = function() return SP.Opt("tier") == i end, set = function() SP.SetOpt("tier", i) end }
        end
        list[#list + 1] = { type = "note", id = "supply.note",
            text = function() return L("省钱 = 只带必备（≥60% 高手在用）· 标准 = 必备 + 推荐（30%~60%）· 冲榜 = 再加只在某几个首领用的（抗性药水等）。只搜不买",
                "Budget = must-haves (60%+) · Standard = + recommended (30-60%) · Parse = + boss-specific (resistance potions etc.). Search only, never buys") end }
        for _, it in ipairs(list) do ns.AddSettingItem("ui", it) end
    end
end

if ns.RegisterWindow then   -- 设置 → 窗口与提醒（弹出的东西都能在这里永久关 / 打开）
    ns.RegisterWindow({ key = "raidSupply", order = 56.2, title = function() return L("团本物资（拍卖行）", "Raid supplies (AH)") end,
        avail = function() return ns.Supply ~= nil end,
        state = function() return SP.Opt("auto") and L("开拍卖行自动弹", "Pops up at the AH") or L("不自动弹（拍卖行上点「团本物资」打开）", "Manual (Raid supplies button on the AH)") end,
        actions = function()
            local on = SP.Opt("auto")
            return { { text = on and L("不再自动弹", "Stop auto-popup") or L("开拍卖行自动弹", "Auto-popup"), fn = function() SP.SetOpt("auto", not on) end } }
        end })
end

-- 第一次开拍卖行时才随暴雪拍卖行界面一起加载（LoadWith）：那一下 AUCTION_HOUSE_SHOW 可能已经发过了 → 加载完自己看一眼
later(function() if ahFrame() then SP.OnAHShow() end end, 0.3)
