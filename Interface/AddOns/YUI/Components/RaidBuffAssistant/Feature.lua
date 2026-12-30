local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local G, L, Components = YUI.GUI2, A.L, YUI.Components
local MODULE, LAYOUT = "component.raidbuffassistant", "yui.component.raidbuffassistant"
local anchorHost, dock, titleButton

-- 常驻条可能比团队框架窄。展开时避开整块团队框架，避免遮住最右列。
function A:PanelHost()
    if self.preview then return self.inlinePreview and self.previewDock or self.previewFrame end
    if anchorHost and anchorHost.GetPoint then
        local _, relative = anchorHost:GetPoint(1)
        if relative and relative ~= UIParent and relative.GetWidth and relative:IsShown()
            and relative:GetWidth() * relative:GetEffectiveScale() > self.anchor:GetWidth() * self.anchor:GetEffectiveScale() then
            return relative
        end
    end
    return self.anchor
end

function A:PrepareAnchor()
    if self.anchor then return end
    anchorHost = G:CreateFrame(UIParent, { width = 288, height = 36, mouse = false })
    anchorHost:SetClampedToScreen(true)
    anchorHost:SetPoint("LEFT", UIParent, "LEFT", 36, -100)
    self.anchor = G:CreateFrame(anchorHost, { width = 288, height = 36, mouse = false })
    self.anchor:Hide()
    if YUI.Layout then
        YUI.Layout:RegisterFrame(LAYOUT, {
            frame = anchorHost, title = L.name, category = "component", movable = true, snap = true,
            anchorTargets = { "UIParent", "ChatFrame1", "@YUI.RaidFrame", "@YUI.PartyFrame" },
            -- 定位宿主常驻，不能用它的显隐判断是否已经在团里。预览和编辑也不依赖真实团队。
            isAnchorExpected = function(target)
                if target ~= "@YUI.RaidFrame" then return true end
                return A.active == true and A.showing == true and not A.preview and not A.editLayout and IsInRaid()
            end,
            defaultPlacement = function()
                -- 主聊天框正文上方还留有标签和聊天快捷条。左侧对齐，图标减少时起点不动。
                return { version = 1, anchor = { point = "BOTTOMLEFT", relative = "ChatFrame1", relativePoint = "TOPLEFT" },
                    offset = { x = 0, y = 52 } }
            end,
            fallbackPlacement = function()
                return { version = 1, anchor = { point = "LEFT", relative = "UIParent", relativePoint = "LEFT" },
                    offset = { x = 36, y = -100 } }
            end,
            isEnabled = function() return A.active and not A.inBattleground end,
            onEnterEditMode = function() A:SetLayoutPreview(true) end,
            onExitEditMode = function() A:SetLayoutPreview(false) end,
            openPluginSettings = function() A:Settings() end,
        })
    end
end

function A:RefreshLayout()
    if YUI.Layout and not YUI.API.Security.InCombatLockdown() then YUI.Layout:RefreshFrame(LAYOUT) end
end

function A:Fit(w, h)
    self.anchor:SetSize(w, h)
    if not self.preview then
        anchorHost:SetSize(w, h)
        self:RefreshLayout()
    end
end

local function PreviewText()
    return A.preview and L.stop or L.start
end

local function UpdateDock()
    if titleButton then titleButton:SetText(PreviewText()) end
    if not A.previewDock then return end
    local expanded = A.preview and not A.inlinePreview
    dock.hint:SetShown(not A.inlinePreview)
    dock.hint:SetText(expanded and L.demo or L.previewHint)
    dock.team:SetText(expanded and L.backBar or L.teamDemo)
end

function A:Mount(demo)
    local anchor = self.anchor
    anchor:ClearAllPoints()
    if self.inlinePreview then
        anchor:SetParent(self.previewDock)
        anchor:SetPoint("CENTER", self.previewDock, "CENTER", -59, 10)
    elseif demo then
        anchor:SetParent(self.previewFrame)
        anchor:SetPoint("TOP", self.previewFrame, "BOTTOM", 0, -6)
    else
        anchor:SetParent(anchorHost)
        anchor:SetPoint("CENTER", anchorHost, "CENTER")
        self:Fit(anchor:GetWidth(), anchor:GetHeight())
    end
    anchor:SetShown(self.showing == true or demo)
    UpdateDock()
end

local Feature = {
    id = A.key, name = L.name, description = L.description, default = false, isBeta = true,
    tags = { "战斗辅助" }, order = 203,
    settingsMode = "inline", product = A.product, storageKey = A.key, toolboxManaged = true,
    sourceRoot = "Components\\RaidBuffAssistant", versions = { "forever" },
    assetFolders = { "Components\\RaidBuffAssistant\\Media" },
    modSwitchImage = "modswitch\\raidbuffassistant-bg.png", modSwitchImageCrop = false,
    callback = function(enabled)
        if enabled then YUI.Module:Enable(MODULE) else YUI.Module:Disable(MODULE) end
    end,
}

function Feature:GetSettingsTitleAction()
    return {
        getText = PreviewText,
        bind = function(button) titleButton = button end,
        onClick = function() A:TogglePreview() end,
    }
end

function Feature:OnSettingsLeave()
    if A.preview then A:TogglePreview() end
    titleButton, A.previewDock = nil, nil
end

-- 同一条常驻条在布局锚点、设置页和模拟团队间切换，调节时不复制或重新扫描团队。
local function RenderPreview(parent, x, y, width)
    width = math.min(658, width)
    if not dock then
        dock = G:CreatePanel(parent, { width = width, height = 80, surface = "color.surface.sunken",
            border = "color.border.default" })
        dock.gui2RetainOnClear = true
        dock.hint = G:CreateText(dock, "", 13, "color.text.secondary", "CENTER")
        dock.hint:SetPoint("CENTER", -59, 10)
        dock.legend = G:CreateText(dock, L.legend, "font.size.sm", "color.text.secondary", "CENTER")
        dock.legend:SetPoint("BOTTOM", -59, 7)
        dock.team = G:CreateButton(dock, L.teamDemo, 106, 28, { variant = "secondary" })
        dock.team:SetPoint("RIGHT", -10, 0)
        dock.team:SetScript("OnClick", function() A:ToggleDemoTeam() end)
    else
        dock:ClearAllPoints()
        dock:SetParent(parent)
        dock:SetWidth(width)
    end
    dock.hint:SetWidth(width - 144)
    dock:SetPoint("TOPLEFT", x, y)
    A.previewDock = dock
    UpdateDock()
    dock:Show()
    return width, 80
end

local function Field(key, field)
    field.width = 320
    field.get = function() return A:Config()[key] end
    field.set = function(value)
        local cfg = A:Config()
        if cfg[key] == value then return end
        cfg[key] = value
        A:Config()
        if key == "visibility" then A:Check(true)
        elseif key == "readyCheck" then A:ReadyOptionChanged()
        elseif key == "skinId" then A:Refresh()
        elseif not A.buffs[key] or (A.editLayout and not A.draft) then A:RefreshStrip()
        elseif A.showing then
            -- 检查开关只影响这一项，不动手动留空的其他增益或骑士草稿。
            if not A.buffs[key].blessing then
                local nextPlan = A:BuildPlan(A.draft, false)
                A.draft.regular[key], A.draft.pins[key] = nextPlan.regular[key], nextPlan.pins[key]
                if not A.published then
                    A.live.regular[key], A.live.pins[key] = nextPlan.regular[key], nextPlan.pins[key]
                end
            end
            A:UpdateState()
        end
    end
    return field
end

local function PreviewReady()
    if not A.preview then A:TogglePreview() end
    if A.preview then A:ShowReady() end
end

local function Choice(key, choices)
    return Field(key, { type = "dropdown", label = L[key], options = choices,
        inlineLabel = true, labelWidth = 120, controlWidth = 200, gap = 0, labelJustifyH = "LEFT" })
end

local function Slider(key, low, high)
    return Field(key, { type = "slider", label = L[key], min = low, max = high, step = 1,
        inlineLabel = true, labelWidth = 120, controlWidth = 200, gap = 0, labelJustifyH = "LEFT",
        inline = true, inputWidth = 48 })
end

function Feature:GetOptions()
    A:Config()
    local choices = {}
    for _, key in ipairs({ "raid", "instance", "raidOnly", "group", "always" }) do
        choices[#choices + 1] = { value = key, text = L[key] }
    end
    local skins = G.IconSkins and G.IconSkins:GetOptions(nil, false, true) or {}
    table.insert(skins, 1, { value = "theme", text = L.theme })
    local options = {
        { type = "divider", label = L.appearance, alignLeft = true, width = 658 },
        { type = "custom", render = RenderPreview },
        { type = "row", gap = 18, children = { Choice("visibility", choices), Choice("skinId", skins) } },
        { type = "row", gap = 18, children = { Slider("iconSize", 20, 44), Slider("iconGap", 0, 16) } },
        { type = "row", gap = 18, children = { Slider("countSize", 10, 22), Slider("blessingGap", 0, 20) } },
        { type = "row", gap = 18, children = {
            Field("readyCheck", { type = "checkbox", label = L.readyCheck }),
            { type = "button", label = L.previewReady, width = 150, onClick = PreviewReady },
        } },
        { type = "text", label = L.help, colorKey = "color.text.secondary" },
        { type = "divider", label = L.checks, alignLeft = true, width = 658 },
    }
    for i, key in ipairs(A.keys) do
        if i % 2 == 1 then options[#options + 1] = { type = "row", gap = 18, children = {} } end
        local children = options[#options].children
        children[#children + 1] = Field(key, { type = "checkbox", label = A.buffs[key].label })
    end
    return options
end

function Feature:GetStats() return A:GetStats() end

YUI.Module:Register({
    id = MODULE, owner = A, product = A.product,
    dependencies = { "core.db", "core.event", "core.locale", "core.api" },
    getEnabled = function() return Components:IsEnabled(A.key) end,
    OnEnable = function() A:Activate(true) end,
    OnDisable = function() A:Activate(false) end,
    OnProfileChanged = function()
        -- 开关变化由模块调度器紧接着处理；同状态切档仍需重新读取配置并结束预览。
        local enabled = Components:IsEnabled(A.key)
        if enabled == A.active then A:Activate(enabled) end
    end,
})
Components:RegisterFeature(A.key, Feature)
