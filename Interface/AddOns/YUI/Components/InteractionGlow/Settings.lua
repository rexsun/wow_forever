local ADDON_NAME, addon = ...
local YUI = _G.YUI or addon
local Glow = YUI and YUI.InteractionGlow
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not Glow or (bootstrap and bootstrap.productEnabled == false) then return end
local GUI = YUI.GUI2
local Form = GUI.Form
local L = YUI.Locale:Get("InteractionGlow")

local COLUMNS, TILE_HEIGHT, TILE_GAP = 5, 34, 6
local ROW_HEIGHT, CATEGORY_TOP, CATEGORY_TEXT_INSET = 28, 68, 46
local FIELDS_HEIGHT = CATEGORY_TOP + 24 + #Glow.CATEGORIES * ROW_HEIGHT
local STAGE_INSET, STAGE_TOP, STAGE_BOTTOM, STAGE_BORDER = 10, 40, 24, 1
local STAGE_HEIGHT = FIELDS_HEIGHT - STAGE_TOP - STAGE_BOTTOM
local COLUMN_GAP = 16
-- Fit the full pillar and landing halo inside the preview with room at both ends.
local PILLAR_ASCENT, PILLAR_DESCENT, PILLAR_PADDING = 301, 39, 8
local PILLAR_SCALE = (STAGE_HEIGHT - 2 * PILLAR_PADDING) / (PILLAR_ASCENT + PILLAR_DESCENT)
local PILLAR_BOTTOM_OFFSET = PILLAR_PADDING + PILLAR_DESCENT * PILLAR_SCALE
local SCENE_ATLAS = "AlliedRace-UnlockingFrame-ModelBackground-Earthen"
local FALLBACK_SCENE, FALLBACK_ASPECT = 340663, 2 -- Dire Maul dungeon background.
local CATEGORY_ATLASES = {
    ore = "Professions_Tracking_Ore",
    herb = "Professions_Tracking_Herb",
    quest = "QuestLegendaryTurnin",
    chest = "VignetteLoot",
    bobber = "Fishing-Hole",
    book = "Profession",
}

local function ColorHex(r, g, b)
    return ("#%02X%02X%02X"):format(
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function StyleName(style)
    return L["style." .. style]
end

local function CreatePage(container)
    local page = GUI:CreateFrame(container)
    page:Hide()
    local fields = GUI:CreateFrame(page, { height = FIELDS_HEIGHT })
    fields:SetPoint("TOPLEFT")
    local preview = GUI:CreatePanel(page, {
        height = FIELDS_HEIGHT, surface = "color.surface.panel", border = "color.border.subtle",
    })
    local styles = GUI:CreateFrame(page)
    local rows, tiles, categoryOptions = {}, {}, {}
    local selectedCategory = "quest"
    local markedCategory, markedStyle
    local visual, visualAnchor, visualStyle, visualR, visualG, visualB

    local enableLabel = GUI:CreateText(fields, L["settings.enable"], "font.size.md", "color.text.heading")
    enableLabel:SetPoint("TOPLEFT", fields, "TOPLEFT", 0, -4)
    local enable = Form:CreateSwitch(fields, {
        width = 36, height = 20, variant = "compact",
        set = function(value) Glow:SetDisplayEnabled(value) end,
        tooltip = L["settings.nativeSetup"],
    })
    enable:SetPoint("TOPRIGHT", fields, "TOPRIGHT", 0, -7)
    local protectLabel = GUI:CreateText(fields, L["settings.protectCharacter"], "font.size.md", "color.text.heading")
    protectLabel:SetPoint("TOPLEFT", fields, "TOPLEFT", 0, -32)
    local protect = Form:CreateSwitch(fields, {
        width = 36, height = 20, variant = "compact",
        set = function(value) Glow:SetProtectCharacter(value) end,
        tooltip = L["settings.protectCharacterHint"],
    })
    protect:SetPoint("TOPRIGHT", fields, "TOPRIGHT", 0, -35)
    local categoryList = GUI:CreateFrame(fields, { height = 24 + #Glow.CATEGORIES * ROW_HEIGHT })
    categoryList:SetPoint("TOPLEFT", fields, "TOPLEFT", 0, -CATEGORY_TOP)
    categoryList:SetPoint("TOPRIGHT", fields, "TOPRIGHT", 0, -CATEGORY_TOP)
    local categoriesLabel = GUI:CreateText(categoryList, L["settings.categories"], "font.size.md", "color.text.accent")
    categoriesLabel:SetPoint("TOPLEFT")

    local previewTitle = GUI:CreateText(preview, L["settings.preview"], "font.size.md", "color.text.heading")
    previewTitle:SetPoint("LEFT", preview, "TOPLEFT", 10, -19)
    local stage = GUI:CreatePanel(preview, {
        surface = "color.surface.sunken", border = "color.border.subtle",
    })
    stage:SetPoint("TOPLEFT", preview, "TOPLEFT", STAGE_INSET, -STAGE_TOP)
    stage:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", -STAGE_INSET, STAGE_BOTTOM)
    stage:SetClipsChildren(true)
    local sceneInfo = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(SCENE_ATLAS)
    local scene = GUI:CreateTexture(stage, {
        atlas = sceneInfo and SCENE_ATLAS or nil,
        texture = not sceneInfo and FALLBACK_SCENE or nil,
        layer = "BACKGROUND",
    })
    local sceneAspect = sceneInfo and sceneInfo.width / sceneInfo.height or FALLBACK_ASPECT
    local sceneLeft, sceneRight, sceneTop, sceneBottom = 0, 1, 0, 1
    if sceneInfo then
        sceneLeft, sceneRight = sceneInfo.leftTexCoord, sceneInfo.rightTexCoord
        sceneTop, sceneBottom = sceneInfo.topTexCoord, sceneInfo.bottomTexCoord
    end
    scene:SetPoint("TOPLEFT", stage, "TOPLEFT", STAGE_BORDER, -STAGE_BORDER)
    scene:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", -STAGE_BORDER, STAGE_BORDER)
    if GUI.AddCornerLayer then GUI:AddCornerLayer(stage, scene) end
    local previewStyle = GUI:CreateText(preview, "", "font.size.sm", "color.text.accent")
    previewStyle:SetPoint("BOTTOMLEFT", preview, "BOTTOMLEFT", 10, 8)
    local previewColor = GUI:CreateText(preview, "", "font.size.sm", "color.text.secondary")
    previewColor:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", -10, 8)

    local function UpdatePreview(category, color)
        local style = category.style
        local label = StyleName(style)
        if style == "random" then
            style = Glow.ResolveStyle and Glow:ResolveStyle(style, "settings:" .. selectedCategory)
            if not style or style == "random" then style = Glow.STYLE_ORDER[1] end
            label = label .. " · " .. StyleName(style)
        end
        previewStyle:SetText(label)
        previewColor:SetText(L["category." .. selectedCategory] .. " · " .. ColorHex(color.r, color.g, color.b))
        if not page:IsVisible() then return end
        if not visual then
            visualAnchor = GUI:CreateFrame(stage, { width = 1, height = 1, mouse = false })
            visual = Glow.CreateVisual(visualAnchor, "preview")
            visual.frame:SetPoint("CENTER", visualAnchor, "CENTER")
            visual:SetAlpha(1)
        end
        if style ~= visualStyle or color.r ~= visualR or color.g ~= visualG or color.b ~= visualB then
            if style ~= visualStyle then
                local pillar = style == "pillar"
                visual.frame:SetScale(pillar and PILLAR_SCALE or 1)
                visualAnchor:ClearAllPoints()
                visualAnchor:SetPoint("CENTER", stage, pillar and "BOTTOM" or "CENTER", 0,
                    pillar and PILLAR_BOTTOM_OFFSET or 0)
            end
            visual:SetStyle(style, color.r, color.g, color.b)
            visualStyle, visualR, visualG, visualB = style, color.r, color.g, color.b
        end
        if not visual.frame:IsShown() then visual:Play() end
    end

    local stylesTitle = GUI:CreateText(styles, "", "font.size.md", "color.text.accent")
    stylesTitle:SetPoint("TOPLEFT", styles, "TOPLEFT", 0, -6)
    local applied = GUI:CreateText(styles, "", "font.size.sm", "color.text.secondary")
    applied:SetPoint("BOTTOMLEFT", styles)

    local apply
    local function RefreshSelection(categories)
        local category = categories[selectedCategory]
        if markedStyle ~= category.style then
            if tiles[markedStyle] then tiles[markedStyle]:SetSelected(false) end
            markedStyle = category.style
            tiles[markedStyle]:SetSelected(true)
        end
        local canApply = false
        for _, kind in ipairs(Glow.CATEGORIES) do
            if categories[kind].style ~= category.style then
                canApply = true
                break
            end
        end
        apply:SetDisabled(not canApply)
        stylesTitle:SetText(L["settings.styles"]:format(L["category." .. selectedCategory]))
        UpdatePreview(category, category.color)
    end

    local previewObject
    local function SelectCategory(kind)
        if markedCategory ~= kind then
            if markedCategory then rows[markedCategory].style:SetSelected(false) end
            markedCategory = kind
            rows[kind].style:SetSelected(true)
        end
        selectedCategory = kind
        previewObject:SetValue(kind, true)
        applied:SetText("")
        RefreshSelection(Glow:GetSettings().categories)
    end

    local objectLabel = GUI:CreateText(preview, L["settings.edit_object"], "font.size.sm", "color.text.secondary")
    previewObject = Form:CreateDropdown(preview, {
        width = 103, height = 24, options = categoryOptions, set = SelectCategory,
        tooltip = L["settings.edit_object"],
    })
    previewObject:SetPoint("TOPRIGHT", preview, "TOPRIGHT", -10, -7)
    objectLabel:SetPoint("RIGHT", previewObject, "LEFT", -8, 0)

    for index, kind in ipairs(Glow.CATEGORIES) do
        local name = L["category." .. kind]
        categoryOptions[index] = { value = kind, text = name }
        local row = GUI:CreateFrame(categoryList, { height = ROW_HEIGHT })
        local offset = -24 - (index - 1) * ROW_HEIGHT
        row:SetPoint("TOPLEFT", categoryList, "TOPLEFT", 0, offset)
        row:SetPoint("TOPRIGHT", categoryList, "TOPRIGHT", 0, offset)
        local checkbox = Form:CreateCheckbox(row, {
            text = name, height = ROW_HEIGHT,
            set = function(value) Glow:SetCategoryEnabled(kind, value) end,
        })
        checkbox:SetPoint("LEFT")
        local icon = GUI:CreateTexture(checkbox, { atlas = CATEGORY_ATLASES[kind], width = 16, height = 16 })
        icon:SetPoint("LEFT", checkbox, "LEFT", 24, 0)
        checkbox.text:ClearAllPoints()
        checkbox.text:SetPoint("LEFT", checkbox, "LEFT", CATEGORY_TEXT_INSET, 0)
        local function RefreshColor(color)
            row.hex:SetText(ColorHex(color.r, color.g, color.b))
            if selectedCategory == kind then UpdatePreview(Glow:GetSettings().categories[kind], color) end
        end
        local picker = Form:CreateColorPicker(row, {
            width = 32, height = 24, field = true, hasAlpha = false,
            default = Glow:GetDefaultCategoryColor(kind),
            tooltip = L["settings.color"]:format(name),
            preview = function(value) RefreshColor({ r = value[1], g = value[2], b = value[3] }) end,
            set = function(value)
                Glow:SetCategoryColor(kind, value[1], value[2], value[3])
                RefreshColor(Glow:GetSettings().categories[kind].color)
            end,
            cancel = function() RefreshColor(Glow:GetSettings().categories[kind].color) end,
        })
        picker:SetPoint("RIGHT")
        row.hex = GUI:CreateText(row, "", "font.size.sm", "color.text.secondary")
        row.hex:SetPoint("RIGHT", picker, "LEFT", -6, 0)
        local styleButton = Form:CreateButton(row, {
            width = 64, height = 24, tone = "neutral", fontSizeKey = "font.size.md",
            textLeftPadding = 3, textRightPadding = 3,
            tooltip = L["settings.edit_style"]:format(name),
            onClick = function() SelectCategory(kind) end,
        })
        styleButton:SetPoint("RIGHT", picker, "LEFT", -64, 0)
        row.checkbox, row.picker, row.style = checkbox, picker, styleButton
        rows[kind] = row
    end

    apply = Form:CreateButton(styles, {
        text = L["settings.apply_all"], width = 144, height = 26, tone = "neutral",
        onClick = function()
            local style = Glow:GetSettings().categories[selectedCategory].style
            Glow:ApplyStyleToAll(style)
            local categories = Glow:GetSettings().categories
            for kind, row in pairs(rows) do row.style:SetText(StyleName(categories[kind].style)) end
            RefreshSelection(categories)
            applied:SetText(L["settings.applied"]:format(StyleName(style)))
        end,
    })
    apply:SetPoint("TOPRIGHT")

    local swatches = YUI.Assets:Component("InteractionGlow", "style-thumbnails.tga")
    for index, style in ipairs(Glow.STYLE_ORDER) do
        local label = StyleName(style)
        local left, top = ((index - 1) % 4) / 4, math.floor((index - 1) / 4) / 4
        tiles[style] = Form:CreateButton(styles, {
            text = label, height = TILE_HEIGHT, tone = "neutral", fontSizeKey = "font.size.md",
            icon = swatches, iconSize = 20, iconCrop = false,
            iconTexCoords = { left, left + 0.25, top, top + 0.25 },
            iconLeftPadding = 7, iconGap = 5, textRightPadding = 3,
            tooltip = style == "random" and L["settings.random_hint"] or label,
            onClick = function()
                local category = Glow:GetSettings().categories[selectedCategory]
                if style == category.style then return end
                Glow:SetCategoryStyle(selectedCategory, style)
                local categories = Glow:GetSettings().categories
                rows[selectedCategory].style:SetText(StyleName(categories[selectedCategory].style))
                applied:SetText("")
                RefreshSelection(categories)
            end,
        })
        tiles[style].text:SetHeight(20)
        tiles[style].text:SetJustifyV("MIDDLE")
    end

    function page:Layout(width)
        local columns = width >= 650
        local leftWidth = columns and math.floor((width - COLUMN_GAP) * 0.47) or width
        local previewWidth = columns and width - leftWidth - COLUMN_GAP or width
        local topHeight = FIELDS_HEIGHT
        fields:SetWidth(leftWidth)
        preview:ClearAllPoints()
        preview:SetWidth(previewWidth)
        local sceneWidth = math.max(1, previewWidth - 2 * (STAGE_INSET + STAGE_BORDER))
        local sceneHeight = STAGE_HEIGHT - 2 * STAGE_BORDER
        local aspect = sceneWidth / sceneHeight
        local u = (1 - math.min(aspect / sceneAspect, 1)) * (sceneRight - sceneLeft) / 2
        local v = (1 - math.min(sceneAspect / aspect, 1)) * (sceneBottom - sceneTop) / 2
        scene:SetTexCoord(sceneLeft + u, sceneRight - u, sceneTop + v, sceneBottom - v)
        if columns then
            preview:SetPoint("TOPLEFT", fields, "TOPRIGHT", COLUMN_GAP, 0)
        else
            preview:SetPoint("TOPLEFT", fields, "BOTTOMLEFT", 0, -COLUMN_GAP)
            topHeight = topHeight + FIELDS_HEIGHT + COLUMN_GAP
        end
        local checkboxWidth = math.max(CATEGORY_TEXT_INSET + 1, leftWidth - 166)
        for _, row in pairs(rows) do
            row.checkbox:SetWidth(checkboxWidth)
            row.checkbox.text:SetWidth(checkboxWidth - CATEGORY_TEXT_INSET)
        end
        styles:ClearAllPoints()
        styles:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -topHeight - COLUMN_GAP)
        local gridHeight = math.ceil(#Glow.STYLE_ORDER / COLUMNS) * (TILE_HEIGHT + TILE_GAP)
        styles:SetSize(width, 48 + gridHeight)
        local tileWidth = (width - (COLUMNS - 1) * TILE_GAP) / COLUMNS
        for index, style in ipairs(Glow.STYLE_ORDER) do
            local tile = tiles[style]
            local column = (index - 1) % COLUMNS
            local row = math.floor((index - 1) / COLUMNS)
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", styles, "TOPLEFT", column * (tileWidth + TILE_GAP), -32 - row * (TILE_HEIGHT + TILE_GAP))
            tile:SetWidth(tileWidth)
        end
        self:SetSize(width, topHeight + COLUMN_GAP + styles:GetHeight())
    end

    function page:Refresh()
        local settings = Glow:GetSettings()
        enable:SetValue(settings.enabled, true)
        protect:SetValue(settings.protectCharacter, true)
        for kind, row in pairs(rows) do
            local category = settings.categories[kind]
            local color = category.color
            row.checkbox:SetValue(category.enabled, true)
            row.picker:SetValue({ color.r, color.g, color.b, 1 }, true)
            row.hex:SetText(ColorHex(color.r, color.g, color.b))
            row.style:SetText(StyleName(category.style))
        end
        SelectCategory(selectedCategory)
    end

    page:SetScript("OnShow", page.Refresh)
    page:SetScript("OnHide", function()
        if visual then visual:Stop() end
        if GUI.DropdownFrame and GUI.DropdownFrame.anchor == previewObject then
            GUI:CloseDropdown(false)
        end
    end)
    return page
end

local function BuildSettings(container, x, y, width)
    local page = container.interactionGlowSettingsPage
    if not page then
        page = CreatePage(container)
        container.interactionGlowSettingsPage = page
    elseif page:GetParent() ~= container then
        page:SetParent(container)
    end
    page:ClearAllPoints()
    page:SetPoint("TOPLEFT", container, "TOPLEFT", x or 0, y or 0)
    page:Layout(width or container:GetWidth())
    if page:IsVisible() then page:Refresh() else page:Show() end
    return page
end

function Glow:GetOptions()
    return { {
        type = "custom",
        label = L["name"],
        searchKey = "interactionGlow.settings",
        render = function(parent, x, y, width)
            local page = BuildSettings(parent, x, y, width)
            return width, page:GetHeight(), page
        end,
    } }
end
