-- 12-28 角色面板 / 观察窗「GI 装备洞察」侧边栏（按需加载子插件 GearInsight_Forever_GearSide）
--   融合 TinyInspect 紧凑列表 + 竞品洞察面板 + GI 独有特色：
--   ① 暗黑曜石 + 暗金 1px 描边统一视觉，自动吸附 CharacterFrame / InspectFrame 右侧（自动避让 TinyInspect 等已有侧栏），顶栏带 [GI洞察] 折叠开关；
--   ② 60 级直连 WCL 海加尔峰总 BOSS DPS（治疗 HPS）前 20 名实测数据：每格显示前 5 排名与使用率 %（如 #1 95%）、BiS 达标进度条、悬停直接看海山前 5 装备概率与出处；
--   ③ < 60 级直连 GI 专精属性权重（SpecGear + PlanBestGearItems）：每格显示推荐/权重评分、达标进度条，悬停看同级推荐件与提升 %；
--   ④ GI 无限服专属附魔诊断（EnchantData）：已附主流绿钻 / 非主流黄钻 / 缺附魔橙红叹号，悬停直接给出海山前 20 最常用附魔与效果；
--   ⑤ 自动扫描身上套装件数（如 克罗多克战甲 2/5、T1 4/8）、官方口径平均装等、自己耐久度、一键切换专精预览、「只看缺口」筛选、一键跳推荐装备页 / 发配装简报。
--   ⛔ 晚于主插件加载：文件头 ns = _G.GearInsightForever or ns；保密值先过 ns.Secret；不碰暴雪全局、只 HookScript；提示用 SetInventoryItem（不用 SetHyperlink）
local _, ns = ...; ns = _G.GearInsightForever or ns

local GS = {}
ns.GearSide = GS
local L = function(a, b) return ns.L and ns.L(a, b) or a end
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf"

local SLOTS = {
    { "head",     "HeadSlot",          "头部", "Head",  true  },
    { "neck",     "NeckSlot",          "颈部", "Neck",  true  },
    { "shoulder", "ShoulderSlot",      "肩部", "Shld",  true  },
    { "back",     "BackSlot",          "背部", "Back",  true  },
    { "chest",    "ChestSlot",         "胸部", "Chest", true  },
    { "wrist",    "WristSlot",         "手腕", "Wrist", true  },
    { "hands",    "HandsSlot",         "手部", "Hands", true  },
    { "waist",    "WaistSlot",         "腰部", "Waist", false },
    { "legs",     "LegsSlot",          "腿部", "Legs",  true  },
    { "feet",     "FeetSlot",          "脚部", "Feet",  true  },
    { "finger1",  "Finger0Slot",       "戒1",  "Rng1",  false },
    { "finger2",  "Finger1Slot",       "戒2",  "Rng2",  false },
    { "trinket1", "Trinket0Slot",      "饰1",  "Trk1",  false },
    { "trinket2", "Trinket1Slot",      "饰2",  "Trk2",  false },
    { "main",     "MainHandSlot",      "主手", "Main",  true  },
    { "off",      "SecondaryHandSlot", "副手", "Off",   true  },
    { "ranged",   "RangedSlot",        "远程", "Rngd",  true  },
}
GS.SLOTS = SLOTS

local CK = { finger1 = "finger", finger2 = "finger", trinket1 = "trinket", trinket2 = "trinket" }
local PAIR = { finger1 = "finger2", finger2 = "finger1", trinket1 = "trinket2", trinket2 = "trinket1" }
local SLOT_CN_SCORE = {
    head = "头部", neck = "颈部", shoulder = "肩部", back = "背部", chest = "胸部", wrist = "手腕",
    hands = "手", waist = "腰部", legs = "腿部", feet = "脚", finger1 = "手指", finger2 = "手指",
    trinket1 = "饰品", trinket2 = "饰品", main = "武器", off = "副手", ranged = "远程",
}
local NO_ENCH_RANGED = { Paladin = true, Shaman = true, Druid = true, Priest = true, Mage = true, Warlock = true }
local SPEC_ZH_FALLBACK = {
    Arms = "武器", Fury = "狂怒", Protection = "防护", Retribution = "惩戒", Holy = "神圣",
    BeastMastery = "野兽控制", Marksmanship = "射击", Survival = "生存",
    Assassination = "刺杀", Combat = "战斗", Subtlety = "敏锐",
    Shadow = "暗影", Discipline = "戒律", Enhancement = "增强", Elemental = "元素", Restoration = "恢复",
    Arcane = "奥术", Fire = "火焰", Frost = "冰霜",
    Affliction = "痛苦", Demonology = "恶魔", Destruction = "毁灭",
    Feral = "野性", Guardian = "守护", Balance = "平衡",
}
local QC_HEX = {
    [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000",
}
local Q_RGB = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 0.96, 0.96, 0.96 }, [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.20, 0.62, 1.00 }, [4] = { 0.72, 0.34, 1.00 }, [5] = { 1.00, 0.50, 0.00 },
}
local CLASS_RGB = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER  = { 0.67, 0.83, 0.45 },
    ROGUE   = { 1.00, 0.96, 0.41 }, PRIEST  = { 1.00, 1.00, 1.00 }, SHAMAN  = { 0.00, 0.44, 0.87 },
    MAGE    = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.58, 0.51, 0.79 }, DRUID   = { 1.00, 0.49, 0.04 },
}

local PW, ROW_H, HEAD_H, SUB_H, PROG_H, FOOT_H = 316, 20, 26, 24, 38, 22
local GAP_Y = 4

local function sec(v) return v ~= nil and ns.Secret and ns.Secret(v) end
local function clean(v) if v == nil or sec(v) then return nil end return v end
local function num(v) v = clean(v); return type(v) == "number" and v or 0 end
local function ckey(tok)
    tok = clean(tok)
    return (type(tok) == "string" and tok ~= "") and (tok:sub(1, 1):upper() .. tok:sub(2):lower()) or nil
end
local function slotId(inv)
    local BC = ns.BisCorner
    if BC and BC._SlotId then return BC._SlotId(inv) end
    if not GetInventorySlotInfo then return nil end
    local ok, id = pcall(GetInventorySlotInfo, inv)
    return ok and clean(id) or nil
end

local panels = {}   -- ["player"] = frame, ["inspect"] = frame
local toggles = {}  -- ["player"] = btn, ["inspect"] = btn
GS.panels = panels

function GS.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.gearSide == false) end
function GS.SetEnabled(on)
    ns.db = ns.db or {}; ns.db.ui = ns.db.ui or {}
    if on then
        ns.db.ui.gearSide = nil
        if panels.player then panels.player.userClosed = false end
        if panels.inspect then panels.inspect.userClosed = false end
    else
        ns.db.ui.gearSide = false
    end
    GS.RefreshAll()
end

-- 解析物品链接里的 itemId 与 enchantId（item:itemId:enchantId:...）
function GS.ParseLink(link)
    link = clean(link)
    if type(link) ~= "string" then return nil, 0 end
    local id, ench = link:match("item:(%d+):(%d*)")
    return tonumber(id), tonumber(ench) or 0
end

local function itemInfo(linkOrId)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local ok, name, link, q, ilvl, _, _, _, _, loc, icon, _, _, _, _, _, setID = pcall(get, linkOrId)
    if not ok then return nil end
    name, q, ilvl, loc, icon, setID = clean(name), tonumber(clean(q)), tonumber(clean(ilvl)), clean(loc), clean(icon), tonumber(clean(setID))
    if not name then return nil end
    return { name = name, link = clean(link), q = q or 1, ilvl = ilvl or 0, loc = loc or "", icon = icon, setID = setID }
end

local function itemNameFallback(id)
    local bi = id and ns.BisItemInfo and ns.BisItemInfo(id)
    if bi and bi.n and bi.n ~= "" then return bi.n, tonumber((bi.q or ""):match("(%d)")) or 3, bi.i, bi.ilvl or 0 end
    local ii = id and itemInfo(id)
    if ii then return ii.name, ii.q, ii.icon, ii.ilvl end
    return id and ("#" .. id) or "", 1, nil, 0
end

-- 读观察对象 / 自己的专精列表与当前专精
local function detectSpec(unit, cls, overrideKey)
    local SG, B = ns.SpecGear, ns.BisData
    local m = B and B.map and B.map[cls] or {}
    local specs = (SG and SG.Available and SG.Available() and SG.Specs(cls)) or {}
    local list = {}
    for _, s in ipairs(specs) do
        local v = m[s.k]
        if type(v) == "table" then
            -- 牧师治疗：拆出神圣与戒律两套 WCL 专精
            local seen = {}
            for _, ws in ipairs(v) do
                if type(ws) == "string" and not seen[ws] then
                    seen[ws] = true
                    list[#list + 1] = { key = s.k .. ":" .. ws, sgKey = s.k, ws = ws, zh = SPEC_ZH_FALLBACK[ws] or ws }
                end
            end
        else
            list[#list + 1] = { key = s.k, sgKey = s.k, ws = v, zh = (s.n and ns.L and ns.L(s.n, s.en or s.n)) or (v and SPEC_ZH_FALLBACK[v]) or s.k }
        end
    end
    if overrideKey then
        for _, o in ipairs(list) do if o.key == overrideKey or o.ws == overrideKey then return o, list, false end end
    end
    -- 自动识别：自己走 SG.Current / MyMainTree，别人走 ns.InspBis.Spec（或 C_Traits / GetTalentTabInfo）
    if unit == "player" then
        local curKey = SG and SG.Available and SG.Available() and SG.Current(cls)
        local tree = ns.MyMainTree and select(2, pcall(ns.MyMainTree))
        if curKey then
            local v = m[curKey]
            local ws = type(v) == "table" and (v[tree] or v.d) or v
            for _, o in ipairs(list) do
                if (ws and o.ws == ws) or o.sgKey == curKey then return o, list, false end
            end
        end
    else
        local sp
        if ns.InspBis and ns.InspBis.Spec then
            local ok, res = pcall(ns.InspBis.Spec, cls)
            if ok and type(res) == "table" then sp = res end
        end
        if sp then
            for _, o in ipairs(list) do
                if (sp.ws and o.ws == sp.ws) or (sp.spec and o.sgKey == sp.spec) then return o, list, sp.guess and true or false end
            end
        end
    end
    return list[1] or { key = "default", sgKey = nil, ws = nil, zh = cls or "" }, list, true
end

-- 读取某单位全部装备、套装、平均装等、BiS 排名与附魔状态
function GS.Scan(unit, overrideSpec)
    unit = unit or "player"
    if not (UnitExists and UnitExists(unit)) and unit ~= "player" then return nil end
    if ns.PlanLoad then pcall(ns.PlanLoad) end
    local _, tok = UnitClass(unit)
    tok = clean(tok)
    local cls = ckey(tok)
    if not cls then return nil end
    local name = clean(UnitName and UnitName(unit)) or "?"
    local lv = num(UnitLevel and UnitLevel(unit))
    if lv <= 0 then lv = 60 end
    local capLv = math.min(60, lv)
    local specObj, specList, specGuess = detectSpec(unit, cls, overrideSpec)

    -- 60 级：海山总BOSS DPS 前 20 实测数据（BisData S 行）+ 附魔数据（_Bis EnchantData，若已加载）
    local B = ns.BisData
    local is60 = B and capLv >= (B.lv or 60)
    local curTop
    if is60 then
        local full = specObj.ws and (cls .. "/" .. specObj.ws)
        curTop = (full and ns.BisSpecRaw and ns.BisSpecRaw(full))
            or (ns.PlanBisFor and specObj.sgKey and ns.PlanBisFor(cls, specObj.sgKey, capLv))
        if curTop and not curTop.full and full then curTop.full = full end
    end
    -- 60 级且 _Bis 还没加载时，尝试按需加载 _Bis 以启用海山附魔诊断（不强制，没装也降级工作）
    if is60 and not ns.BisEnchSpec and not ns._gearSideBisTried then
        ns._gearSideBisTried = true
        pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Bis")
    end
    local enchSpec = (is60 and curTop and curTop.full and ns.BisEnchSpec) and ns.BisEnchSpec(curTop.full) or nil

    -- < 60 级：升级推荐（PlanBestGearItems(targetLv, cls, spec)）
    local planPicks = (not is60 and ns.PlanBestGearItems and specObj.sgKey) and ns.PlanBestGearItems(capLv, cls, specObj.sgKey) or {}

    -- 第一遍：扫描 17 格身上装备 + 套装 + 装等
    local worn, setMap = {}, {}
    local ilvlSum, ilvlN, mainTwo = 0, 0, false
    for _, s in ipairs(SLOTS) do
        local key, inv = s[1], s[2]
        local sid = slotId(inv)
        local link = sid and GetInventoryItemLink and clean(GetInventoryItemLink(unit, sid))
        local id, enchId = GS.ParseLink(link)
        if not id and sid and GetInventoryItemID then
            local rawId = clean(GetInventoryItemID(unit, sid))
            id = tonumber(rawId)
        end
        local ii = (link and itemInfo(link)) or (id and itemInfo(id))
        local ilvl = ii and ii.ilvl or 0
        if ilvl == 0 and id and ns.ItemLevel and ns.ItemLevel.Info then
            local lv2 = ns.ItemLevel.Info(link or id)
            if lv2 then ilvl = lv2 end
        end
        local q = ii and ii.q or 1
        local iname = ii and ii.name
        local icon = (sid and GetInventoryItemTexture and clean(GetInventoryItemTexture(unit, sid))) or (ii and ii.icon)
        if not iname and id then
            local n2, q2, ic2, il2 = itemNameFallback(id)
            iname, q, ilvl = n2, q2 or q, (ilvl > 0 and ilvl or il2)
            if not icon and ic2 then icon = "Interface\\Icons\\" .. ic2 end
        end
        if key == "main" and ii and (ii.loc == "INVTYPE_2HWEAPON" or ii.loc == "INVTYPE_RANGED" or ii.loc == "INVTYPE_RANGEDRIGHT") then
            mainTwo = true
        end
        if ii and ii.setID and ii.setID > 0 then
            local sm = setMap[ii.setID]
            if not sm then
                local sname = (C_Item and C_Item.GetItemSetInfo and clean(C_Item.GetItemSetInfo(ii.setID)))
                    or (GetItemSetInfo and clean(GetItemSetInfo(ii.setID)))
                sm = { id = ii.setID, name = sname or "", count = 0 }
                setMap[ii.setID] = sm
            end
            sm.count = sm.count + 1
        end
        if key ~= "ranged" then
            ilvlSum = ilvlSum + ilvl
            ilvlN = ilvlN + 1
        end
        worn[key] = { id = id, link = link, enchId = enchId or 0, name = iname, q = q, ilvl = ilvl, icon = icon, slotId = sid }
    end
    -- 双手武器且副手空：官方平均装等口径，主手计两次
    if mainTwo and worn.main and worn.main.ilvl > 0 and (not worn.off or not worn.off.id) then
        ilvlSum = ilvlSum + worn.main.ilvl
    end

    -- 平均装等：自己优先 GI 官方口径，观察别人优先 C_PaperDollInfo.GetInspectItemLevel
    local avgIlvl
    if unit == "player" and ns.ItemLevel and ns.ItemLevel.Average then
        local ok, a = pcall(ns.ItemLevel.Average)
        if ok and type(a) == "number" and a > 0 then avgIlvl = a end
    elseif unit ~= "player" and C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel then
        local ok, a = pcall(C_PaperDollInfo.GetInspectItemLevel, unit)
        a = ok and clean(a)
        if type(a) == "number" and a > 0 then avgIlvl = a end
    end
    if not avgIlvl then avgIlvl = ilvlN > 0 and (math.floor(ilvlSum * 10 / ilvlN + 0.5) / 10) or 0 end

    -- 汇总套装（按件数降序，只保留 ≥2 件的激活套装）
    local sets = {}
    for _, sm in pairs(setMap) do
        if sm.count >= 2 and sm.name ~= "" then sets[#sets + 1] = sm end
    end
    table.sort(sets, function(a, b) return a.count > b.count end)

    -- 耐久汇总（仅自己）
    local duraAvg, duraLo
    if unit == "player" then
        if ns.Dura and ns.Dura.Summary then
            local ok, a, l = pcall(ns.Dura.Summary)
            if ok and a then duraAvg, duraLo = a, l end
        elseif GetInventoryItemDurability then
            local sum, n, lo = 0, 0, nil
            for _, s in ipairs(SLOTS) do
                local sid = worn[s[1]] and worn[s[1]].slotId
                if sid then
                    local ok, c, m = pcall(GetInventoryItemDurability, sid)
                    c, m = ok and tonumber(clean(c)), ok and tonumber(clean(m))
                    if c and m and m > 0 then
                        local r = c / m
                        sum, n = sum + r, n + 1
                        if not lo or r < lo then lo = r end
                    end
                end
            end
            if n > 0 then
                duraAvg = math.floor(sum * 100 / n + 0.5)
                duraLo = math.floor((lo or 0) * 100)
            end
        end
    end

    -- 第二遍：逐格计算 BiS / 排名 / 评分 / 附魔状态与总达标度
    local SG = ns.SpecGear
    local rows = {}
    local scorePts, slotDenom = 0, 0
    local bisDone, top5Done, enchOk, enchNeed, enchMiss = 0, 0, 0, 0, 0

    for _, s in ipairs(SLOTS) do
        local key, inv, cnLbl, enLbl, canEnch = s[1], s[2], s[3], s[4], s[5]
        local w = worn[key]
        local offSkipped = (key == "off" and mainTwo and not w.id)
        local row = {
            key = key, inv = inv, label = L(cnLbl, enLbl),
            worn = w, offSkipped = offSkipped,
            state = "empty",   -- "bis" | "top5" | "upgrade" | "empty" | "skip"
            rank = nil, pct = nil, topList = nil, rec = nil,
            score = nil, recScore = nil, gainPct = nil,
            enchState = "none",   -- "top" | "ok" | "miss" | "none"
            enchTop = nil,
        }

        -- 附魔诊断
        local needEnch = canEnch and w.id and not offSkipped
        if key == "ranged" and NO_ENCH_RANGED[cls] then needEnch = false end
        if key == "off" and is60 and enchSpec and not enchSpec.off then needEnch = false end
        if needEnch then
            local es = enchSpec and enchSpec[key]
            local topList = es and es.top
            row.enchTop = topList
            -- 60 级：只有该专精该部位确实有热门附魔（或基础常附部位）才计入附魔缺口
            local trackEnch = (not is60) or (topList and #topList > 0)
            if trackEnch then
                enchNeed = enchNeed + 1
                if w.enchId and w.enchId > 0 then
                    local isTop = false
                    if topList and ns.BisEnchInfo then
                        for _, te in ipairs(topList) do
                            local ei = ns.BisEnchInfo(te.spell)
                            if ei and ei.ench == w.enchId then isTop = true; break end
                        end
                    end
                    row.enchState = (is60 and topList and #topList > 0) and (isTop and "top" or "ok") or "top"
                    enchOk = enchOk + 1
                else
                    row.enchState = "miss"
                    enchMiss = enchMiss + 1
                end
            end
        end

        -- 装备评估
        if offSkipped then
            row.state = "skip"
        elseif is60 and curTop then
            local ck = CK[key] or key
            local lst = curTop[ck] or {}
            row.topList = lst
            local wantRank = (PAIR[key] and 2 or 1)
            if #lst > 0 then
                slotDenom = slotDenom + 1
                if w.id then
                    for idx, e in ipairs(lst) do
                        if e.id == w.id then
                            row.rank = e.rank or idx
                            row.pct = e.pct
                            break
                        end
                    end
                    if row.rank then
                        top5Done = top5Done + 1
                        if row.rank <= wantRank then
                            row.state = "bis"
                            bisDone = bisDone + 1
                            scorePts = scorePts + 1.0
                        elseif row.rank <= 3 then
                            row.state = "top5"
                            scorePts = scorePts + 0.75
                        else
                            row.state = "top5"
                            scorePts = scorePts + 0.50
                        end
                    else
                        row.state = "upgrade"
                    end
                else
                    row.state = "empty"
                end
            else
                row.state = w.id and "top5" or "empty"
            end
        else
            -- < 60 级：GI 专精权重评分 + 同级推荐对比
            local rec = planPicks[key]
            row.rec = rec
            local wSc = (w.id and SG and SG.Available and SG.Available() and specObj.sgKey)
                and SG.Score(w.id, SLOT_CN_SCORE[key], cls, specObj.sgKey, capLv) or nil
            local rSc = (rec and rec.id and SG and SG.Available and SG.Available() and specObj.sgKey)
                and SG.Score(rec.id, SLOT_CN_SCORE[key], cls, specObj.sgKey, capLv) or nil
            row.score, row.recScore = wSc, rSc
            if rec and rec.id then
                slotDenom = slotDenom + 1
                if not w.id then
                    row.state = "empty"
                elseif w.id == rec.id or (wSc and rSc and wSc >= rSc * 0.98) then
                    row.state = "bis"
                    bisDone = bisDone + 1
                    top5Done = top5Done + 1
                    scorePts = scorePts + 1.0
                else
                    row.state = "upgrade"
                    if wSc and rSc and rSc > 0 then
                        local ratio = math.max(0, math.min(0.95, wSc / rSc))
                        scorePts = scorePts + ratio
                        if wSc > 0 then row.gainPct = math.floor((rSc - wSc) * 100 / wSc + 0.5) end
                    elseif w.ilvl > 0 and (rec.ilvl or 0) > 0 then
                        scorePts = scorePts + math.max(0, math.min(0.95, w.ilvl / rec.ilvl))
                    end
                end
            else
                row.state = w.id and "top5" or "empty"
            end
        end

        rows[#rows + 1] = row
    end

    local readyPct = slotDenom > 0 and math.floor(scorePts * 100 / slotDenom + 0.5) or 0
    return {
        unit = unit, name = name, cls = cls, tok = tok, lv = lv, is60 = is60 and curTop ~= nil,
        spec = specObj, specList = specList, specGuess = specGuess,
        sampleN = curTop and curTop.n or 0,
        avgIlvl = avgIlvl, sets = sets,
        duraAvg = duraAvg, duraLo = duraLo,
        readyPct = readyPct, bisDone = bisDone, top5Done = top5Done, slotDenom = slotDenom,
        enchOk = enchOk, enchNeed = enchNeed, enchMiss = enchMiss,
        rows = rows,
    }
end

-- 生成一行精炼配装简报（点「发简报」放进聊天输入框，方便发给团长 / 群友）
function GS.SummaryText(data)
    if not data then return "" end
    local setTxt = ""
    if data.sets and data.sets[1] then
        setTxt = " · " .. data.sets[1].name .. "(" .. data.sets[1].count .. "件)"
    end
    if data.is60 then
        return string.format("[GI洞察] %s %d级%s · 装等 %.1f · 海山BiS %d%%（毕业%d/进前5:%d/%d）· 附魔 %d/%d%s",
            data.name, data.lv, data.spec.zh or "", data.avgIlvl or 0, data.readyPct or 0,
            data.bisDone or 0, data.top5Done or 0, data.slotDenom or 0,
            data.enchOk or 0, data.enchNeed or 0, setTxt)
    end
    return string.format("[GI洞察] %s %d级%s · 装等 %.1f · 同级推荐 %d%%（达标 %d/%d）· 附魔 %d/%d%s",
        data.name, data.lv, data.spec.zh or "", data.avgIlvl or 0, data.readyPct or 0,
        data.bisDone or 0, data.slotDenom or 0, data.enchOk or 0, data.enchNeed or 0, setTxt)
end

-- ==================== UI 构建（暗黑曜石 + 暗金 1px 描边） ====================

local function border1px(f, r, g, b, a)
    local t1 = f:CreateTexture(nil, "BORDER"); t1:SetColorTexture(r, g, b, a); t1:SetHeight(1); t1:SetPoint("TOPLEFT"); t1:SetPoint("TOPRIGHT")
    local t2 = f:CreateTexture(nil, "BORDER"); t2:SetColorTexture(r, g, b, a); t2:SetHeight(1); t2:SetPoint("BOTTOMLEFT"); t2:SetPoint("BOTTOMRIGHT")
    local t3 = f:CreateTexture(nil, "BORDER"); t3:SetColorTexture(r, g, b, a); t3:SetWidth(1); t3:SetPoint("TOPLEFT"); t3:SetPoint("BOTTOMLEFT")
    local t4 = f:CreateTexture(nil, "BORDER"); t4:SetColorTexture(r, g, b, a); t4:SetWidth(1); t4:SetPoint("TOPRIGHT"); t4:SetPoint("BOTTOMRIGHT")
    return { t1, t2, t3, t4 }
end

local function makePill(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(0.10, 0.13, 0.19, 0.95)
    b.bd = border1px(b, 0.56, 0.45, 0.19, 0.85)
    b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 10, ""); b.tx:SetPoint("CENTER", 0, 0)
    b.tx:SetTextColor(0.95, 0.86, 0.58); b.tx:SetText(text)
    b:SetScript("OnEnter", function(self) self.bg:SetColorTexture(0.18, 0.22, 0.30, 0.98) end)
    b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.10, 0.13, 0.19, 0.95) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- 专精切换下拉弹层（单实例复用）
local specMenu
local function showSpecMenu(anchor, panel, list, curKey)
    if not list or #list == 0 then return end
    if not specMenu then
        specMenu = CreateFrame("Frame", "GIFGearSideSpecMenu", UIParent)
        specMenu:SetFrameStrata("TOOLTIP")
        specMenu:EnableMouse(true)
        specMenu.bg = specMenu:CreateTexture(nil, "BACKGROUND"); specMenu.bg:SetAllPoints(); specMenu.bg:SetColorTexture(0.05, 0.06, 0.09, 0.98)
        border1px(specMenu, 0.65, 0.52, 0.20, 0.95)
        specMenu.btns = {}
    end
    if specMenu:IsShown() and specMenu.owner == anchor then specMenu:Hide(); return end
    specMenu.owner = anchor
    for _, b in ipairs(specMenu.btns) do b:Hide() end
    local y = -4
    for i, sp in ipairs(list) do
        local b = specMenu.btns[i]
        if not b then
            b = CreateFrame("Button", nil, specMenu)
            b:SetSize(112, 20)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(0.85, 0.68, 0.22, 0.22)
            b.tx = b:CreateFontString(nil, "OVERLAY"); b.tx:SetFont(FONT, 11, ""); b.tx:SetPoint("LEFT", 8, 0)
            specMenu.btns[i] = b
        end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4, y)
        b.tx:SetText((sp.key == curKey and "|cff33ff99* |r" or "  ") .. (sp.zh or sp.key))
        b.tx:SetTextColor(sp.key == curKey and 1 or 0.88, sp.key == curKey and 0.86 or 0.90, sp.key == curKey and 0.40 or 0.96)
        b:SetScript("OnClick", function()
            specMenu:Hide()
            rawset(panel, "specOverride", sp.key)
            GS.UpdatePanel(panel.kind)
        end)
        b:Show()
        y = y - 20
    end
    specMenu:SetSize(120, #list * 20 + 8)
    specMenu:ClearAllPoints()
    specMenu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    specMenu:Show()
end

-- 行悬停：安全原生装备提示 + GI 装备洞察（海山前 20 Top 5 / 附魔推荐 / 练级对比）
local function rowOnEnter(self)
    local p, r = self.panel, self.data
    if not (p and p.scan and r) then return end
    local d = p.scan
    self.hl:Show()
    local tt = GameTooltip
    if not tt then return end
    local anchorSide = (p:GetRight() or 0) + 280 > (UIParent and UIParent:GetWidth() or 1280) and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
    tt:SetOwner(self, anchorSide)
    tt:ClearLines()
    if r.worn and r.worn.id and r.worn.slotId and tt.SetInventoryItem then
        local ok = pcall(tt.SetInventoryItem, tt, d.unit, r.worn.slotId)
        if not ok then tt:AddLine(r.worn.name or ("#" .. r.worn.id), 1, 1, 1) end
    else
        tt:AddLine(r.label .. L(" · 空槽", " · Empty"), 0.72, 0.75, 0.82)
    end
    tt:AddLine(" ")
    if d.is60 then
        tt:AddLine("|cff33ff99GearInsight|r " .. L("海山总BOSS前20 · ", "Hyjal Top 20 · ") .. (d.spec.zh or "") .. " · " .. r.label, 1, 0.84, 0.30)
        if r.rank then
            tt:AddLine(string.format(L("当前装备：海山前20 第 %d 名（%s%% 玩家使用）", "Equipped: Hyjal Top 20 #%d (%s%% usage)"),
                r.rank, tostring(r.pct or 0)), 0.30, 0.92, 0.45)
        elseif r.worn and r.worn.id then
            tt:AddLine(L("当前装备：未进入海山前 20 的前 5 榜单", "Equipped: Not in Hyjal Top 20 Top 5"), 0.45, 0.72, 1.00)
        end
        if r.topList and #r.topList > 0 then
            for idx = 1, math.min(5, #r.topList) do
                local e = r.topList[idx]
                local nm, q = itemNameFallback(e.id)
                local bi = ns.BisItemInfo and ns.BisItemInfo(e.id)
                local srcTxt = (bi and bi.s and bi.s ~= "") and (" · " .. (ns.BisSrcText and ns.BisSrcText(bi.how, bi.s, bi.sEn) or bi.s)) or ""
                local mark = (r.worn and r.worn.id == e.id) and " |cff4de673<已穿|r" or ""
                local hex = QC_HEX[q] or "ffffff"
                tt:AddDoubleLine(
                    string.format("|cffd8c79a#%d|r |cff%s%s|r%s", idx, hex, nm, mark),
                    string.format("|cffffd100%s%%|r |cff9aa3b2(%d/%d)|r", tostring(e.pct or 0), e.n or 0, d.sampleN or 20)
                )
                if srcTxt ~= "" and idx <= 2 then
                    tt:AddLine("   " .. srcTxt:sub(4), 0.62, 0.66, 0.74, true)
                end
            end
        end
    else
        tt:AddLine("|cff33ff99GearInsight|r " .. L("升级装备洞察 · ", "Leveling Insight · ") .. (d.spec.zh or ""), 1, 0.84, 0.30)
        if r.rec and r.rec.id then
            local nm, q = itemNameFallback(r.rec.id)
            local hex = QC_HEX[q] or "ffffff"
            local gain = (r.gainPct and r.gainPct > 0) and (" |cff4de673(+" .. r.gainPct .. "%)|r") or ""
            tt:AddLine(L("同级推荐：", "Recommended: ") .. "|cff" .. hex .. nm .. "|r" .. gain, 0.90, 0.92, 0.96)
            if ns.GearSourceText then
                local st = ns.GearSourceText(r.rec)
                if st and st ~= "" then tt:AddLine(L("获取：", "Source: ") .. st, 0.68, 0.74, 0.82, true) end
            end
        end
        if r.score then
            tt:AddLine(string.format(L("当前权重分：%.1f%s", "Current score: %.1f%s"),
                r.score, r.recScore and string.format(L("（推荐件 %.1f）", " (rec %.1f)"), r.recScore) or ""), 0.72, 0.80, 0.90)
        end
    end
    -- 附魔诊断
    if r.enchState == "miss" then
        tt:AddLine(L("附魔状态：未附魔", "Enchant: Missing"), 1.00, 0.32, 0.25)
    elseif r.enchState == "top" then
        tt:AddLine(L("附魔状态：已附魔（主流推荐）", "Enchant: Applied (Popular)"), 0.30, 0.92, 0.45)
    elseif r.enchState == "ok" then
        tt:AddLine(L("附魔状态：已附魔（非海山前3）", "Enchant: Applied (Off-meta)"), 1.00, 0.82, 0.25)
    end
    if r.enchTop and r.enchTop[1] and ns.BisEnchInfo then
        local te = r.enchTop[1]
        local ei = ns.BisEnchInfo(te.spell)
        if ei then
            local enm = (ei.zh and ei.zh ~= "") and ei.zh or ("#" .. te.spell)
            local eff = (ei.eff and ei.eff ~= "") and (" · " .. ei.eff) or ""
            tt:AddLine(string.format(L("推荐附魔：%s%s（%s%%）", "Top enchant: %s%s (%s%%)"), enm, eff, tostring(te.pct or 0)), 0.78, 0.88, 1.00, true)
        end
    end
    if d.unit == "player" then
        tt:AddLine(L("点击跳 GI 推荐装备 · Shift发聊天 · Ctrl试穿", "Click: GI BiS · Shift: Link · Ctrl: DressUp"), 0.52, 0.56, 0.65)
    else
        tt:AddLine(L("Shift发聊天 · Ctrl试穿", "Shift: Link · Ctrl: DressUp"), 0.52, 0.56, 0.65)
    end
    tt:Show()
end

local function rowOnClick(self)
    local p, r = self.panel, self.data
    if not (p and p.scan and r) then return end
    local link = r.worn and r.worn.link
    if IsShiftKeyDown and IsShiftKeyDown() and link then
        if ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        return
    end
    if IsControlKeyDown and IsControlKeyDown() and link then
        if DressUpItemLink then DressUpItemLink(link) end
        return
    end
    if p.scan.unit == "player" then
        if ns.BisOpenSlot and p.scan.is60 then
            pcall(ns.BisOpenSlot, r.key)
        elseif ns.ShowPage then
            pcall(ns.ShowPage, "gear")
        elseif ns.Toggle then
            pcall(ns.Toggle)
        end
    end
end

local function buildPanel(kind, host)
    if InCombatLockdown and InCombatLockdown() then return nil end
    local p = CreateFrame("Frame", "GIFGearSide_" .. kind, host)
    local totalH = HEAD_H + SUB_H + PROG_H + (#SLOTS * ROW_H) + FOOT_H + GAP_Y * 2 + 6
    p:SetSize(PW, totalH)
    p:SetFrameStrata("HIGH")
    p:EnableMouse(true)
    p.kind = kind
    p.host = host
    p.onlyGap = false
    p.userClosed = false

    -- 暗黑曜石底板 + 暗金 1px 外框
    p.bg = p:CreateTexture(nil, "BACKGROUND"); p.bg:SetAllPoints(); p.bg:SetColorTexture(0.043, 0.051, 0.071, 0.96)
    border1px(p, 0.65, 0.53, 0.20, 0.92)

    -- 顶栏（26px）
    p.headBg = p:CreateTexture(nil, "ARTWORK"); p.headBg:SetPoint("TOPLEFT", 1, -1); p.headBg:SetPoint("TOPRIGHT", -1, -1); p.headBg:SetHeight(HEAD_H)
    p.headBg:SetColorTexture(0.067, 0.086, 0.133, 0.98)
    local div1 = p:CreateTexture(nil, "ARTWORK"); div1:SetPoint("TOPLEFT", 1, -(HEAD_H + 1)); div1:SetPoint("TOPRIGHT", -1, -(HEAD_H + 1)); div1:SetHeight(1)
    div1:SetColorTexture(0.65, 0.53, 0.20, 0.55)

    p.title = p:CreateFontString(nil, "OVERLAY"); p.title:SetFont(FONT, 12, "OUTLINE")
    p.title:SetPoint("LEFT", p.headBg, "LEFT", 8, 0); p.title:SetJustifyH("LEFT"); p.title:SetWidth(158)
    if p.title.SetWordWrap then p.title:SetWordWrap(false) end

    p.closeBtn = makePill(p, "X", 18, 18, function()
        p.userClosed = true
        p:Hide()
    end)
    p.closeBtn:SetPoint("RIGHT", p.headBg, "RIGHT", -5, 0)

    p.shareBtn = makePill(p, L("简报", "Copy"), 38, 18, function()
        local txt = GS.SummaryText(p.scan)
        if txt ~= "" then
            if ChatFrame_OpenChat then ChatFrame_OpenChat(txt) elseif ChatEdit_InsertLink then ChatEdit_InsertLink(txt) end
        end
    end)
    p.shareBtn:SetPoint("RIGHT", p.closeBtn, "LEFT", -4, 0)

    p.bisBtn = makePill(p, L("推荐装备", "BiS"), 58, 18, function()
        if ns.ShowPage then pcall(ns.ShowPage, "gear") elseif ns.Toggle then pcall(ns.Toggle) end
    end)
    p.bisBtn:SetPoint("RIGHT", p.shareBtn, "LEFT", -4, 0)

    -- 次栏：专精下拉 + 套装高亮（24px）
    local subY = -(HEAD_H + 4)
    p.specBtn = makePill(p, L("专精", "Spec") .. " v", 96, 19, function(self)
        if p.scan then showSpecMenu(self, p, p.scan.specList, p.scan.spec and p.scan.spec.key) end
    end)
    p.specBtn:SetPoint("TOPLEFT", 8, subY)

    p.setText = p:CreateFontString(nil, "OVERLAY"); p.setText:SetFont(FONT, 10, "")
    p.setText:SetPoint("LEFT", p.specBtn, "RIGHT", 8, 0); p.setText:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    p.setText:SetJustifyH("RIGHT")
    if p.setText.SetWordWrap then p.setText:SetWordWrap(false) end

    -- 进度条 + KPI 区（38px）
    local progY = subY - SUB_H
    p.barBg = p:CreateTexture(nil, "ARTWORK")
    p.barBg:SetPoint("TOPLEFT", 8, progY - 2); p.barBg:SetSize(172, 10)
    p.barBg:SetColorTexture(0.10, 0.12, 0.17, 0.95)
    p.barFill = p:CreateTexture(nil, "OVERLAY")
    p.barFill:SetPoint("TOPLEFT", p.barBg, "TOPLEFT", 1, -1); p.barFill:SetSize(1, 8)
    p.barFill:SetColorTexture(0.24, 0.72, 0.98, 0.95)

    p.pctText = p:CreateFontString(nil, "OVERLAY"); p.pctText:SetFont(FONT, 11, "OUTLINE")
    p.pctText:SetPoint("LEFT", p.barBg, "RIGHT", 6, 0); p.pctText:SetTextColor(1, 0.88, 0.45)

    p.ilvlText = p:CreateFontString(nil, "OVERLAY"); p.ilvlText:SetFont(FONT, 11, "OUTLINE")
    p.ilvlText:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, progY - 1); p.ilvlText:SetTextColor(0.92, 0.95, 1)

    p.kpiText = p:CreateFontString(nil, "OVERLAY"); p.kpiText:SetFont(FONT, 10, "")
    p.kpiText:SetPoint("TOPLEFT", 8, progY - 18); p.kpiText:SetWidth(246); p.kpiText:SetJustifyH("LEFT")
    if p.kpiText.SetWordWrap then p.kpiText:SetWordWrap(false) end

    p.gapBtn = makePill(p, L("缺口", "Gaps"), 42, 16, function()
        p.onlyGap = not p.onlyGap
        GS.Render(p, p.scan)
    end)
    p.gapBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, progY - 16)

    local div2 = p:CreateTexture(nil, "ARTWORK"); div2:SetPoint("TOPLEFT", 6, progY - PROG_H + 2); div2:SetPoint("TOPRIGHT", -6, progY - PROG_H + 2); div2:SetHeight(1)
    div2:SetColorTexture(0.65, 0.53, 0.20, 0.32)

    -- 17 行装备洞察
    p.rows = {}
    local listTop = progY - PROG_H
    for i = 1, #SLOTS do
        local row = CreateFrame("Button", nil, p)
        row:SetSize(PW - 8, ROW_H)
        row:SetPoint("TOPLEFT", 4, listTop - (i - 1) * ROW_H)
        row.panel = p

        row.bg = row:CreateTexture(nil, "BACKGROUND"); row.bg:SetAllPoints()
        row.bg:SetColorTexture(0.06, 0.075, 0.11, (i % 2 == 1) and 0.65 or 0.35)

        row.hl = row:CreateTexture(nil, "ARTWORK"); row.hl:SetAllPoints()
        row.hl:SetColorTexture(0.85, 0.68, 0.22, 0.16); row.hl:Hide()

        -- 左侧 2px 状态竖条
        row.bar = row:CreateTexture(nil, "OVERLAY"); row.bar:SetWidth(2)
        row.bar:SetPoint("TOPLEFT", 1, -2); row.bar:SetPoint("BOTTOMLEFT", 1, 2)
        row.bar:SetColorTexture(0.3, 0.35, 0.45, 0.8)

        -- 部位短名
        row.slotTx = row:CreateFontString(nil, "OVERLAY"); row.slotTx:SetFont(FONT, 10, "")
        row.slotTx:SetPoint("LEFT", 6, 0); row.slotTx:SetWidth(28); row.slotTx:SetJustifyH("LEFT")
        row.slotTx:SetTextColor(0.66, 0.72, 0.82)

        -- 16x16 图标 + 品质细框
        row.icBg = row:CreateTexture(nil, "ARTWORK"); row.icBg:SetSize(16, 16); row.icBg:SetPoint("LEFT", 36, 0)
        row.icBg:SetColorTexture(0.18, 0.20, 0.26, 0.9)
        row.ic = row:CreateTexture(nil, "OVERLAY"); row.ic:SetSize(14, 14); row.ic:SetPoint("CENTER", row.icBg)
        if row.ic.SetTexCoord then row.ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

        -- 装等
        row.ilvlTx = row:CreateFontString(nil, "OVERLAY"); row.ilvlTx:SetFont(FONT, 10, "")
        row.ilvlTx:SetPoint("LEFT", 55, 0); row.ilvlTx:SetWidth(22); row.ilvlTx:SetJustifyH("CENTER")

        -- 物品名
        row.nameTx = row:CreateFontString(nil, "OVERLAY"); row.nameTx:SetFont(FONT, 11, "")
        row.nameTx:SetPoint("LEFT", 80, 0); row.nameTx:SetWidth(146); row.nameTx:SetJustifyH("LEFT")
        if row.nameTx.SetWordWrap then row.nameTx:SetWordWrap(false) end

        -- 附魔指示
        row.enchTx = row:CreateFontString(nil, "OVERLAY"); row.enchTx:SetFont(FONT, 11, "OUTLINE")
        row.enchTx:SetPoint("LEFT", 229, 0); row.enchTx:SetWidth(14); row.enchTx:SetJustifyH("CENTER")

        -- 右侧榜单排名 / 概率 / 评分
        row.badgeTx = row:CreateFontString(nil, "OVERLAY"); row.badgeTx:SetFont(FONT, 10, "OUTLINE")
        row.badgeTx:SetPoint("RIGHT", -6, 0); row.badgeTx:SetWidth(58); row.badgeTx:SetJustifyH("RIGHT")

        row:SetScript("OnEnter", rowOnEnter)
        row:SetScript("OnLeave", function(self) self.hl:Hide(); if GameTooltip then GameTooltip:Hide() end end)
        row:SetScript("OnClick", rowOnClick)
        p.rows[i] = row
    end

    -- 底栏（22px）
    local footY = listTop - #SLOTS * ROW_H - 2
    local div3 = p:CreateTexture(nil, "ARTWORK"); div3:SetPoint("TOPLEFT", 6, footY); div3:SetPoint("TOPRIGHT", -6, footY); div3:SetHeight(1)
    div3:SetColorTexture(0.65, 0.53, 0.20, 0.30)
    p.footL = p:CreateFontString(nil, "OVERLAY"); p.footL:SetFont(FONT, 9, "")
    p.footL:SetPoint("BOTTOMLEFT", 8, 5); p.footL:SetTextColor(0.56, 0.62, 0.72)
    p.footR = p:CreateFontString(nil, "OVERLAY"); p.footR:SetFont(FONT, 9, "")
    p.footR:SetPoint("BOTTOMRIGHT", -8, 5); p.footR:SetTextColor(0.75, 0.65, 0.38)
    p.footR:SetText(L("悬停看海山前5 · 点击跳详情", "Hover: Top 5 · Click: Details"))

    panels[kind] = p
    return p
end

-- 智能停靠：若右侧已有 TinyInspect / MerInspect 扩展面板，自动右移避让不重叠
local function anchorPanel(p, host)
    local xOff = 4
    if host and host.GetRight then
        local hr = host:GetRight() or 0
        for _, gname in ipairs({ "InspectFrame", "PaperDollFrame" }) do
            local gf = _G[gname]
            if gf and gf.GetChildren then
                for _, ch in ipairs({ gf:GetChildren() }) do
                    if ch ~= p and ch.IsShown and ch:IsShown() and ch.GetLeft and ch.GetRight then
                        local cl, cr = ch:GetLeft(), ch:GetRight()
                        if cl and cr and cl >= hr - 8 and cr > hr + 40 and (cr - cl) >= 120 and (cr - cl) <= 360 then
                            local need = (cr - hr) + 6
                            if need > xOff then xOff = need end
                        end
                    end
                end
            end
        end
    end
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", host, "TOPRIGHT", xOff, 0)
end

function GS.Render(p, d)
    if not (p and d) then return end
    p.scan = d
    local cr = CLASS_RGB[d.tok or ""] or { 1, 0.92, 0.65 }
    local chex = string.format("%02x%02x%02x", math.floor(cr[1] * 255), math.floor(cr[2] * 255), math.floor(cr[3] * 255))
    p.title:SetText("|cff33ff99GI|r |cff" .. chex .. d.name .. "|r |cff9aa3b2Lv" .. d.lv .. "|r")
    p.specBtn.tx:SetText((d.spec and d.spec.zh or L("专精", "Spec")) .. (d.specGuess and "?" or "") .. " v")

    if d.sets and d.sets[1] then
        local st = d.sets[1]
        p.setText:SetText("|cff4de673" .. st.name .. " (" .. st.count .. L("件)|r", "pc)|r"))
    else
        p.setText:SetText(L("|cff667080无激活套装|r", "|cff667080No active set|r"))
    end

    -- 进度条 + 平均装等
    local pct = math.max(0, math.min(100, d.readyPct or 0))
    p.barFill:SetWidth(math.max(1, math.floor(170 * pct / 100)))
    if pct >= 80 then p.barFill:SetColorTexture(0.95, 0.76, 0.25, 0.95)
    elseif pct >= 50 then p.barFill:SetColorTexture(0.30, 0.88, 0.48, 0.95)
    else p.barFill:SetColorTexture(0.26, 0.64, 0.98, 0.95) end
    p.pctText:SetText((d.is60 and L("BiS ", "BiS ") or L("推荐 ", "Rec ")) .. pct .. "%")
    p.ilvlText:SetText(string.format(L("装等 %.1f", "iLvl %.1f"), d.avgIlvl or 0))

    -- 副行 KPI
    local parts = {}
    if d.is60 then
        parts[#parts + 1] = string.format(L("|cff4de673#1 %d|r · |cfff2bf40前5 %d/%d|r", "|cff4de673#1 %d|r · |cfff2bf40T5 %d/%d|r"), d.bisDone, d.top5Done, d.slotDenom)
    else
        parts[#parts + 1] = string.format(L("|cff4de673达标 %d/%d|r", "|cff4de673Rec %d/%d|r"), d.bisDone, d.slotDenom)
    end
    if d.enchNeed > 0 then
        local ec = d.enchMiss > 0 and "|cffff5544" or "|cff4de673"
        parts[#parts + 1] = string.format(L("附魔 %s%d/%d|r", "Ench %s%d/%d|r"), ec, d.enchOk, d.enchNeed)
    end
    if d.duraAvg then
        local dc = d.duraLo and d.duraLo < 20 and "|cffff4444" or (d.duraLo and d.duraLo < 50 and "|cffffd100" or "|cff9aa3b2")
        parts[#parts + 1] = string.format(L("耐久 %s%d%%|r", "Dur %s%d%%|r"), dc, d.duraAvg)
    end
    p.kpiText:SetText(table.concat(parts, "  "))
    p.gapBtn.tx:SetTextColor(p.onlyGap and 1 or 0.82, p.onlyGap and 0.45 or 0.78, p.onlyGap and 0.30 or 0.60)

    -- 17 行渲染
    for i, r in ipairs(d.rows) do
        local row = p.rows[i]
        row.data = r
        row.slotTx:SetText(r.label)
        local isGap = (r.state == "upgrade" or r.state == "empty" or r.enchState == "miss")
        local dim = p.onlyGap and not isGap
        row:SetAlpha(dim and 0.28 or 1)

        -- 左状态条色
        if r.state == "bis" then row.bar:SetColorTexture(0.30, 0.90, 0.45, 0.95)
        elseif r.state == "top5" then row.bar:SetColorTexture(0.95, 0.75, 0.25, 0.95)
        elseif r.state == "upgrade" then row.bar:SetColorTexture(0.30, 0.65, 1.00, 0.95)
        elseif r.state == "skip" then row.bar:SetColorTexture(0.25, 0.28, 0.35, 0.35)
        else row.bar:SetColorTexture(0.42, 0.45, 0.52, 0.70) end

        -- 图标 / 装等 / 物品名
        local w = r.worn
        if w and w.id then
            local qc = Q_RGB[w.q] or Q_RGB[1]
            row.icBg:SetColorTexture(qc[1], qc[2], qc[3], 0.85)
            row.ic:SetTexture(w.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.ic:Show()
            row.ilvlTx:SetText(w.ilvl > 0 and tostring(w.ilvl) or "")
            row.ilvlTx:SetTextColor(qc[1], qc[2], qc[3])
            row.nameTx:SetText(w.name or ("#" .. w.id))
            row.nameTx:SetTextColor(qc[1], qc[2], qc[3])
        else
            row.icBg:SetColorTexture(0.14, 0.16, 0.22, 0.65)
            row.ic:Hide()
            row.ilvlTx:SetText("")
            row.nameTx:SetText(r.offSkipped and L("双手占用", "2H occupied") or L("空", "Empty"))
            row.nameTx:SetTextColor(0.45, 0.48, 0.56)
        end

        -- 附魔标记
        if r.enchState == "miss" then
            row.enchTx:SetText("!")
            row.enchTx:SetTextColor(1.00, 0.35, 0.22)
        elseif r.enchState == "top" then
            row.enchTx:SetText("*")
            row.enchTx:SetTextColor(0.30, 0.92, 0.45)
        elseif r.enchState == "ok" then
            row.enchTx:SetText("*")
            row.enchTx:SetTextColor(0.95, 0.78, 0.25)
        else
            row.enchTx:SetText("")
        end

        -- 右侧排名 / 概率 / 评分
        if r.state == "skip" then
            row.badgeTx:SetText("--"); row.badgeTx:SetTextColor(0.45, 0.48, 0.56)
        elseif d.is60 then
            if r.rank then
                local pt = r.pct and (tostring(r.pct) .. "%") or ""
                if r.state == "bis" then
                    row.badgeTx:SetText("|cff4de673#" .. r.rank .. " " .. pt .. "|r")
                else
                    row.badgeTx:SetText("|cfff2bf40#" .. r.rank .. " " .. pt .. "|r")
                end
            elseif w and w.id then
                row.badgeTx:SetText("|cff5ab0ff" .. L("可提升", "Upgrade") .. "|r")
            else
                row.badgeTx:SetText("|cff667080--|r")
            end
        else
            if r.state == "bis" then
                row.badgeTx:SetText("|cff4de673" .. L("推荐", "BiS") .. "|r")
            elseif r.score then
                local g = (r.gainPct and r.gainPct >= 5) and (" |cff5ab0ff+" .. r.gainPct .. "%|r") or ""
                row.badgeTx:SetText(string.format("|cffc8d2e2%.1f|r%s", r.score, g))
            elseif w and w.id then
                row.badgeTx:SetText("|cff8892a4--|r")
            else
                row.badgeTx:SetText("|cff667080--|r")
            end
        end
    end

    if d.is60 then
        p.footL:SetText(string.format(L("海山总BOSS前20实测 · 样本 %d 人", "Hyjal Top 20 Boss DPS · n=%d"), d.sampleN or 20))
    else
        p.footL:SetText(L("GI 专精权重实时评估", "GI Spec-Weighted Scoring"))
    end
end

-- 宿主面板上的 [GI洞察] 快捷展开/收起按钮
local function ensureToggle(kind, host)
    if toggles[kind] or not host then return toggles[kind] end
    if InCombatLockdown and InCombatLockdown() then return nil end
    local b = makePill(host, L("GI洞察", "GI Side"), 48, 18, function()
        local p = panels[kind]
        if p and p:IsShown() then
            p.userClosed = true
            p:Hide()
        else
            if not GS.Enabled() then GS.SetEnabled(true) end
            if p then p.userClosed = false end
            GS.UpdatePanel(kind, true)
        end
    end)
    b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -28, -4)
    b:SetFrameLevel((host.GetFrameLevel and host:GetFrameLevel() or 1) + 12)
    toggles[kind] = b
    return b
end

function GS.UpdatePanel(kind, forceShow)
    local host = (kind == "player") and (_G.CharacterFrame or _G.PaperDollFrame) or _G.InspectFrame
    if not (host and host.IsShown and host:IsShown()) then return end
    if kind == "player" and _G.PaperDollFrame and _G.PaperDollFrame.IsShown and not _G.PaperDollFrame:IsShown() then
        if panels.player then panels.player:Hide() end
        return
    end
    ensureToggle(kind, host)
    if not GS.Enabled() and not forceShow then
        if panels[kind] then panels[kind]:Hide() end
        return
    end
    local p = panels[kind] or buildPanel(kind, host)
    if not p then return end
    if p.userClosed == true and not forceShow then p:Hide(); return end
    local unit = (kind == "player") and "player" or (host.unit and clean(host.unit) or "target")
    if kind == "inspect" and rawget(p, "lastUnit") ~= unit then
        rawset(p, "specOverride", nil)
        rawset(p, "lastUnit", unit)
    end
    local data = GS.Scan(unit, rawget(p, "specOverride"))
    if not data then p:Hide(); return end
    anchorPanel(p, host)
    GS.Render(p, data)
    p:Show()
end

function GS.RefreshAll()
    GS.UpdatePanel("player")
    GS.UpdatePanel("inspect")
end

-- 挂钩角色面板与观察窗
local hooked = {}
function GS.HookFrames()
    local pf = _G.PaperDollFrame
    if pf and not hooked.paper then
        hooked.paper = true
        pf:HookScript("OnShow", function() GS.UpdatePanel("player") end)
        pf:HookScript("OnHide", function() if panels.player then panels.player:Hide() end if specMenu then specMenu:Hide() end end)
    end
    local inf = _G.InspectFrame
    if inf and not hooked.inspect then
        hooked.inspect = true
        inf:HookScript("OnShow", function() GS.UpdatePanel("inspect") end)
        inf:HookScript("OnHide", function() if panels.inspect then panels.inspect:Hide() end if specMenu then specMenu:Hide() end end)
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("INSPECT_READY")
ev:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
ev:RegisterEvent("CHARACTER_POINTS_CHANGED")
ev:SetScript("OnEvent", function(_, event)
    GS.HookFrames()
    if event == "INSPECT_READY" then
        GS.UpdatePanel("inspect")
    else
        GS.UpdatePanel("player")
    end
end)

-- 斜杠命令：/gi side [on|off]
if ns.RegisterSlash then
    ns.RegisterSlash("side", function(arg)
        arg = (arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if arg == "off" or arg == "关" then
            GS.SetEnabled(false)
            if ns.Print then ns.Print(L("GI 装备洞察侧边栏已关闭（/gi side on 重新打开）", "GI Gear Side panel disabled")) end
        elseif arg == "on" or arg == "开" then
            if panels.player then panels.player.userClosed = false end
            if panels.inspect then panels.inspect.userClosed = false end
            GS.SetEnabled(true)
            if ns.Print then ns.Print(L("GI 装备洞察侧边栏已开启", "GI Gear Side panel enabled")) end
        else
            GS.SetEnabled(not GS.Enabled())
        end
    end)
end

GS.HookFrames()
GS.RefreshAll()
