local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local blessings = { "kings", "might", "wisdom" }
local physical = { WARRIOR = true, ROGUE = true }
local mana = { HUNTER = true, MAGE = true, WARLOCK = true, PRIEST = true,
    PALADIN = true, SHAMAN = true, DRUID = true }
local meleeTree = { PALADIN = 3, SHAMAN = 2, DRUID = 2 }

local function Melee(m)
    return m.spec ~= nil and meleeTree[m.class] == m.spec
end

local function Allowed(class, key)
    if key == "kings" then return physical[class] or mana[class] end
    if key == "might" then return physical[class] or class == "HUNTER" or meleeTree[class] ~= nil end
    return key == "wisdom" and mana[class]
end

local function Index(list, value)
    if list then
        for i = 1, #list do
            if list[i] == value then return i end
        end
    end
end

function A:CanCast(m, key)
    local buff = self.buffs[key]
    if not m or not buff or m.class ~= buff.class or m.online == false then return false end
    local spell = m.skills and m.skills[key]
    return spell == nil or spell > 0
end

-- nil 是明确不可用，0 是未收到技能信息。法术 ID 不按大小比较。
local function Quality(m, key, group)
    if not A:CanCast(m, key) then return nil end
    local spell = m.skills and m.skills[key]
    local buff = A.buffs[key]
    local rank = spell and Index(buff.ranks, spell)
    if group and rank and buff.groupRanks and not Index(buff.groupRanks, spell) then return nil end
    local boost = m.boosts and m.boosts[key] or 0
    return (rank or (spell and 1 or 0)) * 10 + boost
end

local function Knight(m)
    return m and m.class == "PALADIN" and
        (A:CanCast(m, "kings") or A:CanCast(m, "might") or A:CanCast(m, "wisdom"))
end

function A:HasKnight()
    for _, m in ipairs(self.members) do
        if Knight(m) then return true end
    end
    return false
end

-- 只记录本来有人可选的空位。集合时还没进团的职业应在到齐后自动补上。
function A:RememberVacancies(plan)
    plan.vacant = nil
    for _, key in ipairs(self.keys) do
        if self.enabled[key] and not self.buffs[key].blessing and not plan.regular[key] then
            for _, m in ipairs(self.members) do
                if self:CanCast(m, key) then
                    plan.vacant = plan.vacant or {}
                    plan.vacant[key] = true
                    break
                end
            end
        end
    end
end

-- 检查列表和个人任务反复查询同一行。单补只覆盖本人的一个格子，不复制职业数组。
local function BlessingOwner(plan, m, key)
    local row = plan.rows[m.class]
    if not row then return nil end
    local one = row.single[m.id]
    if one and one.key == key then return plan.knights[one.slot] end
    for slot = 1, #plan.knights do
        if row.a[slot] == key and (not one or one.slot ~= slot) then return plan.knights[slot] end
    end
end

local function RegularTarget(m, key)
    if key == "int" or key == "spirit" then return mana[m.class] == true end
    return key == "fort" or key == "mark" or key == "shadow"
end

function A:Target(plan, m, key)
    local buff = self.buffs[key]
    if not m or not buff then return false end
    if not buff.blessing then return RegularTarget(m, key) end
    if plan and #plan.knights > 0 then return BlessingOwner(plan, m, key) ~= nil end
    if key == "kings" then return true end
    if key == "might" then return physical[m.class] == true or Melee(m) end
    return key == "wisdom" and mana[m.class] == true and not Melee(m)
end

function A:Owner(plan, m, key)
    local buff = self.buffs[key]
    if not plan or not m or not buff then return nil end
    if buff.blessing then return BlessingOwner(plan, m, key) end
    if RegularTarget(m, key) then return plan.regular[key] end
end

-- 先落实锁定和仍然有效的草稿，再优先处理候选人少的增益。
local function Regular(plan, old, auto)
    local load, pending, count = {}, {}, {}
    for i = 1, #A.keys do
        local key = A.keys[i]
        if not A.buffs[key].blessing and A.enabled[key] then
            local id = old and old.regular[key]
            if id and (not auto or old.pins[key]) and A:CanCast(A.byId[id], key) then
                plan.regular[key] = id
                if old.pins[key] then plan.pins[key] = true end
                load[id] = (load[id] or 0) + 1
            else
                local n = 0
                for j = 1, #A.members do
                    if A:CanCast(A.members[j], key) then n = n + 1 end
                end
                count[key] = n
                local pos = #pending + 1
                while pos > 1 and count[pending[pos - 1]] > n do
                    pending[pos] = pending[pos - 1]
                    pos = pos - 1
                end
                pending[pos] = key
            end
        end
    end
    for i = 1, #pending do
        local key, best, quality, busy = pending[i]
        local previous = old and old.regular[key]
        for j = 1, #A.members do
            local m = A.members[j]
            local score = Quality(m, key)
            local jobs = load[m.id] or 0
            if score and (not best or score > quality or
                (score == quality and (jobs < busy or (jobs == busy and previous == m.id)))) then
                best, quality, busy = m.id, score, jobs
            end
        end
        if best then
            plan.regular[key], load[best] = best, busy + 1
        end
    end
end

-- 每名骑士只能给同一职业上一种强效。候选超过三人时比较可同时施放的种类数。
local function Coverage(options, n, used)
    if n == 0 then return 0 end
    local best = Coverage(options, n - 1, used)
    for i = 1, #blessings do
        if options[n][i] and not used[i] then
            used[i] = true
            best = math.max(best, 1 + Coverage(options, n - 1, used))
            used[i] = nil
            if best == n then break end
        end
    end
    return best
end

local function Abilities(m)
    local options = { score = 0 }
    for j = 1, #blessings do
        local quality = Quality(m, blessings[j], true)
        options[j] = quality
        options.score = options.score + (quality or 0)
    end
    return options
end

local function SelectKnights(out, old, requested)
    local list = requested or (old and old.knights)
    if list then
        for i = 1, #list do
            local id = list[i]
            if Knight(A.byId[id]) and not Index(out, id) then out[#out + 1] = id end
            if #out == 3 then return end
        end
    end
    if requested or (list and #list > 0 and #out == #list) then return end
    local limit = list and #list > 0 and #list or 3
    local candidates = {}
    for i = 1, #A.members do
        local m = A.members[i]
        if Knight(m) and not Index(out, m.id) then candidates[#candidates + 1] = m end
    end
    local options, available, used
    if #out + #candidates > limit then
        options, available, used = {}, {}, {}
        for i, id in ipairs(out) do options[i] = Abilities(A.byId[id]) end
        for i, m in ipairs(candidates) do available[i] = Abilities(m) end
    end
    while #out < limit and #candidates > 0 do
        local pick, high = 1, -1
        if options then
            local slot = #out + 1
            for i = 1, #candidates do
                options[slot] = available[i]
                local score = 1000 * Coverage(options, slot, used) + available[i].score
                if score > high then pick, high = i, score end
            end
            options[slot] = table.remove(available, pick)
        end
        out[#out + 1] = table.remove(candidates, pick).id
    end
end

local function Caster(plan, slot)
    return A.byId[plan.knights[slot]]
end

local function GroupSkill(plan, slot, key)
    return Quality(Caster(plan, slot), key, true)
end

local function HasMelee(class)
    if not meleeTree[class] then return false end
    for i = 1, #A.members do
        local m = A.members[i]
        if m.class == class and Melee(m) then return true end
    end
    return false
end

-- 猎人可手选力量，但默认仍选智慧。混合职业缺少近战专精证据时也不推断力量需求。
local warriorKeys = { "kings", "might" }
local casterKeys = { "kings", "wisdom" }
local mixedKeys = { "kings", "wisdom", "might" }
local function Priorities(class)
    if physical[class] then return warriorKeys end
    if HasMelee(class) then return mixedKeys end
    return casterKeys
end

local function CanFill(plan, class, confirmed)
    local keys = Priorities(class)
    for slot = 1, #plan.knights do
        for i = 1, #keys do
            local quality = GroupSkill(plan, slot, keys[i])
            if quality then
                local skills = Caster(plan, slot).skills
                if not confirmed or (skills and skills[keys[i]]) then return true end
                -- 另一职业已经分到这项强效，也足以证明该骑士可以施放。
                for _, row in pairs(plan.rows) do
                    if type(row) == "table" and type(row.a) == "table" and row.a[slot] == keys[i] then
                        return true
                    end
                end
            end
        end
    end
    return false
end

-- 三骑同等条件下尽量一人一种，避免无人上报专精时两人包办、第三人全程机动。
local preferredSlot = { kings = 1, wisdom = 2, might = 3 }
-- 每项按优先级尝试各个槽位，优先覆盖王者、职业主选、混合职业第三项。
-- 最多三骑，穷举可以避免把唯一会智慧的骑士先占给王者。
local function Match(plan, row, keys, pos, used, score, best)
    if pos > #keys then
        if score > best then
            for slot = 1, #plan.knights do row.a[slot] = used[slot] or "" end
            return score
        end
        return best
    end
    local key = keys[pos]
    for slot = 1, #plan.knights do
        if not used[slot] then
            local quality = GroupSkill(plan, slot, key)
            if quality then
                used[slot] = key
                local value = 1000 * 2 ^ (#keys - pos) + quality
                if key == "wisdom" and keys[3] and #plan.knights == 2 then
                    local single = Quality(Caster(plan, slot), "might")
                    if single then value = value + 200 + single end
                end
                -- 总计最多加 3 分，不会压过一级已知的技能或天赋差异。
                value = score + value * 4
                if #plan.knights == 3 and preferredSlot[key] == slot then value = value + 1 end
                best = Match(plan, row, keys, pos + 1, used, value, best)
                used[slot] = nil
            end
        end
    end
    return Match(plan, row, keys, pos + 1, used, score, best)
end

local function CanSingle(plan, row, class, slot, key)
    return Allowed(class, key) and A:CanCast(Caster(plan, slot), key) and not Index(row.a, key)
end

local function AutoSingles(plan, row, class)
    if not meleeTree[class] or #plan.knights < 2 or Index(row.a, "might") then return end
    local slot
    for k = 1, #plan.knights do
        if A:CanCast(Caster(plan, k), "might") then
            if row.a[k] == "" then slot = k break end
            if row.a[k] == "wisdom" then slot = k end
        end
    end
    if not slot then return end
    for i = 1, #A.members do
        local m = A.members[i]
        if m.class == class and Melee(m) and not row.single[m.id] then
            row.single[m.id] = { slot = slot, key = "might" }
        end
    end
end

local function DefaultRow(plan, class)
    local row = { a = {}, single = {}, lock = false }
    if #plan.knights > 0 then
        Match(plan, row, Priorities(class), 1, {}, 0, -1)
        AutoSingles(plan, row, class)
    end
    return row
end

local function KeepRow(plan, old, class, source)
    if not source.lock and meleeTree[class] and Index(source.a, "might") and not HasMelee(class) then
        return DefaultRow(plan, class)
    end
    local row = { a = {}, single = {}, lock = source.lock }
    local filled = 0
    for slot = 1, #plan.knights do
        local before = Index(old.knights, plan.knights[slot])
        local key = before and source.a[before]
        if key and key ~= "" and GroupSkill(plan, slot, key) then
            row.a[slot] = key
            filled = filled + 1
        else
            row.a[slot] = ""
        end
    end
    for i = 1, #source.a do
        local key = source.a[i]
        if key ~= "" and not Index(row.a, key) then
            for slot = 1, #plan.knights do
                if row.a[slot] == "" and GroupSkill(plan, slot, key) then
                    row.a[slot], filled = key, filled + 1
                    break
                end
            end
            if not row.lock and not Index(row.a, key) then return DefaultRow(plan, class) end
        end
    end
    if filled == 0 and CanFill(plan, class) then return DefaultRow(plan, class) end
    if not source.lock and filled == 2 and #plan.knights == 3 and HasMelee(class)
        and not Index(row.a, "might") then
        local idle = Index(row.a, "")
        if GroupSkill(plan, idle, "might") then row.a[idle] = "might" end
    end
    for id, choice in pairs(source.single) do
        local m = A.byId[id]
        if m and m.class == class then
            local prior = source.a[choice.slot]
            local slot = prior ~= "" and Index(row.a, prior) or Index(plan.knights, old.knights[choice.slot])
            if prior == "" and (not slot or row.a[slot] ~= "" or not CanSingle(plan, row, class, slot, choice.key)) then
                -- 机动位换人时优先原位，再找其他机动位，不能挤掉现有强效。
                slot = nil
                for k = 1, #row.a do
                    if row.a[k] == "" and CanSingle(plan, row, class, k, choice.key) then
                        slot = k
                        if k == choice.slot then break end
                    end
                end
            end
            local stale = not source.lock and meleeTree[class] and choice.key == "might" and not Melee(m)
            if not stale and slot and CanSingle(plan, row, class, slot, choice.key) then
                row.single[id] = { slot = slot, key = choice.key }
            end
        end
    end
    if not source.lock then AutoSingles(plan, row, class) end
    return row
end

function A:BuildPlan(previous, auto, knights, rosterChange)
    local plan = { regular = {}, pins = {}, knights = {}, rows = {}, blessPublished = false }
    Regular(plan, previous, auto)
    -- 自动跟随阵容时重选可用骑士，仍从原方案继承锁定。手选人数继续以指定名单为准。
    if auto and rosterChange then SelectKnights(plan.knights, nil, knights)
    else SelectKnights(plan.knights, previous, knights) end
    for i = 1, #self.classes do
        local class = self.classes[i]
        local source = previous and previous.rows[class]
        -- 主动切换人数使用对应人数的草案。被动减员时尽量保住仍然可以执行的锁定。
        local keepLock = source and source.lock and (not knights or rosterChange) and #plan.knights > 0
        if keepLock or (source and (source.lock or not auto) and #plan.knights == #previous.knights) then
            plan.rows[class] = KeepRow(plan, previous, class, source)
        else
            plan.rows[class] = DefaultRow(plan, class)
        end
    end
    return plan
end

function A:ResetClass(plan, class)
    if not plan.rows[class] then return false end
    plan.rows[class] = DefaultRow(plan, class)
    return true
end

function A:Options(plan, class, slot)
    local out = {}
    if not plan.rows[class] or not plan.knights[slot] then return out end
    for i = 1, #blessings do
        local key = blessings[i]
        if Allowed(class, key) and GroupSkill(plan, slot, key) then out[#out + 1] = key end
    end
    out[#out + 1] = ""
    return out
end

function A:SetGroup(plan, class, slot, key)
    local row = plan.rows[class]
    if not row or not plan.knights[slot] then return false end
    local a, prior = row.a, row.a[slot]
    if key == "" then
        local other
        for k = 1, #a do
            if k ~= slot and a[k] ~= "" then other = true break end
        end
        if not other then return false end
    elseif not Allowed(class, key) or not GroupSkill(plan, slot, key) then
        return false
    end

    local swap = key ~= "" and Index(a, key)
    if swap and swap ~= slot then
        a[swap] = prior ~= "" and GroupSkill(plan, swap, prior) and prior or ""
    end
    a[slot], row.lock = key, true
    -- 强效覆盖了原单补时移除例外。对调时，单补跟随原来被替换的效果。
    for id, choice in pairs(row.single) do
        local k = choice.slot
        if swap and swap ~= slot then
            if k == swap then k = slot
            elseif k == slot and a[swap] == prior then k = swap end
        end
        if CanSingle(plan, row, class, k, choice.key) then
            choice.slot = k
        else
            row.single[id] = nil
        end
    end
    return true
end

local function MemberRow(plan, m)
    local member = m and A.byId[m.id]
    if member and member.class == m.class then return plan.rows[m.class] end
end

function A:SingleOptions(plan, m)
    local out, row = {}, MemberRow(plan, m)
    if not row then return out end
    for i = 1, #blessings do
        local key, idle = blessings[i], false
        for slot = 1, #row.a do
            if (row.a[slot] ~= "" or not idle) and CanSingle(plan, row, m.class, slot, key) then
                out[#out + 1] = { slot = slot, key = key }
                if row.a[slot] == "" then idle = true end
            end
        end
    end
    return out
end

function A:SetSingle(plan, m, choice)
    local row = MemberRow(plan, m)
    if not row then return false end
    if choice == nil then
        row.single[m.id] = nil
    elseif type(choice) == "table" and CanSingle(plan, row, m.class, choice.slot, choice.key) then
        row.single[m.id] = { slot = choice.slot, key = choice.key }
    else
        return false
    end
    row.lock = true
    return true
end

function A:Jobs(plan, slot)
    local out = { groups = {}, single = {} }
    if not plan.knights[slot] then return out end
    for i = 1, #self.classes do
        local class = self.classes[i]
        local row, added = plan.rows[class], false
        for j = 1, #self.members do
            local m = self.members[j]
            if m.class == class then
                if not added and row.a[slot] ~= "" then
                    out.groups[#out.groups + 1] = { class = class, key = row.a[slot] }
                    added = true
                end
                local choice = row.single[m.id]
                if choice and choice.slot == slot then
                    out.single[#out.single + 1] = { id = m.id, key = choice.key }
                end
            end
        end
    end
    return out
end

-- 发布状态比较分工本身，忽略仅影响下次自动分配的锁定标志。
function A:EqualPlan(left, right, kind, includeLocks)
    if left == right then return true end
    if not left or not right then return false end
    if kind ~= "bless" then
        for i = 1, #self.keys do
            local key = self.keys[i]
            if left.regular[key] ~= right.regular[key] then return false end
            if includeLocks and left.pins[key] ~= right.pins[key] then return false end
        end
        if kind == "regular" then return true end
    end
    if #left.knights ~= #right.knights then return false end
    for slot = 1, #left.knights do
        if left.knights[slot] ~= right.knights[slot] then return false end
    end
    for i = 1, #self.classes do
        local class = self.classes[i]
        local x, y = left.rows[class], right.rows[class]
        if not x or not y then return false end
        if includeLocks and x.lock ~= y.lock then return false end
        for slot = 1, #left.knights do
            if x.a[slot] ~= y.a[slot] then return false end
        end
        for id, one in pairs(x.single) do
            local other = y.single[id]
            if not other or one.slot ~= other.slot or one.key ~= other.key then return false end
        end
        for id in pairs(y.single) do
            if not x.single[id] then return false end
        end
    end
    return true
end

local function Slots(list, n)
    if type(list) ~= "table" or #list ~= n then return false end
    for k in pairs(list) do
        if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then return false end
    end
    return true
end

local function ValidRow(plan, class, row)
    local n = #plan.knights
    if type(row) ~= "table" or type(row.lock) ~= "boolean" or type(row.single) ~= "table"
        or not Slots(row.a, n) then return false end
    local assigned = false
    for slot = 1, n do
        local key = row.a[slot]
        if key ~= "" then
            if not Allowed(class, key) or Index(row.a, key) ~= slot or not GroupSkill(plan, slot, key) then
                return false
            end
            assigned = true
        end
    end
    -- 未上报技能可作自动分配候选，但不能据此否定发布者确认过的空行。
    if not assigned and CanFill(plan, class, true) then return false end
    for id, choice in pairs(row.single) do
        local m = A.byId[id]
        if not m or m.class ~= class or type(choice) ~= "table"
            or not CanSingle(plan, row, class, choice.slot, choice.key) then return false end
    end
    return true
end

function A:ValidatePlan(plan)
    if type(plan) ~= "table" or type(plan.regular) ~= "table" or type(plan.pins) ~= "table"
        or type(plan.rows) ~= "table" or type(plan.knights) ~= "table" then return false end
    for key, id in pairs(plan.regular) do
        if not self.buffs[key] or self.buffs[key].blessing or not self:CanCast(self.byId[id], key) then
            return false
        end
    end
    for key, pin in pairs(plan.pins) do
        if pin ~= true or not plan.regular[key] then return false end
    end
    local n = #plan.knights
    if n > 3 or not Slots(plan.knights, n) then return false end
    for slot = 1, n do
        if not Knight(Caster(plan, slot)) or Index(plan.knights, plan.knights[slot]) ~= slot then return false end
    end
    for class in pairs(plan.rows) do
        if not Index(self.classes, class) then return false end
    end
    for i = 1, #self.classes do
        local class = self.classes[i]
        if not ValidRow(plan, class, plan.rows[class]) then return false end
    end
    return true
end
