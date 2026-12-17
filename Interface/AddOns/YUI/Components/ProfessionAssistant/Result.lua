local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

-- 各专业提供已核实的本次产值和同一报价下的均值、上下限，均为整数铜币。
local Result = {}
YUI.ProfessionResult = Result

function Result.Compare(actual, estimate)
    if not actual or not estimate or estimate.partial then return end
    local mean, low, high = estimate.expected, estimate.minimum, estimate.maximum
    if not mean or mean <= 0 or not low or not high or low > mean or high < mean then return end
    -- 固定产出如期取得时按普通处理，超出预估上限仍算大吉。
    local best = actual > high or (actual == high and high > low)
    local grade
    if best or actual >= 2 * mean then grade = "jackpot"
    elseif actual * 10 >= 11 * mean then grade = "lucky"
    elseif actual * 10 >= 9 * mean then grade = "normal"
    elseif actual * 10 >= 7 * mean then grade = "low"
    else grade = "loss" end
    return { grade = grade, expected = mean, maximum = high, delta = actual - mean, best = best }
end

-- 每次结算替换快照，重绘和悬停只读。实际有价但均值不全的条目只进已知价值。
function Result.Add(previous, actual, comparison)
    local p = previous
    return {
        count = (p and p.count or 0) + 1,
        priced = (p and p.priced or 0) + (actual and 1 or 0),
        total = (p and p.total or 0) + (actual or 0),
        compared = (p and p.compared or 0) + (comparison and 1 or 0),
        expected = (p and p.expected or 0) + (comparison and comparison.expected or 0),
        delta = (p and p.delta or 0) + (comparison and comparison.delta or 0),
    }
end
