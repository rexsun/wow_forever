local _, addonTable = ...
local YUI = _G.YUI or addonTable
local Security = YUI and YUI.API and YUI.API.Security
if not (YUI and YUI.IsForever and Security and YUI.Components) then return end

local Skin = {}
YUI._MouseEnhancementTooltipSkin = Skin

local config = {
    background = { 0.105, 0.083, 0.085, 0.985 },
    compareBackground = { 0.15, 0.12, 0.13 },
    closeInk = { 0.97, 0.94, 0.98 },
    closeSize = 22,
    closeInset = 7,
    closeTop = 5,
    footerBackground = { 0.25, 0.20, 0.23, 0.24 },
    neutral = { 0.67, 0.45, 0.30 },
    spell = { 0.38, 0.71, 0.83 },
    object = { 0.78, 0.63, 0.33 },
    unit = { 0.62, 0.55, 0.43 },
    player = { 0.39, 0.63, 0.87 },
    quality = {
        [2] = { 0.35, 0.79, 0.27 },
        [3] = { 0.32, 0.65, 1 },
        [4] = { 0.79, 0.39, 1 },
        [5] = { 1, 0.56, 0.24 },
    },
    headerHeight = 46,
    plainHeaderHeight = 24,
    headerInset = 10,
    itemHeaderPadding = 7,
    itemHeaderGap = 2,
    itemHeaderBottomPadding = 4,
    pricePadding = 10,
    sectionGap = 6,
    priceRule = { 1, 1, 1 },
    footerPadding = 5,
    footerGutter = 1,
    cardInset = 2,
    iconSize = 32,
    equipmentIconSize = 36,
    equipmentStatRows = 4,
    equipmentStatsEm = 17,
    equipmentParagraphMinEm = 18,
    equipmentParagraphMaxEm = 19,
    equipmentSingleLineEm = 26,
    equipmentLineAllowance = 14,
    itemMetadataFontSize = 11,
    spellRankFontSize = 13,
    itemLevelFontSize = 16,
    progressHeight = 2,
}
local names = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "BuffFrameTooltip", "LootHistoryExtraTooltip" }
local basicNames = { SettingsTooltip = true, QuickKeybindTooltip = true, EmbeddedItemTooltip = true }
local targets, views = {}, setmetatable({}, { __mode = "k" })
local enabled, statsEnabled, installed = false, false, false
local rendered, basicRendered, fallbacks, failures = 0, 0, 0, 0
local bagOwner, comparisonDraws, comparisonMerges = nil, 0, 0
local dataTypes, lineTypes, spacer, headerPadding, tallHeaderPadding, metadataPadding, ribbonTexture
local canMoveAppearance
local transparent, footerTint
local gradientColors = {}
local maxNativeLines, maxObjectives = 80, 4
local wrappedSpacing = 2
local lastUseLayout
local isSecret = Security.IsSecretValue
local squareSides = { "TOP", "BOTTOM", "LEFT", "RIGHT" }
local snapTexture = { snapToPixelGrid = true }

local function Invoke(object, method, ...)
    local accessor = object[method]
    if type(accessor) == "function" then return accessor(object, ...) end
end

local function Call(object, method, ...)
    if isSecret(object) or object == nil then return false end
    return pcall(Invoke, object, method, ...)
end

local function Read(object, method, ...)
    local ok, result = Call(object, method, ...)
    if ok and not isSecret(result) then return result end
end

local function Public(value, kind)
    return not isSecret(value) and type(value) == kind
end

local function PublicTable(value)
    return Public(value, "table") and Security.CanAccessTable(value)
end

local function CanUse(tooltip)
    return Read(tooltip, "IsForbidden") == false and Read(tooltip, "IsProtected") == false
end

local function GetView(tooltip)
    local view = views[tooltip]
    if not view then
        view = { bars = {}, objectives = 0, edges = {}, originalText = {}, writtenText = {},
            hiddenText = {}, headerLabels = {}, expectedHeaderText = {}, spacedText = {} }
        views[tooltip] = view
    end
    return view
end

local function NativeBackdrop(tooltip)
    local embedded, nineSlice = tooltip.IsEmbedded, tooltip.NineSlice
    if not isSecret(embedded) and not embedded and not isSecret(nineSlice) then return nineSlice end
end

local function FontMetrics(font)
    if isSecret(font) or font == nil then return end
    local ok, path, size, flags = pcall(Invoke, font, "GetFont")
    if ok and Public(path, "string") and Public(size, "number") and not isSecret(flags)
        and (flags == nil or type(flags) == "string") then
        return path, size, flags or ""
    end
end

local function FontMatches(font, path, size, flags)
    local currentPath, currentSize, currentFlags = FontMetrics(font)
    return currentPath == path and currentSize == size and currentFlags == flags
end

local function Swatch(texture, rgb, alpha)
    texture:SetColorTexture(rgb[1], rgb[2], rgb[3], alpha)
end

local function InitTexture(tooltip, owner, key, layer, sublevel)
    local texture = owner[key]
    if not texture then
        texture = tooltip:CreateTexture(nil, layer, nil, sublevel)
        owner[key] = texture
    end
    texture:Hide()
    return texture
end

local function SetRoundTexture(texture, path, radius)
    local margin = 8
    texture:ClearTextureSlice()
    texture:SetScale(radius / margin)
    texture:SetTexture(path, "CLAMP", "CLAMP", "LINEAR")
    texture:SetTextureSliceMargins(margin, margin, margin, margin)
    texture:SetTextureSliceMode(_G.Enum.UITextureSliceMode.Stretched)
end

local function Snap(texture)
    local gui = YUI.GUI2
    if gui and gui.ApplyTexturePixelPolicy then gui:ApplyTexturePixelPolicy(texture, snapTexture) end
end

local function PixelSize(region)
    local gui = YUI.GUI2
    return gui and gui.GetPixelSize and gui:GetPixelSize(region, 1, 1) or 1
end

local function RoundRadiusPixels(radius, pixel)
    return math.max(2, math.min(16, math.floor(radius / pixel + 0.5)))
end

local function CreateSquareEdges(owner, edges, bounds)
    for index, side in ipairs(squareSides) do
        local edge = InitTexture(owner, edges, index, "BORDER", 0)
        Snap(edge)
        if index <= 2 then
            edge:SetPoint(side .. "LEFT", bounds, side .. "LEFT")
            edge:SetPoint(side .. "RIGHT", bounds, side .. "RIGHT")
        else
            -- The horizontal edges own the corner pixels.
            edge:SetPoint("TOP" .. side, edges[1], "BOTTOM" .. side)
            edge:SetPoint("BOTTOM" .. side, edges[2], "TOP" .. side)
        end
    end
end

local function SizeSquareEdges(edges, pixel)
    for i = 1, 2 do edges[i]:SetHeight(pixel) end
    for i = 3, 4 do edges[i]:SetWidth(pixel) end
end

local function UpdateCorners(tooltip, view, accent)
    local gui = YUI.GUI2
    local radius = gui and gui.GetThemeCornerRadius and gui:GetThemeCornerRadius("panel") or 0
    local pixel = PixelSize(tooltip)
    if view.cornerRadius ~= radius or view.cornerPixel ~= pixel then
        view.rounded = false
        local fill = view.background
        local root = radius > 0 and gui.GetCornerRoot and gui:GetCornerRoot()
        if root and gui.ApplyControlSlice and _G.Enum.UITextureSliceMode and fill.ClearTextureSlice
            and tooltip.CreateMaskTexture then
            local edge = InitTexture(tooltip, view, "roundedEdge", "BORDER", 1)
            edge:SetAllPoints(fill)
            local radiusPixels = RoundRadiusPixels(radius, pixel)
            if gui:ApplyControlSlice(edge, "ring", radiusPixels, pixel) then
                Snap(edge)
                local path = root .. "mask-8-15.tga"
                local snappedRadius = radiusPixels * pixel
                SetRoundTexture(fill, path, snappedRadius)
                fill:SetVertexColor(config.background[1], config.background[2], config.background[3], config.background[4])
                local mask = view.cardMask
                if not mask then
                    mask = tooltip:CreateMaskTexture()
                    mask:SetAllPoints(fill)
                    view.header:AddMaskTexture(mask)
                    if view.ribbon then view.ribbon:AddMaskTexture(mask) end
                    if view.footerShade then view.footerShade:AddMaskTexture(mask) end
                    view.cardMask = mask
                end
                SetRoundTexture(mask, path, snappedRadius)
                view.rounded = true
            end
        end
        if not view.rounded then
            if fill.ClearTextureSlice then fill:ClearTextureSlice(); fill:SetScale(1); fill:SetVertexColor(1, 1, 1, 1) end
            Swatch(fill, config.background, config.background[4])
            if view.cardMask then
                view.cardMask:ClearTextureSlice()
                view.cardMask:SetScale(1)
                view.cardMask:SetTexture("Interface\\Buttons\\WHITE8x8", "CLAMP", "CLAMP", "LINEAR")
            end
        end
        Snap(fill)
        view.cornerRadius, view.cornerPixel = radius, pixel
    end
    if view.rounded then
        view.roundedEdge:SetVertexColor(accent[1], accent[2], accent[3], 0.76)
        view.roundedEdge:Show()
    else
        if view.roundedEdge then view.roundedEdge:Hide() end
        if view.edgePixel ~= pixel then
            view.edgePixel = pixel
            SizeSquareEdges(view.edges, pixel)
        end
    end
    for i = 1, #view.edges do
        local edge = view.edges[i]
        if view.rounded then edge:Hide()
        else
            Swatch(edge, accent, 0.76)
            edge:Show()
        end
    end
end

local function Style(tooltip, view, accent, plain)
    local nineSlice = NativeBackdrop(tooltip)
    if not nineSlice or (view.processingNineSlice and nineSlice ~= view.processingNineSlice)
        or Read(nineSlice, "IsShown") ~= true or Read(nineSlice, "GetAlpha") ~= 1 then return end

    if not view.artReady then
        local background = InitTexture(tooltip, view, "background", "BACKGROUND", -6)
        background:SetPoint("TOPLEFT", tooltip, "TOPLEFT", config.cardInset, 0)
        background:SetPoint("BOTTOMRIGHT", tooltip, "BOTTOMRIGHT", -config.cardInset, 0)
        Swatch(background, config.background, config.background[4])
        local header = InitTexture(tooltip, view, "header", "BACKGROUND", -5)
        header:SetPoint("TOPLEFT", background, "TOPLEFT")
        header:SetPoint("TOPRIGHT", background, "TOPRIGHT")
        header:SetHeight(config.headerHeight)
        if ribbonTexture then
            local ribbon = InitTexture(tooltip, view, "ribbon", "BACKGROUND", -4)
            ribbon:SetAllPoints(header)
            ribbon:SetTexture(ribbonTexture)
            ribbon:SetBlendMode("ADD")
        end
        CreateSquareEdges(tooltip, view.edges, background)
        view.artReady = true
    end

    view.nineSlice, view.artDrawn, view.activeAccent = nineSlice, true, accent
    nineSlice:SetAlpha(0)
    UpdateCorners(tooltip, view, accent)
    view.background:Show()
    view.headerHeight = plain and config.plainHeaderHeight or config.headerHeight
    view.drawnHeaderHeight = view.headerHeight
    view.header:SetHeight(view.headerHeight)
    view.header:SetColorTexture(1, 1, 1, 1)
    view.header:SetGradient("VERTICAL", transparent, gradientColors[accent])
    view.header:Show()
    if view.ribbon then
        view.ribbon:SetVertexColor(accent[1], accent[2], accent[3], 0.86)
        view.ribbon:Show()
    end
    return true
end

local function Hide(texture)
    if not texture then return true end
    return Call(texture, "Hide")
end

local closeTextures = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }

local function HeaderRightInset(view)
    return config.headerInset + (view.closeDrawn and config.closeSize + 2 or 0)
end

local function PaintCloseButton(view)
    local root = view.rounded and YUI.GUI2:GetCornerRoot()
    local hover, accent = view.closeHover, view.activeAccent
    if root then
        SetRoundTexture(hover, root .. "mask-8-15.tga", 5)
        hover:SetVertexColor(accent[1], accent[2], accent[3], 0.33)
    else
        hover:ClearTextureSlice()
        hover:SetScale(1)
        hover:SetVertexColor(1, 1, 1, 1)
        Swatch(hover, accent, 0.33)
    end
end

local function PositionCloseButton(button, tooltip, view)
    if Read(button, "GetNumPoints") ~= 1 then return end
    local ok, point, anchor, relativePoint, x, y = Call(button, "GetPoint", 1)
    local width, height = Read(button, "GetWidth"), Read(button, "GetHeight")
    if not ok or not Public(point, "string") or isSecret(anchor) or not Public(relativePoint, "string")
        or not Public(x, "number") or not Public(y, "number")
        or not Public(width, "number") or not Public(height, "number") then return end
    local original = view.closePosition
    original.button, original.point, original.anchor, original.relativePoint = button, point, anchor, relativePoint
    original.x, original.y, original.width, original.height = x, y, width, height
    view.closeDrawn = true
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", tooltip, "TOPRIGHT", -config.closeInset, -config.closeTop)
    button:SetSize(config.closeSize, config.closeSize)
    return true
end

local function RestoreCloseButton(tooltip, view)
    local original = view.closePosition
    local button = original.button
    if not button then return true end
    if not CanUse(button) then return false end
    local count = Read(button, "GetNumPoints")
    local width, height = Read(button, "GetWidth"), Read(button, "GetHeight")
    if count == nil or width == nil or height == nil then return false end
    if width == config.closeSize and height == config.closeSize
        and not Call(button, "SetSize", original.width, original.height) then return false end
    if count == 1 then
        local ok, point, anchor, relativePoint, x, y = Call(button, "GetPoint", 1)
        if not ok or isSecret(point) or isSecret(anchor) or isSecret(relativePoint) or isSecret(x) or isSecret(y) then return false end
        if point == "TOPRIGHT" and anchor == tooltip and relativePoint == "TOPRIGHT"
            and x == -config.closeInset and y == -config.closeTop then
            if not Call(button, "ClearAllPoints") then return false end
            count = 0
        end
    end
    if count == 0 and not Call(button, "SetPoint", original.point, original.anchor, original.relativePoint, original.x, original.y) then
        return false
    end
    original.button, original.anchor = nil, nil
    return true
end

local function CloseStroke(button, view, key, direction)
    if view[key] then return end
    local stroke = button:CreateLine(nil, "OVERLAY", nil, 6)
    view[key] = stroke
    stroke:Hide()
    stroke:SetStartPoint("CENTER", button, -4, -4 * direction)
    stroke:SetEndPoint("CENTER", button, 4, 4 * direction)
    stroke:SetThickness(1.7)
    Swatch(stroke, config.closeInk, 0.90)
end

local function StyleCloseButton(tooltip, view)
    if tooltip ~= _G.ItemRefTooltip or view.closeDrawn then return end
    local button = tooltip.CloseButton
    if Read(button, "IsShown") ~= true or not CanUse(button) or type(button.CreateLine) ~= "function" then return end
    if not view.closePosition then view.closePosition, view.closeOriginal = {}, {} end
    if not view.closeHover then
        local hover = InitTexture(button, view, "closeHover", "HIGHLIGHT", 5)
        hover:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
        hover:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    end
    CloseStroke(button, view, "closeStrokeUp", 1)
    CloseStroke(button, view, "closeStrokeDown", -1)
    PaintCloseButton(view)
    if not PositionCloseButton(button, tooltip, view) then return end
    for _, method in ipairs(closeTextures) do
        local texture = Read(button, method)
        local alpha = Read(texture, "GetAlpha")
        if Public(alpha, "number") and alpha > 0 and Call(texture, "SetAlpha", 0) then
            view.closeOriginal[texture] = alpha
        end
    end
    if next(view.closeOriginal) then
        view.closeHover:Show()
        view.closeStrokeUp:Show()
        view.closeStrokeDown:Show()
    else
        view.closeDrawn = not RestoreCloseButton(tooltip, view)
    end
end

local function ClearProcessing(view)
    view.data, view.processingInfo, view.processingNineSlice, view.itemInfo, view.levelRow = nil, nil, nil, nil, nil
    view.levelLabel, view.levelValue, view.levelDisplayed = nil, nil, nil
    view.canLayout, view.teachesSpell = nil, nil
    view.itemInfoRead = nil
    view.appearance, view.bindingIndex, view.appearanceSlot = nil, nil, nil
    view.appearancePending, view.appearanceRow = nil, nil
end

local function RestoreOwnedText(view, restoreText)
    local complete = true
    for font, original in pairs(view.originalText) do
        local restored = true
        if restoreText then
            local ok, current = Call(font, "GetText")
            restored = ok
            if ok and not isSecret(current) and current == view.writtenText[font] then
                restored = Call(font, "SetText", original)
            end
        end
        if restored then view.originalText[font], view.writtenText[font] = nil, nil
        else complete = false end
    end
    return complete
end

local function MinimumWidth(tooltip)
    local ok, width, forced = Call(tooltip, "GetMinimumWidth")
    if ok and Public(width, "number") and not isSecret(forced) then return width, forced end
end

local function RestoreMinimumWidth(tooltip, view)
    if not view.ownedMinimum then return true end
    local current, forced = MinimumWidth(tooltip)
    if not current then return false end
    -- The native builder may already have reset it, or another owner raised it.
    if not forced and math.abs(current - view.ownedMinimum) < 0.01
        and not Call(tooltip, "SetMinimumWidth", view.previousMinimum, false) then return false end
    view.ownedMinimum, view.previousMinimum = nil, nil
    return true
end

local function Clear(tooltip, restoreText)
    local view = views[tooltip]
    if not view then return true end
    if view.compareRequest then
        view.compareRequest, view.compareData = nil, nil
        comparisonMerges = comparisonMerges + 1
    end
    ClearProcessing(view)
    view.activeAccent = nil
    view.clearedPrimary, view.clearedProcessing = nil, nil
    local complete = true
    for font, alpha in pairs(view.hiddenText) do
        local current = Read(font, "GetAlpha")
        if current ~= nil and (current ~= 0 or Call(font, "SetAlpha", alpha)) then
            view.hiddenText[font], view.headerLabels[font], view.expectedHeaderText[font] = nil, nil, nil
        else complete = false end
    end
    for font, previous in pairs(view.spacedText) do
        local current = Read(font, "GetSpacing")
        if current ~= nil and (current ~= wrappedSpacing or Call(font, "SetSpacing", previous)) then view.spacedText[font] = nil
        else complete = false end
    end
    complete = RestoreMinimumWidth(tooltip, view) and complete
    complete = RestoreOwnedText(view, restoreText) and complete
    if view.stats then complete = RestoreOwnedText(view.stats, restoreText) and complete end
    if view.nineSlice then
        local alpha = Read(view.nineSlice, "GetAlpha")
        if alpha ~= nil and (alpha ~= 0 or Call(view.nineSlice, "SetAlpha", 1)) then view.nineSlice = nil
        else complete = false end
    end
    if view.compareArt then
        local alpha = Read(view.compareArt, "GetAlpha")
        if alpha ~= nil and (alpha ~= 0 or Call(view.compareArt, "SetAlpha", view.compareArtAlpha)) then
            view.compareArt, view.compareArtAlpha = nil, nil
        else complete = false end
    end
    if view.closeDrawn then
        local restored = Hide(view.closeHover)
        restored = Hide(view.closeStrokeUp) and restored
        restored = Hide(view.closeStrokeDown) and restored
        for texture, original in pairs(view.closeOriginal) do
            local alpha = Read(texture, "GetAlpha")
            if alpha ~= nil and (alpha ~= 0 or Call(texture, "SetAlpha", original)) then view.closeOriginal[texture] = nil
            else restored = false end
        end
        restored = RestoreCloseButton(tooltip, view) and restored
        view.closeDrawn = not restored
        complete = restored and complete
    end
    if view.artDrawn then
        local hidden = Hide(view.background)
        hidden = Hide(view.header) and hidden
        hidden = Hide(view.ribbon) and hidden
        hidden = Hide(view.headerRule) and hidden
        hidden = Hide(view.priceRule) and hidden
        hidden = Hide(view.footerRule) and hidden
        hidden = Hide(view.footerShade) and hidden
        hidden = Hide(view.roundedEdge) and hidden
        hidden = Hide(view.badgeNumber) and hidden
        hidden = Hide(view.badgeLabel) and hidden
        hidden = Hide(view.headerTitle) and hidden
        hidden = Hide(view.headerBinding) and hidden
        hidden = Hide(view.cosmeticTag) and hidden
        hidden = Hide(view.appearanceLabel) and hidden
        hidden = Hide(view.appearanceName) and hidden
        hidden = Hide(view.headerRank) and hidden
        hidden = Hide(view.compareFill) and hidden
        hidden = Hide(view.compareRim) and hidden
        hidden = Hide(view.compareLabel) and hidden
        if view.compareEdges then
            for i = 1, #view.compareEdges do hidden = Hide(view.compareEdges[i]) and hidden end
        end
        for i = 1, #view.edges do hidden = Hide(view.edges[i]) and hidden end
        view.artDrawn = not hidden
        complete = hidden and complete
    end
    view.footerRow, view.footerPreviousRow, view.footerVisible = nil, nil, nil
    view.pendingHeaderRule, view.refreshPlayerColors = nil, nil
    view.merchantTitle = nil
    view.useFont, view.useGap, view.otherMinimum = nil, nil, nil
    view.cosmeticAnchor = nil
    if view.levelFont then
        local path, size, flags = FontMetrics(view.levelFont)
        local restored = path ~= nil
        if path == view.fontPath and size == config.itemLevelFontSize and flags == view.fontFlags then
            if view.fontObject then
                restored = Call(view.levelFont, "SetFontObject", view.fontObject)
            else
                local ok, applied = Call(view.levelFont, "SetFont", view.fontPath, view.fontSize, view.fontFlags)
                restored = ok and not isSecret(applied) and applied ~= false
            end
        end
        if restored then view.levelFont, view.fontPath, view.fontSize, view.fontFlags, view.fontObject = nil, nil, nil, nil, nil
        else complete = false end
    end
    if view.iconDrawn then
        view.iconDrawn = not Hide(view.icon)
        complete = not view.iconDrawn and complete
    end
    for i = 1, #view.bars do
        local bar = view.bars[i]
        bar.anchor = nil
        if bar.drawn then
            local hidden = Hide(bar.track)
            hidden = Hide(bar.fill) and hidden
            bar.drawn = not hidden
            complete = hidden and complete
        end
    end
    view.objectives = 0
    view.cleanupPending = not complete
    return complete
end

function Skin.SetOwnedText(view, font, original, replacement)
    if not Security.SafeMethod("MouseEnhancement:tooltip-text", font, "SetText", replacement) then return false end
    view.originalText[font], view.writtenText[font] = original, replacement
    return true
end

local function NativeLines(lines)
    local teachesSpell
    for i = 1, maxNativeLines do
        local line = lines[i]
        if isSecret(line) then return end
        if line == nil then return i > 1 and lines or nil, teachesSpell end
        if not PublicTable(line) or isSecret(line.leftText) or isSecret(line.rightText) or isSecret(line.type) then return end
        if line.type and line.type == lineTypes.ItemSpellTriggerLearn then teachesSpell = true end
    end
    local nextLine = lines[maxNativeLines + 1]
    if not isSecret(nextLine) and nextLine == nil then return lines, teachesSpell end
end

local function WithoutColor(value)
    return value:match("^|c%x%x%x%x%x%x%x%x([^|]+)|r$") or value
end

local function SingleLeftLine(line)
    return line and Public(line.leftText, "string") and not line.rightText
        and not isSecret(line.wrapText) and not line.wrapText
end

-- Accept only the localized transmog block immediately preceding binding and slot.
-- Some clients put the line break inside TRANSMOGRIFIED instead of using two rows.
local function MatchAppearance(lines)
    local line = lines[2]
    if not line or line.type ~= lineTypes.None or line.rightText or not Public(line.leftText, "string")
        or not Public(_G.TRANSMOGRIFIED_HEADER, "string") or not Public(_G.TRANSMOGRIFY, "string") then return end
    local text, header = WithoutColor(line.leftText), _G.TRANSMOGRIFIED_HEADER
    local name, index
    if text == header then
        local nextLine = lines[3]
        if not nextLine or nextLine.type ~= lineTypes.None or nextLine.rightText
            or not Public(nextLine.leftText, "string") then return end
        name, index = WithoutColor(nextLine.leftText), 4
    elseif text:sub(1, #header + 1) == header .. "\n" then
        name, index = WithoutColor(text:sub(#header + 2)), 3
    else
        return
    end
    local binding = lines[index]
    if not SingleLeftLine(binding) or binding.type ~= lineTypes.ItemBinding
        or name == "" or name:find("[\r\n|]") then return end
    -- A uniqueness restriction may sit between the binding and the equipment slot.
    for i = index + 1, math.min(index + 3, #lines) do
        local slot = lines[i]
        if slot.type == lineTypes.EquipSlot and Public(slot.leftText, "string") and slot.leftText ~= "" then
            return name, index, slot
        end
        if slot.type ~= lineTypes.None or not SingleLeftLine(slot) then return end
    end
end

local function BlankRecipeRow(line)
    if not line or isSecret(line.leftText) or isSecret(line.rightText) then return false end
    if line.rightText and line.rightText ~= "" then return false end
    return not line.leftText or (type(line.leftText) == "string" and not line.leftText:find("%S"))
end

local function RecipeBodyStart(lines)
    return lines[2] and lines[2].type == lineTypes.ItemBinding and 3 or 2
end

local function ConsumeItemLine(tooltip, line)
    if not enabled or isSecret(tooltip) then return end
    local view = views[tooltip]
    if not view or not view.data or not view.canLayout or isSecret(line) or not line then return end
    local lines = view.data.lines
    -- A recipe may start its preview immediately after the title or after
    -- binding. Skip only empty separators before the first product row.
    if view.processingNineSlice and view.data.type == dataTypes.Item
        and (line == lines[2] or line == lines[3] or line == lines[4]) and BlankRecipeRow(line) then
        local first = RecipeBodyStart(lines)
        local index = line == lines[first] and first or (line == lines[first + 1] and first + 1)
        if not index or not lines[index + 1] then return end
        local nextLine = lines[index + 1]
        local info = view.itemInfo
        local recipe = view.teachesSpell or (info and Public(info.classID, "number") and info.classID == 9)
        local product = nextLine.type == lineTypes.ItemName or (nextLine.type and nextLine.type == lineTypes.NestedBlock)
        if line.type and line.type == lineTypes.NestedBlock and (not product or not line.leftText) then return end
        if (product or recipe)
            and Read(tooltip, "NumLines") == (view.levelRow or first - 1)
            and Read(tooltip, "GetProcessingTooltipInfo") == view.processingInfo and CanUse(tooltip) then
            return true
        end
    end
    if not view.appearance then return end
    if line ~= lines[2] and not (line == lines[3] and view.appearancePending == false) then return end
    if Read(tooltip, "GetProcessingTooltipInfo") ~= view.processingInfo or Read(tooltip, "NumLines") ~= 1
        or not CanUse(tooltip) then return end
    if not Public(line.leftText, "string") or isSecret(line.rightText) or line.rightText then return end
    local text = WithoutColor(line.leftText)
    if line == lines[2] then
        if view.bindingIndex == 4 then
            if text ~= _G.TRANSMOGRIFIED_HEADER then return end
            -- Wait for the second row before enqueueing a replacement.
            view.appearancePending = false
            return true
        end
        local prefix = _G.TRANSMOGRIFIED_HEADER .. "\n"
        if text:sub(1, #prefix) ~= prefix or WithoutColor(text:sub(#prefix + 1)) ~= view.appearance then return end
    elseif text ~= view.appearance then
        return
    end
    view.appearancePending = true
    return true
end

local function AppearanceColor(view)
    local line = view.data.lines[view.bindingIndex - 1]
    local color = line.leftColor
    if PublicTable(color) and Public(color.r, "number") and Public(color.g, "number") and Public(color.b, "number") then
        return color.r, color.g, color.b
    end
    local ok, r, g, b = Call(_G.TRANSMOGRIFY_FONT_COLOR, "GetRGB")
    if ok and Public(r, "number") and Public(g, "number") and Public(b, "number") then return r, g, b end
    return 1, 0.5, 1
end

local function AddAppearance(tooltip, view)
    local r, g, b = AppearanceColor(view)
    if Security.SafeMethod("MouseEnhancement:tooltip-appearance", tooltip, "AddDoubleLine",
        _G.TRANSMOGRIFY, view.appearance, r, g, b, r, g, b, true) then
        view.appearanceRow = Read(tooltip, "NumLines")
        view.appearancePending = nil
    end
end

local function AfterEquipSlot(tooltip, line)
    if not enabled or isSecret(tooltip) then return end
    local view = views[tooltip]
    if view and view.appearancePending and not isSecret(line) and line == view.appearanceSlot
        and Read(tooltip, "GetProcessingTooltipInfo") == view.processingInfo and CanUse(tooltip) then
        AddAppearance(tooltip, view)
    end
end

local function Start(tooltip, data)
    if not CanUse(tooltip) then return end
    local info = Read(tooltip, "GetProcessingTooltipInfo")
    if not PublicTable(info) or isSecret(info.append) then return end
    if not PublicTable(data) or not Public(data.type, "number") then fallbacks = fallbacks + 1; return end
    local current = info.tooltipData
    if isSecret(current) or current ~= data then return end
    if data.type == dataTypes.Debug then return end
    if not enabled and data.type ~= dataTypes.Item then return end
    -- Blizzard's comparison manager clears the child and appends its first item block.
    if info.append and not (data.type == dataTypes.Item and targets[tooltip]:find("ShoppingTooltip", 1, true)
        and Read(tooltip.CompareHeader, "IsShown") and Read(tooltip, "NumLines") == 0) then return end
    local view = views[tooltip]
    if view and view.cleanupPending and not Clear(tooltip, false) then return end
    if view and not info.append then view.clearedPrimary, view.clearedProcessing = nil, nil end
    local embedded, explicitStyle = tooltip.IsEmbedded, info.backdropStyle
    if isSecret(embedded) or embedded or isSecret(explicitStyle) then
        fallbacks = fallbacks + 1
        return
    end
    local lines = data.lines
    local first = PublicTable(lines) and lines[1]
    if not PublicTable(first) or not Public(first.leftText, "string") then fallbacks = fallbacks + 1; return end
    local checked, teachesSpell = NativeLines(lines)
    local canLayout = checked ~= nil
    if not canLayout and not enabled then return end
    local nineSlice = enabled and not explicitStyle and NativeBackdrop(tooltip) or nil
    if enabled and not nineSlice then
        -- A themed original tooltip can still use the independent item-stat option.
        if not (statsEnabled and canLayout and data.type == dataTypes.Item) then return end
    end
    view = view or GetView(tooltip)
    view.data, view.processingInfo, view.processingNineSlice = data, info, nineSlice
    view.canLayout, view.teachesSpell = canLayout, teachesSpell
    if canMoveAppearance and canLayout and nineSlice and data.type == dataTypes.Item
        and first.type == lineTypes.ItemName and not isSecret(info.getterName) and info.getterName ~= "GetMerchantItem"
        and not isSecret(info.excludeLines) and not info.excludeLines then
        view.appearance, view.bindingIndex, view.appearanceSlot = MatchAppearance(lines)
    end
end

local function OnStart(tooltip, data)
    if not (enabled or statsEnabled) or isSecret(tooltip) then return end
    local name = targets[tooltip]
    if not name or basicNames[name] then return end
    if not pcall(Start, tooltip, data) then fallbacks = fallbacks + 1 end
end

local function ItemAccent(tooltip, data, view)
    local item = YUI.API.Item
    if not item then return config.neutral end
    local info = view.itemInfo
    local reference = Public(data.hyperlink, "string") and data.hyperlink or (Public(data.id, "number") and data.id)
    if not reference then
        local ok, _, link = Call(tooltip, "GetItem")
        if ok and Public(link, "string") then reference = link end
    end
    if not view.itemInfoRead then
        local ok, result
        if reference then ok, result = pcall(item.GetInfo, reference) end
        if ok and PublicTable(result) then info = result end
    end
    local quality = info and Public(info.quality, "number") and info.quality
    local icon = info and Public(info.texture, "number") and info.texture
    local classID = info and Public(info.classID, "number") and info.classID
    local getter = view.processingInfo.getterName
    if not classID and not view.teachesSpell and reference and item.GetInfoInstant
        and not isSecret(getter) and getter == "GetMerchantItem" then
        local ok, _, _, _, _, texture, class = pcall(item.GetInfoInstant, reference)
        if ok and Public(class, "number") then classID = class end
        if ok and not icon and Public(texture, "number") then icon = texture end
    end
    if not icon and reference and item.GetIcon then
        local ok, texture = pcall(item.GetIcon, reference)
        if ok and Public(texture, "number") then icon = texture end
    end
    local items = YUI._MouseEnhancementItemTooltip
    local equipment = info and items and items.IsEquipmentSlot and items.IsEquipmentSlot(info.equipLoc)
    local recipe = view.teachesSpell or classID == 9
    return config.quality[quality] or config.neutral, icon, quality, equipment and not recipe, recipe
end

local function AddHeaderIcon(tooltip, view, title, text, iconID, accent, twoLines, quality, layout)
    local gui = YUI.GUI2
    if not title or not headerPadding then return end
    local padding = layout and layout.titlePadding or (twoLines and headerPadding or tallHeaderPadding)
    if not iconID then
        if layout and Skin.SetOwnedText(view, title, text, padding .. text) then return title end
        return
    end
    if not (gui and gui.CreateIconSlot) then return end
    local icon = view.icon
    local size = layout and layout.iconSize or config.iconSize
    if not icon then
        -- Same shape, contour material and crop as the minimal bag cells.
        icon = gui:CreateIconSlot(tooltip, { size = size, variant = "bare", shape = "roundedSquare",
            border = "contour", zoom = 0.03, materialTint = true, animate = false, icon = iconID })
        view.icon, view.iconSize = icon, size
        view.iconDrawn = true
        icon:EnableMouse(false)
        icon:Hide()
    elseif view.iconSize ~= size then
        icon:SetSize(size, size)
        view.iconSize = size
    end
    icon:SetIcon(iconID)
    if view.iconQuality ~= quality or view.iconAccent ~= accent then
        local color = accent
        if quality and quality > 1 and YUI.API.Item.GetQualityColor then
            local r, g, b = YUI.API.Item.GetQualityColor(quality)
            if Public(r, "number") and Public(g, "number") and Public(b, "number") then color = { r, g, b, 1 } end
        end
        icon:SetIconBorderColor(color)
        view.iconQuality, view.iconAccent = quality, accent
    end
    icon:ClearAllPoints()
    if layout then icon:SetPoint("TOPLEFT", tooltip, "TOPLEFT", config.headerInset, -layout.iconTop)
    else icon:SetPoint("TOPLEFT", title, "TOPLEFT", 0, 1) end
    if Skin.SetOwnedText(view, title, text, padding .. text) then
        view.iconDrawn = true
        icon:Show()
        return title
    end
end

local function PlainBody(text)
    if not text:find("|", 1, true) then return text end
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""))
end

local function UseBody(text)
    local plain = PlainBody(text)
    local body = plain:match("^%s*使用：%s*(.+)$") or plain:match("^%s*使用:%s*(.+)$")
    if body then
        body = body:match("^(.*)（.-冷却）%s*$") or body:match("^(.*)%([^()]*冷却%)%s*$") or body
        if not body:find("|", 1, true) then return (body:gsub("%s+", "")) end
    end
end

-- Compare the actual text on this row. Only a matching use description may
-- differ in whitespace, colour markup or the cooldown appended by the client.
local function SameUse(raw, shown)
    if not Public(shown, "string") then return false end
    local body = UseBody(raw)
    return body and body ~= "" and body == UseBody(shown)
end

local function NativeLine(tooltip, line, stats, use)
    if not line or not Public(line.lineIndex, "number") or not Public(line.leftText, "string") then return end
    local font = Read(tooltip, "GetLeftLine", line.lineIndex)
    local current = Read(font, "GetText")
    if current == line.leftText then return font end
    if current and stats and stats.writtenText[font] == current then return font, current end
    if use and SameUse(line.leftText, current) then return font, nil, current end
end

local function ItemBinding(lines)
    local second = lines[2]
    if not lineTypes.ItemBinding or not second then return end
    local binding = second
    if second.type ~= lineTypes.ItemBinding then
        binding = lines[3]
        if not binding or binding.type ~= lineTypes.ItemBinding or not SingleLeftLine(second)
            or WithoutColor(second.leftText) ~= _G.ITEM_COSMETIC then return end
    end
    if SingleLeftLine(binding) then return binding end
end

local function HeaderLine(tooltip, line, fallbackIndex)
    if not line or isSecret(line.lineIndex) or not Public(line.leftText, "string") then return end
    local index = line.lineIndex or fallbackIndex
    if type(index) ~= "number" then return end
    local font = Read(tooltip, "GetLeftLine", index)
    local text = Read(font, "GetText")
    if not Public(text, "string") then return end
    if text == line.leftText then return font, text end
    if WithoutColor(text) == WithoutColor(line.leftText) then return font, text end
end

local function CanRelocateLine(tooltip, index, font)
    local alpha = Read(font, "GetAlpha")
    return Public(alpha, "number") and alpha > 0 and Read(font, "IsShown") == true
        and Read(Read(tooltip, "GetRightLine", index), "IsShown") ~= true
end

local function ItemHeaderLines(tooltip, lines, view)
    if view.appearanceRow then
        local binding = lines[view.bindingIndex]
        if Public(binding.lineIndex, "number") and binding.lineIndex == 2 then return HeaderLine(tooltip, binding) end
        return
    end
    local binding = ItemBinding(lines)
    if not binding then return end
    local font, text = HeaderLine(tooltip, lines[2])
    if not font or lines[2].lineIndex ~= 2 then return end
    if binding == lines[2] then return font, text end
    local bound, boundText = HeaderLine(tooltip, binding)
    if bound and binding.lineIndex == 3 and CanRelocateLine(tooltip, 2, font) and CanRelocateLine(tooltip, 3, bound) then
        return font, text, bound, boundText
    end
end

local function MeasureHeader(view, title, metadata, iconSize, unit)
    if not spacer then return end
    local _, titleSize = FontMetrics(title)
    if not titleSize then return end
    local _, metadataSize = FontMetrics(metadata)
    if metadata and not metadataSize then return end
    local layout = view.itemHeader or {}
    view.itemHeader = layout
    -- The title uses the original font. Reserve the same height for its native row and the overlay.
    local titleHeight = math.ceil(titleSize) + 1
    local metadataHeight = metadataSize and math.ceil(unit and metadataSize or math.min(metadataSize, config.itemMetadataFontSize)) + 1 or 0
    if view.levelValue then
        metadataHeight = math.max(metadataHeight, config.itemLevelFontSize - config.itemHeaderGap)
    end
    local bottomPadding = (unit or metadata or view.levelValue) and config.itemHeaderBottomPadding or config.itemHeaderBottomPadding - 1
    local columnOffset = iconSize and iconSize + config.itemHeaderPadding or 1
    local textHeight = metadataHeight > 0 and titleHeight + config.itemHeaderGap + metadataHeight or titleHeight
    local contentHeight = math.max(iconSize or 0, textHeight)
    local titleReserve = metadata and titleHeight or contentHeight + bottomPadding + 1
    layout.iconSize = iconSize
    layout.iconTop = config.itemHeaderPadding + (contentHeight - (iconSize or 0)) / 2
    layout.titleTop = config.itemHeaderPadding + (contentHeight - textHeight) / 2
    layout.titleCenter = layout.titleTop + titleHeight / 2
    layout.textLeft = config.headerInset + (iconSize and columnOffset or 0)
    layout.metadataBottom = layout.titleTop + textHeight
    layout.ruleOffset = config.itemHeaderPadding + contentHeight + bottomPadding
    local metadataReserve = math.max(metadataHeight, (iconSize or 0) - titleReserve) + bottomPadding
    if unit then
        -- Reserve equal gutters around the rule. Native layout already contributes
        -- one unit of spacing per row, so only extend the last row by the balance.
        local reserve = textHeight + 2 * bottomPadding - (metadata and 2 or 1)
        if metadata then metadataReserve = reserve - titleHeight else titleReserve = reserve end
    end
    -- The hidden native string also sets tooltip width. Budget for the pinned close button here.
    local reserveWidth = columnOffset + HeaderRightInset(view) - config.headerInset
    layout.titlePadding = ("|T%s:%d:%d|t"):format(spacer, titleReserve, reserveWidth)
    -- Reserve the header in the native rows so they flow normally into the item body.
    layout.metadataReserve = metadataReserve
    layout.metadataPadding = metadata and ("|T%s:%d:%d|t"):format(spacer, layout.metadataReserve, columnOffset) or nil
    layout.bodyRow = metadata and 3 or 2
    return layout
end

local function HideHeaderText(view, native, label)
    local alpha = Read(native, "GetAlpha")
    local text = Read(native, "GetText")
    if not Public(alpha, "number") or alpha <= 0 or not Public(text, "string") or not Call(native, "SetAlpha", 0) then return end
    view.hiddenText[native], view.headerLabels[native], view.expectedHeaderText[native] = alpha, label, text
    label:Show()
    return true
end

local function CopyNativeColor(label, native)
    local ok, r, g, b = Call(native, "GetTextColor")
    if ok and Public(r, "number") and Public(g, "number") and Public(b, "number") then label:SetTextColor(r, g, b, 1)
    else label:SetTextColor(1, 1, 1, 1) end
end

local function HeaderText(tooltip, view, key, native, text, layout, quality, rank)
    local alpha = Read(native, "GetAlpha")
    local path, size, flags = FontMetrics(native)
    if not path or not Public(alpha, "number") or alpha <= 0 or type(tooltip.CreateFontString) ~= "function" then return end
    local appearance = key == "appearanceLabel" or key == "appearanceName"
    local subtitle = key == "headerBinding" and (view.activeAccent == config.unit or view.activeAccent == config.player)
    if key == "headerBinding" and not subtitle then size = math.min(size, config.itemMetadataFontSize)
    elseif appearance then size = math.max(1, size - 1) end
    local label = view[key]
    if not label then
        label = tooltip:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        view[key] = label
        label:Hide()
        if key == "headerTitle" then
            label:SetShadowColor(0, 0, 0, 0.86)
            label:SetShadowOffset(1, -1)
        end
    end
    if not FontMatches(label, path, size, flags) and label:SetFont(path, size, flags) == false then return end
    local npcTitle = subtitle and view.activeAccent == config.unit
    label:SetText(npcTitle and WithoutColor(text) or text)
    local tint = config.quality[quality]
    if npcTitle then
        label:SetTextColor(1, 0.8, 15 / 255, 1)
    elseif tint then
        label:SetTextColor(tint[1], tint[2], tint[3], 1)
    else
        CopyNativeColor(label, native)
    end
    label:SetAlpha(alpha)
    label:ClearAllPoints()
    if appearance then
        label:SetAllPoints(native)
        label:SetWordWrap(true)
    elseif key == "cosmeticTag" then
        label:SetPoint("LEFT", view.cosmeticAnchor, "LEFT", 0, 0)
    elseif layout and key == "headerBinding" then
        label:SetPoint("BOTTOMLEFT", tooltip, "TOPLEFT", layout.textLeft, -layout.metadataBottom)
    elseif rank then
        label:SetPoint("LEFT", tooltip, "TOPLEFT", layout.textLeft, -layout.titleCenter)
    elseif layout then
        label:SetPoint("TOPLEFT", tooltip, "TOPLEFT", layout.textLeft, -layout.titleTop)
    else
        label:SetPoint("LEFT", view.icon, "RIGHT", 7, 0)
        label:SetPoint("TOP", native, "TOP", 0, key == "headerBinding" and -1 or 0)
    end
    label:SetJustifyH(key == "appearanceName" and "RIGHT" or "LEFT")
    if key == "headerTitle" then
        local inset = HeaderRightInset(view)
        if rank then label:SetPoint("RIGHT", rank, "LEFT", -8, 0)
        elseif layout then label:SetPoint("TOPRIGHT", tooltip, "TOPRIGHT", -inset, -layout.titleTop)
        else label:SetPoint("RIGHT", tooltip, "RIGHT", -inset, 0) end
        label:SetWordWrap(false)
        label:SetMaxLines(1)
    end
    return HideHeaderText(view, native, label)
end

local function StyleHeaderRight(tooltip, view, native, text, layout, aura, player)
    local path, size, flags = FontMetrics(native)
    if not path then return end
    local label = view.headerRank
    if not label then
        label = tooltip:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        view.headerRank = label
        label:Hide()
    end
    if aura then size = math.min(size, config.itemMetadataFontSize)
    elseif not player then size = config.spellRankFontSize end
    if not FontMatches(label, path, size, flags) and label:SetFont(path, size, flags) == false then return end
    label:SetText(player and text or WithoutColor(text))
    if aura or player then CopyNativeColor(label, native)
    else label:SetTextColor(0.83, 0.88, 0.92, 1) end
    label:ClearAllPoints()
    label:SetPoint("RIGHT", tooltip, "TOPRIGHT", -HeaderRightInset(view), -layout.titleCenter)
    if HideHeaderText(view, native, label) then return label end
end

local function PaintCompareBadge(view)
    local fill, rim, header = view.compareFill, view.compareRim, view.compareHeader
    local accent = view.activeAccent
    local pixel = PixelSize(header)
    if view.comparePaintAccent == accent and view.comparePaintRounded == view.rounded
        and view.comparePaintPixel == pixel then return end
    fill:ClearAllPoints()
    fill:SetPoint("TOPLEFT", header, "TOPLEFT", config.cardInset, -1)
    -- The native header overlaps the card by one UI unit. Leave two physical pixels between the outlines.
    fill:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -config.cardInset, 1 + 2 * pixel)
    local gui = YUI.GUI2
    local root = view.rounded and gui:GetCornerRoot()
    local radiusPixels = RoundRadiusPixels(4, pixel)
    view.compareRounded = root and gui:ApplyControlSlice(rim, "ring", radiusPixels, pixel)
    if view.compareRounded then
        SetRoundTexture(fill, root .. "mask-8-15.tga", radiusPixels * pixel)
        fill:SetVertexColor(config.compareBackground[1], config.compareBackground[2], config.compareBackground[3], 0.98)
        rim:SetVertexColor(accent[1], accent[2], accent[3], 0.72)
    else
        fill:ClearTextureSlice()
        fill:SetScale(1)
        fill:SetVertexColor(1, 1, 1, 1)
        Swatch(fill, config.compareBackground, 0.98)
        if not view.compareEdges then view.compareEdges = {} end
        if #view.compareEdges < #squareSides then CreateSquareEdges(header, view.compareEdges, fill) end
        SizeSquareEdges(view.compareEdges, pixel)
        for _, edge in ipairs(view.compareEdges) do Swatch(edge, accent, 0.72) end
    end
    Snap(fill)
    Snap(rim)
    view.comparePaintAccent, view.comparePaintRounded = accent, view.rounded
    view.comparePaintPixel = pixel
end

local function ShowCompareBorder(view)
    view.compareRim:SetShown(view.compareRounded and true or false)
    if view.compareEdges then
        for _, edge in ipairs(view.compareEdges) do edge:SetShown(not view.compareRounded) end
    end
end

local function StyleCompareBadge(tooltip, view)
    local header = tooltip.CompareHeader
    if Read(header, "IsShown") ~= true or not CanUse(header) then return end
    local native = header.Label
    local text, path, size, flags = Read(native, "GetText"), FontMetrics(native)
    if not Public(text, "string") or not path then return end
    local ok, first, second = Call(header, "GetRegions")
    if not ok then return end
    local art = Read(first, "GetAtlas") == "tooltip-compare-label" and first
        or Read(second, "GetAtlas") == "tooltip-compare-label" and second
    local alpha = Read(art, "GetAlpha")
    if not Public(alpha, "number") or alpha <= 0 then return end
    if not view.compareFill then
        view.compareFill = InitTexture(header, view, "compareFill", "BACKGROUND", 1)
        view.compareRim = InitTexture(header, view, "compareRim", "BORDER", 1)
        view.compareRim:SetAllPoints(view.compareFill)
        view.compareLabel = header:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        view.compareLabel:SetPoint("CENTER", view.compareFill, "CENTER")
        view.compareLabel:Hide()
    end
    local label = view.compareLabel
    size = math.min(size, config.itemMetadataFontSize)
    if not FontMatches(label, path, size, flags) and label:SetFont(path, size, flags) == false then return end
    label:SetText(text)
    label:SetTextColor(0.96, 0.90, 0.83, 1)
    view.compareHeader = header
    PaintCompareBadge(view)
    if not Call(art, "SetAlpha", 0) then return end
    view.compareArt, view.compareArtAlpha = art, alpha
    if HideHeaderText(view, native, label) then
        view.compareFill:Show()
        ShowCompareBorder(view)
    elseif Call(art, "SetAlpha", alpha) then
        view.compareArt, view.compareArtAlpha = nil, nil
    end
end

local function Rule(tooltip, view, key, anchor, accent, point, offset, alpha)
    local rule = view[key]
    if not rule then
        rule = InitTexture(tooltip, view, key, "ARTWORK", -3)
        rule:SetHeight(1)
    end
    rule:ClearAllPoints()
    if anchor == tooltip then
        rule:SetPoint("TOPLEFT", tooltip, "TOPLEFT", config.headerInset, offset)
        rule:SetPoint("TOPRIGHT", tooltip, "TOPRIGHT", -config.headerInset, offset)
    else
        rule:SetPoint("LEFT", tooltip, "LEFT", config.headerInset, 0)
        rule:SetPoint("RIGHT", tooltip, "RIGHT", -config.headerInset, 0)
        rule:SetPoint("TOP", anchor, point, 0, offset)
    end
    Swatch(rule, accent, alpha or 0.46)
    rule:Show()
end

-- SellPrice itself may have no text. The native post-call appends the actual money row.
local function PriceRule(tooltip, view, line)
    if not Public(line.lineIndex, "number") or not Public(line.price, "number")
        or isSecret(tooltip.isShopping) or tooltip.isShopping or not Public(_G.SELL_PRICE, "string") then return end
    local row = line.lineIndex + 1
    local font = Read(tooltip, "GetLeftLine", row)
    local text = Read(font, "GetText")
    local prefix = _G.SELL_PRICE .. ":"
    if not Public(text, "string") or text:sub(1, #prefix) ~= prefix or not CanRelocateLine(tooltip, row, font) then return end
    local _, size = FontMetrics(font)
    if not spacer or not size then return end
    local pad = ("|T%s:%d:1|t"):format(spacer, math.ceil(size) + config.pricePadding)
    if Skin.SetOwnedText(view, font, text, pad .. text) then
        Rule(tooltip, view, "priceRule", font, config.priceRule, "TOP", -1, 0.15)
    end
end

-- Measure only matched effect rows, after any cooldown or spacing edits.
-- For paragraphs estimate a balanced line length and let the client wrap.
local function EffectMinimum(font, text)
    if text:find("[\r\n]") then return 0 end
    local _, size = FontMetrics(font)
    if not size or size <= 0 then return 0 end
    local width = Read(font, "GetUnboundedStringWidth")
    if not Public(width, "number") or width <= 0 then return 0 end
    if width <= size * config.equipmentSingleLineEm then
        return math.ceil(width) + config.equipmentLineAllowance
    end
    local rows = math.ceil(width / (size * config.equipmentParagraphMaxEm))
    return math.ceil(math.max(size * config.equipmentParagraphMinEm, width / rows)) + 2 * config.headerInset + 4
end

local function EquipmentWidth(tooltip, view, target)
    if target == 0 and not view.ownedMinimum then return end
    local current, forced = MinimumWidth(tooltip)
    if not current or forced or type(tooltip.SetMinimumWidth) ~= "function" then return end
    if view.ownedMinimum and math.abs(current - view.ownedMinimum) >= 0.01 then return end
    -- A late cooldown can turn a one-line effect into a paragraph.
    target = math.max(target, view.previousMinimum or current)
    if target ~= current and Call(tooltip, "SetMinimumWidth", target, false) then
        view.previousMinimum = view.previousMinimum or current
        view.ownedMinimum = target
    end
end

-- Full-width parentheses already include space. Only tighten the separator
-- before a final cooldown, leaving the effect, time and colour codes intact.
local function CompactCooldown(text)
    if not text:find("冷却", 1, true) or text:find("[\r\n]") then return text end
    local body, suffix = text:match("^(.*)(（.-冷却）[|r%s]*)$")
    local space = ""
    if not body then
        body, suffix = text:match("^(.*)(%([^()]+冷却%)[|r%s]*)$")
        space = " "
    end
    if not body then return text end
    local color = body:match("(|c%x%x%x%x%x%x%x%x)$") or body:match("(|cn[%w_]+:)$")
    if color then body = body:sub(1, -#color - 1) end
    local trimmed, n = body:gsub("[ \t]+$", "")
    if n == 0 then return text end
    return trimmed .. space .. (color or "") .. suffix
end

-- Reserve height in the first line without changing word wrap or row indices.
local function SectionText(font, text)
    if not spacer or text:find("^%s*\n") or not text:find("%S") then return text end
    local _, size = FontMetrics(font)
    if not size then return text end
    return ("|T%s:%d:1|t"):format(spacer, math.ceil(size) + config.sectionGap) .. text
end

local function CheckUseAtShow(tooltip, view)
    local font, gap, otherMinimum = view.useFont, view.useGap, view.otherMinimum
    view.useFont, view.useGap, view.otherMinimum = nil, nil, nil
    local current = Read(font, "GetText")
    local original = view.originalText[font]
    if not original or current == view.writtenText[font] then return end
    if not SameUse(original, current) then
        lastUseLayout = "changed"
        return
    end
    local display = CompactCooldown(current)
    if gap then display = SectionText(font, display) end
    if display ~= current and Skin.SetOwnedText(view, font, current, display) then lastUseLayout = "late" end
    EquipmentWidth(tooltip, view, math.max(otherMinimum, EffectMinimum(font, display)))
end

local function StyleItemBody(tooltip, view, lines, equipment)
    local previousEffect, previousEnchant, inRequirements, statIndex
    local statRows, useMinimum, otherMinimum = 0, 0, 0
    for i = 2, #lines do
        local line = lines[i]
        local kind, text = line.type, line.leftText
        local wrapped = not isSecret(line.wrapText) and line.wrapText
        local effect, enchant, requirement, stat
        local single = not line.rightText or line.rightText == ""
        if equipment and kind == lineTypes.SellPrice then
            PriceRule(tooltip, view, line)
        elseif equipment and type(text) == "string" and text ~= "" and single then
            local plain = text:sub(1, 2) == "|c" and PlainBody(text) or text
            enchant = (kind and kind == lineTypes.ItemEnchantmentPermanent) or plain:find("^附魔：")
            requirement = (kind and kind == lineTypes.UsageRequirement) or plain:find("^耐久度")
                or plain:find("^需要等级") or plain:find("^职业：")
            if (kind and kind == lineTypes.ItemSpellTriggerOnUse) or plain:find("^%s*使用：") or plain:find("^%s*使用:") then
                effect = "use"
            elseif (kind and (kind == lineTypes.ItemSpellTriggerOnEquip or kind == lineTypes.ItemSpellTriggerOnProc))
                or (kind == lineTypes.None and wrapped and (plain:find("^装备：") or plain:find("^击中时可能："))) then
                effect = "other"
            elseif not enchant and not requirement and statRows < config.equipmentStatRows then
                stat = plain:find("^%s*[+-]%d") or plain:find("^%d+点护甲")
            end
        end
        -- Compact attributes have already changed their native string and stay in the stat block.
        local font, compacted, shown
        local startRequirements = requirement and not inRequirements
        if wrapped or effect or previousEnchant or startRequirements then
            font, compacted, shown = NativeLine(tooltip, line, view.stats, effect == "use")
            if compacted then
                stat = equipment and not enchant and not requirement
                effect = nil
            end
        end
        if stat and statRows < config.equipmentStatRows then
            if not statIndex and Public(line.lineIndex, "number") then statIndex = line.lineIndex end
            statRows = statRows + 1
            if compacted and compacted:find("\n", 1, true) then statRows = statRows + 1 end
        end
        if effect == "use" then
            lastUseLayout = not font and "unmatched" or shown and "normalized"
                or line.rightText == "" and "empty-right" or not kind and "untyped" or "native"
        end
        if font and wrapped then
            local spacing = Read(font, "GetSpacing")
            if Public(spacing, "number") and spacing < wrappedSpacing and Call(font, "SetSpacing", wrappedSpacing) then
                view.spacedText[font] = spacing
            end
        end
        if font and single and text ~= "" and kind ~= lineTypes.SellPrice then
            local gap = (effect and not previousEffect) or (effect == "use" and previousEffect ~= "use")
                or (previousEnchant and not enchant) or startRequirements
            local original = compacted or shown or text
            gap = gap and i > 2
            local display = effect == "use" and CompactCooldown(original) or original
            if gap then display = SectionText(font, display) end
            if display ~= original and Skin.SetOwnedText(compacted and view.stats or view, font, shown or text, display)
                and effect == "use" and not view.useFont then
                view.useFont, view.useGap = font, gap
            end
            if effect then
                local minimum = EffectMinimum(font, display)
                if font == view.useFont then useMinimum = minimum
                else otherMinimum = math.max(otherMinimum, minimum) end
            end
        end
        inRequirements = requirement
        previousEffect, previousEnchant = font and effect, enchant
    end
    if not equipment then return end
    if statIndex and statRows >= config.equipmentStatRows then
        local _, size = FontMetrics(Read(tooltip, "GetLeftLine", statIndex))
        if size and size > 0 then
            otherMinimum = math.max(otherMinimum, math.ceil(size * config.equipmentStatsEm) + 2 * config.headerInset + 4)
        end
    end
    if view.useFont then view.otherMinimum = otherMinimum end
    EquipmentWidth(tooltip, view, math.max(useMinimum, otherMinimum))
end

local function LevelColor(view)
    local quality = view.itemInfo and view.itemInfo.quality
    if Public(quality, "number") then
        local tint = config.quality[quality]
        if tint then return tint[1], tint[2], tint[3] end
        if quality >= 0 and quality <= 8 and YUI.API.Item.GetQualityColor then
            local ok, r, g, b = pcall(YUI.API.Item.GetQualityColor, quality)
            if ok and Public(r, "number") and Public(g, "number") and Public(b, "number") then return r, g, b end
        end
    end
    return 1, 1, 1
end

local function AddLevelLine(tooltip, view, label, value)
    return Security.SafeMethod("MouseEnhancement:tooltip-level", tooltip, "AddDoubleLine",
        label, value, 1, 0.82, 0, LevelColor(view))
end

local function DrawLevelBadge(tooltip, view, metadata, title, layout, nativeLevelNumber)
    if not (metadata or title and layout) then return end
    if not view.badgeNumber then
        view.badgeNumber = tooltip:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        view.badgeNumber:Hide()
    end
    if not view.badgeLabel then
        view.badgeLabel = tooltip:CreateFontString(nil, "ARTWORK", "GameTooltipText")
        view.badgeLabel:Hide()
    end
    local number, label = view.badgeNumber, view.badgeLabel
    local rightInset = HeaderRightInset(view)
    local path, size, flags = FontMetrics(metadata or title)
    if not path then return end
    if not FontMatches(number, path, config.itemLevelFontSize, flags)
        and number:SetFont(path, config.itemLevelFontSize, flags) == false then return end
    local labelSize = layout and math.min(size, config.itemMetadataFontSize) or math.max(9, size - 2)
    if not FontMatches(label, path, labelSize, flags) and label:SetFont(path, labelSize, flags) == false then return end
    number:SetText(view.levelValue)
    label:SetText(view.levelLabel)
    local numberWidth = Read(number, "GetUnboundedStringWidth") or Read(number, "GetStringWidth")
    local labelWidth = Read(label, "GetUnboundedStringWidth") or Read(label, "GetStringWidth")
    if not Public(numberWidth, "number") or numberWidth <= 0 then numberWidth = #view.levelValue * config.itemLevelFontSize end
    if not Public(labelWidth, "number") or labelWidth <= 0 then labelWidth = #view.levelLabel * labelSize end
    if metadata then
        local original = Read(metadata, "GetText")
        if not Public(original, "string") then return end
        local reserve = layout and layout.metadataReserve or config.itemLevelFontSize + 5
        local gapWidth = nativeLevelNumber and 8 or math.ceil(numberWidth + labelWidth + 16)
        gapWidth = gapWidth + rightInset - config.headerInset
        if view.cosmeticAnchor then
            local tagWidth = Read(metadata, "GetUnboundedStringWidth")
            local bindingWidth = Read(view.cosmeticAnchor, "GetUnboundedStringWidth")
            if Public(tagWidth, "number") and Public(bindingWidth, "number") then
                gapWidth = gapWidth + math.max(0, math.ceil(bindingWidth - tagWidth))
            end
        end
        local gap = ("|T%s:%d:%d|t"):format(spacer, reserve, gapWidth)
        local padding = title and (layout and layout.metadataPadding or metadataPadding) or ""
        if not Skin.SetOwnedText(view, metadata, original, padding .. original .. gap) then return end
    end
    number:ClearAllPoints()
    label:ClearAllPoints()
    if layout then
        -- The larger number needs a small descent allowance below the shared text line.
        local descent = math.max(0, math.floor((config.itemLevelFontSize - labelSize) / 5 + 0.5))
        number:SetPoint("BOTTOMRIGHT", tooltip, "TOPRIGHT", -rightInset, -layout.metadataBottom - descent)
        label:SetPoint("BOTTOMRIGHT", tooltip, "TOPRIGHT", -rightInset - math.ceil(numberWidth) - 4,
            -layout.metadataBottom)
    else
        number:SetPoint("RIGHT", tooltip, "RIGHT", -rightInset, 0)
        number:SetPoint("BOTTOM", metadata, "BOTTOM", 0, 2)
        label:SetPoint("BOTTOMRIGHT", number, "BOTTOMLEFT", -4, 1)
    end
    number:SetTextColor(LevelColor(view))
    label:SetTextColor(1, 0.82, 0, 1)
    if nativeLevelNumber then
        if not HideHeaderText(view, metadata, label) or not HideHeaderText(view, nativeLevelNumber, number) then return end
    else
        number:Show()
        label:Show()
    end
    view.levelDisplayed = true
    return true
end

local function EnlargeItemLevel(tooltip, view)
    local index = view.levelRow
    if not index then return end
    local font = Read(tooltip, "GetRightLine", index) or _G[targets[tooltip] .. "TextRight" .. index]
    local path, size, flags = FontMetrics(font)
    if not path or size >= config.itemLevelFontSize then return end
    local fontObject = Read(font, "GetFontObject")
    local ok, applied = Security.SafeMethod("MouseEnhancement:tooltip-level", font, "SetFont", path, config.itemLevelFontSize, flags)
    if ok and not isSecret(applied) and applied ~= false then
        view.levelFont, view.fontPath, view.fontSize, view.fontFlags = font, path, size, flags
        view.fontObject = FontMatches(fontObject, path, size, flags) and fontObject or nil
    end
end

local function DrawObjectives(tooltip, view)
    for i = 1, view.objectives do
        local bar = view.bars[i]
        if not bar.ready then
            local track = InitTexture(tooltip, bar, "track", "ARTWORK", -2)
            local fill = InitTexture(tooltip, bar, "fill", "ARTWORK", -1)
            track:SetHeight(config.progressHeight)
            fill:SetHeight(config.progressHeight)
            track:SetColorTexture(0.30, 0.23, 0.17, 1)
            fill:SetPoint("LEFT", track, "LEFT")
            bar.ready = true
        end
        local track, fill = bar.track, bar.fill
        track:ClearAllPoints()
        track:SetPoint("TOPLEFT", bar.anchor, "BOTTOMLEFT")
        track:SetWidth(bar.width)
        fill:SetWidth(math.max(1, bar.width * bar.fraction))
        if bar.fraction == 1 then fill:SetColorTexture(0.53, 0.89, 0.56, 1)
        else fill:SetColorTexture(0.95, 0.74, 0.41, 1) end
        bar.drawn = true
        track:Show()
        fill:SetShown(bar.fraction > 0)
    end
end

local function AddDeferredLevel(tooltip, view)
    if not view.levelValue or view.levelDisplayed then return end
    AddLevelLine(tooltip, view, view.levelLabel, view.levelValue)
    view.levelDisplayed = true
end

local function DrawFooter(tooltip, view, anchor, offset, divider)
    local shade = view.footerShade
    if not shade then
        shade = InitTexture(tooltip, view, "footerShade", "BACKGROUND", -5)
        if view.cardMask then shade:AddMaskTexture(view.cardMask) end
    end
    shade:ClearAllPoints()
    shade:SetPoint("TOP", anchor, "TOP", 0, offset)
    shade:SetPoint("BOTTOMLEFT", view.background, "BOTTOMLEFT")
    shade:SetPoint("BOTTOMRIGHT", view.background, "BOTTOMRIGHT")
    if divider then
        Swatch(shade, config.footerBackground, config.footerBackground[4])
        Rule(tooltip, view, "footerRule", anchor, config.neutral, "TOP", offset)
    else
        shade:SetColorTexture(1, 1, 1, 1)
        shade:SetGradient("VERTICAL", footerTint, transparent)
        Hide(view.footerRule)
    end
    shade:Show()
end

local function RowEdge(tooltip, index, getter, choose)
    local left = Read(tooltip, "GetLeftLine", index)
    local edge = Read(left, getter)
    if not Public(edge, "number") then return end
    local right = Read(tooltip, "GetRightLine", index)
    if Read(right, "IsShown") == true then
        local other = Read(right, getter)
        if not Public(other, "number") then return end
        edge = choose(edge, other)
    end
    return edge, left
end

local function IsUnitLevel(line)
    if not line or not Public(line.leftText, "string") then return false end
    if line.type == lineTypes.UnitLevel then return true end
    if line.type ~= lineTypes.None or not _G.LEVEL then return false end
    local text = WithoutColor(line.leftText)
    return text:sub(1, #_G.LEVEL) == _G.LEVEL and text:sub(#_G.LEVEL + 1):find("^%s*%d") ~= nil
end

local function UnitSubtitle(tooltip, data, unit, player)
    local second = data.lines[2]
    if not second or second.type == lineTypes.UnitLevel or not Public(second.leftText, "string")
        or (second.rightText and second.rightText ~= "") or second.leftText:find("[\r\n]")
        or isSecret(second.lineIndex) or (second.lineIndex and second.lineIndex ~= 2) then return end
    local font, text = HeaderLine(tooltip, second, 2)
    if not font or not CanRelocateLine(tooltip, 2, font) or text == "" then return end
    if player then
        local ok, guild = pcall(_G.GetGuildInfo, unit)
        if ok and Public(guild, "string") and guild ~= "" and text:find(guild, 1, true) then return font, text end
        return
    end
    -- There is no dedicated NPC title type. Only accept the row between name and level.
    if (second.type ~= lineTypes.None and second.type ~= lineTypes.UnitType)
        or not IsUnitLevel(data.lines[3]) or IsUnitLevel(second) then return end
    local guid = data.guid
    if isSecret(guid) or (guid and (type(guid) ~= "string" or not guid:match("^Creature%-"))) then return end
    local plain = WithoutColor(text)
    if plain:find("[|\r\n]") or not plain:find("%S") then return end
    local owner = _G.UNITNAME_TITLE_PET
    if owner then
        local prefix, suffix = owner:match("^(.-)%%s(.*)$")
        if prefix and plain:sub(1, #prefix) == prefix and (suffix == "" or plain:sub(-#suffix) == suffix) then return end
    end
    local api = YUI.API.Unit
    if api and (api.IsOtherPlayersPet(unit) or api.IsMinion(unit) or api.IsUnit(unit, "pet")) then return end
    return font, text
end

local function Footer(tooltip)
    if not enabled or isSecret(tooltip) then return end
    local view = views[tooltip]
    if not view or not view.footerRow or view.footerVisible or not CanUse(tooltip) then return end
    local count = Read(tooltip, "NumLines")
    if not Public(count, "number") or count < view.footerRow then return end
    local top, anchor = RowEdge(tooltip, view.footerRow, "GetTop", math.max)
    local bottom = RowEdge(tooltip, view.footerPreviousRow, "GetBottom", math.min)
    if top == nil or bottom == nil then return end
    local gap = bottom - top
    local anchorTop = Read(anchor, "GetTop")
    if not Public(anchorTop, "number") then return end
    if gap < 0 then return end
    local padding = math.min(config.footerPadding, math.max(0, gap - config.footerGutter))
    local offset = top - anchorTop + padding
    if pcall(DrawFooter, tooltip, view, anchor, offset, padding == config.footerPadding) then view.footerVisible = true end
end

local function DrawItemHeaderRule(tooltip, view)
    local layout = view.pendingHeaderRule
    if not layout then return end
    local count = Read(tooltip, "NumLines")
    if Public(count, "number") and count >= layout.bodyRow then
        Rule(tooltip, view, "headerRule", tooltip, view.activeAccent, "TOP", -layout.ruleOffset)
        view.pendingHeaderRule = nil
    end
end

local function StyleBasic(tooltip, view, accent)
    if not Style(tooltip, view, accent, true) then return end
    basicRendered = basicRendered + 1
    return true
end

local function RestoreAppearance(tooltip, view, accent)
    if not Clear(tooltip, true) or not accent or not CanUse(tooltip) then return end
    if not pcall(StyleBasic, tooltip, view, accent) then Clear(tooltip, true) end
end

local function IsAppendInfo(info)
    if not PublicTable(info) then return false end
    local append = info.append
    return not isSecret(append) and append == true
end

local function IsOrdinaryWidgetTooltip(tooltip)
    local mixin = _G.UIWidgetTemplateTooltipFrameMixin
    local owner = Read(tooltip, "GetOwner")
    if not (mixin and type(mixin.SetTooltipOwner) == "function" and owner and CanUse(owner)) then return false end
    local setter = owner.SetTooltipOwner
    if isSecret(setter) or setter ~= mixin.SetTooltipOwner then return false end
    local style = owner.tooltipBackdropStyle
    if isSecret(style) or style ~= nil then return false end
    if Read(tooltip.ItemTooltip, "IsShown") ~= false or Read(tooltip.BottomFontString, "IsShown") ~= false then return false end
    local ok, info = Call(tooltip, "GetPrimaryTooltipInfo")
    if not ok or isSecret(info) then return false end
    if info == nil then return true end
    if not PublicTable(info) then return false end
    style = info.backdropStyle
    return not isSecret(style) and style == nil
end

local function StylePlainText(tooltip, view)
    if view and view.yieldedBackdrop then return end
    local name = targets[tooltip]
    if name == "GameTooltip" then
        if type(tooltip.GetPrimaryTooltipInfo) ~= "function" or type(tooltip.GetProcessingTooltipInfo) ~= "function" then return end
        local ok, primary = Call(tooltip, "GetPrimaryTooltipInfo")
        local processingOK, processing = Call(tooltip, "GetProcessingTooltipInfo")
        if not ok or not processingOK or isSecret(primary) or isSecret(processing) then return end
        if view then
            if primary == view.clearedPrimary then primary = nil end
            if processing == view.clearedProcessing then processing = nil end
        end
        if (primary ~= nil and not IsAppendInfo(primary)) or (processing ~= nil and not IsAppendInfo(processing)) then return end
    elseif name == "EmbeddedItemTooltip" then
        if not IsOrdinaryWidgetTooltip(tooltip) then return end
    elseif not basicNames[name] then return end
    local count = Read(tooltip, "NumLines")
    if not Public(count, "number") or count < 1 then return end
    local title = Read(Read(tooltip, "GetLeftLine", 1), "GetText")
    if not Public(title, "string") or title == "" then return end
    view = view or GetView(tooltip)
    if view.cleanupPending and not Clear(tooltip, true) then return end
    local painted, drawn = pcall(StyleBasic, tooltip, view, config.neutral)
    if not painted then
        failures = failures + 1
        Clear(tooltip, true)
    elseif drawn then
        view.clearedPrimary, view.clearedProcessing = nil, nil
        return view
    end
end

local function OnShow(tooltip)
    if not enabled or isSecret(tooltip) or not CanUse(tooltip) or Read(tooltip, "IsShown") ~= true then return end
    local view = views[tooltip]
    if not view or not view.activeAccent then view = StylePlainText(tooltip, view) end
    if not view or not view.activeAccent then return end
    local backdrop = view.nineSlice
    if NativeBackdrop(tooltip) ~= backdrop
        or Read(backdrop, "IsShown") ~= true or Read(backdrop, "GetAlpha") ~= 0
        or (targets[tooltip] == "EmbeddedItemTooltip" and not IsOrdinaryWidgetTooltip(tooltip)) then
        Clear(tooltip, true)
        view.yieldedBackdrop = true
        return
    end
    if view.useFont then CheckUseAtShow(tooltip, view) end
    if view.compareRequest then return end
    local height = Read(tooltip, "GetHeight")
    if Public(height, "number") and height > 0 then
        local target = math.min(height, view.headerHeight)
        if target ~= view.drawnHeaderHeight and Call(view.header, "SetHeight", target) then
            view.drawnHeaderHeight = target
        end
    end
    for font, alpha in pairs(view.hiddenText) do
        local current = Read(font, "GetText")
        if current == view.expectedHeaderText[font] then
            -- Class and guild colors can be applied by a later unit post-call.
            if view.refreshPlayerColors then CopyNativeColor(view.headerLabels[font], font) end
        else
            if view.headerLabels[font] == view.headerTitle or (view.cosmeticAnchor
                and (font == view.cosmeticAnchor or view.headerLabels[font] == view.cosmeticTag)) then
                local accent = Public(current, "string") and current ~= "" and config.neutral or nil
                RestoreAppearance(tooltip, view, accent)
                return
            end
            local currentAlpha = Read(font, "GetAlpha")
            if currentAlpha ~= nil and (currentAlpha ~= 0 or Call(font, "SetAlpha", alpha)) and Hide(view.headerLabels[font]) then
                view.hiddenText[font], view.headerLabels[font], view.expectedHeaderText[font] = nil, nil, nil
            end
        end
    end
    view.refreshPlayerColors = nil
    if view.pendingHeaderRule then pcall(DrawItemHeaderRule, tooltip, view) end
    Footer(tooltip)
end

-- A single bag callback can clear and rebuild each shopping tooltip several
-- times. Only defer decoration that cannot affect native width or anchoring.
local function FinishComparison(tooltip, owner)
    local view = views[tooltip]
    if not view or not view.compareRequest then return end
    local request, data = view.compareRequest, view.compareData
    view.compareRequest, view.compareData = nil, nil
    if not enabled or not CanUse(tooltip) or Read(tooltip, "IsShown") ~= true
        or Read(tooltip, "GetOwner") ~= _G.GameTooltip or Read(_G.GameTooltip, "GetOwner") ~= owner
        or not PublicTable(request) or isSecret(request.tooltipData) or request.tooltipData ~= data then return end
    local current = Read(tooltip, "GetProcessingTooltipInfo")
    if current ~= request and not (IsAppendInfo(current) and Read(tooltip, "GetPrimaryTooltipInfo") == request) then return end
    OnShow(tooltip)
    if view.activeAccent and view.artDrawn then
        StyleCompareBadge(tooltip, view)
        comparisonDraws = comparisonDraws + 1
    end
end

function Skin.RunBagTooltip(draw, owner, ...)
    if not enabled or bagOwner then return draw(owner, ...) end
    bagOwner = owner
    local ok, result = pcall(draw, owner, ...)
    bagOwner = nil
    if not pcall(FinishComparison, _G.ShoppingTooltip1, owner) then failures = failures + 1 end
    if not pcall(FinishComparison, _G.ShoppingTooltip2, owner) then failures = failures + 1 end
    if not ok then error(result, 0) end
    return result
end

local function OnNativeShow(tooltip)
    if not enabled or isSecret(tooltip) then return end
    local view = views[tooltip]
    if not view or not view.activeAccent then OnShow(tooltip) end
end

-- Both custom aura bars use one forbidden tooltip. The public delegate owns
-- its background; do not touch the tooltip, button scripts or aura data.
local auraStyle, auraHooked, auraPending
local function SyncAuraStyle()
    if not enabled and not auraStyle and not auraPending then return end
    local bars = YUI.NativeInterface and YUI.NativeInterface.PlayerAuras
    if not bars or not bars.Owns then return end
    if not auraHooked and Security.SafeHook then
        auraHooked = Security.SafeHook("MouseEnhancement:player-auras", bars, "Refresh", SyncAuraStyle)
    end
    local wanted
    if enabled and (bars:Owns("buffs") or bars:Owns("debuffs")) then
        local gui = YUI.GUI2
        local rounded = gui and gui.GetThemeCornerRadius and gui:GetThemeCornerRadius("panel") > 0
        wanted = rounded and "round" or "square"
    end
    if wanted == auraStyle then
        if auraPending then YUI.Event:OffOwner(Skin); auraPending = nil end
        return
    end
    local api = _G.AuraContainerInbound
    if not api or type(api.SetTooltipTextureSlice) ~= "function" or type(api.ResetTooltipStyle) ~= "function" then return end
    if Security.InCombatLockdown() then
        if not auraPending then
            auraPending = true
            YUI.Event:Once("PLAYER_REGEN_ENABLED", SyncAuraStyle, Skin)
        end
        return
    end
    if auraPending then YUI.Event:OffOwner(Skin); auraPending = nil end
    local ok, result
    if wanted then
        local path = YUI.Assets and YUI.Assets:Component("MouseEnhancement", "tooltip\\aura-" .. wanted .. ".tga")
        local modes = _G.Enum and _G.Enum.UITextureSliceMode
        if not path or not modes or not modes.Stretched then return end
        ok, result = pcall(api.SetTooltipTextureSlice, {
            asset = path, sliceMode = modes.Stretched,
            sliceMargins = { left = 8, right = 8, top = 32, bottom = 8 },
            anchorOffsets = { left = config.cardInset, right = -config.cardInset, top = 0, bottom = 0 },
        })
    else
        ok, result = pcall(api.ResetTooltipStyle)
    end
    if ok and result ~= false then auraStyle = wanted else failures = failures + 1 end
end

function Skin:RefreshTheme()
    if not enabled then return end
    SyncAuraStyle()
    for tooltip, view in pairs(views) do
        if view.activeAccent and Read(tooltip, "IsShown") and CanUse(tooltip) then
            if pcall(UpdateCorners, tooltip, view, view.activeAccent) then
                if view.compareArt and pcall(PaintCompareBadge, view) then pcall(ShowCompareBorder, view) end
                if view.closeDrawn then pcall(PaintCloseButton, view) end
                view.footerVisible = nil
                Footer(tooltip)
            end
        end
    end
end

local function CompactStats(tooltip, view, lines)
    if not view.stats then view.stats = { originalText = {}, writtenText = {} } end
    Skin.CompactStats(tooltip, view.stats, lines)
    return true
end

local function Finish(tooltip, view, data)
    local accent, icon, quality, equipment, recipe = config.unit
    local unitToken, player
    local item = data.type == dataTypes.Item
    local spellTooltip = data.type == dataTypes.Spell
    local aura = data.type == dataTypes.UnitAura
    local object = data.type == dataTypes.Object
    local unitTooltip = data.type == dataTypes.Unit
    local structuredHeader = item or spellTooltip or aura or object
    local lines = data.lines
    local backdropStyle = view.processingInfo.backdropStyle
    if not view.processingNineSlice or isSecret(backdropStyle) or backdropStyle then
        AddDeferredLevel(tooltip, view)
        if item and statsEnabled and view.canLayout then return CompactStats(tooltip, view, lines) end
        return
    end
    if not view.canLayout or not (structuredHeader or unitTooltip) then
        if spellTooltip or aura then accent = config.spell
        elseif object then accent = config.object
        elseif not unitTooltip then accent = config.neutral end
        return StyleBasic(tooltip, view, accent)
    end
    if item then
        accent, icon, quality, equipment, recipe = ItemAccent(tooltip, data, view)
    elseif spellTooltip or aura then
        accent = config.spell
        local spell = YUI.API.Spell
        if spell and Public(data.id, "number") then
            local ok, texture = pcall(spell.GetTexture, data.id)
            if ok and Public(texture, "number") then icon = texture end
        end
    elseif object then
        accent = config.object
    elseif unitTooltip then
        local readable, _, unit = Call(tooltip, "GetUnit")
        if readable and Public(unit, "string") then
            local ok, isPlayer = pcall(_G.UnitIsPlayer, unit)
            if ok and Public(isPlayer, "boolean") then
                accent = isPlayer and config.player or config.unit
                unitToken, player, structuredHeader = unit, isPlayer, true
            end
        end
    end
    if not Style(tooltip, view, accent) then
        AddDeferredLevel(tooltip, view)
        if item and statsEnabled then return CompactStats(tooltip, view, lines) end
        return
    end
    StyleCloseButton(tooltip, view)
    if item then
        if bagOwner and (tooltip == _G.ShoppingTooltip1 or tooltip == _G.ShoppingTooltip2)
            and Read(tooltip, "GetOwner") == _G.GameTooltip and Read(_G.GameTooltip, "GetOwner") == bagOwner then
            view.compareRequest, view.compareData = view.processingInfo, data
        else
            StyleCompareBadge(tooltip, view)
        end
    end
    local getter = view.processingInfo.getterName
    local metadata, metadataText, bound, boundText
    if item and not view.levelRow then
        metadata, metadataText, bound, boundText = ItemHeaderLines(tooltip, lines, view)
    elseif unitToken then
        metadata, metadataText = UnitSubtitle(tooltip, data, unitToken, player)
    end
    local levelLeft, levelRight
    if view.levelRow == 2 then
        local left, right = Read(tooltip, "GetLeftLine", 2), Read(tooltip, "GetRightLine", 2)
        if Read(left, "GetText") == view.levelLabel and Read(right, "GetText") == view.levelValue then
            levelLeft, levelRight = left, right
        end
    end
    local canStyleTitle = not isSecret(getter)
    local nativeTitle, titleText
    -- The compact player's name may be drawn by a pre-call without a native lineIndex.
    if canStyleTitle then nativeTitle, titleText = HeaderLine(tooltip, lines[1], player and 1) end
    local size = icon and ((equipment or recipe) and config.equipmentIconSize or config.iconSize)
    local layout = structuredHeader and nativeTitle and (lines[1].lineIndex or (player and 1)) == 1
        and MeasureHeader(view, nativeTitle, metadata or levelLeft, size, unitTooltip)
    local rank, keepNativeHeader
    if (spellTooltip or aura or player) and layout then
        local right = Read(tooltip, "GetRightLine", 1)
        local expected, current = lines[1].rightText, Read(right, "GetText")
        if (Public(expected, "string") and expected ~= "") or Read(right, "IsShown") == true then
            if Public(current, "string") and current ~= "" and Read(right, "IsShown") == true
                and (player or (Public(expected, "string") and WithoutColor(expected) == WithoutColor(current))) then
                rank = StyleHeaderRight(tooltip, view, right, current, layout, aura, player)
            end
            keepNativeHeader = not rank
        end
    end
    local title
    if not keepNativeHeader then
        title = AddHeaderIcon(tooltip, view, nativeTitle, titleText, icon, accent,
            metadata ~= nil or layout and levelLeft ~= nil, quality, layout)
    end
    if rank and not title then return end
    if not title then layout = nil end
    if unitTooltip and not layout then metadata = nil end
    if bound and not layout then metadata, bound = nil, nil end
    view.cosmeticAnchor = bound
    if view.levelRow and not layout then EnlargeItemLevel(tooltip, view) end
    local lateLevel = false
    if layout and levelRight then
        if not DrawLevelBadge(tooltip, view, levelLeft, title, layout, levelRight) then return end
    elseif view.levelValue and not view.levelRow then
        DrawLevelBadge(tooltip, view, metadata, title, layout)
        lateLevel = not view.levelDisplayed
        if bound and lateLevel then return end
        AddDeferredLevel(tooltip, view)
    elseif title and metadata then
        local padding = layout and layout.metadataPadding or metadataPadding
        if not Skin.SetOwnedText(view, metadata, metadataText, padding .. metadataText) and (bound or unitTooltip) then return end
    end
    if title and structuredHeader then
        local styled = HeaderText(tooltip, view, "headerTitle", title, titleText, layout, quality, rank)
        if item and styled and getter == "GetMerchantItem" then view.merchantTitle = title end
        if (rank or unitTooltip) and not styled then return end
        if player then view.refreshPlayerColors = true end
        if bound then
            -- Reserve row two for binding and level. Draw the cosmetic tag in row three in its native color.
            if not HeaderText(tooltip, view, "headerBinding", bound, boundText, layout)
                or not HeaderText(tooltip, view, "cosmeticTag", metadata, metadataText, layout) then return end
        elseif metadata and not lateLevel then
            if not HeaderText(tooltip, view, "headerBinding", metadata, metadataText, layout) and unitTooltip then return end
        end
    end
    local headerRow = metadata or (view.levelRow and Read(tooltip, "GetLeftLine", view.levelRow)) or title
    if layout and not lateLevel then
        view.pendingHeaderRule = layout
        view.headerHeight, view.drawnHeaderHeight = layout.ruleOffset, layout.ruleOffset
        view.header:SetHeight(layout.ruleOffset)
        if not view.compareRequest then DrawItemHeaderRule(tooltip, view) end
    elseif headerRow then Rule(tooltip, view, "headerRule", headerRow, accent, "BOTTOM", -2) end
    if data.type == dataTypes.Item then
        if view.appearanceRow then
            local left = Read(tooltip, "GetLeftLine", view.appearanceRow)
            local right = Read(tooltip, "GetRightLine", view.appearanceRow)
            if Read(left, "GetText") == _G.TRANSMOGRIFY and Read(right, "GetText") == view.appearance then
                HeaderText(tooltip, view, "appearanceLabel", left, _G.TRANSMOGRIFY)
                HeaderText(tooltip, view, "appearanceName", right, view.appearance)
            end
        end
        -- A product can instead carry the leading break in its own title.
        if recipe and layout then
            local first = RecipeBodyStart(lines)
            for i = first, math.min(first + 2, #lines) do
                local product = lines[i]
                if not BlankRecipeRow(product) then
                    if not product.rightText and Public(product.leftText, "string")
                        and Public(product.lineIndex, "number") and product.lineIndex == layout.bodyRow then
                        local trimmed = product.leftText:match("^%s*\n%s*(%S.*)$")
                        local font = trimmed and NativeLine(tooltip, product)
                        if font then Skin.SetOwnedText(view, font, product.leftText, trimmed) end
                    end
                    break
                end
            end
        end
        if statsEnabled then CompactStats(tooltip, view, lines) end
        StyleItemBody(tooltip, view, lines, equipment)
    end
    DrawObjectives(tooltip, view)
    local last = lines[#lines]
    if not lateLevel and last and Public(last.lineIndex, "number") and not view.processingInfo.append then
        local tail = last.lineIndex
        if view.appearanceRow then tail = math.max(tail, view.appearanceRow) end
        if last.type == lineTypes.SellPrice and Public(last.price, "number") and not isSecret(tooltip.isShopping)
            and not tooltip.isShopping then
            tail = tail + ((Public(last.maxPrice, "number") and last.maxPrice >= 1) and 3 or 1)
        end
        -- Repair mode can append more native money rows after the source lines.
        if not (data.type == dataTypes.Item and Public(data.repairCost, "number") and _G.InRepairMode and _G.InRepairMode()) then
            view.footerPreviousRow, view.footerRow = tail, tail + 1
        end
    end
    rendered = rendered + 1
    return true
end

local function OnFinish(tooltip, data)
    if not (enabled or statsEnabled) or isSecret(tooltip) or not targets[tooltip] then return end
    local view = views[tooltip]
    if not view or isSecret(data) or not view.data or view.data ~= data or not PublicTable(view.processingInfo) then return end
    local current = view.processingInfo.tooltipData
    if isSecret(current) or current ~= data then return end
    if Read(tooltip, "GetProcessingTooltipInfo") ~= view.processingInfo
        and Read(tooltip, "GetPrimaryTooltipInfo") ~= view.processingInfo then return end
    if not CanUse(tooltip) then Clear(tooltip, false); return end
    -- If another handler consumed the slot, never drop the public appearance name.
    if view.appearancePending then
        AddAppearance(tooltip, view)
        if view.appearancePending then
            Security.SafeMethod("MouseEnhancement:tooltip-appearance", tooltip, "AddLine",
                _G.TRANSMOGRIFIED_HEADER .. "\n" .. view.appearance, 1, 0.5, 1, true)
        end
    end
    local ok, drawn
    if enabled then ok, drawn = pcall(Finish, tooltip, view, data)
    else ok, drawn = pcall(CompactStats, tooltip, view, data.lines) end
    if ok and drawn then ClearProcessing(view)
    else
        if ok then fallbacks = fallbacks + 1 else failures = failures + 1 end
        local accent = view.artDrawn and view.activeAccent
        AddDeferredLevel(tooltip, view)
        RestoreAppearance(tooltip, view, accent)
    end
end

local function CurrentItemView(tooltip, request, data)
    local view = enabled and views[tooltip]
    if not view or not view.canLayout or not view.processingNineSlice
        or view.data ~= data or request ~= view.processingInfo then return end
    return view
end

-- SetMerchantItem can supply a missing translation after our two header rows were laid out.
function Skin.LocalizeMerchantTitle(tooltip, title, original, localized)
    local view = enabled and views[tooltip]
    if not view or view.merchantTitle ~= title or view.originalText[title] ~= original
        or view.headerLabels[title] ~= view.headerTitle or not CanUse(tooltip) then return end
    local written = view.writtenText[title]
    if not written or Read(title, "GetText") ~= written or written:sub(-#original) ~= original then return end
    local replacement = written:sub(1, #written - #original) .. localized
    if not Skin.SetOwnedText(view, title, localized, replacement) then return end
    view.expectedHeaderText[title] = replacement
    if not Call(view.headerTitle, "SetText", localized) then Clear(tooltip, true) end
end

function Skin.UseItemInfo(tooltip, request, data, info)
    local view = CurrentItemView(tooltip, request, data)
    if view and (info == nil or PublicTable(info)) then
        view.itemInfo, view.itemInfoRead = info, true
    end
end

function Skin.AddItemLevel(tooltip, request, data, label, level)
    local view = CurrentItemView(tooltip, request, data)
    if not view then return false end
    if spacer and (view.appearance or ItemBinding(data.lines)) and type(tooltip.CreateFontString) == "function" then
        view.levelLabel, view.levelValue = label, tostring(level)
        return true
    end
    if not AddLevelLine(tooltip, view, label, tostring(level)) then return false end
    view.levelRow = Read(tooltip, "NumLines")
    view.levelLabel, view.levelValue, view.levelDisplayed = label, tostring(level), true
    return true
end

local function OnObjective(tooltip, line)
    if not enabled or isSecret(tooltip) or tooltip ~= _G.GameTooltip then return end
    local view = views[tooltip]
    if not (view and view.canLayout and view.data and (view.data.type == dataTypes.Unit or view.data.type == dataTypes.Object)
        and view.objectives < maxObjectives
        and Read(tooltip, "GetProcessingTooltipInfo") == view.processingInfo
        and PublicTable(line) and Public(line.leftText, "string")) then return end
    local text = WithoutColor(line.leftText):gsub("|r", "")
    local done, total = text:match("(%d+)%s*/%s*(%d+)%s*$")
    if not done then done, total = text:match("^%s*(%d+)%s*/%s*(%d+)%s+") end
    done, total = tonumber(done), tonumber(total)
    if not (done and total and total > 0 and total < 100000000 and done <= total) then return end
    local objective = Public(line.lineIndex, "number") and Read(tooltip, "GetLeftLine", line.lineIndex)
    local labelWidth = objective and Read(objective, "GetUnboundedStringWidth")
    if not Public(labelWidth, "number") or labelWidth < 14 then return end
    local nextBar = view.objectives + 1
    local bar = view.bars[nextBar]
    if not bar then
        bar = {}
        view.bars[nextBar] = bar
    end
    bar.anchor, bar.width, bar.fraction = objective, math.min(92, labelWidth), done / total
    view.objectives = nextBar
end

local function Objective(tooltip, line)
    if not enabled then return end
    if not pcall(OnObjective, tooltip, line) then failures = failures + 1 end
end

local function OnClear(tooltip)
    Clear(tooltip, false)
    local view = views[tooltip]
    if enabled and tooltip == _G.GameTooltip then
        -- The native data builder resets its primary before clearing. Manual text can retain the prior handler.
        local primary = Read(tooltip, "GetPrimaryTooltipInfo")
        if PublicTable(primary) then
            view = view or GetView(tooltip)
            view.clearedPrimary, view.clearedProcessing = primary, Read(tooltip, "GetProcessingTooltipInfo")
        elseif view then
            view.clearedPrimary, view.clearedProcessing = nil, nil
        end
    end
    if view then view.yieldedBackdrop = nil end
end

local function OnHide(tooltip)
    Clear(tooltip, true)
    local view = views[tooltip]
    if view then view.yieldedBackdrop = nil end
end

local function RegisterDisplay(name)
    local tooltip = _G[name]
    if not tooltip or targets[tooltip] or not CanUse(tooltip) or type(tooltip.HookScript) ~= "function" then return end
    targets[tooltip] = name
    tooltip:HookScript("OnTooltipCleared", OnClear)
    tooltip:HookScript("OnHide", OnHide)
    if name == "GameTooltip" or basicNames[name] then tooltip:HookScript("OnShow", OnNativeShow) end
    if type(_G.hooksecurefunc) == "function" and type(tooltip.Show) == "function" then
        _G.hooksecurefunc(tooltip, "Show", OnShow)
        if name == "EmbeddedItemTooltip" and type(tooltip.SetShown) == "function" then
            _G.hooksecurefunc(tooltip, "SetShown", OnShow)
        end
    end
end

local function Install()
    if installed then return true end
    local processor = _G.TooltipDataProcessor
    dataTypes, lineTypes = _G.Enum and _G.Enum.TooltipDataType, _G.Enum and _G.Enum.TooltipDataLineType
    if not (processor and processor.AllTypes and dataTypes and lineTypes and type(processor.AddTooltipPreCall) == "function"
        and type(processor.AddTooltipPostCall) == "function") then return false end
    local asset = YUI.Assets and YUI.Assets:Component("MouseEnhancement", "tooltip\\title-spacer.tga")
    if asset then
        spacer = asset
        headerPadding = ("|T%s:18:%d|t"):format(asset, config.iconSize + 7)
        tallHeaderPadding = ("|T%s:%d:%d|t"):format(asset, config.iconSize + 4, config.iconSize + 7)
        metadataPadding = ("|T%s:10:%d|t"):format(asset, config.iconSize + 7)
        ribbonTexture = YUI.Assets:Component("MouseEnhancement", "tooltip\\header-ribbon.tga")
    end
    transparent = CreateColor(0.12, 0.096, 0.10, 0)
    local footer = config.footerBackground
    footerTint = CreateColor(footer[1], footer[2], footer[3], footer[4])
    for _, accent in ipairs({ config.neutral, config.spell, config.object, config.unit, config.player,
        config.quality[2], config.quality[3], config.quality[4], config.quality[5] }) do
        gradientColors[accent] = CreateColor(accent[1], accent[2], accent[3], 0.39)
    end
    for i = 1, #names do RegisterDisplay(names[i]) end
    for name in pairs(basicNames) do RegisterDisplay(name) end
    processor.AddTooltipPreCall(processor.AllTypes, OnStart)
    processor.AddTooltipPostCall(processor.AllTypes, OnFinish)
    if spacer and lineTypes.None and lineTypes.EquipSlot and type(processor.AddLinePreCall) == "function"
        and type(processor.AddLinePostCall) == "function" then
        processor.AddLinePreCall(lineTypes.None, ConsumeItemLine)
        if lineTypes.Separator then processor.AddLinePreCall(lineTypes.Separator, ConsumeItemLine) end
        if lineTypes.NestedBlock then processor.AddLinePreCall(lineTypes.NestedBlock, ConsumeItemLine) end
        processor.AddLinePostCall(lineTypes.EquipSlot, AfterEquipSlot)
        canMoveAppearance = true
    end
    if lineTypes.QuestObjective and type(processor.AddLinePostCall) == "function" then
        processor.AddLinePostCall(lineTypes.QuestObjective, Objective)
    end
    if YUI.GUI2 and YUI.GUI2.RegisterThemeObject then YUI.GUI2:RegisterThemeObject(Skin) end
    installed = true
    return true
end

function Skin.Configure(db, featureEnabled)
    local nextEnabled = featureEnabled == true and db.tooltipSkinEnabled == true
    local nextStatsEnabled = featureEnabled == true and db.tooltipStatsEnabled == true and Skin.CompactStats ~= nil
    if (nextEnabled or nextStatsEnabled) and not Install() then return false end
    local clearSkin, clearStats = enabled and not nextEnabled, statsEnabled and not nextStatsEnabled
    if clearStats and Skin.ClearStatCache then Skin.ClearStatCache() end
    enabled, statsEnabled = nextEnabled, nextStatsEnabled
    SyncAuraStyle()
    for tooltip, view in pairs(views) do
        if clearSkin or not (enabled or statsEnabled) or view.cleanupPending then
            Clear(tooltip, true)
        elseif clearStats and view.stats and not RestoreOwnedText(view.stats, true) then
            view.cleanupPending = true
        end
    end
    return true
end

function Skin.GetDiagnostics()
    local active, pendingCleanup = 0, 0
    for _, view in pairs(views) do
        if view.nineSlice or view.artDrawn or view.stats and next(view.stats.originalText) then active = active + 1 end
        if view.cleanupPending then pendingCleanup = pendingCleanup + 1 end
    end
    return { enabled = enabled, statsEnabled = statsEnabled, installed = installed, active = active, pendingCleanup = pendingCleanup,
        lastUseLayout = lastUseLayout,
        auraStyle = auraStyle, auraStylePending = auraPending == true,
        rendered = rendered, basicRendered = basicRendered, fallbacks = fallbacks, failures = failures,
        comparisonDraws = comparisonDraws, comparisonMerges = comparisonMerges }
end

function Skin.HasCompactFooter(tooltip)
    if isSecret(tooltip) then return false end
    local view = enabled and views[tooltip]
    return view and view.artDrawn == true
end
