local _, YUI = ...
YUI = _G.YUI or YUI
if not YUI or not (YUI.IsRetail or YUI.IsWrath or YUI.IsForever) then return end
local GUI, API = YUI.GUI2, YUI.API.PaperDoll
local Forever, Security = YUI.IsForever, YUI.API.Security
local IsSecret = Security.IsSecretValue or _G.issecretvalue or function() return false end
local unpack = unpack or table.unpack
local Overlays = {}
YUI.CharacterEquipmentOverlays = Overlays
local records = setmetatable({}, { __mode = "k" })
local flyoutEquipped = {}
local flyoutComparisonActive = false
local hooks = setmetatable({}, { __mode = "k" })
local flyoutHooked = false
local prefixes = { "Character", "Inspect" }
local slots = {
    { "Head", 1 }, { "Neck", 2 }, { "Shoulder", 3 }, { "Back", 15 },
    { "Chest", 5 }, { "Shirt", 4 }, { "Tabard", 19 }, { "Wrist", 9 },
    { "Hands", 10, true }, { "Waist", 6, true }, { "Legs", 7, true },
    { "Feet", 8, true }, { "Finger0", 11, true }, { "Finger1", 12, true },
    { "Trinket0", 13, true }, { "Trinket1", 14, true },
    { "MainHand", 16, true }, { "SecondaryHand", 17 }, { "Ranged", 18 },
}

local STYLE_DEFAULTS = {
    level = { prefix = "slotLevel", size = 14, x = 8, y = -2, mode = "quality" },
    enchant = { prefix = "slotEnchant", size = 12, x = 8, y = -20, mode = "fixed" },
    durability = { prefix = "slotDurability", size = 12, x = 0, y = 2, mode = "gradient" },
}
local styles = { level = {}, enchant = {}, durability = {} }
local preview, previewDB, banner, previewTooltipOwner
local previewItems = {}
local WHITE = { r = 1, g = 1, b = 1 }
local ENCHANT_COLOR = { r = .35, g = 1, b = .35 }
local ENCHANT_MIN_SIZE = 9
local ENCHANT_GAP = 4
local GEM_GAP = 0
local weaponLayouts = {}
local layoutRestoreOwner = {}
local restorePending = false
local settingsButton, previewButton
local weaponNames = { "MainHand", "SecondaryHand", "Ranged", "Ammo" }
local WEAPON_BOTTOM_INSET = 32

local function InCombat()
    local check = Forever and Security.InCombatLockdown or InCombatLockdown
    return check and check() or false
end

-- 原生槽只读时允许受保护。写入前单独检查实际要修改的对象，权限不跨刷新缓存。
local function CheckAccess(object, write, combat, aspect)
    if object.CanBeAccessedInContext then
        local allowed = object:CanBeAccessedInContext()
        if IsSecret(allowed) or allowed ~= true then return false end
    end
    if object.IsForbidden then
        local blocked = object:IsForbidden()
        if IsSecret(blocked) or blocked ~= false then return false end
    end
    if write and object.CanChangeProtectedState then
        local allowed = object:CanChangeProtectedState()
        if IsSecret(allowed) or allowed ~= true then return false end
    end
    if write and combat and object.IsProtected then
        local protected = object:IsProtected()
        if IsSecret(protected) or protected ~= false then return false end
    end
    if aspect and object.HasAnyForbiddenAspects then
        local blocked = object:HasAnyForbiddenAspects(aspect)
        if IsSecret(blocked) or blocked ~= false then return false end
    end
    return true
end

local function Accessible(object, write, combat, aspect)
    if not Forever then return object ~= nil end
    if IsSecret(object) or not object then return false end
    local ok, allowed = pcall(CheckAccess, object, write, combat, aspect)
    return ok and allowed
end
Overlays.CanAccessFrame = Accessible

local aspects = Forever and Enum and Enum.ForbiddenAspect
local function CanHook(object)
    return Accessible(object, false, false, aspects and aspects.ScriptBindings) and type(object.HookScript) == "function"
end

local function Shown(object)
    if not Accessible(object) or type(object.IsShown) ~= "function" then return false end
    local shown = object:IsShown()
    return (not Forever or not IsSecret(shown)) and shown
end

local function NativeChild(frame, parent)
    if not parent or not frame.GetParent then return true end
    local actual = frame:GetParent()
    return not IsSecret(actual) and actual == parent
end

-- 仅处理仍属于原生装备容器的按钮。保留全局名的换肤也可能把槽位移到另一窗口。
local function SlotContainer(prefix)
    local character = prefix == "Character"
    local host = _G[prefix .. "Frame"]
    local doll = _G[character and "PaperDollFrame" or "InspectPaperDollFrame"]
    local items = _G[character and "PaperDollItemsFrame" or "InspectPaperDollItemsFrame"]
    if not Accessible(host) or not NativeChild(host, UIParent)
        or not Accessible(doll) or not NativeChild(doll, host) then return end
    if items and (not Accessible(items) or not NativeChild(items, doll)) then return end
    return items or doll
end

local function SamePoint(button, point)
    if button:GetNumPoints() ~= 1 then return false end
    local a, b, c, x, y = button:GetPoint(1)
    return a == point[1] and b == point[2] and c == point[3] and x == point[4] and y == point[5]
end

local function RestoreLayout(layout)
    for _, entry in ipairs(layout) do
        if Accessible(entry.button, true) and (not Forever or NativeChild(entry.button, entry.parent))
            and SamePoint(entry.button, entry.applied) then
            entry.button:ClearAllPoints()
            for _, point in ipairs(entry.original) do entry.button:SetPoint(unpack(point)) end
        end
    end
end

local function RestoreWeaponLayouts()
    if InCombat() then
        if YUI.Event and not restorePending and next(weaponLayouts) then
            restorePending = true
            YUI.Event:Once("PLAYER_REGEN_ENABLED", RestoreWeaponLayouts, layoutRestoreOwner)
        end
        return
    end
    if restorePending and YUI.Event then YUI.Event:OffOwner(layoutRestoreOwner) end
    restorePending = false
    for prefix, layout in pairs(weaponLayouts) do
        RestoreLayout(layout)
        weaponLayouts[prefix] = nil
    end
end

local function GetWeaponStride(gemSize)
    return math.max(80, 40 + gemSize * 2 + GEM_GAP + 8) - gemSize / 2
end

local function LayoutWeapons(prefix, db, container)
    if restorePending and YUI.Event then YUI.Event:OffOwner(layoutRestoreOwner); restorePending = false end
    if InCombatLockdown and InCombatLockdown() then return end
    local gemSize = math.max(8, math.min(24, tonumber(db.slotGemSize) or 16))
    local stride = GetWeaponStride(gemSize)
    local signature = stride * 100
    for index, name in ipairs(weaponNames) do
        local button = _G[prefix .. name .. "Slot"]
        if button and Forever and (not Accessible(button, true) or not NativeChild(button, container)) then return end
        if Shown(button) then signature = signature + 2 ^ index end
    end
    local current = weaponLayouts[prefix]
    if current then
        if current.signature == signature then return end
        RestoreLayout(current)
        weaponLayouts[prefix] = nil
    end
    local first = _G[prefix .. "MainHandSlot"]
    if not first or not first.GetNumPoints or first:GetNumPoints() == 0 then return end
    local left = _G[prefix .. "WristSlot"] or _G[prefix .. "HeadSlot"]
    local right = _G[prefix .. "Trinket1Slot"] or _G[prefix .. "HandsSlot"]
    if not Accessible(left) or not Accessible(right) then return end
    if Forever and (not NativeChild(left, container) or not NativeChild(right, container)) then return end
    local scale = first:GetEffectiveScale()
    local lx, ly = left:GetCenter()
    local rx, ry = right:GetCenter()
    local _, baseline = first:GetCenter()
    if Forever and (IsSecret(lx) or IsSecret(ly) or IsSecret(rx) or IsSecret(ry)
        or IsSecret(baseline) or IsSecret(scale) or not scale or scale <= 0) then return end
    if not lx or not ly or not rx or not ry or not baseline then return end
    local leftScale, rightScale = left:GetEffectiveScale(), right:GetEffectiveScale()
    if Forever and (IsSecret(leftScale) or IsSecret(rightScale) or not leftScale or not rightScale) then return end
    lx, ly = lx * leftScale / scale, ly * leftScale / scale
    rx, ry = rx * rightScale / scale, ry * rightScale / scale
    local host = _G[prefix .. "Frame"]
    if Forever and host and not Accessible(host) then return end
    local bottom = host and host:GetBottom()
    if Forever and IsSecret(bottom) then return end
    if bottom then
        -- The panel bottom owns this row: the native baseline must not prevent downward placement.
        local hostScale, height = host:GetEffectiveScale(), first:GetHeight()
        if Forever and (IsSecret(hostScale) or IsSecret(height) or not hostScale or not height) then return end
        baseline = bottom * hostScale / scale + WEAPON_BOTTOM_INSET + height / 2
    end
    local center = (lx + rx) / 2
    local ranged = _G[prefix .. "RangedSlot"]
    local hasRanged = Shown(ranged)
    local layout = { signature = signature }
    for _, name in ipairs(weaponNames) do
        local button = _G[prefix .. name .. "Slot"]
        if Shown(button) and button.GetNumPoints then
            local original = {}
            for i = 1, button:GetNumPoints() do original[i] = {button:GetPoint(i)} end
            layout[#layout + 1] = { button = button, original = original, name = name, parent = container }
        end
    end
    if #layout == 0 then return end
    for _, entry in ipairs(layout) do
        local point
        if entry.name == "Ammo" then
            point = hasRanged and {"LEFT", ranged, "RIGHT", 19, 0}
                or {"TOPRIGHT", right, "BOTTOMRIGHT", 0, -8}
        else
            local offset = entry.name == "MainHand" and (hasRanged and -stride or -stride / 2)
                or entry.name == "Ranged" and stride or (hasRanged and 0 or stride / 2)
            -- Only the large icons define the row center; sockets and ammo are independent.
            point = {"CENTER", left, "CENTER", center - lx + offset, baseline - ly}
        end
        entry.applied = point
        entry.button:ClearAllPoints()
        entry.button:SetPoint(unpack(point))
    end
    weaponLayouts[prefix] = layout
end
local GOLD_START, GOLD_END = { 1, .50, 0 }, { 1, .90, .35 }
local PREVIEW_GEMS = { "Interface\\Icons\\INV_Misc_Gem_Ruby_01", "Interface\\Icons\\INV_Misc_Gem_Sapphire_01",
    "Interface\\ItemSocketingFrame\\UI-EmptySocket-Blue", "Interface\\ItemSocketingFrame\\UI-EmptySocket-Prismatic" }
local function T(key)
    local locale = YUI.Locale and YUI.Locale:Get("CharacterEquipmentInfo")
    return locale and locale[key] or key
end
local function Number(value, fallback, minimum, maximum)
    value = tonumber(value)
    if not value or value ~= value then return fallback end
    return math.max(minimum, math.min(maximum, math.floor(value + .5)))
end
local function ReadStyle(db, key, target)
    local defaults = STYLE_DEFAULTS[key]
    local prefix = defaults.prefix
    target = target or {}
    target.font = type(db[prefix .. "Font"]) == "string" and db[prefix .. "Font"] or
        (GUI.GetFont and GUI:GetFont("font.family.body") or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
    target.size = Number(db[prefix .. "Size"], defaults.size, 8, 24)
    target.x = Number(db[prefix .. "OffsetX"], defaults.x, -40, 60)
    target.y = Number(db[prefix .. "OffsetY"], defaults.y, -60, 40)
    local outline = db[prefix .. "Outline"] or "outlineShadow"
    local effect=outline:lower()
    target.outline = (outline=="" or effect=="none" or effect=="shadow") and ""
        or effect:find("thick",1,true) and "THICKOUTLINE" or "OUTLINE"
    target.shadow = effect:find("shadow",1,true) ~= nil
    if db[prefix.."Monochrome"] then target.outline=target.outline~="" and target.outline..",MONOCHROME" or "MONOCHROME" end
    target.mode = db[prefix .. "ColorMode"] or (key == "level" and db.slotColorMode) or defaults.mode
    target.color = db[prefix .. "Color"] or (key == "level" and db.slotColor) or (key == "enchant" and ENCHANT_COLOR) or WHITE
    return target
end

local function SetText(region, text)
    local current = region:GetText()
    if Forever and IsSecret(current) then return end
    if (current or "") ~= text then region:SetText(text) end
end

local function FormatEnchantStat(part, labels)
    part = part:match("^%s*(.-)%s*$")
    local format = labels.format
    local stop, pointUnit = format.stop, format.pointUnit
    if stop and part:sub(-#stop) == stop then part = part:sub(1, -#stop - 1) end

    local unit = ""
    if pointUnit and part:sub(-#pointUnit) == pointUnit then
        unit = pointUnit
        part = part:sub(1, -#unit - 1)
    end
    local name, value = part:match("^(.-)%s*([+-]%d+[.,]?%d*%%?)%s*$")
    if not value then value, name = part:match("^([+-]%d+[.,]?%d*%%?)%s*(.-)$") end
    local label = name and labels[name:lower()]
    if type(label) == "string" then
        if format.valueFirst then return value .. " " .. label end
        return label .. value .. unit
    end
    if format.periodic then
        for _, entry in ipairs(format.periodic) do
            local amount, periodUnit = part:match(entry[1])
            if amount then return entry[2] .. "+" .. amount .. (periodUnit or "") end
        end
    end
end

local function FormatEnchant(text)
    if YUI.IsRetail then
        local _, separatorEnd = text:find(" - ", 1, true)
        if separatorEnd and text:sub(separatorEnd + 1):find("%S") then
            text = text:sub(separatorEnd + 1)
        end
    end

    local locale = YUI.Locale
    if text == "" or not locale then return text end
    local clientLocale = locale:GetClientLocale()
    if clientLocale ~= "enUS" and clientLocale ~= "zhCN" and clientLocale ~= "zhTW" then return text end
    local labels = locale:Resolve("CharacterEquipmentInfo", "slot.enchant.stats", clientLocale)
    if not labels then return text end

    local stats, badge = text:match("^(.-)(%s*|A:[^|]+|a%s*)$")
    stats = (stats or text):gsub("，", "/"):gsub(",%s+", "/")
    local join = labels.format.join
    if join then stats = stats:gsub(join .. "(%s*[+-]%d)", "/%1") end
    local parts = {}
    for part in (stats .. "/"):gmatch("(.-)/") do
        local short = FormatEnchantStat(part, labels)
        if not short then return text end
        parts[#parts + 1] = short
    end
    -- 只有整条都识别为数值属性才分行，原始提示和末尾品质图标保持完整。
    if YUI.IsForever and (#parts == 2 or #parts == 3) then
        return table.concat(parts, "\n") .. (badge or ""), #parts
    end
    return table.concat(parts, " / ") .. (badge or "")
end

local function Acquire(button, left, flyout, weapon, combat)
    local record = records[button]
    if record then return record end
    -- Creating a child of a protected slot is deferred until out of combat.
    if combat or InCombat() then return nil end
    if Forever and not Accessible(button, true) then return nil end
    local frame = GUI:CreateFrame(button, { width = 1, height = 1 })
    if Forever then frame:Hide() end
    frame:SetAllPoints(button)
    frame:EnableMouse(false)
    record = { frame = frame, button = button, left = left, flyout = flyout, weapon = weapon, data = {}, gems = {} }
    if Forever then
        record.data.gems, record.data.pendingItems = {}, {}
        record.liveData = record.data
        record.levelStyle, record.durabilityStyle = {}, {}
    end
    record.level = GUI:CreateText(frame, "", 12, "color.text.primary", left and "RIGHT" or "LEFT")
    record.enchant = GUI:CreateText(frame, "", 10, "color.text.primary", left and "RIGHT" or "LEFT")
    record.durability = GUI:CreateText(frame, "", 11, "color.text.primary", "CENTER")
    -- ApplyTextStyle caches the last RGB. A theme repaint must not overwrite
    -- these values behind the cache, including on inspect and flyout buttons.
    record.level.gui2ColorKey = nil
    record.enchant.gui2ColorKey = nil
    record.durability.gui2ColorKey = nil
    record.enchant:SetWordWrap(false)
    if record.enchant.SetMaxLines then record.enchant:SetMaxLines(1) end
    record.enchantStyle = { lines = 1, raise = 0 }
    record.enchant:SetWidth(0)
    if YUI.IsForever then
        record.level:SetJustifyH("LEFT")
        record.level:SetWordWrap(false)
    elseif flyout then
        record.level:SetJustifyH("RIGHT")
        record.level:SetWordWrap(false)
    end
    if weapon then
        if not YUI.IsForever then record.level:SetJustifyH("CENTER") end
        record.level:SetWordWrap(false)
        record.enchant:SetJustifyH("CENTER")
    end
    for index = 1, 4 do
        local gem = GUI:CreateTexture(frame, nil, "ARTWORK")
        record.gems[index] = gem
        gem:Hide()
    end
    records[button] = record
    return record
end

local function HookWeaponPreview(button, record)
    if not record.previewHooked and CanHook(button) then
        record.previewHooked = true
        button:HookScript("OnEnter", function()
            local tooltip = _G.GameTooltip
            if not preview or not record.active or record.data.link ~= "preview" or not tooltip then return end
            tooltip:SetOwner(button, "ANCHOR_RIGHT")
            tooltip:SetText(T("preview.active"))
            if record.data.enchant then tooltip:AddLine(record.data.enchant, ENCHANT_COLOR.r, ENCHANT_COLOR.g, ENCHANT_COLOR.b, true) end
            tooltip:Show()
            previewTooltipOwner = button
        end)
        button:HookScript("OnLeave", function()
            if previewTooltipOwner == button then
                if _G.GameTooltip then _G.GameTooltip:Hide() end
                previewTooltipOwner = nil
            end
        end)
    end
end

local function AcquireSlot(button, slot, combat)
    local id = slot[2]
    local record = Acquire(button, slot[3], false, id >= 16 and id <= 18 and id, combat)
    if record and record.weapon then record.weaponAnchor = button end
    return record
end

local function ApplyTextFont(region, style, cache, size)
    if cache.font ~= style.font or cache.size ~= size or cache.outline ~= style.outline then
        region:SetFont(style.font, size, style.outline)
        cache.font, cache.size, cache.outline = style.font, size, style.outline
    end
end

local function ApplyTextStyle(region, style, data, cache)
    if cache.shadow ~= style.shadow then
        region:SetShadowColor(0, 0, 0, style.shadow and 1 or 0)
        region:SetShadowOffset(style.shadow and 1 or 0, style.shadow and -1 or 0)
        cache.shadow = style.shadow
    end
    local r, g, b = 1, 1, 1
    if style.mode == "gradient" and data.durability then
        r, g, b = math.min(1, 2 * (1 - data.durability)), math.min(1, 2 * data.durability), 0
    elseif style.mode == "quality" and data.quality then
        r, g, b = YUI.API.Item.GetQualityColor(data.quality)
    elseif type(style.color) == "table" then
        r, g, b = style.color.r or style.color[1] or 1, style.color.g or style.color[2] or 1, style.color.b or style.color[3] or 1
    end
    if cache.r ~= r or cache.g ~= g or cache.b ~= b then
        region:SetTextColor(r, g, b)
        cache.r, cache.g, cache.b = r, g, b
    end
end

local function Place(record, key, style, x, y)
    local cache = record[key .. "Style"]
    if not cache then cache = {}; record[key .. "Style"] = cache end
    local region = record[key]
    if key ~= "enchant" then ApplyTextFont(region, style, cache, style.size) end
    ApplyTextStyle(region, style, record.data, cache)
    if cache.x ~= x or cache.y ~= y or cache.anchor ~= record.weaponAnchor then
        region:ClearAllPoints()
        if key == "durability" then
            if YUI.IsForever then region:SetPoint("BOTTOMRIGHT", record.button, "BOTTOMRIGHT", x - 2, y + 2)
            else region:SetPoint("BOTTOM", record.button, "BOTTOM", x, y) end
        elseif YUI.IsForever and key == "level" then
            local offsetX = (record.flyout or record.weapon) and 1 or 1 - STYLE_DEFAULTS.level.x
            local offsetY = record.flyout and 0 or (record.weapon and -1 or 1)
            region:SetPoint("TOPLEFT", record.button, "TOPLEFT", x + offsetX, y + offsetY)
        elseif record.weapon then
            region:SetPoint("TOP", record.button, "BOTTOM", x, y)
        elseif record.flyout then
            region:SetPoint("TOPRIGHT", record.button, "TOPRIGHT", x - 2, y)
        else
            region:SetPoint(record.left and "TOPRIGHT" or "TOPLEFT", record.button,
                record.left and "TOPLEFT" or "TOPRIGHT", (record.left and -1 or 1) * x, y)
        end
        cache.x, cache.y = x, y
        cache.anchor = record.weaponAnchor
    end
end

local function PublicDimension(value)
    if type(value) == "number" and not IsSecret(value) then return value end
end

local function GetCenterX(frame)
    if not Accessible(frame) or not frame.GetCenter then return end
    local x = frame:GetCenter()
    if Forever then
        local scale = PublicDimension(frame:GetEffectiveScale())
        return PublicDimension(x) and scale and x * scale
    end
    return x and x * frame:GetEffectiveScale()
end

local function GetEnchantWidth(record, centerX, gemSize)
    if record.weapon then return math.floor(GetWeaponStride(gemSize) - ENCHANT_GAP) end
    if not centerX then return nil end

    local button = record.button
    local slotX = button:GetCenter()
    if Forever then slotX = PublicDimension(slotX) end
    if not slotX then return nil end
    local scale, width = button:GetEffectiveScale(), button:GetWidth()
    if Forever and (not PublicDimension(scale) or scale <= 0 or not PublicDimension(width)) then return nil end
    local center = centerX / scale
    local distance = record.left and slotX - center or center - slotX
    return math.max(0, math.floor(distance - width / 2 - styles.enchant.x - ENCHANT_GAP / 2))
end

local function FitEnchant(region, cache, text, lines, width, heightLimit)
    if cache.lines ~= lines then
        region:SetWordWrap(lines > 1)
        if region.SetMaxLines then region:SetMaxLines(lines) end
        cache.lines = lines
    end
    if cache.clipped then region:SetWidth(0) end
    SetText(region, width == 0 and "" or text)
    local style = styles.enchant
    local minimum = math.min(ENCHANT_MIN_SIZE, style.size)
    local start = heightLimit and math.min(style.size, math.max(minimum, math.floor(heightLimit / lines))) or style.size
    local getWidth = region.GetUnboundedStringWidth or region.GetStringWidth
    local measureWidth = width and width > 0 and text ~= ""
    for size = start, minimum, -1 do
        ApplyTextFont(region, style, cache, size)
        local measured, height
        if measureWidth then
            measured = getWidth(region)
            if YUI.IsForever then measured = PublicDimension(measured) end
        end
        if heightLimit then
            height = region.GetStringHeight and PublicDimension(region:GetStringHeight())
            if not height or height <= 0 then height = lines * size end
        end
        -- 受限宽度直接用槽位限宽，不因测不到宽度反复缩字。
        if size == minimum or ((not measured or measured <= width) and (not height or height <= heightLimit)) then
            cache.clipped = measureWidth and (not measured or measured > width)
            if cache.clipped then region:SetWidth(width) end
            return height
        end
    end
end

local function RenderEnchant(record, source, width, y, gemSize, gemY)
    if record.enchantSource ~= source then
        record.enchantSource = source
        record.enchantDisplay, record.enchantLines = FormatEnchant(source)
    end
    local text, region, style, cache = record.enchantDisplay, record.enchant, styles.enchant, record.enchantStyle
    local lines, inset = record.enchantLines or 1
    if lines > 1 then
        inset = 0
        if record.weapon then
            inset = -y
        elseif gemSize then
            -- 宝石在同侧上方，按下缘预留空间。
            inset = math.max(0, math.ceil((styles.level.size + gemSize) / 2 - styles.level.y - gemY))
        end
    end
    if cache.text == text and cache.width == width and cache.baseSize == style.size and cache.inset == inset
        and cache.font == style.font and cache.outline == style.outline then return cache.raise end

    local bottom, height
    if lines > 1 then
        -- 侧栏可借用原生槽间距的两点，武器在面板底部留一点。
        bottom = record.weapon and WEAPON_BOTTOM_INSET - 1 or (PublicDimension(record.button:GetHeight()) or 36) + 2
        local heightLimit = bottom - inset
        local minimum = math.min(ENCHANT_MIN_SIZE, style.size)
        while lines > 1 do
            if heightLimit >= lines * minimum then
                height = FitEnchant(region, cache, text, lines, width, heightLimit)
                if height <= heightLimit then break end
            end
            text = text:gsub("\n", " / ", 1)
            lines = lines - 1
        end
    end
    if lines == 1 then FitEnchant(region, cache, text, lines, width) end
    cache.text, cache.width, cache.baseSize, cache.inset = record.enchantDisplay, width, style.size, inset
    cache.raise = 0
    if lines > 1 and not record.weapon then
        -- 围绕原单行位置展开，额外偏移仍由玩家设置决定。
        local top = STYLE_DEFAULTS.enchant.y + math.floor((height - cache.size) / 2)
        cache.raise = math.min(-inset, math.max(top, math.ceil(height - bottom))) - STYLE_DEFAULTS.enchant.y
    end
    return cache.raise
end

local function CheckCombatRegions(record, gemLimit)
    if not CheckAccess(record.level, true, true) or not CheckAccess(record.enchant, true, true)
        or not CheckAccess(record.durability, true, true) then return false end
    for i = 1, gemLimit do
        if not CheckAccess(record.gems[i], true, true, aspects and aspects.SetTexture) then return false end
    end
    return true
end

local function HideRecord(record, combat)
    record.active = false
    if Forever and (not record.shown or not Accessible(record.frame, true, combat)) then return end
    record.frame:Hide()
    record.shown, record.inspectGUID = false, nil
end

local function Render(record, db, flyout, centerX, combat)
    local data = record.data
    if not data.link then
        if not Forever or record.shown then record.frame:Hide(); record.shown = false end
        return
    end
    local count = not flyout and db.slotGems ~= false and #data.gems or 0
    -- 战斗只接触可见及需要清空的宝石，脱战仍同步全部图标的配置。
    local combatDisplay = Forever and combat
    local gemLimit = combatDisplay and math.max(count, record.gemCount or 0) or 4
    if combatDisplay then
        local ok, allowed = pcall(CheckCombatRegions, record, gemLimit)
        if not ok or not allowed then record.active = false; return end
    end
    local size = Number(db.slotGemSize, 16, 8, 24)
    local enchantX, enchantY = styles.enchant.x, styles.enchant.y
    if record.weapon then
        if not record.weaponLevelWidthSet then
            record.level:SetWidth(36)
            record.weaponLevelWidthSet = true
        end
        local levelY = styles.level.y + 2
        Place(record, "level", styles.level, styles.level.x - 8, levelY)
        local enchantGap = YUI.IsForever and 3 or styles.level.size
        enchantX, enchantY = enchantX - 8, enchantY + 20 + levelY - enchantGap
    else
        Place(record, "level", styles.level,
            flyout and Number(db.slotFlyoutOffsetX, 0, -40, 60) or styles.level.x,
            flyout and Number(db.slotFlyoutOffsetY, -3, -60, 40) or styles.level.y)
    end
    local x, y = Number(db.slotGemOffsetX, 4, -40, 60), Number(db.slotGemOffsetY, 0, -40, 40)
    local enchant = not flyout and db.slotEnchant ~= false and data.enchant or ""
    local raise = RenderEnchant(record, enchant, enchant ~= "" and GetEnchantWidth(record, centerX, size) or nil,
        enchantY, count > 0 and size, y)
    Place(record, "enchant", styles.enchant, enchantX, enchantY + raise)
    Place(record, "durability", styles.durability, styles.durability.x, styles.durability.y - 2)
    local level = ((flyout and db.slotFlyout ~= false) or (not flyout and db.slotItemLevel ~= false))
        and data.level and tostring(math.floor(data.level + 0.5)) or ""
    if flyout and level ~= "" and flyoutComparisonActive
            and type(flyoutEquipped.level) == "number" and type(data.level) == "number"
            and data.level > flyoutEquipped.level then
        if YUI.IsForever then
            level = level .. (data.level >= 100 and "|A:bags-greenarrow:11:11:0:1|a" or "|A:bags-greenarrow:12:12:0:1|a")
        else
            level = "|A:bags-greenarrow:0:0:2:2|a" .. level
        end
    end
    SetText(record.level, level)
    for index = 1, gemLimit do
        local gem, icon = record.gems[index], index <= count and data.gems[index] or nil
        if (not combatDisplay or index <= count) and (record.gemSize ~= size or record.gemX ~= x or record.gemY ~= y
            or record.gemAnchor ~= record.weaponAnchor or record.gemCount ~= count
            or record.gemAnchorX ~= styles.enchant.x or record.gemAnchorY ~= styles.enchant.y
            or record.gemAnchorSize ~= styles.enchant.size or record.gemLevelSize ~= styles.level.size
            or record.gemLevelY ~= styles.level.y) then
            gem:SetSize(size, size)
            gem:ClearAllPoints()
            if record.weapon then
                gem:SetPoint("RIGHT", record.button, "LEFT", -x,
                    ((count - 1) / 2 - (index - 1)) * (size + GEM_GAP) + y)
            else
                local direction = record.left and -1 or 1
                local distance = x + (index - 1) * (size + GEM_GAP)
                if YUI.IsForever then
                    gem:SetPoint(record.left and "RIGHT" or "LEFT", record.button,
                        record.left and "TOPLEFT" or "TOPRIGHT",
                        direction * (distance + STYLE_DEFAULTS.level.x), y + styles.level.y + 1 - styles.level.size / 2)
                else
                    gem:SetPoint(record.left and "RIGHT" or "LEFT", record.level,
                        record.left and "LEFT" or "RIGHT", direction * distance, y)
                end
            end
        end
        if record[index] ~= icon then
            gem:SetTexture(icon)
            gem:SetShown(icon ~= nil)
            record[index] = icon
        end
    end
    record.gemSize, record.gemX, record.gemY = size, x, y
    record.gemAnchor, record.gemCount = record.weaponAnchor, count
    record.gemAnchorX, record.gemAnchorY, record.gemAnchorSize = styles.enchant.x, styles.enchant.y, styles.enchant.size
    record.gemLevelSize = styles.level.size
    record.gemLevelY = styles.level.y
    local durability = (not YUI.IsForever or not flyout) and db.slotDurability ~= false and data.durability or nil
    SetText(record.durability, durability and durability < 1 and string.format("%d%%", math.floor(durability * 100 + 0.5)) or "")
    if not Forever or not record.shown then record.frame:Show(); record.shown = true end
end

local function CharacterSheetStyle()
    local provider = _G.EllesmereUI
    if not provider or type(provider.GetBlizzWindowStyle) ~= "function" then return end
    local ok, style = pcall(provider.GetBlizzWindowStyle, "charsheet")
    if ok and not IsSecret(style) and type(style) == "string" then return style end
end

function Overlays:IsCharacterSheetSkinned()
    local style = CharacterSheetStyle()
    return style == "eui" or style == "modern"
end

function Overlays:IsSuppressed()
    -- 保留原生外观时也可能提供槽位标注，未知的已启用样式仍按槽位冲突处理。
    local style = CharacterSheetStyle()
    return style ~= nil and style ~= "" and style ~= "off"
end

local function SlotsEnabled(db)
    return db.slotItemLevel ~= false or db.slotEnchant ~= false or db.slotGems ~= false or db.slotDurability ~= false
end

-- 只补已载入按钮的隐藏子层，不打开窗口、不扫装备、不动原生锚点。
function Overlays:PrepareForever(db)
    if not Forever or not db or InCombat() or not SlotsEnabled(db) or self:IsSuppressed() then return end
    for _, prefix in ipairs(prefixes) do
        local container = SlotContainer(prefix)
        if container then
            for _, slot in ipairs(slots) do
                local button = _G[prefix .. slot[1] .. "Slot"]
                if not IsSecret(button) and button and not records[button] and Accessible(button)
                    and NativeChild(button, container) then
                    AcquireSlot(button, slot, false)
                end
            end
        end
    end
end

function Overlays:IsPreviewing() return preview == true end

function Overlays:BindPreviewButton(button)
    previewButton = button
    button:SetText(T(preview and "preview.stop" or "preview.random"))
    button:HookScript("OnHide", function()
        if previewButton == button then previewButton = nil end
    end)
end

local function UpdateSettingsButton(combat)
    local host = _G.CharacterFrame
    if not GUI.CreateBlizzardIconButton or not Accessible(host) then return end
    if settingsButton and not Accessible(settingsButton, true, combat) then return end
    if Forever and not NativeChild(host, UIParent) then
        if settingsButton and settingsButton:IsShown() then settingsButton:Hide() end
        return
    end
    local created = false
    if not settingsButton then
        if combat then return end
        local atlas = "Warfronts-BaseMapIcons-Empty-Workshop-Minimap"
        local hasAtlas, atlasInfo
        if C_Texture and type(C_Texture.GetAtlasInfo) == "function" then
            hasAtlas, atlasInfo = pcall(C_Texture.GetAtlasInfo, atlas)
        end
        settingsButton = GUI:CreateBlizzardIconButton(host, {
            atlas = hasAtlas and atlasInfo and atlas or nil,
            size = 22, texture = GUI:GetSettingsIcon("settings"), crop = false,
            tooltip = T("settings.open"),
            onClick = function()
                if YUI.Settings and YUI.Settings.OpenComponentFeature then
                    YUI.Settings:OpenComponentFeature("CharacterEquipmentInfo")
                end
            end,
        })
        settingsButton.icon:ClearAllPoints()
        settingsButton.icon:SetSize(16, 16)
        settingsButton.icon:SetPoint("CENTER", settingsButton, "CENTER", 0, 0)
        if YUI.IsForever then settingsButton:SetHitRectInsets(0, 0, 0, 0) end
        created = true
    end
    -- 标题栏可在显示或换肤后重排层级；仅在创建时置顶会留下被遮挡的命中区域。
    if (created or YUI.IsForever) and not combat then
        local close = host.CloseButton or _G.CharacterFrameCloseButton
        local point, relative, relativePoint, x, y = "RIGHT", close, "LEFT", -5, 0
        if not close then point, relative, relativePoint, x, y = "TOPRIGHT", host, "TOPRIGHT", -40, -6 end
        local count = settingsButton:GetNumPoints()
        local a, b, c, px, py
        if count == 1 then a, b, c, px, py = settingsButton:GetPoint(1) end
        if count ~= 1 or a ~= point or b ~= relative or c ~= relativePoint or px ~= x or py ~= y then
            settingsButton:ClearAllPoints()
            settingsButton:SetPoint(point, relative, relativePoint, x, y)
        end
        local border = host.BorderFrame
        local level = math.max(host:GetFrameLevel() + 10,
            close and close:GetFrameLevel() + 1 or 0, border and border:GetFrameLevel() + 1 or 0)
        if YUI.IsForever then
            local title, nineSlice = host.TitleContainer, host.NineSlice
            level = math.max(level, title and title:GetFrameLevel() + 1 or 0, nineSlice and nineSlice:GetFrameLevel() + 1 or 0)
            local strata = (close or host):GetFrameStrata()
            if settingsButton:GetFrameStrata() ~= strata then settingsButton:SetFrameStrata(strata) end
        end
        if settingsButton:GetFrameLevel() ~= level then settingsButton:SetFrameLevel(level) end
    end
    local shown = Shown(_G.PaperDollFrame)
    if not Forever or settingsButton:IsShown() ~= shown then settingsButton:SetShown(shown) end
end

function Overlays:StopPreview()
    preview, previewDB = false, nil
    local combat = Forever and InCombat()
    if Accessible(previewButton, true, combat) then previewButton:SetText(T("preview.random")) end
    if previewTooltipOwner then
        if Accessible(_G.GameTooltip, true, combat) then _G.GameTooltip:Hide() end
        previewTooltipOwner = nil
    end
    if Accessible(banner, true, combat) then banner:Hide() end
    for key in pairs(previewItems) do previewItems[key] = nil end
end

function Overlays:Preview(db)
    if self:IsSuppressed() then self:Refresh(db); return end
    if InCombat() then return end
    if not (_G.PaperDollFrame and _G.PaperDollFrame:IsShown()) and _G.ToggleCharacter then
        ToggleCharacter("PaperDollFrame")
    end
    if not (_G.PaperDollFrame and _G.PaperDollFrame:IsShown()) then return end
    preview, previewDB = true, db
    if previewButton then previewButton:SetText(T("preview.stop")) end
    for _, slot in ipairs(slots) do
        local data = { link = "preview", level = math.random(100, 300), quality = math.random(2, 5),
            enchant = T("preview.enchant" .. math.random(1, 3)), durability = math.random(0, 100) / 100, gems = {} }
        data.gems[1], data.gems[2] = PREVIEW_GEMS[math.random(1, 2)], PREVIEW_GEMS[math.random(3, 4)]
        for index = 3, math.random(2, 4) do data.gems[index] = PREVIEW_GEMS[math.random(1, 4)] end
        previewItems[slot[2]] = data
    end
    local model = _G.CharacterModelScene or _G.CharacterModelFrame or _G.PaperDollFrame
    if not banner then
        banner = GUI:CreateFrame(_G.PaperDollFrame, { width = 250, height = 50 })
        banner:EnableMouse(false)
        banner.label = GUI:CreateText(banner, "", 32, "color.text.primary", "CENTER")
        banner.label:SetAllPoints(banner)
    end
    banner:SetFrameStrata(_G.PaperDollFrame:GetFrameStrata())
    banner:SetFrameLevel(math.max(_G.PaperDollFrame:GetFrameLevel(), model:GetFrameLevel()) + 20)
    banner:ClearAllPoints()
    banner:SetPoint("CENTER", model, "CENTER", 0, 0)
    local text = T("preview.active")
    if YUI.F and YUI.F.GetGradientText then text = YUI.F:GetGradientText(text, GOLD_START, GOLD_END) end
    banner.label:SetText(text)
    banner:Show()
    self:Refresh(db)
end

-- IsShown on PaperDollFrame remains true under a closed CharacterFrame.
-- Its OnShow hook refreshes the slots when the parent becomes visible again.
local function Visible(frame)
    if not Accessible(frame) then return false end
    local read = frame.IsVisible or frame.IsShown
    if type(read) ~= "function" then return false end
    local visible = read(frame)
    return (not Forever or not IsSecret(visible)) and visible
end

local function VisibleSlots(prefix)
    if prefix == "Character" then
        if (not Forever or Visible(_G.CharacterFrame)) and Visible(_G.PaperDollFrame) then
            return "player", _G.PaperDollFrame
        end
        return
    end
    local host = _G.InspectFrame
    if not Visible(host) then return end
    local doll = _G.InspectPaperDollFrame or (not Forever and host)
    if not doll or not Visible(doll) then return end
    local unit = host.unit
    if not Forever then return unit, doll end
    if IsSecret(unit) or type(unit) ~= "string" or unit == "" then return end
    local getGUID = YUI.API.Unit and YUI.API.Unit.UnitGUID
    if not getGUID then return end
    local ok, guid = pcall(getGUID, unit)
    if ok and not IsSecret(guid) and type(guid) == "string" and guid ~= "" then return unit, doll, guid end
end

function Overlays:Refresh(db, suppressInspect)
    flyoutComparisonActive = false
    local combat = InCombat()
    UpdateSettingsButton(combat)
    local suppressed = self:IsSuppressed()
    if suppressed then
        self:StopPreview()
        RestoreWeaponLayouts()
    end
    if preview and (db ~= previewDB or not Shown(_G.PaperDollFrame)) then self:StopPreview() end
    for key, target in pairs(styles) do ReadStyle(db, key, target) end
    local slotsEnabled = SlotsEnabled(db)
    if not slotsEnabled and db.slotFlyout == false then
        self:StopPreview()
        RestoreWeaponLayouts()
        for _, record in pairs(records) do HideRecord(record, combat) end
        return
    end
    for _, record in pairs(records) do record.active = false end
    for _, prefix in ipairs(prefixes) do
        local unit, paperDoll, guid
        if not suppressed and (not Forever or (slotsEnabled and not (suppressInspect and prefix == "Inspect"))) then
            unit, paperDoll, guid = VisibleSlots(prefix)
        end
        local container = Forever and unit and SlotContainer(prefix)
        if unit and (not Forever or container) then
            local centerX
            if db.slotEnchant ~= false then
                local model = _G.InspectModelFrame
                if prefix == "Character" then model = _G.CharacterModelScene or _G.CharacterModelFrame end
                centerX = GetCenterX(model) or GetCenterX(paperDoll)
            end
            for _, slot in ipairs(slots) do
                local button = _G[prefix .. slot[1] .. "Slot"]
                if Shown(button) and (not Forever or NativeChild(button, container)) then
                    local record = AcquireSlot(button, slot, combat)
                    if record and Accessible(record.frame, true, combat) then
                        if record.weapon and (not Forever or (preview and not combat and prefix == "Character")) then
                            HookWeaponPreview(button, record)
                        end
                        record.active = true
                        record.inspectGUID = guid
                        if preview and unit == "player" and (not Forever or prefix == "Character") then
                            record.data = previewItems[slot[2]]
                        else
                            if record.data.link == "preview" then record.data = record.liveData or {} end
                            API.ReadSlotDisplay(unit, slot[2], nil, record.data)
                        end
                        Render(record, db, false, centerX, combat)
                    end
                end
            end
            if not Forever or not combat then LayoutWeapons(prefix, db, container) end
        end
    end
    local flyout = _G.EquipmentFlyoutFrame
    if db.slotFlyout ~= false and Visible(flyout) then
        for _, slot in ipairs(slots) do
            if flyout.button and flyout.button == _G["Character" .. slot[1] .. "Slot"] then
                API.ReadSlotDisplay("player", slot[2], nil, flyoutEquipped)
                flyoutComparisonActive = true
                break
            end
        end
        for _, button in ipairs(flyout.buttons or {}) do
            if Shown(button) then
                local record = Acquire(button, false, true, nil, combat)
                if record and Accessible(record.frame, true, combat) then
                    record.active = true
                    API.ReadFlyoutDisplay(button.location, record.data)
                    Render(record, db, true, nil, combat)
                end
            end
        end
    end
    for _, record in pairs(records) do if not record.active then HideRecord(record, combat) end end
end

function Overlays:HasPending(itemID)
    if flyoutComparisonActive and flyoutEquipped.pending and flyoutEquipped.itemID == itemID then return true end
    for button, record in pairs(records) do
        if record.active and record.data.pending and (record.data.itemID == itemID
            or (record.data.pendingItems and record.data.pendingItems[itemID])) then
            local guid
            if record.inspectGUID then
                local _, _, current = VisibleSlots("Inspect")
                guid = current
            end
            if guid == record.inspectGUID and Shown(button) then return true end
        end
    end
    return false
end

function Overlays:Hook(refresh)
    if Forever and InCombat() then return end
    local host = _G.PaperDollFrame
    if host and not hooks[host] and CanHook(host) then
        hooks[host] = true
        host:HookScript("OnHide", function() self:StopPreview(); refresh() end)
    end
    local inspect = _G.InspectFrame
    if Forever and inspect and not hooks[inspect] and CanHook(inspect) then
        hooks[inspect] = true
        -- 同一帧关窗再观察时，合并刷新之前不能让上一人的子层随父窗口重新出现。
        inspect:HookScript("OnHide", function()
            local combat = InCombat()
            for _, record in pairs(records) do
                if record.inspectGUID then HideRecord(record, combat) end
            end
        end)
    end
    if not flyoutHooked and type(EquipmentFlyout_UpdateItems) == "function" and hooksecurefunc then
        hooksecurefunc("EquipmentFlyout_UpdateItems", refresh)
        flyoutHooked = true
    end
    local flyout = _G.EquipmentFlyoutFrame
    if flyout and not hooks[flyout] and CanHook(flyout) then
        hooks[flyout] = true
        flyout:HookScript("OnShow", refresh)
        flyout:HookScript("OnHide", refresh)
    end
end

function Overlays:Hide(keepSettingsButton)
    flyoutComparisonActive = false
    self:StopPreview()
    local combat = Forever and InCombat()
    if not keepSettingsButton and Accessible(settingsButton, true, combat) then settingsButton:Hide() end
    RestoreWeaponLayouts()
    for _, record in pairs(records) do HideRecord(record, combat) end
end

-- Settings are cold-built. Each field applies only the visible overlay state.
function Overlays:BuildOptions(db, fonts, refresh)
    local options = {}
    local function Section(key, fields, expanded)
        options[#options + 1] = { type = "divider", label = T("section." .. key), width = 560,
            alignLeft = true, collapsible = true, collapseKey = "equipment." .. key, collapsed = not expanded }
        options[#options + 1] = { type = "custom", width = 560, fields = fields,
            render = function(parent, x, y, width)
                local settings = YUI.Settings
                if not settings or not settings.RenderAlignedFields then return 560, 1 end
                local _, w, h = settings:RenderAlignedFields(parent, {
                    x = x, y = y, width = math.min(width or 560, 560), columns = 2, columnGap = 24,
                    labelWidth = 88, labelGap = 8, bodyWidth = 160, valueWidth = 44, valueGap = 8,
                    rowHeight = 30, rowGap = 8, fields = fields,
                })
                for _, field in ipairs(fields) do
                    if field.updateVisibility then field.updateVisibility() end
                end
                return w, h
            end }
    end
    local function Toggle(key, label)
        return { type = "checkbox", label = T(label or "settings.enabled"), labelPosition = "left",
            get = function() return db[key] ~= false end,
            set = function(value) db[key] = value == true; refresh() end }
    end
    local function Slider(key, label, default, minimum, maximum)
        return { type = "slider", fontStyleSource=key, label = T("settings." .. label), min = minimum, max = maximum, step = 1,
            get = function() return Number(db[key], default, minimum, maximum) end,
            set = function(value) db[key] = Number(value, default, minimum, maximum); refresh() end }
    end
    local function TextFields(key, enabled)
        local default = STYLE_DEFAULTS[key]
        local prefix = default.prefix
        local colorField
        local function UpdateColorVisibility()
            local shown = ReadStyle(db, key).mode == "fixed"
            if colorField.widget then colorField.widget:SetShown(shown) end
            if colorField.labelRegion then colorField.labelRegion:SetShown(shown) end
        end
        local modes = { { text = T("settings.color_quality"), value = "quality" }, { text = T("settings.color_fixed"), value = "fixed" } }
        if key == "durability" then table.insert(modes, 1, { text = T("settings.color_gradient"), value = "gradient" }) end
        local fields = { Toggle(enabled),
            { type = "dropdown", fontStyleSource=prefix.."Font", label = T("settings.font"), options = fonts,
                get = function() return ReadStyle(db, key).font end,
                set = function(value) db[prefix .. "Font"] = value; refresh() end },
            Slider(prefix .. "Size", "size", default.size, 8, 24),
            { type = "dropdown", fontStyleSource=prefix.."Outline", label = T("settings.outline"), options = GUI.Form:BuildFontOutlineOptions({
                values = { none = "", outline = "OUTLINE", thick = "THICKOUTLINE" },
            }),
                get = function()
                    local style = ReadStyle(db, key)
                    return style.shadow and (style.outline == "" and "shadow" or "outlineShadow") or style.outline
                end,
                set = function(value) db[prefix .. "Outline"] = value; refresh() end },
            { type = "dropdown", label = T("settings.color_mode"), options = modes,
                get = function() return ReadStyle(db, key).mode end,
                set = function(value) db[prefix .. "ColorMode"] = value; refresh(); UpdateColorVisibility() end },
            { type = "color", label = T("settings.slotColor"), hasAlpha = false,
                default = key == "enchant" and ENCHANT_COLOR or WHITE,
                get = function() return ReadStyle(db, key).color end,
                set = function(value) db[prefix .. "Color"] = value; refresh() end },
            Slider(prefix .. "OffsetX", key == "durability" and "offset_x" or "distance", default.x, -40, 60),
            Slider(prefix .. "OffsetY", "offset_y", default.y, -60, 40),
        }
        colorField = fields[6]
        colorField.updateVisibility = UpdateColorVisibility
        if GUI.FontStyle and GUI.FontStyle.MergeOptions then
            GUI.FontStyle:MergeOptions(fields, {{key="equipment_slots:"..key,sources={prefix.."Font",prefix.."Size",prefix.."Outline"}}})
        end
        return fields
    end
    local fields = TextFields("level", "slotItemLevel")
    fields[#fields + 1] = Toggle("slotFlyout", "settings.flyout")
    fields[#fields + 1] = { type = "custom", render = function() return nil end }
    fields[#fields + 1] = Slider("slotFlyoutOffsetX", "flyout_x", 0, -40, 60)
    fields[#fields + 1] = Slider("slotFlyoutOffsetY", "flyout_y", -3, -60, 40)
    Section("level", fields, true)
    if self:IsSuppressed() then
        table.insert(options, 2, { type = "text", label = T("settings.compatibility_active") })
    end
    Section("enchant", TextFields("enchant", "slotEnchant"))
    Section("gems", { Toggle("slotGems"), Slider("slotGemSize", "icon_size", 16, 8, 24),
        Slider("slotGemOffsetX", "gem_distance", 4, -40, 60), Slider("slotGemOffsetY", "offset_y", 0, -40, 40) })
    Section("durability", TextFields("durability", "slotDurability"))
    return options
end
