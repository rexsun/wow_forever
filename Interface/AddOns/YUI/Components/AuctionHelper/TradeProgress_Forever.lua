-- 只读当前页签。显示、切换和事件订阅由贸易局面板负责。
local _, addonNs = ...
local ns = _G.YUI or addonNs
if not (ns and ns.IsForever) then return end

local API = ns.API
local Security = API.Security
-- wowf 1.60.1.71619，CurrencyTypes 3402，Faction 2586/2587 为普通声望。
local Progress = {
    currencyID = 3402,
    events = { "CURRENCY_DISPLAY_UPDATE", "UPDATE_FACTION" },
}
ns.AuctionHelperTradeProgress = Progress
local FAVOR_ICON = 135725
local FACTION = { Alliance = 2586, Horde = 2587 }
local EXALTED = 8

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and not Security.IsSecretValue(value) then return value end
    return nil
end

local function Matches(info, field, expected)
    if type(info) ~= "table" or Security.CanAccessTable(info) == false then return false end
    local id = info[field]
    return not Security.IsSecretValue(id) and (id == nil or id == expected)
end

local function Integer(value)
    if type(value) == "number" and not Security.IsSecretValue(value) and value % 1 == 0 then
        return value
    end
end

local function ReadFavor(result)
    result.icon = FAVOR_ICON
    local adapter = API.Bags and API.Bags.CurrencyInfo
    local id = Progress.currencyID
    local current, maximum, icon
    if adapter then
        local info = Read(adapter, id)
        if not Matches(info, "id", id) then return end
        current, maximum, icon = Integer(info.count), Integer(info.max), Integer(info.icon)
    else
        -- 单独加载购物助手时可能没有背包适配器。
        local info = Read(C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo, id)
        if not Matches(info, "currencyID", id) then return end
        current, maximum, icon = Integer(info.quantity), Integer(info.maxQuantity), Integer(info.iconFileID)
    end
    if icon and icon > 0 then result.icon = icon end
    if current and current >= 0 then result.current = current end
    -- 该版本静态上限为零。只有运行时明确给出正上限，才计算余额空间。
    if maximum and maximum > 0 then
        result.max = maximum
        if result.current then
            result.remaining = math.max(0, maximum - current)
            result.capped = current >= maximum
        end
    end
end

local function RankName(reaction)
    local key = "FACTION_STANDING_LABEL" .. reaction
    local gender = Read(UnitSex, "player")
    local name = Security.SafeString(Read(GetText, key, gender))
    if not name or name == "" or name == key then name = Security.SafeString(_G[key]) end
    if name and name ~= "" and name ~= key then return name end
end

local function ReadReputation(result)
    local group = Read(API.Unit and API.Unit.UnitFactionGroup or UnitFactionGroup, "player")
    local id = FACTION[group]
    if not id then return end
    local info = Read(C_Reputation and C_Reputation.GetFactionDataByID, id)
    if not Matches(info, "factionID", id) then return end
    local reaction = Integer(info.reaction)
    if not reaction or reaction < 1 or reaction > EXALTED then return end
    result.rank = RankName(reaction)
    if reaction == EXALTED then
        -- 原生满级条的 1/1 仅用于绘制，已没有下一段。
        result.capped, result.remaining = true, 0
        return
    end

    -- 原生阈值是累计值，可为负数。先扣除本段起点，再计算进度。
    local lower = Integer(info.currentReactionThreshold)
    local upper = Integer(info.nextReactionThreshold)
    local standing = Integer(info.currentStanding)
    if not lower or not upper or upper <= lower then return end
    result.max = upper - lower
    if not standing or standing < lower or standing > upper then return end
    result.current = standing - lower
    result.remaining = upper - standing
end

function Progress:Read(mode)
    local result = { capped = false }
    if mode == "crates" then
        ReadFavor(result)
    elseif mode == "writs" then
        ReadReputation(result)
    end
    return result
end
