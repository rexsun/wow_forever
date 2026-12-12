local ADDON_NAME = ...
local YUI = _G.YUI
local History = YUI and YUI.TradeHistory
if not (YUI and YUI.IsForever and History) then return end

local function Print(message)
    if YUI.Print then YUI:Print(message) else print(message) end
end

local BATCH_SIZE, SAMPLE_INTERVAL = 12, 8 * 3600
local QUALITY_COLOR = { [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" }
local unpack = unpack or table.unpack

-- Item / ItemSparse from Forever 1.60.1.71309 (zhCN): ID, name, icon, quality, stack limit.
local MATERIALS = {
    { 2770, "铜矿石", 134566, 1, 20 },
    { 2835, "劣质的石头", 135232, 1, 20 },
    { 2840, "铜锭", 133216, 1, 20 },
    { 2771, "锡矿石", 134579, 1, 20 },
    { 2589, "亚麻布", 132889, 1, 20 },
    { 2592, "毛料", 132911, 1, 20 },
    { 4306, "丝绸", 132905, 1, 20 },
    { 4338, "魔纹布", 132892, 1, 20 },
    { 14047, "符文布", 132903, 1, 20 },
    { 118, "初级治疗药水", 134829, 1, 5 },
    { 12363, "奥术水晶", 134135, 2, 20 },
    { 14344, "大块魔光碎片", 132873, 3, 20 },
    { 13463, "梦叶草", 134204, 1, 20 },
    { 7080, "水之精华", 136007, 2, 20 },
}
local EPICS = {
    { 810, "北风", 133048, 4, 1 },
    { 12639, "要塞护手", 132964, 4, 1 },
    { 12640, "狮心头盔", 133138, 4, 1 },
}
local RECIPES = {
    { 13490, "配方：强效石盾药水", 134942, 2, 1 },
    { 13518, "配方：石化合剂", 134942, 2, 1 },
}
local PARTIES = {
    { "远山", "PRIEST", 14 },
    { "松间月", "DRUID", 28 },
    { "雾野 河岸", "HUNTER", 43 },
    { "秋雨 老酒", "WARRIOR", 60 },
    { "归雁", "ROGUE", 55 },
    { "浅海", "SHAMAN", 34 },
}
local LONG_PARTIES = {
    { "星辰落入山海 月光照见归途", "MAGE", 60 },
    { "星河漫步旅人 暮色林间守望", "PALADIN", 53 },
    { "春风拂过原野 远山停靠白云", "WARLOCK", 39 },
}

local function Pick(values)
    return values[math.random(#values)]
end

local function DemoItem(entry)
    local id, name, texture, quality, stackLimit = entry[1], entry[2], entry[3], entry[4], entry[5]
    return {
        id = id, name = name, texture = texture, quality = quality,
        link = ("|c%s|Hitem:%d|h[%s]|h|r"):format(QUALITY_COLOR[quality], id, name),
        count = math.random(1, stackLimit),
    }
end

local function DemoOffer(slots, featured)
    local items = {}
    if slots == 0 then return items end
    local pool = { unpack(MATERIALS) }
    for slot = 1, slots - (featured and 1 or 0) do
        items[slot] = DemoItem(table.remove(pool, math.random(#pool)))
    end
    if featured then table.insert(items, math.random(slots), DemoItem(Pick(featured))) end
    return items
end

local function DemoMoney()
    return math.random(5, 300) * 10000 + math.random(0, 9999)
end

function History:FillDemoRecords()
    local characterKey, character, characterClass = self:GetCurrentCharacter()
    if not (characterKey and character) then
        Print("当前角色资料尚未就绪。")
        return
    end

    local function Record(sentSlots, receivedSlots, sentMoney, receivedMoney, fullCase)
        local party = Pick(fullCase and LONG_PARTIES or PARTIES)
        return {
            character = character, characterKey = characterKey, characterClass = characterClass,
            party = party[1], partyClass = party[2], partyLevel = party[3],
            sent = DemoOffer(sentSlots, fullCase and EPICS),
            received = DemoOffer(receivedSlots, fullCase and RECIPES),
            sentMoney = sentMoney or 0, receivedMoney = receivedMoney or 0,
        }
    end

    local largeMoney = math.random(100001, 999999) * 10000 + math.random(0, 9999)
    local records = {
        Record(6, 6, DemoMoney(), DemoMoney(), true),
        Record(math.random(1, 4), 0),
        Record(0, math.random(1, 4)),
        Record(0, 0, largeMoney),
        Record(0, 0, 0, DemoMoney()),
        Record(math.random(1, 6), 0, 0, DemoMoney()),
        Record(0, math.random(1, 6), DemoMoney()),
        Record(math.random(1, 6), math.random(1, 6)),
    }
    for index = #records + 1, BATCH_SIZE do
        local sentMoney = math.random(0, 1) == 1 and DemoMoney() or 0
        local receivedMoney = math.random(0, 1) == 1 and DemoMoney() or 0
        records[index] = Record(math.random(1, 6), math.random(1, 6), sentMoney, receivedMoney)
    end
    for index = #records, 2, -1 do
        local swap = math.random(index)
        records[index], records[swap] = records[swap], records[index]
    end
    local now = _G.time()
    for index, record in ipairs(records) do
        -- Non-overlapping times within four days stay visible in the seven-calendar-day filter.
        record.at = now - (#records - index) * SAMPLE_INTERVAL - math.random(1, SAMPLE_INTERVAL)
    end

    local total = self:AddDemoRecords(records)
    if not total then
        Print("交易记录测试数据填充失败。")
        return
    end
    if self.Open then self:Open() end
    Print(("已新增 %d 笔临时交易记录，累计 %d 笔。重载后自动清空。"):format(#records, total))
end

-- The suite already routes its shared developer commands through Dev/Clean_Forever.lua.
local product = YUI.GetAddonProductId and YUI:GetAddonProductId(ADDON_NAME, "suite") or YUI.ProductId
if product == "toolbox" then
    local previousSlashHandler = YUI.HandleSlashCommand
    function YUI:HandleSlashCommand(message)
        local command = tostring(message or ""):lower():match("^%s*dev%s+(%S+)%s*$")
        if command == "tradehistory" then
            History:FillDemoRecords()
            return true
        elseif command == "clean" then
            local ok, cleared = pcall(History.ClearRecords, History)
            Print(ok and cleared and "交易记录已清理。" or "交易记录清理失败。")
            return true
        end
        if previousSlashHandler then return previousSlashHandler(self, message) end
        return false
    end
end
