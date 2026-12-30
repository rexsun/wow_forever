-- 贸易局比价。每个方案独立使用同一份背包快照，不预占其他方案的材料。
local _, addonNs = ...
local ns = _G.YUI or addonNs
if not (ns and ns.IsForever) then return end

local Rank = {}
ns.AuctionHelperTradeRank = Rank

-- 铜币和件数都必须是 Lua 双精度数能精确表示的整数。
local MAX_INTEGER = 9007199254740991
local function IsAmount(value)
    return type(value) == "number" and value >= 0 and value <= MAX_INTEGER and value % 1 == 0
end

-- 榜单和预警共用。只读当前报价，明细一旦存在就不能用最低价填补缺口。
function Rank:Cost(quote, need)
    if need == 0 then return 0 end
    if not IsAmount(need) or type(quote) ~= "table" then return nil end
    local quantity, tiers = quote.quantity, quote.tiers
    if quantity ~= nil and (not IsAmount(quantity) or quantity < need) then return nil end
    if tiers == nil then
        -- 只有明确标记的历史单价可以缺少库存。
        local price = quote.price
        if quantity == nil and not quote.reference then return nil end
        if not IsAmount(price) or price == 0 or price > MAX_INTEGER / need then return nil end
        return price * need
    end
    if type(tiers) ~= "table" then return nil end

    local total, previous = 0, 0
    for i = 1, #tiers do
        local tier = tiers[i]
        if type(tier) ~= "table" then return nil end
        local price, available = tier.price, tier.quantity
        if not IsAmount(price) or price == 0 or price < previous
            or not IsAmount(available) or available == 0 then return nil end
        local take = math.min(need, available)
        if price > (MAX_INTEGER - total) / take then return nil end
        total = total + price * take
        need = need - take
        if need == 0 then return total end
        previous = price
    end
    return nil
end

local function Purchase(id, qty, prices, count, bag)
    if not IsAmount(qty) or qty == 0 then return nil, nil end
    local owned = bag[id]
    if owned == nil then
        owned = count and count(id)
        if not IsAmount(owned) then owned = false end
        bag[id] = owned
    end
    -- 未知库存保留待查数量，但不能据此断言采购支出。
    if owned == false then return qty, nil end
    if owned >= qty then return 0, 0 end

    local need = qty - owned
    local quote = prices and prices[id]
    local cost = Rank:Cost(quote, need)
    return need, cost, cost and quote.reference
end

local function PriceGroup(item)
    if not item.cost then return 3 end
    if item.cost == 0 then return 0 end
    return item.reference and 2 or 1
end

local function ChoiceLess(a, b)
    local ga, gb = PriceGroup(a), PriceGroup(b)
    if ga ~= gb then return ga < gb end
    if a.cost ~= b.cost then return (a.cost or math.huge) < (b.cost or math.huge) end
    if a.id ~= b.id then return a.id < b.id end
    return a.order < b.order
end

local function RowLess(a, b)
    local ga, gb = PriceGroup(a), PriceGroup(b)
    if ga ~= gb then return ga < gb end
    -- 目标模式比较达标的实际支出，溢出的青睐不降低这次的采购费。
    if a.target and a.cost ~= b.cost then return (a.cost or math.huge) < (b.cost or math.huge) end
    if a.unit ~= b.unit then return (a.unit or math.huge) < (b.unit or math.huge) end
    if a.cost ~= b.cost then return (a.cost or math.huge) < (b.cost or math.huge) end
    if not a.cost and a.need ~= b.need then return a.need < b.need end
    if a.entry.id ~= b.entry.id then return a.entry.id < b.entry.id end
    return a.order < b.order
end

-- 复核期间固定材料，重排时再换成新选择。两种情况共用溢出检查和单位成本。
function Rank:Total(row, prices)
    local entry, option = row.entry, row.choices[1]
    local base, best = row.base, option and option.cost
    row.cost, row.unit, row.reference = nil, nil, nil
    if base and best and base <= MAX_INTEGER - best then
        local price = prices and prices[entry.id]
        row.cost = base + best
        row.reference = (row.need > 0 and price and price.reference) or option.reference
        if IsAmount(entry.reward) and entry.reward > 0 then
            row.unit = row.cost * (entry.quest and 100 or 1) / (entry.reward * row.copies)
        end
    end
end

function Rank:WithChoice(row, choice, prices)
    local candidate = { entry = row.entry, copies = row.copies, target = row.target,
        base = row.base, need = row.need, choices = { choice } }
    self:Total(candidate, prices)
    return candidate
end

-- 校价时不能重排正在购买的行。只有首选材料被更新，其他材料仍按上次排序排列。
function Rank:BestCrate(rows, prices)
    local best
    for _, row in ipairs(rows) do
        local candidate, second = row, row.choices[2]
        if second and ChoiceLess(second, row.choices[1]) then
            candidate = self:WithChoice(row, second, prices)
        end
        if candidate.cost and (not best or RowLess(candidate, best)) then best = candidate end
    end
    return best
end

local function BuildRow(entry, active, prices, count, bag, order, target)
    local copies = target and math.ceil(target / entry.reward) or 1
    local need, base = 0, 0
    if not active then need, base = Purchase(entry.id, copies, prices, count, bag) end
    local choices = {}
    for i, option in ipairs(entry.options) do
        local id, qty = option[1], option[2] * copies
        local missing, cost, hint = Purchase(id, qty, prices, count, bag)
        choices[i] = { id = id, qty = qty, need = missing, cost = cost, reference = hint, order = i }
    end
    if #choices > 1 then table.sort(choices, ChoiceLess) end

    local row = { entry = entry, need = need, active = active, choices = choices,
        target = target, copies = copies, base = base, order = order }
    Rank:Total(row, prices)
    return row
end

function Rank:Build(entries, level, prices, count, questState, target)
    local rows, bag = {}, {}
    local skippedDone, skippedLevel = 0, 0
    local knownLevel = IsAmount(level)
    if not IsAmount(target) or target == 0 then target = nil end
    for i, entry in ipairs(entries) do
        if knownLevel and entry.level and level < entry.level then
            skippedLevel = skippedLevel + 1
        else
            local completed, active
            if entry.quest and questState then completed, active = questState(entry.quest) end
            if completed then
                skippedDone = skippedDone + 1
            else
                rows[#rows + 1] = BuildRow(entry, active == true, prices, count, bag, i, not entry.quest and target or nil)
            end
        end
    end
    table.sort(rows, RowLess)
    -- Lua 的 table.sort 不保证稳定，用原始序号打破平局，仅在排序期间保留。
    for _, row in ipairs(rows) do
        row.order = nil
        for _, choice in ipairs(row.choices) do choice.order = nil end
    end
    return rows, skippedDone, skippedLevel
end

-- 展示榜优先实价，文书组合要取同档最便宜的若干份。只重排档内的行引用。
local function WritLess(a, b)
    if a.cost ~= b.cost then return a.cost < b.cost end
    local ga, gb = PriceGroup(a), PriceGroup(b)
    if ga ~= gb then return ga < gb end
    return a.entry.id < b.entry.id
end

local function WritPrefix(list)
    -- 纯实价或纯参考价的榜单通常已有序。
    for i = 2, #list do
        if WritLess(list[i], list[i - 1]) then
            table.sort(list, WritLess)
            break
        end
    end
    local sums = { [0] = 0 }
    for i, row in ipairs(list) do sums[i] = sums[i - 1] + row.cost end
    return sums
end

-- 71619 的文书任务和交付物各不重复。用前缀费用枚举
-- 175 与 225 的份数，再算最少需要多少份 300。每份只用一次，最多 46 × 61 组。
function Rank:PlanWrits(rows, remaining)
    if not IsAmount(remaining) or remaining == 0 then return end
    local groups = { [175] = {}, [225] = {}, [300] = {} }
    local live = 0
    for _, row in ipairs(rows) do
        if row.cost and not row.reference and groups[row.entry.reward] then live = live + row.entry.reward end
    end
    -- 能用本次报价达标时，历史低价不参与组合。报价不足时保留带标记的参考组合。
    local includeReference = live < remaining
    local available = 0
    for _, row in ipairs(rows) do
        local reward = row.entry.reward
        local list = groups[reward]
        if row.cost and list and (includeReference or not row.reference) then
            list[#list + 1] = row
            available = available + reward
        end
    end
    if available == 0 then return end
    local a, b, c = WritPrefix(groups[175]), WritPrefix(groups[225]), WritPrefix(groups[300])
    local goal = math.min(remaining, available)
    local cost, n, x, y, z
    for i = 0, math.min(#a, math.ceil(goal / 175)) do
        local rest = math.max(0, goal - 175 * i)
        for j = 0, math.min(#b, math.ceil(rest / 225)) do
            local k = math.max(0, math.ceil((rest - 225 * j) / 300))
            if k <= #c then
                local sum, count = a[i] + b[j] + c[k], i + j + k
                if sum <= MAX_INTEGER and (not cost or sum < cost or (sum == cost and count < n)) then
                    cost, n, x, y, z = sum, count, i, j, k
                end
            end
        end
    end
    if not cost then return end
    -- 同档按费用、来源、唯一 ID 确定入选边界，再按原榜顺序取回，保留调用方的展示顺序。
    local last = { [175] = groups[175][x], [225] = groups[225][y], [300] = groups[300][z] }
    local plan = { cost = cost, reward = x * 175 + y * 225 + z * 300, rows = {} }
    for _, row in ipairs(rows) do
        local cutoff = last[row.entry.reward]
        if row.cost and cutoff and (includeReference or not row.reference) and not WritLess(cutoff, row) then
            plan.rows[#plan.rows + 1] = row
            plan.reference = plan.reference or row.reference
        end
    end
    plan.short = math.max(0, remaining - plan.reward)
    return plan
end

function Rank:CollectIDs(rows)
    local ids, seen = {}, {}
    local function Add(id, need)
        if need and need > 0 and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    for _, row in ipairs(rows) do
        Add(row.entry.id, row.need)
        -- 扫描后其他填料可能变得更便宜，不能只收集当前推荐。
        for _, choice in ipairs(row.choices) do Add(choice.id, choice.need) end
    end
    return ids
end
