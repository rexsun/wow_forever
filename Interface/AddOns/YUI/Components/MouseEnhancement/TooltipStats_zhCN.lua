local _, addonTable = ...
local YUI = _G.YUI or addonTable
local Skin = YUI and YUI._MouseEnhancementTooltipSkin
local Security = YUI and YUI.API and YUI.API.Security
if not (Skin and Security and _G.GetLocale and _G.GetLocale() == "zhCN") then return end

local isSecret = Security.IsSecretValue
local spellColor, healingColor, attackColor, manaColor, critColor = "dd7bff", "24f2c4", "ff686a", "66c8ff", "ff9900"
local positiveColor = "00ff00"
local hitColor, dodgeColor, defenseColor, armorColor = "52ecff", "8fd8ff", "ffd17a", "efbd79"
local speedColor, hasteColor, penetrationColor, expertiseColor = "e9ee82", "ffe548", "53beff", "ffad65"
local attackPower = { "攻强", attackColor, "forever.stat.ap.short" }
local rangedPower = { "远程攻强", attackColor }
local defense = { "防御", defenseColor, "forever.stat.defense.short" }
local blockValue = { "格挡值", defenseColor }
local manaRegen = { "法力 / 5秒", manaColor }
local healthRegen = { "生命 / 5秒", healingColor }
local haste = { "急速", hasteColor }

-- One amount per template. Keep the unit in the key so ratings and percentages remain distinct.
local equipStats = {
    ["使你造成爆击的几率提高#%"] = { "爆击", critColor, "stats.stat.crit" },
    ["使你的法术造成爆击的几率提高#%"] = { "法暴", critColor, "forever.stat.crit_spell.short" },
    ["使你击中目标的几率提高#%"] = { "命中", hitColor, "forever.stat.hit_melee.short" },
    ["使你躲闪攻击的几率提高#%"] = { "闪躲", dodgeColor },
    ["使你招架攻击的几率提高#%"] = { "招架", defenseColor },
    ["使你用盾牌格挡攻击的几率提高#%"] = { "格挡率", defenseColor },
    ["使你的盾牌格挡值提高#"] = blockValue,
    ["使你的盾牌格挡值提高#点"] = blockValue,
    ["防御提高#"] = defense,
    ["防御技能提高#点"] = defense,
    ["使你的攻击被躲闪或招架的几率降低#%"] = { "精准", expertiseColor, "forever.stat.expertise.short" },
    ["使你的精准提高#点"] = { "精准等级", expertiseColor },
    ["使你的攻击速度和施法速度提高#%"] = haste,
    ["你的法术可穿透目标的#点魔法抗性"] = { "法术穿透", penetrationColor, "forever.stat.piercing.name" },
    ["你的攻击穿透目标的最多#点护甲值"] = { "护甲穿透", armorColor },
    ["使法术和魔法效果所造成的伤害提高最多#点"] = { "法伤", spellColor },
    ["使法术和魔法效果的治疗效果提高最多#点"] = { "治疗", healingColor },
    ["每5秒恢复#点法力值"] = manaRegen,
    ["每5秒恢复#法力值"] = manaRegen,
    ["每5秒恢复#点生命值"] = healthRegen,
    ["每5秒恢复#生命值"] = healthRegen,
    ["坐骑速度提高#%"] = { "坐骑速度", speedColor },
    ["移动速度提高#%"] = { "移动速度", speedColor },
    ["游泳速度提高#%"] = { "游泳速度", speedColor },
    ["使奔跑和游泳速度提高#%"] = { "奔跑和游泳速度", speedColor },
    ["+#攻击强度"] = attackPower,
    ["攻击强度提高#点"] = attackPower,
    ["+#远程攻击强度"] = rangedPower,
    ["远程攻击强度提高#点"] = rangedPower,
    ["远程攻击速度提高#%"] = { "远程攻击速度", hasteColor },
    ["+#武器伤害"] = { "武器伤害", attackColor },
}
local creatureTypes = {
    ["野兽"] = true, ["恶魔"] = true, ["龙类"] = true, ["元素生物"] = true,
    ["巨人"] = true, ["人形生物"] = true, ["机械"] = true, ["亡灵"] = true,
}
local spellSchools = {
    ["神圣"] = true, ["火焰"] = true, ["自然"] = true,
    ["冰霜"] = true, ["暗影"] = true, ["奥术"] = true,
}
local skills = {
    "炼金术", "锻造", "烹饪", "附魔", "工程学", "急救", "钓鱼", "草药学", "珠宝加工", "制皮",
    "采矿", "剥皮", "裁缝", "斧类武器", "弓箭", "弩", "匕首", "双武器", "拳套", "枪械",
    "锤类武器", "长柄武器", "法杖", "剑类武器", "投掷武器", "双手斧", "双手锤", "双手剑", "魔杖",
}
for _, skill in ipairs(skills) do
    local rule = { skill .. "技能", defenseColor }
    equipStats[skill .. "技能提高#"] = rule
    equipStats[skill .. "技能提高#点"] = rule
end
for school in pairs(spellSchools) do
    equipStats["使" .. school .. "法术和效果所造成的伤害提高最多#点"] = { school .. "法伤", spellColor }
    equipStats["你的法术可穿透目标的#点" .. school .. "抗性"] = { school .. "穿透", penetrationColor }
end
local enchantColors = {
    ["智力"] = "67b8ff", ["力量"] = attackColor, ["敏捷"] = "b4ef4b",
    ["耐力"] = "ffffff", ["精神"] = "8fffe5", ["自然抗性"] = "a9f670",
    ["急速"] = hasteColor, ["护甲"] = armorColor,
}

local function Label(locale, key, fallback)
    local value = key and locale and locale[key]
    return type(value) == "string" and value ~= key and value or fallback
end

local function Colored(label, color)
    return "|cff" .. color .. label .. "|r"
end

local function Stat(value, label, color)
    return Colored("+" .. value, positiveColor) .. " " .. Colored(label, color)
end

local function TargetedStat(value, label, color, condition)
    return Stat(value, label, color) .. Colored("（" .. condition .. "）", positiveColor)
end

local function IsGreen(red, green, blue, inlineGreen)
    if isSecret(red) or isSecret(green) or isSecret(blue)
        or type(red) ~= "number" or type(green) ~= "number" or type(blue) ~= "number" then return false end
    if green >= 0.75 and green - red >= 0.2 and green - blue >= 0.2 then return true end
    -- A plain white font can carry an explicit green span around the whole effect.
    return inlineGreen and red >= 0.95 and green >= 0.95 and blue >= 0.95
end

local function ReadText(raw)
    if not raw:find("|", 1, true) then return raw, false end
    local body = raw:match("^|cnGREEN_FONT_COLOR:([^|]+)|r$")
    if body then return body, true end
    local hex
    hex, body = raw:match("^|c(%x%x%x%x%x%x%x%x)([^|]+)|r$")
    if hex then
        hex = hex:lower()
        if hex == "ff00ff00" or hex == "ff55ff55" then return body, true end
    end
end

local function HealingAndSpellDamage(value)
    return Stat(value, "治疗", healingColor) .. "和" .. Colored("法伤", spellColor)
end

local function CreatureSpellDamage(effect)
    local creature, value = effect:match("^使法术和魔法效果对(.-)造成的伤害提高最多%s*(%d+)点$")
    if creatureTypes[creature] then return TargetedStat(value, "法伤", spellColor, "对" .. creature) end
end

local function CompactEquip(effect, locale)
    local before, value, after = effect:match("^(.-)%s*(%d+%.?%d*)%s*(%D*)$")
    if value then
        local rule = equipStats[before:gsub("^每%s*5%s*秒", "每5秒") .. "#" .. after]
        if rule then
            if after == "%" then value = value .. "%" end
            return Stat(value, Label(locale, rule[3], rule[1]), rule[2])
        end
    end

    local amount, creature = effect:match("^%+%s*(%d+)%s*对(.-)攻击强度$")
    if creatureTypes[creature] then
        return TargetedStat(amount, Label(locale, attackPower[3], attackPower[1]), attackColor, "对" .. creature)
    end
    amount, creature = effect:match("^攻击强度提高%s*(%d+)点。%s*目标为(.-)时，%s*该加成翻倍$")
    if creature == "机械单位" then creature = "机械" end
    if creatureTypes[creature] then
        return TargetedStat(amount, Label(locale, attackPower[3], attackPower[1]), attackColor, "对" .. creature .. "翻倍")
    end
    local block = effect:match("^使你用盾牌格挡攻击的几率提高%s*(%d+%.?%d*%%)。%s*在山地区域时，%s*该效果翻倍$")
    if block then return TargetedStat(block, "格挡率", defenseColor, "山地翻倍") end
    block = effect:match("^在神圣之盾激活期间，%s*使你的盾牌格挡值提高%s*(%d+%.?%d*%%)$")
    if block then return TargetedStat(block, blockValue[1], defenseColor, "神圣之盾激活时") end

    local combined = effect:match("^提高法术和魔法效果所造成的伤害和治疗效果，%s*最多%s*(%d+)点$")
    if combined then return Stat(combined, "法伤", spellColor) .. "\n" .. Stat(combined, "治疗", healingColor) end
    local healing, damage = effect:match("^使所有法术和魔法效果造成的治疗效果提高最多%s*(%d+)点，%s*伤害提高最多%s*(%d+)点$")
    if healing then
        return Stat(healing, "治疗", healingColor) .. "\n" .. Stat(damage, "法伤", spellColor)
    end
    healing, damage = effect:match("^使法术和魔法效果的治疗提高最多%s*(%d+)点，%s*伤害提高最多%s*(%d+)点。%s*该效果在夜间翻倍$")
    if healing then
        return Stat(healing, "治疗", healingColor) .. "\n" .. Stat(damage, "法伤", spellColor)
            .. "\n" .. Colored("（该效果在夜间翻倍）", positiveColor)
    end
    return CreatureSpellDamage(effect)
end

local function CompactEnchant(effect)
    local label, value = effect:match("^(.-)%s*%+(%d+%.?%d*%%?)$")
    if label and enchantColors[label] then return Stat(value, label, enchantColors[label]) end
    if label == "治疗和法术伤害" then
        return HealingAndSpellDamage(value)
    end
    local single = effect:match("^法术强度%s*%+(%d+)$") or effect:match("^%+(%d+)%s*法术强度$")
    if single then return Stat(single, "法伤", spellColor) end
    local spellDamage, armor = effect:gsub("，", ","):match("^法术强度%s*%+(%d+)%s*,%s*护甲%s*%+(%d+)$")
    if spellDamage then return Stat(spellDamage, "法伤", spellColor) .. "，" .. Stat(armor, "护甲", enchantColors["护甲"]) end
end

local function Compact(text, locale)
    local prefix, effect = text:match("^(.-)：%s*(.-)%s*$")
    if prefix == "装备" then return CompactEquip((effect:gsub("。$", "")), locale) end
    if prefix == "附魔" then
        local replacement = CompactEnchant(effect)
        if replacement then return "附魔：" .. replacement end
        return
    end
    if prefix == "套装" or (prefix and prefix:match("^%(%d+%)%s*套装$")) then
        effect = effect:gsub("。$", "")
        local value = effect:match("^每%s*5%s*秒恢复%s*(%d+)点法力值$") or effect:match("^每%s*5%s*秒回复%s*(%d+)点法力值$")
        if value then return prefix .. "：" .. Stat(value, "法力 / 5秒", manaColor) end
        value = effect:match("^%+(%d+)%s*所有魔法抗性$")
        if value then return prefix .. "：" .. Stat(value, "全抗", "d5b1ff") end
        value = effect:match("^提高所有法术和魔法效果所造成的伤害和治疗效果，%s*最多%s*(%d+)点$")
        if value then return prefix .. "：" .. HealingAndSpellDamage(value) end
        local damage = CreatureSpellDamage(effect)
        if damage then return prefix .. "：" .. damage end
        return
    end
    local value, label = text:match("^%+(%d+)%s*(%S+)$")
    if label == "攻击强度" then return Stat(value, Label(locale, "forever.stat.ap.short", "攻强"), attackColor) end
    if label == "急速" then return Stat(value, label, enchantColors[label]) end
end

-- Cache only the translation of public text. Colour, row ownership and the
-- current font string must still be checked on every native rebuild.
local translations, translationCount, translationLocale = {}, 0, nil
local function Translate(text, locale)
    local result = translations[text]
    if result ~= nil then return result end
    result = Compact(text, locale) or false
    if translationCount >= 512 then
        translations, translationCount = {}, 0
    end
    translations[text] = result
    translationCount = translationCount + 1
    return result
end

function Skin.ClearStatCache()
    translations, translationCount, translationLocale = {}, 0, nil
end

local function CompactLine(tooltip, view, locale, line)
    local raw, index, color, right = line.leftText, line.lineIndex, line.leftColor, line.rightText
    if isSecret(raw) or type(raw) ~= "string" or isSecret(index) or type(index) ~= "number"
        or isSecret(right) or right or isSecret(color) then return end
    local text, inlineGreen = ReadText(raw)
    if not text then return end
    if color ~= nil and (type(color) ~= "table" or not Security.CanAccessTable(color)
        or not IsGreen(color.r, color.g, color.b, inlineGreen)) then return end

    local replacement = Translate(text, locale)
    if not replacement then return end
    local ok, font = pcall(tooltip.GetLeftLine, tooltip, index)
    if not ok or isSecret(font) or not font then return end
    local readable, current = pcall(font.GetText, font)
    if not readable or isSecret(current) or current ~= raw then return end
    local colorReadable, red, green, blue = pcall(font.GetTextColor, font)
    if colorReadable and IsGreen(red, green, blue, inlineGreen) then Skin.SetOwnedText(view, font, current, replacement) end
end

function Skin.CompactStats(tooltip, view, lines)
    -- Locale:Get builds a proxy on each call. Its lookup follows the active namespace.
    if not translationLocale and YUI.Locale then translationLocale = YUI.Locale:Get("CharacterStatsPanel") end
    for i = 2, #lines do
        CompactLine(tooltip, view, translationLocale, lines[i])
    end
end
