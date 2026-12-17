local _, addonTable = ...
local YUI = _G.YUI or addonTable
if not (YUI and YUI.IsForever and YUI.Components) or YUI.Components.MerchantRestockView then return end

local View = {}
YUI.Components.MerchantRestockView = View

local BAR_HEIGHT, GAP, ICON_SIZE, MAX_ICONS = 24, 6, 17, 4
local RESULT_FONT_SIZE, RECEIPT_ICON = 14, 14
local RECEIPT_ICON_Y_OFFSET = -8
local RECEIPT_SEPARATOR = " · "
local SUMMARY_COUNT_SIZE_KEY = "font.size.md"
local PANEL_WIDTH, ROW_HEIGHT, VISIBLE_ROWS = 482, 48, 5
local PANEL_HEIGHT = 59 + 113 + ROW_HEIGHT * VISIBLE_ROWS
local INSET = 14
local NATIVE_INSET, NATIVE_LIST_TOP, NATIVE_LIST_BOTTOM = 24, 58, 114
local NATIVE_LIST_HEADER, NATIVE_LIST_PADDING = 31, 9
local NATIVE_FIELD_BORDER = { 0.64, 0.49, 0.3 }
local TARGET_X, PRICE_X = 183, 260
local SCREEN_MARGIN = 4
local NO_PRICE = "—"
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local ITEM_OPTION_CROP = { 0.10, 0.90, 0.10, 0.90 }
local RULE_ICON_SIZE = 26
local ruleIconRecipe
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local PRIMARY, SECONDARY, ERROR = "color.text.primary", "color.text.secondary", "color.state.error"

local function HideTooltip(owner)
    local tooltip = _G.GameTooltip
    if tooltip and tooltip:IsOwned(owner) then tooltip:Hide() end
end

local function ShowTooltip(owner, text, color)
    local tooltip = _G.GameTooltip
    if not tooltip or not text or text == "" then return end
    tooltip:SetOwner(owner, "ANCHOR_TOP")
    local r, g, b, a = YUI.GUI2:GetColor(color or PRIMARY)
    tooltip:SetText(text, r, g, b, a, true)
    tooltip:Show()
end

local function SetText(label, text)
    if label:GetText() ~= text then label:SetText(text) end
end

local function SetColor(label, color)
    if label.gui2ColorKey ~= color then YUI.GUI2:SetTextColorKey(label, color) end
end

local function TextWidth(label)
    local width = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth()
    if type(width) ~= "number" then width = label:GetStringWidth() end
    return math.ceil(width or 0)
end

local function ColorText(text, key)
    local r, g, b = YUI.GUI2:GetColor(key)
    return ("|cff%02x%02x%02x%s|r"):format(
        math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5), text)
end

local function ReceiptItemName(item)
    local link = item.link
    local color = link and (link:match("^(|c%x%x%x%x%x%x%x%x)") or link:match("^(|cnIQ%d+:)"))
    if not color then
        local api, security = YUI.API.Item, YUI.API.Security
        local isSecret = security and security.IsSecretValue
        if api and api.GetInfo and api.GetQualityColor then
            local ok, info = pcall(api.GetInfo, item.id)
            if ok and type(info) == "table" and (not isSecret or not isSecret(info))
                and (not security or not security.CanAccessTable or security.CanAccessTable(info)) then
                local quality = info.quality
                if type(quality) == "number" and (not isSecret or not isSecret(quality)) then
                    local success, _, _, _, hex = pcall(api.GetQualityColor, quality)
                    if success and type(hex) == "string" and (not isSecret or not isSecret(hex)) and hex:match("^%x%x%x%x%x%x%x%x$") then
                        color = "|c" .. hex
                    end
                end
            end
        end
    end
    return (color or "|cffffffff") .. item.name .. "|r"
end

local function AlignReceiptIcons(text)
    -- Money markup can omit the width and offsets. Keep any crop or atlas tint after them.
    return (text:gsub("(|[TA]:?[^:|]+):(%d+):?(%d*):?(%-?%d*):?(%-?%d*)([^|]*)(|[ta])",
        function(icon, height, width, x, y, options, closing)
            if width == "" then width = height end
            if x == "" then x = "0" end
            return ("%s:%s:%s:%s:%d%s%s"):format(icon, height, width, x,
                (tonumber(y) or 0) + RECEIPT_ICON_Y_OFFSET, options, closing)
        end))
end

local function ReadMoneyText(formatter, amount, option)
    if type(formatter) ~= "function" then return end
    local ok, text = pcall(formatter, amount, option)
    if ok then return YUI.API.Security.SafeString(text) end
end

local function FormatMoney(copper, iconSize)
    local currency = _G.C_CurrencyInfo
    local text = ReadMoneyText(currency and currency.GetCoinTextureString, copper, iconSize)
        or ReadMoneyText(_G.GetCoinTextureString, copper, iconSize)
        or ReadMoneyText(_G.GetMoneyString, copper, true)
    if text then return text end
    local amount = math.max(0, math.floor(copper))
    return ("%d|TInterface\\MoneyFrame\\UI-GoldIcon:%d|t %d|TInterface\\MoneyFrame\\UI-SilverIcon:%d|t %d|TInterface\\MoneyFrame\\UI-CopperIcon:%d|t")
        :format(math.floor(amount / 10000), iconSize, math.floor(amount / 100) % 100, iconSize, amount % 100, iconSize)
end

local function BuildReceipt(restock, receipt)
    local tooltip = YUI.GUI2.Tooltip
    local heading = ColorText(restock:T("result_title"), "color.state.success")
    local total = ColorText(FormatMoney(receipt.total, RECEIPT_ICON), "color.text.rewardHeading")
    local itemFormat = restock:T("result_item")
    local items = {}
    for i, item in ipairs(receipt.items) do
        local icon = item.icon or FALLBACK_ICON
        items[i] = itemFormat:format(tooltip:IconText(ReceiptItemName(item), icon, RECEIPT_ICON), item.quantity)
    end
    return AlignReceiptIcons(restock:T("result_text"):format(heading, table.concat(items, RECEIPT_SEPARATOR), total))
end

local function UpdateResultText(bar, restock)
    local status, warning = restock:GetStatus()
    local receipt = restock:GetReceipt()
    if not receipt and not status then
        bar.resultData = nil
        return false
    end
    local theme = YUI.GUI2:GetActivePreset()
    local data = bar.resultData
    if not data or data.restock ~= restock or data.receipt ~= receipt or data.theme ~= theme then
        data = { restock = restock, receipt = receipt, theme = theme, full = receipt and BuildReceipt(restock, receipt) }
        bar.resultData = data
    end
    if data.status ~= status or data.warning ~= warning or not data.painted then
        data.status, data.warning, data.painted = status, warning, true
        local shortage = status and ColorText(status, warning and ERROR or SECONDARY)
        local text = data.full and shortage and (data.full .. "\n" .. shortage) or data.full or shortage
        SetText(bar.result, text)
    end
    return true
end

local function Outline(label, sizeKey, native)
    local gui = YUI.GUI2
    local font = native and _G.GameFontNormalSmall
    gui:ApplyFontAppearance(label, {
        font = font and font:GetFont() or nil,
        size = gui:GetMetric(sizeKey, 12), outline = "outlineShadow",
    })
end

local function CreateNativeButtonLabel(button, text)
    local gui = YUI.GUI2
    local stockLabel = button:GetFontString()
    if stockLabel then stockLabel:Hide() end

    local label = gui:CreateText(button, text, "font.size.md", "color.text.heading", "CENTER")
    label:SetPoint("CENTER", button, "CENTER")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)

    local function UpdateColor(owner)
        SetColor(label, owner:IsEnabled() and "color.text.heading" or "color.text.disabled")
    end
    button:HookScript("OnEnable", UpdateColor)
    button:HookScript("OnDisable", UpdateColor)
    UpdateColor(button)
    return label
end

-- Read in UIParent units so the bar also fits a merchant window with its own scale.
local function Bounds(region, rootScale)
    if not region then return end
    local left, bottom = region:GetLeft(), region:GetBottom()
    local width, height = region:GetWidth(), region:GetHeight()
    if not left or not bottom or not width or not height or width <= 0 or height <= 0 then return end
    local scale = region:GetEffectiveScale() / rootScale
    return left * scale, bottom * scale, (left + width) * scale, (bottom + height) * scale
end

local function IsShown(region)
    return region and region:IsShown()
end

local function GetFilterBounds(merchant, rootScale)
    local filter = merchant.FilterDropdown
    if IsShown(filter) then return Bounds(filter, rootScale) end
end

local function GetAboveBottom(merchant, scale, top)
    local _, _, _, portraitTop = Bounds(_G.MerchantFramePortrait, scale)
    local _, _, _, inheritedPortraitTop = Bounds(merchant.PortraitContainer and merchant.PortraitContainer.portrait, scale)
    return math.max(top, portraitTop or top, inheritedPortraitTop or top) + GAP
end

local function IncludeMerchantTabs(scale, left, bottom, right)
    local first, second = _G.MerchantFrameTab1, _G.MerchantFrameTab2
    local firstLeft, firstBottom, firstRight = Bounds(first, scale)
    local secondLeft, secondBottom, secondRight = Bounds(second, scale)
    return math.min(left, IsShown(first) and firstLeft or left, IsShown(second) and secondLeft or left),
        math.min(bottom, IsShown(first) and (firstBottom or bottom - 30) or bottom,
            IsShown(second) and (secondBottom or bottom - 30) or bottom),
        math.max(right, IsShown(first) and firstRight or right, IsShown(second) and secondRight or right)
end

local function GetInsidePosition(native, merchant, scale, left, right, top, requiredWidth)
    if not native then return end
    local _, titleBottom = Bounds(merchant.TitleContainer, scale)
    local _, _, portraitRight = Bounds(_G.MerchantFramePortrait, scale)
    local _, _, inheritedPortraitRight = Bounds(merchant.PortraitContainer and merchant.PortraitContainer.portrait, scale)
    local _, _, _, itemTop = Bounds(_G.MerchantItem1, scale)
    local _, _, _, insetTop = Bounds(merchant.Inset, scale)
    if not (titleBottom and portraitRight and itemTop) then return end

    local rowLeft = math.max(left + 10, portraitRight + GAP, (inheritedPortraitRight or left) + GAP)
    local rowRight = right - 10
    local ceiling = math.min(top, titleBottom) - 2
    local floor = math.max(itemTop, insetTop or itemTop) + 2
    if ceiling - floor < BAR_HEIGHT then return end
    local rowTop = (ceiling + floor + BAR_HEIGHT) / 2
    local filterLeft, filterBottom, filterRight, filterTop = GetFilterBounds(merchant, scale)
    if IsShown(merchant.FilterDropdown) and not filterLeft then return end
    if filterLeft and rowLeft < filterRight and rowTop > filterBottom and rowTop - BAR_HEIGHT < filterTop then
        rowRight = math.min(rowRight, filterLeft - GAP)
    end
    if rowRight - rowLeft >= requiredWidth then return rowLeft, rowTop, rowRight - rowLeft end
end

local function GetOutsidePosition(merchant, scale, left, bottom, right, top, minimumWidth)
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    local rowLeft = math.max(SCREEN_MARGIN, left + GAP)
    local rowRight = math.min(screenWidth - SCREEN_MARGIN, right - GAP)
    local width = rowRight - rowLeft
    local filterLeft, filterBottom, filterRight, filterTop = GetFilterBounds(merchant, scale)
    local filterInRow = filterLeft and rowLeft < filterRight and rowRight > filterLeft
    if width >= minimumWidth then
        local rowBottom = GetAboveBottom(merchant, scale, top)
        if filterInRow and rowBottom < filterTop and rowBottom + BAR_HEIGHT > filterBottom then
            rowBottom = filterTop + GAP
        end
        if rowBottom + BAR_HEIGHT <= screenHeight - SCREEN_MARGIN then
            return rowLeft, rowBottom + BAR_HEIGHT, width, true
        end
        local _, tabsBottom = IncludeMerchantTabs(scale, left, bottom, right)
        local rowTop = tabsBottom - GAP
        if filterInRow and rowTop > filterBottom and rowTop - BAR_HEIGHT < filterTop then
            rowTop = filterBottom - GAP
        end
        if rowTop - BAR_HEIGHT >= SCREEN_MARGIN then return rowLeft, rowTop, width end
    end

    -- A tall merchant can leave neither a full row above nor one below.
    local sideRight = math.max(right, filterRight or right) + GAP
    local sideLeft = math.min(left, filterLeft or left) - GAP
    local rowTop = math.min(top, screenHeight - SCREEN_MARGIN)
    if rowTop - BAR_HEIGHT < SCREEN_MARGIN then return end
    local rightSpace = screenWidth - SCREEN_MARGIN - sideRight
    local leftSpace = sideLeft - SCREEN_MARGIN
    if rightSpace >= minimumWidth and rightSpace >= leftSpace then
        return sideRight, rowTop, math.min(rightSpace, PANEL_WIDTH)
    end
    if leftSpace >= minimumWidth then
        width = math.min(leftSpace, PANEL_WIDTH)
        return sideLeft - width, rowTop, width
    end
end

local function OpenFromBar(itemID)
    local bar = View.bar
    if bar.restock then View:Open(bar.restock, bar, itemID) end
end

local function CreateSummaryButton(bar)
    local gui = YUI.GUI2
    local button = gui:CreateButtonFrame(bar, { height = BAR_HEIGHT, clicks = "LeftButtonUp" })
    local iconFrame = gui:CreateFrame(button, { width = ICON_SIZE, height = ICON_SIZE })
    iconFrame:SetPoint("LEFT", 0, 0)
    local icon = gui:CreateIcon(iconFrame, { fillParent = true })
    local mask = iconFrame:CreateMaskTexture()
    mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    button.icon = icon
    button.count = gui:CreateText(button, "", SUMMARY_COUNT_SIZE_KEY, PRIMARY)
    button.count:SetPoint("LEFT", iconFrame, "RIGHT", 3, 0)
    Outline(button.count, SUMMARY_COUNT_SIZE_KEY, bar.nativeText)

    button:SetScript("OnClick", function(self) OpenFromBar(self.entry.id) end)
    button:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry or not bar.restock then return end
        SetColor(self.count, "color.text.accent")
        local tooltip, restock = gui.Tooltip, bar.restock
        tooltip:Show(self, {
            anchor = "ANCHOR_TOP", title = restock:T("title"),
            content = function(body)
                local item = tooltip:IconText(entry.name or tostring(entry.id), entry.icon or FALLBACK_ICON, ICON_SIZE)
                body:AddLine(restock:T("item_tooltip"):format(item))
                body:AddLine(restock:T("target_tooltip"):format(entry.target))
            end,
        })
    end)
    button:SetScript("OnLeave", function(self)
        SetColor(self.count, PRIMARY)
        HideTooltip(self)
    end)
    button:SetScript("OnHide", function(self)
        SetColor(self.count, PRIMARY)
        HideTooltip(self)
    end)
    return button
end

local function CreateBar()
    local gui = YUI.GUI2
    local bar = gui:CreateFrame(UIParent, {
        height = BAR_HEIGHT, hidden = true, mouse = false,
    })
    bar.buttons = {}
    bar.result = gui:CreateText(bar, "", RESULT_FONT_SIZE, PRIMARY, "LEFT")
    gui:ApplyFontAppearance(bar.result, { font = gui:GetFont("font.family.body"), size = RESULT_FONT_SIZE, outline = "outlineShadow" })
    bar.result:SetJustifyV("BOTTOM")
    bar.result:SetWordWrap(true)
    bar.result:SetNonSpaceWrap(true)
    bar.result:Hide()

    local function CreateLink()
        local button = gui.Form:CreateTextLink(bar, {
            height = BAR_HEIGHT, fontSizeKey = "font.size.sm", onClick = function() OpenFromBar() end,
        })
        button:RegisterForClicks("LeftButtonUp")
        return button
    end

    bar.settingsLink = CreateLink()
    bar.settingsLink:SetPoint("RIGHT")
    bar.settingsButton = gui:CreateButtonFrame(bar, {
        template = "UIPanelButtonTemplate", width = 100, height = 22,
        onClick = function(_, button) if button == "LeftButton" then OpenFromBar() end end,
    })
    bar.settingsText = CreateNativeButtonLabel(bar.settingsButton, "")
    bar.settingsButton:SetPoint("RIGHT")
    local function ShowResultFallback(owner)
        if bar.resultFallback then ShowTooltip(owner, bar.result:GetText()) end
    end
    for _, settings in ipairs({ bar.settingsLink, bar.settingsButton }) do
        settings:HookScript("OnEnter", ShowResultFallback)
        settings:HookScript("OnLeave", HideTooltip)
        settings:HookScript("OnHide", HideTooltip)
    end
    bar.more = CreateLink()
    bar.more:HookScript("OnEnter", function(owner)
        if bar.restock then ShowTooltip(owner, bar.restock:T("more_rules"):format(bar.entryCount)) end
    end)
    bar.more:HookScript("OnLeave", HideTooltip)
    bar.more:HookScript("OnHide", HideTooltip)
    return bar
end

local function GetMoreWidth(bar, count)
    if count >= bar.entryCount then return 0 end
    SetText(bar.more.text, "+" .. (bar.entryCount - count))
    return TextWidth(bar.more.text) + GAP
end

local function PrioritizeSoldEntries(entries, limit)
    local preferred
    for _, entry in ipairs(entries) do
        if entry.soldHere then
            preferred = preferred or {}
            preferred[#preferred + 1] = entry
            if #preferred == limit then return preferred end
        end
    end
    if not preferred or #preferred == #entries then return entries end
    for _, entry in ipairs(entries) do
        if not entry.soldHere then
            preferred[#preferred + 1] = entry
            if #preferred == limit then break end
        end
    end
    return preferred
end

local function MeasureSummaryIcons(bar, entries, count)
    local iconsWidth = 0
    for i = 1, count do
        local button = bar.buttons[i]
        if not button then
            button = CreateSummaryButton(bar)
            bar.buttons[i] = button
        end
        SetText(button.count, tostring(entries[i].target))
        local width = ICON_SIZE + 3 + TextWidth(button.count) + 2
        if button:GetWidth() ~= width then button:SetWidth(width) end
        iconsWidth = iconsWidth + width + GAP
    end
    return iconsWidth
end

local function PlaceAtRight(bar, widget, offset)
    if widget.rightOffset ~= offset then
        widget:ClearAllPoints()
        widget:SetPoint("RIGHT", bar, "RIGHT", -offset, 0)
        widget.rightOffset = offset
    end
    return offset + widget:GetWidth()
end

local function HideBar(bar)
    bar.result:Hide()
    bar:Hide()
    bar.restock, bar.resultData, bar.resultFallback = nil, nil, nil
end

local function PlaceResult(label, merchant, point, x, y)
    if label.merchant ~= merchant or label.anchorPoint ~= point or label.xOffset ~= x or label.yOffset ~= y then
        label:ClearAllPoints()
        label:SetPoint(point, merchant, "TOPLEFT", x, y)
        label.merchant, label.anchorPoint, label.xOffset, label.yOffset = merchant, point, x, y
    end
    label:Show()
    return true
end

local function FitsResult(label, width, space)
    width = math.floor(width)
    if width < RECEIPT_ICON + GAP or space < RESULT_FONT_SIZE then return false end
    if label:GetWidth() ~= width then label:SetWidth(width) end
    return math.ceil(label:GetStringHeight()) <= space
end

local function LayoutResult(bar, merchant, scale, left, bottom, right, top, x, y, width, above, offset)
    local label = bar.result
    local screenRight, screenTop = UIParent:GetWidth() - SCREEN_MARGIN, UIParent:GetHeight() - SCREEN_MARGIN
    local resultLeft = math.max(SCREEN_MARGIN, left + GAP)
    local resultRight = math.min(screenRight, right - GAP)
    local filterLeft, filterBottom, filterRight, filterTop = GetFilterBounds(merchant, scale)
    local filterInSpan = filterLeft and resultLeft < filterRight and resultRight > filterLeft

    local resultBottom = GetAboveBottom(merchant, scale, top)
    local preferredRight = resultRight
    if above then
        local controlLeft = x + width - offset - GAP
        if controlLeft - resultLeft >= RECEIPT_ICON + GAP then
            preferredRight = math.min(resultRight, controlLeft)
            resultBottom = y - BAR_HEIGHT
        else
            resultBottom = y + GAP
        end
    end
    if filterInSpan and preferredRight > filterLeft then resultBottom = math.max(resultBottom, filterTop + GAP) end
    if FitsResult(label, preferredRight - resultLeft, screenTop - resultBottom) then
        return PlaceResult(label, merchant, "BOTTOMLEFT", resultLeft - left, resultBottom - top)
    end
    if above and preferredRight < resultRight then
        resultBottom = math.max(y + GAP, filterInSpan and filterTop + GAP or y)
        if FitsResult(label, resultRight - resultLeft, screenTop - resultBottom) then
            return PlaceResult(label, merchant, "BOTTOMLEFT", resultLeft - left, resultBottom - top)
        end
    end

    local outerLeft, tabsBottom, outerRight = IncludeMerchantTabs(scale, left, bottom, right)
    local belowTop = math.min(screenTop, tabsBottom - GAP)
    if y <= tabsBottom and x < resultRight and x + width > resultLeft then
        belowTop = math.min(belowTop, y - BAR_HEIGHT - GAP)
    end
    if filterInSpan and belowTop > filterBottom then belowTop = filterBottom - GAP end
    if FitsResult(label, resultRight - resultLeft, belowTop - SCREEN_MARGIN) then
        return PlaceResult(label, merchant, "TOPLEFT", resultLeft - left, belowTop - top)
    end

    -- When top and bottom are full, use a side clear of the tabs, filter and toolbar.
    local leftEdge = math.min(outerLeft, filterLeft or outerLeft) - GAP
    local rightEdge = math.max(outerRight, filterRight or outerRight) + GAP
    local sideTop = math.min(top, screenTop)
    local leftTop, rightTop = sideTop, sideTop
    if x < leftEdge then leftTop = math.min(leftTop, y - BAR_HEIGHT - GAP) end
    if x + width > rightEdge then rightTop = math.min(rightTop, y - BAR_HEIGHT - GAP) end
    local leftWidth, rightWidth = leftEdge - SCREEN_MARGIN, screenRight - rightEdge
    if leftWidth > rightWidth and FitsResult(label, leftWidth, leftTop - SCREEN_MARGIN) then
        return PlaceResult(label, merchant, "TOPLEFT", SCREEN_MARGIN - left, leftTop - top)
    end
    if FitsResult(label, rightWidth, rightTop - SCREEN_MARGIN) then
        return PlaceResult(label, merchant, "TOPLEFT", rightEdge - left, rightTop - top)
    end
    if leftWidth <= rightWidth and FitsResult(label, leftWidth, leftTop - SCREEN_MARGIN) then
        return PlaceResult(label, merchant, "TOPLEFT", SCREEN_MARGIN - left, leftTop - top)
    end
    return false
end

local function UpdateBar(bar, restock, merchant, native)
    local scale = UIParent:GetEffectiveScale()
    local left, bottom, right, top = Bounds(merchant, scale)
    if not left then
        HideBar(bar)
        return
    end
    bar.restock = restock
    if bar.nativeText ~= native then
        bar.nativeText = native
        Outline(bar.settingsLink.text, "font.size.sm", native)
        Outline(bar.more.text, "font.size.sm", native)
        for _, button in ipairs(bar.buttons) do Outline(button.count, SUMMARY_COUNT_SIZE_KEY, native) end
    end
    local entries = restock:GetEntries(false)
    bar.entryCount = #entries

    local label = restock:T("title")
    if bar.settingsLabel ~= label then
        bar.settingsLabel = label
        bar.settingsLink:SetText(label)
        bar.settingsText:SetText(label)
    end
    local linkWidth = TextWidth(bar.settingsLink.text) + GAP
    local buttonWidth = TextWidth(bar.settingsText) + GAP * 3
    local idealCount = math.min(bar.entryCount, MAX_ICONS)
    if idealCount < bar.entryCount then entries = PrioritizeSoldEntries(entries, idealCount) end
    local iconsWidth = MeasureSummaryIcons(bar, entries, idealCount)
    local moreWidth = GetMoreWidth(bar, idealCount)
    local idealWidth = buttonWidth + iconsWidth + (moreWidth > 0 and moreWidth + GAP or 0)
    local x, y, width = GetInsidePosition(native, merchant, scale, left, right, top, idealWidth)
    local inside = x ~= nil
    local above
    if not inside then x, y, width, above = GetOutsidePosition(merchant, scale, left, bottom, right, top, linkWidth) end
    if not x then
        HideBar(bar)
        return
    end

    local settings = inside and bar.settingsButton or bar.settingsLink
    local settingsWidth = inside and buttonWidth or linkWidth
    bar.settingsButton:SetShown(inside)
    bar.settingsLink:SetShown(not inside)
    if settings:GetWidth() ~= settingsWidth then settings:SetWidth(settingsWidth) end
    local visibleCount = idealCount
    if not inside and idealCount == bar.entryCount and settingsWidth + iconsWidth > width then
        entries = PrioritizeSoldEntries(entries, idealCount)
        iconsWidth = MeasureSummaryIcons(bar, entries, idealCount)
    end
    while not inside and visibleCount > 0
        and settingsWidth + iconsWidth + (moreWidth > 0 and moreWidth + GAP or 0) > width do
        iconsWidth = iconsWidth - bar.buttons[visibleCount]:GetWidth() - GAP
        visibleCount = visibleCount - 1
        moreWidth = GetMoreWidth(bar, visibleCount)
    end

    local offset = settingsWidth
    local showMore = moreWidth > 0 and offset + GAP + moreWidth <= width
    bar.more:SetShown(showMore)
    if showMore then
        if bar.more:GetWidth() ~= moreWidth then bar.more:SetWidth(moreWidth) end
        offset = PlaceAtRight(bar, bar.more, offset + GAP)
    end
    for i = #bar.buttons, 1, -1 do
        local button = bar.buttons[i]
        if i <= visibleCount then
            local entry = entries[i]
            if button.entry and button.entry.id ~= entry.id then HideTooltip(button) end
            if button.iconSource ~= entry.icon then
                YUI.GUI2:SetIconTexture(button.icon, entry.icon, FALLBACK_ICON)
                button.iconSource = entry.icon
            end
            button.entry = entry
            offset = PlaceAtRight(bar, button, offset + GAP)
            button:Show()
        else
            button:Hide()
            button.entry = nil
        end
    end

    local xOffset, yOffset = x - left, y - top
    if bar.merchant ~= merchant or bar.xOffset ~= xOffset or bar.yOffset ~= yOffset then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", merchant, "TOPLEFT", xOffset, yOffset)
        bar.merchant, bar.xOffset, bar.yOffset = merchant, xOffset, yOffset
    end
    if bar:GetWidth() ~= width then bar:SetWidth(width) end
    local strata = merchant:GetFrameStrata()
    local level = merchant:GetFrameLevel() + 1
    local border = merchant.NineSlice
    if inside and strata == "MEDIUM" then
        -- Level 1 on HIGH clears the merchant chrome and sits below the bag windows.
        strata, level = "HIGH", 1
    elseif inside and IsShown(border) and border:GetFrameStrata() == strata then
        level = math.max(level, border:GetFrameLevel() + 1)
    end
    if bar:GetFrameStrata() ~= strata then bar:SetFrameStrata(strata) end
    if bar:GetFrameLevel() ~= level then bar:SetFrameLevel(level) end
    bar:Show()

    local hasResult = UpdateResultText(bar, restock)
    local hadFallback = bar.resultFallback
    bar.resultFallback = hasResult and not LayoutResult(bar, merchant, scale, left, bottom, right, top, x, y, width, above, offset)
    if not hasResult or bar.resultFallback then bar.result:Hide() end
    if hadFallback and not bar.resultFallback then
        HideTooltip(bar.settingsButton)
        HideTooltip(bar.settingsLink)
    end
end

local function Target(value)
    local target = tonumber(value)
    if target and target >= 1 and target <= 9999 and target % 1 == 0 then return target end
end

local function UpdatePrice(row, value)
    local entry, restock = row.entry, row.panel.restock
    local target = Target(value)
    local price, pack = entry.price, math.max(1, entry.pack or 1)
    if row.lastTarget == target and row.lastPrice == price and row.lastPack == pack then return end
    row.lastTarget, row.lastPrice, row.lastPack = target, price, pack
    local text, reason = NO_PRICE, nil
    if target then
        if target % pack ~= 0 then
            reason = restock:T("pack_price"):format(pack)
        elseif price == nil then
            reason = restock:T("unknown_price")
        else
            text = FormatMoney((target / pack) * price, 12)
        end
    end
    SetText(row.total, text)
    SetColor(row.total, text == NO_PRICE and SECONDARY or PRIMARY)
    SetText(row.reason, reason or "")
    SetColor(row.reason, target and target % pack ~= 0 and ERROR or SECONDARY)
    row.reason:SetShown(reason ~= nil)
    row.total:ClearAllPoints()
    row.total:SetPoint("RIGHT", row.remove, "LEFT", -GAP, reason and 12 or 0)
end

local function UpdateSaveState(panel)
    local dirty, invalid, needsVendor = false, false, false
    for id, value in pairs(panel.draft) do
        local target = Target(value)
        if not target then invalid = true end
        if not (panel.saved[id] or panel.catalog[id] or panel.copied[id] or panel.presetEntries[id]) then
            needsVendor = true
        end
        if target ~= panel.saved[id] then dirty = true end
    end
    for id in pairs(panel.saved) do
        if panel.draft[id] == nil then
            dirty = true
            break
        end
    end
    panel.save:SetDisabled(invalid or needsVendor or not dirty)
    local note = invalid and "invalid_target" or needsVendor and "vendor_required"
        or panel.presetNotice or (dirty and panel.copySource and "copied_note" or "price_note")
    SetText(panel.note, panel.restock:T(note))
    SetColor(panel.note, (invalid or needsVendor) and ERROR or SECONDARY)
end

local RenderRules, UpdateAddControls

local function PaintNativeDropdown(control, hovered)
    local chrome = control.restockNativeDropdown
    if not chrome then return end
    local disabled = control.gui2Disabled == true
    chrome.fill:SetAlpha(disabled and 0.55 or 1)
    local shade = hovered and not disabled and 1 or 0.82
    chrome.arrow:SetVertexColor(shade, shade, shade)
    chrome.arrow:SetAlpha(disabled and 0.45 or 1)
end

local function CreateNativeDropdownChrome(control)
    local gui = YUI.GUI2
    local fill = gui:CreateTexture(control, { layer = "BACKGROUND" })
    fill:SetAtlas("common-dropdown-textholder")
    fill:SetPoint("TOPLEFT", -7, 6)
    fill:SetPoint("BOTTOMRIGHT", 2, -7)
    local arrow = gui:CreateTexture(control, { layer = "ARTWORK" })
    arrow:SetAtlas("common-dropdown-a-button", true)
    arrow:SetPoint("RIGHT", -1, -2)
    control:HookScript("OnEnter", function(owner) PaintNativeDropdown(owner, true) end)
    control:HookScript("OnLeave", function(owner) PaintNativeDropdown(owner, false) end)
    return { fill = fill, arrow = arrow }
end

local function PaintEditorControl(control, native)
    local gui = YUI.GUI2
    local kind = control.restockSkinKind
    if kind == "dropdown" then
        control:SetMenuAppearance(native and "native" or nil)
        if native and not control.restockNativeDropdown then
            control.restockNativeDropdown = CreateNativeDropdownChrome(control)
        end
        control.bg:SetShown(not native)
        control.arrow:SetShown(not native)
        if control.SetTextInsets then control:SetTextInsets(native and 11 or 8, native and 29 or 24) end
        local dropdown = control.restockNativeDropdown
        if dropdown then
            dropdown.fill:SetShown(native)
            dropdown.arrow:SetShown(native)
            if native then PaintNativeDropdown(control, control:IsMouseOver()) end
        end
        return
    end

    local chrome = control.restockNative
    if native and not chrome then
        if kind == "action" or kind == "close" then
            chrome = gui:CreateButtonFrame(control, {
                template = kind == "close" and "UIPanelCloseButtonNoScripts" or "UIPanelButtonTemplate",
                onClick = control.restockClick,
            })
            if kind == "close" then
                chrome:SetSize(22, 22)
                chrome:SetPoint("CENTER")
            else
                chrome:SetAllPoints(control)
                CreateNativeButtonLabel(chrome, control.restockLabel)
                chrome:SetEnabled(not control.modern.gui2Disabled)
            end
        else
            chrome = gui:CreateFrame(control, { template = "InsetFrameTemplate", mouse = false })
            chrome:SetAllPoints(control)
            chrome:SetFrameLevel(math.max(0, control:GetFrameLevel() - 1))
        end
        control.restockNative = chrome
    end

    local modern = control.modern or control.bg or control.gui2Bg
    if modern then modern:SetShown(not native) end
    if chrome then chrome:SetShown(native) end
end

local function RegisterEditorControl(panel, control, kind)
    control.restockSkinKind = kind
    panel.skinControls[#panel.skinControls + 1] = control
    PaintEditorControl(control, panel.nativeApplied == true)
    return control
end

local function CreateEditorButton(panel, parent, options)
    local gui = YUI.GUI2
    local close = options.text == nil
    local owner = gui:CreateFrame(parent, { width = options.width, height = options.height, mouse = false })
    owner.restockClick, owner.restockLabel = options.onClick, options.text
    owner.modern = close and gui:CreateCloseButton(owner, options.onClick) or gui.Form:CreateButton(owner, options)
    owner.modern:SetAllPoints(owner)

    function owner:SetDisabled(disabled)
        self.modern:SetDisabled(disabled)
        if self.restockNative then self.restockNative:SetEnabled(not disabled) end
    end

    return RegisterEditorControl(panel, owner, close and "close" or "action")
end

local function SetEditorDropdownDisabled(panel, dropdown, disabled)
    dropdown:SetDisabled(disabled)
    if panel.nativeApplied then PaintNativeDropdown(dropdown, dropdown:IsMouseOver()) end
end

local function PaintEditorText(text, native)
    local gui = YUI.GUI2
    if native then
        local font = _G.GameFontNormal
        gui:ApplyFontAppearance(text, {
            font = font and font:GetFont() or nil, size = text.restockNativeSize, outline = "shadow",
        })
    else
        text:SetFont(gui:GetFont("font.family.body"), gui:GetMetric(text.restockSizeKey, 13))
        text:SetShadowColor(0, 0, 0, 0.6)
        text:SetShadowOffset(1, -1)
    end
    if text.restockHeadingKey then
        local color = native and _G.NORMAL_FONT_COLOR
        if color then
            text.gui2ColorKey, text.gui2ColorFallback = nil, nil
            text:SetTextColor(color.r, color.g, color.b, 1)
        else gui:SetTextColorKey(text, text.restockHeadingKey) end
    end
end

local function RegisterEditorText(panel, text, sizeKey, nativeSize, headingKey)
    text.restockSizeKey, text.restockNativeSize, text.restockHeadingKey = sizeKey, nativeSize, headingKey
    panel.skinText[#panel.skinText + 1] = text
    if panel.nativeApplied then PaintEditorText(text, true) end
end

local function AnchorRegion(region, owner, point, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, owner, point, x, y)
end

local function ResizeRuleRow(row, width)
    row:SetWidth(width)
    local priceLeft = row.panel.nativeApplied and (TARGET_X + row.input:GetWidth() + GAP) or PRICE_X
    local priceWidth = width - priceLeft - row.remove:GetWidth() - GAP
    row.total:SetWidth(priceWidth)
    row.reason:SetWidth(priceWidth)
end

local function MakeNativeSections(panel)
    local gui = YUI.GUI2
    local well = gui:CreateTexture(panel, { layer = "BACKGROUND" })
    well:SetColorTexture(0.09, 0.065, 0.05, 0.86)
    well:SetPoint("TOPLEFT", panel, "TOPLEFT", NATIVE_INSET, -NATIVE_LIST_TOP)
    well:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -NATIVE_INSET, NATIVE_LIST_BOTTOM)

    local function Divider(origin, y, xInset)
        local left, right = origin .. "LEFT", origin .. "RIGHT"
        local line = gui:CreateTexture(panel, { layer = "BORDER" })
        line:SetHeight(1)
        line:SetPoint(left, panel, left, xInset, y)
        line:SetPoint(right, panel, right, -xInset, y)
        line:SetColorTexture(NATIVE_FIELD_BORDER[1], NATIVE_FIELD_BORDER[2], NATIVE_FIELD_BORDER[3], 0.58)
        return line
    end

    return { well,
        Divider("TOP", -48, NATIVE_INSET),
        Divider("TOP", -(NATIVE_LIST_TOP + NATIVE_LIST_HEADER - 4), NATIVE_INSET + 9),
        Divider("BOTTOM", 54, NATIVE_INSET),
    }
end

local function LayoutEditor(panel, native)
    local inset = native and NATIVE_INSET or INSET
    local scrollLeft = native and inset + 10 or inset
    local scrollRight = inset + (native and 18 or 15)
    local scrollWidth = PANEL_WIDTH - scrollLeft - scrollRight
    local headerY = native and -(NATIVE_LIST_TOP + 9) or -42
    AnchorRegion(panel.title, panel, "TOPLEFT", inset, native and -19 or -12)
    AnchorRegion(panel.close, panel, "TOPRIGHT", -inset, native and -19 or -12)
    panel.copy:SetWidth(native and 176 or 205)
    panel.title:SetPoint("RIGHT", panel.preset, "LEFT", -GAP, 0)
    AnchorRegion(panel.itemHeading, panel, "TOPLEFT", scrollLeft, headerY)
    panel.targetHeading:ClearAllPoints()
    if native then
        panel.targetHeading:SetPoint("TOP", panel, "TOPLEFT", scrollLeft + TARGET_X + 31.5, headerY)
    else
        panel.targetHeading:SetPoint("TOPLEFT", panel, "TOPLEFT", scrollLeft + TARGET_X, headerY)
    end
    AnchorRegion(panel.priceHeading, panel, "TOPRIGHT", native and -(scrollRight + 58 + GAP) or -inset - 80, headerY)
    AnchorRegion(panel.scroll, panel, "TOPLEFT", scrollLeft, native and -(NATIVE_LIST_TOP + NATIVE_LIST_HEADER) or -59)
    panel.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -scrollRight,
        native and NATIVE_LIST_BOTTOM + NATIVE_LIST_PADDING or 113)
    panel.scroll.child:SetWidth(scrollWidth)
    for _, row in ipairs(panel.rows) do ResizeRuleRow(row, scrollWidth) end

    local addLabelWidth = TextWidth(panel.addLabel) + (native and 12 or GAP)
    local addY = native and 70 or 61
    AnchorRegion(panel.vendorRequired, panel, "BOTTOMRIGHT", -inset, native and 101 or 92)
    AnchorRegion(panel.select, panel, "BOTTOMLEFT", inset + addLabelWidth, addY)
    panel.select:SetWidth(PANEL_WIDTH - inset * 2 - panel.add:GetWidth() - (native and 12 or 8) - addLabelWidth)
    panel.addLabel:ClearAllPoints()
    panel.addLabel:SetPoint("LEFT", panel.select, "LEFT", -addLabelWidth, 0)
    AnchorRegion(panel.add, panel, "BOTTOMRIGHT", -inset, addY)
    AnchorRegion(panel.note, panel, "BOTTOMLEFT", inset, native and 20 or 15)
    panel.note:SetWidth(PANEL_WIDTH - inset * 2 - panel.save:GetWidth() - (native and 16 or 9))
    AnchorRegion(panel.save, panel, "BOTTOMRIGHT", -inset, native and 16 or 10)

    if native and not panel.nativeSections then panel.nativeSections = MakeNativeSections(panel) end
    for _, section in ipairs(panel.nativeSections or {}) do section:SetShown(native) end
end

local function ApplyEditorSkin(panel, context)
    local native = context.source == "native"
    local relayout = panel.nativeApplied ~= native
    panel.nativeApplied = native
    for _, control in ipairs(panel.skinControls) do PaintEditorControl(control, native) end
    for _, text in ipairs(panel.skinText) do PaintEditorText(text, native) end
    if relayout then LayoutEditor(panel, native) end
end

local function SetEditorSkin(panel, native)
    if panel.nativeRequested == native then return end
    panel.nativeRequested = native
    local appearance = YUI.GUI2.WindowAppearance
    if appearance then appearance:Refresh(panel) end
end

local function ResetRuleInputFocus(input)
    if input:HasFocus() then
        input:ClearFocus()
    else
        input:HighlightText(0, 0)
    end
end

local function CreateRuleRow(panel)
    local gui = YUI.GUI2
    local row = gui:CreateFrame(panel.scroll.child, { height = ROW_HEIGHT, width = panel.scroll.child:GetWidth() })
    row.panel = panel
    ruleIconRecipe = ruleIconRecipe or gui.IconSkins:Resolve({
        skinId = "minimal-rounded",
        skinOptions = { ["minimal-rounded"] = { border = "contour", shadow = true, zoom = 0.03 } },
    })
    local recipe = ruleIconRecipe
    row.icon = gui:CreateIconSlot(row, {
        size = RULE_ICON_SIZE, variant = "bare", shape = recipe.shape, border = recipe.border,
        zoom = recipe.zoom, fallbackIcon = FALLBACK_ICON, animate = false,
    })
    local iconWidth, iconHeight = gui:GetIconAppearanceSize(RULE_ICON_SIZE, recipe.shape)
    row.iconShadow = gui:CreateShapeShadow(row.icon)
    gui:ApplyShapeShadow(row.iconShadow, { enabled = recipe.shadow, shape = recipe.shape, color = recipe.shadowColor }, {
        anchor = row.icon, width = iconWidth, height = iconHeight, allowLayout = true,
    })
    row.icon:SetPoint("LEFT")
    row.name = gui:CreateText(row, "", "font.size.md", PRIMARY, "LEFT")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", GAP, 0)
    row.name:SetWidth(TARGET_X - RULE_ICON_SIZE - GAP * 2)
    row.name:SetWordWrap(false)
    row.name:SetMaxLines(1)
    RegisterEditorText(panel, row.name, "font.size.md", 14)
    local itemHover = gui:CreateFrame(row, { width = TARGET_X - GAP, height = ROW_HEIGHT, mouse = true })
    itemHover:SetPoint("LEFT")
    itemHover:SetScript("OnEnter", function(owner)
        if row.entry and TextWidth(row.name) > row.name:GetWidth() then
            ShowTooltip(owner, row.entry.name)
        end
    end)
    itemHover:SetScript("OnLeave", HideTooltip)
    itemHover:SetScript("OnHide", HideTooltip)

    row.input = gui.Form:CreateEditBox(row, {
        width = 63, height = 26, animate = false,
        onChange = function(_, value)
            if not row.entry then return end
            panel.draft[row.entry.id] = value
            panel.presetNotice = nil
            UpdatePrice(row, value)
            UpdateSaveState(panel)
        end,
    })
    row.input:SetPoint("LEFT", row, "LEFT", TARGET_X, 0)
    row.input:SetNumeric(true)
    row.input:SetMaxLetters(4)
    row.input:SetScript("OnEscapePressed", row.input.ClearFocus)
    row.input:SetScript("OnEnterPressed", row.input.ClearFocus)
    row.input:HookScript("OnEditFocusLost", function(input) input:HighlightText(0, 0) end)
    RegisterEditorControl(panel, row.input, "input")

    row.remove = CreateEditorButton(panel, row, {
        text = panel.restock:T("remove"), width = 58, height = 24, fontSizeKey = "font.size.sm",
        tone = "default", animate = false,
        onClick = function(_, button)
            if button ~= "LeftButton" or not row.entry then return end
            local id = row.entry.id
            panel.draft[id] = nil
            panel.presetEntries[id] = nil
            panel.presetNotice = nil
            RenderRules(panel)
            UpdateAddControls(panel)
        end,
    })
    row.remove:SetPoint("RIGHT")
    row.total = gui:CreateText(row, NO_PRICE, "font.size.sm", SECONDARY, "RIGHT")
    row.total:SetWordWrap(false)
    RegisterEditorText(panel, row.total, "font.size.sm", 13)
    row.reason = gui:CreateText(row, "", "font.size.sm", SECONDARY, "RIGHT")
    row.reason:SetPoint("TOPRIGHT", row.total, "BOTTOMRIGHT", 0, -1)
    row.reason:SetWordWrap(true)
    row.reason:SetMaxLines(2)
    RegisterEditorText(panel, row.reason, "font.size.sm", 12)
    ResizeRuleRow(row, row:GetWidth())
    return row
end

RenderRules = function(panel, focusID)
    local ids = {}
    for id in pairs(panel.draft) do ids[#ids + 1] = id end
    table.sort(ids)
    local focusIndex
    for i, id in ipairs(ids) do
        local row = panel.rows[i]
        if not row then
            row = CreateRuleRow(panel)
            row:SetPoint("TOPLEFT", panel.scroll.child, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
            panel.rows[i] = row
        end
        local entry = panel.catalog[id] or panel.copied[id] or panel.entries[id] or panel.added[id] or panel.presetEntries[id]
        if not row.entry or row.entry.id ~= id then
            ResetRuleInputFocus(row.input)
            row.lastTarget, row.lastPrice, row.lastPack = nil, nil, nil
        end
        row.entry = entry
        SetText(row.name, entry.name or tostring(id))
        row.input:SetValue(panel.draft[id], true)
        if row.iconSource ~= entry.icon then
            row.icon:SetIcon(entry.icon)
            row.iconSource = entry.icon
        end
        UpdatePrice(row, panel.draft[id])
        row:Show()
        if focusID == id then focusIndex = i end
    end
    for i = #ids + 1, #panel.rows do
        local row = panel.rows[i]
        ResetRuleInputFocus(row.input)
        row.entry = nil
        row:Hide()
    end
    panel.empty:SetShown(#ids == 0)
    local contentHeight = #ids * ROW_HEIGHT
    local height = PANEL_HEIGHT
    if panel.nativeApplied then
        height = NATIVE_LIST_TOP + NATIVE_LIST_HEADER + NATIVE_LIST_BOTTOM + NATIVE_LIST_PADDING + ROW_HEIGHT * VISIBLE_ROWS
    end
    if panel:GetHeight() ~= height then
        panel:SetHeight(height)
    end
    YUI.GUI2:FitScrollContent(panel.scroll, contentHeight)
    UpdateSaveState(panel)

    if focusIndex then
        local viewport = panel.scroll:GetHeight()
        local scrollY = panel.scroll:GetVerticalScroll()
        local rowTop, rowBottom = (focusIndex - 1) * ROW_HEIGHT, focusIndex * ROW_HEIGHT
        if rowTop < scrollY or rowBottom > scrollY + viewport then
            panel.scroll:SetVerticalScroll(math.min(rowTop, math.max(0, contentHeight - viewport)))
        end
        local input = panel.rows[focusIndex].input
        input:SetFocus()
        input:HighlightText()
    end
end

local function CloseCatalog(panel)
    local gui = YUI.GUI2
    if gui.DropdownFrame and gui.DropdownFrame.anchor == panel.select then gui:CloseDropdown(false) end
end

UpdateAddControls = function(panel)
    local id = panel.select:GetValue()
    if id and (not panel.catalog[id] or panel.draft[id] ~= nil) then
        panel.select:SetValue(nil, true)
        id = nil
    end
    local hasNewItem = false
    for itemID in pairs(panel.catalog) do
        if panel.draft[itemID] == nil then
            hasNewItem = true
            break
        end
    end
    SetEditorDropdownDisabled(panel, panel.select, not hasNewItem)
    panel.add:SetDisabled(not id)
    panel.vendorRequired:SetShown(not panel.merchant)
end

local function UpdateEditorModel(panel, merchant, entries)
    if panel.merchant ~= merchant then
        CloseCatalog(panel)
        panel.select:SetValue(nil, true)
    end
    panel.merchant = merchant
    for _, entry in ipairs(entries) do panel.entries[entry.id] = entry end
    wipe(panel.catalog)
    wipe(panel.catalogOrder)
    if merchant then
        for _, entry in ipairs(panel.restock:GetCatalog()) do
            panel.catalog[entry.id] = entry
            panel.catalogOrder[#panel.catalogOrder + 1] = entry
            if panel.added[entry.id] then panel.added[entry.id] = entry end
        end
    end
    UpdateAddControls(panel)
end

local function CreateEditor(restock, native)
    local gui = YUI.GUI2
    local appearance = gui.WindowAppearance
    local panel = appearance and gui:CreateFrame(UIParent, { width = PANEL_WIDTH, height = PANEL_HEIGHT }) or gui:CreatePanel(UIParent, {
        width = PANEL_WIDTH, height = PANEL_HEIGHT,
        surface = "color.surface.popup", border = "color.popup.border", shadow = true,
    })
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    panel.rows, panel.catalog, panel.catalogOrder = {}, {}, {}
    panel.skinControls, panel.skinText, panel.nativeRequested = {}, {}, native

    panel.title = gui:CreateText(panel, restock:T("title"), "font.size.lg", "color.text.heading", "LEFT")
    panel.title:SetWordWrap(false)
    panel.title:SetMaxLines(1)
    RegisterEditorText(panel, panel.title, "font.size.lg", 17, "color.text.heading")
    panel.close = CreateEditorButton(panel, panel, { width = 16, height = 16, onClick = function() panel:Hide() end })
    gui:EnableEscapeClose(panel)

    panel.copy = gui.Form:CreateDropdown(panel, {
        width = 205, height = 26, animate = false,
        searchable = function() return panel.copyOptions and #panel.copyOptions > 0 end,
        placeholder = restock:T("copy_character"), tooltip = restock:T("copy_hint"),
        options = function()
            if panel.copyOptions and #panel.copyOptions > 0 then return panel.copyOptions end
            return { { value = "", text = restock:T("copy_empty"), disabled = true } }
        end,
        onChange = function(dropdown, guid)
            if not guid or guid == "" or not panel.draft then return end
            dropdown:SetValue(nil, true)
            local entries = panel.restock:GetCopyEntries(guid)
            if #entries == 0 then return end
            wipe(panel.draft)
            wipe(panel.added)
            wipe(panel.copied)
            wipe(panel.presetEntries)
            panel.presetNotice = nil
            for _, entry in ipairs(entries) do
                panel.draft[entry.id], panel.copied[entry.id] = entry.target, entry
            end
            panel.copySource = guid
            panel.scroll:SetVerticalScroll(0)
            RenderRules(panel)
            UpdateAddControls(panel)
        end,
    })
    panel.copy:SetPoint("RIGHT", panel.close, "LEFT", -GAP, 0)
    RegisterEditorControl(panel, panel.copy, "dropdown")

    panel.preset = CreateEditorButton(panel, panel, {
        text = restock:T("class_preset"), width = 90, height = 24, tone = "default", animate = false,
        onClick = function(_, button)
            if button ~= "LeftButton" or not panel.draft then return end
            local entries = panel.restock:GetClassPreset()
            if #entries == 0 then
                panel.presetNotice = "preset_unavailable"
                UpdateSaveState(panel)
                return
            end
            local changed = false
            for _, entry in ipairs(entries) do
                if Target(panel.draft[entry.id]) ~= entry.target then
                    panel.draft[entry.id], panel.presetEntries[entry.id] = entry.target, entry
                    changed = true
                end
            end
            if changed then
                panel.presetNotice = "preset_applied"
                RenderRules(panel)
                UpdateAddControls(panel)
            end
        end,
    })
    panel.preset:SetPoint("RIGHT", panel.copy, "LEFT", -GAP, 0)

    panel.itemHeading = gui:CreateText(panel, restock:T("item"), "font.size.sm", SECONDARY)
    panel.targetHeading = gui:CreateText(panel, restock:T("target"), "font.size.sm", SECONDARY)
    panel.priceHeading = gui:CreateText(panel, restock:T("total"), "font.size.sm", SECONDARY)
    for _, heading in ipairs({ panel.itemHeading, panel.targetHeading, panel.priceHeading }) do
        RegisterEditorText(panel, heading, "font.size.sm", 13, SECONDARY)
    end

    local scrollWidth = PANEL_WIDTH - INSET * 2 - 15
    panel.scroll = gui:CreateScrollFrame(panel, {
        width = scrollWidth, childWidth = scrollWidth, mouseWheel = true, autoHide = true,
    })
    panel.empty = gui:CreateText(panel, restock:T("empty"), "font.size.md", SECONDARY)
    panel.empty:SetPoint("CENTER", panel.scroll, "CENTER")
    RegisterEditorText(panel, panel.empty, "font.size.md", 14)

    panel.addLabel = gui:CreateText(panel, restock:T("add_label"), "font.size.sm", SECONDARY)
    RegisterEditorText(panel, panel.addLabel, "font.size.sm", 14)
    panel.vendorRequired = gui:CreateText(panel, restock:T("vendor_required"), "font.size.sm", SECONDARY)
    RegisterEditorText(panel, panel.vendorRequired, "font.size.sm", 13)
    panel.select = gui.Form:CreateDropdown(panel, {
        height = 26, animate = false,
        placeholder = restock:T("select"),
        searchable = true, searchPlaceholder = restock:T("select"),
        options = function()
            local options = {}
            for _, entry in ipairs(panel.catalogOrder) do
                if panel.draft and panel.draft[entry.id] == nil then
                    options[#options + 1] = {
                        value = entry.id, text = entry.name or tostring(entry.id),
                        icon = entry.icon, iconSize = 20, texCoords = ITEM_OPTION_CROP,
                    }
                end
            end
            return options
        end,
        onChange = function() if panel.draft then UpdateAddControls(panel) end end,
    })
    RegisterEditorControl(panel, panel.select, "dropdown")
    panel.add = CreateEditorButton(panel, panel, {
        text = restock:T("add"), width = 70, height = 26, tone = "default", animate = false,
        onClick = function(_, button)
            if button ~= "LeftButton" or not panel.restock:GetMerchant() then return end
            local id = panel.select:GetValue()
            local entry = id and panel.catalog[id]
            if not entry or panel.draft[id] ~= nil then return end
            panel.added[id] = entry
            panel.draft[id] = entry.pack or 1
            panel.presetNotice = nil
            panel.select:SetValue(nil, true)
            RenderRules(panel, id)
            UpdateAddControls(panel)
        end,
    })

    panel.note = gui:CreateText(panel, "", "font.size.sm", SECONDARY, "LEFT")
    panel.note:SetWordWrap(true)
    RegisterEditorText(panel, panel.note, "font.size.sm", 13)
    panel.save = CreateEditorButton(panel, panel, {
        text = restock:T("save"), width = 101, height = 26, animate = false,
        onClick = function(_, button)
            if button ~= "LeftButton" then return end
            local draft = {}
            for id, value in pairs(panel.draft) do
                local targetValue = Target(value)
                if not targetValue then return end
                draft[id] = targetValue
            end
            local model = panel.restock
            if model:SaveRules(draft, panel.configIdentity, panel.copySource, next(panel.presetEntries) ~= nil) == true then
                if panel.restock == model then
                    panel.saved = draft
                    panel.copySource = nil
                    wipe(panel.copied)
                    wipe(panel.presetEntries)
                    panel.presetNotice = nil
                    UpdateSaveState(panel)
                end
                View:Refresh(model)
            end
        end,
    })
    panel:SetScript("OnHide", function()
        CloseCatalog(panel)
        if gui.DropdownFrame and gui.DropdownFrame.anchor == panel.copy then gui:CloseDropdown(false) end
        for _, row in ipairs(panel.rows) do ResetRuleInputFocus(row.input) end
        panel.restock, panel.merchant, panel.fromMerchant = nil, nil, nil
        panel.anchor = nil
        panel.saved, panel.draft, panel.entries, panel.added = nil, nil, nil, nil
        panel.copySource, panel.copied, panel.copyOptions = nil, nil, nil
        panel.presetEntries, panel.presetNotice = nil, nil
        wipe(panel.catalog)
        wipe(panel.catalogOrder)
    end)
    LayoutEditor(panel, false)
    if appearance then
        appearance:Register(panel, {
            themeProvider = function() return panel.nativeRequested and "native" or "dark" end,
            blizzardWindow = "merchant", role = "restock", noTopBar = true,
            nativeLayout = "Dialog", nativeBorderOverflow = true, onRefresh = ApplyEditorSkin,
        })
    end
    return panel
end

local function SetEditorPoint(panel, point, anchor, relativePoint, x, y)
    local oldPoint, oldAnchor, oldRelative, oldX, oldY = panel:GetPoint(1)
    if point == oldPoint and anchor == oldAnchor and relativePoint == oldRelative and x == oldX and y == oldY then return end
    panel:ClearAllPoints()
    panel:SetPoint(point, anchor, relativePoint, x, y)
end

local function PlaceEditor(panel, anchor, merchant)
    local scale = UIParent:GetEffectiveScale()
    local left, bottom, right, top = Bounds(anchor, scale)
    if not left then
        SetEditorPoint(panel, "CENTER", UIParent, "CENTER", 0, 0)
        return
    end
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    if not merchant then
        if right + GAP + PANEL_WIDTH <= screenWidth then
            SetEditorPoint(panel, "LEFT", anchor, "RIGHT", GAP, 0)
        elseif left - GAP >= PANEL_WIDTH then
            SetEditorPoint(panel, "RIGHT", anchor, "LEFT", -GAP, 0)
        else
            SetEditorPoint(panel, "CENTER", UIParent, "CENTER", 0, 0)
        end
        return
    end

    local x = math.max(0, math.min(right - PANEL_WIDTH, screenWidth - PANEL_WIDTH))
    local height = panel:GetHeight()
    local y = bottom - GAP
    local filterLeft, filterBottom, filterRight, filterTop = GetFilterBounds(merchant, scale)
    local nearFilter = filterLeft and x < filterRight and x + PANEL_WIDTH > filterLeft
    if nearFilter and y > filterBottom and y - height < filterTop then y = filterBottom - GAP end
    if y < height and top + GAP + height <= screenHeight then
        y = top + GAP + height
    end
    y = math.max(height, math.min(screenHeight, y))
    if nearFilter and y - height < filterTop and y > filterBottom then
        if filterBottom - GAP >= height then
            y = filterBottom - GAP
        elseif filterTop + GAP + height <= screenHeight then
            y = filterTop + GAP + height
        elseif filterRight + GAP + PANEL_WIDTH <= screenWidth then
            x = filterRight + GAP
        elseif filterLeft - GAP >= PANEL_WIDTH then
            x = filterLeft - GAP - PANEL_WIDTH
        end
    end
    SetEditorPoint(panel, "TOPLEFT", anchor, "TOPLEFT", x - left, y - top)
end

function View:Refresh(restock)
    local merchant = restock:GetMerchant()
    local native = merchant ~= nil and restock:IsNativeAppearance(merchant) == true
    if merchant and YUI.GUI2 and UIParent then
        self.bar = self.bar or CreateBar()
        UpdateBar(self.bar, restock, merchant, native)
    elseif self.bar then
        HideBar(self.bar)
    end

    local panel = self.panel
    if not panel or not panel:IsShown() or panel.restock ~= restock then return end
    if panel.configIdentity ~= restock:GetConfigIdentity() or (panel.fromMerchant and not merchant) then
        panel:Hide()
        return
    end
    SetEditorSkin(panel, panel.fromMerchant and native or false)
    UpdateEditorModel(panel, merchant, restock:GetEntries(false))
    RenderRules(panel)
    if panel.fromMerchant then
        local anchor = panel.anchor
        if anchor == self.bar and not anchor:IsShown() then anchor = merchant end
        PlaceEditor(panel, anchor, merchant)
    end
end

function View:Open(restock, anchor, itemID)
    if not YUI.GUI2 or not UIParent then return end
    local merchant = restock:GetMerchant()
    local fromMerchant = anchor ~= nil and (anchor == self.bar or anchor == merchant)
    if fromMerchant and not merchant then return end
    local native = fromMerchant and restock:IsNativeAppearance(merchant) == true
    local panel = self.panel or CreateEditor(restock, native)
    self.panel = panel
    if panel:IsShown() and (panel.restock ~= restock or panel.configIdentity ~= restock:GetConfigIdentity()) then
        panel:Hide()
    end

    local entries = restock:GetEntries(false)
    if not panel:IsShown() then
        panel.restock = restock
        panel.configIdentity = restock:GetConfigIdentity()
        panel.saved, panel.draft, panel.entries, panel.added = {}, {}, {}, {}
        panel.copied, panel.copyOptions = {}, {}
        panel.presetEntries = {}
        local classNames = _G.LOCALIZED_CLASS_NAMES_MALE or {}
        for _, source in ipairs(restock:GetCopySources()) do
            local class = source.class and classNames[source.class]
            local text = class and (source.name .. " · " .. class) or source.name
            panel.copyOptions[#panel.copyOptions + 1] = { value = source.guid, text = text }
        end
        for _, entry in ipairs(entries) do
            panel.saved[entry.id], panel.draft[entry.id] = entry.target, entry.target
        end
        panel.select:SetValue(nil, true)
        panel.scroll:SetVerticalScroll(0)
    end
    panel.fromMerchant = fromMerchant
    panel.anchor = anchor
    SetEditorSkin(panel, native)
    if itemID and panel.draft[itemID] == nil and panel.saved[itemID] then
        panel.draft[itemID] = panel.saved[itemID]
    end
    UpdateEditorModel(panel, merchant, entries)
    panel:Show()
    RenderRules(panel, itemID)
    PlaceEditor(panel, anchor, fromMerchant and merchant or nil)
end

function View:Hide()
    if self.bar then HideBar(self.bar) end
    if self.panel then self.panel:Hide() end
end
