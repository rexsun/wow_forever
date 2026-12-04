local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local S, GUI = YUI.Settings, YUI.GUI2
local Form = GUI and GUI.Form
if not (S and Form) then return end

local Style = GUI.FontStyle
local hasFontStyle = Style and Style.Register and Form.CreateFontStyle
local namespace = "YQuestTracker"
local roles = { "heading", "section", "title", "objective" }
local dynamicColors = { section = "font.sectionColor", title = "font.difficultyColor", objective = "font.progressColor" }
local settingsIcon = "Interface\\Icons\\INV_Misc_Note_01"
local fontGeneration = 0

local function T(key)
    return P:T(key)
end

local function ResolveFont(font)
    local fallback = GUI:GetFont("font.family.body")
    if font == nil or font == "" then return fallback end
    return Style.FontPath(font, fallback)
end

local function FontValue(style, defaults, attribute)
    local value = style[attribute]
    if value == nil then value = defaults[attribute] end
    if attribute == "font" then return ResolveFont(value) end
    return Style.Copy(value)
end

local function CaptureFontStyles()
    local config = P:GetConfig()
    local fonts = config and config.fonts
    if not fonts or config == P.Defaults then return end

    local generation = fontGeneration
    local defaults = P.Defaults.fonts
    local group = { label = T("product.title"), targets = {} }
    local targets, bound = {}, {}
    for _, role in ipairs(roles) do
        local style, default = fonts[role], defaults[role]
        local dynamic = dynamicColors[role]
        local target = {
            id = role, label = T("font." .. role), minSize = 8, maxSize = 24,
            capabilities = { font = true, size = true, outline = true, shadow = true, monochrome = true, color = not dynamic },
            parent = function(attribute) return FontValue(default, default, attribute) end,
        }
        local capabilities = target.capabilities
        target.read = function()
            local values = {}
            for attribute, supported in pairs(capabilities) do
                if supported then values[attribute] = FontValue(style, default, attribute) end
            end
            return values
        end
        if dynamic then
            target.colorInfo = function() return { mode = "dynamic", dynamic = true, hint = T(dynamic) } end
        end
        targets[role], bound[role] = target, style
        group.targets[#group.targets + 1] = target
    end

    function group.current()
        if generation ~= fontGeneration or P:GetConfig() ~= config or config.fonts ~= fonts then return false end
        for _, role in ipairs(roles) do
            if fonts[role] ~= bound[role] then return false end
        end
        return true
    end

    function group.snapshot(role)
        local snapshot = {}
        for attribute, supported in pairs(targets[role].capabilities) do
            if supported then snapshot[attribute] = Style.Copy(bound[role][attribute]) end
        end
        return snapshot
    end

    function group.apply(changes)
        if not group.current() then return false, "stale" end
        for role, patch in pairs(changes) do
            local target = targets[role]
            if not target then return false, "stale" end
            local attributes = {}
            for attribute in pairs(patch.values or {}) do
                if not target.capabilities[attribute] then return false, "unsupported" end
                attributes[attribute] = true
            end
            if next(attributes) then
                local valid, reason = Style.Validate(target, patch.values, attributes)
                if not valid then return false, reason end
            end
            for attribute in pairs(patch.reset or {}) do
                if not target.capabilities[attribute] then return false, "unsupported" end
            end
        end

        for role, patch in pairs(changes) do
            local style, default = bound[role], defaults[role]
            for attribute, value in pairs(patch.values or {}) do
                if attribute == "color" then
                    style.color = { Style.ColorRGBA(value) }
                else
                    style[attribute] = value
                end
            end
            for attribute in pairs(patch.reset or {}) do
                if attribute == "color" then style.color = nil
                else style[attribute] = Style.Copy(default[attribute]) end
            end
        end
        P:ConfigChanged()
        return true
    end

    function group.restore(snapshots, attributes)
        if not group.current() then return false, "stale" end
        for role in pairs(snapshots) do
            if not targets[role] then return false, "stale" end
        end
        for role, snapshot in pairs(snapshots) do
            for attribute, supported in pairs(targets[role].capabilities) do
                if supported and (not attributes or attributes[attribute]) then
                    bound[role][attribute] = Style.Copy(snapshot[attribute])
                end
            end
        end
        P:ConfigChanged()
        return true
    end

    return group
end

if hasFontStyle then
    Style:Register(P.PRODUCT_ID, CaptureFontStyles)
    function P:InvalidateFontBindings()
        Style:CloseForProvider(self.PRODUCT_ID)
        fontGeneration = fontGeneration + 1
    end
    if YUI.Event and YUI.Event.On then
        YUI.Event:On("YUI_MODULE_DISABLED", function(id)
            if id == P.PRODUCT_ID then P:InvalidateFontBindings() end
        end, S, { moduleId = "settings.core" })
    end
end

local function Bind(field, key)
    field.searchKey = "settings." .. key
    field.label = T(field.searchKey)
    field.get = function() return P:GetConfig()[key] end
    field.set = field.set or function(value)
        local config = P:GetConfig()
        if config == P.Defaults or config[key] == value then return end
        config[key] = value
        P:ConfigChanged()
    end
    return field
end

local function Slider(key, min, max)
    return Bind({
        type = "slider", min = min, max = max, step = 1,
        labelPosition = "left", minControlWidth = 132, inputWidth = 44,
    }, key)
end

local function Dropdown(key, values, span)
    local options = {}
    for _, value in ipairs(values) do
        options[#options + 1] = { value = value, text = T("settings." .. key .. "." .. value) }
    end
    return Bind({ type = "dropdown", layoutPreset = "inlineSelector", options = options, span = span }, key)
end

local function SectionColor(key)
    local searchKey = "settings.sectionColor." .. key
    return {
        type = "color", layoutPreset = "compactColor", hasAlpha = true,
        label = T(searchKey), searchKey = searchKey, default = P.Defaults.sectionColors[key],
        get = function() return P:GetSectionColor(key) end,
        set = function(value) P:SetSectionColor(key, value) end,
    }
end

local function ProgressColor(key)
    local searchKey = "settings.progressColor." .. key
    return {
        type = "color", layoutPreset = "compactColor", hasAlpha = true,
        label = T(searchKey), searchKey = searchKey, default = P.Defaults.progressColors[key],
        get = function() return P:GetProgressColor(key) end,
        set = function(value) P:SetProgressColor(key, value) end,
    }
end

local function AddSection(options, key, fields)
    options[#options + 1] = { type = "divider", label = T(key), searchKey = key, alignLeft = true }
    options[#options + 1] = {
        type = "custom", retainedFields = fields,
        render = function(parent, x, y, width)
            local _, gridWidth, gridHeight = S:RenderAlignedFields(parent, {
                x = x, y = y, width = width, columns = 2, labelPosition = "top", fields = fields,
            })
            return gridWidth, gridHeight
        end,
    }
end

local function Render(parent)
    local options = { {
        type = "custom",
        render = function(container, x, y, width)
            local header = GUI:CreateFrame(container, { width = width, height = 32 })
            header:SetPoint("TOPLEFT", x, y)
            local title = GUI:CreateText(header, T("product.title"), "font.size.title", "color.text.heading")
            title:SetPoint("LEFT", 0, 0)
            local badge = GUI.Data:CreateBadge(header, {
                text = YUI.Locale:Get("Core")["settings.general.beta.label"],
                tone = "orange", variant = "solid", height = 22, paddingX = 8,
            })
            badge:SetPoint("LEFT", title, "RIGHT", 10, 0)
            return width, 32
        end,
    } }
    AddSection(options, "settings.list", {
        Slider("width", 150, 600), Slider("height", 100, 1200),
        Dropdown("scrollbarMode", { "hover", "always", "never" }),
        Dropdown("collapsedHeaderSide", { "right", "left" }),
        Bind({ type = "checkbox" }, "smoothScroll"),
        Slider("smoothScrollStep", 20, 100),
    })
    AddSection(options, "settings.progressBar", {
        Bind({ type = "checkbox" }, "showProgressBar"),
        Bind({ type = "checkbox", tooltip = T("settings.progressBarEnabled.tooltip") }, "progressBarEnabled"),
        Dropdown("progressMode", { "capacity", "area" }),
        Bind({ type = "checkbox", tooltip = T("settings.progressShowCompleted.tooltip") }, "progressShowCompleted"),
        Slider("progressBarHeight", 1, 12), Slider("progressBarOffset", 0, 20),
        Bind({ type = "texture", layoutPreset = "inlineSelector" }, "progressBarTexture"),
        Bind({ type = "checkbox" }, "progressBarShadow"),
        ProgressColor("line"), ProgressColor("track"), ProgressColor("fill"), ProgressColor("done"),
    })
    AddSection(options, "settings.items", {
        Dropdown("itemLayout", { "side", "row", "above", "below" }),
        Dropdown("itemSide", { "left", "right" }), Slider("itemSize", 16, 40),
    })
    AddSection(options, "settings.taskDisplay", {
        Dropdown("displayMode", { "standard", "minimal" }, "full"),
        Slider("questGap", 0, 20), Slider("objectiveGap", 0, 10),
        Bind({ type = "checkbox" }, "wrapTitles"), Bind({ type = "checkbox" }, "wrapObjectives"),
        Bind({ type = "checkbox" }, "focusFirst"), Bind({ type = "checkbox" }, "completionMark"),
        Bind({ type = "checkbox" }, "linkNavigation"), Bind({ type = "checkbox" }, "showQuestTooltipActions"),
        Bind({ type = "checkbox" }, "showQuestTooltipID"), Bind({ type = "checkbox" }, "showQuestTypeIcons"),
        Bind({ type = "checkbox", set = function(value) P:SetQuestCompletionOutput(value) end }, "showQuestCompletionOutput"),
    })
    if hasFontStyle then
        local fields = {}
        for _, role in ipairs(roles) do
            local key = P.PRODUCT_ID .. ":" .. role
            fields[#fields + 1] = {
                type = "custom", label = T("font." .. role), searchKey = "font." .. role,
                labelPosition = "left", minControlWidth = Style.MIN_CONTROL_WIDTH,
                render = function(owner, _, width)
                    return Form:CreateFontStyle(owner, { key = key, width = width })
                end,
            }
        end
        AddSection(options, "settings.typography", fields)
    end
    AddSection(options, "settings.sectionColors", {
        SectionColor("current"), SectionColor("remote"), SectionColor("dungeon"), SectionColor("pinned"),
    })

    if Form.RefreshRetainedValues then
        if not parent.yquesttrackerOptions then
            parent:HookScript("OnShow", function(page)
                Form:RefreshRetainedValues(page, page.yquesttrackerOptions)
            end)
            if hasFontStyle then
                parent:HookScript("OnHide", function() P:InvalidateFontBindings() end)
            end
        end
        parent.yquesttrackerOptions = options
        parent.yuiRetainedBindings = {}
    end
    S:RenderConfig(parent, options)
end

local function EnsureNavigationOrder()
    local order = S.ModuleOrder
    if not order then return end
    for index = #order, 1, -1 do
        if order[index] == P.SETTINGS_ENTRY then table.remove(order, index) end
    end
    local fallback = #order + 1
    for index, id in ipairs(order) do
        if id == "ychat.settings" then
            table.insert(order, index + 1, P.SETTINGS_ENTRY)
            return
        end
        if fallback == #order + 1 and (id == "suite.settings.sound" or id == "settings.appearance") then
            fallback = index
        end
    end
    -- Reserve the Chat position when its settings file loads later.
    table.insert(order, fallback, "ychat.settings")
    table.insert(order, fallback + 1, P.SETTINGS_ENTRY)
end

EnsureNavigationOrder()
S:RegisterModule(T("product.title"), settingsIcon, Render, {
    id = P.SETTINGS_ENTRY, product = P.PRODUCT_ID, scope = P.PRODUCT_ID, suiteOnly = true,
    titleKey = "product.title", titleNamespace = namespace,
    navTitleKey = "product.nav", navTitleNamespace = namespace,
    navToggle = { moduleId = P.PRODUCT_ID },
})

if S.Search then
    S.Search:RegisterCatalog(P.SETTINGS_ENTRY, namespace, nil, table.concat({
        "settings.width settings.height settings.scrollbarMode settings.collapsedHeaderSide settings.smoothScroll",
        "settings.smoothScrollStep",
        "settings.progressBar settings.showProgressBar settings.progressBarEnabled settings.progressMode settings.progressShowCompleted",
        "settings.progressBarHeight settings.progressBarOffset settings.progressBarTexture settings.progressBarShadow",
        "settings.progressColor.line settings.progressColor.track settings.progressColor.fill settings.progressColor.done",
        "settings.itemLayout settings.itemSide settings.itemSize",
        "settings.displayMode settings.questGap settings.objectiveGap settings.wrapTitles settings.wrapObjectives settings.focusFirst settings.completionMark",
        "settings.linkNavigation settings.showQuestTooltipActions settings.showQuestTooltipID settings.showQuestTypeIcons settings.showQuestCompletionOutput",
        hasFontStyle and "font.heading font.section font.title font.objective" or "",
        "settings.sectionColors settings.sectionColor.current settings.sectionColor.remote settings.sectionColor.dungeon settings.sectionColor.pinned",
    }, " "))
end
