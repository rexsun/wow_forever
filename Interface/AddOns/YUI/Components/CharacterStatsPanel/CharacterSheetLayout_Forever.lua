local _, addon = ...
local YUI = _G.YUI or addon
if not YUI or not YUI.IsForever then return end

local Forever = YUI.CharacterStatsPanelForever
local schools = {
    PALADIN = "sp_holy", PRIEST = "sp_holy sp_shadow", SHAMAN = "sp_nature sp_fire sp_frost",
    MAGE = "sp_arcane sp_fire sp_frost", WARLOCK = "sp_shadow sp_fire", DRUID = "sp_nature sp_arcane",
}
local schoolOrder = {
    fire = "sp_fire sp_frost sp_arcane", frost = "sp_frost sp_fire sp_arcane",
    frostfire = "sp_frostfire sp_fire sp_frost", shadow = "sp_shadow sp_holy", destruction = "sp_fire sp_shadow",
}
local melee = "ap hit_melee crit_melee haste_melee expertise armorpen"
local ranged = "rap hit_ranged crit_ranged haste_ranged"
local magic = "sp_all hit_spell crit_spell haste_spell piercing "
local resistance = "res_arcane res_fire res_frost res_nature res_shadow"
local pets = "pet_hp pet_armor pet_ap"
local parry = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, SHAMAN = true }

-- 每个条目占一行。玩法、资源类型或实际双持状态变化时生成，滚动仅重新绑定可见行。
function Forever.BuildSheetLayout(class, preset, power, dual)
    local healer = preset == "holy" or preset == "discipline" or preset == "restoration"
    local shield, bear = preset == "protection", preset == "bear"
    local hybrid = preset == "enhancement" or preset == "retribution"
    local hunter, mage = class == "HUNTER", class == "MAGE"
    local bow = preset == "beast" or preset == "marks"
    local caster = healer or mage or class == "PRIEST" or class == "WARLOCK"
        or preset == "balance" or preset == "elemental"
    local school = schoolOrder[preset] or schools[class]
    local weapons = "main_damage" .. (dual and " off_damage" or "") .. ((mage or hunter) and " ranged_damage" or "")
    local mitigation = "armor dodge" .. (parry[class] and " parry" or "") .. (shield and " block" or "")
    -- 保留各玩法原先的首行，补齐另外两项，耐力和移速始终在第三行。
    local basic = caster and "int spirit str agi" or bow and "agi int str spirit"
        or (hunter or class == "ROGUE" or class == "DRUID") and "agi str int spirit"
        or (class == "PALADIN" or class == "SHAMAN") and "str int agi spirit" or "str agi int spirit"
    local layout, used = { class = class, preset = preset, power = power, dual = dual }, {}
    local page, all
    local function tab(name)
        page = { name = name }
        layout[#layout + 1] = page
    end
    local function group(title, ids, wide)
        local pair
        for id in ids:gmatch("%S+") do
            if not all or not used[id] then
                if title then
                    page[#page + 1] = { title = title }
                    title = nil
                end
                if pair then
                    pair.right, pair = id, nil
                else
                    local row = { left = id, wide = wide }
                    page[#page + 1] = row
                    if not wide then pair = row end
                end
                if all or page == layout.top then used[id] = true end
            end
        end
    end
    page = {}
    layout.top = page
    group(nil, "hp power", true)
    group(nil, basic .. " sta movespeed")

    local function spellTab()
        tab("spell")
        group(nil, magic .. (mage and "healing" or "regen_cast"))
        if preset == "demonology" then group("pet", pets, true)
        elseif school then group("schools", school, true)
        else group("recovery", "healing regen_idle") end
    end
    local function rangedTab()
        tab("ranged")
        group(nil, ranged)
        group(nil, "armorpen", true)
        if preset == "beast" then group("pet", pets, true)
        else group("weapon", "ranged_damage ranged_speed", true) end
    end
    local function defenseTab()
        tab("defense")
        group(nil, "defense", true)
        group(nil, mitigation)
        group("resistance", resistance)
    end
    local function weaponTab()
        tab("weapon")
        group(nil, mage and "ap rap expertise armorpen" or melee)
        group("damage", weapons, true)
    end
    if shield or bear then
        tab("defense")
        group(nil, "defense", true)
        group(nil, mitigation)
        if shield then group(nil, "block_value", true) end
        group("offense", bear and melee
            or class == "PALADIN" and "hit_melee haste_melee armorpen piercing"
            or "hit_melee haste_melee expertise armorpen")
        weaponTab()
        if class == "PALADIN" then spellTab() else tab("resistance"); group(nil, resistance) end
    elseif healer then
        tab("healing")
        group(nil, "healing crit_spell haste_spell regen_cast")
        group("recovery", "regen_idle", true)
        group("spell", "sp_all piercing")
        spellTab()
        defenseTab()
    elseif hybrid then
        tab("output")
        group(nil, "ap " .. (preset == "enhancement" and "sp_nature" or "sp_holy") .. " hit_melee hit_spell crit_melee haste_melee expertise armorpen")
        group("weapon", weapons, true)
        spellTab()
        defenseTab()
    elseif bow then
        rangedTab()
        tab("pet")
        group(nil, pets, true)
        defenseTab()
    elseif caster then
        spellTab()
        if class == "WARLOCK" then tab("pet"); group(nil, pets, true) else weaponTab() end
        defenseTab()
    else
        tab("melee")
        group(nil, melee)
        group("weapon", (dual or hunter) and weapons or "main_damage main_speed", true)
        if hunter then
            rangedTab()
            tab("pet")
            group(nil, pets, true)
        else
            tab("weapon")
            group(nil, weapons, true)
            group("speed", dual and "main_speed off_speed" or "main_speed haste_melee")
            group("penetration", "expertise armorpen")
            defenseTab()
        end
    end

    all = true
    tab("all")
    local function physical()
        group("melee", melee)
        if hunter or mage then group("ranged", hunter and ranged or "rap") end
        group("weapon", weapons, true)
    end
    local function spells()
        group("spell", magic .. "healing")
        if school then group("schools", school, true) end
        if class ~= "WARRIOR" and class ~= "ROGUE" then group("recovery", "regen_cast regen_idle") end
        if class == "DRUID" and power ~= "MANA" then group(nil, "mana", true) end
    end
    local function defense()
        group("defense", "defense", true)
        group("mitigation", mitigation .. (shield and " block_value" or ""))
        group("resistance", resistance)
    end
    if shield or bear then defense() end
    if caster then spells(); physical() else physical(); spells() end
    if not shield and not bear then defense() end
    if hunter or class == "WARLOCK" then group("pet", pets, true) end
    return layout
end
