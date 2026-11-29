local YUI = _G.YUI
local B = YUI and YUI.YBags
if not B then return end

local Badges = {
    IDs = { "level", "upgrade", "bind", "charges", "count", "quest", "experienceFood", "slotLock" },
    Points = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" },
    MaxOffset = 24,
    CellArt = {
        experienceFood = { atlas = "bonus-objective-star", layer = "OVERLAY", subLevel = 2,
            size = 14, anchor = { "TOPLEFT", 1, -1 } },
        slotLock = { texture = 134237, layer = "OVERLAY", subLevel = 2,
            size = 10, anchor = { "BOTTOMLEFT", 1, 1 } },
    },
}
B.Badges = Badges

local defaults = { level = 13, upgrade = 12, bind = 11, charges = 11, count = 13, quest = 24 }
for id, art in pairs(Badges.CellArt) do defaults[id] = art.size end
local fonts = { level = true, bind = true, charges = true, count = true }
local points = {
    TOPLEFT = { 1, -1 }, TOP = { 0, -1 }, TOPRIGHT = { -1, -1 },
    LEFT = { 1, 0 }, CENTER = { 0, 0 }, RIGHT = { -1, 0 },
    BOTTOMLEFT = { 1, 1 }, BOTTOM = { 0, 1 }, BOTTOMRIGHT = { -1, 1 },
}
local outlines = { none = true, shadow = true, outline = true, outlineShadow = true, thick = true, thickShadow = true }
local fields = { enabled = true, point = true, offsetX = true, offsetY = true, font = true, size = true,
    outlineMode = true, monochrome = true, color = true }

local function Number(value, low, high)
    return type(value) == "number" and value >= low and value <= high and value or nil
end

local function Color(value)
    if type(value) ~= "table" or (value.mode ~= nil and value.mode ~= "custom") then return end
    local r, g, b, a = value.r or value[1], value.g or value[2], value.b or value[3], value.a or value[4]
    if Number(r, 0, 1) and Number(g, 0, 1) and Number(b, 0, 1) and (a == nil or Number(a, 0, 1)) then
        return { r = r, g = g, b = b, a = a or 1 }
    end
end

local function Normalize(id, value)
    if not defaults[id] or type(value) ~= "table" then return end
    local result = {}
    if value.enabled == false then result.enabled = false end
    if points[value.point] then result.point = value.point end
    if value.offsetX ~= 0 then result.offsetX = Number(value.offsetX, -Badges.MaxOffset, Badges.MaxOffset) end
    if value.offsetY ~= 0 then result.offsetY = Number(value.offsetY, -Badges.MaxOffset, Badges.MaxOffset) end
    result.size = Number(value.size, id == "upgrade" and 6 or 8, 32)
    if fonts[id] then
        local font = value.font
        if type(font) == "string" and font ~= "" and #font <= 256 then result.font = font end
        if outlines[value.outlineMode] then result.outlineMode = value.outlineMode end
        if value.monochrome == true then result.monochrome = true end
    end
    result.color = Color(value.color)
    if next(result) then return result end
end

function Badges:ValidateSettings(value)
    if type(value) ~= "table" then return false end
    for id, entry in pairs(value) do
        if not defaults[id] or type(entry) ~= "table" then return false end
        local normalized = Normalize(id, entry) or {}
        for field, fieldValue in pairs(entry) do
            if not fields[field] then return false end
            if field == "enabled" or field == "monochrome" then
                if type(fieldValue) ~= "boolean" or field == "monochrome" and not fonts[id] then return false end
            elseif fieldValue ~= normalized[field] and not (field == "color" and normalized.color)
                and not ((field == "offsetX" or field == "offsetY") and fieldValue == 0) then return false end
        end
    end
    return true
end

function Badges:NormalizeSettings(value)
    local result = {}
    if type(value) ~= "table" then return result end
    for _, id in ipairs(self.IDs) do result[id] = Normalize(id, value[id]) end
    return result
end

function Badges:GetOverride(config, id)
    return config.badges and config.badges[id]
end

function Badges:GetStyle(config, id)
    if not defaults[id] then return end
    local result = B:Copy(self:GetOverride(config, id) or {})
    local appearance = B.Appearance
    local sizes = appearance and appearance:ItemTextStyle(tonumber(config.slotSize) or 36)
    local style = sizes and sizes.base[id]
    result.enabled = result.enabled ~= false
    result.offsetX, result.offsetY = result.offsetX or 0, result.offsetY or 0
    result.size = result.size or (type(style) == "table" and style.size) or id == "upgrade" and sizes and sizes.arrow
        or id == "quest" and math.max(14, math.floor((tonumber(config.slotSize) or 36) * .68 + .5)) or defaults[id]
    if fonts[id] then
        result.font = result.font or style and style.font or "default"
        result.outlineMode = result.outlineMode or style and style.outline or "outlineShadow"
    end
    return result
end

function Badges:SetStyle(config, id, style)
    if not defaults[id] then return false end
    local value = Normalize(id, style)
    local current = self:GetOverride(config, id)
    if not current and not value then return false end
    local a, b = current or {}, value or {}
    local ac, bc = a.color, b.color
    local sameColor = ac == bc or ac and bc and ac.r == bc.r and ac.g == bc.g and ac.b == bc.b and ac.a == bc.a
    local changed = not sameColor
    for key in pairs(fields) do if key ~= "color" and a[key] ~= b[key] then changed = true; break end end
    if not changed then return false end
    local styles = {}
    for key, entry in pairs(config.badges or {}) do styles[key] = entry end
    styles[id] = value
    config.badges = styles
    return true
end

function Badges:FontStyle(base, override)
    if not override or not (override.font or override.size or override.outlineMode or override.monochrome) then return base end
    return { font = override.font or base.font, size = override.size or base.size,
        outline = override.outlineMode or base.outline, monochrome = override.monochrome or base.monochrome }
end

function Badges:ChargeText(charges, compact)
    if compact then return tostring(charges) end
    return B:T("item.charge_count"):format(charges)
end

function Badges:Place(region, anchor, style, point, x, y, scale)
    local customPoint = style and style.point
    if customPoint and customPoint ~= point then
        local inset = points[customPoint]
        point, x, y = customPoint, inset[1], inset[2]
    end
    scale = scale or 1
    x = (x + (style and style.offsetX or 0)) * scale
    y = (y + (style and style.offsetY or 0)) * scale
    region:ClearAllPoints()
    region:SetPoint(point, anchor, point, x, y)
end
