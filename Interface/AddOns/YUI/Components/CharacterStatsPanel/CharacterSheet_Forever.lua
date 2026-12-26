local _, addon = ...
local YUI = _G.YUI or addon
if not YUI or not YUI.IsForever then return end

local Forever, Data = YUI.CharacterStatsPanelForever, YUI.CharacterStatsPanelForeverData
local GUI, Event = YUI.GUI2, YUI.Event
local Security, Unit, Talent, PaperDoll = YUI.API.Security, YUI.API.Unit, YUI.API.Talent, YUI.API.PaperDoll
local L = YUI.Locale:Get("CharacterStatsPanel")
local Sheet = { refreshes = 0, writes = 0 }
Forever.Sheet = Sheet

local host, root, canvas, slider, tail, layout, hovered
local nativeScroll, measure, hitTip, hitOwner
local publicBonus, publicModifier
local lastColor = {}
local CACHE_BRIGHTNESS = .85
local top, rows, tabs = {}, {}, {}
local selected, offset, limit = 1, 0, 0
local currentPower, scrollDirty
local VISIBLE = 8
local unpack = unpack or table.unpack
local function Accessible(frame)
    if Security.IsSecretValue(frame) or not frame then return false end
    if frame.CanBeAccessedInContext then
        local allowed = frame:CanBeAccessedInContext()
        if Security.IsSecretValue(allowed) or not allowed then return false end
    end
    if frame.IsForbidden then
        local blocked = frame:IsForbidden()
        if Security.IsSecretValue(blocked) or blocked then return false end
    end
    return true
end

local function CanLayout(frame)
    if not Accessible(frame) then return false end
    if frame.CanChangeProtectedState then
        local allowed = frame:CanChangeProtectedState()
        if Security.IsSecretValue(allowed) or not allowed then return false end
    end
    if frame.IsProtected then
        local protected = frame:IsProtected()
        if Security.IsSecretValue(protected) or (protected and Security.InCombatLockdown()) then return false end
    end
    return true
end

local function PublicTrue(value)
    return not Security.IsSecretValue(value) and value == true
end

local function Def(id)
    return Data.byID[id] or Data.overviewByID[id]
end

-- 与 Camelot CharacterStatFrameScrollBoxBaseElementMixin 使用同一组 setter。
-- 分项只在悬停时请求原生汇总，避免把各类命中、暴击、急速的最大值当成当前分项。
local native = {
    hp = "HEALTH", power = "POWER", mana = "ALTERNATEMANA", movespeed = "MOVESPEED",
    str = "STRENGTH", agi = "AGILITY", sta = "STAMINA", int = "INTELLECT", spirit = "SPIRIT",
    ap = "ATTACK_AP", rap = "RANGED_ATTACK_AP", armorpen = "ARMORPEN", expertise = "EXPERTISE",
    main_damage = "MAINHAND_DAMAGE", off_damage = "OFFHAND_DAMAGE", ranged_damage = "RANGED_DAMAGE",
    main_speed = "ATTACK_ATTACKSPEED", off_speed = "ATTACK_ATTACKSPEED", ranged_speed = "RANGED_DAMAGE",
    hit_melee = "HITCHANCE", hit_ranged = "HITCHANCE", hit_spell = "HITCHANCE",
    crit_melee = "CRITCHANCE", crit_ranged = "CRITCHANCE", crit_spell = "CRITCHANCE",
    haste_melee = "HASTE", haste_ranged = "HASTE", haste_spell = "HASTE",
    healing = "SPELLHEALING", piercing = "SPELLPENETRATION", regen_cast = "MANAREGEN", regen_idle = "MANAREGEN",
    defense = "DEFENSE", armor = "ARMOR", dodge = "DODGE", parry = "PARRY", block = "BLOCK", block_value = "BLOCK",
    res_arcane = "ARCANE_RESIST", res_fire = "FIRE_RESIST", res_frost = "FROST_RESIST",
    res_nature = "NATURE_RESIST", res_shadow = "SHADOW_RESIST",
    pet_hp = "HEALTH", pet_armor = "ARMOR", pet_ap = "ATTACK_AP",
}
local pet = { pet_hp = "hp", pet_armor = "armor", pet_ap = "ap" }
local formatted = {
    power = true, movespeed = true, defense = true, main_damage = true, off_damage = true, ranged_damage = true,
    str = true, agi = true, sta = true, int = true, spirit = true, armor = true, ap = true, rap = true,
    res_arcane = true, res_fire = true, res_frost = true, res_nature = true, res_shadow = true,
}
local function NativeUpdate(frame, id)
    local entry = PAPERDOLL_STATINFO[native[id] or (id:match("^sp_") and "SPELLPOWER")]
    if entry then return pcall(entry.updateFunc, frame, pet[id] and "pet" or "player") end
end

-- 原生增减益色、武器伤害区间、防御上限和移速沿用客户端格式，不触碰原生控件池。
local function Ignore() end
local capture = { Show = Ignore, Hide = Ignore, Value = {
    SetText = function(self, value)
        if not Security.IsSecretValue(value) and (type(value) == "number" or (type(value) == "string" and value ~= "")) then
            self.text = value
        end
    end,
} }
local powerDef = { id = "power" }
local function Display(id)
    -- 脱战时沿用原生区间和资源格式，避免重复读取、格式化两端伤害。
    local useNative = formatted[id] and not Security.InCombatLockdown()
    if useNative and (id == "power" or id:match("_damage$")) then
        capture.Value.text = nil
        if NativeUpdate(capture, id) and capture.Value.text ~= nil then return capture.Value.text end
        useNative = false
    end
    local def = id == "power" and powerDef or Def(id)
    local display, value, mode, first, second, bonus, other = Forever.ReadCharacterSheetStat(Sheet, def)
    if mode then return nil, mode, first, second, bonus, other end
    -- 原生 setter 内含增益比较与合计运算，战斗中走原生文字格式化路径。
    if useNative then
        capture.Value.text = nil
        if NativeUpdate(capture, id) and capture.Value.text ~= nil then return capture.Value.text end
    end
    if id:match("_damage$") then return display end
    if not value then return nil end
    if id == "power" or id == "hp" or id == "mana" or id == "pet_hp" or id == "pet_armor" then return BreakUpLargeNumbers(value) end
    if id == "main_speed" or id == "off_speed" or id == "ranged_speed" then return string.format("%.2f", value) end
    if id == "regen_cast" or id == "regen_idle" then return math.floor(value) end
    if id == "block" or id == "movespeed" then return string.format("%d%%", math.floor(value + .5)) end
    if def.percent then return string.format("%.1f%%", value), nil, nil, nil, bonus, other end
    return value
end

-- 只读当前可见的玩家行。命中和急速的原生汇总取多个分项的最大值，不能替代分项。
local function MatchTotal(key)
    return function(_, data)
        return not Security.IsSecretValue(data) and data and not Security.IsSecretValue(data.unit)
            and data.unit == "player" and not Security.IsSecretValue(data.name) and data.name == key
    end
end
local totals = {
    ap = MatchTotal("ATTACK_AP"), rap = MatchTotal("RANGED_ATTACK_AP"),
    defense = MatchTotal("DEFENSE"), sp_all = MatchTotal("SPELLPOWER"),
}
local function NativeTotal(predicate)
    if not Accessible(nativeScroll) or not nativeScroll.FindFrameByPredicate then return end
    local row = nativeScroll:FindFrameByPredicate(predicate)
    if Accessible(row) and Accessible(row.Value) and PublicTrue(row:IsVisible()) then return row.Value:GetText() end
end

-- 原生 setter 可能 Hide/Show（例如德鲁伊切回法力）。只交给它可复用的数据表。
-- 真正的鼠标提示仍以属性格为 owner，仅读取当前版本提示函数需要的字段。
local tip = { Hide = Ignore, Show = Ignore, Value = { SetText = Ignore } }
local tipFields = {
    "tooltip", "tooltip2", "tooltip3", "tooltip4", "tooltipLabel", "unit", "lineWrap",
    "speed", "runSpeed", "flightSpeed", "swimSpeed", "minModifier", "bonusDamage",
    "damage", "attackSpeed", "dps", "offhandDamage", "offhandAttackSpeed",
}
local function OwnsTooltip(cell)
    if not Accessible(GameTooltip) then return false end
    return PublicTrue(GameTooltip:IsOwned(cell))
end

local function Leave(cell)
    if hovered ~= cell then return end
    hovered, cell.UpdateTooltip = nil, nil
    publicBonus, publicModifier = nil, nil
    if hitOwner == cell then
        hitOwner = nil
        hitTip:Hide()
    end
    if OwnsTooltip(cell) then Security.HideTooltip(GameTooltip) end
    tip.onEnterFunc, tip.UpdateTooltip = nil, nil
    for _, key in ipairs(tipFields) do cell[key], tip[key] = nil, nil end
    cell.highlight:Hide()
end

local function NativeTooltip(cell, id)
    if not NativeUpdate(tip, id) or Security.IsSecretValue(tip.onEnterFunc) then return false end
    for _, key in ipairs(tipFields) do
        local value = tip[key]
        if Security.IsSecretValue(value) then return false end
        cell[key] = value
    end
    if id == "piercing" and cell.display == 0 and not cell.tooltip and SPELL_PENETRATION_TOOLTIP then
        cell.tooltip = STAT_SPELL_PENETRATION .. " 0"
        cell.tooltip2 = string.format(SPELL_PENETRATION_TOOLTIP, 0, 0, 0)
    end
    if not (tip.onEnterFunc or cell.tooltip) then return false end
    local ok = pcall(tip.onEnterFunc or PaperDollStatTooltip, cell)
    -- 刷新由 Paint 合并，不允许原生回调在滚动复用后继续读取旧字段。
    cell.UpdateTooltip = nil
    return ok and OwnsTooltip(cell)
end

-- 两个受限值分别交给独立文字控件，绝不向共享 GameTooltip 写入受限内容。
local function HitPercent(text, value)
    if Security.IsSecretValue(value) then
        text.lastPublic = nil
        if pcall(text.SetFormattedText, text, "%.1f%%", value) then return end
        value = nil
    end
    if value == nil then value = L["forever.unavailable"] end
    if text.lastPublic == value then return end
    text.lastPublic = value
    if type(value) == "number" then text:SetText(string.format("%.1f%%", value)) else text:SetText(value) end
end

local function ShowHitTip(cell, first, bonus, other)
    if hitOwner ~= cell then
        if not CanLayout(hitTip) or not CanLayout(cell) then return end
        if OwnsTooltip(cell) then Security.HideTooltip(GameTooltip) end
        publicBonus, publicModifier = nil, nil
        hitTip:ClearAllPoints()
        hitTip:SetPoint("TOPRIGHT", cell, "TOPLEFT", -6, 0)
        hitTip.title:SetText(L[Def(cell.id).nameKey])
        hitOwner = cell
    end
    if hitTip.cached ~= cell.cached then
        hitTip.cached = cell.cached
        hitTip.note:SetShown(cell.cached)
        hitTip:SetHeight(cell.cached and 114 or 90)
        local brightness = cell.cached and CACHE_BRIGHTNESS or 1
        hitTip.total:SetTextColor(brightness, brightness, brightness)
    end
    if cell.live then HitPercent(hitTip.total, first) else HitPercent(hitTip.total, cell.display) end
    HitPercent(hitTip.bonus, bonus)
    HitPercent(hitTip.other, other)
    if not hitTip:IsShown() then hitTip:Show() end
end

local function ShowTooltip(cell, bonus, other)
    local id = cell.id
    if not id or not Sheet.watching or not Accessible(host) or not Accessible(GameTooltip) then return end
    local hit = native[id] == "HITCHANCE"
    if cell.display ~= nil and not cell.cached and not Security.InCombatLockdown() and NativeTooltip(cell, id) then
        if hit and not Security.IsSecretValue(bonus) and not Security.IsSecretValue(other)
            and type(bonus) == "number" and type(other) == "number" then
            publicBonus, publicModifier = bonus, other
            GameTooltip:AddLine(L[Def(id).nameKey])
            GameTooltip:AddDoubleLine(L["forever.sheet.hit_rating"], string.format("%.1f%%", bonus))
            GameTooltip:AddDoubleLine(L["forever.sheet.hit_modifier"], string.format("%.1f%%", other))
            GameTooltip:Show()
        end
        return
    end
    if not Accessible(GameTooltip) then return end
    local def = Def(id == "power" and "mana" or id)
    GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
    GameTooltip:SetText(id == "power" and cell.label:GetText() or L[def.nameKey])
    if not cell.live then
        GameTooltip:AddLine(cell.display ~= nil and tostring(cell.display) or L["forever.unavailable"], 1, 1, 1, true)
    end
    if cell.cached then GameTooltip:AddLine(L["forever.sheet.cached"], .75, .82, .9, true) end
    GameTooltip:Show()
end

-- 在原生外框内按设计尺寸等比缩放，原生列表、边框和锚点均不改写。
local GOLD, WHITE, IVORY = { 1, .85, .41 }, { 1, 1, 1 }, { 1, .94, .79 }
local VITAL = { 1, .88, .59 }
local schoolTint = {
    sp_arcane = { .83, .69, 1 }, sp_fire = { 1, .67, .44 }, sp_frost = { .53, .85, 1 },
    sp_shadow = { .82, .64, 1 }, sp_holy = { 1, .89, .6 }, sp_nature = { .55, .87, .53 },
    sp_frostfire = { .98, .73, .69 },
}
local icons = { RAGE = 132347, ENERGY = 132320, MANA = 134856, piercing = 135932, agi = 132306, movespeed = 132307 }
local function WeaponSlot(key)
    local definition = PaperDoll.GetSlotDefinition and PaperDoll.GetSlotDefinition(key)
    return definition and definition.slot.slotID
end
local weaponSlots = {
    main_damage = WeaponSlot("mainhand"), off_damage = WeaponSlot("offhand"), ranged_damage = WeaponSlot("ranged"),
}
local weaponIcons = {}

local function ReadWeaponIcon(slot)
    local item = YUI.API.Item
    if not item or not item.GetInventoryItemTexture then return end
    local ok, texture = pcall(item.GetInventoryItemTexture, "player", slot)
    if not ok or Security.IsSecretValue(texture) then return end
    if (type(texture) == "number" and texture > 0) or (type(texture) == "string" and texture ~= "") then
        return texture
    end
end

-- 只在伤害行可见时读取。缓存归本栏所有，不改工具箱共用的属性定义。
local function SetCellIcon(cell, id)
    local slot = weaponSlots[id]
    local icon = id == "power" and (icons[currentPower] or icons.MANA) or icons[id] or Def(id).icon
    if slot then
        local texture = weaponIcons[slot]
        if texture == nil then
            texture = ReadWeaponIcon(slot) or false
            weaponIcons[slot] = texture
        end
        if texture then
            if cell.iconTexture == texture then return end
            local ok, loaded = pcall(cell.icon.SetTexture, cell.icon, texture)
            if ok and PublicTrue(loaded) then
                cell.iconTexture = texture
                return
            end
            weaponIcons[slot], cell.iconTexture = false, nil
        end
    end
    if cell.iconTexture ~= icon then
        cell.icon:SetTexture(icon)
        cell.iconTexture = icon
    end
end

local aliases = {
    hit_spell = "hit_melee", hit_ranged = "hit_melee", crit_spell = "crit_melee", crit_ranged = "crit_melee",
    haste_spell = "haste_melee", haste_ranged = "haste_melee",
}
local titles = {
    spell = true, defense = true, melee = true, ranged = true, pet = true, healing = true, resistance = true,
}
local function Title(key)
    return L[(titles[key] and "forever.overview." or "forever.sheet.") .. key]
end

local function Label(id, page)
    if id == "power" then return currentPower ~= "MANA" and _G[currentPower] or L["forever.stat.mana.short"] end
    if id == "sta" or id == "spirit" or id == "movespeed" or id == "main_damage" or id == "off_damage" then
        return Title(id)
    end
    if id == "ranged_damage" and layout.class == "MAGE" then return Title("ranged") end
    if id:match("^res_") or (schoolTint[id] and page ~= "output" and id ~= "sp_frostfire") then
        return Title(id:match("_(.+)"))
    end
    if page == "spell" or page == "all" or page == "ranged" then id = aliases[id] or id end
    return L[Def(pet[id] or id).shortKey]
end

-- 矩形按图集像素给出。图标、文字、命中区域和提示仍各自独立。
local atlas, numberFont
local art = {
    leather = { .5, .5, 255, 511 },
    hp = { 260, 4, 248, 40 }, MANA = { 260, 48, 248, 40 },
    RAGE = { 260, 92, 248, 40 }, ENERGY = { 260, 136, 248, 40 },
    stripe = { 260, 180, 248, 32 }, hover = { 260, 216, 248, 32 },
    selected = { 260, 252, 144, 72 }, normal = { 260, 328, 144, 72 }, focus = { 260, 404, 144, 72 },
    rim = { 410, 252, 96, 96 }, rule = { 410, 354, 96, 12 }, divider = { 410, 370, 6, 72 },
    tail = { 260, 480, 248, 30 },
}

local function SetSlice(tex, rect, flip)
    local x, y, w, h = unpack(rect)
    local left, right = x / 512, (x + w) / 512
    if flip then left, right = right, left end
    tex:SetTexCoord(left, right, y / 512, (y + h) / 512)
end

local function Slice(parent, layer, rect, flip)
    local tex = GUI:CreateTexture(parent, { layer = layer, texture = atlas })
    SetSlice(tex, rect, flip)
    return tex
end

local function Surround(tex, anchor, x, topInset, bottomInset)
    tex:SetPoint("TOPLEFT", anchor, "TOPLEFT", -x, topInset)
    tex:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", x, -bottomInset)
end

local function SetFont(text, size, numeric)
    if not (numeric and numberFont and text:SetFont(numberFont, size, "")) then
        text:SetFont(GameFontNormal:GetFont(), size, "OUTLINE")
    end
end

local function Text(parent, size, align, color, numeric)
    local text = GUI:CreateText(parent, "", size, nil, align)
    text.gui2ColorKey = nil
    SetFont(text, size, numeric)
    text:SetWordWrap(false)
    text:SetMaxLines(1)
    text:SetShadowColor(0, 0, 0, .95)
    text:SetShadowOffset(1, numeric and -1.5 or -1)
    text:SetTextColor(unpack(color or GOLD))
    return text
end

-- 未裁剪宽度包含当前文字缩放。只测公开文字，隐藏的复用行不参与测量。
local function NaturalWidth(text)
    local width = text:GetUnboundedStringWidth()
    if Security.IsSecretValue(width) or not width or width <= 0 then return end
    return width / (text.sheetScale or 1)
end

local function Fit(text, natural, budget, size)
    local scale = 1
    if natural and natural > budget then
        scale = math.max(1, math.floor(size * budget / natural)) / size
    end
    if scale ~= (text.sheetScale or 1) then
        text:SetTextScale(scale)
        text.sheetScale = scale
    end
end

-- 战斗中的数字及依附它的标签可能连宽度也受限。独立测量公开样本。
local sampleWidths = {}
local function MeasurePublic(value, size, numeric)
    SetFont(measure, size, numeric)
    measure:SetText(value)
    return NaturalWidth(measure)
end

local function LiveSample(cell, mode)
    local id = cell.id
    if mode == "range" then return "88888.8–88888.8" end
    if cell.numberSize == 21 then return "8,888,888" end
    if id:match("_speed$") then return "88.88" end
    if mode == "per_second" then return "8888.8" end
    -- 受限时只用公开量级选择测宽样本，实时值始终由原生控件显示。
    local last = Sheet.foreverLastPublicStats
    local magnitude = last and last[id]
    magnitude = not Security.IsSecretValue(magnitude) and type(magnitude) == "number" and math.abs(magnitude) or 0
    if id == "block" or id == "movespeed" then return "888%" end
    if Def(id).percent then
        return magnitude >= 75 and "888.8%" or "88.8%"
    end
    if mode == "native" then
        if magnitude >= 50000 then return "888,888" end
        return magnitude >= 5000 and "88,888" or "8,888"
    end
    return magnitude >= 50000 and "888888" or "88888"
end

local function FitCell(cell, sample)
    if cell.measuredScale ~= canvas.sheetScale then
        cell.measuredScale, cell.labelWidth = canvas.sheetScale, nil
    end
    local labelWidth, numberWidth = cell.labelWidth
    if sample then
        labelWidth = labelWidth or MeasurePublic(cell.labelText, 17, false)
        local widths = sampleWidths[cell.numberSize]
        if not widths then widths = {}; sampleWidths[cell.numberSize] = widths end
        numberWidth = widths[sample] or MeasurePublic(sample, cell.numberSize, true)
        widths[sample] = numberWidth
    else
        labelWidth = labelWidth or NaturalWidth(cell.label) or MeasurePublic(cell.labelText, 17, false)
        numberWidth = NaturalWidth(cell.number) or MeasurePublic(cell.display or L["forever.unavailable"], cell.numberSize, true)
    end
    if not labelWidth or not numberWidth then return end
    cell.labelWidth = labelWidth
    -- 双列给两字标签保留原字号，长译名与数字按比例让位，避免数字挤掉整个标签。
    local room = cell.textRoom
    local labelBudget = math.min(labelWidth, math.max(36, room * labelWidth / (labelWidth + numberWidth)))
    -- 命中保留两字标签所需的宽度，长译名先让出空间，避免同一百分比进战后降字号。
    if native[cell.id] == "HITCHANCE" and numberWidth <= room - 34 then
        labelBudget = math.min(labelWidth, room - numberWidth)
    end
    Fit(cell.label, labelWidth, labelBudget, 17)
    Fit(cell.number, numberWidth, room - labelBudget, cell.numberSize)
end

local function PaintLive(cell, mode, first, second)
    if mode == "native" then
        cell.number:SetText(first)
        return true
    end
    local def = cell.id == "power" and powerDef or Def(cell.id)
    return Forever.PaintCharacterSheetStat(Sheet.render, cell.number, def, mode, first, second)
end

local function SetCached(cell, cached)
    local tint = cached and lastColor[cell.id] or nil
    if cell.cached == cached and cell.cacheTint == tint then return end
    cell.cached, cell.cacheTint = cached, tint
    -- 原生增减益通过内嵌色码着色。缓存只有公开数字，按最近的色相降低 RGB，保持不透明。
    if tint then
        local r, g, b = tint:match("(%x%x)(%x%x)(%x%x)")
        local scale = CACHE_BRIGHTNESS / 255
        cell.number:SetTextColor(tonumber(r, 16) * scale, tonumber(g, 16) * scale, tonumber(b, 16) * scale)
        return
    end
    local brightness = cached and CACHE_BRIGHTNESS or 1
    cell.number:SetTextColor(brightness, brightness, brightness)
end

local function PaintValue(cell, refit, value, mode, first, second)
    local cached = false
    local restricted = mode ~= nil
    if mode == "restricted" then
        local predicate = totals[cell.id]
        mode = nil
        if predicate then
            local ok, text = pcall(NativeTotal, predicate)
            if ok and Security.IsSecretValue(text) then
                mode, first = "native", text
            elseif ok and type(text) == "string" and text ~= "" then
                value, restricted = text, false
            end
        end
    end
    if mode then
        local ok, painted = pcall(PaintLive, cell, mode, first, second)
        if ok and painted then
            local changed = cell.live ~= mode
            SetCached(cell, false)
            cell.display, cell.live, cell.paintedAt = nil, mode, Sheet.refreshes
            if refit or changed then FitCell(cell, LiveSample(cell, mode)) end
            Sheet.writes = Sheet.writes + 1
            return changed
        end
    end
    if restricted then
        value = Forever.CachedSheetText(Sheet, cell.id == "power" and powerDef or Def(cell.id))
        cached = value ~= nil
    end
    if cell.paintedAt and not cell.live and cell.display == value and cell.cached == cached then
        if refit then FitCell(cell) end
        return
    end
    if not restricted and formatted[cell.id] then
        lastColor[cell.id] = type(value) == "string" and value:match("^|c%x%x(%x%x%x%x%x%x)") or nil
    end
    SetCached(cell, cached)
    cell.display, cell.paintedAt, cell.live = value, Sheet.refreshes, nil
    cell.number._yuiStatsTextIsSecret = nil
    cell.number:SetText(value or L["forever.unavailable"])
    FitCell(cell)
    Sheet.writes = Sheet.writes + 1
    return true
end

local function Paint(cell, refit, entering)
    if not cell.id then return end
    local value, mode, first, second, bonus, other = Display(cell.id)
    local changed = PaintValue(cell, refit, value, mode, first, second)
    if cell ~= hovered or not (entering or hitOwner == cell or OwnsTooltip(cell)) then return end
    if native[cell.id] == "HITCHANCE" then
        if Security.InCombatLockdown() or cell.live or cell.cached or not cell.display
            or Security.IsSecretValue(bonus) or Security.IsSecretValue(other) then
            -- 即使主栏仍是同一份缓存，悬停中的分项也要随合并刷新更新。
            ShowHitTip(cell, first, bonus, other)
            return
        end
        changed = changed or publicBonus ~= bonus or publicModifier ~= other
    end
    if entering or changed or hitOwner == cell then
        if not entering then
            Leave(cell)
            hovered = cell
            cell.highlight:Show()
        end
        ShowTooltip(cell, bonus, other)
    end
end

local function Enter(cell)
    if not cell.id or not Sheet.watching or not Accessible(host) or not Accessible(GameTooltip) then return end
    if hovered then Leave(hovered) end
    hovered = cell
    cell.highlight:Show()
    if native[cell.id] == "HITCHANCE" then Paint(cell, false, true) else ShowTooltip(cell) end
end

local function Heading(row)
    local frame = GUI:CreateFrame(row, { allPoints = true })
    frame.label = Text(frame, 17, "CENTER", IVORY)
    frame.label:SetPoint("CENTER")
    local left = Slice(frame, "ARTWORK", art.rule)
    left:SetHeight(12)
    left:SetPoint("LEFT")
    left:SetPoint("RIGHT", frame.label, "LEFT", -9, 0)
    local right = Slice(frame, "ARTWORK", art.rule, true)
    right:SetHeight(12)
    right:SetPoint("RIGHT")
    right:SetPoint("LEFT", frame.label, "RIGHT", 9, 0)
    return frame
end

local function NewCell(row, vital)
    local cell = GUI:CreateFrame(row)
    cell:SetMouseMotionEnabled(true)
    cell:SetScript("OnEnter", Enter)
    cell:SetScript("OnLeave", Leave)
    cell.bg = Slice(cell, "BACKGROUND", vital and art.hp or art.stripe)
    if vital then Surround(cell.bg, cell, 2, 2, 2) else cell.bg:SetAllPoints() end
    cell.highlight = Slice(cell, "BORDER", art.hover)
    cell.highlight:SetAllPoints()
    cell.highlight:Hide()
    -- 固定 GUI2 圆角方形，省去按钮交互、冷却及禁用层。
    local slot = GUI:CreateFrame(cell)
    slot.icon = GUI:CreateIcon(slot, { fillParent = true, crop = false })
    GUI:ApplyIconAppearance(slot, { size = vital and 24 or 20, shape = "roundedSquare", border = "none", zoom = .05 })
    slot:SetPoint("LEFT", vital and 6 or 4, 0)
    cell.icon = slot.icon
    local inset = vital and 5 or 4
    Surround(Slice(slot, "OVERLAY", art.rim), slot, inset, inset, inset)
    cell.label = Text(cell, 17, "LEFT")
    cell.label:SetPoint("LEFT", slot, "RIGHT", vital and 9 or 5, 0)
    cell.numberSize = vital and 21 or 17
    cell.number = Text(cell, cell.numberSize, "RIGHT", WHITE, true)
    cell.number:SetPoint("RIGHT", vital and -9 or -3, 0)
    cell.label:SetPoint("RIGHT", cell.number, "LEFT", -2, 0)
    return cell
end

local function NewRow(kind)
    local row = GUI:CreateFrame(canvas, { width = 265 })
    if kind == "body" then row.heading = Heading(row) end
    row.left = NewCell(row, kind == "vital")
    if kind ~= "vital" then
        row.right = NewCell(row)
        row.right:SetPoint("TOPLEFT", row, "TOP", 5, 0)
        row.right:SetPoint("BOTTOMRIGHT")
        row.divider = Slice(row, "BACKGROUND", art.divider)
        row.divider:SetWidth(3)
        row.divider:SetPoint("TOP")
        row.divider:SetPoint("BOTTOM")
    end
    return row
end

local function Bind(cell, id, page, wide, striped, width)
    if hovered == cell then Leave(cell) end
    cell.id = id
    if not id then cell:Hide(); return end
    cell:Show()
    local vital = id == "hp" or id == "power"
    local color = vital and VITAL or (wide and schoolTint[id]) or GOLD
    cell.label:SetTextColor(unpack(color))
    local label = Label(id, page)
    if cell.labelText ~= label then
        cell.labelText, cell.labelWidth = label, nil
        cell.label:SetText(label)
    end
    -- 扣除左侧图标及间距、右边距、文字间隔和像素取整余量。
    cell.textRoom = width - (vital and 52 or wide and 45 or 36)
    SetCellIcon(cell, id)
    if id == "power" then
        SetSlice(cell.bg, art[currentPower] or art.MANA)
    elseif id ~= "hp" then
        cell.bg:SetShown(striped == true)
    end
    Paint(cell, true)
end

local function BindRow(row, spec, y, height, page, striped)
    row.spec = spec
    if not spec then row:Hide(); return end
    local width = page == "all" and 257 or 265
    -- 「全部」滚动时八行几何不变，只换内容。
    if row.y ~= y then
        row.y = y
        row:SetPoint("TOPLEFT", 16, -y)
    end
    if row.width ~= width or row.height ~= height then
        row.width, row.height = width, height
        row:SetSize(width, height)
    end
    row:Show()
    if row.heading then row.heading:SetShown(spec.title ~= nil) end
    if spec.title then
        row.heading.label:SetText(Title(spec.title))
        if row.left then
            Bind(row.left)
            Bind(row.right)
            row.divider:Hide()
        end
        return
    end
    local left, right = row.left, row.right
    local wide = spec.wide == true
    if row.wide ~= wide then
        row.wide = wide
        left:ClearAllPoints()
        left:SetPoint("TOPLEFT")
        left:SetPoint("BOTTOMRIGHT", row, wide and "BOTTOMRIGHT" or "BOTTOM", wide and 0 or -5, 0)
    end
    -- 复用行在整行与双列之间切换时才调整字号和留白。
    if right and left.wide ~= spec.wide then
        left.wide = spec.wide
        left.numberSize = spec.wide and 18 or 17
        SetFont(left.number, left.numberSize, true)
        left.label:SetPoint("LEFT", left.icon, "RIGHT", spec.wide and 10 or 5, 0)
        left.number:SetPoint("RIGHT", spec.wide and -7 or -3, 0)
    end
    local column = width / 2 - 5
    Bind(left, spec.left, page, spec.wide, striped, spec.wide and width or column)
    if right then
        row.divider:SetShown(not spec.wide)
        Bind(right, spec.right, page, false, false, column)
    end
end

local function BindPage()
    if hovered then Leave(hovered) end
    local page = layout[selected]
    local y, stripe = 244, false
    for i, row in ipairs(rows) do
        local spec = page[offset + i]
        local height = page.name == "all" and 31 or (spec and spec.title and 28 or spec and spec.wide and 32 or 34)
        stripe = spec and spec.wide and not stripe or false
        BindRow(row, spec, y, height, page.name, stripe)
        y = y + height
    end
end

local function CanNavigate()
    return Sheet.watching and layout and CanLayout(host) and CanLayout(root) and PublicTrue(root:IsVisible())
end

local function OnScroll(firstIndex)
    local nextOffset = firstIndex - 1
    if offset == nextOffset then return end
    if not CanNavigate() then
        scrollDirty = true
        return
    end
    local previous = hovered
    offset = nextOffset
    BindPage()
    if previous and previous.id and PublicTrue(previous:IsVisible()) and PublicTrue(previous:IsMouseOver()) then
        Enter(previous)
    end
end

local function UpdatePage()
    limit = math.max(0, #layout[selected] - VISIBLE)
    offset, scrollDirty = math.min(offset, limit), nil
    slider:SetScrollState(offset + 1, #layout[selected], VISIBLE, true)
    tail:SetShown(limit == 0)
    BindPage()
end

local function SelectPage(index)
    selected, offset = index, 0
    for i, button in ipairs(tabs) do
        local active = i == index
        button:SetHeight(active and 32 or 29)
        local title = Title(layout[i].name)
        if button.title ~= title then
            button.title = title
            button.label:SetText(title)
            Fit(button.label, NaturalWidth(button.label), 59, 16)
        end
        button.active:SetShown(active)
        button.normal:SetShown(not active)
        button.label:SetTextColor(active and 1 or .85, active and .87 or .74, active and .42 or .56)
    end
    UpdatePage()
end

local function OnTab(button)
    if button.index ~= selected and CanNavigate() then SelectPage(button.index) end
end

local function BuildHitTip()
    -- 脱战预建一份。固定左右列，不测量受限文字，也不改写暴雪提示行。
    local panel = GUI:CreatePanel(canvas, {
        width = 300, height = 90, surface = "color.surface.popup", border = "color.popup.border",
    })
    panel:Hide()
    panel:EnableMouse(false)
    panel:SetFrameStrata("TOOLTIP")
    panel:SetClampedToScreen(true)
    local function Line(y, label, size)
        local name = Text(panel, size, "LEFT")
        name:SetPoint("TOPLEFT", 12, -y)
        if label then name:SetText(L[label]) end
        local value = Text(panel, 17, "RIGHT", WHITE, true)
        value:SetPoint("TOPRIGHT", -12, -y)
        return value, name
    end
    panel.total, panel.title = Line(10, nil, 17)
    panel.bonus = Line(36, "forever.sheet.hit_rating", 16)
    panel.other = Line(60, "forever.sheet.hit_modifier", 16)
    panel.note = Text(panel, 14, "LEFT", IVORY)
    panel.note:SetPoint("TOPLEFT", 12, -86)
    panel.note:SetText(L["forever.sheet.cached"])
    return panel
end

local function Build()
    atlas = YUI.Assets:Component("CharacterStatsPanel", "character-sheet-forever.png")
    if YUI.Assets:IsBundleAvailable("sharedmedia-fonts") then
        numberFont = YUI.Assets:Bundle("sharedmedia-fonts", "YUI Inter Bold.ttf")
    end
    root = GUI:CreateFrame(host, { allPoints = true })
    root:Hide()
    root:SetFrameLevel(host:GetFrameLevel() + 12)
    root:EnableMouse(true)
    root:EnableMouseWheel(true)
    root:SetScript("OnMouseWheel", function(_, delta)
        if limit > 0 and CanNavigate() then slider:SetScrollState(offset + 1 - delta, #layout[selected], VISIBLE) end
    end)
    local base = GUI:CreateTexture(root, nil, "BACKGROUND")
    base:SetColorTexture(.105, .063, .033)
    base:SetAllPoints()
    Slice(root, "BORDER", art.leather):SetAllPoints()
    canvas = GUI:CreateFrame(root, { width = 297, height = 519 })
    canvas:SetPoint("CENTER")
    hitTip = BuildHitTip()
    measure = Text(canvas, 17, "LEFT")
    measure:Hide()
    top[1], top[2] = NewRow("vital"), NewRow("vital")
    for i = 3, 5 do top[i] = NewRow("pair") end
    local baseline = GUI:CreateTexture(canvas, nil, "ARTWORK")
    baseline:SetColorTexture(.62, .45, .22)
    baseline:SetSize(269, 1)
    baseline:SetPoint("TOP", canvas, "TOP", 0, -236)
    for i = 1, 4 do
        local button = GUI:CreateButtonFrame(canvas, { width = 65, height = 32, clicks = "LeftButtonUp", onClick = OnTab })
        button.index = i
        button:SetPoint("BOTTOMLEFT", canvas, "TOPLEFT", 14 + (i - 1) * 68, -236)
        button.normal = Slice(button, "BACKGROUND", art.normal)
        button.active = Slice(button, "ARTWORK", art.selected)
        Surround(button.normal, button, 3, 3, 1)
        Surround(button.active, button, 3, 3, 1)
        Surround(Slice(button, "HIGHLIGHT", art.focus), button, 3, 3, 1)
        button.label = Text(button, 16, "CENTER")
        button.label:SetPoint("CENTER")
        tabs[i] = button
    end
    for i = 1, VISIBLE do rows[i] = NewRow("body") end
    slider = GUI:CreateVirtualScrollBar(canvas, {
        width = 10, height = 248, trackPixels = 5, thumbPixels = 5, onFirstIndexChanged = OnScroll,
        trackColor = "color.border.subtle", thumbColor = "color.state.warning",
    })
    slider:SetPoint("TOPRIGHT", -5, -244)
    tail = Slice(canvas, "ARTWORK", art.tail)
    tail:SetPoint("BOTTOM", 0, 19)
    tail:SetSize(160, 20)
end

local function PaintRows(list, refit, refreshWeapons)
    for _, row in ipairs(list) do
        if row.spec and row.spec.left then
            -- 换成同类武器时布局不变，整行的伤害图标仍需更新。
            if refreshWeapons and weaponSlots[row.spec.left] then SetCellIcon(row.left, row.spec.left) end
            Paint(row.left, refit)
            if row.spec.right then Paint(row.right, refit) end
        end
    end
end

-- 隐藏时写入的文字即使读回原文、宽高正常，也可能没有显示。仅在开窗后补绘一次。
local function OpeningTextState(number)
    if not Accessible(number) then return end
    local text = number:GetText()
    if Security.IsSecretValue(text) then return end
    if text == nil or text == "" then return false, true end
    local width = number:GetStringWidth()
    if not Security.IsSecretValue(width) then return true, width == 0 end
end

local function RedrawOpeningCell(cell)
    -- 同一轮已写入新值的格子直接沿用。受限文字不回读、不清空。
    if not cell.paintedAt or cell.paintedAt == Sheet.refreshes or cell.live or cell.number._yuiStatsTextIsSecret then return end
    local ok, hasText, refit = pcall(OpeningTextState, cell.number)
    if not ok or hasText == nil then return end
    -- 同值 SetText 可能被忽略，先清空再还原。正常宽度复用原字号和缩放。
    if hasText then cell.number:SetText("") end
    cell.number:SetText(cell.display or L["forever.unavailable"])
    if refit then FitCell(cell) end
    cell.paintedAt = Sheet.refreshes
    Sheet.writes = Sheet.writes + 1
end

local function RedrawOpeningRows(list)
    for _, row in ipairs(list) do
        if row.spec and row.spec.left then
            RedrawOpeningCell(row.left)
            if row.spec.right then RedrawOpeningCell(row.right) end
        end
    end
end

local owner, loadOwner = {}, {}
local player = { unit = "player" }
local identityDirty, sizeDirty, powerDirty, weaponDirty, checkPane, redrawOpening
local preparedClass, preparedPreset
local function NativeRegion(frame, parent)
    if not Accessible(frame) then return false end
    if parent and frame.GetParent then
        local actual = frame:GetParent()
        if Security.IsSecretValue(actual) or actual ~= parent then return false end
    end
    if frame.GetAlpha then
        local alpha = frame:GetAlpha()
        if Security.IsSecretValue(alpha) or type(alpha) ~= "number" or alpha <= 0 then return false end
    end
    return true
end

-- 只跟随原生属性容器。其他界面可能保留全局名但替换、移走或淡出列表。
local function NativePane()
    local character = _G.CharacterFrame
    if not Accessible(character) or host ~= _G.CharacterStatsPaneScrollBox or not NativeRegion(host, character)
        or host.ScrollBox ~= nativeScroll or not NativeRegion(nativeScroll, host)
        or (nativeScroll.IsShown and not PublicTrue(nativeScroll:IsShown())) then return false end
    if UIParent and character.GetParent then
        local parent = character:GetParent()
        if Security.IsSecretValue(parent) or parent ~= UIParent then return false end
    end
    if host.GetName and host:GetName() ~= "CharacterStatsPaneScrollBox" then return false end
    if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return false end
    local native = YUI.NativeInterface
    if native and native.GetWindowEnhancementController and native:GetWindowEnhancementController("character") then return false end
    local overlays = YUI.CharacterEquipmentOverlays
    local check = overlays and (overlays.IsCharacterSheetSkinned or overlays.IsSuppressed)
    return not check or not check(overlays)
end

local function Compatible()
    local ok, native = pcall(NativePane)
    return ok and native == true
end

local function FitCanvas()
    local width, height = host:GetSize()
    if Security.IsSecretValue(width) or Security.IsSecretValue(height)
        or type(width) ~= "number" or type(height) ~= "number" or width < 100 or height < 180 then return end
    local scale = math.min(width / 297, height / 519)
    local changed = canvas.sheetScale ~= scale
    if changed then
        canvas:SetScale(scale)
        canvas.sheetScale = scale
        sampleWidths = {}
    end
    sizeDirty = false
    return true, changed
end

-- 首次开窗也可能处于战斗中。只在脱战准备时采一次可能需要 Lua 合计的玩家属性。
local aggregateIDs = { "ap", "rap", "hit_melee", "hit_spell", "hit_ranged", "haste_ranged",
    "defense", "sp_all", "sp_frostfire" }
local function Prepare()
    if Security.InCombatLockdown() or not CanLayout(host) or not Compatible() then return end
    if not root then Build() end
    if not CanLayout(root) then return end
    if not canvas.sheetScale then FitCanvas() end
    preparedClass, preparedPreset = Forever.ResolvePreset(Sheet)
    for _, id in ipairs(aggregateIDs) do Forever.ReadCharacterSheetStat(Sheet, Def(id)) end
end

local Stop, Queue
local function Refresh()
    Sheet.pendingRefresh = nil
    if not Sheet.watching then return end
    local combat = Security.InCombatLockdown()
    if not CanLayout(host) or (root and not CanLayout(root)) then
        Sheet.waitingForRegen = combat
        return
    end
    if not PublicTrue(host:IsVisible()) then return end
    if host ~= _G.CharacterStatsPaneScrollBox or host.ScrollBox ~= nativeScroll then Stop(); return end
    if checkPane then
        checkPane = nil
        if not Compatible() then Stop(); return end
    end
    if not root then
        if combat then return end
        Build()
        if not CanLayout(root) then return end
    end
    local shown = root:IsShown()
    if Security.IsSecretValue(shown) then return end
    local refit = false
    if sizeDirty and not combat then
        local valid
        valid, refit = FitCanvas()
        if not valid then root:Hide(); return end
    end
    if not canvas.sheetScale then return end
    -- 战斗中变身只更新资源行，不重新识别天赋或调整整页结构。
    local powerChanged = false
    if powerDirty then
        local _, power = Unit.GetPowerType("player")
        if not Security.IsSecretValue(power) and power and power ~= currentPower then
            currentPower = power
            powerChanged = true
        end
        powerDirty = false
    end
    local dual = layout and layout.dual
    local refreshWeapons = not layout or weaponDirty
    if refreshWeapons then
        dual = PaperDoll.IsForeverDualWielding()
        if refreshWeapons == true or layout.dual ~= dual then
            for slot in pairs(weaponIcons) do weaponIcons[slot] = nil end
        else
            weaponIcons[refreshWeapons] = nil
        end
        weaponDirty = nil
    end
    local rebound = false
    if identityDirty and (not combat or not shown) then
        if not combat then preparedClass, preparedPreset = Forever.ResolvePreset(Sheet) end
        local class, preset = preparedClass, preparedPreset
        if not preset then root:Hide(); return end
        currentPower = currentPower or "MANA"
        if not layout or layout.class ~= class or layout.preset ~= preset.id or layout.power ~= currentPower
            or (not shown and layout.dual ~= dual) then
            local page = shown and layout and layout.preset == preset.id and selected or 1
            layout = Forever.BuildSheetLayout(class, preset.id, currentPower, dual)
            BindRow(top[1], layout.top[1], 16, 35)
            BindRow(top[2], layout.top[2], 54, 35)
            -- 三行沿用原基础区的下边界，页签和正文无需移动。
            for i = 3, 5 do BindRow(top[i], layout.top[i], 95 + (i - 3) * 32, 32) end
            SelectPage(page)
            rebound = true
        elseif not shown and (selected ~= 1 or offset ~= 0) then
            SelectPage(1)
        end
        identityDirty = false
    end
    if not layout then return end
    if not rebound then
        if powerChanged then Bind(top[2].left, "power", nil, true, false, 265) end
        PaintRows(top, refit)
        if layout.dual ~= dual then
            -- 战斗换武器也只重绑本栏已有的正文控件，保留页签并收紧滚动范围。
            layout = Forever.BuildSheetLayout(layout.class, layout.preset, layout.power, dual)
            UpdatePage()
        else
            if scrollDirty then
                slider:SetScrollState(offset + 1, #layout[selected], VISIBLE, true)
                scrollDirty = nil
            end
            PaintRows(rows, refit, refreshWeapons)
        end
    end
    if not shown then
        root:Show()
        -- 战斗中不回读控件，沿用脱战事件；其余情况与原生更新共用一个计时器。
        if not redrawOpening and not combat then Queue() end
        redrawOpening = true
    elseif redrawOpening and not combat then
        redrawOpening = nil
        RedrawOpeningRows(top)
        RedrawOpeningRows(rows)
    end
    Sheet.refreshes = Sheet.refreshes + 1
end

Queue = function()
    if Sheet.watching and not Sheet.waitingForRegen and not Sheet.pendingRefresh then
        Sheet.pendingRefresh = C_Timer.NewTimer(.10, Refresh)
    end
end

local function EquipmentChanged(_, slot)
    -- 单槽事件仅失效该槽。多个槽位同时更换或事件参数受限时，合并为一次完整检查。
    if Security.IsSecretValue(slot) or type(slot) ~= "number" then
        weaponDirty = true
    elseif slot == weaponSlots.main_damage or slot == weaponSlots.off_damage or slot == weaponSlots.ranged_damage then
        if not weaponDirty then weaponDirty = slot
        elseif weaponDirty ~= slot then weaponDirty = true end
    end
    Queue()
end

local function IdentityChanged(event, configID)
    if event == "TRAIT_CONFIG_UPDATED" and Talent.IsAppliedTraitConfigUpdate
        and not Talent.IsAppliedTraitConfigUpdate(configID) then return end
    identityDirty = true
    if event == "PLAYER_REGEN_ENABLED" then Sheet.waitingForRegen, checkPane, weaponDirty = nil, true, true end
    if event == "UNIT_DISPLAYPOWER" or event == "PLAYER_REGEN_ENABLED" then powerDirty = true end
    Queue()
end

local function HideRoot()
    if not root or Sheet.watching then return end
    if CanLayout(root) then
        root:Hide()
    elseif Security.InCombatLockdown() then
        Event:Once("PLAYER_REGEN_ENABLED", HideRoot, owner)
    end
end

Stop = function()
    if not Sheet.watching then return end
    Sheet.watching, Sheet.waitingForRegen = false, nil
    redrawOpening = nil
    Event:OffOwner(owner)
    if Sheet.pendingRefresh then Sheet.pendingRefresh:Cancel(); Sheet.pendingRefresh = nil end
    if hovered then Leave(hovered) end
    HideRoot()
end

local function Start()
    if not Sheet.selections or Sheet.watching or not Accessible(host) or not PublicTrue(host:IsVisible()) then return end
    if not Compatible() then return end
    Event:OffOwner(loadOwner)
    Event:OffOwner(owner)
    Sheet.watching, identityDirty, sizeDirty, powerDirty, weaponDirty = true, true, true, true, true
    Sheet.waitingForRegen = Security.InCombatLockdown() and
        (not root or not canvas.sheetScale or not preparedPreset or not CanLayout(host) or not CanLayout(root))
    Event:On("PLAYER_REGEN_DISABLED", Queue, owner)
    Event:On("PLAYER_REGEN_ENABLED", IdentityChanged, owner)
    Event:On("PLAYER_EQUIPMENT_CHANGED", EquipmentChanged, owner)
    Event:On("PLAYER_TALENT_UPDATE", IdentityChanged, owner)
    Event:On("ACTIVE_TALENT_GROUP_CHANGED", IdentityChanged, owner)
    Event:On("ACTIVE_COMBAT_CONFIG_CHANGED", IdentityChanged, owner)
    Event:On("TRAIT_CONFIG_UPDATED", IdentityChanged, owner)
    Event:On("UNIT_DISPLAYPOWER", IdentityChanged, owner, player)
    Event:On("UNIT_MAXPOWER", Queue, owner, player)
    Event:On("UNIT_PET", Queue, owner, player)
    Event:On("PET_STATS_UPDATE", Queue, owner)
    if not Sheet.waitingForRegen then Refresh() end
    -- 同一轮打开窗口的其他钩子可能随后接管列表，下次合并刷新只复核一次。
    checkPane = true
end

local function CanHook(frame)
    if not Accessible(frame) or type(frame.HookScript) ~= "function" then return false end
    local aspect = Enum and Enum.ForbiddenAspect and Enum.ForbiddenAspect.ScriptBindings
    if aspect and frame.HasAnyForbiddenAspects then
        local blocked = frame:HasAnyForbiddenAspects(aspect)
        if Security.IsSecretValue(blocked) or blocked ~= false then return false end
    end
    return true
end

local function Attach()
    local pane = _G.CharacterStatsPaneScrollBox
    if not CanHook(pane) or type(pane.IsVisible) ~= "function"
        or type(pane.GetSize) ~= "function" or type(pane.GetFrameLevel) ~= "function"
        or not (pane.ScrollBox and PAPERDOLL_STATINFO and PaperDollFrame_UpdateStats) then return end
    Event:OffOwner(loadOwner)
    if Security.InCombatLockdown() then
        Event:On("PLAYER_REGEN_ENABLED", Attach, loadOwner)
        return
    end
    if not CanLayout(pane) then return end
    host, nativeScroll = pane, pane.ScrollBox
    host:HookScript("OnShow", Start)
    host:HookScript("OnHide", Stop)
    host:HookScript("OnSizeChanged", function()
        sizeDirty, checkPane = true, true
        Queue()
    end)
    if CanHook(nativeScroll) then
        nativeScroll:HookScript("OnHide", function()
            if Sheet.watching then checkPane = true; Queue() end
        end)
        nativeScroll:HookScript("OnShow", Start)
    end
    hooksecurefunc("PaperDollFrame_UpdateStats", Queue)
    if not PublicTrue(host:IsVisible()) then Prepare() end
    Start()
end

local function PrepareAfterCombat()
    if Sheet.selections and not Sheet.watching then Prepare() end
end

-- 只绑定当前角色栏的玩法表。缓存和事件归本栏，常驻面板的开关、预览和配置刷新均不参与。
function Sheet.Apply(selections)
    if Sheet.selections == selections then return end
    Stop()
    Event:OffOwner(loadOwner)
    Sheet.selections, Sheet.foreverLastPublicStats = selections, nil
    lastColor = {}
    layout, currentPower = nil, nil
    preparedClass, preparedPreset = nil, nil
    if not selections then return end
    if host then
        if Accessible(host) and not PublicTrue(host:IsVisible()) then
            if Security.InCombatLockdown() then
                Event:Once("PLAYER_REGEN_ENABLED", PrepareAfterCombat, loadOwner)
            else
                Prepare()
            end
        end
        Start()
        return
    end
    Event:On("ADDON_LOADED", Attach, loadOwner)
    Attach()
end

function Sheet.RefreshPreset()
    if Sheet.watching then
        IdentityChanged()
    elseif Sheet.selections and host and root then
        if Security.InCombatLockdown() then
            Event:OffOwner(loadOwner)
            Event:Once("PLAYER_REGEN_ENABLED", PrepareAfterCombat, loadOwner)
            return
        end
        preparedClass, preparedPreset = Forever.ResolvePreset(Sheet)
    end
end
