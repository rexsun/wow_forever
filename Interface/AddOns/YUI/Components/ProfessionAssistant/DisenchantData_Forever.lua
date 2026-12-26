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
                { itemID = 16203, probability = 20, min = 2, max = 3 },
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

-- 无限服 1.60.1.71346，ItemSparse 叠加国服同版本热修。只合并连续 ID，每对为闭区间。
-- 绿、蓝、紫装的 Flags[0] 含 0x8000，原生提示可能省略不可分解行。
local excludedIDs = {
    4614, 4614, 5387, 5387, 11287, 11289, 12185, 12185, 12584, 12584, 13209, 13209,
    13544, 13544, 15200, 15200, 16315, 16315, 16335, 16337, 16341, 16342, 16345, 16345,
    16367, 16367, 16369, 16370, 16391, 16407, 16409, 16525, 16527, 16580, 17562, 17625,
    17690, 17691, 17900, 17909, 18348, 18348, 18427, 18430, 18432, 18432, 18434, 18437,
    18440, 18445, 18447, 18449, 18452, 18457, 18461, 18461, 18713, 18713, 18715, 18715,
    18747, 18747, 18825, 18828, 18830, 18831, 18833, 18838, 18840, 18840, 18843, 18860,
    18862, 18869, 18871, 18871, 18873, 18874, 18876, 18877, 19083, 19104, 19308, 19312,
    19315, 19315, 19321, 19321, 19323, 19325, 19510, 19621, 19812, 19812, 19822, 19836,
    19838, 19849, 19972, 19972, 20033, 20034, 20041, 20061, 20068, 20073, 20088, 20129,
    20145, 20145, 20150, 20212, 20214, 20214, 20220, 20220, 20241, 20241, 20283, 20283,
    20406, 20408, 20425, 20431, 20434, 20434, 20437, 20444, 20487, 20488, 21115, 21120,
    21189, 21190, 21196, 21210, 21326, 21326, 21392, 21418, 21563, 21563, 21565, 21568,
    22651, 22651, 22672, 22673, 22676, 22676, 22740, 22745, 22747, 22750, 22752, 22753,
    22843, 22843, 22852, 22852, 22855, 22860, 22862, 22865, 22867, 22870, 22872, 22887,
    23206, 23207, 23243, 23244, 23251, 23264, 23272, 23319, 23451, 23456, 23464, 23469,
    23558, 23558, 23570, 23570, 44803, 44803, 49715, 49715, 205420, 205420, 206381, 206382,
    206386, 206388, 206954, 206954, 208414, 208414, 208689, 208689, 208849, 208849, 208851, 208851,
    209611, 209626, 210195, 210195, 210534, 210534, 211472, 211472, 217287, 217287, 219326, 219326,
    219343, 219343, 219345, 219345, 220915, 220915, 221344, 221344, 225838, 225838, 226772, 226799,
    226801, 226804, 226825, 226832, 226857, 226872, 226881, 226888, 226905, 226912, 226929, 226936,
    226945, 226960, 226969, 226992, 227001, 227024, 227444, 227444, 234819, 234819, 235044, 235044,
    249144, 249144, 249232, 249232, 249234, 249234, 249237, 249237, 249385, 249385, 268484, 268484,
    268873, 268873, 270084, 270084, 271720, 271720, 271903, 271911, 271913, 271922, 271924, 271926,
    271928, 271930, 271932, 271934, 271936, 271938, 271940, 271941, 271945, 271946, 271948, 271951,
    271953, 271957, 271959, 271959, 272059, 272077, 272079, 272081, 272083, 272085, 272087, 272089,
    272091, 272093, 272095, 272108, 272451, 272459, 272461, 272465, 272467, 272481, 272483, 272492,
    272494, 272545, 272548, 272582, 272589, 272589, 272591, 272604, 272606, 272606, 272608, 272609,
    272611, 272611, 272614, 272614, 272617, 272617, 272619, 272619, 272625, 272627, 272630, 272630,
    272634, 272634, 272636, 272637, 272640, 272643, 272647, 272650, 272656, 272657, 272663, 272663,
    272669, 272671, 272677, 272678, 272680, 272686, 272693, 272693, 272698, 272713, 272715, 272797,
    272800, 272825, 272828, 272828, 272830, 272830, 272834, 272835, 272838, 272859, 272957, 272958,
    273324, 273325, 273327, 273334, 273336, 273353, 273355, 273375, 273377, 273436, 273443, 273445,
    273447, 273450, 273457, 273457, 274021, 274024, 274027, 274027, 274176, 274190, 274192, 274215,
    274217, 274241, 274244, 274259, 274417, 274420, 274444, 274445, 274740, 274761, 274968, 274969,
    275437, 275437, 275968, 275977, 275979, 275984, 276199, 276204, 276274, 276274, 278157, 278158,
    278468, 278469, 281685, 281725, 281727, 281733, 284042, 284042, 289303, 289303,
}

-- 海加尔峰和深穴的掉落紫装，排除图纸、兑换物和制造产物。不能按装等推断来源。
-- 仅合并已核对的连续 ID。商人也出售的勇士的护腰（272403）和任务升级成品沿用普通档。
local raidDropIDs = {
    18202, 18204, 266151, 266151, 269027, 269027, 278202, 278224, 278226, 278229, 278236, 278240,
    278247, 278248, 278250, 278251, 278253, 278260, 278263, 278264, 278266, 278275, 278277, 278278,
    278280, 278280, 278294, 278323, 278389, 278390, 278392, 278395, 278405, 278405, 278407, 278414,
    278416, 278422, 278424, 278436, 278438, 278461, 278463, 278464, 278473, 278478, 278480, 278481,
    278486, 278488, 278495, 278511, 278513, 278514, 278519, 278520, 278522, 278522, 278524, 278524,
    278526, 278526, 278537, 278542, 278544, 278547, 278555, 278556, 278607, 278608, 278611, 278611,
    278613, 278616, 278655, 278671, 278678, 278678, 278685, 278685, 278913, 278948, 278951, 278951,
    278956, 278981, 278985, 278992, 279482, 279482, 279484, 279499, 279503, 279503, 279511, 279518,
    280205, 280213, 280573, 280573, 291869, 291869,
}
-- 暂估每次出一枚水晶，另有 90% 概率出一份精华。两项可同时获得，概率无需归一化。
local raidResults = {
    combined = true,
    { itemID = 274030, probability = 90, min = 1, max = 1 },
    { itemID = 20725, probability = 100, min = 1, max = 1 },
}

local function InRanges(ranges, id)
    if not id or id < ranges[1] or id > ranges[#ranges] then return false end
    local low, high = 1, #ranges / 2
    while low <= high do
        local mid = math.floor((low + high) / 2)
        if id < ranges[mid * 2 - 1] then
            high = mid - 1
        elseif id > ranges[mid * 2] then
            low = mid + 1
        else
            return true
        end
    end
    return false
end

local Data = {}

function Data.IsExcluded(itemID)
    return InRanges(excludedIDs, itemID)
end

function Data.DefaultProtected(itemID, bindType)
    -- 龙火护符、晋升印章和任务绑定装备。鬼灵精华已有不可分解标志。
    return itemID == 16309 or itemID == 12344 or bindType == 4
end

local Security = YUI.API.Security
local function PublicTable(value)
    return type(value) == "table" and not Security.IsSecretValue(value) and Security.CanAccessTable(value) ~= false
end

function Data.AllowsTooltip(data)
    if not PublicTable(data) or not PublicTable(data.lines) then return false end
    local blocked = ITEM_DISENCHANT_NOT_DISENCHANTABLE
    for _, line in ipairs(data.lines) do
        if not PublicTable(line) or Security.IsSecretValue(line.leftText) or Security.IsSecretValue(line.rightText) then
            return false
        end
        if blocked and blocked ~= "" and
            ((type(line.leftText) == "string" and line.leftText:find(blocked, 1, true))
            or (type(line.rightText) == "string" and line.rightText:find(blocked, 1, true))) then return false end
    end
    return true
end

function Data.Find(quality, itemClass, level, itemID)
    local byClass = bands[quality]
    local ranges = byClass and byClass[itemClass]
    if not ranges or Data.IsExcluded(itemID) then return end
    if quality == 4 and InRanges(raidDropIDs, itemID) then return raidResults end
    for _, band in ipairs(ranges) do
        if level < band.minLevel then return end
        if level <= band.maxLevel then return band.results end
    end
end

YUI.ProfessionAssistantDisenchantData = Data
