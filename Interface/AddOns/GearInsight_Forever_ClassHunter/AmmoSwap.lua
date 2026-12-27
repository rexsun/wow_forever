-- 猎人自动切换弹药（2026-12-27）：
--   · 团本 BOSS（团本内选中可攻击且存活的首领级目标：worldboss / 等级 -1）：自动切紫色弹药（迅捷羽毛箭 274387 / 迅捷打击弹 274388 等紫品质）
--   · 团本小怪、小副本（5 人地下城）、战场 / 竞技场、野外：自动切省钱弹药（非紫弹药，默认选非紫里最高档；可勾「优先白色商店箭」选 40 级白箭）
--   · BOSS 战结束（ENCOUNTER_END + 脱战）自动切回省钱弹药；团本内切到友善目标或清目标时保持当前弹药，免得开怪前误切回便宜箭
--   · 仅脱战时自动切换（绝不在战斗中触发受保护动作）；若进团本 BOSS 战时仍装着省钱弹药且包里有紫弹药，屏幕上方提示一次
--   · 只用 EquipItemByName（绝不用 UseContainerItem，避免开商人 / 邮箱 / 交易窗时误卖或误交易弹药）；兜底才在安全界面用 PickupContainerItem + EquipCursorItem
--   · 只有猎人加载（GearInsight_Forever_ClassHunter）；文件头再挡一次。
-- ⛔ 不注册 COMBAT_LOG_EVENT_UNFILTERED；不建 OnUpdate；每个 API 都 pcall / 判空；不给暴雪全局赋值；不自动发言。
local _, ns = ...; ns = _G.GearInsightForever or ns
if not ns or select(2, UnitClass("player")) ~= "HUNTER" then return end

local S = { CHECK = 0.35, WARN_GAP = 30 }
ns.AmmoSwap = S
local ARROW, BULLET = 1, 2
S.KEYS = "自动切箭 切箭 弹药 箭矢 子弹 紫箭 迅捷羽毛箭 迅捷打击弹 便宜 省钱 团本 BOSS 战场 小副本 猎人 ammo swap arrow bullet hunter"

-- 已知弹药表（按《无限》1.60.1 DB2 核对）：[id] = { kind, quality, req, rank, zh, en }
--   未收录的新弹药也会从 C_Item.GetItemInfo 动态读取品质与需求等级
S.KNOWN = {
    -- 箭矢（弓 / 弩）
    [274387] = { ARROW, 4, 60, 400, "迅捷羽毛箭", "Swiftfeather Arrow" },
    [10579]  = { ARROW, 3, 37, 300, "爆炸箭", "Explosive Arrow" },
    [18042]  = { ARROW, 2, 52, 220, "瑟银之箭", "Thorium Headed Arrow" },
    [19316]  = { ARROW, 2, 51, 210, "冰线箭矢", "Ice Threaded Arrow" },
    [3464]   = { ARROW, 2, 1,  180, "火焰之箭", "Feathered Arrow" },
    [11285]  = { ARROW, 1, 40, 140, "锯齿箭", "Jagged Arrow" },
    [3030]   = { ARROW, 1, 25, 125, "锐锋箭", "Razor Arrow" },
    [2515]   = { ARROW, 1, 10, 110, "锋利的箭", "Sharp Arrow" },
    [2512]   = { ARROW, 1, 1,  101, "劣质箭", "Rough Arrow" },
    -- 子弹（枪械）
    [274388] = { BULLET, 4, 60, 400, "迅捷打击弹", "Swiftstrike Shot" },
    [15997]  = { BULLET, 2, 52, 220, "瑟银弹", "Thorium Shells" },
    [19317]  = { BULLET, 2, 51, 210, "冰线枪弹", "Ice Threaded Bullet" },
    [10513]  = { BULLET, 2, 44, 204, "秘银螺旋弹", "Mithril Gyro-Shot" },
    [10512]  = { BULLET, 2, 37, 200, "高速秘银弹头", "Hi-Impact Mithril Slugs" },
    [3465]   = { BULLET, 2, 1,  180, "爆破弹药", "Exploding Shot" },
    [11284]  = { BULLET, 1, 40, 140, "精准弹丸", "Accurate Slugs" },
    [3033]   = { BULLET, 1, 25, 125, "实心子弹", "Solid Shot" },
    [2519]   = { BULLET, 1, 10, 110, "重弹丸", "Heavy Shot" },
    [2516]   = { BULLET, 1, 1,  101, "轻弹丸", "Light Shot" },
}

local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function none() end
local function clean(v) if v == nil or (ns.Secret and ns.Secret(v)) then return nil end return v end
local function num(v) v = clean(v); return v ~= nil and tonumber(v) or nil end
local function now() return (GetTime and GetTime()) or 0 end
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    return unpack(r, 2, table.maxn(r))
end
local function yes(f, ...) return clean(call(f, ...)) and true or false end
local function cfn(k) return (C_Container and C_Container[k]) or _G[k] end
local function inCombat() return yes(InCombatLockdown) end

-- ---------- 设置（存档 ns.db.ammoSwap）----------
function S.DB()
    if type(ns.db) ~= "table" then return {} end
    if type(ns.db.ammoSwap) ~= "table" then ns.db.ammoSwap = {} end
    return ns.db.ammoSwap
end
function S.On() return ns.db ~= nil and S.DB().on ~= false end
function S.PreferWhite() return S.DB().white == true end
function S.Notice() return S.DB().msg ~= false end
function S.SetOn(v) S.DB().on = v and true or false; if v then S.Check("set") end end

-- ---------- 武器类型与弹药栏 ----------
local function instant(x)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and x) then return nil end
    local _, _, _, _, _, cid, sub = call(f, x)
    return num(cid), num(sub)
end
local function ammoSlot()
    local s = GetInventorySlotInfo and num(call(GetInventorySlotInfo, "AmmoSlot"))
    return s or 0
end
function S.LoadedID()
    return num(call(GetInventoryItemID, "player", ammoSlot()))
end
function S.WantKind()
    if ns.Ammo and ns.Ammo.WantKind then
        local k = clean(call(ns.Ammo.WantKind))
        if k == ARROW or k == BULLET then return k end
    end
    for _, sl in ipairs({ 18, 16 }) do
        local link = clean(call(GetInventoryItemLink, "player", sl))
        local cid, sub = instant(link)
        if cid == 2 then
            if sub == 2 or sub == 18 then return ARROW end
            if sub == 3 then return BULLET end
        end
    end
    local lid = S.LoadedID()
    if lid then
        local k = S.KNOWN[lid]
        if k then return k[1] end
        local cid, sub = instant(lid)
        if cid == 6 then
            if sub == 2 then return ARROW end
            if sub == 3 then return BULLET end
        end
    end
    return nil
end

-- 读取某件弹药的 { id, kind, q, req, rank, name }（非弹药返回 nil）
local metaCache = {}
function S.AmmoMeta(id)
    id = num(id)
    if not id then return nil end
    local k = S.KNOWN[id]
    if k then
        local nm = (C_Item and clean(call(C_Item.GetItemNameByID, id))) or clean(call(GetItemInfo, id)) or L(k[5], k[6])
        return { id = id, kind = k[1], q = k[2], req = k[3], rank = k[4], name = nm }
    end
    if metaCache[id] == false then return nil end
    local cid, sub = instant(id)
    if cid == nil then return nil end
    if cid ~= 6 or (sub ~= 2 and sub ~= 3) then metaCache[id] = false; return nil end
    local kind = (sub == 2) and ARROW or BULLET
    local nm, _, q, ilvl, req = call((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
    q, ilvl, req = num(q) or 1, num(ilvl) or 0, num(req) or 0
    local rank = q * 100 + math.max(req, ilvl)
    return { id = id, kind = kind, q = q, req = req, rank = rank, name = clean(nm) or tostring(id) }
end

-- 扫描背包（含箭袋 / 弹药袋）中匹配当前武器且等级可用的弹药 → [id] = { meta..., bag, slot, count }
function S.ScanBags(kind)
    kind = kind or S.WantKind()
    if not kind then return {} end
    local numSlots, getID, getInfo = cfn("GetContainerNumSlots"), cfn("GetContainerItemID"), cfn("GetContainerItemInfo")
    if not (numSlots and getID) then return {} end
    local myLv = num(call(UnitLevel, "player")) or 60
    local found = {}
    for bag = 0, num(NUM_BAG_SLOTS) or 4 do
        local n = num(call(numSlots, bag)) or 0
        for slot = 1, n do
            local id = num(call(getID, bag, slot))
            if id then
                local m = S.AmmoMeta(id)
                if m and m.kind == kind and m.req <= myLv then
                    local cnt = 1
                    if getInfo then
                        local info = call(getInfo, bag, slot)
                        if type(info) == "table" then cnt = num(info.stackCount) or 1
                        elseif type(info) == "number" then cnt = info end
                    end
                    if cnt > 0 then
                        local cur = found[id]
                        if cur then
                            cur.count = cur.count + cnt
                        else
                            m.bag, m.slot, m.count = bag, slot, cnt
                            found[id] = m
                        end
                    end
                end
            end
        end
    end
    return found
end

-- 从背包弹药里挑「团本 BOSS 紫色档」和「小怪 / 小副本 / 战场 省钱档」
function S.PickAmmo(kind)
    local bags = S.ScanBags(kind)
    local boss, cheap, bestWhite
    for _, m in pairs(bags) do
        if m.q >= 4 then
            if not boss or m.rank > boss.rank then boss = m end
        else
            if not cheap or m.rank > cheap.rank then cheap = m end
            if m.q == 1 and m.req >= 25 then
                if not bestWhite or m.rank > bestWhite.rank then bestWhite = m end
            end
        end
    end
    if S.PreferWhite() and bestWhite then cheap = bestWhite end
    return boss, cheap, bags
end

-- ---------- 场景判断：boss / cheap / keep ----------
function S.InstType()
    local inInst, kind = call(IsInInstance)
    if not inInst then return "none" end
    return clean(kind) or "none"
end
function S.TargetIsBoss()
    if not yes(UnitExists, "target") then return false end
    if yes(UnitIsDead, "target") then return false end
    if not yes(UnitCanAttack, "player", "target") then return false end
    local cls = clean(call(UnitClassification, "target"))
    if cls == "worldboss" then return true end
    local lv = num(call(UnitLevel, "target"))
    if lv == -1 then return true end
    return false
end
function S.TargetIsTrash()
    if not yes(UnitExists, "target") then return false end
    if yes(UnitIsDead, "target") then return false end
    if not yes(UnitCanAttack, "player", "target") then return false end
    return not S.TargetIsBoss()
end
-- 返回 "boss"（团本 BOSS 用紫）/ "cheap"（小怪、小副本、战场、野外用便宜）/ "keep"（团本内无敌对目标，保持当前）
function S.DesiredMode(why)
    local inst = S.InstType()
    if inst ~= "raid" then return "cheap" end
    if why == "encounter_end" then return "cheap" end
    if S.TargetIsBoss() then return "boss" end
    if S.TargetIsTrash() then return "cheap" end
    return "keep"
end

-- ---------- 安全装备弹药 ----------
local function unsafeWindowOpen()
    for _, nm in ipairs({ "MerchantFrame", "BankFrame", "TradeFrame", "MailFrame", "AuctionFrame", "AuctionHouseFrame" }) do
        local f = _G[nm]
        if f and f.IsShown and yes(f.IsShown, f) then return true end
    end
    return false
end
function S.Busy()
    if inCombat() then return true end
    if yes(UnitIsDeadOrGhost, "player") then return true end
    if CursorHasItem and yes(CursorHasItem) then return true end
    return false
end
local function say(msg)
    if S.Notice() and UIErrorsFrame and UIErrorsFrame.AddMessage then
        pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, "|cff33ff99GI：" .. msg .. "|r")
    end
end
function S.Equip(m, mode)
    if not m or S.Busy() then return false end
    if S.LoadedID() == m.id then return true end
    local eq = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    local tried = false
    if eq then
        pcall(eq, m.id)
        tried = true
    end
    -- 如果 EquipItemByName 不存在，或在安全界面下同步未生效，兜底用 PickupContainerItem + EquipCursorItem(ammoSlot)
    if S.LoadedID() ~= m.id and not unsafeWindowOpen() and m.bag ~= nil and m.slot ~= nil then
        local pick = cfn("PickupContainerItem")
        if pick and EquipCursorItem and not (CursorHasItem and yes(CursorHasItem)) then
            pcall(pick, m.bag, m.slot)
            if not CursorHasItem or yes(CursorHasItem) then
                pcall(EquipCursorItem, ammoSlot())
                if CursorHasItem and yes(CursorHasItem) and ClearCursor then pcall(ClearCursor) end
                tried = true
            end
        end
    end
    if not tried then return false end
    S.lastSwap = { id = m.id, mode = mode, at = now(), name = m.name }
    if mode == "boss" then
        say(string.format(L("团本 BOSS：已切换紫色弹药【%s】", "Raid Boss: equipped epic ammo [%s]"), m.name))
    else
        say(string.format(L("已切换省钱弹药【%s】", "Equipped cheap ammo [%s]"), m.name))
    end
    return true
end

function S.Check(why)
    if not S.On() then return "off" end
    local mode = S.DesiredMode(why)
    S.lastMode = mode
    if mode == "keep" then return "keep" end
    local kind = S.WantKind()
    if not kind then return "nokind" end
    local boss, cheap = S.PickAmmo(kind)
    local want = (mode == "boss") and boss or cheap
    if not want then return "noammo" end
    if S.LoadedID() == want.id then return "ok" end
    if S.Busy() then
        S.pending = why or mode
        -- 战斗中进了团本 BOSS 战但身上还装着非紫弹药且包里有紫弹药：提示一次
        if inCombat() and mode == "boss" and boss and now() - (S.warnAt or -1e9) >= S.WARN_GAP then
            S.warnAt = now()
            say(string.format(L("BOSS 战当前不是紫色弹药，请手动切【%s】！", "Boss fight without epic ammo - equip [%s]!"), boss.name))
        end
        return "busy"
    end
    S.pending = nil
    return S.Equip(want, mode) and "swapped" or "fail"
end

-- ---------- 事件 ----------
local ev = CreateFrame("Frame")
S.ev = ev
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_CLASSIFICATION_CHANGED", "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END" }) do
    local valid = not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(e)
    if valid then pcall(ev.RegisterEvent, ev, e) end
end
function S.OnEvent(e, a1)
    if not ns.db then return end
    if e == "UNIT_CLASSIFICATION_CHANGED" and a1 ~= "target" then return end
    if e == "ENCOUNTER_START" then
        -- 进团本首领战：若未在战斗锁（或刚触发），检查并按需提示
        S.Check("encounter_start")
        return
    elseif e == "ENCOUNTER_END" then
        -- 首领战结束：可能仍在脱战缓冲，先记待办并在脱战后切回省钱弹药
        S.afterBoss = true
        if not inCombat() then S.afterBoss = nil; S.Check("encounter_end") end
        return
    elseif e == "PLAYER_REGEN_ENABLED" then
        if S.afterBoss then
            S.afterBoss = nil
            S.Check("encounter_end")
            return
        end
        if S.pending then
            local p = S.pending
            S.pending = nil
            S.Check(p)
        end
        return
    elseif e == "PLAYER_ENTERING_WORLD" then
        S.afterBoss = nil
        if C_Timer and C_Timer.After then
            C_Timer.After(1.5, function() pcall(S.Check, "enter_delay") end)
        end
    end
    S.Check(e)
end
ev:SetScript("OnEvent", function(_, e, a1) pcall(S.OnEvent, e, a1) end)

-- ---------- /gi 切箭 ----------
ns.ExtraSlash = ns.ExtraSlash or {}
local function slash(rest)
    rest = tostring(rest or ""):lower()
    if rest:find("off") or rest:find("关") then S.SetOn(false)
    elseif rest:find("on") or rest:find("开") then S.SetOn(true)
    elseif rest:find("boss") or rest:find("紫") then
        local b = S.PickAmmo()
        if b then S.Equip(b, "boss") else ns.Print(L("自动切箭：背包里没有当前武器可用的紫色弹药", "Auto ammo: no epic ammo in bags for your weapon")) end
        return
    elseif rest:find("cheap") or rest:find("省") or rest:find("便") then
        local _, c = S.PickAmmo()
        if c then S.Equip(c, "cheap") else ns.Print(L("自动切箭：背包里没有当前武器可用的省钱弹药", "Auto ammo: no cheap ammo in bags for your weapon")) end
        return
    end
    local boss, cheap = S.PickAmmo()
    local cur = S.LoadedID()
    local curM = cur and S.AmmoMeta(cur)
    ns.Print(string.format(L("自动切箭：%s · 当前【%s】 · 团本BOSS【%s】 · 小怪/小本/战场【%s】  |cff9a9a9a/gi 切箭 on|off|紫|省钱|r",
        "Auto ammo: %s · Equipped [%s] · Raid Boss [%s] · Trash/Dungeon/BG [%s]  |cff9a9a9a/gi ammoswap on|off|boss|cheap|r"),
        S.On() and L("开", "on") or L("关", "off"),
        curM and curM.name or L("无", "none"),
        boss and boss.name or L("包里无紫箭", "none"),
        cheap and cheap.name or L("包里无省钱箭", "none")))
end
ns.ExtraSlash.ammoswap = slash
ns.ExtraSlash["切箭"] = slash

-- ---------- 设置与功能中心 ----------
if ns.RegisterSettings then
    ns.RegisterSettings({ key = "ammoswap", order = 58.30, data = "general", avail = function() return ns.AmmoSwap ~= nil end,
        title = function() return L("猎人自动切换弹药", "Hunter auto ammo swap") end, short = function() return L("自动切箭", "Auto ammo") end,
        items = {
            { type = "check", id = "ammoswap.on", keys = S.KEYS,
              text = function() return L("团本 BOSS 自动切紫色弹药（迅捷羽毛箭/打击弹），小怪 / 小副本 / 战场自动切省钱弹药",
                  "Auto-equip epic ammo for Raid Bosses, and cheap ammo for trash, 5-man dungeons, battlegrounds and open world") end,
              get = function() return S.On() end, set = function(v) S.SetOn(v) end },
            { type = "check", id = "ammoswap.white", indent = 18, keys = S.KEYS,
              text = function() return L("同时带绿箭和白箭时，省钱档优先白色商店箭（锯齿箭 / 精准弹丸）",
                  "When carrying both green and white ammo, prefer white vendor ammo for cheap mode") end,
              get = function() return S.PreferWhite() end, set = function(v) S.DB().white = v and true or nil; S.Check("set") end },
            { type = "check", id = "ammoswap.msg", indent = 18, keys = S.KEYS,
              text = function() return L("切换弹药时在屏幕上方简短提示一句", "Show a brief screen notice when swapping ammo") end,
              get = function() return S.Notice() end, set = function(v) S.DB().msg = v and true or false end },
        } })
end
if ns.Feature then
    ns.Feature({ key = "ammoswap", cat = "class", zh = "猎人自动切换弹药", en = "Hunter auto ammo swap", class = "Hunter", sw = "ammoswap.on", def = true,
        files = { "AmmoSwap.lua" },
        dzh = "小怪 / 小副本 / 战场自动用省钱弹药，团本 BOSS 自动切紫色弹药（迅捷羽毛箭 / 打击弹）",
        den = "Automatically swaps to cheap ammo for trash/dungeons/BGs and epic ammo for Raid Bosses" })
end

if IsLoggedIn and IsLoggedIn() then pcall(S.Check, "load") end
