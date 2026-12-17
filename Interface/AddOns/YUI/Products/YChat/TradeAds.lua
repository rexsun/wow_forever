local YUI = _G.YUI
local YChat = YUI and YUI.YChat
if not YChat or not YUI.IsForever then return end

local Adapter, Event = YChat.Adapter, YUI.Event
local System, Unit = YUI.API.System, YUI.API.Unit
local find, remove, insert = string.find, table.remove, table.insert
local Ads = { active = false, enabled = false, inCity = false }
YChat.TradeAds = Ads

-- 无限服 UiMap，依次为暴风城、奥格瑞玛、铁炉堡、雷霆崖、达纳苏斯、幽暗城。
local CITIES = { [1453] = true, [1454] = true, [1455] = true,
    [1456] = true, [1457] = true, [1458] = true }
local CAPACITY, MAX_AGE, PAUSE, LINE_SLOTS = 50, 1800, 600, 128
local offers, bySender, free, lines = {}, {}, {}, {}
local pausedUntil, playerGUID
-- 无限服 1.60.1.71427 ChatChannels。系统 ID 与玩家自行排列的频道序号无关。
local PUBLIC = { [2] = true, [42] = true, [46] = true, [22] = true, [27] = true }
function Ads:IncludesChannel(id, name)
    if type(id) ~= "number" then return false end
    if id > 0 then return id == self.generalID or PUBLIC[id] == true end
    return id == 0 and (name == "大脚世界频道" or name == "大腳世界頻道")
end

-- 仅命中商业结构后检查这些保护词。引用广告询价、评价或提醒他人时放行。
local PROTECTED = { "求", "收个", "收一个", "想买", "找人", "找个", "想要", "有没有", "有人", "谁会",
    "多少", "询价", "问价", "贵不贵", "请问", "吗", "？", "?", "什么", "啥", "是不是", "行不行", "真假",
    "真的假的", "靠谱不", "划算", "分享", "转发", "举报", "骗", "别信", "刚看到", "刚刚看到",
    "怎么", "推荐", "攻略", "我用", "我觉得", "我看", "还是", "哪个", "应该", "选择", "贵了",
    "听说", "他说", "她说", "刚说", "给你看", "引用", "别买" }
local SERVICE = { "全图纸", "代工", "来料", "专业附魔", "附魔工匠", "全套附魔", "附魔全" }
local SLOTS = { "护腕", "双手", "手套", "披风", "鞋", "胸", "盾", "头腿", "副手" }
local WEAPON_ENCHANTS = { "寒冬之力", "灼热", "屠魔", "烈焰", "冰寒" }
local LIST_SLOTS = { "武器", "护腕", "双手", "手套", "披风", "鞋", "胸", "盾", "头腿", "副手", "项链" }
local LIST_SPELLS = { "烈焰", "启示", "恢复", "洞察", "灼热", "屠魔", "冰寒", "寒冬之力" }
local ARCANUM_STATS = { "力量", "耐力", "敏捷", "智力", "精神", "攻速", "躲闪", "法强" }
local ARMOR_TERMS = { "头盔", "腿铠", "护腿", "腿甲", "胸甲", "胸铠" }
local CLOTH = { "魔纹布", "丝绸", "符文布", "亚麻布", "毛料" }
local BUFF_REQUEST = { "给我一个", "给我个", "来各种", "上一下", "加一下", "来个", "给个", "上个",
    "帮加", "加个", "求个", "求加", "求一套", "求各种", "求全套", "求" }
local BUFF_DISCUSSION = { "龙头", "世界", "什么时候", "怎么", "什么用", "什么效果", "还有多久",
    "还剩", "触发", "掉了", "倒计时", "能不能叠", "求教", "求问", "需求", "宏", "插件",
    "刚才", "刚刚", "已经", "监控", "配方", "图标", "法术", "打本", "攻略",
    "给你", "帮你", "给他", "给她", "给别人", "给大家", "给队友", "要不要", "要我", "先去", "我去" }
local BUFF_TAIL = { "谢谢", "多谢", "感谢", "万分感谢", "跪谢", "祝", "好人", "麻烦", "吧", "吗", "呀", "啦", "啊" }

local function HasTerms(text, words, needed)
    for i = 1, #words do
        if find(text, words[i], 1, true) then
            needed = needed - 1
            if needed == 0 then return true end
        end
    end
    return false
end

local function IsProtected(text)
    if HasTerms(text, PROTECTED, 1) then return true end
    local compare = find(text, "对比", 1, true)
    if not compare then return false end
    -- 仅豁免报价清单自己的招揽语，保留在前后另加对比说明的引用。
    local after = compare + #"对比"
    return not (#text >= 96 and find(text, "附魔", 1, true) and find(text, "十字军", 1, true)
        and find(text, "实时报价", 1, true) and find(text, "欢迎对比", 1, true) == compare - #"欢迎"
        and (find(text, "^[%s%p]*$", after) or find(text, "^%s*｜%s*$", after)))
end

local function FindPrice(text, start)
    local _, last = find(text, "%d%s*[gG]", start)
    local _, gold = find(text, "%d%s*金", start)
    return last and gold and math.min(last, gold) or last or gold
end

local function HasThree(text, token)
    local pos = 0
    for i = 1, 3 do
        local _, last = find(text, token, pos + 1, true)
        if not last then return false end
        pos = last
    end
    return true
end

-- 链接元数据已在候选入口排除。团队标记里的数字也不能充当属性。
local function HasNumbers(text, needed)
    local pos = 1
    while needed > 0 do
        local _, last = find(text, "%d+", pos)
        if not last then return false end
        if string.byte(text, last + 1) ~= string.byte("}") then needed = needed - 1 end
        pos = last + 1
    end
    return true
end

local function HasContact(text)
    return find(text, "要的%s*[mM]") or find(text, "要的密", 1, true) or find(text, "要的私聊", 1, true)
end

local function IsClothExchange(text)
    local exchange, last = find(text, "换", 1, true)
    if not exchange or not find(text, "%d%s*格包", last + 1) then return false end
    if not (HasContact(text) or find(text, "要包的来", 1, true)
        or find(text, "要包的组我", 1, true) or find(text, "要包得组我", 1, true)
        or find(text, "人在银行", last + 1, true) or find(text, "人在拍卖行", last + 1, true)) then return false end
    local amount = find(text, "%d%s*组") or find(text, "%d%s*个")
    if not amount or amount >= exchange then return false end
    for i = 1, #CLOTH do
        local cloth = find(text, CLOTH[i], amount, true)
        if cloth and cloth < exchange then return true end
    end
    return false
end

local function IsChestBuyer(text)
    local mail = find(text, "收宝箱", 1, true) and find(text, "邮寄", 1, true) and find(text, "货到回", 1, true)
    if not mail and not find(text, "当面交易", 1, true) then return false end
    local pos = 1
    for i = 1, 3 do
        local last = FindPrice(text, pos)
        if not last then return false end
        if not mail then
            -- 面交要求每个报价都紧接收购对象，避免从普通聊天中拼凑三个价格。
            local _, chest = find(text, "^%s*收%s*[^%d%s%p]-宝箱", last + 1)
            if not chest then return false end
            last = chest
        end
        pos = last + 1
    end
    return true
end

-- 原生链接可能还没有部位前缀和物品等级，只按物品名判断整串装备与秘药。
local function IsArmorCatalogue(text)
    if not HasTerms(text, ARMOR_TERMS, 2) then return false end
    local pos, armor, kits = 1, 0, 0
    while pos <= #text do
        local _, last, label = find(text, "^%s*%[([^%[%]]+)%]%s*", pos)
        if not last then return false end
        if find(label, "秘药$") then
            kits = kits + 1
        elseif HasTerms(label, ARMOR_TERMS, 1) then
            armor = armor + 1
        else
            return false
        end
        pos = last + 1
    end
    return armor >= 4 and kits >= 3
end

local function IsArcanumOffer(text)
    local multiple = HasThree(text, "秘药]")
    if find(text, "头腿", 1, true) then
        local contact = HasContact(text)
        if contact and find(text, "现货", 1, true) then return true end
        if multiple and (find(text, "[fF][mM]") or find(text, "附魔", 1, true))
            and (contact or (find(text, "低价", 1, true) and HasNumbers(text, 3))) then return true end
    end
    if multiple and IsArmorCatalogue(text) then return true end
    -- 无招揽语时只认连续三组“[秘药名]单价”，不能只凭三件物品或三个数字判定。
    local pos, count = 1, 0
    while pos <= #text do
        local _, label = find(text, "^%s*%[[^%[%]]-秘药%]", pos)
        if not label then return false end
        local _, price = find(text, "^%s*[1-9]%d*%s*", label + 1)
        if not price then return false end
        local _, unit = find(text, "^[gG]", price + 1)
        if not unit then _, unit = find(text, "^金", price + 1) end
        local _, tail = find(text, "^[%s,/]*", (unit or price) + 1)
        local _, mark = find(text, "^、", tail + 1)
        if not mark then _, mark = find(text, "^，", tail + 1) end
        pos, count = (mark or tail) + 1, count + 1
    end
    return count >= 3
end

-- 无招揽语时只收纯配方清单。允许表情前缀和团队标记，正文中夹有说明或其他链接则放行。
local function IsBareEnchantList(text)
    if #text < 96 then return false end
    if find(text, "{", 1, true) then
        text = text:gsub("{[rR][tT][1-8]}", ""):gsub("^%s*{[^{}%[%]]+}", "")
    end
    if find(text, "[附魔：", 1, true) then text = text:gsub("%[附魔：", "[附魔:") end
    local pos, count = 1, 0
    local first, second, varied
    while pos <= #text do
        local _, last, slot = find(text, "^%s*%[附魔:%s*附魔([^%s%[%]%-]+)%s*%-%s*[^%[%]]+%]%s*", pos)
        if not last then return false end
        if not first then first = slot
        elseif slot ~= first and not second then second = slot
        elseif slot ~= first and slot ~= second then varied = true end
        pos, count = last + 1, count + 1
    end
    return count >= 5 and varied
end

-- 只认展示名构成的服务清单，保留原文和链接。物品 ID、颜色和团队标记不充当报价。
local function IsEnchantShowcase(text)
    if #text < 64 then return false end
    if find(text, "[附魔", 1, true) then
        -- 分部位轮播时可能只贴一个配方。同时要求属性清单和明确的交易或招揽指引。
        local trade = find(text, "私聊部位", 1, true)
            and (find(text, "交易我", 1, true) or find(text, "放装备", 1, true))
        local pitch = find(text, "开门", 1, true) and find(text, "需要%s*[mM][mM]+%s*$")
        if (trade or pitch) and HasNumbers(text, 4) then return true end
        if not HasThree(text, "[附魔") then return false end
        if find(text, "[mM][mM][mM]%s*$") or find(text, "要的私聊", 1, true) then
            return HasTerms(text, LIST_SLOTS, 2)
        end
        return IsBareEnchantList(text)
    end
    -- 无招揽语的头腿清单要求 BIS 标题、多种属性和至少两件秘药同时出现。
    if not find(text, "^%s*[bB][iI][sS]%s*头腿附魔") then return false end
    local _, first = find(text, "秘药]", 1, true)
    return first and find(text, "秘药]", first + 1, true) and HasTerms(text, ARCANUM_STATS, 6)
        and find(text, "1%%")
end

-- 先用低成本特征筛掉普通发言。聊天中的团队标记不计入属性数值。
local function IsDenseCatalogue(text)
    local profession = find(text, "附魔", 1, true) or find(text, "[fF][mM]")
    local slots = HasTerms(text, LIST_SLOTS, 3)
    if slots then
        if profession and HasContact(text) and HasTerms(text, LIST_SPELLS, 3) then return true end
        if not profession then
            local needed = find(text, "欢迎咨询", 1, true) and 2 or 3
            if not HasTerms(text, LIST_SPELLS, needed) then return false end
        end
    elseif not (profession and (find(text, "图纸齐全", 1, true) or find(text, "全图纸", 1, true))
        and HasTerms(text, WEAPON_ENCHANTS, 1) and FindPrice(text, 1)) then return false end
    return HasNumbers(text, 5)
end

local function AfterComma(text, start)
    local _, last = find(text, "^%s*，%s*", start)
    if not last then _, last = find(text, "^%s*,%s*", start) end
    return last and last + 1
end

local function IsBuffRequest(text)
    if not find(text, "b", 1, true) and not find(text, "B", 1, true) then return false end
    local at, last = find(text, "%f[%a][bB][uU][fF][fF]?%f[%A]")
    if not at then at, last = find(text, "%f[%a][bB][fF]%f[%A]") end
    if not at or at == 1 or HasTerms(text, BUFF_DISCUSSION, 1) then return false end
    -- 请求语和目标必须相邻。后面继续描述物品、职业、技能等对象时放行。
    local before = string.sub(text, math.max(1, at - 24), at - 1)
    local stop = find(before, "%s*强力%s*$") or find(before, "%s*$")
    local request = false
    for i = 1, #BUFF_REQUEST do
        local word = BUFF_REQUEST[i]
        if stop > #word and find(before, word, stop - #word, true) == stop - #word then
            request = true
            break
        end
    end
    -- “给拍点”本身也能表示主动帮忙，须有在前的求助语。
    if not request then
        local verb = stop - #"给拍点"
        if verb < 1 or find(before, "给拍点", verb, true) ~= verb or not find(text, "^%s*求") then return false end
    end
    local _, tail = find(text, "^[%s%p]*", last + 1)
    while tail < #text do
        local _, mark = find(text, "^，", tail + 1)
        if not mark then _, mark = find(text, "^。", tail + 1) end
        if not mark then _, mark = find(text, "^！", tail + 1) end
        if not mark then _, mark = find(text, "^？", tail + 1) end
        if not mark then break end
        _, tail = find(text, "^[%s%p]*", mark + 1)
    end
    if tail == #text then return true end
    for i = 1, #BUFF_TAIL do
        if find(text, BUFF_TAIL[i], tail + 1, true) == tail + 1 then return true end
    end
    -- 分句说明升级用途时还要带致谢，不能只凭后文有“感谢”判断。
    if tail > last then
        local _, finish = find(text, "^打怪升级", tail + 1)
        if not finish then _, finish = find(text, "^去打怪升级", tail + 1) end
        if not finish then _, finish = find(text, "^俺去打怪升级", tail + 1) end
        if finish then
            local thanks = AfterComma(text, finish + 1) or finish + 1
            return find(text, "^%s*感谢", thanks) or find(text, "^%s*万分感谢", thanks)
        end
    end
    return false
end

local function ReadGoldPrice(text, start)
    local _, amount = find(text, "^%s*[1-9]%d*%s*", start)
    if not amount then return end
    local _, price = find(text, "^[gG]", amount + 1)
    if not price then _, price = find(text, "^金", amount + 1) end
    return price
end

-- 价格在前时，必须从行首连到组数和“大水”。只接受独立价签或紧接的售卖用语。
local function IsPriceFirstWater(text)
    local price = ReadGoldPrice(text, 1)
    if not price then return false end
    local _, slash = find(text, "^%s*/", price + 1)
    local _, water = find(text, "^%s*[1-9]%d*%s*组%s*大水", (slash or price) + 1)
    if not water then return false end
    local _, comma = find(text, "^%s*，", water + 1)
    local _, tail = find(text, "^[%s%p]*", (comma or water) + 1)
    local _, portal = find(text, "^开门", tail + 1)
    if portal then
        local amount = ReadGoldPrice(text, portal + 1)
        return amount and (find(text, "^%s*$", amount + 1) or HasTerms(text, LIST_SPELLS, 2))
    end
    local fee = ReadGoldPrice(text, tail + 1)
    if fee then
        return find(text, "^%s*开门了[%s%p]*$", fee + 1) or find(text, "^%s*开门[%s%p]*$", fee + 1)
    end
    return tail == #text or find(text, "^任意组合", tail + 1) ~= nil
        or find(text, "^直接交易", tail + 1) ~= nil or find(text, "^直接组我", tail + 1) ~= nil
end

local function IsWaterOffer(text)
    local first, water = find(text, "大水", 1, true)
    if not water then
        -- 带店名的喊话要求明确卖水，且水和开门分别标价。
        local _, sale = find(text, "卖水", 1, true)
        if not sale then return false end
        local price = FindPrice(text, sale + 1)
        if not price then return false end
        local _, slash = find(text, "^%s*/", price + 1)
        local _, portal = find(text, "^%s*[1-9]%d*%s*组%s*水%s*开门", (slash or price) + 1)
        local fee = portal and ReadGoldPrice(text, portal + 1)
        return fee and (find(text, "^%s*欢迎光临[%s%p]*$", fee + 1)
            or (find(text, "^%s*卖水") and find(text, "^[%s%p]*$", fee + 1)))
    end
    if first > 1 and IsPriceFirstWater(text) then return true end
    local _, portal = find(text, "^%s*开门", water + 1)
    local price = ReadGoldPrice(text, (portal or water) + 1)
    if not price then return false end

    -- 限定为独立价签或分隔符后的服务项，避免把聊天中提到的水价当作叫卖。
    local combined = find(text, "[|/]%s*大水")
    if not (combined or find(text, "^%s*大水") or find(text, "^%s*开门%s*大水")
        or find(text, "^%s*卖%s*大水") or find(text, "^%s*出售%s*大水")) then return false end
    local tail = price + 1
    local _, stacks = find(text, "^%s*%d+%s*组", tail)
    if not stacks then _, stacks = find(text, "^%s*一组", tail) end
    if not stacks then _, stacks = find(text, "^%s*/%s*[1-9]%d*%s*组", tail) end
    if not stacks then _, stacks = find(text, "^%s*/%s*组", tail) end
    if stacks and find(text, "直接交易", stacks + 1, true) and find(text, "开门%s*%d+%s*[gG]", stacks + 1) then
        return true
    end
    -- 合售清单的组数后还能接其他项目，独立报价遇到后续闲聊则放行。
    if combined and stacks then return true end
    return find(text, "^[%s%p]*$", (stacks or price) + 1) ~= nil
end

local COUNT_DIGIT = { ["一"] = true, ["二"] = true, ["两"] = true, ["三"] = true, ["四"] = true,
    ["五"] = true, ["六"] = true, ["七"] = true, ["八"] = true, ["九"] = true }

-- 只对限量练级候选取数量，中文数字按完整汉字识别，避免用字节字符集拆分 UTF-8。
local function HasRemainingCount(text, start)
    local pos = AfterComma(text, start)
    if not pos then return false end
    local amount = text:match("^最后%s*(%S+)%s*个%s*$", pos)
    if not amount then return false end
    if find(amount, "^[1-9]%d*$") or COUNT_DIGIT[amount] then return true end
    local tens, ones = amount:match("^(.-)十(.-)$")
    return tens and (tens == "" or COUNT_DIGIT[tens]) and (ones == "" or COUNT_DIGIT[ones])
end

local function IsPricedEnchant(text, at)
    local start = at + #"附魔"
    local price = ReadGoldPrice(text, AfterComma(text, start) or start)
    if not price then return false end
    if not HasContact(text) then
        -- 限量冲点须独立写出剩余数量，避开“练级做到最后一个”之类的讨论。
        local _, leveling = find(text, "练级", price + 1, true)
        if not leveling or not find(text, "^%s*一次", price + 1)
            or not HasRemainingCount(text, leveling + 1) then return false end
    end
    local spell = text:match("^%s*(%S-)%s*附魔")
    if spell == "十字军" then return true end
    for i = 1, #LIST_SPELLS do
        if spell == LIST_SPELLS[i] then return true end
    end
    return false
end

local function IsEnchantOffer(text)
    local crusader = find(text, "十字军", 1, true)
    if crusader and HasContact(text) and (find(text, "优惠", 1, true) or find(text, "材料有限", 1, true))
        and (find(text, "附魔", 1, true) or find(text, "%f[%a][fF][mM]%f[%A]"))
        and HasTerms(text, SLOTS, 2) and HasNumbers(text, 2) then return true end
    -- 无金价的附魔目录只认长清单，数值按连续数字计，避免单个三位数凑满三项。
    if #text >= 96 and crusader then
        if (find(text, "^%s*附魔各个部位") or find(text, "^%s*附魔各部位"))
            and (find(text, "人在", 1, true) or HasContact(text))
            and HasTerms(text, LIST_SPELLS, 2) and HasThree(text, "/") and HasNumbers(text, 3) then return true end
        if (find(text, "武器%s*[-:]") or find(text, "武器%s*："))
            and HasTerms(text, WEAPON_ENCHANTS, 2) and HasTerms(text, SLOTS, 3)
            and HasNumbers(text, 3) then return true end
        if IsDenseCatalogue(text) then return true end
    end
    local fiery = find(text, "灼热", 1, true)
    local spells = fiery and crusader
    -- 省略“附魔”和“十字军”的价目表须同时含“十字+数字”、灼热、至少两处价格和三个部位。
    local abbreviated = not spells and not find(text, "附魔", 1, true)
    if abbreviated and not (fiery and find(text, "十字%s*%d")) then return false end
    local service = not abbreviated and HasTerms(text, SERVICE, 1)
    local price = FindPrice(text, 1)
    local prices = price and FindPrice(text, price + 1)
    if prices and (service or (spells and HasThree(text, "/"))) then return true end
    if prices and ReadGoldPrice(text, 1) == price and find(text, "^%s*附魔", price + 1)
        and find(text, "^%s*附魔", prices + 1) and HasContact(text) then return true end
    if not service and not prices then return false end
    return HasTerms(text, SLOTS, 3) and (prices ~= nil or HasThree(text, "/"))
end

-- 混合专业只取链接显示名，单价须紧接附魔标签或“随缘”，避免把否定和讨论当成招揽。
local function IsCraftOffer(text)
    local _, craft = find(text, "^%s*%[锻造[^%[%]]+%]")
    local service = craft and find(text, "代工", craft + 1, true)
    if not service then return false end
    local _, label = find(text, "[附魔]", service + #"代工", true)
    if not label then return false end
    local _, casual = find(text, "^%s*随缘", label + 1)
    if not casual and not find(text, "逃税", craft + 1, true) then return false end
    local start = (casual or label) + 1
    return find(text, "^%s*十字军%s*[1-9]%d*%s*[gG]?%s*$", AfterComma(text, start) or start)
end

local function IsTradeOffer(text, linked)
    if not linked and find(text, "水", 1, true) and IsWaterOffer(text) then return true end
    if #text < 21 then return false end
    local bags = find(text, "格包", 1, true)
    local arcanum = find(text, "秘药]", 1, true)
    if linked then
        -- 普通任务、装备链接直接放行。仅对可能的服务清单取可见文本，快照仍保存原文。
        if not ((bags and find(text, "换", 1, true))
            or (arcanum and (find(text, "头腿", 1, true) or HasThree(text, "秘药]")))
            or find(text, "[附魔", 1, true)) then return false end
        if find(text, "|T", 1, true) then text = text:gsub("|T[^|]*|t", "") end
        if find(text, "|c", 1, true) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x|H[^|]*|h(%b[])|h|r", "%1")
        end
        if find(text, "|H", 1, true) then text = text:gsub("|H[^|]*|h(%b[])|h", "%1") end
        if find(text, "|H", 1, true) then return false end
    end
    if bags and IsClothExchange(text) then return true end
    if arcanum and IsArcanumOffer(text) then return true end
    if not linked and find(text, "宝箱", 1, true) and IsChestBuyer(text) then return true end
    local enchant = find(text, "附魔", 1, true)
    if not enchant and not find(text, "十字", 1, true) then return false end
    if enchant and find(text, "[锻造", 1, true) and IsCraftOffer(text) then return true end
    if not linked and enchant and #text <= 64 and IsPricedEnchant(text, enchant) then return true end
    if enchant and IsEnchantShowcase(text) then return true end
    if linked and not (find(text, "[附魔", 1, true) and HasThree(text, "/")) then return false end
    return IsEnchantOffer(text)
end

local function ReleaseLast()
    local offer = remove(offers)
    bySender[offer.sender] = nil
    offer.sender, offer.guid, offer.text, offer.time, offer.count = nil, nil, nil, nil, nil
    free[#free + 1] = offer
end

-- 只在窗口打开期间订阅。换快照或关闭时取消尚未送达的提示。
function Ads:WatchRecent(callback)
    self.onRecentChanged, self.pendingRecent = callback, nil
end

-- 顺序按最后一次出现时间排列。只保留每位玩家的最新一条，满额复用最旧的槽。
local function Remember(sender, guid, text, now, offer)
    if not offer then
        if #offers == CAPACITY then ReleaseLast() end
        offer = remove(free)
        offer.sender, offer.count = sender, 0
        bySender[sender] = offer
    elseif offer ~= offers[1] then
        for i = 2, #offers do
            if offers[i] == offer then remove(offers, i) break end
        end
    end
    if offer ~= offers[1] then insert(offers, 1, offer) end
    if offer.time and now - offer.time >= MAX_AGE then offer.count = 0 end
    local changed = offer.text ~= text or offer.count == 0
    offer.guid, offer.text, offer.time, offer.count = guid, text, now, offer.count + 1
    -- 复用消息队列的下一次处理。过滤器中不调用界面，也不将广告写入历史队列。
    if changed and Ads.onRecentChanged and not Ads.pendingRecent
        and Adapter:SetMessageDeferredDriverEnabled(true) then
        Ads.pendingRecent = Ads.onRecentChanged
    end
end

-- 每段原文只查同文的发送者。环形槽复用，不拼接 GUID 和正文，不扫描整个缓存。
local REPEAT_SECONDS, MIN_REPEAT_BYTES = 30, 18
local repeats, byText, cursor = {}, {}, 0
local byte, sub, min = string.byte, string.sub, math.min

-- 仅整句精确重复才折叠。先查长度的约数和边界字节，命中候选才取子串。
local function RepeatedPhrase(text, length)
    if length < 18 then return end
    local first, last = byte(text, 1), byte(text, length)
    for size = 1, min(96, length / 3) do
        if length % size == 0 and byte(text, size) == last
            and byte(text, size + 1) == first and byte(text, size * 2 + 1) == first then
            local part = sub(text, 1, size)
            if part:rep(length / size) == text then
                -- 按最短周期判断，防止把连续的“哈”、数字和表情凑成短语。
                if size >= 6 and find(part, "[%a\228-\233]") then return part end
                return
            end
        end
    end
end

local function CompactText(text)
    local length = #text
    if length < 7 or find(text, "|", 1, true) or find(text, "{", 1, true) or find(text, "[", 1, true) then return end
    local phrase = RepeatedPhrase(text, length)
    -- 空格可能随每份短语一起复制，也可能只出现在整条消息两端。
    if byte(text, 1) == 32 or byte(text, length) == 32 then
        local raw = phrase or text
        local left, right = find(raw, "[^ ]"), #raw
        if not left then return end
        while byte(raw, right) == 32 do right = right - 1 end
        text = sub(raw, left, right)
        phrase = phrase and text or RepeatedPhrase(text, #text)
    end
    text = phrase or text
    length = #text
    if length < 7 then return phrase end

    -- 保留数字和表情。中文按完整的三个字节比较，不截断 UTF-8 字符。
    local last, width = byte(text, length), 1
    if last >= 128 then
        if length < 18 or last > 0xBF then return phrase end
        local lead, middle = byte(text, length - 2, length - 1)
        if lead == 0xEF then
            if middle == 0xBC and last >= 0x90 and last <= 0x99 then return phrase end
        elseif lead < 0xE3 or lead > 0xE9 then
            if lead ~= 0xE2 or middle ~= 0x80 then return phrase end
        end
        width = 3
    elseif last <= 32 or last == 127 or (last >= 48 and last <= 57) then
        return phrase
    end
    if byte(text, length - width) ~= last or byte(text, length - 5 * width) ~= last then return phrase end
    local pos = length - width
    if width == 1 then
        while pos > 0 and byte(text, pos) == last do pos = pos - 1 end
    else
        local suffix = sub(text, pos + 1)
        while pos >= width and find(text, suffix, pos - width + 1, true) == pos - width + 1 do
            pos = pos - width
        end
    end
    if pos == 0 or length - pos < 6 * width then return phrase end
    return sub(text, 1, pos + 3 * width)
end

-- 只裁掉完整副本，不拆分或重建链接。比较时包含颜色、全部参数和可见名称。
local function CompactRepeatedLinks(text, firstH)
    local second = find(text, "|H", firstH + 2, true)
    if not second or not find(text, "|H", second + 2, true) or find(text, "{", 1, true) then return end
    local start = find(text, "|", 1, true)
    local _, last, kind, label = find(text, "^|H(%a+):%d[%d:%-]*|h()%b[]|h", firstH)
    if not last or (kind ~= "quest" and kind ~= "item") or find(text, "|", label, true) ~= last - 1 then return end
    if start ~= firstH then
        if start + 10 ~= firstH or not find(text, "^|c%x%x%x%x%x%x%x%x", start)
            or not find(text, "^|r", last + 1) then return end
        last = last + 2
    end
    if kind == "quest" then
        local token, pos, count = sub(text, start, last), last, 1
        while true do
            local nextPos = find(text, "%S", pos + 1)
            if not nextPos or find(text, token, nextPos, true) ~= nextPos then break end
            pos, count = nextPos + #token - 1, count + 1
        end
        if count >= 3 and not find(text, "|", pos + 1, true) then
            return sub(text, 1, last) .. sub(text, pos + 1)
        end
        return
    end
    -- 带报价的求购须整句完全重复，变价、混贴和截断的尾句都保留。
    if not (find(text, "^%s*%d+%s*[gG]%s*收") or find(text, "^%s*%d+%s*金%s*收")) then return end
    local left = find(text, "%S")
    local size, length = second - firstH, #text - left + 1
    if length < 3 * size or length % size ~= 0 or left + size <= last then return end
    local part = sub(text, left, left + size - 1)
    if not find(part, "|", last - left + 2, true) and part:rep(length / size) == sub(text, left) then
        return sub(text, 1, left + size - 1)
    end
end

local function ClearEntry(entry)
    if entry.newer then
        entry.newer.older = entry.older
    elseif entry.text then
        byText[entry.text] = entry.older
    end
    if entry.older then entry.older.newer = entry.newer end
    entry.text, entry.guid, entry.older, entry.newer, entry.history = nil, nil, nil, nil, nil
    for frame in pairs(entry.times) do
        entry.times[frame], entry.ids[frame], entry.sources[frame] = nil, nil, nil
    end
end

local function RepeatEntry(text, guid)
    local entry = byText[text]
    while entry do
        if entry.guid == guid then return entry end
        entry = entry.older
    end
    cursor = cursor % LINE_SLOTS + 1
    entry = repeats[cursor]
    ClearEntry(entry)
    entry.text, entry.guid, entry.older = text, guid, byText[text]
    if entry.older then entry.older.newer = entry end
    byText[text] = entry
    return entry
end

local function ClearDecisions()
    for i = 1, #lines do
        local line = lines[i]
        line.id, line.entry, line.compact, line.original, line.author = nil, nil, nil, nil, nil
    end
    for i = 1, #repeats do ClearEntry(repeats[i]) end
    cursor = 0
end

local function WithinWindow(now, first)
    return first and now >= first and now - first < REPEAT_SECONDS
end

-- 每条消息只分类一次。历史共用一次判定，各聊天窗单独保留第一条可见消息。
local function Classify(line, text, sender, guid)
    line.blocked, line.entry, line.skipHistory = false, nil, false
    line.compact, line.original, line.author = nil, nil, nil
    local linked = find(text, "|H", 1, true)
    if not linked and Ads.filterBuffRequests and IsBuffRequest(text) then
        line.blocked = true
        return
    end
    if Ads.enabled and (not pausedUntil or Ads:MinutesLeft() == 0) then
        -- 复用近期广告中相同发送者、相同原文的结论。换内容立即重新判定。
        local last = bySender[sender]
        if (last and last.text == text) or (IsTradeOffer(text, linked) and not IsProtected(text)) then
            local now = System.GetServerTime()
            if not now then return end
            Remember(sender, guid, text, now, last)
            line.blocked = true
            if YChat.Stats then YChat.Stats:Increment("safeMessageAdsBlocked") end
            return
        end
    end
    if not Ads.mergeRepeats then return end
    local compact
    if linked then compact = CompactRepeatedLinks(text, linked) else compact = CompactText(text) end
    if compact then line.compact, line.original, line.author = compact, text, guid end
    if #text < MIN_REPEAT_BYTES then return end
    local now = System.GetServerTime()
    if not now then return end
    local entry = RepeatEntry(text, guid)
    line.entry, line.time = entry, now
    line.skipHistory = WithinWindow(now, entry.history)
    if not line.skipHistory then entry.history = now end
end

function Ads:Filter(text, sender, lineID, guid, frame, event, zoneID, baseName)
    if #text < 5 or #text > 1024 or not playerGUID or type(guid) ~= "string" or guid == playerGUID then
        return false
    end
    local line = lines[lineID % LINE_SLOTS + 1]
    if line.id ~= lineID then
        if not find(guid, "^Player%-") or find(text, "|K", 1, true)
            or sender == "" or find(sender, "[%c|%[%]]") then return false end
        Classify(line, text, sender, guid)
        line.id = lineID
    end
    local entry, compact = line.entry, line.compact
    if not entry and not compact then return line.blocked end
    if compact and (line.original ~= text or line.author ~= guid) then return false end
    if not Adapter:IsExplicitlySafeValue(frame)
        or not frame or not Adapter:IsTrustedSupportedFrame(frame) then return false, line.skipHistory end
    if not entry then return false, false, compact end
    if entry.text ~= text or entry.guid ~= guid then return false, line.skipHistory end
    local source = event == "CHAT_MSG_CHANNEL" and (zoneID > 0 and zoneID or baseName)
    if WithinWindow(line.time, entry.times[frame]) then
        local previous = entry.sources[frame]
        if not previous or previous == source or Adapter:ReceivesCityChannel(frame, previous) then
            return entry.ids[frame] ~= lineID, line.skipHistory, compact
        end
    end
    entry.times[frame], entry.ids[frame], entry.sources[frame] = line.time, lineID, source
    return false, line.skipHistory, compact
end

function Ads:Recent()
    local now, count = System.GetServerTime(), 0
    while #offers > 0 and (not now or now - offers[#offers].time >= MAX_AGE) do
        ReleaseLast()
    end
    for i = 1, #offers do count = count + offers[i].count end
    return offers, count
end

function Ads:MinutesLeft()
    if not pausedUntil then return 0 end
    local now = System.GetServerTime()
    if now and now < pausedUntil then return math.ceil((pausedUntil - now) / 60) end
    pausedUntil = nil
    return 0
end

function Ads:TogglePause()
    if not self.enabled or not self.inCity then return end
    local now = System.GetServerTime()
    if not now then return end
    if pausedUntil and now < pausedUntil then
        pausedUntil = nil
    else
        pausedUntil = now + PAUSE
    end
end

local function UpdateLocation(self)
    local wasPaused = pausedUntil ~= nil
    local mapID, generalID, missingMap = Adapter:ReadTradeAdContext()
    local guid = Unit.UnitGUID("player")
    playerGUID = Adapter:IsExplicitlySafeValue(guid) and type(guid) == "string" and guid ~= "" and guid or nil
    if self.mapID ~= mapID or self.generalID ~= generalID then ClearDecisions() end
    self.mapID, self.inCity, self.generalID = mapID, CITIES[mapID] == true, generalID
    if not self.inCity then pausedUntil = nil end
    if wasPaused and not pausedUntil and YChat.CopyViewer then
        YChat.CopyViewer:RefreshAdButtons()
    end
    return missingMap or (self.inCity and (not generalID or not playerGUID))
end

-- 复用聊天队列的帧回调。区域事件合并，切回副本或读到完整信息立即停止。
function Ads:RefreshLocation()
    if not UpdateLocation(self) then
        self.locationRetries = nil
    elseif not self.locationRetries and Adapter:SetMessageDeferredDriverEnabled(true) then
        self.locationRetries = 2
    end
end

function Ads:RetryLocation()
    local remaining = self.locationRetries - 1
    self.locationRetries = nil
    if UpdateLocation(self) and remaining > 0 then self.locationRetries = remaining end
end

function Ads:Configure(config, reason)
    local available = config and Event ~= nil and Unit ~= nil and type(Unit.UnitGUID) == "function"
        and System ~= nil and type(System.GetServerTime) == "function"
        and type(Adapter.ReadTradeAdContext) == "function"
    local enabled = available and config.smartAds == true or false
    local buff = available and config.filterBuffRequests == true or false
    local merge = available and config.mergeRepeats == true or false
    local active = enabled or buff or merge
    local changed = self.enabled ~= enabled
    if not enabled or reason == "profile-changed" then
        pausedUntil = nil
        self:WatchRecent(nil)
        while #offers > 0 do ReleaseLast() end
    end
    if changed or buff ~= self.filterBuffRequests or merge ~= self.mergeRepeats or reason == "profile-changed" then
        ClearDecisions()
    end
    self.enabled, self.filterBuffRequests, self.mergeRepeats = enabled, buff, merge
    if enabled and changed then
        for i = #free + 1, CAPACITY do free[i] = {} end
    end
    if merge then
        for i = #repeats + 1, LINE_SLOTS do repeats[i] = { times = {}, ids = {}, sources = {} } end
    end
    if self.active ~= active then
        self.active = active
        if active then
            for i = #lines + 1, LINE_SLOTS do lines[i] = {} end
            Event:On("PLAYER_ENTERING_WORLD", "RefreshLocation", self)
            Event:On("ZONE_CHANGED_NEW_AREA", "RefreshLocation", self)
            Event:On("ZONE_CHANGED", "RefreshLocation", self)
            Event:On("ZONE_CHANGED_INDOORS", "RefreshLocation", self)
        else
            playerGUID, self.mapID, self.generalID, self.inCity = nil, nil, nil, false
            self.locationRetries = nil
            Event:OffOwner(self)
        end
    end
    if active then self:RefreshLocation() end
    if (changed or reason == "profile-changed") and YChat.CopyViewer then
        YChat.CopyViewer:OnAdFilterChanged()
    end
end
