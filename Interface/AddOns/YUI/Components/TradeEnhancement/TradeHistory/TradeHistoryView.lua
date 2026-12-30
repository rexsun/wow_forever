local YUI = _G.YUI
local History = YUI and YUI.TradeHistory
if not (History and YUI.IsForever) then return end

local GUI, API = YUI.GUI2, YUI.API
local Appearance = GUI.WindowAppearance
local unpack = unpack or table.unpack
local L, CoreL = YUI.Locale:Get("TradeHistory"), YUI.Locale:Get("Core")
local CURRENT, ALL = 0, 1
local DEFAULT_DAYS, PAGE_SIZE, TRADE_SLOTS = 7, 8, 6
local ROW_HEIGHT, LIST_HEADER, LIST_ICON_SIZE = 55, 30, 27
local BODY_HEIGHT = LIST_HEADER + PAGE_SIZE * ROW_HEIGHT + 2
local LIST_WIDTH, DETAIL_WIDTH = 668, 310
local TOOLBAR_TOP, BODY_TOP = 44, 86
local DETAIL_TOP, DETAIL_SIDE_HEADER = 48, 24
local DETAIL_NAME_GAP, DETAIL_COUNT_WIDTH = 8, 48
local DETAIL_ROOMY = { size = 32, rowHeight = 36, moneyHeight = 20 }
local DETAIL_COMPACT = { size = LIST_ICON_SIZE, rowHeight = 28, moneyHeight = 18 }
local WIDTH, HEIGHT = 16 + LIST_WIDTH + 12 + DETAIL_WIDTH + 16, BODY_TOP + BODY_HEIGHT + 46
local TIME_X, PARTY_X, SENT_X, RECEIVED_X = 10, 70, 278, 474
local PARTY_WIDTH = 198 -- 12 Han characters, a space inside the name, and the level prefix.
local SEARCH_WIDTH, FILTER_WIDTH, FILTER_GAP = 220, 83, 8
local WEAPON_CLASS, ARMOR_CLASS = 2, 4
local View = {
    character = CURRENT, party = "", days = DEFAULT_DAYS, query = "", page = 1, filtered = {},
    gearOnly = false, hasOutgoing = false, labels = {}, paints = {}, legacyQuality = {}, equipment = {},
}
History.View = View

local NATIVE_PAINT = {
    ["color.surface.header"] = { 0.18, 0.145, 0.11, 0.7 },
    ["color.control.active"] = { 0.75, 0.61, 0.35, 0.12 },
    ["color.border.subtle"] = { 0.53, 0.39, 0.23, 0.32 },
    ["color.accent.primary"] = { 0.80, 0.70, 0.30, 1 },
}
local NATIVE_TEXT = {
    ["color.text.primary"] = { 0.90, 0.87, 0.81, 1 },
    ["color.text.secondary"] = { 0.73, 0.66, 0.55, 1 },
    ["color.text.heading"] = NATIVE_PAINT["color.accent.primary"],
    ["color.state.warning"] = { 0.94, 0.74, 0.30, 1 },
    ["color.state.success"] = { 0.34, 0.72, 0.40, 1 },
}
local NATIVE_FILTER_HOVER = { 0.24, 0.176, 0.096, 0.97 }
local NATIVE_FILTER_ACTIVE = { 0.32, 0.232, 0.113, 0.97 }
local NATIVE_FILTER_STYLE = {
    gui2SurfaceToken = { 0.126, 0.099, 0.067, 0.97 },
    gui2BorderToken = { 0.51, 0.39, 0.22, 0.80 },
    gui2TextColorKey = NATIVE_TEXT["color.text.primary"],
    gui2HoverSurfaceToken = NATIVE_FILTER_HOVER,
    gui2HoverBorderToken = NATIVE_PAINT["color.accent.primary"],
    gui2HoverTextColorKey = NATIVE_TEXT["color.text.primary"],
    gui2PressedSurfaceToken = NATIVE_FILTER_HOVER,
    gui2PressedBorderToken = NATIVE_PAINT["color.accent.primary"],
    gui2PressedTextColorKey = NATIVE_TEXT["color.text.primary"],
    gui2SelectedSurfaceToken = NATIVE_FILTER_ACTIVE,
    gui2SelectedBorderToken = NATIVE_PAINT["color.accent.primary"],
    gui2SelectedTextColorKey = NATIVE_TEXT["color.state.warning"],
}
local DATE_OPTIONS = {
    { value = 1, text = L["filter.today"] },
    { value = 7, text = L["filter.days"]:format(7) },
    { value = 30, text = L["filter.days"]:format(30) },
    { value = 90, text = L["filter.days"]:format(90) },
}

-- 两个记录窗口都挂在 UIParent 下。只在主动联查时排一次，之后允许各自拖动。
function History:CanLink()
    local assistant = YUI.MailAssistant
    return assistant and assistant.MailLogView and assistant.runtime.enabled and self:IsAvailable()
end

local function FitTitleDrag(button)
    button.drag:SetWidth(button.dragWidth - (button:IsShown() and button:GetWidth() + 6 or 0))
end

function History:RefreshLinks()
    local mail = YUI.MailAssistant and YUI.MailAssistant.MailLogView
    if not mail then return end
    local visible = self:CanLink() == true
    if not visible then
        mail.linked = nil
        if View.menuAnchor then View:CloseMenu() end
        if mail.partyMenuAnchor then mail:ClosePartyMenu() end
    end
    for _, view in ipairs({ View, mail }) do
        local button = view.historyLink
        if button then
            button:SetShown(visible)
            FitTitleDrag(button)
        end
    end
end

-- 原生标题栏上下都有金边，两个窗口的关闭和跳转按钮共用同一条中线。
local NATIVE_TITLE_Y, NATIVE_CLOSE_SIZE, NATIVE_CLOSE_INSET = -12, 22, 9
function History:CreateNativeClose(view, parent)
    local close = GUI:CreateButtonFrame(parent, {
        template = "UIPanelCloseButton", width = NATIVE_CLOSE_SIZE, height = NATIVE_CLOSE_SIZE, clicks = "LeftButtonUp",
    })
    close:SetPoint("RIGHT", parent, "TOPRIGHT", -NATIVE_CLOSE_INSET, NATIVE_TITLE_Y)
    close:SetScript("OnClick", function() view:Hide() end)
    return close
end

local LINK_GOLD, LINK_HIGHLIGHT = { 0.94, 0.83, 0.61, 1 }, { 1, 0.91, 0.60, 1 }
local LINK_GAP, LINK_PADDING = 4, 7

local function PaintLink(button, hovered)
    local color = hovered and LINK_HIGHLIGHT or LINK_GOLD
    button.text:SetTextColor(unpack(color))
    button.icon:SetVertexColor(unpack(color))
    button.underline:SetShown(hovered)
end

function History:CreateHistoryLink(view, drag)
    local toMail = view == View
    local button = GUI:CreateButtonFrame(view.window, {
        width = 80, height = 16, clicks = "LeftButtonUp",
        onClick = function() History:OpenLinked(view) end,
    })
    local caption = toMail and YUI.MailAssistant:Translate("log.title", "Mail History") or L["title"]
    button.text = GUI:CreateText(button, caption, 12, "color.text.heading")
    button.text.gui2ColorKey = nil
    button.text:SetWordWrap(false)
    button.text:SetPoint("RIGHT", button, "RIGHT", -LINK_PADDING, 0)
    -- 旧版共享 Core 先加载时仍可使用通用记录图标。
    local icon = GUI:GetUIIcon(toMail and "mail" or "arrow-left-right") or GUI:GetUIIcon("file-text")
    button.icon = GUI:CreateIcon(button, { icon = icon, size = 16, crop = false })
    button.icon:SetPoint("RIGHT", button.text, "LEFT", -LINK_GAP, 0)
    button.underline = GUI:CreateTexture(button, { layer = "ARTWORK", height = GUI.mult or 1 })
    button.underline:SetColorTexture(unpack(LINK_HIGHLIGHT))
    button.underline:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -LINK_PADDING, 0)
    local divider = GUI:CreateTexture(button, { layer = "ARTWORK", width = GUI.mult or 1, height = 11 })
    divider:SetColorTexture(0.80, 0.70, 0.30, 0.55)
    divider:SetPoint("CENTER", button, "RIGHT", 4, 0)
    button:SetScript("OnEnter", function() PaintLink(button, true) end)
    button:SetScript("OnLeave", function() PaintLink(button, false) end)
    button:SetScript("OnHide", function() PaintLink(button, false) end)
    PaintLink(button, false)
    button.drag, button.dragWidth = drag, drag:GetWidth()
    view.historyLink = button
    view.window:HookScript("OnHide", function() History.linkedWidth = nil end)
    self:RefreshLinks()
end

local function StyleButton(button, native, context)
    for key, value in pairs(NATIVE_FILTER_STYLE) do button[key] = native and value or nil end
    Appearance:ApplyFont(button.text, context)
    button:RefreshTheme()
end

function History:StyleHistoryLink(view, context)
    local native = context and context.source == "native"
    local button = view.historyLink
    local text = button.text
    Appearance:ApplyFont(text, context)
    local measure = text.GetUnboundedStringWidth or text.GetStringWidth
    local textWidth = math.ceil(measure(text))
    button.underline:SetWidth(textWidth)
    local width = math.max(80, textWidth + button.icon:GetWidth() + LINK_GAP + LINK_PADDING * 2)
    button:SetSize(width, native and 16 or 22)
    button:ClearAllPoints()
    if native then
        button:SetPoint("RIGHT", view.window, "TOPRIGHT", -NATIVE_CLOSE_INSET - NATIVE_CLOSE_SIZE - 9, NATIVE_TITLE_Y)
    elseif view == View then
        button:SetPoint("RIGHT", view.window, "TOPRIGHT", -42, -21)
    else
        button:SetPoint("RIGHT", view.window, "TOPRIGHT", -36, -13)
    end
    FitTitleDrag(button)
end

local function CenterAt(window, x, y)
    local scale = window:GetScale()
    window:ClearAllPoints()
    window:SetPoint("CENTER", _G.UIParent, "CENTER", x / scale, y / scale)
end

function History:OpenLinked(source, partyKey, name)
    if not self:CanLink() or not source.window:IsShown() then return false end
    local mail = YUI.MailAssistant.MailLogView
    local target = source == View and mail or View
    if not target:Open(partyKey, name) then return false end
    if source == View then
        source:CloseMenu()
        source:ActiveSearch():ClearFocus()
    else
        mail:ReleaseInput()
    end
    mail.linked = true
    local tradeWidth = View.window:GetWidth() * View.window:GetScale()
    local mailWidth = mail.window:GetWidth() * mail.window:GetScale()
    local gap = 16
    local width = tradeWidth + mailWidth + gap
    if width + 32 > _G.UIParent:GetWidth() then
        source:Hide()
        CenterAt(target.window, 0, 0)
    elseif self.linkedWidth ~= width then
        -- 按较高窗口居中，较矮的一侧上移半个高度差。两个窗口仍可独立拖动。
        local tradeHeight = View.window:GetHeight() * View.window:GetScale()
        local mailHeight = mail.window:GetHeight() * mail.window:GetScale()
        local height = math.max(tradeHeight, mailHeight)
        CenterAt(View.window, -(mailWidth + gap) / 2, (height - tradeHeight) / 2)
        CenterAt(mail.window, (tradeWidth + gap) / 2, (height - mailHeight) / 2)
        self.linkedWidth = width
    end
    return true
end

local function Label(parent, text, size, color, x, y, width, justify)
    local label = GUI:CreateText(parent, text, size, color, justify or "LEFT")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    label:SetWidth(width)
    label:SetWordWrap(false)
    return label
end

local function ListLabel(parent, text, size, color, x, y, width, justify)
    local label = Label(parent, text, size, color, x, y, width, justify)
    View.labels[label] = color or "color.text.primary"
    return label
end

local function Fill(parent, color, width, height, x, y, subLevel)
    local texture = GUI:CreateTexture(parent, { paint = color, layer = "BACKGROUND", subLevel = subLevel })
    texture:SetSize(width, height)
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    return texture
end

local function Rule(parent, width, y)
    local rule = Fill(parent, "color.border.subtle", width, GUI.mult or 1, 1, y, 2)
    View.paints[rule] = "color.border.subtle"
    return rule
end

local function Plain(value)
    return (value:gsub("|", "||"))
end

local function Tint(text, color)
    local security = API.Security
    if type(color) ~= "table" or security.CanAccessTable(color) == false then return text end
    local r, g, b = color.r, color.g, color.b
    if security.IsSecretValue(r) or security.IsSecretValue(g) or security.IsSecretValue(b)
        or type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return text end
    return ("|cff%02x%02x%02x%s|r"):format(
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), text)
end

local function ClassNameText(name, class)
    local text = Plain(name)
    if class and API.Unit and API.Unit.GetClassColor then
        return Tint(text, API.Unit.GetClassColor(class))
    end
    return text
end

local function NameWithLevel(text, level)
    if not level or level <= 0 then return text end
    local levelText = tostring(level)
    local getColor = YUI.WOW_API and YUI.WOW_API.GetQuestDifficultyColor
    if getColor then
        local ok, color = pcall(getColor, level)
        if ok then levelText = Tint(levelText, color) end
    end
    return levelText .. " " .. text
end

local function ItemName(item)
    if item.name and item.name ~= "" then return item.name end
    return item.link and item.link:match("%[(.-)%]")
end

local function IsEquipment(item)
    local link = item.link
    local key = item.id or (link and (tonumber(link:match("|Hitem:(%d+)")) or link))
    if key == nil then return false end
    local cached = View.equipment[key]
    if cached ~= nil then return cached end
    local equipment = false
    if API.Item and API.Item.GetInfoInstant then
        local ok, _, _, _, location, _, classID = pcall(API.Item.GetInfoInstant, key)
        local isSecret = API.Security.IsSecretValue
        if ok and not (isSecret(location) or isSecret(classID)) then
            equipment = (classID == WEAPON_CLASS or classID == ARMOR_CLASS) and type(location) == "string"
                and location ~= "" and location ~= "INVTYPE_NON_EQUIP" and location ~= "INVTYPE_NON_EQUIP_IGNORE"
        end
    end
    View.equipment[key] = equipment
    return equipment
end

local COIN_ICON = "|TInterface\\MoneyFrame\\UI-%sIcon:12:12:1:0|t"
local GOLD, SILVER, COPPER = COIN_ICON:format("Gold"), COIN_ICON:format("Silver"), COIN_ICON:format("Copper")
local function MoneyText(amount)
    if not amount or amount <= 0 then return "" end
    local gold = math.floor(amount / 10000)
    local silver = math.floor(amount / 100) % 100
    local copper = amount % 100
    return (gold > 0 and gold .. GOLD or "")
        .. (silver > 0 and (gold > 0 and "  " or "") .. silver .. SILVER or "")
        .. (copper > 0 and ((gold > 0 or silver > 0) and "  " or "") .. copper .. COPPER or "")
end

-- Match the bag's neutral quality borders while keeping the standard item text colors.
local QUALITY_BORDER = {
    [0] = { 0x62/255, 0x6A/255, 0x74/255, 1 },
    [1] = { 0xB4/255, 0xBC/255, 0xC6/255, 1 },
}
local QUALITY_COLOR = {}
local function PublicQuality(value)
    if not API.Security.IsSecretValue(value) and type(value) == "number"
        and value >= 0 and value <= 8 and value == math.floor(value) then return value end
end

local function QualityColor(quality)
    if not quality then return end
    if QUALITY_COLOR[quality] == nil then
        local r, g, b
        if API.Item and API.Item.GetQualityColor then r, g, b = API.Item.GetQualityColor(quality) end
        local isSecret = API.Security.IsSecretValue
        if not (isSecret(r) or isSecret(g) or isSecret(b))
            and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            local prefix = ("|cff%02x%02x%02x"):format(
                math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
            QUALITY_COLOR[quality] = { r, g, b, 1, prefix = prefix }
        else
            QUALITY_COLOR[quality] = false
        end
    end
    return QUALITY_COLOR[quality] or nil
end

local function ColoredItemName(item, quality)
    local name = Plain(ItemName(item) or L["item.unknown"])
    local color = quality ~= 1 and QualityColor(quality)
    return color and (color.prefix .. name .. "|r") or name
end

-- Old records are resolved once per distinct visible item per open window. A cache miss
-- keeps a neutral border until a later open can read the item cache. Never edit the record.
local function PrepareQuality(item)
    local key = item.link or item.id
    if PublicQuality(item.quality) ~= nil or key == nil or View.legacyQuality[key] ~= nil then return end
    local quality
    if API.Item and API.Item.GetInfo then
        local ok, info = pcall(API.Item.GetInfo, key)
        if ok and not API.Security.IsSecretValue(info) and type(info) == "table" and API.Security.CanAccessTable(info) ~= false then
            quality = PublicQuality(info.quality)
        end
    end
    View.legacyQuality[key] = quality or false
end

local function CreateItemSlot(parent, size, hasCount)
    local slot = GUI:CreateIconSlot(parent, { size = size, variant = "bare", shape = "roundedSquare",
        border = "contour", materialTint = true, zoom = 0.03, animate = false, countSink = hasCount })
    slot:EnableMouse(false)
    if hasCount then
        local font, fontSize = slot.count:GetFont()
        slot.count:SetFont(font, fontSize, "OUTLINE")
    end
    slot:Hide()
    return slot
end

local function PaintItemSlot(slot, item)
    if not item then
        if slot.tradeItem then
            slot:Hide()
            slot.icon:SetTexture(nil)
            slot:SetIconBorderColor(nil)
            if slot.count then slot:SetCount(nil) end
            slot.tradeItem, slot.tradeQuality = nil, nil
        end
        return
    end
    local quality = PublicQuality(item.quality) or View.legacyQuality[item.link or item.id] or nil
    if slot.tradeQuality ~= quality then
        slot:SetIconBorderColor(QUALITY_BORDER[quality] or QualityColor(quality))
        slot.tradeQuality = quality
    end
    if slot.tradeItem ~= item then
        slot:SetIcon(item.texture)
        if slot.count then slot:SetCount(item.count or 1) end
        slot.tradeItem = item
        slot:Show()
    end
end

local function CreateSummary(row, x)
    local side = {
        x = x, slots = {}, money = ListLabel(row, "", 12, nil, x, 0, 184),
        name = ListLabel(row, "", 12, nil, x + 34, 12, 150),
    }
    for i = 1, TRADE_SLOTS do
        local slot = CreateItemSlot(row, LIST_ICON_SIZE, true)
        slot:SetPoint("TOPLEFT", row, "TOPLEFT", x + (i - 1) * 31, -6)
        side.slots[i] = slot
    end
    return side
end

local function RenderSummary(row, side, items, copper, separateMoney)
    for i, slot in ipairs(side.slots) do
        local item = items and items[i]
        if item then PrepareQuality(item) end
        PaintItemSlot(slot, item)
    end
    local single = items and #items == 1 and items[1]
    local name = single and (single.count or 1) == 1 and IsEquipment(single)
        and ColoredItemName(single, side.slots[1].tradeQuality) or ""
    side.name:SetText(name)
    side.money:ClearAllPoints()
    if copper and copper > 0 then
        side.money:SetPoint("TOPLEFT", row, "TOPLEFT", side.x, separateMoney and -36 or -13)
        side.money:SetText(MoneyText(copper))
    else
        side.money:SetPoint("TOPLEFT", row, "TOPLEFT", side.x, -13)
        side.money:SetText((not items or #items == 0) and "—" or "")
    end
end

function View:HideItemTooltip()
    local tip, owner = _G.GameTooltip, self.tooltipOwner
    if owner and tip and tip:IsOwned(owner) then YUI.HideGameTooltip() end
    self.tooltipOwner = nil
end

local function TrackTooltip(button)
    button:HookScript("OnEnter", function(owner)
        if _G.GameTooltip and _G.GameTooltip:IsOwned(owner) then View.tooltipOwner = owner end
    end)
    button:HookScript("OnLeave", function(owner)
        if View.tooltipOwner == owner then View.tooltipOwner = nil end
    end)
end

local function LayoutDetailRow(row, side, index, layout)
    if row.detailLayout == layout then return end
    row.detailLayout = layout
    row:SetHeight(layout.rowHeight)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", side, "TOPLEFT", 11, -DETAIL_SIDE_HEADER - (index - 1) * layout.rowHeight)
    if row.icon.gui2IconBaseSize ~= layout.size then row.icon:SetIconAppearance(layout) end
    row.name:SetWidth(row:GetWidth() - layout.size - 2 * DETAIL_NAME_GAP - DETAIL_COUNT_WIDTH)
end

local function CreateDetailSide(parent, caption, color)
    local side = GUI:CreateFrame(parent, { width = DETAIL_WIDTH - 2 })
    Rule(side, DETAIL_WIDTH - 4, 0)
    side.caption = ListLabel(side, caption .. " ·", 12, color, 11, 7, DETAIL_WIDTH - 24)
    side.name = ListLabel(side, "", 15, nil, 0, 0, DETAIL_WIDTH - 24)
    side.name:ClearAllPoints()
    side.name:SetPoint("LEFT", side.caption, "RIGHT", 6, 0)
    side.items = {}
    for i = 1, TRADE_SLOTS do
        local row = GUI:CreateFrame(side, { width = DETAIL_WIDTH - 24, mouse = true })
        row.icon = CreateItemSlot(row, DETAIL_ROOMY.size)
        row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.name = ListLabel(row, "", 13, nil, 0, 0, row:GetWidth())
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.icon, "RIGHT", DETAIL_NAME_GAP, 0)
        row.count = ListLabel(row, "", 12, "color.text.secondary", 0, 0, DETAIL_COUNT_WIDTH, "RIGHT")
        row.count:ClearAllPoints()
        row.count:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        LayoutDetailRow(row, side, i, DETAIL_ROOMY)
        row:SetScript("OnEnter", function(owner)
            local item, tip = owner.item, _G.GameTooltip
            if not (item and tip) then return end
            View:HideItemTooltip()
            View.tooltipOwner = owner
            tip:SetOwner(owner, "ANCHOR_RIGHT")
            if not item.link or not pcall(tip.SetHyperlink, tip, item.link) then
                tip:SetText(Plain(ItemName(item) or L["item.unknown"]))
            end
            tip:Show()
        end)
        row:SetScript("OnLeave", function(owner)
            if View.tooltipOwner == owner then View:HideItemTooltip() end
        end)
        side.items[i] = row
    end
    side.money = ListLabel(side, "", 13, nil, 11, 28, DETAIL_WIDTH - 24)
    return side
end

local function RenderDetailSide(side, parent, top, layout, items, copper)
    side:ClearAllPoints()
    side:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -top)
    local count = math.min(items and #items or 0, TRADE_SLOTS)
    for i, row in ipairs(side.items) do
        local item = i <= count and items[i] or nil
        row.item = item
        if item then LayoutDetailRow(row, side, i, layout) end
        row:SetShown(item ~= nil)
        PaintItemSlot(row.icon, item)
        if item then
            row.name:SetText(ColoredItemName(item, row.icon.tradeQuality))
            row.count:SetText("×" .. (item.count or 1))
        end
    end
    local hasMoney = copper and copper > 0
    local itemBottom = DETAIL_SIDE_HEADER + count * layout.rowHeight
    local moneyX = count > 0 and 11 + layout.size + DETAIL_NAME_GAP or 11
    side.money:ClearAllPoints()
    side.money:SetPoint("TOPLEFT", side, "TOPLEFT", moneyX, -itemBottom - 1)
    side.money:SetWidth(DETAIL_WIDTH - 13 - moneyX)
    side.money:SetText(hasMoney and MoneyText(copper) or (count == 0 and CoreL["common.none"] or ""))
    local height = itemBottom + ((hasMoney or count == 0) and layout.moneyHeight or 0)
    side:SetHeight(height)
    return top + height
end

local function GetDetailLayout(record)
    local sent, received = math.min(#record.sent, TRADE_SLOTS), math.min(#record.received, TRADE_SLOTS)
    local sentFooter = sent == 0 or (record.sentMoney or 0) > 0
    local receivedFooter = received == 0 or (record.receivedMoney or 0) > 0
    local footers = (sentFooter and 1 or 0) + (receivedFooter and 1 or 0)
    local roomyHeight = DETAIL_TOP + 2 * DETAIL_SIDE_HEADER
        + (sent + received) * DETAIL_ROOMY.rowHeight + footers * DETAIL_ROOMY.moneyHeight
    return roomyHeight <= BODY_HEIGHT and DETAIL_ROOMY or DETAIL_COMPACT
end

function View:SelectRow(row, force)
    local entry = row and row.record
    if not force and row == self.selected and entry == self.selectedRecord then return end
    self:HideItemTooltip()
    if self.selected then self.selected.highlight:Hide(); self.selected.marker:Hide() end
    self.selected, self.selectedRecord = row, entry
    self.detail:SetShown(entry ~= nil)
    if not entry then
        if self.detailSent then
            self.detailSent.name:SetText("")
            self.detailReceived.name:SetText("")
            RenderDetailSide(self.detailSent, self.detail, DETAIL_TOP, DETAIL_ROOMY)
            RenderDetailSide(self.detailReceived, self.detail, DETAIL_TOP, DETAIL_ROOMY)
        end
        return
    end
    row.highlight:Show()
    row.marker:Show()
    self.detailSent.name:SetText(row.characterText)
    self.detailReceived.name:SetText(row.partyText)
    local stamp = _G.date("%Y/%m/%d %H:%M", entry.at)
    self.detailStamp:SetText(entry.demo and (stamp .. " · " .. L["detail.demo"]) or stamp)
    local layout = GetDetailLayout(entry)
    local receivedTop = RenderDetailSide(self.detailSent, self.detail, DETAIL_TOP, layout, entry.sent, entry.sentMoney)
    RenderDetailSide(self.detailReceived, self.detail, receivedTop, layout, entry.received, entry.receivedMoney)
end

function View:CloseMenu()
    local dropdown = GUI.DropdownFrame
    local anchor = dropdown and dropdown.anchor
    if anchor and (anchor == self.menuAnchor or anchor == self.partyFilter
        or anchor == self.characterFilter or anchor == self.dateFilter) then
        GUI:CloseDropdown(false)
    end
    self.menuAnchor = nil
end

function View:ConfirmClearRecords()
    local settings = YUI.Settings
    if not (self.window and self.window:IsShown() and self.hasRecords and settings
        and type(settings.ShowConfirmPopup) == "function") then return end
    self:CloseMenu()
    self:HideItemTooltip()
    self:ActiveSearch():ClearFocus()
    settings:ShowConfirmPopup(L["clear.scope"], function()
        if self.window:IsShown() and self.hasRecords then History:ClearRecords(true) end
    end, {
        titleText = L["clear.title"], noteText = L["clear.warning"], acceptText = L["clear.action"], acceptTone = "danger",
        owner = self, ownerFrame = self.window, dismissWithOwner = true,
    })
end

function View:ActiveSearch()
    return self.skin == "native" and self.nativeSearch or self.search
end

function View:CloseCopy()
    if not self.copyOverlay then return end
    self.copyInput:ClearFocus()
    self.copyInput:SetValue("", true)
    self.copyOverlay:Hide()
end

function View:ShowCopy(name)
    if not self.copyOverlay then
        local overlay = GUI:CreateFrame(self.window, {
            allPoints = true, mouse = true, mouseWheel = true, frameLevel = self.window:GetFrameLevel() + 20,
        })
        local shade = GUI:CreateTexture(overlay, { paint = "color.surface.base", layer = "BACKGROUND" })
        shade:SetAllPoints(overlay)
        shade:SetAlpha(0.55)
        if GUI.InitTextureCorners then
            GUI:InitTextureCorners(overlay, shade, { border = false, radius = self.skin == "native" and 0 or nil }, "panel")
        end
        local dialog = GUI:CreatePanel(overlay, { width = 400, height = 112, surface = "color.surface.popup", shadow = true })
        dialog:SetPoint("CENTER", overlay)
        Label(dialog, L["party.copy"], 15, "color.text.heading", 14, 11, 372)
        local edit = GUI:CreateEditBox(dialog, { width = 372, height = 30 })
        edit:SetPoint("TOPLEFT", dialog, "TOPLEFT", 14, -37)
        edit:SetScript("OnEscapePressed", function() View:CloseCopy() end)
        edit:SetScript("OnEnterPressed", function() View:CloseCopy() end)
        Label(dialog, CoreL["settings.copy_hint"], 12, "color.text.secondary", 14, 81, 280)
        local close = GUI.Form:CreateButton(dialog, {
            text = CoreL["layout.action.close"], width = 84, height = 26,
            onClick = function() View:CloseCopy() end,
        })
        close:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -14, 10)
        self.copyOverlay, self.copyInput = overlay, edit
    end
    self:ActiveSearch():ClearFocus()
    self:HideItemTooltip()
    self.copyInput:SetValue(name, true)
    self.copyOverlay:Show()
    self.copyInput:SetFocus()
    self.copyInput:HighlightText(0, -1)
end

function View:OpenPartyMenu(row)
    local record = row.record
    if not record or record.party == "" then return end
    local button, name = row.partyButton, record.party
    self:SelectRow(row)
    self:CloseMenu()
    self:ActiveSearch():ClearFocus()
    self.window:Raise()
    self.menuAnchor = button
    local actions = record.demo and self.demoPartyActions or self.partyActions
    local key, label
    if not record.demo and History:CanLink() then
        key, label = YUI.MailAssistant:GetHistoryPartyKey(name)
        if key then actions = self.linkedPartyActions end
    end
    GUI:OpenDropdown(button, actions, function(action)
        self.menuAnchor = nil
        if row.record ~= record or not self.window:IsShown() then return end
        if action == "whisper" and not record.demo then
            API.Social.SendTell(name)
        elseif action == "copy" then
            self:ShowCopy(name)
        elseif action == "filter" then
            self.partyFilter:SetValue(name, true)
            self:SetFilter("party", name)
        elseif action == "mail" and key then
            History:OpenLinked(self, key, label)
        end
    end, nil, 212, nil, self.skin == "native" and "native" or nil)
end

local function CreateTradeRow(parent, index)
    local row = GUI:CreateFrame(parent, { width = LIST_WIDTH - 2, height = ROW_HEIGHT, mouse = true })
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -LIST_HEADER - (index - 1) * ROW_HEIGHT)
    row.highlight = Fill(row, "color.control.active", LIST_WIDTH - 2, ROW_HEIGHT, 0, 0)
    row.marker = Fill(row, "color.accent.primary", 2, ROW_HEIGHT - 1, 0, 0, 1)
    View.paints[row.highlight], View.paints[row.marker] = "color.control.active", "color.accent.primary"
    row.highlight:Hide()
    row.marker:Hide()
    Rule(row, LIST_WIDTH - 4, ROW_HEIGHT - 1)
    row.day = ListLabel(row, "", 12, "color.text.secondary", TIME_X, 10, 50)
    row.clock = ListLabel(row, "", 12, "color.text.secondary", TIME_X, 28, 50)
    local button = GUI:CreateButtonFrame(row, { width = PARTY_WIDTH, height = ROW_HEIGHT, clicks = "RightButtonUp" })
    button:SetPoint("TOPLEFT", row, "TOPLEFT", PARTY_X, 0)
    row.partyButton = button
    row.party = ListLabel(button, "", 13, nil, 0, 18, PARTY_WIDTH)
    row.sent, row.received = CreateSummary(row, SENT_X), CreateSummary(row, RECEIVED_X)
    local function Preview()
        local dropdown = GUI.DropdownFrame
        if View.menuAnchor and dropdown and dropdown.anchor == View.menuAnchor and dropdown:IsShown() then return end
        View:SelectRow(row)
    end
    row:SetScript("OnEnter", Preview)
    button:SetScript("OnEnter", Preview)
    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then View:OpenPartyMenu(row) end
    end)
    return row
end

local function ClearRow(row)
    row.record, row.characterText, row.partyText = nil, nil, nil
    row:Hide()
    row.sent.name:SetText("")
    row.received.name:SetText("")
    for _, slot in ipairs(row.sent.slots) do PaintItemSlot(slot, nil) end
    for _, slot in ipairs(row.received.slots) do PaintItemSlot(slot, nil) end
end

function View:RenderPageControls()
    local hasPrevious, hasNext = self.page > 1, self.page < self.pages
    self.previous:SetEnabled(hasPrevious)
    self.previous:SetState(hasPrevious and "normal" or "disabled")
    self.next:SetEnabled(hasNext)
    self.next:SetState(hasNext and "normal" or "disabled")
    local canClear = self.hasRecords == true and YUI.Settings ~= nil and type(YUI.Settings.ShowConfirmPopup) == "function"
    if self.clearButton:IsEnabled() ~= canClear then
        self.clearButton:SetEnabled(canClear)
        self.clearButton:SetState(canClear and "normal" or "disabled")
    end
    if self.nativePrevious then
        self.nativePrevious:SetEnabled(hasPrevious)
        self.nativePrevious:SetAlpha(hasPrevious and 1 or 0.35)
        self.nativeNext:SetEnabled(hasNext)
        self.nativeNext:SetAlpha(hasNext and 1 or 0.35)
    end
end

function View:RenderPage()
    self:CloseMenu()
    self:HideItemTooltip()
    local selected, first
    for index, row in ipairs(self.rows) do
        local record = self.filtered[(self.page - 1) * PAGE_SIZE + index]
        if record then
            row.record = record
            row:Show()
            first = first or row
            if record == self.selectedRecord then selected = row end
            row.day:SetText(_G.date("%m/%d", record.at))
            row.clock:SetText(_G.date("%H:%M", record.at))
            row.characterText = ClassNameText(record.character, record.characterClass or self.characterClasses[record.characterKey])
            row.partyText = ClassNameText(record.party, record.partyClass)
            row.party:SetText(NameWithLevel(row.partyText, record.partyLevel))
            local separateMoney = ((record.sentMoney or 0) > 0 and #record.sent > 0)
                or ((record.receivedMoney or 0) > 0 and #record.received > 0)
            RenderSummary(row, row.sent, record.sent, record.sentMoney, separateMoney)
            RenderSummary(row, row.received, record.received, record.receivedMoney, separateMoney)
        else
            ClearRow(row)
        end
    end
    self:SelectRow(selected or first, true)
    self.empty:SetShown(first == nil)
    self.emptyTitle:SetText(self.hasRecords and L["empty.results"] or L["empty.history"])
    local filtered = self.query ~= "" or self.party ~= "" or self.character ~= CURRENT or self.days ~= DEFAULT_DAYS
        or self.gearOnly or self.hasOutgoing
    local canReset = filtered and (self.hasRecords or self.linkedParty ~= nil)
    self.reset:SetShown(canReset and self.skin ~= "native")
    if self.nativeReset then self.nativeReset:SetShown(canReset and self.skin == "native") end
    self.count:SetText(L["footer.count"]:format(#self.filtered))
    self.pageLabel:SetText(("%d / %d"):format(self.page, self.pages))
    self:RenderPageControls()
end

local function ContainsItem(items, query)
    for _, item in ipairs(items or {}) do
        local name = ItemName(item)
        if name and name:lower():find(query, 1, true) then return true end
    end
    return false
end

local function ContainsEquipment(items)
    for _, item in ipairs(items) do
        if IsEquipment(item) then return true end
    end
    return false
end

function View:ApplyFilters()
    local records = self.records
    local day = _G.date("*t")
    day.day, day.hour, day.min, day.sec, day.isdst = day.day - self.days + 1, 0, 0, 0, nil
    local cutoff = _G.time(day)
    local character = self.character == CURRENT and self.currentKey or self.character
    local query, filtered, count = self.query, self.filtered, 0
    local gearOnly, hasOutgoing = self.gearOnly, self.hasOutgoing
    local linkedParty = self.linkedParty
    for i = #records, 1, -1 do
        local record = records[i]
        if record.at >= cutoff and (self.character == ALL or record.characterKey == character)
            and (self.party == "" or (not linkedParty and record.party == self.party)
                or (linkedParty and not record.demo and record.party:lower() == linkedParty))
            and (not hasOutgoing or #record.sent > 0 or (record.sentMoney or 0) > 0)
            and (query == "" or ContainsItem(record.sent, query) or ContainsItem(record.received, query))
            and (not gearOnly or ContainsEquipment(record.sent) or ContainsEquipment(record.received)) then
            count = count + 1
            filtered[count] = record
        end
    end
    for i = count + 1, #filtered do filtered[i] = nil end
    self.hasRecords = #records > 0
    self.pages = math.max(1, math.ceil(count / PAGE_SIZE))
    self.page = math.min(self.page, self.pages)
    self:RenderPage()
end

local function SetToggle(button, value)
    button:SetSelected(value)
    button.activeMark:SetShown(value)
end

function View:SetFilter(key, value)
    if self[key] == value then return end
    if key == "party" then self.linkedParty = nil end
    self[key], self.page = value, 1
    if key == "gearOnly" then SetToggle(self.gearFilter, value)
    elseif key == "hasOutgoing" then SetToggle(self.outgoingFilter, value)
    elseif key ~= "query" then self:SyncNativeSelectors() end
    self:SelectRow(nil)
    self:ApplyFilters()
end

function View:ResetFilters(partyKey, name)
    self.linkedParty = partyKey
    self.character, self.party, self.days = partyKey and ALL or CURRENT, name or "", partyKey and 90 or DEFAULT_DAYS
    self.query, self.page = "", 1
    self.gearOnly, self.hasOutgoing = false, false
    self.search:SetValue("", true)
    SetToggle(self.gearFilter, false)
    SetToggle(self.outgoingFilter, false)
    self.characterFilter:SetValue(self.character, true)
    self.dateFilter:SetValue(self.days, true)
    self:SyncNativeSearch()
    if partyKey then return self:RefreshIfShown() end
    self.partyFilter:SetValue("", true)
    self:SyncNativeSelectors()
    self:SelectRow(nil)
    self:ApplyFilters()
end

function View:ChangePage(delta)
    local page = math.max(1, math.min(self.page + delta, self.pages))
    if page == self.page then return end
    self.page = page
    self:RenderPage()
end

local function SortOptions(a, b)
    if a.text == b.text then return a.value < b.value end
    return a.text < b.text
end

-- 仅有邮件往来的玩家可以显示在筛选栏里，但不加入交易对象列表。
local function PartyLabel(name)
    return name and name ~= "" and Plain(name) or L["filter.all_parties"]
end

function View:RefreshIfShown()
    if not (self.window and self.window:IsShown()) then return end
    local records = History:GetRecords() or {}
    local currentKey, _, currentClass = History:GetCurrentCharacter()
    local characterClasses = {}
    if currentKey then characterClasses[currentKey] = currentClass end
    self.records, self.currentKey, self.characterClasses = records, currentKey, characterClasses
    local characters, parties = {}, {}
    local seenCharacters, seenParties = {}, {}
    for _, record in ipairs(records) do
        local key, name = record.characterKey, record.party
        if key and record.characterClass and not characterClasses[key] then characterClasses[key] = record.characterClass end
        if key ~= currentKey and not seenCharacters[key] then
            seenCharacters[key] = true
            characters[#characters + 1] = { value = key, text = Plain(record.character) }
        end
        if name ~= "" and not seenParties[name] then
            seenParties[name] = true
            if self.linkedParty and name:lower() == self.linkedParty then self.party = name end
            parties[#parties + 1] = { value = name, text = Plain(name) }
        end
    end
    table.sort(characters, SortOptions)
    table.sort(parties, SortOptions)
    table.insert(characters, 1, { value = ALL, text = L["filter.all_characters"] })
    table.insert(characters, 1, { value = CURRENT, text = L["filter.current_character"] })
    table.insert(parties, 1, { value = "", text = L["filter.all_parties"] })
    self.characterOptions, self.partyOptions = characters, parties
    if self.character ~= CURRENT and self.character ~= ALL and not seenCharacters[self.character] then
        self.character, self.page = CURRENT, 1
    end
    if not self.linkedParty and self.party ~= "" and not seenParties[self.party] then self.party, self.page = "", 1 end
    self.characterFilter:SetValue(self.character, { silent = true, force = true })
    self.partyFilter:SetValue(self.party, { silent = true, force = true })
    self:SyncNativeSelectors()
    self:ApplyFilters()
end

function View:SyncNativeSearch()
    local field = self.nativeSearch
    if not field then return end
    local text = self.search:GetText()
    if field:GetText() == text then return end
    field.tradeSilent = true
    field:SetText(text)
    field.tradeSilent = nil
    field.hint:SetShown(text == "")
end

function View:GetSelectorOptions(key)
    if key == "party" then return self.partyOptions end
    if key == "character" then return self.characterOptions end
    return DATE_OPTIONS
end

function View:SyncNativeSelectors()
    if not self.nativeSelectors then return end
    for key, control in pairs(self.nativeSelectors) do
        if key == "party" then
            control:OverrideText(PartyLabel(self.party))
        else
            for _, option in ipairs(self:GetSelectorOptions(key) or {}) do
                if option.value == self[key] then
                    control:OverrideText(option.text)
                    break
                end
            end
        end
    end
end

local function TrimQuery(text)
    return text:match("^%s*(.-)%s*$"):lower()
end

local function NativeSurface(parent)
    local fill = GUI:CreateTexture(parent, { layer = "BACKGROUND", subLevel = -2 })
    fill:SetAllPoints()
    fill:SetColorTexture(0.129, 0.106, 0.086, 1)
    local grain = GUI:CreateTexture(parent, { layer = "BACKGROUND", subLevel = -1 })
    grain:SetAllPoints()
    grain:SetAtlas("QuestBG-Parchment", false)
    grain:SetVertexColor(0.60, 0.52, 0.40, 0.07)
    return { fill, grain }
end

function View:EnsureNativeUI()
    if self.nativeShell then return end
    local window = self.window
    local shell = GUI:CreateFrame(window, { allPoints = true, frameLevel = window:GetFrameLevel(), hidden = true })
    self.nativeShell = shell
    local context = Appearance:Register(shell, {
        themeProvider = function() return "native" end, nativeBorderOverflow = true, role = "trade-history",
    })
    self.nativeAvailable = context and context.source == "native"
    if not self.nativeAvailable then return end

    local chrome = GUI:CreateFrame(window, { allPoints = true, hidden = true })
    self.nativeChrome = chrome
    local title = Label(chrome, L["title"], 14, "color.text.heading", 24, 6, WIDTH - 48, "CENTER")
    Appearance:ApplyFont(title, context)
    local gold = _G.NORMAL_FONT_COLOR
    if gold then
        title.gui2ColorKey = nil
        title:SetTextColor(gold.r, gold.g, gold.b)
    end
    self.nativeClose = History:CreateNativeClose(self, chrome)

    local search = GUI:CreateFrame(chrome, { type = "EditBox", template = "InputBoxTemplate", height = 32 })
    search:SetPoint("LEFT", self.search, "LEFT", 6, 0)
    search:SetPoint("RIGHT", self.search, "RIGHT", -4, 0)
    search:SetAutoFocus(false)
    search.hint = Label(search, L["filter.items"], 12, "color.text.secondary", 0, 9, SEARCH_WIDTH - 16)
    search.hint.gui2ColorKey = nil
    search.hint:SetTextColor(unpack(NATIVE_TEXT["color.text.secondary"]))
    Appearance:ApplyFont(search.hint, context)
    search:SetScript("OnTextChanged", function(field)
        if field.tradeSilent then return end
        local text = field:GetText()
        field.hint:SetShown(text == "")
        View.search:SetValue(text, true)
        View:SetFilter("query", TrimQuery(text))
    end)
    search:SetScript("OnEscapePressed", function() View:Hide() end)
    search:SetScript("OnEnterPressed", search.ClearFocus)
    self.nativeSearch = search
    search.hint:Show()

    self.nativeSelectors = {}
    local function Selector(key, modern, searchable)
        local field = GUI:CreateFrame(chrome, { type = "DropdownButton", template = "WowStyle1DropdownTemplate", height = 25 })
        field:SetPoint("LEFT", modern, "LEFT", 8, 0)
        field:SetPoint("RIGHT", modern, "RIGHT", -8, 0)
        field:RegisterForClicks("LeftButtonUp")
        -- Keep the native control face and use the appearance-aware menu so parties remain searchable.
        field:SetScript("OnClick", function(owner)
            local dropdown = GUI.DropdownFrame
            if dropdown and dropdown.anchor == owner then View:CloseMenu(); return end
            View:CloseMenu()
            search:ClearFocus()
            View:HideItemTooltip()
            local options = View:GetSelectorOptions(key)
            if not options then return end
            View.menuAnchor = owner
            GUI:OpenDropdown(owner, options, function(value)
                View.menuAnchor = nil
                modern:SetValue(value, true)
                View:SetFilter(key, value)
            end, View[key], modern:GetWidth(), searchable and {
                searchPlaceholder = L["filter.search_parties"], emptyText = L["empty.results"],
            } or nil, "native")
        end)
        self.nativeSelectors[key] = field
    end
    Selector("party", self.partyFilter, true)
    Selector("character", self.characterFilter)
    Selector("days", self.dateFilter)

    self.nativeReset = GUI:CreateButtonFrame(self.empty, { template = "UIPanelButtonTemplate", width = 134, height = 28 })
    self.nativeReset:SetPoint("TOP", self.empty, "TOP", 0, -38)
    self.nativeReset:SetText(L["filter.reset"])
    self.nativeReset:SetScript("OnClick", function() View:ResetFilters() end)

    local function PageButton(delta, atlas, modern, hint)
        local button = GUI:CreateBlizzardIconButton(chrome, { size = 20, atlas = atlas, tooltip = hint,
            clicks = "LeftButtonUp",
            onClick = function() View:ChangePage(delta) end,
        })
        button:SetPoint("CENTER", modern)
        TrackTooltip(button)
        return button
    end
    self.nativePrevious = PageButton(-1, "uitools-icon-chevron-left", self.previous, L["page.previous"])
    self.nativeNext = PageButton(1, "uitools-icon-chevron-right", self.next, L["page.next"])
    self.nativeList = NativeSurface(self.list)
    self.nativeDetail = NativeSurface(self.detail)
end

function View:RefreshAppearance()
    if not (self.window and self.window:IsShown()) then return end
    local previous = self.skin
    local native = History:GetSkin() == "native"
    if native then
        self:EnsureNativeUI()
        native = self.nativeAvailable == true
    end
    self.skin = native and "native" or "dark"
    self:CloseMenu()
    self:CloseCopy()
    self:HideItemTooltip()
    self.search:ClearFocus()
    if self.nativeSearch then self.nativeSearch:ClearFocus() end
    self.darkShell:SetShown(not native)
    -- 表头和复制遮罩在两种外观间复用，原生外观保留原来的矩形。
    if previous ~= self.skin then
        local radius = native and 0 or nil
        if self.list.SetCornerRadius then self.list:SetCornerRadius(radius, 3) end
        if self.copyOverlay and self.copyOverlay.SetCornerRadius then self.copyOverlay:SetCornerRadius(radius) end
    end
    if self.nativeChrome then
        self.nativeShell:SetShown(native)
        self.nativeChrome:SetShown(native)
        for _, area in ipairs({ self.nativeList, self.nativeDetail }) do
            for _, texture in ipairs(area) do texture:SetShown(native) end
        end
    end
    for _, face in ipairs(self.darkControls) do face:SetShown(not native) end
    self.listPanel:SetShown(not native)
    self.detailPanel:SetShown(not native)
    local context = native and Appearance:GetContext(self.nativeShell) or nil
    StyleButton(self.gearFilter, native, context)
    StyleButton(self.outgoingFilter, native, context)
    if self.historyLink then History:StyleHistoryLink(self, context) end
    for label, tone in pairs(self.labels) do
        Appearance:ApplyFont(label, context)
        if native then
            label.gui2ColorKey, label.gui2ColorFallback = nil, nil
            label:SetTextColor(unpack(NATIVE_TEXT[tone]))
            label:SetShadowOffset(0, 0)
            label:SetShadowColor(0, 0, 0, 0)
        else
            GUI:SetTextColorKey(label, tone)
        end
    end
    local sentCaption, receivedCaption = self.detailSent.caption, self.detailReceived.caption
    local measure = sentCaption.GetUnboundedStringWidth or sentCaption.GetStringWidth
    local captionWidth = math.ceil(math.max(measure(sentCaption), measure(receivedCaption)))
    for _, side in ipairs({ self.detailSent, self.detailReceived }) do
        side.caption:SetWidth(captionWidth)
        side.name:SetWidth(DETAIL_WIDTH - 30 - captionWidth)
    end
    for texture, tone in pairs(self.paints) do
        if native then texture:SetColorTexture(unpack(NATIVE_PAINT[tone]))
        else GUI:SetTexturePaintKey(texture, tone) end
    end
    self:SyncNativeSearch()
    self:SyncNativeSelectors()
    if previous ~= self.skin and self.records then self:RenderPage() end
end

function View:EnsureUI()
    if self.window then return self.window end
    local name = "YUITradeHistoryWindow"
    local window = GUI:CreateFrame(_G.UIParent, { name = name, width = WIDTH, height = HEIGHT })
    self.window = window
    window:Hide()
    window:SetPoint("CENTER", _G.UIParent)
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetScript("OnMouseDown", function() window:Raise() end)
    window:SetScript("OnHide", function()
        View:CloseMenu()
        View:CloseCopy()
        View:SelectRow(nil)
        View.records, View.characterClasses = nil, nil
        for i = #View.filtered, 1, -1 do View.filtered[i] = nil end
        for _, row in ipairs(View.rows) do ClearRow(row) end
        for key in pairs(View.legacyQuality) do View.legacyQuality[key] = nil end
        View.equipment = {}
        View:ActiveSearch():ClearFocus()
        window:StopMovingOrSizing()
    end)
    local escapeWindows = _G.UISpecialFrames
    if escapeWindows then escapeWindows[#escapeWindows + 1] = name end

    local shell = GUI:CreatePanel(window, { surface = "color.surface.window", shadow = true })
    shell:SetAllPoints(window)
    shell:SetFrameLevel(window:GetFrameLevel())
    self.darkShell = shell
    local titleFill = Fill(shell, "color.surface.header", WIDTH - 2, 40, 1, 1)
    if GUI.AddCornerLayer then GUI:AddCornerLayer(shell, titleFill) end
    Fill(shell, "color.border.subtle", WIDTH - 2, GUI.mult or 1, 1, 41, 2)
    local drag = GUI:CreateFrame(window, { width = WIDTH - 48, height = 40, mouse = true, drag = "LeftButton",
        onDragStart = function() window:Raise(); window:StartMoving() end,
        onDragStop = function() window:StopMovingOrSizing() end,
    })
    drag:SetPoint("TOPLEFT", window, "TOPLEFT", 1, -1)
    local icon
    if History.icon then
        icon = GUI:CreateIcon(drag, { icon = History.icon, size = 20 })
        icon:SetPoint("LEFT", drag, "LEFT", 15, 0)
    end
    local title = Label(drag, L["title"], 16, "color.text.heading", History.icon and 43 or 15, 11, 320)
    local close = GUI:CreateIconButton(window, { icon = "atlas:uitools-icon-close", size = 26, padding = 4, crop = false,
        clicks = "LeftButtonUp",
        onClick = function() View:Hide() end,
    })
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -9, -8)
    if YUI.MailAssistant and YUI.MailAssistant.MailLogView then History:CreateHistoryLink(self, drag) end

    self.search = GUI:CreateEditBox(window, { width = SEARCH_WIDTH, height = 32,
        placeholder = L["filter.items"], searchPlaceholder = true,
        onChange = function(_, value) View:SetFilter("query", TrimQuery(value)) end,
    })
    self.search:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -TOOLBAR_TOP)
    self.search:SetScript("OnEscapePressed", function() View:Hide() end)
    self.search:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
    local function FilterButton(left, key, label)
        local button = GUI.Form:CreateButton(window, {
            width = FILTER_WIDTH, height = 26, text = L[label], tooltip = L[label .. "_hint"],
            tone = "neutral", animate = false,
            onClick = function()
                View:ActiveSearch():ClearFocus()
                View:SetFilter(key, not View[key])
            end,
        })
        button:SetPoint("LEFT", left, "RIGHT", FILTER_GAP, 0)
        local mark = GUI:CreateTexture(button, { paint = "color.accent.primary", layer = "OVERLAY" })
        mark:SetSize(FILTER_WIDTH - 16, GUI.mult or 1)
        mark:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
        mark:Hide()
        button.activeMark = mark
        self.paints[mark] = "color.accent.primary"
        TrackTooltip(button)
        return button
    end
    self.gearFilter = FilterButton(self.search, "gearOnly", "filter.gear_only")
    self.outgoingFilter = FilterButton(self.gearFilter, "hasOutgoing", "filter.has_outgoing")
    local function Selector(left, key, width, options, searchable, gap)
        local field = GUI:CreateDropdown(window, { width = width, height = 32, options = options, value = self[key],
            getLabel = key == "party" and PartyLabel or nil,
            searchable = searchable, searchPlaceholder = searchable and L["filter.search_parties"] or nil,
            searchEmptyText = L["empty.results"],
            onChange = function(_, value) View:SetFilter(key, value) end,
        })
        field:SetPoint("LEFT", left, "RIGHT", gap or FILTER_GAP, 0)
        return field
    end
    self.partyFilter = Selector(self.outgoingFilter, "party", 220, function() return self.partyOptions end, true, 14)
    self.characterFilter = Selector(self.partyFilter, "character", 190, function() return self.characterOptions end)
    self.dateFilter = Selector(self.characterFilter, "days", 148, DATE_OPTIONS)
    local filterDivider = GUI:CreateTexture(window, { paint = "color.border.subtle", layer = "ARTWORK" })
    filterDivider:SetSize(GUI.mult or 1, 18)
    filterDivider:SetPoint("LEFT", self.outgoingFilter, "RIGHT", 7, 0)
    self.paints[filterDivider] = "color.border.subtle"

    local list = GUI:CreateFrame(window, { width = LIST_WIDTH, height = BODY_HEIGHT })
    self.list = list
    self.listPanel = GUI:CreatePanel(list, { surface = "color.surface.sunken" })
    self.listPanel:SetAllPoints(list)
    self.listPanel:SetFrameLevel(list:GetFrameLevel())
    list:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -BODY_TOP)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) View:ChangePage(delta > 0 and -1 or 1) end)
    local header = Fill(list, "color.surface.header", LIST_WIDTH - 2, LIST_HEADER - 1, 1, 1)
    if GUI.InitTextureCorners then GUI:InitTextureCorners(list, header, { border = false, corners = 3 }, "panel") end
    self.paints[header] = "color.surface.header"
    ListLabel(list, L["column.time"] .. " ↓", 12, "color.text.secondary", TIME_X + 1, 8, 54)
    ListLabel(list, L["column.party"], 12, "color.text.secondary", PARTY_X + 1, 8, PARTY_WIDTH)
    ListLabel(list, L["column.sent"], 12, "color.state.warning", SENT_X + 1, 8, 184)
    ListLabel(list, L["column.received"], 12, "color.state.success", RECEIVED_X + 1, 8, 184)
    self.rows = {}
    for i = 1, PAGE_SIZE do self.rows[i] = CreateTradeRow(list, i) end
    self.empty = GUI:CreateFrame(list, { width = LIST_WIDTH - 2, height = 80 })
    self.empty:SetPoint("CENTER", list, "CENTER", 0, -10)
    self.emptyTitle = ListLabel(self.empty, "", 14, "color.text.secondary", 0, 8, LIST_WIDTH - 2, "CENTER")
    self.reset = GUI.Form:CreateButton(self.empty, { width = 134, height = 28, text = L["filter.reset"],
        onClick = function() View:ResetFilters() end,
    })
    self.reset:SetPoint("TOP", self.empty, "TOP", 0, -38)

    self.detail = GUI:CreateFrame(window, { width = DETAIL_WIDTH, height = BODY_HEIGHT })
    self.detailPanel = GUI:CreatePanel(self.detail, { surface = "color.surface.panel" })
    self.detailPanel:SetAllPoints(self.detail)
    self.detailPanel:SetFrameLevel(self.detail:GetFrameLevel())
    self.detail:SetPoint("TOPLEFT", list, "TOPRIGHT", 12, 0)
    self.detail:Hide()
    self.detailTitle = ListLabel(self.detail, L["detail.title"], 15, "color.text.heading", 12, 8, DETAIL_WIDTH - 24)
    self.detailStamp = ListLabel(self.detail, "", 12, "color.text.secondary", 12, 29, DETAIL_WIDTH - 24)
    self.detailSent = CreateDetailSide(self.detail, L["detail.sent"], "color.state.warning")
    self.detailReceived = CreateDetailSide(self.detail, L["detail.received"], "color.state.success")
    self.partyActions = {
        { value = "whisper", text = L["party.whisper"] },
        { value = "copy", text = L["party.copy"] },
        { value = "filter", text = L["party.filter"] },
    }
    self.demoPartyActions = { self.partyActions[2], self.partyActions[3] }
    self.linkedPartyActions = { self.partyActions[1], self.partyActions[2], self.partyActions[3],
        { value = "mail", text = L["party.mail"] } }

    local footerRule = Fill(window, "color.border.subtle", WIDTH - 32, GUI.mult or 1, 16, BODY_TOP + BODY_HEIGHT + 7)
    self.paints[footerRule] = "color.border.subtle"
    self.count = ListLabel(window, "", 12, "color.text.secondary", 16, HEIGHT - 26, 210)
    self.retention = ListLabel(window, L["footer.retention"], 12, "color.text.secondary", WIDTH - 260, HEIGHT - 26, 210, "RIGHT")
    self.clearButton = GUI:CreateIconButton(window, {
        microIcon = "trash-2", size = 24, padding = 5, tooltip = L["clear.action"], preserveIconColor = false,
        hoverIconColor = "color.state.danger", clicks = "LeftButtonUp",
        onClick = function() View:ConfirmClearRecords() end,
    })
    self.clearButton:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -16, 10)
    TrackTooltip(self.clearButton)
    self.pageLabel = ListLabel(window, "", 12, "color.text.secondary", LIST_WIDTH / 2 - 22, HEIGHT - 26, 76, "CENTER")
    local function PageButton(delta, icon, hint, point, relativePoint, offset)
        local button = GUI:CreateIconButton(window, { size = 24, padding = 5, crop = false, icon = icon, tooltip = hint,
            preserveIconColor = false,
            onClick = function() View:ChangePage(delta) end,
        })
        button:SetPoint(point, self.pageLabel, relativePoint, offset, 0)
        TrackTooltip(button)
        return button
    end
    self.previous = PageButton(-1, "atlas:uitools-icon-chevron-left", L["page.previous"], "RIGHT", "LEFT", -6)
    self.next = PageButton(1, "atlas:uitools-icon-chevron-right", L["page.next"], "LEFT", "RIGHT", 6)
    self.darkControls = { title, close, self.search, self.partyFilter, self.characterFilter, self.dateFilter, self.previous, self.next }
    if icon then self.darkControls[#self.darkControls + 1] = icon end
    Appearance:RegisterConsumer(window, function() View:RefreshAppearance() end)
    return window
end

function View:Hide()
    if self.window then self.window:Hide() end
end

function View:Open(partyKey, name)
    local window = self:EnsureUI()
    local shown = window:IsShown()
    if not shown then
        local parent = _G.UIParent
        window:SetScale(math.min(1, (parent:GetWidth() - 24) / WIDTH, (parent:GetHeight() - 24) / HEIGHT))
        window:Show()
        self:RefreshAppearance()
    end
    window:Raise()
    if partyKey then
        self:CloseMenu()
        self:CloseCopy()
        self:ActiveSearch():ClearFocus()
        self:ResetFilters(partyKey, name)
    elseif not shown then self:RefreshIfShown() end
    return true
end

function View:Toggle()
    if self.window and self.window:IsShown() then self:Hide(); return false end
    return self:Open()
end
