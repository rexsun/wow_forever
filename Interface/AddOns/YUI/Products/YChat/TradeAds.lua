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
-- 无限服 ChatChannels。系统 ID 与玩家自行排列的频道序号无关。
local PUBLIC = { [2] = true, [42] = true, [46] = true, [22] = true, [27] = true }
local LOOKING_FOR_GROUP = 26
function Ads:IncludesChannel(id, name)
    if type(id) ~= "number" then return false end
    if id == LOOKING_FOR_GROUP then return self.enabled or self.mergeRepeats end
    if id > 0 then return id == self.generalID or PUBLIC[id] == true end
    return id == 0 and (name == "大脚世界频道" or name == "大腳世界頻道")
end

local BUFF_REQUEST = { "给我一个", "给我个", "来各种", "上一下", "加一下", "来个", "给个", "上个",
    "帮加", "加个", "求个", "求加", "求一套", "求各种", "求全套", "求" }
local BUFF_DISCUSSION = { "龙头", "世界", "什么时候", "怎么", "什么用", "什么效果", "还有多久",
    "还剩", "触发", "掉了", "倒计时", "能不能叠", "求教", "求问", "需求", "宏", "插件",
    "刚才", "刚刚", "已经", "监控", "配方", "图标", "法术", "打本", "攻略",
    "给你", "帮你", "给他", "给她", "给别人", "给大家", "给队友", "要不要", "要我", "先去", "我去" }
local BUFF_TAIL = { "谢谢", "多谢", "感谢", "万分感谢", "跪谢", "祝", "好人", "麻烦", "吧", "吗", "呀", "啦", "啊" }

-- 只对候选正文计分。各组信号有上限，同一词重复出现不重复累加。
local AD_THRESHOLD, MAX_SCORE = 9, 15
local min, max = math.min, math.max
local SERVICE = { "代工", "包工", "包料", "全包", "安装", "可代", "代放", "来料" }
local SALES = { "出售", "卖水", "现货", "特价", "平价", "优惠", "管饱", "欢迎光临", "价目", "报价",
    "低价", "价格", "齐全", "专场" }
local CONTACT = { "私聊", "私M", "私密", "需要", "要的", "老板", "咨询", "直接组", "滴滴" }
local DELIVERY = { "交易", "银行", "拍卖行", "邮寄", "货到", "邮件", "回款", "当面", "都能收" }
local SPELLS = { "十字军", "灼热", "烈焰", "洞察", "启示", "恢复", "冰寒", "屠魔", "寒冬之力" }
local SLOTS = { "手套", "双手", "单手", "武器", "护腕", "手腕", "盾", "胸", "鞋", "腕【", "靴",
    "披风", "项链", "副手", "头腿" }
local STATS = { "法伤", "法强", "治疗", "剥皮", "移速", "攻速", "躲闪", "属性", "敏", "智", "力", "耐", "防", "精" }
local CRAFTS = { "铸剑", "铸斧", "铸锤", "锻造", "制皮", "裁缝", "工程学", "炼金", "珠宝加工" }
local ARMOR = { "狮心头", "要塞手", "魔化瑟银", "荣耀腿", "殉道者腿", "坚定头盔" }
local FITTINGS = { "盾刺", "马刺", "武器链" }
local CLOTH = { "符文布", "亚麻布", "魔纹布", "丝绸", "毛料" }
local METALS = { "恒金", "瑟银", "秘银", "强化钢", "精铁" }
local REQUEST = { "哪一个", "哪种好", "哪款好", "哪件好", "真的假的",
    "如何选", "该选", "更适合", "如何搭配", "有区别", "值不值", "有没有", "有无", "找人",
    "找个", "谁会", "谁能", "谁可以", "想买", "想要", "帮我", "帮忙", "请教", "帮朋友", "多少", "哪里",
    "咋样", "咋选", "在哪", "要不要", "能不能", "哪打", "请问", "贵不贵", "亏不亏", "赚不赚", "靠谱不", "什么", "啥", "划算", "行不行", "是不是", "询价", "问价" }
local DISCUSSION = { "分享", "推荐", "听说", "听人说", "上次", "上周", "行情", "看到", "昨天", "刚刚", "别人",
    "他在", "师说", "刚说", "团长", "转发", "记录", "配装", "我选", "我的", "我这", "我出", "我们",
    "准备", "区别", "材料我", "太贵", "有点贵", "别", "骗", "举报", "怎么", "应该", "不会", "真假",
    "他说", "她说", "引用", "转述", "我用", "觉得", "刷屏了", "太黑了", "亏了", "赚了", "才对吧", "我看", "我买", "后来", "比一下", "给大家看",
    "给你看", "刚买", "我收", "没学", "没做", "换了", "没买", "提醒", "讨论", "太高", "变了",
    "对比完", "仅供参考", "清仓记录", "对比一下", "我练级", "选了这个", "攻略", "还是", "选择" }
local GROUP = { "公会", "招募", "来T", "来奶", "进本", "起拍", "全需", "地板", "ROLL团" }
local CARRY_REQUEST = { "谁带", "有带", "能带", "带我", "带带", "朋友", "一起", "自强", "队", "组我",
    "组下", "组个", "来人", "来个", "来输出", "来DPS", "来dps", "缺", "还差", "=", "互助", "免费" }
local MATERIAL_PRICE = "自带材料%s*%d+%s*[gG]%s*/%s*位"
local ENCHANT_PITCH = "有人要[fF][mM]?吗%s*(" .. MATERIAL_PRICE .. ")"
local ENCHANT_CHAT = { "广告", "好贵", "谁有", "有现货的", "没现货", "没有现货" }

-- 按首字建立保护词索引。三个 UTF-8 字节合成整数，不在聊天回调截取字符串。
local byte = string.byte
local function HeadKey(text, pos)
    local a, b, c = byte(text, pos, pos + 2)
    return a * 65536 + b * 256 + c
end

local contextTerms = {}
local function IndexTerms(words, penalty)
    for i = 1, #words do
        local word = words[i]
        local key = HeadKey(word, 1)
        local bucket = contextTerms[key]
        if not bucket then
            bucket = {}
            contextTerms[key] = bucket
        end
        bucket[#bucket + 1] = word
        bucket[#bucket + 1] = penalty
    end
end
IndexTerms(REQUEST, 10)
IndexTerms(DISCUSSION, 9)
IndexTerms(GROUP, 8)

-- “告别启示”等附魔宣传只豁免当前这个“别”，同句其余警告照常检查。
local function IsEnchantFarewell(text, pos)
    if pos <= #"告" or not find(text, "^告别", pos - #"告")
        or not find(text, "附魔", 1, true) or not find(text, "代工", 1, true) then return false end
    local start = pos + #"别"
    for i = 1, #SPELLS do
        if find(text, SPELLS[i], start, true) == start then return true end
    end
    return false
end

-- 当前三组词都以汉字或 R 开头。任一扣分都使上限低于拦截线，遇到首个完整词即可停止。
local function ContextPenalty(text)
    local pos = 1
    while pos <= #text - 2 do
        pos = find(text, "[\228-\233R]", pos)
        if not pos or pos > #text - 2 then return end
        local bucket = contextTerms[HeadKey(text, pos)]
        if bucket then
            for i = 1, #bucket, 2 do
                local word = bucket[i]
                if find(text, word, pos, true) == pos
                    and not (word == "别" and IsEnchantFarewell(text, pos)) then return bucket[i + 1] end
            end
        end
        pos = pos + 1
    end
end

local function Has(text, word)
    return find(text, word, 1, true)
end

local function TermCount(text, words, cap)
    local n = 0
    for i = 1, #words do
        if find(text, words[i], 1, true) then
            n = n + 1
            if n == cap then break end
        end
    end
    return n
end

local function Occurrences(text, word, cap)
    local pos = 1
    for i = 1, cap do
        local _, last = find(text, word, pos, true)
        if not last then return i - 1 end
        pos = last + 1
    end
    return cap
end

local function CountPrices(text)
    local n, gold, pos = 0, 0, 1
    -- 没有金币单位时只需区分 0、1、2、3、4 至 6、7 组以上。
    local money = Has(text, "g") or Has(text, "G") or Has(text, "金")
    local limit = money and 16 or 7
    while n < limit do
        local _, last = find(text, "%d+", pos)
        if not last then break end
        n, pos = n + 1, last + 1
        if money and gold < 3 and (find(text, "^%s*[gG]%f[%A]", pos) or find(text, "^%s*金", pos)) then
            gold = gold + 1
        end
    end
    return n, gold
end

-- 只在明确要求先放装备再付款时核对数值清单，同种属性反复出现仅算一项。
local NUMBERED_STATS = { "%d%s*防等", "%d%s*治疗", "%d%s*法强", "%d%s*法伤", "%d%s*力量",
    "%d%s*敏捷", "%d%s*智力", "%d%s*耐力", "%d%s*精神", "%d%s*攻速" }
local function HasEnchantPayment(text)
    local _, last = find(text, "先放装备%s*再放%s*")
    if not last then return false end
    local _, qualifier = find(text, "^对应的%s*", last + 1)
    local pos = (qualifier or last) + 1
    if not (find(text, "^[gG]%f[%A]", pos) or find(text, "^金币", pos)) then return false end
    local count = 0
    for i = 1, #NUMBERED_STATS do
        if find(text, NUMBERED_STATS[i]) then
            count = count + 1
            if count == 3 then return true end
        end
    end
    return false
end

-- 只在识别附魔清单时排除买家贴出的需求、缺货说明和价格评价。
local function IsEnchantOfferContext(text)
    if find(text, "^%s*买") or (find(text, "^%s*找") and not find(text, "^%s*找我")) then return false end
    return TermCount(text, ENCHANT_CHAT, 1) == 0 and TermCount(text, CARRY_REQUEST, 1) == 0
end

local function CataloguePoints(text, numbers, gold, craft)
    local names = TermCount(text, SPELLS, 3)
    local points = 0
    if names >= 2 and gold >= 2 then points = points + 6 end
    if names >= 3 and numbers >= 4 then points = points + 1 end
    -- “付魔”只在有报价的代工语境下识别。“密钥”只在头部附魔的专注秘药语境下计分。
    local enchant = Has(text, "附魔")
    if enchant or Has(text, "赋魔") or Has(text, "FM") or Has(text, "fm")
        or (craft and gold > 0 and Has(text, "付魔")) then
        points = points + 2
        if enchant and numbers >= 3 and Has(text, "先放装备") and HasEnchantPayment(text) then points = points + 4 end
        if gold > 0 then
            points = points + 1
            if names > 0 then points = points + 3 end
            if Has(text, "一次") then points = points + 1 end
            if Has(text, "自带材料") and find(text, MATERIAL_PRICE) then points = points + 5 end
        end
        if Has(text, "欢迎私聊") and (Has(text, "都会") or Has(text, "全会")) then points = points + 5 end
        if Has(text, "有限") or Has(text, "专业") then points = points + 3 end
        -- 要求三项属性各自带数值，等级等无关数字不算。
        if gold == 0 and numbers >= 3 and Has(text, "头腿") and Has(text, "现货")
            and find(text, "%d%%%s*急速") and find(text, "%d%%%s*躲闪")
            and (find(text, "%d%%?%s*法伤") or find(text, "%d%%?%s*法强") or find(text, "%d%%?%s*治疗"))
            and IsEnchantOfferContext(text) then
            points = points + 1
        end
        if numbers > 0 and (Has(text, "头部") or Has(text, "头腿"))
            and (Has(text, "法强") or Has(text, "法伤"))
            and TermCount(text, CONTACT, 1) > 0 and not Has(text, "需要的材料") then
            -- 正字已由下方的秘药清单计 2 分，不对同一件商品重复加分。
            if Has(text, "专注秘药") then points = points + 3
            elseif Has(text, "专注密钥") then points = points + 5 end
        end
        if craft then
            if names > 0 and numbers > 0 then points = points + 3 end
            if Has(text, "全图纸") then points = points + 2 end
            if gold > 0 and Has(text, "免费") then points = points + 2 end
        end
    end
    if Has(text, "头腿") then points = points + 2 end
    if Has(text, "秘药") then
        local kits = Occurrences(text, "秘药", 3)
        points = points + kits * 2
        -- 双份秘药只给独立的招揽短句加分。单件、混售装备、仅展示链接都不补分。
        if kits == 2 and find(text, "^%s*%[[^%[%]]+秘药%]%s*%[[^%[%]]+秘药%]%s*要的%s*[mM][mM]+%s*$") then
            points = points + 2
        elseif kits == 3 then
            if numbers >= 3 then points = points + 3 end
            if Occurrences(text, "[", 6) == 6 then points = points + 1 end
        end
    end
    if #text >= 36 then
        points = points + names + max(0, TermCount(text, SLOTS, 4) - 1)
            + max(0, TermCount(text, STATS, 4) - 2)
        if Occurrences(text, "/", 3) == 3 then points = points + 2 end
        if Occurrences(text, "[", 4) == 4 then points = points + 2 end
        if Occurrences(text, "【", 3) == 3 then points = points + 2 end
    end
    return points
end

local sub = string.sub
-- 完整重复至少三次时，每个周期的开头都能匹配前三字节，短周期也成立。仍核对最短周期和全文。
local function RepeatedPhrase(text, length)
    if length < 18 then return end
    local prefix = sub(text, 1, 3)
    local limit = min(96, (length + 1) / 3) + 1
    local pos = find(text, prefix, 2, true)
    while pos and pos <= limit do
        local size = pos - 1
        if length % size == 0 and byte(text, size) == byte(text, length) then
            local part = sub(text, 1, size)
            if part:rep(length / size) == text then
                if size >= 6 and find(part, "[%a\228-\233]") then return part end
                return
            end
        elseif (length + 1) % size == 0 and byte(text, size) == 32 then
            -- 末段没有分隔空格时只补这一个字节做整句校验。改价、说明和截断均不折叠。
            local part = sub(text, 1, size)
            if part:rep((length + 1) / size) == text .. " " then
                if size >= 7 and find(part, "[%a\228-\233]") then return sub(part, 1, size - 1) end
                return
            end
        end
        pos = find(text, prefix, pos + 1, true)
    end
end

-- 只看主动带人或招揽私聊的双项清单，排除找人带和普通组队。
local function IsCarryOffer(text)
    if not (find(text, "^%s*带%s*法师") or find(text, "^%s*带做") or find(text, "^%s*带%s*大水")
        or find(text, "^%s*带%s*【大水】") or find(text, "^%s*带%s*萨特弓")
        or find(text, "的%s*[mM]+%f[%A]") or Has(text, "需要的私聊")) then return false end
    return TermCount(text, CARRY_REQUEST, 1) == 0
end

-- 只给短促的在线叫卖补分，不能把讨论中多次提到“卖水”当成三次招揽。
local function IsWaterPitch(text)
    if #text > 96 then return false end
    local _, last = find(text, "^%s*厨子%s*在线烹饪")
    if not last then _, last = find(text, "^%s*法师%s*在线") end
    if not last then return false end
    local tail = sub(text, last + 1):gsub("、", ""):gsub("，", ""):gsub("～", ""):gsub("[%s,~!]", "")
    return tail == "卖水卖水卖水"
end

local function OfferPoints(text)
    local n, gold = CountPrices(text)
    local points = gold + max(0, gold - 1)
    if n >= 4 then points = points + 1 end
    if n >= 7 then points = points + 1 end
    if #text <= 20 and gold == 1 and (find(text, "%d%s*[gG]%s*$") or find(text, "%d%s*金%s*$")) then
        points = points + 4
    end
    if Has(text, "水") and not Has(text, "水晶") then
        points = points + 2
        if Has(text, "大水") then
            points = points + 2
            if Has(text, "萨特弓") and IsCarryOffer(text) then points = points + 5 end
            -- 省略金币单位时要求两项都标价，且以赠送智力收尾。
            if n == 2 and gold == 0 and find(text, "^%s*大水%s*[1-9]%d*%s*开门%s*[1-9]%d*%s*送智力%s*$") then
                points = points + 3
            end
            if gold > 0 then
                if Has(text, "组") then points = points + 2 end
                if Has(text, "卖") or Has(text, "出售") then points = points + 2 end
            end
        elseif Has(text, "在线") and Has(text, "卖水") and IsWaterPitch(text) then
            points = points + 5
        end
    end
    if Has(text, "开门") then points = points + 2 end
    local exchange = Has(text, "换")
    local stacks = n > 0 and find(text, "%f[%d][1-9]%d*%s*组")
    -- 限定成品换对应材料的方向，普通求包、只贴物品和不同布料不加兑换分。
    if exchange and Has(text, "魔纹布") and find(text, "^%s*%[?魔纹包%]?%s*换") then
        local _, unit = find(text, "^%s*一组", exchange + #"换")
        if not unit then _, unit = find(text, "^%s*两组", exchange + #"换") end
        if not unit and stacks then _, unit = find(text, "^%s*[1-9]%d*%s*组", exchange + #"换") end
        if unit and find(text, "^%s*%[?魔纹布", unit + 1) then
            stacks = true
            points = points + 4
        end
    end
    if stacks then points = points + 2 end
    if Has(text, "格包") then
        points = points + 2
        if exchange and n >= 2 then points = points + 2 end
    end
    if exchange then points = points + 1 end
    if exchange or Has(text, "包") then points = points + 2 * TermCount(text, CLOTH, 1) end
    if Has(text, "宝箱") then
        points = points + 2 + TermCount(text, METALS, 3)
        if Has(text, "收") then points = points + 1 end
    end
    if n > 0 and find(text, "%d%%") then points = points + 1 end
    if find(text, "[mM][mM]") then points = points + 1 end
    local craft = Has(text, "代工")
    points = points + CataloguePoints(text, n, gold, craft)
    if craft and Has(text, "需要的") and not Has(text, "需要的材料") then
        -- 装备简称和完整链接按同一词根去重。
        points = points + TermCount(text, ARMOR, 3)
    end
    if Has(text, "服务费") and (Has(text, "帮人装") or Has(text, "安装") or Has(text, "代装")) then
        local parts = TermCount(text, FITTINGS, 3)
        if parts >= 2 and (gold > 0 or Has(text, "一金")) then points = points + 2 + 2 * parts end
    end
    if craft and Has(text, "提货") then
        points = points + 2 + 2 * TermCount(text, CRAFTS, 2)
        if Has(text, "附赠") or Has(text, "免费开锁") then points = points + 2 end
    end
    -- 唯一可部分抵消正分的扣分是开头的“收”。超过阈值 3 分后无需再扫招揽词。
    if points < AD_THRESHOLD + 3 then
        points = points + 3 * (craft and 1 or TermCount(text, SERVICE, 1)) + 2 * TermCount(text, SALES, 2)
        if points < AD_THRESHOLD + 3 then
            points = points + 2 * TermCount(text, CONTACT, 1) + 2 * TermCount(text, DELIVERY, 1)
        end
    end
    return min(points, MAX_SCORE)
end

local function CalculateScore(text, linked)
    -- 预筛只排除没有商品或服务线索的消息，不凭单个关键词收起。
    local headOnly
    if not (find(text, "水", 1, true) or find(text, "魔", 1, true) or find(text, "手", 1, true)
        or find(text, "代工", 1, true) or find(text, "宝箱", 1, true) or find(text, "秘药", 1, true)
        or find(text, "格包", 1, true) or find(text, "十字", 1, true)
        or find(text, "FM", 1, true) or find(text, "fm", 1, true) or find(text, "护腕", 1, true)
        or (find(text, "装", 1, true) and (Has(text, "包安装") or Has(text, "服务费")))) then
        if not find(text, "头腿", 1, true) then return nil end
        headOnly = true
    end
    -- 只对可读的显示名计分，原生正文留给聊天、历史和广告快照。
    if linked then
        if Has(text, "|Hquest:") then return 0 end
        if Has(text, "|T") then text = text:gsub("|T[^|]*|t", "") end
        text = text:gsub("|H[^|]*|h(%b[])|h", "%1")
        if Has(text, "|H") then return 0 end
    end
    if Has(text, "|c") then text = text:gsub("|cn%w+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    if Has(text, "{") then text = text:gsub("{[rR][tT][1-8]}", "") end
    -- 无其他商品线索的头腿短句只放宽评分入口，三个条件都须出现在可见正文中。
    if headOnly and not (Has(text, "头腿") and find(text, "%f[%d]1%%%s*攻速")
        and (find(text, "%d%s*[gG]%f[%A]") or find(text, "%d%s*金"))) then return nil end

    -- 只去掉紧接按位报价的揽客问句，其他问句、转述和防骗提示照常扣分。
    if Has(text, "有人要") and Has(text, "自带材料") then
        text = text:gsub(ENCHANT_PITCH, "%1")
    end
    -- 只消去揽客承诺本身的“想要”或“求”。仍检查同句的询价、转述和组队语境。
    if Has(text, "附魔") and (Has(text, "你想要的我都有") or Has(text, "有需求的")) then
        local title = find(text, "^%s*【%S-附魔") or find(text, "^%s*%[?附魔")
        -- 省略私聊邀请时，承诺须在清单末尾，且至少列出两种不同附魔。
        if (title or find(text, "^%s*真人在线附魔") or find(text, "^%s*毕业附魔"))
            and (find(text, "你想要的我都有%s*私我")
                or (find(text, "你想要的我都有%s*$") and TermCount(text, SPELLS, 2) == 2))
            and Occurrences(text, "/", 3) == 3 and IsEnchantOfferContext(text) then
            text = text:gsub("你想要的我都有", "我都有")
        end
        if title and Has(text, "有需求的") and find(text, "要的密%s*$")
            and find(text, "开门%s*%d+%s*[gG]") and find(text, "大水%s*%d+%s*[gG]")
            and TermCount(text, CARRY_REQUEST, 1) == 0 then
            text = text:gsub("有需求的", "有需要的")
        end
    end
    -- 常见问句和招募即使拿满 15 分也达不到 9 分线，提前返回得分上界。
    if Has(text, "选哪") or Has(text, "哪个") or Has(text, "求")
        or Has(text, "吗") or Has(text, "么") or Has(text, "?") or Has(text, "？")
        or Has(text, "有人") or Has(text, "收个") or Has(text, "收一") then return MAX_SCORE - 10 end
    if Has(text, "G团") then return MAX_SCORE - 8 end
    if Has(text, "任务") then
        if not (Has(text, "萨特弓") and Has(text, "大水") and IsCarryOffer(text)) then return MAX_SCORE - 8 end
        text = text:gsub("大水任务", "大水"):gsub("带做任务", "带做")
        if Has(text, "任务") then return MAX_SCORE - 8 end
    end
    -- 正分封顶后再扣分，长清单也不能淹没询问、转述、招募和防骗语气。
    local points = OfferPoints(text)
    -- 只给接近阈值、同时有代工和促销信号的整句重复加一次分。
    if points >= AD_THRESHOLD - 2 and points < AD_THRESHOLD and not linked and #text >= 18
        and Has(text, "代工") and TermCount(text, SALES, 1) > 0 and RepeatedPhrase(text, #text) then
        points = points + 2
    end
    if points < AD_THRESHOLD then return points end
    if find(text, "^%s*找") and not find(text, "^%s*找我")
        and (Has(text, "代工") or Has(text, "服务费")) then return points - 10 end
    if find(text, "^%s*收") then points = points - 3 end
    if points < AD_THRESHOLD then return points end
    -- 招募也会附带装备和附魔清单。等号本身可能是报价，须同时有小队人数和职责。
    if Has(text, "=") and find(text, "%f[%d][1-4]%s*=%s*[1-4]%f[%D]")
        and (find(text, "来个%s*[TtNn]%f[%A]") or find(text, "来个%s*奶")
            or find(text, "来个%s*[Dd][Pp][Ss]%f[%A]")) then return points - 8 end
    -- “合适不”“还有没”“这个呢”等口语问句常省略问号，只认句尾语气。
    local tail = find(text, "%s", -1) and 1 or -3
    if find(text, "不%s*$", tail) or find(text, "没%s*$", tail) or find(text, "呢%s*$", tail) then return points - 10 end
    -- 已报价的卖家邀请先问价。只消去邀请中的“问价”，保留买家自己的询价。
    if Has(text, "先问价") then
        text = text:gsub("(%d%s*[gG])%s*可先问价", "%1"):gsub("有需要可以[mM]+先问价", "有需要")
    end
    local penalty = ContextPenalty(text)
    if penalty then return points - penalty end
    if Has(text, "贵了") then
        -- “贵了您随便喷”属于招揽承诺，其他位置的价格评价仍扣分。
        if Has(text, "私聊") or Has(text, "要的") or Has(text, "欢迎咨询") then
            text = text:gsub("贵了您", "您"):gsub("贵了你", "你")
        end
        if Has(text, "贵了") then return points - 9 end
    end
    return points
end

-- 只缓存正文评分是否达标，不保存身份或窗口状态。仅在未命中缓存时写入。
local SCORE_SLOTS = 48
local verdicts, scoreKeys, scoreCursor = {}, {}, 0
local function CacheVerdict(text, hit)
    scoreCursor = scoreCursor % SCORE_SLOTS + 1
    local old = scoreKeys[scoreCursor]
    if old then verdicts[old] = nil end
    verdicts[text], scoreKeys[scoreCursor] = hit, text
end

local function IsTradeAd(text, linked)
    local hit = verdicts[text]
    if hit ~= nil then return hit end
    local score = CalculateScore(text, linked)
    if score == nil then return false end
    hit = score >= AD_THRESHOLD
    CacheVerdict(text, hit)
    return hit
end

-- 招募精简仍需跳过有报价的重复段落。
local function FindPrice(text, start)
    local _, last = find(text, "%d%s*[gG]", start)
    local _, gold = find(text, "%d%s*金", start)
    return last and gold and math.min(last, gold) or last or gold
end

local function AfterComma(text, start)
    local _, last = find(text, "^%s*，%s*", start)
    if not last then _, last = find(text, "^%s*,%s*", start) end
    return last and last + 1
end

local BLESSINGS = { "力量", "耐力", "智力", "智慧", "王者", "精神", "爪子" }
local function IsNamedBuffRequest(text)
    -- 不单凭属性或致谢过滤。只认短称呼、请求、含爪子的增益列表及可选致谢。
    local _, pos = find(text, "^%s*给个")
    if not pos then _, pos = find(text, "^%s*大哥%s*给个") end
    if not pos then _, pos = find(text, "^%s*求个") end
    if not pos then return false end
    local claw, other = false, false
    pos = pos + 1
    while pos <= #text do
        local start = find(text, "%S", pos)
        if not start then return false end
        local word
        for i = 1, #BLESSINGS do
            if find(text, BLESSINGS[i], start, true) == start then
                word = BLESSINGS[i]
                break
            end
        end
        if not word then
            return claw and other and (find(text, "^万分感谢%s*$", start)
                or find(text, "^谢谢%s*$", start) or find(text, "^感谢%s*$", start))
        end
        if word == "爪子" then claw = true else other = true end
        local tail = start + #word
        if find(text, "^%s*$", tail) then return claw and other end
        pos = AfterComma(text, tail)
        if not pos then
            local _, last = find(text, "^%s*、", tail)
            pos = last and last + 1
        end
        if not pos then return false end
    end
    return false
end

local BUFF_CLASSES = { QS = true, XD = true, MS = true }
local function IsClassBuffRequest(text)
    -- 职业和 BUF 之间可以隔着“给”。只认完整的三职业请求，额外的组队条件一律保留。
    local compact = text:gsub("%s+", ""):gsub("，", ","):gsub("、", ","):upper()
    local _, pos = find(compact, "^大佬们,")
    if not pos then _, pos = find(compact, "^大佬门,") end
    local _, last, a, b, c = find(compact, "^来个(%u%u),(%u%u),(%u%u)", (pos or 0) + 1)
    if not last or not BUFF_CLASSES[a] or not BUFF_CLASSES[b] or not BUFF_CLASSES[c]
        or a == b or b == c or a == c then return false end
    return find(compact, "^BUFF?$", last + 1) or find(compact, "^给BUFF?送水$", last + 1)
        or find(compact, "^BUFF?,给BUFF?送水$", last + 1)
end

local function IsBuffRequest(text)
    if not find(text, "b", 1, true) and not find(text, "B", 1, true) then
        return #text >= 19 and #text <= 96 and find(text, "爪子", 1, true) and IsNamedBuffRequest(text)
    end
    if not find(text, "f", 1, true) and not find(text, "F", 1, true) then return false end
    local at, last = find(text, "%f[%a][bB][uU][fF][fF]?%f[%A]")
    if not at then at, last = find(text, "%f[%a][bB][fF]%f[%A]") end
    if not at or at == 1 or TermCount(text, BUFF_DISCUSSION, 1) > 0 then return false end
    -- 请求语和目标必须相邻。后面继续描述物品、职业、技能等对象时放行。
    local before = string.sub(text, math.max(1, at - 24), at - 1)
    local stop = find(before, "%s*强力%s*$") or find(before, "%s*$")
    local request = at <= 25 and find(before, "^%s*来点%s*$") ~= nil
    for i = 1, #BUFF_REQUEST do
        local word = BUFF_REQUEST[i]
        if stop > #word and find(before, word, stop - #word, true) == stop - #word then
            request = true
            break
        end
    end
    if not request then
        if #text <= 96 and Has(text, "来个") and IsClassBuffRequest(text) then return true end
        if at <= 25 and find(before, "^%s*求点%s*$") then
            return find(text, "^[%s%p]*$", last + 1)
        end
        -- “给拍点”本身也能表示主动帮忙，须有在前的求助语。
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
    local _, detail = find(text, "^尤其需要王者和熊爪子%s+", tail + 1)
    if detail and not ContextPenalty(text) and TermCount(text, CARRY_REQUEST, 1) == 0 then
        return find(text, "^好人一生平安", detail + 1) or find(text, "^谢谢%s*$", detail + 1)
    end
    if find(text, "^义父们%s*$", tail + 1) or find(text, "^义父门%s*$", tail + 1) then return true end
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
        if #offers == CAPACITY then
            -- 多位卖家轮流喊话时，刚被挤出快照的正文仍可短暂复用达标结论。
            local evicted = offers[CAPACITY].text
            if verdicts[evicted] == nil then CacheVerdict(evicted, true) end
            ReleaseLast()
        end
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
local REPEAT_SECONDS, MIN_REPEAT_BYTES = 90, 18
local repeats, byText, cursor = {}, {}, 0

-- 长招募有时在多次粘贴后留下半句。只接受首字起头的短前缀，
-- 或与周常招募里的本数、职业都一致的简写。改价、改人数和补充说明原样保留。
local function RepeatedRecruitment(text, length)
    local first = byte(text, 1)
    if first < 0xE4 or first > 0xE9 or not find(text, "来", 1, true) then return end
    if byte(text, length - 2) ~= first and byte(text, length - 3) ~= first
        and byte(text, length - 4) ~= first and byte(text, length - 5) ~= first then return end
    -- 先找第二份招募的起点，仅在前六字节相同的位置核对整段。
    local prefix, limit = sub(text, 1, 6), min(96, length / 4)
    local start = find(text, prefix, 13, true)
    while start and start <= limit + 1 do
        local size = start - 1
        local tail = length % size
        if tail >= 3 and tail <= 6 and byte(text, length - tail + 1) == first and byte(text, size * 2 + 1) == first then
            local part = sub(text, 1, size)
            if (find(part, "来[TN]%f[%A]") or find(part, "来DPS", 1, true)) and not FindPrice(part, 1)
                and part:rep((length - tail) / size) == sub(text, 1, length - tail) then
                local rest = sub(text, length - tail + 1)
                if find(part, rest, 1, true) == 1 then return part end
                local _, _, count, role = find(rest, "^周([1-9])([TN])$")
                if count and (find(part, "^周长" .. count .. "本") or find(part, "^周常" .. count .. "本"))
                    and find(part, "来" .. role .. "%f[%A]") then return part end
                return
            end
        end
        start = find(text, prefix, start + 1, true)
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
    if not phrase and #text >= 96 then phrase = RepeatedRecruitment(text, #text) end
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

-- 只裁掉完整副本，不拆分或重建链接。混排任务或物品时保留整条招募。
local function CompactQuest(text, start, last, lfg)
    local token, pos, count = sub(text, start, last), last, 1
    while true do
        local nextPos = find(text, "%S", pos + 1)
        if not nextPos or find(text, token, nextPos, true) ~= nextPos then break end
        pos, count = nextPos + #token - 1, count + 1
    end
    if count < 3 or find(text, "|", pos + 1, true) then return end
    if lfg and (find(text, "[", 1, true) < start or find(text, "[", pos + 1, true)) then return end
    return sub(text, 1, last) .. sub(text, pos + 1)
end

-- 有些任务招募只有纯文字的等级、名称和任务 ID，不带原生链接。
local function CompactQuestText(text)
    local start = find(text, "[", 1, true)
    if not start or not find(text, "^%[%[", start) or Has(text, "|") or Has(text, "{") then return end
    local _, last = find(text, "^%[%[%d%d?%+?%]%s+[^%s%[%]][^%[%]]* %(%d+%)%]", start)
    if last and #text - start + 1 >= 3 * (last - start + 1) then
        return CompactQuest(text, start, last, true)
    end
end

local function CompactRepeatedLinks(text, firstH, lfg)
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
    if kind == "quest" then return CompactQuest(text, start, last, lfg) end
    if lfg then return end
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
    entry.compact, entry.scored, entry.buffChecked = nil, nil, nil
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
    for i = 1, #scoreKeys do
        verdicts[scoreKeys[i]], scoreKeys[i] = nil, nil
    end
    scoreCursor = 0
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
local function Classify(line, text, sender, guid, lfg)
    line.blocked, line.entry, line.skipHistory = false, nil, false
    line.compact, line.original, line.author = nil, nil, nil
    -- 寻求组队仅精简单条内的相同任务，不读写跨消息合并记录。
    local merge = not lfg and Ads.mergeRepeats
    -- 同文已进入精简索引时可复用正文处理。暂停期间首次看到的正文，恢复后必须补做评分。
    local prior = merge and byText[text]
    local scoring = Ads.enabled and (not pausedUntil or Ads:MinutesLeft() == 0)
    -- 跨区保留各窗口的首条时间。野外未做求增益判定，回城后须先补查。
    local checkBuff = not lfg and Ads.inCity and Ads.filterBuffRequests
    local compact
    if prior and (not scoring or prior.scored) and (not checkBuff or prior.buffChecked) then
        compact = prior.compact
    else
        local linked = find(text, "|H", 1, true)
        if checkBuff and not linked and IsBuffRequest(text) then
            line.blocked = true
            return
        end
        if scoring then
            -- 复用近期广告中相同发送者、相同原文的结论。换内容立即重新判定。
            local last = bySender[sender]
            if (last and last.text == text) or IsTradeAd(text, linked) then
                local now = System.GetServerTime()
                if not now then return end
                Remember(sender, guid, text, now, last)
                line.blocked = true
                if YChat.Stats then YChat.Stats:Increment("safeMessageAdsBlocked") end
                return
            end
        end
        if not Ads.mergeRepeats then return end
        if linked then compact = CompactRepeatedLinks(text, linked, lfg)
        elseif lfg then compact = CompactQuestText(text)
        else compact = CompactText(text) end
    end
    if compact then line.compact, line.original, line.author = compact, text, guid end
    if not merge or #text < MIN_REPEAT_BYTES then return end
    local now = System.GetServerTime()
    if not now then return end
    local entry = RepeatEntry(text, guid)
    entry.compact, entry.scored = compact, scoring or entry.scored
    entry.buffChecked = checkBuff or entry.buffChecked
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
        if find(guid, "Player-", 1, true) ~= 1 or find(text, "|K", 1, true)
            or sender == "" or find(sender, "[%c|%[%]]") then return false end
        Classify(line, text, sender, guid, zoneID == LOOKING_FOR_GROUP and event == "CHAT_MSG_CHANNEL")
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
    if not self.enabled then return end
    local now = System.GetServerTime()
    if not now then return end
    if pausedUntil and now < pausedUntil then
        pausedUntil = nil
    else
        pausedUntil = now + PAUSE
    end
end

local function UpdateLocation(self)
    local mapID, generalID, missingMap = Adapter:ReadTradeAdContext()
    local guid = Unit.UnitGUID("player")
    playerGUID = Adapter:IsExplicitlySafeValue(guid) and type(guid) == "string" and guid ~= "" and guid or nil
    self.mapID, self.inCity, self.generalID = mapID, CITIES[mapID] == true, generalID
    return (self.filterBuffRequests and missingMap) or not generalID or not playerGUID
end

-- 复用聊天队列的帧回调。区域事件合并，读到完整信息立即停止。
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
