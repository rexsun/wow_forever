local _, YUI = ...
YUI = _G.YUI or YUI
local API = YUI.API.GroupFinder
local Security = YUI.API.Security
local Dungeons = {}
YUI.GroupFinder.Dungeons = Dungeons

local DUNGEON_CATEGORY_ID = 2
local RAID_CATEGORY_ID = 114
local INSTANCE_ART = "groupfinder-background-dungeons"
local ONYXIA_ART = 1396589
local ONYXIA_REGION = { 4 / 256, 170 / 256, 4 / 128, 92 / 128 }
local BOSS_STAT_CATEGORY_ID = 14821
local MAX_BOSS_STAT_ROWS = 64
local bossKills

local function PressArt(name)
    local assets = YUI.IsForever and YUI.Assets
    return assets and assets:Component("YGroupFinder", "dungeons\\" .. name .. ".tga") or nil
end

-- 无限服推荐等级和客户端图片按地图 ID 索引。同一地图的不同活动分翼共用图片。
local forever = {
    [33] = { 20, 30, 340687 },
    [34] = { 24, 32, 340688 },
    [36] = { 17, 26, 337488 },
    [43] = { 15, 24, 340702 },
    [47] = { 29, 38, 340684 },
    [48] = { 24, 32, 340655 },
    [70] = { 41, 51, 340697 },
    [90] = { 29, 38, 340665 },
    [109] = { 50, 60, 340690 },
    [129] = { 37, 46, 340683 },
    [189] = { 30, 46, 340685 },
    [209] = { 44, 54, 340704 },
    [229] = { 55, 60, 340657 },
    [230] = { 52, 60, 340656 },
    [289] = { 58, 60, 340686 },
    [329] = { 58, 60, 340689 },
    [349] = { 46, 55, 340677 },
    [389] = { 13, 18, 340682 },
    [429] = { 54, 60, 340663 },
    [2959] = { 28, 35, 7963775 },
    [2970] = { 35, 42, PressArt("drowned-city") },
    [2974] = { 55, 60, PressArt("blackmaw-hold") },
    [2994] = { 48, 55, PressArt("alcaz-prison") },
    [2998] = { 26, 33, 7963777 },
    [2999] = { 15, 22, 7963782 },
    [3001] = { 60, 60, PressArt("shapers-terrace") },
    [3039] = { 40, 47, PressArt("kroldok-stronghold") },
    [3065] = { 13, 20, 7963781 },
}

local raids = {
    [249] = { 60, 60, ONYXIA_ART }, -- 奥妮克希亚的巢穴
    [2981] = { 60, 60, PressArt("hyjal-summit") }, -- 海加尔峰
    [3052] = { 60, 60, PressArt("barrow-deeps") }, -- 深穴
}

-- 普通组队原图为 2:1。原生加载图按宽屏比例裁切。
local wideArt = {
    [7963775] = true, [7963777] = true, [7963781] = true, [7963782] = true,
}

-- 原生「消灭首领」统计，按副本地图关联明确的尾王。
local bossStatByMap = {
    [70] = 6142, -- 阿扎达斯
    [209] = 1094, -- 乌克兹·沙顶
    [349] = 6143, -- 瑟莱德丝公主
    [2994] = 63575, -- 烈焰咆哮者
}

local function ReadBossKills()
    local values = {}
    if type(GetCategoryNumAchievements) ~= "function" or type(GetStatistic) ~= "function" then return values end

    local countOK, count = pcall(GetCategoryNumAchievements, BOSS_STAT_CATEGORY_ID)
    if not countOK or Security.IsSecretValue(count) or type(count) ~= "number" or count < 1
        or count % 1 ~= 0 then return values end

    for index = 1, math.min(count, MAX_BOSS_STAT_ROWS) do
        local rowOK, quantity, skip, statID = pcall(GetStatistic, BOSS_STAT_CATEGORY_ID, index)
        if rowOK and not Security.IsSecretValue(skip) and (skip == nil or skip == false)
            and not Security.IsSecretValue(statID) and type(statID) == "number" and statID > 0 and statID % 1 == 0
            and not Security.IsSecretValue(quantity)
        then
            if type(quantity) == "string" and quantity:match("^%d+$") then quantity = tonumber(quantity) end
            if type(quantity) == "number" and quantity >= 0 and quantity % 1 == 0 then values[statID] = quantity end
        end
    end
    return values
end

function Dungeons:InvalidateProgress()
    bossKills = nil
end

local function GetForeverData(activity)
    if not YUI.IsForever or not activity then return end
    if activity.category == RAID_CATEGORY_ID then return raids[activity.mapID] end
    if not activity.category or activity.category == DUNGEON_CATEGORY_ID then return forever[activity.mapID] end
end

-- wowf 1.60.1.71619 GroupFinderActivity。仅补全原生建议等级缺失的部分。
local wingLevels = {
    [189] = { [805] = { 30, 38 }, [829] = { 33, 41 }, [827] = { 36, 44 }, [828] = { 38, 46 } },
    [229] = { [812] = { 55, 60 }, [837] = { 59, 60 } },
    [429] = { [813] = { 54, 60 }, [814] = { 56, 60 }, [815] = { 56, 60 } },
}

function Dungeons:GetRecommendedLevels(activity, requireWing)
    local data = GetForeverData(activity)
    local wings = data and wingLevels[activity.mapID]
    if wings and (requireWing or wings[activity.id]) then data = wings[activity.id] end
    local low, high = activity.low, activity.high
    if data then
        if not low and (not high or data[1] <= high) then low = data[1] end
        if not high and (not low or data[2] >= low) then high = data[2] end
    end
    return low, high
end

-- 发布只使用原生表单实际提供的活动。分翼共用地图，不能用整张地图的等级代替。
local aliases = {
    [796]="ah wc", [797]="tl scholo", [798]="nylg", [799]="swkj dm", [800]="yy sfk",
    [801]="hasy bfd", [802]="jy", [803]="nmrg gnomer", [804]="tdzz rfk",
    [805]="xs md sm 血色墓地", [806]="tdgd rfd", [807]="adm", [808]="zf",
    [809]="mld", [810]="sm st", [811]="hssy brd", [812]="hsxc lbrs",
    [813]="ey dm", [814]="ey dm", [815]="ey dm", [816]="stsm strat 正门",
    [827]="xs wqk sm 血色武器库", [828]="xs jt sm 血色教堂", [829]="xs tsg sm 血色图书馆",
    [837]="hssc ubrs", [1603]="stsm strat 后门",
}

local mapAliases = {
    [2959]="dlrc", [2970]="cmzc", [2974]="hhys", [2994]="akzjy", [2998]="wjcsd",
    [2999]="ldlfx", [3001]="szzzt", [3039]="kldkys", [3065]="lzdt",
}

function Dungeons:PublisherChoices(activities, level)
    local choices = {}
    for _, activity in ipairs(activities) do
        local low, high = self:GetRecommendedLevels(activity, true)
        local distance
        if level and low and high and low <= high then distance = math.max(0, low - level, level - high) end
        choices[#choices + 1] = {
            id = activity.id, name = activity.name, low = low, high = high, distance = distance,
            search = (strlower or string.lower)(activity.name) .. " " .. (aliases[activity.id] or mapAliases[activity.mapID] or ""),
        }
    end
    table.sort(choices, function(a, b)
        if a.low ~= b.low then return (a.low or math.huge) < (b.low or math.huge) end
        if a.high ~= b.high then return (a.high or math.huge) < (b.high or math.huge) end
        return a.id < b.id
    end)
    return choices
end

local function IsRecommended(low, high, playerLevel)
    return not playerLevel or ((not low or playerLevel >= low) and (not high or playerLevel <= high))
end

local function ByRecommendation(left, right)
    if left.recommended ~= right.recommended then return left.recommended end
    local leftLow, rightLow = left.low or -math.huge, right.low or -math.huge
    if leftLow ~= rightLow then return leftLow > rightLow end
    local leftHigh, rightHigh = left.high or -math.huge, right.high or -math.huge
    if leftHigh ~= rightHigh then return leftHigh > rightHigh end
    return left.id < right.id
end

function Dungeons:GetOrderedActivityIDs(activities, playerLevel)
    local entries = {}
    for index, activity in ipairs(activities) do
        local low, high = self:GetRecommendedLevels(activity)
        entries[index] = { id = activity.id, low = low, high = high, recommended = IsRecommended(low, high, playerLevel) }
    end
    table.sort(entries, ByRecommendation)
    local ids = {}
    for index, entry in ipairs(entries) do ids[index] = entry.id end
    return ids
end

function Dungeons:GetCategoryArt(category)
    if YUI.IsForever and (category == RAID_CATEGORY_ID or category == DUNGEON_CATEGORY_ID) then return INSTANCE_ART end
end

function Dungeons:GetArt(activity)
    local data = GetForeverData(activity)
    local categoryArt = activity and self:GetCategoryArt(activity.category)
    local source = data and data[3]
    return source or categoryArt, categoryArt
end

function Dungeons:GetArtAspect(source)
    if source == INSTANCE_ART then return 333 / 96 end
    if source == ONYXIA_ART then return 166 / 88 end
    if wideArt[source] then return 16 / 9 end
    if type(source) == "number" then return 2 end
end

function Dungeons:GetArtRegion(source)
    if source == ONYXIA_ART then return ONYXIA_REGION end
end

function Dungeons:GetCards(categories, showAll, getActivity, activeCategory, offeredActivities, playerLevel)
    local categoryID = YUI.IsForever and activeCategory == RAID_CATEGORY_ID and RAID_CATEGORY_ID or DUNGEON_CATEGORY_ID
    local source = offeredActivities
    if not source then
        for _, category in ipairs(categories) do
            if category.id == categoryID then
                source = API.GetActivityIDs(category.id)
                break
            end
        end
        if source and #source > 0 then playerLevel = API.GetPlayer().level end
    end

    local cards = {}
    if not source or #source == 0 then return cards end

    local categoryArt = self:GetCategoryArt(categoryID)
    local restricted = YUI.IsForever and API.IsRestricted()
    local canReadBossKills = YUI.IsForever and not restricted and categoryID == DUNGEON_CATEGORY_ID
    if restricted then bossKills = nil end
    local seen = {}
    for _, item in ipairs(source) do
        local id = item
        if offeredActivities then id = item.id end
        local activity
        if id and not seen[id] then
            activity = offeredActivities and item or getActivity(id)
            seen[id] = true
        end
        if activity and (not activity.category or activity.category == categoryID) then
            local low, high = self:GetRecommendedLevels(activity)
            local recommended = IsRecommended(low, high, playerLevel)
            if offeredActivities or showAll or recommended then
                local statID = canReadBossKills and bossStatByMap[activity.mapID]
                if statID and not bossKills then bossKills = ReadBossKills() end
                -- 保留活动 ID，同一地图的各个分翼可分别筛选。
                local art, artFallback = self:GetArt(activity)
                cards[#cards + 1] = {
                    id = id, name = activity.name, art = art or categoryArt,
                    artFallback = artFallback or categoryArt, low = low, high = high, recommended = recommended,
                    bossKills = statID and bossKills[statID] or nil,
                }
            end
        end
    end
    table.sort(cards, ByRecommendation)
    return cards
end
