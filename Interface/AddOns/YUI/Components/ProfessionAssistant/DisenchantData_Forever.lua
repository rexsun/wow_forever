local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

-- 已确认的无限服分解方案，Build 1.60.1.71309。
-- 键依次为品质与物品类别。物品等级区间含两端，概率单位为百分比。
local bands = {
    [2] = {
        [2] = {
            { minLevel = 5, maxLevel = 15, results = {
                { itemID = 10938, probability = 80, min = 1, max = 2 },
                { itemID = 10940, probability = 20, min = 1, max = 2 },
            } },
            { minLevel = 16, maxLevel = 20, results = {
                { itemID = 10939, probability = 75, min = 1, max = 2 },
                { itemID = 10940, probability = 20, min = 2, max = 3 },
                { itemID = 10978, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 21, maxLevel = 25, results = {
                { itemID = 10939, probability = 75, min = 1, max = 2 },
                { itemID = 10940, probability = 15, min = 4, max = 6 },
                { itemID = 10978, probability = 10, min = 1, max = 1 },
            } },
            { minLevel = 26, maxLevel = 30, results = {
                { itemID = 10939, probability = 75, min = 1, max = 2 },
                { itemID = 11083, probability = 20, min = 1, max = 2 },
                { itemID = 11084, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 31, maxLevel = 35, results = {
                { itemID = 11134, probability = 75, min = 1, max = 2 },
                { itemID = 11083, probability = 20, min = 2, max = 5 },
                { itemID = 11138, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 36, maxLevel = 40, results = {
                { itemID = 11135, probability = 75, min = 1, max = 2 },
                { itemID = 11137, probability = 20, min = 1, max = 2 },
                { itemID = 11139, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 41, maxLevel = 45, results = {
                { itemID = 11174, probability = 75, min = 1, max = 2 },
                { itemID = 11137, probability = 20, min = 2, max = 5 },
                { itemID = 11177, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 46, maxLevel = 50, results = {
                { itemID = 11175, probability = 75, min = 1, max = 2 },
                { itemID = 11176, probability = 20, min = 1, max = 2 },
                { itemID = 11178, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 51, maxLevel = 55, results = {
                { itemID = 16202, probability = 75, min = 1, max = 2 },
                { itemID = 11176, probability = 22, min = 2, max = 5 },
                { itemID = 14343, probability = 3, min = 1, max = 1 },
            } },
            { minLevel = 56, maxLevel = 60, results = {
                { itemID = 16203, probability = 75, min = 1, max = 2 },
                { itemID = 16204, probability = 22, min = 1, max = 2 },
                { itemID = 14344, probability = 3, min = 1, max = 1 },
            } },
            { minLevel = 61, maxLevel = 99, results = {
                { itemID = 16203, probability = 75, min = 2, max = 2 },
                { itemID = 16204, probability = 20, min = 2, max = 5 },
                { itemID = 14344, probability = 5, min = 1, max = 1 },
            } },
        },
        [4] = {
            { minLevel = 5, maxLevel = 15, results = {
                { itemID = 10940, probability = 80, min = 1, max = 2 },
                { itemID = 10938, probability = 20, min = 1, max = 2 },
            } },
            { minLevel = 16, maxLevel = 20, results = {
                { itemID = 10940, probability = 75, min = 2, max = 3 },
                { itemID = 10939, probability = 20, min = 1, max = 2 },
                { itemID = 10978, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 21, maxLevel = 25, results = {
                { itemID = 10940, probability = 75, min = 4, max = 6 },
                { itemID = 10998, probability = 15, min = 1, max = 2 },
                { itemID = 10978, probability = 10, min = 1, max = 1 },
            } },
            { minLevel = 26, maxLevel = 30, results = {
                { itemID = 11083, probability = 75, min = 1, max = 2 },
                { itemID = 11082, probability = 20, min = 1, max = 2 },
                { itemID = 11084, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 31, maxLevel = 35, results = {
                { itemID = 11083, probability = 75, min = 2, max = 5 },
                { itemID = 11134, probability = 20, min = 1, max = 2 },
                { itemID = 11138, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 36, maxLevel = 40, results = {
                { itemID = 11137, probability = 75, min = 1, max = 2 },
                { itemID = 11135, probability = 20, min = 1, max = 2 },
                { itemID = 11139, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 41, maxLevel = 45, results = {
                { itemID = 11137, probability = 75, min = 2, max = 5 },
                { itemID = 11174, probability = 20, min = 1, max = 2 },
                { itemID = 11177, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 46, maxLevel = 50, results = {
                { itemID = 11176, probability = 75, min = 1, max = 2 },
                { itemID = 11175, probability = 20, min = 1, max = 2 },
                { itemID = 11178, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 51, maxLevel = 55, results = {
                { itemID = 11176, probability = 75, min = 2, max = 5 },
                { itemID = 16202, probability = 20, min = 1, max = 2 },
                { itemID = 14343, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 56, maxLevel = 60, results = {
                { itemID = 16204, probability = 75, min = 1, max = 2 },
                { itemID = 16203, probability = 20, min = 1, max = 2 },
                { itemID = 14344, probability = 5, min = 1, max = 1 },
            } },
            { minLevel = 61, maxLevel = 99, results = {
                { itemID = 16204, probability = 75, min = 2, max = 5 },
                { itemID = 16203, probability = 20, min = 2, max = 2 },
                { itemID = 14344, probability = 5, min = 1, max = 1 },
            } },
        },
    },
    [3] = {
        [2] = {
            { minLevel = 5, maxLevel = 15, results = {
                { itemID = 10978, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 16, maxLevel = 20, results = {
                { itemID = 10978, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 21, maxLevel = 25, results = {
                { itemID = 10978, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 26, maxLevel = 30, results = {
                { itemID = 11084, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 31, maxLevel = 35, results = {
                { itemID = 11138, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 36, maxLevel = 40, results = {
                { itemID = 11139, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 41, maxLevel = 45, results = {
                { itemID = 11177, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 46, maxLevel = 50, results = {
                { itemID = 11178, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 51, maxLevel = 55, results = {
                { itemID = 14343, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 56, maxLevel = 60, results = {
                { itemID = 14344, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 61, maxLevel = 99, results = {
                { itemID = 14344, probability = 100, min = 1, max = 1 },
            } },
        },
        [4] = {
            { minLevel = 5, maxLevel = 15, results = {
                { itemID = 10978, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 16, maxLevel = 20, results = {
                { itemID = 10978, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 21, maxLevel = 25, results = {
                { itemID = 10978, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 26, maxLevel = 30, results = {
                { itemID = 11084, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 31, maxLevel = 35, results = {
                { itemID = 11138, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 36, maxLevel = 40, results = {
                { itemID = 11139, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 41, maxLevel = 45, results = {
                { itemID = 11177, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 46, maxLevel = 50, results = {
                { itemID = 11178, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 51, maxLevel = 55, results = {
                { itemID = 14343, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 56, maxLevel = 60, results = {
                { itemID = 14344, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 61, maxLevel = 99, results = {
                { itemID = 14344, probability = 100, min = 1, max = 1 },
            } },
        },
    },
    [4] = {
        [2] = {
            { minLevel = 40, maxLevel = 45, results = {
                { itemID = 11177, probability = 100, min = 2, max = 4 },
            } },
            { minLevel = 46, maxLevel = 50, results = {
                { itemID = 11178, probability = 100, min = 2, max = 4 },
            } },
            { minLevel = 51, maxLevel = 55, results = {
                { itemID = 14343, probability = 100, min = 2, max = 4 },
            } },
            { minLevel = 56, maxLevel = 60, results = {
                { itemID = 20725, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 61, maxLevel = 99, results = {
                { itemID = 20725, probability = 100, min = 1, max = 2 },
            } },
        },
        [4] = {
            { minLevel = 40, maxLevel = 45, results = {
                { itemID = 11177, probability = 100, min = 2, max = 4 },
            } },
            { minLevel = 46, maxLevel = 50, results = {
                { itemID = 11178, probability = 100, min = 2, max = 4 },
            } },
            { minLevel = 51, maxLevel = 55, results = {
                { itemID = 14343, probability = 100, min = 2, max = 4 },
            } },
            { minLevel = 56, maxLevel = 60, results = {
                { itemID = 20725, probability = 100, min = 1, max = 1 },
            } },
            { minLevel = 61, maxLevel = 99, results = {
                { itemID = 20725, probability = 100, min = 1, max = 2 },
            } },
        },
    },
}

local Data = {}

function Data.Find(quality, itemClass, level)
    local byClass = bands[quality]
    local ranges = byClass and byClass[itemClass]
    if not ranges then return end
    for _, band in ipairs(ranges) do
        if level < band.minLevel then return end
        if level <= band.maxLevel then return band.results end
    end
end

YUI.ProfessionAssistantDisenchantData = Data
