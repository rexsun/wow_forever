local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.itemBars == true) then return end

local Bars = {
    records = {}, auras = {}, counters = {},
    counts = {}, countCache = {},
    equipmentDirty = true, itemsDirty = true, auraDirty = true,
}
YAB.ItemBars = Bars

local API = YUI.API
local Security = API.Security
local Item = API.Item
local Equipment = YAB.ItemBarEquipment
local Data = YAB.ConsumableData
local Secure = YAB.ItemBarSecure
local SpecialBars = YAB.SpecialBars
local cooldownOwners = setmetatable({}, { __mode = "k" })
local cooldownHooks = setmetatable({}, { __mode = "k" })
local EQUIPMENT, CONSUMABLES = "equipmentTools", "consumables"
local OWNED_LABEL = YUI.Locale and YUI.Locale.Resolve and YUI.Locale:Resolve("Core", "common.owned") or "Owned"
local IDS = { EQUIPMENT, CONSUMABLES }
local VISIBILITY_BRANCHES = { "inCombat", "outOfCombat" }
local CATEGORIES = SpecialBars.itemBarKeys[CONSUMABLES]
local EQUIPMENT_SLOTS = SpecialBars.itemBarKeys[EQUIPMENT]
local FIRST_INDEX = SpecialBars.consumableFirstSlots
local AUTO = { red = true, blue = true }
local AURAS = { "food", "flask" }
local GCD_SPELL_ID = 61304
local MAX_AMBIGUOUS_GCD_SECONDS = 3
local MENU_COLUMN_LIMIT, MENU_MAX_COLUMNS = 8, 2
local MENU_SPACING, MENU_GAP, MENU_INSET = 3, 5, 3
local MENU_TAG_INSET_Y, MENU_TAG_JOIN = 2, 3
local TOOLTIP_GAP = 10
local TOOLTIP_BACKGROUND_ALPHA = .90
local EMPTY = {}
local QUESTION = 134400
local PREVIEW = { 134465, 133604, 135349, 135230, 134834, 134856, 134854, 133899, 134875, 134812, 134842 }
if FIRST_INDEX.bandage then PREVIEW[3 + FIRST_INDEX.bandage] = 133682 end
local DIRECTIONS = {
    up = { "up", "down", "right", "left" },
    down = { "down", "up", "right", "left" },
    left = { "left", "right", "up", "down" },
    right = { "right", "left", "up", "down" },
}

local function Combat()
    return YAB.Adapter:InCombat()
end

local function PlayerIsDeadOrGhost()
    local ok, dead = pcall(_G.UnitIsDeadOrGhost, "player")
    return ok and not Security.IsSecretValue(dead) and dead == true
end

local function PublicNumber(value)
    if Security and Security.IsSecretValue and Security.IsSecretValue(value) then return end
    if type(value) == "number" and value == value and value > -math.huge and value < math.huge then return value end
end

local function Text(key, fallback)
    local locale = YUI.Locale and YUI.Locale:Get("YActionBar")
    local value = locale and locale[key]
    if value and value ~= key then return value end
    return fallback or key
end

local function Increment(key, amount)
    Bars.counters[key] = (Bars.counters[key] or 0) + (amount or 1)
end

local function Config(db, id)
    return db and db.specialBars and db.specialBars[id]
end

local function Enabled(db, id)
    local config = Config(db, id)
    return db and db.enabled == true and config and config.enabled == true
end

local function Limit(config, category)
    return SpecialBars:GetItemBarCategoryCount(config, category)
end

local function PreferenceKey(category, rank)
    return rank == 2 and category .. "2" or category
end

local function AutoPriority(a, b)
    if (a.stone == true) ~= (b.stone == true) then return a.stone == true end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
    if (a.quality or 0) ~= (b.quality or 0) then return (a.quality or 0) > (b.quality or 0) end
    if a.stone then return a.id > b.id end
    return a.id < b.id
end

-- A partial bag read may omit carried entries. Keep known entries while the
-- native count still confirms stock, and let a complete scan replace the list.
local function KeepKnownItems(previous, snapshot, excluded, collectDrink)
    if not previous then return end
    local seen = {}
    for _, category in ipairs(CATEGORIES) do
        if category ~= "drink" then
            for _, entry in ipairs(snapshot[category]) do seen[entry.id] = true end
        end
    end
    for _, category in ipairs(CATEGORIES) do
        local entries = snapshot[category]
        if entries and (category ~= "drink" or collectDrink) then
            local scannedCount = #entries
            local retainedIDs = seen
            if category == "drink" then
                retainedIDs = {}
                for _, entry in ipairs(entries) do retainedIDs[entry.id] = true end
            end
            for _, entry in ipairs(previous[category] or EMPTY) do
                if not retainedIDs[entry.id] and not (excluded and excluded[entry.id]) then
                    local count = Bars:ReadCount(entry.id)
                    if count and count > 0 then
                        local retained = Mixin({}, entry)
                        retained.count = count
                        entries[#entries + 1], retainedIDs[entry.id] = retained, true
                    end
                end
            end
            if #entries > 1 and #entries > scannedCount then
                local compare = category == "drink" and Data.BetterDrinkEntry
                    or category == "bandage" and Data.BetterBandageEntry
                if compare then table.sort(entries, compare) end
            end
        end
    end
end

local function KeepKnownEquipment(previous, snapshot)
    if not previous then return end
    if snapshot.setsReadable == false then snapshot.sets = previous.sets end
    for rank = 1, 2 do
        local old, entry = previous.trinkets[rank], snapshot.trinkets[rank]
        if snapshot.trinketReadable and snapshot.trinketReadable[rank] == false then
            snapshot.trinkets[rank] = old
        elseif old and entry and entry.useSpellPending and entry.guid and old.guid == entry.guid then
            entry.usable, entry.useSpellID = old.usable, old.useSpellID
        end
    end
end

function Bars:Ordered(category, config)
    local source = self.items and self.items[category] or EMPTY
    local result, byID = {}, {}
    for _, entry in ipairs(source) do
        if entry.id and (entry.count or 0) > 0 and not byID[entry.id] then
            byID[entry.id] = entry
        end
    end
    if AUTO[category] then
        for _, entry in pairs(byID) do result[#result + 1] = entry end
        table.sort(result, AutoPriority)
        return result
    end
    local order = config.rankOrder and config.rankOrder[category]
    if type(order) == "table" then
        for _, id in ipairs(order) do
            if byID[id] then
                result[#result + 1] = byID[id]
                byID[id] = nil
            end
        end
    end
    for _, entry in ipairs(source) do
        if byID[entry.id] then
            result[#result + 1] = byID[entry.id]
            byID[entry.id] = nil
        end
    end
    return result
end

function Bars:Pick(category, config, order, limit)
    limit = math.min(#order, limit or Limit(config, category))
    local picks = config.preferredItems or EMPTY
    local found, selected, used = {}, {}, {}
    for _, entry in ipairs(order) do found[entry.id] = entry end
    if category == "red" then
        local nonStones, hasStone = 0, false
        for _, entry in ipairs(order) do
            if entry.stone then hasStone = true else nonStones = nonStones + 1 end
        end
        limit = math.min(limit, nonStones + (hasStone and 1 or 0))
        local stone
        for rank = 1, limit do
            local entry = found[picks[PreferenceKey(category, rank)]]
            if entry and entry.stone then stone = entry; break end
        end
        local distinct = {}
        for _, entry in ipairs(order) do
            if not entry.stone or not stone or entry == stone then
                distinct[#distinct + 1] = entry
                if entry.stone then stone = entry end
            else
                found[entry.id] = nil
            end
        end
        order = distinct
    end
    for rank = 1, limit do
        local id = picks[PreferenceKey(category, rank)]
        if found[id] and not used[id] then
            selected[rank], used[id] = found[id], true
        end
    end
    local cursor = 1
    for rank = 1, limit do
        if not selected[rank] then
            while used[order[cursor].id] do cursor = cursor + 1 end
            local entry = order[cursor]
            selected[rank], used[entry.id] = entry, true
        end
    end
    return selected
end

local function Describe(index, category, rank, entry, options)
    return { index = index, category = category, rank = rank, entry = entry, options = options }
end

function Bars:BuildDescriptors(id, config, editing)
    local list = {}
    if id == EQUIPMENT then
        local model = self.equipment or {}
        local candidates
        if not editing then
            for _, item in ipairs(model.candidates or EMPTY) do
                if item.usable then
                    candidates = candidates or {}
                    candidates[#candidates + 1] = item
                end
            end
        end
        for i = 1, 2 do
            local entry = model.trinkets and model.trinkets[i]
            if Limit(config, EQUIPMENT_SLOTS[i]) > 0 and (entry or editing) then
                list[#list + 1] = Describe(i, "trinket", i, entry, candidates)
            end
        end
        local sets = model.sets or {}
        local selected, current
        for _, entry in ipairs(sets) do
            if entry.isEquipped and (not current or entry.id == self.selectedSet) then current = entry end
            if entry.id == self.selectedSet then selected = entry end
        end
        selected = current or selected or sets[1]
        if Limit(config, "set") > 0 and (selected or editing) then
            local descriptor = Describe(3, "set", 1, selected, sets)
            descriptor.currentSet = current
            list[#list + 1] = descriptor
        end
        return list
    end
    local foodOrder, foodPicks
    for _, category in ipairs(CATEGORIES) do
        local limit = Limit(config, category)
        if limit > 0 then
            local order = category == "food" and foodOrder or self:Ordered(category, config)
            local picks = category == "food" and foodPicks or self:Pick(category, config, order)
            local count = #picks
            if editing then count = limit end
            if count == 0 and self.auras[category] then count = 1 end
            local preferred = config.preferredItems or EMPTY
            for rank = 1, count do
                local descriptor = Describe(FIRST_INDEX[category] + rank - 1, category, rank, picks[rank], order)
                if category == "drink" and descriptor.entry and not editing then
                    foodOrder = self:Ordered("food", config)
                    foodPicks = self:Pick("food", config, foodOrder, 1)
                    descriptor.food = foodPicks[1]
                end
                if #order == 1 and preferred[PreferenceKey(category, rank)] == order[1].id then
                    descriptor.restoreAutomatic = true
                end
                list[#list + 1] = descriptor
            end
        end
    end
    return list
end

function Bars:Owns(id)
    return id == EQUIPMENT or id == CONSUMABLES
end

function Bars:GetRuntimeButtonCount(id)
    local record = self.records[id]
    return record and record.enabled and #record.buttons or 0
end

function Bars:GetPreviewButtonCount(id, config)
    config = config or Config(YAB:GetDB(), id) or {}
    local count = 0
    for _, key in ipairs(SpecialBars.itemBarKeys[id] or EMPTY) do
        count = count + Limit(config, key)
    end
    return count
end

local function ItemName(entry)
    return entry and (entry.name or entry.link or (entry.id and ("#" .. tostring(entry.id)))) or ""
end

local function QualityColor(quality)
    local color = quality and _G.ITEM_QUALITY_COLORS and _G.ITEM_QUALITY_COLORS[quality]
    return color and color.r, color and color.g, color and color.b
end

local function PlacementRect(frame)
    if not (frame and frame.GetRect and frame.GetEffectiveScale and UIParent) then return end
    local x, y, w, h = frame:GetRect()
    x, y, w, h = PublicNumber(x), PublicNumber(y), PublicNumber(w), PublicNumber(h)
    if not (x and y and w and h) or w <= 0 or h <= 0 then return end
    local scale = (PublicNumber(frame:GetEffectiveScale()) or 1) / (PublicNumber(UIParent:GetEffectiveScale()) or 1)
    return x * scale, y * scale, (x + w) * scale, (y + h) * scale, scale
end

local function PositionTooltip(tip, button, record, menu, combat)
    if not (UIParent and tip.GetEffectiveScale and tip.GetWidth and tip.GetHeight
        and tip.ClearAllPoints and tip.SetPoint) then return end
    local left, bottom, right, top = PlacementRect(record and record.holder or button)
    if not left then return end
    local panel = menu and (combat and menu.combatPanel or not combat and menu.panel)
    if panel and (not combat or panel:IsVisible()) then
        local x, y, r, t = PlacementRect(panel)
        if x then
            left, bottom = math.min(left, x), math.min(bottom, y)
            right, top = math.max(right, r), math.max(top, t)
        end
    end
    local scale = PublicNumber(tip:GetEffectiveScale())
    local parentScale = PublicNumber(UIParent:GetEffectiveScale())
    local width, height = PublicNumber(tip:GetWidth()), PublicNumber(tip:GetHeight())
    if not (scale and parentScale and scale > 0 and parentScale > 0 and width and height and width > 0 and height > 0) then
        return
    end
    scale = scale / parentScale
    width, height = width * scale, height * scale
    local maxX, maxY = UIParent:GetWidth() - width, UIParent:GetHeight() - height
    local buttonLeft = PlacementRect(button) or left
    local column, row = math.max(0, math.min(maxX, buttonLeft)), math.max(0, math.min(maxY, top - height))
    local above, below = top + TOOLTIP_GAP, bottom - TOOLTIP_GAP - height
    local toRight, toLeft = right + TOOLTIP_GAP, left - TOOLTIP_GAP - width
    local x, y = toRight, row
    local overflow = math.max(0, toRight - maxX)
    if math.max(0, -toLeft) < overflow then x, overflow = toLeft, math.max(0, -toLeft) end
    if math.max(0, above - maxY) < overflow then x, y, overflow = column, above, math.max(0, above - maxY) end
    if math.max(0, -below) < overflow then x, y = column, below end
    tip:ClearAllPoints()
    tip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
        math.max(0, math.min(maxX, x)) / scale, math.max(0, math.min(maxY, y)) / scale)
end

local function DurationText(seconds)
    seconds = math.max(0, math.ceil(seconds))
    return string.format(Text("item_bars.tooltip.remaining", "Remaining: %d:%02d"), math.floor(seconds / 60), seconds % 60)
end

local function IconText(text, icon)
    local formatter = YUI.GUI2 and YUI.GUI2.Tooltip
    return formatter and formatter:IconText(text, icon, 18) or text
end

local function AddTrinketDetails(tip, entry)
    local lines, nativeLevel, unique
    if Item.GetPublicEquipmentTooltipLines then
        lines, nativeLevel, unique = Item.GetPublicEquipmentTooltipLines(entry.id, entry.link, entry.guid)
    end

    local level = PublicNumber(entry.level)
    if not level and Item.GetLevel then
        local ok, value = pcall(Item.GetLevel, entry.link or entry.id)
        if ok then level = PublicNumber(value) end
    end
    local levelText, r, g, b = nil, 1, .82, 0
    if level and level > 0 then
        local ok, _, _, _, hex = pcall(Item.GetQualityColor, PublicNumber(entry.quality))
        if not ok or Security.IsSecretValue(hex) or type(hex) ~= "string" or #hex ~= 8 or not hex:match("^%x+$") then
            hex = "ffffffff"
        end
        levelText = string.format("|cffffd200%s|r |c%s%d|r", Text("item_bars.tooltip.item_level", "Item Level"),
            hex, math.floor(level))
    elseif nativeLevel then
        levelText, r, g, b = nativeLevel.text, nativeLevel.r, nativeLevel.g, nativeLevel.b
    end
    if unique then
        tip:AddDoubleLine(levelText or " ", unique.text, r, g, b, unique.r, unique.g, unique.b)
    elseif levelText then
        tip:AddLine(levelText, r, g, b)
    end

    if not lines then return end
    tip:AddLine(" ")
    for _, line in ipairs(lines) do
        if line.rightText then
            tip:AddDoubleLine(line.text, line.rightText, line.r, line.g, line.b,
                line.rightR, line.rightG, line.rightB, true)
        else
            tip:AddLine(line.text, line.r, line.g, line.b, true)
        end
    end
    return true
end

local function AddItemDetails(tip, entry, consumable)
    local effects, restrictions, levelText, levelBlocked
    if consumable then
        if Item.GetPublicTooltipDetails then
            effects, restrictions, levelText, levelBlocked = Item.GetPublicTooltipDetails(entry.id, entry.link)
        elseif Item.GetPublicUseText then
            local useText = Item.GetPublicUseText(entry.id)
            if useText then effects = { useText } end
        end
    elseif AddTrinketDetails(tip, entry) then
        return
    end
    if effects and #effects > 0 then
        tip:AddLine(" ")
        local r, g, b = YUI.GUI2:GetColor("color.tooltip.success")
        for _, line in ipairs(effects) do
            line = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
            tip:AddLine(line, r, g, b, true)
        end
        tip:AddLine(" ")
    end
    if not levelText then
        local info = Item.GetInfo(entry.link or entry.id)
        local required
        if not Security.IsSecretValue(info) and type(info) == "table" then
            local accessible = Security.CanAccessTable(info)
            if accessible == true or accessible == nil and not _G.canaccesstable then
                required = PublicNumber(info.minLevel)
            end
        end
        if required and required > 0 then
            local player = API.Unit and API.Unit.GetPlayerLevel and PublicNumber(API.Unit.GetPlayerLevel())
            levelText = string.format(Text("item_bars.tooltip.required_level", "Requires level %d"), required)
            levelBlocked = player and player < required
        end
    end
    if levelText then
        if not consumable then tip:AddLine(" ") end
        tip:AddLine(levelText, 1, levelBlocked and .42 or 1, levelBlocked and .42 or 1, true)
    end
    for _, line in ipairs(restrictions or EMPTY) do tip:AddLine(line, 1, .42, .42, true) end
end

local function HideTooltipBackground()
    if Bars.tooltipBackground then Bars.tooltipBackground:Hide() end
end

function Bars:PrepareTooltipBackground()
    local tip = _G.GameTooltip
    if self.tooltipBackground or Combat() or not (tip and tip.CreateTexture and tip.HookScript) then return end
    local background = tip:CreateTexture(nil, "BACKGROUND", nil, 1)
    background:SetPoint("TOPLEFT", tip, "TOPLEFT", 3, -3)
    background:SetPoint("BOTTOMRIGHT", tip, "BOTTOMRIGHT", -3, 3)
    background:Hide()
    self.tooltipBackground = background
    tip:HookScript("OnHide", HideTooltipBackground)
    tip:HookScript("OnTooltipCleared", HideTooltipBackground)
end

function Bars:Tooltip(button, desc, option)
    local tip = _G.GameTooltip
    if not (tip and desc) then return end
    if YAB.SecureFactory.ShouldShowTooltip and not YAB.SecureFactory:ShouldShowTooltip(button) then return end
    local entry, category = option or desc.entry, desc.category
    local aura = not option and self.auras[category]
    local record = self.records[FIRST_INDEX[category] and CONSUMABLES or EQUIPMENT]
    local menu = record and record.menus[record.primary[desc.index]]
    local combat = Combat()
    local icon = entry and entry.icon
    local gear = category == "set" or category == "trinket"
    local formatter = YUI.GUI2.Tooltip
    if tip.SetPoint then
        tip:SetOwner(button, "ANCHOR_NONE")
        tip:SetPoint("TOPLEFT", button, "TOPRIGHT", TOOLTIP_GAP, 0)
    else
        tip:SetOwner(button, "ANCHOR_RIGHT")
    end
    if category == "set" then
        if not entry then tip:Hide(); return end
        if not icon or icon == QUESTION then icon = PREVIEW[3] end
        tip:SetText(IconText(ItemName(entry), icon), 1, .82, 0)
        local r, g, b = YUI.GUI2:GetColor("color.tooltip.secondary")
        tip:AddLine(Text("item_bars.button.set", "Equipment set"), r, g, b)
        tip:AddLine(" ")
        local changes, status = Equipment.GetDiff(entry.id)
        for _, change in ipairs(changes or {}) do
            tip:AddLine(change.slotName or tostring(change.slot), .75, .75, .75)
            if change.current then
                tip:AddLine("- " .. formatter:IconText(ItemName(change.current), change.current.icon), 1, .55, .55, true)
            end
            if change.missing then
                local missing = Text("item_bars.tooltip.missing", "Missing equipment")
                local name = ItemName(change.target)
                if name ~= "" then
                    local item = formatter:IconText(name, change.target.icon)
                    missing = string.format(Text("item_bars.tooltip.missing_item", "Missing: %s"), item)
                end
                tip:AddLine(missing, 1, .55, .55, true)
            elseif change.target then
                tip:AddLine("+ " .. formatter:IconText(ItemName(change.target), change.target.icon), .51, 1, .55, true)
            end
        end
        if status then
            tip:AddLine(Text("item_bars.tooltip.diff_unavailable", "Some gear details are unavailable."), 1, .65, .35)
        elseif changes and #changes == 0 then
            tip:AddLine(Text("item_bars.tooltip.same", "Equipment matches"))
        end
    elseif entry or aura then
        local count = entry and entry.count ~= nil and (self:ReadCount(entry.id) or self.counts[entry.id] or entry.count)
        if aura then
            tip:SetText(IconText(aura.name or "", aura.icon), .72, 1, .67)
            tip:AddLine(DurationText(aura.expirationTime - GetTime()), .8, .95, .74)
            if entry then
                local nextItem = count and string.format(Text("item_bars.tooltip.next_count", "Next use: %s (%d)"), ItemName(entry), count)
                    or string.format(Text("item_bars.tooltip.next", "Next use: %s"), ItemName(entry))
                tip:AddLine(nextItem, .8, .8, .8, true)
            end
        else
            local r, g, b
            if gear then r, g, b = QualityColor(entry.quality) end
            if not r then r, g, b = YUI.GUI2:GetColor("color.tooltip.heading") end
            tip:SetText(IconText(ItemName(entry), icon), r, g, b)
            AddItemDetails(tip, entry, not gear)
        end
        if count and not aura then
            tip:AddLine(OWNED_LABEL .. " " .. count, .8, .8, .8)
        end
    elseif category == "trinket" then
        tip:SetText(Text("item_bars.tooltip.empty_trinket", "Empty trinket slot"), .88, .88, .88)
    else
        tip:Hide()
        return
    end
    if category == "red" and not option then
        tip:AddLine(Text("item_bars.tooltip.healing_category"), .78, .78, .78, true)
    end
    local view = record and record.views[button]
    local remaining
    if view and view.cooldownActive and not aura then
        remaining = view.cooldownStart + view.cooldownDuration - GetTime()
    end
    local hasRemaining = remaining and remaining > 0
    if category == "trinket" and (hasRemaining or combat) then
        tip:AddLine(" ")
    end
    if hasRemaining then tip:AddLine(DurationText(remaining), 1, .56, .45) end
    if gear and combat then
        tip:AddLine(Text("item_bars.tooltip.combat_gear", "Equipment changes are locked in combat."), 1, .48, .45)
    end
    local actionsStarted
    local function Hint(text, r, g, b)
        if not actionsStarted then tip:AddLine(" "); actionsStarted = true end
        tip:AddLine(text, r or 1, g or .82, b or 0, true)
    end
    local function Action(mouse, text, actionIcon)
        Hint(formatter:FormatAction({ button = mouse, text = text, icon = actionIcon, textTone = "heading" }))
    end
    if option and not gear then
        Action("LeftButton", Text("item_bars.tooltip.use_once", "Use once"))
        if not combat then
            local picks = record and record.config and record.config.preferredItems or EMPTY
            Action("RightButton", picks[PreferenceKey(category, desc.rank)] == option.id
                and Text("item_bars.tooltip.auto", "Restore automatic choice")
                or Text("item_bars.tooltip.set_default", "Set as default"))
            if not AUTO[category] and #desc.options > 1 then
                Hint(Text("item_bars.tooltip.drag", "Drag: Change priority"))
            end
        end
    else
        if not option and category ~= "set" and entry and (not gear or entry.usable) then
            local key = record and record.keys[desc.index]
            if category == "drink" then
                local text = Text("item_bars.button.drink", "Drink")
                local water = formatter:IconText("", icon, nil, true)
                Action("LeftButton", text .. " " .. water)
                local meal = Text("item_bars.tooltip.meal", "Eat and drink") .. " " .. water
                local food = desc.food
                if food and food.id ~= entry.id then meal = meal .. " " .. formatter:IconText("", food.icon, nil, true) end
                Hint(formatter:FormatAction({ button = "RightButton", text = meal,
                    textTone = combat and "secondary" or "heading" }))
            else
                Action("LeftButton", Text("item_bars.tooltip.use", "Use"), aura and icon or nil)
            end
            if key and key ~= "" then
                Hint(string.format(Text("item_bars.tooltip.binding", "Shortcut: %s"), key), .78, .78, .78)
            end
        end
        if not combat and category == "set" and not entry.isEquipped then
            Action("LeftButton", Text("item_bars.tooltip.switch_set", "Switch to this entire set"))
        elseif not combat and category == "trinket" and option then
            Action("LeftButton", Text("item_bars.tooltip.equip", "Equip"))
        elseif category == "potion" and not option and combat and desc.combatChoices then
            Action("RightButton", Text("item_bars.tooltip.combat_options", "Open prepared potions"))
        end
    end
    if not combat and menu and option and menu.pages > 1 then
        Hint(string.format(Text("item_bars.tooltip.pages", "Scroll: Page %d / %d"), menu.page, menu.pages))
    end
    if not combat then
        if actionsStarted or category == "trinket" then tip:AddLine(" ") end
        tip:AddLine(formatter:FormatAction({ button = "LeftButton", modifiers = { "ALT" } }, true), 1, 1, 1, true)
    end
    tip:Show()
    local background = self.tooltipBackground
    if background then
        local r, g, b = YUI.GUI2:GetColor("color.surface.popup")
        background:SetColorTexture(r, g, b, TOOLTIP_BACKGROUND_ALPHA)
        background:Show()
    end
    PositionTooltip(tip, button, record, menu, combat)
    self.tooltip = button
end

function Bars:HideTooltip(button)
    local tip = _G.GameTooltip
    if self.tooltip and (not button or button == self.tooltip) then
        HideTooltipBackground()
        if tip and tip:IsOwned(self.tooltip) then YUI.HideGameTooltip() end
        self.tooltip = nil
    end
end

local function CanSaveWithoutScheme(code)
    return code == "set_not_found" or code == "provider_not_found" or code == "config-sets-service-unavailable"
end

local function SaveConsumableField(config, field, value, reason)
    local sets = YAB.ConfigSets
    if sets and sets.SaveActiveSetting then
        local saved, code = sets:SaveActiveSetting(CONSUMABLES, field, value, reason, Bars)
        if not saved and not CanSaveWithoutScheme(code) then return false end
    end
    config[field] = value
    return true
end

function Bars:ClearItemPriorities()
    local db = YAB:GetDB()
    local config = Config(db, CONSUMABLES)
    if not config then return true end

    local ranks, picks = {}, {}
    local sets = YAB.ConfigSets
    if sets and sets.SaveActiveSettings then
        local saved, code = sets:SaveActiveSettings(CONSUMABLES, {
            { field = "rankOrder", value = ranks },
            { field = "preferredItems", value = picks },
        }, "item-bar-clear-priorities", self)
        if not saved and not CanSaveWithoutScheme(code) then return false end
    end
    if next(config.rankOrder or EMPTY) or next(config.preferredItems or EMPTY) then
        config.rankOrder, config.preferredItems = ranks, picks
        if self.running and self.db == db then self:Request("selection") end
    end
    return true
end

function Bars:SetDefaultItem(desc, entry)
    if Combat() or not (desc and entry and FIRST_INDEX[desc.category] and desc.rank) then return false end
    local config = Config(YAB:GetDB(), CONSUMABLES)
    if not config or desc.rank < 1 or desc.rank > Limit(config, desc.category) then return false end
    local category, itemID = desc.category, entry.id
    local key = PreferenceKey(category, desc.rank)
    if not SpecialBars:IsConsumablePreference(key, itemID) then return false end

    local picks = Mixin({}, config.preferredItems or EMPTY)
    if picks[key] == itemID then
        picks[key] = nil
    else
        if AUTO[category] then
            local otherKey = PreferenceKey(category, 3 - desc.rank)
            if picks[otherKey] == itemID then picks[otherKey] = nil end
        end
        picks[key] = itemID
    end
    if not SaveConsumableField(config, "preferredItems", picks, "item-bar-default") then return false end
    self:Request("selection")
    return true
end

function Bars:MoveOption(category, fromID, toID, before)
    if Combat() or AUTO[category] or not FIRST_INDEX[category] or fromID == toID then return false end
    local config = Config(YAB:GetDB(), CONSUMABLES)
    if not config then return false end
    local order, seen, from, to = {}, {}
    local ranked = self:Ordered(category, config)
    for _, entry in ipairs(ranked) do
        order[#order + 1] = entry.id
        seen[entry.id] = true
        if entry.id == fromID then from = #order end
        if entry.id == toID then to = #order end
    end
    if not (from and to) then return false end
    if before ~= nil then
        to = to - (from < to and 1 or 0) + (before and 0 or 1)
        if from == to then return false end
    end
    table.remove(order, from)
    table.insert(order, to, fromID)
    local ranks = Mixin({}, config.rankOrder or EMPTY)
    for _, id in ipairs(ranks[category] or EMPTY) do
        if not seen[id] then order[#order + 1] = id; seen[id] = true end
    end
    ranks[category] = order
    if not SaveConsumableField(config, "rankOrder", ranks, "item-bar-priority") then return false end
    self:Request("reorder")
    return true
end

function Bars:Equip(desc, option)
    if Combat() or not desc then return false end
    if desc.category == "trinket" and option then
        return Equipment.EquipTrinket(12 + desc.rank, option)
    elseif desc.category == "set" then
        local entry = option or desc.entry
        if not entry then return false end
        local ok = Equipment.EquipSet(entry.id)
        if ok then self.selectedSet = entry.id end
        return ok
    end
    return false
end

function Bars:ReadCount(id)
    if not id then return end
    Increment("countReads")
    return PublicNumber(Item.GetCount(id, false, false, false, false))
end

local function ReadCooldown(desc)
    local entry = desc.entry
    if not (entry and entry.id) or desc.category == "set" then return end
    local start, duration, enabled, onGCD
    if desc.category == "trinket" and not desc.option and _G.GetInventoryItemCooldown then
        Increment("cooldownReads")
        local ok
        ok, start, duration, enabled, onGCD = pcall(_G.GetInventoryItemCooldown, "player", 12 + desc.rank)
        if not ok then return end
    elseif desc.category ~= "trinket" then
        Increment("cooldownReads")
        local ok, cooldown = pcall(Item.GetCooldown, entry.id)
        if ok and not Security.IsSecretValue(cooldown) and type(cooldown) == "table" then
            start, duration, enabled = cooldown.startTime, cooldown.duration, cooldown.isEnabled
        end
    else
        return nil, nil, true
    end
    if Security and Security.IsSecretValue(enabled) then return end
    if enabled == false or enabled == 0 then return nil, nil, true end
    start, duration = PublicNumber(start), PublicNumber(duration)
    if Security.IsSecretValue(onGCD) or type(onGCD) ~= "boolean" then onGCD = nil end
    return start, duration, start ~= nil and duration ~= nil, onGCD
end

local function CooldownIdentity(desc)
    local entry = desc.entry
    return entry and (desc.category == "trinket" and entry.guid or entry.id)
end

local function ReadPublicGCD(now)
    if Bars.gcdReadAt ~= now then
        Bars.gcdReadAt, Bars.gcdStart, Bars.gcdDuration = now, nil, nil
        Increment("gcdReads")
        local read, active = _G.C_Spell and _G.C_Spell.GetSpellCooldown
        if read then
            local ok, info = pcall(read, GCD_SPELL_ID)
            if ok and not Security.IsSecretValue(info) and type(info) == "table"
                and (not Security.CanAccessTable or Security.CanAccessTable(info) ~= false) then
                local value = info.isActive
                if not Security.IsSecretValue(value) and type(value) == "boolean" then active = value end
                if active == false then
                    Bars.gcdStart, Bars.gcdDuration = 0, 0
                else
                    Bars.gcdStart, Bars.gcdDuration = PublicNumber(info.startTime), PublicNumber(info.duration)
                end
            end
        end
        if (Bars.gcdStart == nil or Bars.gcdDuration == nil) and _G.GetSpellCooldown then
            Increment("gcdFallbackReads")
            local ok, start, duration = pcall(_G.GetSpellCooldown, GCD_SPELL_ID)
            if ok then
                start, duration = PublicNumber(start), PublicNumber(duration)
                -- A ready fallback cannot clear the modern API's public active flag.
                if start and duration and (active ~= true or duration > 0 and start + duration > now) then
                    Bars.gcdStart, Bars.gcdDuration = start, duration
                end
            end
        end
    end
    return Bars.gcdStart, Bars.gcdDuration
end

local function RefreshVisibilityCooldown(view, start, duration, onGCD, now)
    if view.cooldownIdentity == nil then return end
    if not start or duration <= 0 or start + duration <= now then
        view.visibilityCooldownEnd = nil
        return
    end
    if onGCD == nil then
        local gcdStart, gcdDuration = ReadPublicGCD(now)
        if gcdStart and gcdDuration then
            onGCD = gcdDuration > 0 and gcdStart + gcdDuration > now
                and math.abs(start - gcdStart) <= .05 and math.abs(duration - gcdDuration) <= .05
        elseif duration <= MAX_AMBIGUOUS_GCD_SECONDS then
            return
        end
    end
    view.visibilityCooldownEnd = not onGCD and start + duration or nil
end

local function RefreshItemCooldown(view, desc, now, trackVisibility)
    local identity = CooldownIdentity(desc)
    local start, duration, known, onGCD = ReadCooldown(desc)
    local changed = view.cooldownIdentity ~= identity
    if identity == nil or changed then
        view.visibilityCooldownEnd = nil
        view.completedCooldownStart, view.completedCooldownDuration = nil, nil
    end
    if known and view.completedCooldownStart then
        if start == view.completedCooldownStart and duration == view.completedCooldownDuration then
            start, duration = nil, nil
        else
            view.completedCooldownStart, view.completedCooldownDuration = nil, nil
        end
    end
    if known or changed then view.itemStart, view.itemDuration = start, duration end
    view.cooldownIdentity = identity
    if trackVisibility and known then RefreshVisibilityCooldown(view, start, duration, onGCD, now) end
    return known, onGCD
end

local function ActiveCooldown(start, duration, now)
    if start ~= nil and duration ~= nil and duration > 0 and now < start + duration then
        return start, duration, true
    end
    return nil, nil, false
end

local function WriteButton(button, view, mode)
    view.cooldownUpdating = true
    Increment("visualWrites", YAB.Visuals:UpdateButton(button, view, mode) or 0)
    view.cooldownUpdating = nil
end

local function CooldownDone(cooldown)
    local view = cooldownOwners[cooldown]
    if not (Bars.running and view and view.cooldownActive and not view.cooldownIsStatus
        and not view.cooldownUpdating and not view.record.editing) then return end
    local desc, button = view.descriptor, view.button
    if desc.option and Secure:GetChoice(button) ~= desc then return end
    local now, previousDeadline = GetTime(), view.visibilityCooldownEnd
    local known, onGCD = RefreshItemCooldown(view, desc)
    local start, duration, active = ActiveCooldown(view.itemStart, view.itemDuration, now)
    if view.visibilityCooldownEnd == view.cooldownStart + view.cooldownDuration then
        view.visibilityCooldownEnd = nil
    end
    -- Native completion still wins if the API has not reset the same span.
    if not active or (start == view.cooldownStart and duration == view.cooldownDuration) then
        if active then view.completedCooldownStart, view.completedCooldownDuration = start, duration end
        view.itemStart, view.itemDuration = nil, nil
        start, duration, active = nil, nil, false
    elseif known and view.record.trackVisibilityCooldown and not desc.option and not view.trinketCooldownUnverified then
        RefreshVisibilityCooldown(view, start, duration, onGCD, now)
    end
    if previousDeadline ~= view.visibilityCooldownEnd then Bars:Request("visibility") end
    view.cooldownStart, view.cooldownDuration, view.cooldownActive = start, duration, active
    Increment("cooldownCompletions")
    WriteButton(button, view, "cooldown")
end

local function AttachCooldown(button, record, view)
    local visual = YAB.Visuals.buttons and YAB.Visuals.buttons[button]
    local cooldown = visual and visual.cooldown
    if view.cooldownFrame == cooldown then return end
    if view.cooldownFrame then cooldownOwners[view.cooldownFrame] = nil end
    view.cooldownFrame = cooldown
    if not cooldown or type(cooldown.HookScript) ~= "function" then return end
    if not cooldownHooks[cooldown] then
        cooldownHooks[cooldown] = pcall(cooldown.HookScript, cooldown, "OnCooldownDone", CooldownDone) or nil
    end
    if cooldownHooks[cooldown] then
        view.record, view.button = record, button
        cooldownOwners[cooldown] = view
    else
        view.cooldownFrame = nil
    end
end

local function StopTimer(owner, field)
    local timer = owner[field]
    if not timer then return end
    owner[field] = nil
    timer:Cancel()
end

local function OnExpiry()
    Bars.expiryTimer, Bars.expiryDeadline = nil, nil
    local auraDue = Bars.auraDeadline and Bars.auraDeadline <= GetTime()
    Bars:Request(auraDue and "aura" or "visibility")
end

function Bars:ScheduleExpiry(now, cooldownDeadline)
    local deadline = self.auraDeadline
    if cooldownDeadline and (not deadline or cooldownDeadline < deadline) then deadline = cooldownDeadline end
    if deadline == self.expiryDeadline then return end
    StopTimer(self, "expiryTimer")
    self.expiryDeadline = deadline
    if deadline then
        self.expiryTimer = C_Timer.NewTimer(math.max(.01, deadline - now + .01), OnExpiry)
    end
end

function Bars:RefreshAuras(now, trackFood, trackFlask)
    local deadline, changed
    local food, foodConfirmed, flask, flaskConfirmed
    if trackFood or trackFlask then
        food, foodConfirmed, flask, flaskConfirmed = Data.GetAuras(trackFood, trackFlask)
    end
    for _, category in ipairs(AURAS) do
        local aura, confirmed
        if category == "food" then
            if trackFood then aura, confirmed = food, foodConfirmed else confirmed = true end
        elseif trackFlask then aura, confirmed = flask, flaskConfirmed
        else confirmed = true end
        local before = self.auras[category] ~= nil
        if aura and PublicNumber(aura.expirationTime) and PublicNumber(aura.duration)
            and aura.duration > 0 and aura.expirationTime > now then
            self.auras[category] = aura
        elseif confirmed or self.auras[category] and self.auras[category].expirationTime <= now then
            self.auras[category] = nil
        end
        local active = self.auras[category]
        if before ~= (active ~= nil) then changed = true end
        if active and (not deadline or active.expirationTime < deadline) then deadline = active.expirationTime end
    end
    self.auraDeadline = deadline
    return changed
end

local function BindingKey(id, index)
    return YAB.Keybinds:GetButtonKey(id, index)
end

local function CreateItemLabel(parent, justify, text, color)
    local gui = YUI.GUI2
    local label = gui and gui:CreateText(parent, text or "", "font.size.sm", color or "color.text.primary", justify)
    if not label then return end
    local font, size = label:GetFont()
    gui:ApplyFontAppearance(label, { font = font, size = size, outline = "outlineShadow" })
    return label
end

local function SetLabel(label, text)
    if label:GetText() ~= text then label:SetText(text) end
    if text == "" then
        if label:IsShown() then label:Hide() end
    elseif not label:IsShown() then
        label:Show()
    end
end

local function SetCaption(label, name)
    label:SetText(name)
    local width = label.captionWidth
    if label:GetStringWidth() > width then
        local fitted = ""
        for finish in name:gmatch("[%z\1-\127\194-\244][\128-\191]*()") do
            local prefix = name:sub(1, finish - 1)
            label:SetText(prefix)
            if label:GetStringWidth() > width then break end
            fitted = prefix
        end
        name = fitted
    end
    SetLabel(label, name)
end

local textStyle = YAB.TextStyle
local setNameText = textStyle:GetSpecialText(EQUIPMENT, "equipmentSetName")
local itemLevelText = textStyle:GetSpecialText(EQUIPMENT, "trinketItemLevel")

local function MeasureCaption(label)
    label:SetText("装备栏")
    label.captionWidth = label:GetStringWidth()
end

local function PreviewSpecialLabel(button, config, spec)
    local style = textStyle:ResolveSpecialText(config, spec)
    if not style.enabled then return end
    local label = textStyle:CreateSpecialTextLabel(button, spec)
    textStyle:ApplySpecialText(label, button, spec, style)
    return label, style
end

function Bars:CreateSetCaption(button, name, config)
    local label = PreviewSpecialLabel(button, config, setNameText)
    if not label then return end
    MeasureCaption(label)
    SetCaption(label, name or "")
    return label
end

local function PaintLevelColor(label, style, quality)
    if style.color then return end
    local r, g, b = QualityColor(quality)
    label:SetTextColor(r or 1, g or 1, b or 1, 1)
end

function Bars:CreateTrinketLevelPreview(button, config)
    local label, style = PreviewSpecialLabel(button, config, itemLevelText)
    if not label then return end
    PaintLevelColor(label, style, 3)
    SetLabel(label, itemLevelText.sample)
    return label
end

local function PaintSpecialLabel(record, button, view, spec, value, quality)
    local style = record.specialText and record.specialText[spec.id]
    if not style then return end
    local changedStyle = view.labelStyle ~= style
    if not changedStyle and view.labelValue == value and view.labelQuality == quality then return end
    if Combat() then return end
    view.labelStyle, view.labelValue, view.labelQuality = style, value, quality
    local label = record.labels[button]
    if not style.enabled then
        if label then SetLabel(label, "") end
        return
    end
    if not label then
        label = textStyle:CreateSpecialTextLabel(button, spec)
        record.labels[button] = label
    end
    if changedStyle then textStyle:ApplySpecialText(label, button, spec, style) end
    if spec == setNameText then
        if changedStyle then MeasureCaption(label) end
        SetCaption(label, value or "")
    else
        PaintLevelColor(label, style, quality)
        SetLabel(label, value and tostring(value) or "")
    end
end

function Bars:Paint(record, button, desc, now, force)
    local view = record.views[button]
    if not view then view = {}; record.views[button] = view end
    view.descriptor = desc
    local entry, category = desc.entry, desc.category
    local aura = not record.editing and not desc.option and self.auras[category] or nil
    local sourceIcon = entry and entry.icon
    local index = (record.id == EQUIPMENT and 0 or 3) + desc.index
    local texture = aura and aura.icon or sourceIcon or record.editing and PREVIEW[index]
    if category == "set" and entry and (not texture or texture == QUESTION) then texture = PREVIEW[3] end
    local count = entry and entry.count
    if count ~= nil and not record.editing then
        local id = entry.id
        if self.countDirty and self.countCache[id] == nil then
            local resolved = self:ReadCount(id)
            self.countCache[id] = resolved == nil and "unknown" or resolved
            if resolved ~= nil then self.counts[id] = resolved end
        end
        count = self.counts[id] or count
    end
    local start, duration
    local trackVisibility = record.trackVisibilityCooldown and not desc.option and not view.trinketCooldownUnverified
    if not record.editing and (not aura or trackVisibility)
        and (self.cooldownDirty or view.cooldownIdentity ~= CooldownIdentity(desc)
            or not aura and view.cooldownIsStatus == true or force or trackVisibility and record.refreshVisibilityCooldown) then
        RefreshItemCooldown(view, desc, now, trackVisibility)
    end
    if aura then
        start, duration = aura.expirationTime - aura.duration, aura.duration
    elseif not record.editing then
        start, duration = view.itemStart, view.itemDuration
    end
    local cooling
    start, duration, cooling = ActiveCooldown(start, duration, now)
    local active = entry ~= nil or aura ~= nil or record.editing == true
    if active and not texture then texture = QUESTION end
    local usable = active and (aura ~= nil or count == nil or count > 0)
    local hotkey = not desc.option and record.keys[desc.index] or ""
    local countText = count ~= nil and not record.editing and tostring(count) or ""
    if (force or view.snapshot ~= record.configSnapshot) and not Combat() then
        view.cooldownUpdating = true
        YAB.Visuals:ApplyRuntimeSnapshot(button, record.configSnapshot)
        view.cooldownUpdating = nil
        if category == "food" then Data.PrepareExperienceBadge(button) end
        if category ~= "set" and not (category == "trinket" and desc.option) then
            AttachCooldown(button, record, view)
        end
        view.snapshot = record.configSnapshot
        force = true
    end
    if category == "food" then
        Data.PaintExperienceBadge(button, entry, not aura and not record.editing and record.config.showExperienceFoodBadge ~= false)
    end
    if category == "set" and not desc.option then
        PaintSpecialLabel(record, button, view, setNameText, entry and entry.name)
    elseif category == "trinket" and desc.option then
        PaintSpecialLabel(record, button, view, itemLevelText, entry and entry.level, entry and entry.quality)
    end
    if not force and view.texture == texture and view.hasAction == active and view.usable == usable
        and view.cooldownStart == start and view.cooldownDuration == duration
        and view.cooldownIsStatus == (aura ~= nil) and view.hotkeyText == hotkey and view.countText == countText then
        return
    end
    view.texture, view.hasAction, view.usable = texture, active == true, usable == true
    view.cooldownStart, view.cooldownDuration, view.cooldownActive = start, duration, cooling
    view.cooldownIsStatus, view.hotkeyText, view.countText = aura ~= nil, hotkey, countText
    view.nameText = ""
    WriteButton(button, view, "full")
end

local function SameEntry(left, right)
    if left == right then return true end
    if not (left and right) then return false end
    return left.id == right.id and left.link == right.link and left.icon == right.icon and left.level == right.level
        and left.quality == right.quality and left.bag == right.bag and left.slot == right.slot and left.name == right.name
        and left.guid == right.guid and left.experienceFood == right.experienceFood
        and left.isEquipped == right.isEquipped and left.missing == right.missing and left.usable == right.usable
end

local function SameList(left, right)
    left, right = left or EMPTY, right or EMPTY
    if #left ~= #right then return false end
    for i, entry in ipairs(left) do if not SameEntry(entry, right[i]) then return false end end
    return true
end

local function SameInventory(previous, current)
    if not previous or not current then return false end
    for _, category in ipairs(CATEGORIES) do
        local old, entries = previous[category] or EMPTY, current[category] or EMPTY
        if #old ~= #entries then return false end
        for i, entry in ipairs(entries) do
            local before = old[i]
            if not SameEntry(before, entry) or before.count ~= entry.count or before.stone ~= entry.stone
                or before.drinkOnly ~= entry.drinkOnly or before.manaRestored ~= entry.manaRestored then return false end
        end
    end
    return true
end

local function SameDescriptor(left, right)
    return left and right and left.index == right.index and SameEntry(left.entry, right.entry)
        and SameEntry(left.food, right.food)
        and SameEntry(left.currentSet, right.currentSet) and left.restoreAutomatic == right.restoreAutomatic
        and SameList(left.options, right.options)
end

local function Overlap(x, y, r, t, frame)
    local a, b, c, d = PlacementRect(frame)
    if not a then return 0 end
    return math.max(0, math.min(r, c) - math.max(x, a)) * math.max(0, math.min(t, d) - math.max(y, b))
end

local function PopupGap(record, button, direction)
    if direction == "up" and record.id == EQUIPMENT and record.primary[3] == button then
        local label = record.labels[button]
        if label and label:IsShown() then
            local style = record.specialText and record.specialText[setNameText.id]
            local above = .5 * (PublicNumber(label:GetStringHeight()) or 0) + (style and style.y or 0)
            return MENU_GAP + math.max(0, above)
        end
    end
    return MENU_GAP
end

local function MenuTitle(panel, title)
    local label = panel.itemBarTitle
    if not label then
        local tag = panel.itemBarTag
        label = CreateItemLabel(tag, "CENTER", title, "color.text.secondary")
        label:SetPoint("CENTER", tag, "CENTER", 0, 0)
        label:SetWordWrap(false)
        panel.itemBarTitle = label
    elseif label:GetText() ~= title then
        label:SetText(title)
    end
    return label
end

local function MenuSize(layout, sideways)
    local gridWidth = layout.columns * layout.buttonWidth + (layout.columns - 1) * MENU_SPACING
    local gridHeight = layout.rows * layout.buttonHeight + (layout.rows - 1) * MENU_SPACING
    local trayWidth, trayHeight = gridWidth + 2 * MENU_INSET, gridHeight + 2 * MENU_INSET
    if sideways then
        trayHeight = math.max(trayHeight, layout.titleHeight + 2 * MENU_INSET)
        return trayWidth + layout.titleWidth - MENU_TAG_JOIN, trayHeight, trayWidth, trayHeight
    end
    local panelWidth = math.max(trayWidth, layout.titleWidth)
    return panelWidth, trayHeight + layout.titleHeight - MENU_TAG_JOIN, trayWidth, trayHeight
end

local function PickMenuDirection(records, record, button, layout)
    local configured = record.config.flyoutDirection
    local x, y, r, t, scale = PlacementRect(button)
    local l, b, hR, hT = PlacementRect(record.holder)
    if not (x and l) then return DIRECTIONS[configured] and configured or "up", 0 end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local cx, cy = (x + r) * .5, (y + t) * .5
    local manual = DIRECTIONS[configured] ~= nil
    local primary = manual and configured or (cy <= height * .5 and "up" or "down")
    local best, bestOffset, bestOverflow, bestCoverage
    for _, direction in ipairs(DIRECTIONS[primary]) do
        local sideways = direction == "left" or direction == "right"
        local gap = PopupGap(record, button, direction) * scale
        local w, h = MenuSize(layout, sideways)
        w, h = w * scale, h * scale
        local menuX, menuY, offset
        -- Slide along the bar edge before considering a different direction.
        if sideways then
            menuX = direction == "right" and hR + gap or l - gap - w
            menuY = math.max(0, math.min(cy - h * .5, height - h))
            offset = (menuY + h * .5 - cy) / scale
        else
            menuX = math.max(0, math.min(cx - w * .5, width - w))
            menuY = direction == "up" and hT + gap or b - gap - h
            offset = (menuX + w * .5 - cx) / scale
        end
        local overflow = math.max(0, -menuX, menuX + w - width) + math.max(0, -menuY, menuY + h - height)
        local coverage = 0
        if not manual then
            for _, other in pairs(records) do
                if other ~= record and other.enabled then
                    coverage = coverage + Overlap(menuX, menuY, menuX + w, menuY + h, other.holder)
                end
            end
            for _, other in pairs(YAB.BarManager.bars or {}) do
                if other ~= record and other.holder and other.holder:IsShown() then
                    coverage = coverage + Overlap(menuX, menuY, menuX + w, menuY + h, other.holder)
                end
            end
        end
        if not best or overflow < bestOverflow or overflow == bestOverflow and coverage < bestCoverage then
            best, bestOffset, bestOverflow, bestCoverage = direction, offset, overflow, coverage
        end
        if overflow == 0 and coverage == 0 then break end
    end
    return best, bestOffset
end

local function LabelCenter(center, extent, labelExtent)
    local half = labelExtent * .5
    return math.max(half, math.min(center, extent - half))
end

local function AnchorMenu(records, record, button, panel, children, count, slots, rowsPerColumn, title)
    if not panel or count == 0 then return end
    local label = MenuTitle(panel, title)
    local w, h = button:GetWidth(), button:GetHeight()
    local columns = slots > rowsPerColumn and MENU_MAX_COLUMNS or 1
    local layout = {
        columns = columns, rows = math.ceil(slots / columns), buttonWidth = w, buttonHeight = h,
        titleWidth = math.ceil(label:GetStringWidth()) + 2 * MENU_INSET,
        titleHeight = math.ceil(label:GetStringHeight()) + 2 * MENU_TAG_INSET_Y,
    }
    local direction, offset = PickMenuDirection(records, record, button, layout)
    local sideways = direction == "left" or direction == "right"
    local width, height, trayWidth, trayHeight = MenuSize(layout, sideways)
    panel:SetSize(width, height)
    local bx, by = button:GetCenter()
    local gap = PopupGap(record, button, direction)
    local point, openerPoint, distance
    if direction == "up" then
        local edge = record.holder:GetTop()
        point, openerPoint, distance = "BOTTOM", "TOP", gap + (edge and by and edge - by - h * .5 or 0)
    elseif direction == "down" then
        local edge = record.holder:GetBottom()
        point, openerPoint, distance = "TOP", "BOTTOM", gap + (edge and by and by - h * .5 - edge or 0)
    elseif direction == "right" then
        local edge = record.holder:GetRight()
        point, openerPoint, distance = "LEFT", "RIGHT", gap + (edge and bx and edge - bx - w * .5 or 0)
    else
        local edge = record.holder:GetLeft()
        point, openerPoint, distance = "RIGHT", "LEFT", gap + (edge and bx and bx - w * .5 - edge or 0)
    end
    distance = math.max(gap, distance)
    local travel = (direction == "up" or direction == "right") and distance or -distance
    panel:ClearAllPoints()
    panel:SetPoint(point, button, openerPoint, sideways and travel or offset, sideways and offset or travel)
    local bridge = panel.itemBarHoverBridge
    bridge:ClearAllPoints()
    bridge:SetPoint(point, button, openerPoint, 0, 0)
    bridge:SetSize(sideways and distance or w, sideways and h or distance)
    local visibleColumns = count > rowsPerColumn and MENU_MAX_COLUMNS or 1
    -- Keep the secure hover rectangle stable when paging, with the tray fitted to visible choices.
    if count ~= slots then
        layout.columns, layout.rows = visibleColumns, math.ceil(count / visibleColumns)
        local _, _, visibleWidth, visibleHeight = MenuSize(layout, sideways)
        trayWidth, trayHeight = visibleWidth, visibleHeight
    end
    local trayX, trayY, tagX, tagY
    if sideways then
        trayX = direction == "left" and width - trayWidth or 0
        trayY = (height - trayHeight) * .5
        local y = LabelCenter(height * .5 + offset - trayY, trayHeight, layout.titleHeight + 2 * MENU_INSET)
        tagX = trayX + (direction == "left" and MENU_TAG_JOIN - layout.titleWidth or trayWidth - MENU_TAG_JOIN)
        tagY = trayY + y - layout.titleHeight * .5
    else
        trayX = (width - trayWidth) * .5
        trayY = direction == "up" and height - trayHeight or 0
        local labelExtent = math.min(trayWidth, layout.titleWidth + 2 * MENU_INSET)
        local x = LabelCenter(width * .5 - offset - trayX, trayWidth, labelExtent)
        tagX = trayX + x - layout.titleWidth * .5
        tagY = trayY + (direction == "up" and MENU_TAG_JOIN - layout.titleHeight or trayHeight - MENU_TAG_JOIN)
    end
    local backdrop = panel.itemBarBackdrop
    backdrop:ClearAllPoints()
    backdrop:SetSize(trayWidth, trayHeight)
    backdrop:SetPoint("TOPLEFT", panel, "TOPLEFT", trayX, -trayY)
    local tag = panel.itemBarTag
    tag:ClearAllPoints()
    tag:SetSize(layout.titleWidth, layout.titleHeight)
    tag:SetPoint("TOPLEFT", panel, "TOPLEFT", tagX, -tagY)
    local leftCount = math.floor(count / visibleColumns)
    local gridWidth = visibleColumns * w + (visibleColumns - 1) * MENU_SPACING
    local left = trayX + (trayWidth - gridWidth) * .5
    local bottomUp = direction == "up"
    local top = trayY + MENU_INSET
    if bottomUp then top = trayY + trayHeight - MENU_INSET - h end
    for index = 1, count do
        local column, row = 0, index - 1
        if index > leftCount then column, row = 1, row - leftCount end
        local child = children[index]
        child:SetSize(w, h)
        child:ClearAllPoints()
        child:SetPoint("TOPLEFT", panel, "TOPLEFT",
            left + column * (w + MENU_SPACING), -top + row * (bottomUp and 1 or -1) * (h + MENU_SPACING))
    end
    return direction
end

local function MenuChoices(desc, first, last)
    local choices = {}
    local kind = desc.category == "trinket" and "trinket" or desc.category == "set" and "gear" or "item"
    for index = first, last do
        local entry = desc.options[index]
        choices[#choices + 1] = {
            kind = kind, id = entry.id, entry = entry, option = true,
            index = desc.index, category = desc.category, rank = desc.rank,
        }
    end
    return choices
end

local function CanPrepareCombatMenu()
    if _G.IsInInstance then
        local _, kind = _G.IsInInstance()
        if kind == "arena" or kind == "pvp" then return false end
    end
    return API.Unit and API.Unit.IsAuraRestricted and API.Unit.IsAuraRestricted() == false
end

local function PaintChoices(self, record, children, now, count)
    for index = 1, count do
        local child = children[index]
        local choice = Secure:GetChoice(child)
        if choice then
            if YAB.Visuals.HookButton then YAB.Visuals:HookButton(child) end
            self:Paint(record, child, choice, now, true)
        end
    end
end

local function ReleaseVisual(record, button)
    local label = record.labels[button]
    if label and label:IsShown() then label:Hide() end
    local view = record.views[button]
    if view then
        if button.experienceFoodBadge then Data.PaintExperienceBadge(button, nil, false) end
        if view.cooldownFrame then cooldownOwners[view.cooldownFrame] = nil end
        YAB.Visuals:ReleaseButton(button)
        record.views[button] = nil
    end
end

local function ReleaseChoices(record, menu)
    for _, child in ipairs(menu.choices) do ReleaseVisual(record, child) end
    for _, child in ipairs(menu.combatChoices) do ReleaseVisual(record, child) end
end

function Bars:PrepareMenu(record, button, desc, now, page, suppressCombat)
    local prior = record.menus[button]
    local hovered = self.tooltip
    if hovered == button or hovered and prior
        and (hovered:GetParent() == prior.panel or hovered:GetParent() == prior.combatPanel) then
        self:HideTooltip(hovered)
    end
    if prior and self.drag and self.drag.button:GetParent() == prior.panel then
        Secure:CancelDrag(self.drag.button)
    end
    local total = record.editing and 0 or #(desc.options or EMPTY)
    desc.combatChoices = nil
    if total == 1 and desc.category ~= "trinket" and desc.entry and desc.entry.id == desc.options[1].id
        and not desc.restoreAutomatic then
        total = 0
    end
    if total == 0 then
        if prior then
            Secure:BindChoices(button)
            ReleaseChoices(record, prior)
            record.menus[button] = nil
        end
        return
    end
    local scale = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local room = UIParent:GetHeight() / scale - MENU_GAP - 2 * (MENU_INSET + MENU_TAG_INSET_Y)
        - YUI.GUI2:GetMetric("font.size.sm", 11) + MENU_TAG_JOIN + MENU_SPACING
    local rowsPerColumn = math.max(1, math.min(MENU_COLUMN_LIMIT, math.floor(room / (button:GetHeight() + MENU_SPACING))))
    local width = UIParent:GetWidth() / scale - 2 * MENU_INSET
    local maxColumns = width >= MENU_MAX_COLUMNS * button:GetWidth() + MENU_SPACING and MENU_MAX_COLUMNS or 1
    local capacity = math.min(total, rowsPerColumn * maxColumns)
    local pages = math.ceil(total / capacity)
    page = math.min(pages, math.max(1, page or 1))
    local allowCombat = not suppressCombat and desc.category == "potion" and CanPrepareCombatMenu()
    local panel, choices, combatPanel, combatChoices = Secure:CreateMenu(record, button, capacity, allowCombat)
    if not panel then return end
    local first = (page - 1) * capacity + 1
    local active = MenuChoices(desc, first, math.min(total, first + capacity - 1))
    local prepared = allowCombat and MenuChoices(desc, 1, math.min(3, capacity))
    local ok, count, combatCount = Secure:BindChoices(button, active, nil, prepared or nil)
    if not ok then return end
    local key = desc.category == "trinket" and EQUIPMENT_SLOTS[desc.rank] or desc.category
    local title = Text("item_bars.button." .. key)
    local direction = AnchorMenu(self.records, record, button, panel, choices, count, capacity, rowsPerColumn, title)
    local combatDirection
    if combatCount > 0 then
        desc.combatChoices = true
        combatDirection = AnchorMenu(self.records, record, button, combatPanel, combatChoices,
            combatCount, combatCount, rowsPerColumn, title)
    end
    PaintChoices(self, record, choices, now, count)
    PaintChoices(self, record, combatChoices, now, combatCount)
    record.menus[button] = {
        page = page, pages = pages, panel = panel, choices = choices, direction = direction, combatDirection = combatDirection,
        combatPanel = combatPanel, combatChoices = combatChoices, combatCount = combatCount,
    }
end

local function RefreshPotionCombatMenu(self, suppressCombat)
    local record = self.records[CONSUMABLES]
    if not (record and record.enabled) or Combat() then return end
    local desc = record.byIndex[FIRST_INDEX.potion]
    local button = desc and record.primary[desc.index]
    local menu = button and record.menus[button]
    if menu and (desc.combatChoices == true) ~= (not suppressCombat and CanPrepareCombatMenu() == true) then
        self:PrepareMenu(record, button, desc, GetTime(), menu.page, suppressCombat)
    end
end

local function RunRequest()
    Bars.refreshTimer = nil
    Bars:Flush()
end

function Bars:Request(reason)
    if reason == "bag-update" then
        self.bagUpdate, self.countDirty, self.cooldownDirty = true, true, true
    elseif reason == "bags" then
        self.itemsDirty, self.equipmentDirty, self.countDirty = true, true, true
        self.cooldownDirty = true
    elseif reason == "equipment" then
        self.equipmentDirty = true
        self.cooldownDirty = true
    elseif reason == "aura" then
        self.auraDirty = true
    elseif reason == "layout" then
        self.layoutDirty = true
    elseif reason == "selection" or reason == "reorder" then
        self.consumableSelectionDirty = true
    elseif reason == "bindings" then
        self.bindingsDirty = true
    elseif reason == "cooldown" then
        self.cooldownDirty = true
    end
    if self.running and not self.refreshTimer then
        self.refreshTimer = C_Timer.NewTimer(0, RunRequest)
    end
end

local function NewLayoutCallbacks(record)
    record.onEnterEditMode = function() Bars:SetEditMode(record, true) end
    record.onExitEditMode = function() Bars:SetEditMode(record, false) end
    record.onEditModeFilterChanged = function(_, visible) Bars:SetEditMode(record, visible) end
end

local function ConfigTitle(id)
    return Text("bar." .. id, id == EQUIPMENT and "Trinkets and gear" or "Consumables")
end

function Bars:EnsureRecord(id, config, db)
    local record = self.records[id]
    if not record then
        local factory = YAB.SecureFactory
        local mover, holder = factory:CreateMover(id), factory:CreateHolder(id, config)
        if not (mover and holder) then return end
        holder:SetFrameStrata("LOW")
        record = { id = id, kind = id, mover = mover, holder = holder, buttons = {},
            primary = {}, views = {}, labels = {}, keys = {}, descriptors = {}, byIndex = {},
            menus = {}, menuDirty = {} }
        self.records[id] = record
        NewLayoutCallbacks(record)
    end
    record.config = config
    if not record.enabled or record.db ~= db then
        if record.enabled then YAB.LayoutBridge:Unregister(id) end
        record.enabled, record.db = true, db
        record.mover:Show()
        YAB.LayoutBridge:Register(id, record, ConfigTitle(id), config)
    end
    return record
end

function Bars:RefreshKeys(record)
    for _, desc in ipairs(record.descriptors) do
        record.keys[desc.index] = YAB.Keybinds:GetBindingText(BindingKey(record.id, desc.index), record.db) or ""
    end
end

local function CanExtendVisibility(rule)
    if not rule then return false end
    local combat, peace = rule.inCombat.mode, rule.outOfCombat.mode
    return combat == "target" or combat == "hover" or peace == "target" or peace == "hover"
end

local function PrepareVisibilityCooldown(record)
    local track = not record.editing and record.config.keepVisibleOnCooldown ~= false
        and CanExtendVisibility(record.configSnapshot and record.configSnapshot.visibilityRule)
    record.refreshVisibilityCooldown = track and not record.trackVisibilityCooldown
    if record.trackVisibilityCooldown and not track then
        for _, button in ipairs(record.buttons) do
            local view = record.views[button]
            if view then view.visibilityCooldownEnd = nil end
        end
    end
    record.trackVisibilityCooldown = track
end

function Bars:GetKeptVisibilityRule(record, rule)
    if not record.keepVisible or not CanExtendVisibility(rule) then return rule end
    local kept = YUI.Visibility:NormalizeBranches(rule, record.keptVisibilityRule)
    record.keptVisibilityRule = kept
    for _, key in ipairs(VISIBILITY_BRANCHES) do
        local branch = kept[key]
        if branch.mode == "hover" then
            -- Hover does not apply the branch's stored hide conditions.
            branch.mode = "always"
            branch.hide.mounted, branch.hide.housing, branch.hide.skyriding = "any", false, false
        elseif branch.mode == "target" then
            branch.mode = "always"
        end
    end
    return kept
end

function Bars:RefreshInstance()
    local ok, inside, kind = pcall(_G.IsInInstance)
    if not ok or Security.IsSecretValue(inside) or type(inside) ~= "boolean" then return end
    if not inside then
        self.inPveInstance = false
    elseif not Security.IsSecretValue(kind) and type(kind) == "string" then
        self.inPveInstance = kind == "party" or kind == "raid"
    end
end

function Bars:RefreshKeptVisibility(record, now, combat, layoutChanged)
    local deadline
    local rule = record.configSnapshot and record.configSnapshot.visibilityRule
    local instance = not record.editing and #record.buttons > 0 and CanExtendVisibility(rule)
        and record.config.keepVisibleInInstance ~= false and self.inPveInstance == true
    if record.trackVisibilityCooldown and not instance then
        for _, button in ipairs(record.buttons) do
            local view = record.views[button]
            local expiry = view and view.visibilityCooldownEnd
            if expiry and expiry > now and (not deadline or expiry > deadline) then deadline = expiry end
        end
    end
    local keep = (instance or deadline ~= nil) == true
    local changed = keep ~= (record.keepVisible == true)
    if not combat and (changed or layoutChanged) then
        local manager = YAB.BarManager
        local previous = record.keepVisible
        record.keepVisible = keep
        if manager:ApplyRecordVisibility(record) then
            manager:ApplyMouseoverVisibility(record)
            if changed then Increment("keptVisibilityChanges") end
        else
            record.keepVisible = previous
        end
    end
    return deadline
end

function Bars:ApplyVisibility()
    if not self.running or Combat() then return true end
    local manager, ok, refresh = YAB.BarManager, true, false
    for _, record in pairs(self.records) do
        if record.enabled and record.configSnapshot then
            refresh = refresh or record.keepVisible or record.trackVisibilityCooldown
                or CanExtendVisibility(record.configSnapshot.visibilityRule)
            if not manager:ApplyRecordVisibility(record) then ok = false end
            manager:ApplyMouseoverVisibility(record)
            for _, button in ipairs(record.buttons) do
                Secure:SuspendMenu(button, manager.bindPresentationActive)
            end
        end
    end
    if refresh then self:Request("visibility") end
    return ok
end

function Bars:QueueVisibilityRefresh(id)
    local record = self.records[id]
    if record and record.enabled then
        record.visibilityDirty = true
        self:Request("visibility")
    end
end

function Bars:ApplyRecord(record, now, layoutRequested)
    local descriptors = self:BuildDescriptors(record.id, record.config, record.editing)
    local old = record.descriptors
    local layoutChanged = layoutRequested or record.appliedEditing ~= record.editing or #old ~= #descriptors
    for i, desc in ipairs(descriptors) do
        if not old[i] or old[i].index ~= desc.index then layoutChanged = true end
    end
    local manager = YAB.BarManager
    local active = {}
    for _, desc in ipairs(descriptors) do
        local index = desc.index
        if not (record.byPrimary and record.byPrimary[index]) then
            local button = Secure:CreatePrimary(record, index, self.callbacks)
            if not button then
                for created in pairs(active) do
                    if not (record.byPrimary and record.byPrimary[created]) then
                        Secure:ReleasePrimary(record.primary[created])
                    end
                end
                return false
            end
            record.primary[index] = button
            Secure:SuspendMenu(button, manager.bindPresentationActive)
            if YAB.Visuals.HookButton then YAB.Visuals:HookButton(button) end
        end
        active[index] = true
    end
    wipe(record.byIndex)
    for i, desc in ipairs(descriptors) do
        local index = desc.index
        local button = record.primary[index]
        record.buttons[i] = button
        record.byIndex[index] = desc
        desc.combatChoices = old[i] and old[i].combatChoices
        if record.editing then
            manager.buttonsByKey[BindingKey(record.id, index)] = nil
        else
            manager.buttonsByKey[BindingKey(record.id, index)] = button
        end
        if layoutChanged or not SameDescriptor(old[i], desc) then
            local entry, action = desc.entry
            if not record.editing and entry then
                if desc.category == "trinket" and entry.usable then action = { kind = "trinket", id = 12 + desc.rank }
                elseif desc.category == "set" then action = { kind = "gear", id = entry.id }
                elseif desc.category == "drink" then action = { kind = "drink", id = entry.id, foodID = desc.food and desc.food.id }
                elseif desc.category ~= "trinket" then action = { kind = "item", id = entry.id } end
            end
            Secure:BindPrimary(button, action)
            record.menuDirty[button] = true
        end
        if not button:IsShown() then button:Show() end
    end
    for index, button in pairs(record.primary) do
        if not active[index] and button:IsShown() then
            manager.buttonsByKey[BindingKey(record.id, index)] = nil
            self:ReleasePrimary(record, button)
        end
    end
    record.byPrimary = active
    for i = #record.buttons, #descriptors + 1, -1 do record.buttons[i] = nil end
    record.descriptors = descriptors
    record.appliedEditing = record.editing
    local refreshLayout = layoutChanged or not record.configSnapshot
    if refreshLayout then
        local snapshot = manager:RefreshConfigSnapshot(record.id, record.db)
        if not snapshot then return false end
        record.configSnapshot = Mixin({}, snapshot)
        record.configSnapshot.buttons = math.max(1, #descriptors)
        if record.id == EQUIPMENT then
            record.specialText = {
                [setNameText.id] = textStyle:ResolveSpecialText(record.config, setNameText),
                [itemLevelText.id] = textStyle:ResolveSpecialText(record.config, itemLevelText),
            }
        end
        manager:ApplyLayout(record, record.config, record.db)
        Increment("layouts")
    end
    if layoutChanged or self.bindingsDirty then self:RefreshKeys(record) end
    PrepareVisibilityCooldown(record)
    for i, desc in ipairs(descriptors) do
        local button = record.buttons[i]
        self:Paint(record, button, desc, now, record.menuDirty[button])
    end
    if layoutChanged then self.bindingMapDirty = true end
    return true, refreshLayout
end

function Bars:PaintMenus(record, now)
    for _, menu in pairs(record.menus) do
        local children = menu.panel:IsVisible() and menu.choices
            or menu.combatPanel and menu.combatPanel:IsVisible() and menu.combatChoices
        for _, child in ipairs(children or EMPTY) do
            local choice = Secure:GetChoice(child)
            if choice then self:Paint(record, child, choice, now) end
        end
    end
end

function Bars:ReleasePrimary(record, button)
    local menu = record.menus[button]
    Secure:ReleasePrimary(button)
    if menu then ReleaseChoices(record, menu) end
    ReleaseVisual(record, button)
    record.menus[button], record.menuDirty[button] = nil, nil
end

function Bars:SetEditMode(record, editing)
    if not record.enabled or record.editing == editing or Combat() then return end
    record.editing = editing or false
    self:HideTooltip()
    self:Request("layout")
end

function Bars:ReleaseRecord(record)
    if not record.enabled then return end
    self:HideTooltip()
    local manager = YAB.BarManager
    for index, button in pairs(record.primary) do
        manager.buttonsByKey[BindingKey(record.id, index)] = nil
        self:ReleasePrimary(record, button)
    end
    wipe(record.views)
    wipe(record.buttons)
    wipe(record.descriptors)
    wipe(record.keys)
    wipe(record.byIndex)
    record.byPrimary = nil
    local service = YUI.Visibility
    if record.visibilityHandle and service then service:Release(record.visibilityHandle); record.visibilityHandle = nil end
    if YAB.Drivers and YAB.Drivers.ClearFrame then YAB.Drivers:ClearFrame(record.holder) end
    if manager.ReleaseMouseoverFade then manager:ReleaseMouseoverFade(record) end
    if manager.ResetMouseoverProxy then manager:ResetMouseoverProxy(record) end
    record.holder:Hide()
    record.mover:Hide()
    if YAB.VisibilityShortcut then YAB.VisibilityShortcut:Detach(record.id) end
    YAB.LayoutBridge:Unregister(record.id, true)
    record.enabled, record.editing, record.configSnapshot, record.appliedEditing = false, false, nil, nil
    record.specialText, record.config, record.db = nil, nil, nil
    record.keepVisible, record.keptVisibilityRule = nil, nil
    record.trackVisibilityCooldown, record.refreshVisibilityCooldown = nil, nil
    record.visibilityDirty = nil
    if record.id == CONSUMABLES then
        self.auraDeadline, self.items = nil, nil
        Data.Clear()
        wipe(self.auras)
        wipe(self.counts)
    else
        self.equipment = nil
        Equipment.ClearPending()
    end
    self.bindingMapDirty = true
end

function Bars:Flush()
    if not self.running then return end
    if self.flushing then return end
    self.flushing = true
    local now, combat = GetTime(), Combat()
    if self.potionMenuDirty and not combat then
        self.potionMenuDirty = nil
        RefreshPotionCombatMenu(self)
    end
    local trackFood, trackFlask = self.trackFood, self.trackFlask
    local collectDrink
    if not combat then
        local config = Enabled(self.db, CONSUMABLES) and Config(self.db, CONSUMABLES)
        trackFood = config and Limit(config, "food") > 0 or false
        trackFlask = config and Limit(config, "flask") > 0 or false
        collectDrink = config and Limit(config, "drink") > 0 or false
        if config and collectDrink ~= (self.collectedDrink == true) then self.itemsDirty = true end
    end
    local consumableChanged, equipmentChanged
    if not combat then
        local bagUpdate = self.bagUpdate
        self.bagUpdate = nil
        local reuse = bagUpdate and not self.itemsDirty
        local previous = bagUpdate and not self.equipmentDirty and self.equipment
        if bagUpdate then self.itemsDirty, self.equipmentDirty = true, true end
        local noBagTrinkets, trinketSlots, bagPending
        -- Items can be temporarily unusable while dead. Keep the last scan until revival.
        if self.itemsDirty and Enabled(self.db, CONSUMABLES) and not PlayerIsDeadOrGhost() then
            self.itemsDirty = false
            local snapshot, pending, excluded, newFlaskAura, empty, slots = Data.Collect(collectDrink, reuse)
            bagPending = pending or not snapshot or not reuse
            if previous and not bagPending then noBagTrinkets, trinketSlots = empty, slots end
            Increment("consumableMetadataReuses", Data.lastMetadataReuses or 0)
            consumableChanged = true
            if snapshot then
                if pending then KeepKnownItems(self.items, snapshot, excluded, collectDrink) end
                if reuse and not pending and SameInventory(self.items, snapshot) then
                    consumableChanged = false
                    Increment("unchangedInventories")
                end
                self.items = snapshot
                wipe(self.counts)
                for _, category in ipairs(CATEGORIES) do
                    for _, entry in ipairs(snapshot[category] or EMPTY) do self.counts[entry.id] = entry.count end
                end
            end
            self.collectedDrink = collectDrink
            if trackFlask and newFlaskAura then self.auraDirty = true end
            Increment("inventoryScans")
        end
        if self.equipmentDirty and Enabled(self.db, EQUIPMENT) then
            self.equipmentDirty = false
            local snapshot = Equipment.Collect(previous, noBagTrinkets, trinketSlots, bagPending)
            equipmentChanged = true
            if snapshot then
                local record = self.records[EQUIPMENT]
                if record then
                    for rank = 1, 2 do
                        local view = record.views[record.primary[rank]]
                        if view and (not snapshot.trinketReadable or snapshot.trinketReadable[rank] ~= false) then
                            view.trinketCooldownUnverified = nil
                        end
                    end
                end
                KeepKnownEquipment(self.equipment, snapshot)
                if previous and (snapshot.emptyCandidatesConfirmed or snapshot.candidatesConfirmed) then
                    Increment(snapshot.emptyCandidatesConfirmed and "emptyTrinketScansSkipped" or "trinketCandidateReuses")
                else
                    Increment("trinketCandidateScans")
                    Increment(snapshot.candidateMiss or "trinketMissForced")
                    if snapshot.nativeConfirmed then Increment("trinketNativeReuses") end
                    if snapshot.entryReuses and snapshot.entryReuses > 0 then Increment("trinketEntryReuses", snapshot.entryReuses) end
                end
                if previous and (snapshot.emptyCandidatesConfirmed or snapshot.candidatesConfirmed or snapshot.nativeConfirmed) then
                    if snapshot.setsReadable and snapshot.trinketReadable[1] and snapshot.trinketReadable[2]
                        and previous.trinkets[1] == snapshot.trinkets[1] and previous.trinkets[2] == snapshot.trinkets[2]
                        and SameList(previous.sets, snapshot.sets) then
                        equipmentChanged = false
                    end
                end
                self.equipment = snapshot
            end
            Increment("equipmentScans")
        end
    end
    if self.auraDirty or trackFood ~= self.trackFood or trackFlask ~= self.trackFlask then
        self.auraDirty = false
        self.trackFood, self.trackFlask = trackFood, trackFlask
        if self:RefreshAuras(now, trackFood, trackFlask) then
            -- A status-only slot can appear or expire while protected layout is frozen.
            if combat then self.consumableSelectionDirty = true end
            consumableChanged = true
        end
    end
    if self.countDirty then wipe(self.countCache) end
    local retryStructure, visibilityDeadline
    for _, id in ipairs(IDS) do
        local record = self.records[id]
        local applied, layoutChanged, visibilityChanged
        if not combat and Enabled(self.db, id) then
            local missing = not record or not record.enabled
            local changed = id == EQUIPMENT and equipmentChanged
                or id == CONSUMABLES and (consumableChanged or self.consumableSelectionDirty)
            record = self:EnsureRecord(id, Config(self.db, id), self.db)
            if record and record.visibilityDirty and record.configSnapshot and not self.layoutDirty then
                local snapshot = YAB.BarManager:RefreshConfigSnapshot(id, self.db)
                if snapshot then
                    record.configSnapshot.visibilityRule = snapshot.visibilityRule
                    record.configSnapshot.visibility = snapshot.visibility
                    record.configSnapshot.hideSkyriding = snapshot.hideSkyriding
                    visibilityChanged = true
                end
            end
            if record and (missing or changed or self.structureDirty or self.layoutDirty) then
                applied, layoutChanged = self:ApplyRecord(record, now, missing or self.layoutDirty)
                if not applied then retryStructure = true end
            elseif not record then
                retryStructure = true
            end
            if visibilityChanged or layoutChanged then record.visibilityDirty = nil end
        elseif not combat and record then
            self:ReleaseRecord(record)
        end
        if record and record.enabled and not applied then
            PrepareVisibilityCooldown(record)
            if self.bindingsDirty then self:RefreshKeys(record) end
            for i, desc in ipairs(record.descriptors) do
                self:Paint(record, record.buttons[i], desc, now)
            end
        end
        if record and record.enabled then
            local deadline = self:RefreshKeptVisibility(record, now, combat, layoutChanged or visibilityChanged)
            if deadline and (not visibilityDeadline or deadline < visibilityDeadline) then visibilityDeadline = deadline end
            record.refreshVisibilityCooldown = nil
        end
    end
    for _, id in ipairs(IDS) do
        local record = self.records[id]
        if record and record.enabled then
            if not combat then
                for i, desc in ipairs(record.descriptors) do
                    local button = record.buttons[i]
                    if record.menuDirty[button] or self.layoutDirty then
                        local menu = record.menus[button]
                        self:PrepareMenu(record, button, desc, now, menu and menu.page)
                        record.menuDirty[button] = nil
                    end
                end
            end
            self:PaintMenus(record, now)
        end
    end
    if not combat then
        self.layoutDirty, self.structureDirty = false, retryStructure == true
        self.consumableSelectionDirty = nil
        if self.bindingMapDirty then
            self.bindingMapDirty = nil
            YAB.Keybinds:ApplyRuntimeBindings()
        end
    end
    self:ScheduleExpiry(now, visibilityDeadline)
    self.gcdReadAt, self.gcdStart, self.gcdDuration = nil, nil, nil
    self.bindingsDirty, self.countDirty, self.cooldownDirty, self.flushing = false, false, false, nil
    Increment("flushes")
end

local BAG_EVENTS = { BAG_UPDATE_DELAYED = true, PLAYER_LEVEL_UP = true, PLAYER_SPECIALIZATION_CHANGED = true }
local GEAR_EVENTS = { PLAYER_EQUIPMENT_CHANGED = true, EQUIPMENT_SETS_CHANGED = true, EQUIPMENT_SWAP_FINISHED = true }
local EVENTS = {
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "ADDON_RESTRICTION_STATE_CHANGED",
    "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED", "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED", "ITEM_LOCK_CHANGED",
    "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "UPDATE_BINDINGS", "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED",
}

function Bars:OnEvent(event, arg, loaded)
    if event == "PLAYER_REGEN_ENABLED" then
        if self.pendingStop then self:Stop(); return end
        if not self.tooltipBackground then self:PrepareTooltipBackground() end
        self:RefreshInstance()
        RefreshPotionCombatMenu(self)
        self.auraDirty, self.cooldownDirty = true, true
        self:Request("regen")
    elseif event == "PLAYER_REGEN_DISABLED" then
        if self.drag then Secure:CancelDrag(self.drag.button) end
        self:HideTooltip()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if not Enabled(self.db, CONSUMABLES) then return end
        self.itemsDirty, self.countDirty, self.auraDirty = true, true, true
        self:Request("cooldown")
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:RefreshInstance()
        self.auraDirty, self.layoutDirty = true, true
        self:Request("bags")
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        local previous = self.inPveInstance
        self:RefreshInstance()
        if previous ~= self.inPveInstance then self:Request("visibility") end
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        local types = _G.Enum and _G.Enum.AddOnRestrictionType
        local states = _G.Enum and _G.Enum.AddOnRestrictionState
        -- The live restriction query reports false during this synchronous event.
        local inactive = states and PublicNumber(loaded) and loaded == states.Inactive
        if inactive then
            self.potionMenuDirty = true
        elseif not (types and PublicNumber(arg) and arg == types.Combat) then
            self.potionMenuDirty = nil
            RefreshPotionCombatMenu(self, true)
        end
        for _, record in pairs(self.records) do
            if record.trackVisibilityCooldown then self:Request("cooldown"); break end
        end
        if self.trackFood or self.trackFlask then self:Request("aura")
        elseif self.potionMenuDirty then self:Request("restriction") end
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        local itemsReady = Data.OnItemDataLoadResult(arg, loaded)
        local equipmentReady = Equipment.OnItemDataLoadResult(arg, loaded, self.equipment)
        if itemsReady or equipmentReady then
            if itemsReady then self.itemsDirty, self.countDirty = true, true end
            if equipmentReady then self.equipmentDirty = true end
            self:Request("cooldown")
        end
    elseif GEAR_EVENTS[event] then
        if event == "EQUIPMENT_SWAP_FINISHED" then Equipment.OnEquipmentSwapFinished(arg, loaded) end
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            local slot = PublicNumber(arg)
            local record = self.records[EQUIPMENT]
            if record and (slot == 13 or slot == 14) then
                local view = record.views[record.primary[slot - 12]]
                -- Even a retained equipment snapshot no longer proves which item owns this slot's cooldown.
                if view then
                    view.cooldownIdentity, view.visibilityCooldownEnd = nil, nil
                    view.trinketCooldownUnverified = true
                end
            end
        end
        self:Request("equipment")
    elseif event == "ITEM_LOCK_CHANGED" then
        if not self.equipment then return end
        local bag, slot = PublicNumber(arg), PublicNumber(loaded)
        if not bag or not slot then return end
        for _, entry in ipairs(self.equipment.candidates or EMPTY) do
            if entry.bag == bag and entry.slot == slot then
                self.equipmentDirty = true
                if not Combat() then self:Request("trinket-lock") end
                break
            end
        end
    elseif BAG_EVENTS[event] then
        if event == "PLAYER_SPECIALIZATION_CHANGED" and arg ~= "player" then return end
        self:Request(event == "BAG_UPDATE_DELAYED" and YAB.Client.id == "forever" and "bag-update" or "bags")
    elseif event == "UPDATE_BINDINGS" then
        self:Request("bindings")
    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        self:Request("layout")
    else
        self:Request("cooldown")
    end
end

function Bars:OnAura()
    if self.trackFood or self.trackFlask then self:Request("aura") end
end

function Bars:Start()
    if self.running then return end
    self.running = true
    self:RefreshInstance()
    local bus = YUI.Event
    for _, event in ipairs(EVENTS) do bus:On(event, "OnEvent", self) end
    bus:On("UNIT_AURA", "OnAura", self, { unit = "player" })
end

function Bars:SyncEnabled(layout)
    local db = YAB:GetDB()
    local active = Enabled(db, EQUIPMENT) or Enabled(db, CONSUMABLES)
    if not active then return self:Stop() end
    self:PrepareTooltipBackground()
    self.pendingStop = nil
    if db ~= self.db then
        self.db = db
        if self.selectedSetDB ~= db then self.selectedSet = nil end
        self.selectedSetDB = db
        self.equipmentDirty, self.itemsDirty, self.auraDirty, self.layoutDirty = true, true, true, true
    end
    for _, id in ipairs(IDS) do
        local record = self.records[id]
        if Enabled(db, id) and not (record and record.enabled) then
            if id == EQUIPMENT then self.equipmentDirty = true
            else self.itemsDirty, self.auraDirty = true, true end
        end
    end
    if layout then self.layoutDirty = true end
    if not (self.layoutDirty or self.equipmentDirty and Enabled(db, EQUIPMENT)
        or self.itemsDirty and Enabled(db, CONSUMABLES)
        or self.records[EQUIPMENT] and self.records[EQUIPMENT].enabled and not Enabled(db, EQUIPMENT)
        or self.records[CONSUMABLES] and self.records[CONSUMABLES].enabled and not Enabled(db, CONSUMABLES)) then return true end
    self:Start()
    self:Request("enable")
    return true
end

function Bars:Stop()
    if not self.running then return true end
    if Combat() then
        self.pendingStop = true
        return false, "combat lockdown"
    end
    self.running, self.pendingStop, self.db = false, nil, nil
    StopTimer(self, "refreshTimer")
    StopTimer(self, "expiryTimer")
    self.auraDeadline, self.expiryDeadline, self.inPveInstance = nil, nil, nil
    self.gcdReadAt, self.gcdStart, self.gcdDuration = nil, nil, nil
    YUI.Event:OffOwner(self)
    self:HideTooltip()
    for _, record in pairs(self.records) do self:ReleaseRecord(record) end
    self.equipment, self.items, self.auras = nil, nil, {}
    self.trackFood, self.trackFlask, self.consumableSelectionDirty, self.potionMenuDirty = nil, nil, nil, nil
    self.collectedDrink = nil
    self.bagUpdate = nil
    wipe(self.countCache)
    self.drag = nil
    Equipment.ClearPending()
    self.equipmentDirty, self.itemsDirty, self.auraDirty = true, true, true
    self.layoutDirty, self.structureDirty, self.countDirty, self.bindingsDirty, self.cooldownDirty = false, false, false, false, false
    if self.bindingMapDirty then
        self.bindingMapDirty = nil
        YAB.Keybinds:ApplyRuntimeBindings()
    end
    return true
end

function Bars:GetStats()
    local result = Mixin({}, self.counters)
    result.running = self.running == true
    result.listeners = result.running and #EVENTS + 1 or 0
    result.pending = self.refreshTimer ~= nil
    result.auraTimer = self.expiryTimer ~= nil and self.auraDeadline ~= nil
    result.expiryTimer = self.expiryTimer ~= nil
    result.equipmentButtons = self:GetRuntimeButtonCount(EQUIPMENT)
    result.consumableButtons = self:GetRuntimeButtonCount(CONSUMABLES)
    return result
end

local function CancelOptionDrag()
    if Bars.drag then Secure:CancelDrag(Bars.drag.button) end
end

Bars.callbacks = {
    onEnter = function(button, record, index, choice)
        local desc = record.byIndex[index]
        if not desc or record.editing or Bars.drag or YAB.BarManager.bindPresentationActive then return end
        if choice then Bars:Paint(record, button, choice, GetTime()) end
        Bars:Tooltip(button, desc, choice and choice.entry)
    end,
    onLeave = function(button) Bars:HideTooltip(button) end,
    onSettings = function(_, record, index)
        if Combat() or record.editing or not YAB.OpenSettings then return end
        Bars:HideTooltip()
        Secure:CloseMenu(record.primary[index])
        YAB:OpenSettings(record.id, "items")
    end,
    onShowMenu = function(button, record, _, combat)
        local menu = record.menus[button]
        if not menu then return end
        local tip = _G.GameTooltip
        if Bars.tooltip == button and tip and tip:IsOwned(button) then
            PositionTooltip(tip, button, record, menu, combat)
        end
        local now = GetTime()
        for _, child in ipairs(combat and menu.combatChoices or menu.choices) do
            local choice = Secure:GetChoice(child)
            if choice then
                if choice.entry.count ~= nil then
                    local count = Bars:ReadCount(choice.id)
                    if count ~= nil then Bars.counts[choice.id] = count end
                end
                local view = record.views[child]
                if view then
                    local startTime, duration, known = ReadCooldown(choice)
                    if known then view.itemStart, view.itemDuration = startTime, duration end
                end
                Bars:Paint(record, child, choice, now)
            end
        end
    end,
    onDefaultItem = function(_, record, index, choice)
        return Bars:SetDefaultItem(record.byIndex[index], choice and choice.entry)
    end,
    onEquip = function(_, record, index, choice)
        return Bars:Equip(record.byIndex[index], choice and choice.entry)
    end,
    onDragStart = function(button, record, index, choice)
        if not choice or choice.kind ~= "item" or AUTO[choice.category] then return false end
        local desc = record.byIndex[index]
        local menu = record.menus[record.primary[index]]
        if not desc or #desc.options <= 1 or not menu then return false end
        if not YAB.ReorderDrag:Begin(Bars, button, menu.choices, {
            texture = choice.entry.icon, vertical = true, reverse = menu.direction == "up",
            onCancel = CancelOptionDrag,
        }) then return false end
        Bars:HideTooltip()
        Bars.drag = { button = button, choice = choice }
        return true
    end,
    onDragTarget = function() return YAB.ReorderDrag:GetTarget(Bars) end,
    onDragStop = function(button, _, _, source, _, target, before)
        local drag = Bars.drag
        if not drag or drag.button ~= button then return end
        Bars.drag = nil
        YAB.ReorderDrag:Clear(Bars)
        if target and source == drag.choice and target.category == source.category then
            return Bars:MoveOption(source.category, source.id, target.id, before)
        end
    end,
    onWheel = function(button, record, index, delta)
        local menu = record.menus[button]
        if not menu or menu.pages <= 1 or delta == 0 then return end
        local page = math.min(menu.pages, math.max(1, menu.page + (delta > 0 and -1 or 1)))
        if page ~= menu.page then
            Bars:HideTooltip()
            Bars:PrepareMenu(record, button, record.byIndex[index], GetTime(), page)
        end
    end,
}
