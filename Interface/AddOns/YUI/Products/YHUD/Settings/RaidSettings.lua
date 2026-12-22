local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
if not (HUD and HUD.Client and HUD.Client.id == "forever"
    and HUD.NormalizeRaidMonitorSettings and HUD.ProfileModel) or HUD.RaidSettings then return end

local Settings = {}
HUD.RaidSettings = Settings

function Settings:IsEnabled()
    local sound = YUI.Sound
    return sound ~= nil and sound.IsRaidMonitorEnabled ~= nil and sound:IsRaidMonitorEnabled() == true
end

local function CanEnable()
    local sound = YUI.Sound
    return sound and not sound.raidFaulted and sound.RaidRules and sound.IsRaidMonitorEnabled and sound.SetRaidMonitorEnabled
end

local function Text(parent, key, size, color, width, y)
    local label = YUI.GUI2:CreateText(parent, HUD:T("raid.panel." .. key), size, color, "CENTER")
    label:SetPoint("TOP", parent, "TOP", 0, -y)
    label:SetWidth(width)
    label:SetWordWrap(true)
    return label
end

-- The disabled view replaces the controls, including their mouse and keyboard targets.
function Settings:CreateEnableGate(parent, compact, request)
    local gui = YUI.GUI2
    local width = compact and 268 or 426
    local gate = gui:CreateFrame(parent, {width=width, height=206})
    gate:SetPoint("CENTER", parent, "CENTER", 0, 23)
    gate.icon = gui:CreateIcon(gate, {icon=gui:GetSettingsIcon("lock"), size=36, crop=false})
    gate.icon:SetPoint("TOP", 0, 0)
    gate.heading = Text(gate, "moduleOffLabel", "font.size.lg", "color.state.warning", width, 48)
    gate.hint = Text(gate, "moduleOff", "font.size.md", "color.text.primary", width, 81)
    gate.enable = gui.Form:CreateButton(gate, {text=HUD:T("raid.panel.moduleEnable"), width=214,
        height=34, tone="accent", onClick=function()
            if gate:IsVisible() and CanEnable() and not self:IsEnabled() then request() end
        end})
    if gui.Form.StyleDialogPrimary then gui.Form:StyleDialogPrimary(gate.enable) end
    gate.enable:SetPoint("BOTTOM", 0, 23)
    Text(gate, "moduleSaved", "font.size.sm", "color.text.secondary", width, 193)
    function gate:Refresh()
        local available = CanEnable()
        self.enable:SetDisabled(not available)
        self.hint:SetText(HUD:T(available and "raid.panel.moduleOff" or "raid.panel.noSound"))
    end
    gate:Hide()
    return gate
end

local function StyleWarning(popup)
    local gui = YUI.GUI2
    local width = popup:GetWidth()
    local warning = gui:CreateTexture(popup, "color.state.error", width-2, 3, "ARTWORK")
    warning:SetPoint("TOP", 0, -1)
    if gui.AddCornerLayer then gui:AddCornerLayer(popup, warning) end
    gui:SetTextColorKey(popup.heading, "color.state.error")
    popup.heading:ClearAllPoints()
    popup.heading:SetPoint("TOP", 0, -20)
    popup.bodyScroll:Hide()
    local y = 58
    for _, line in ipairs({
        {"betaBody", "font.size.lg", "color.state.warning"},
        {"betaAdvice", "font.size.md", "color.text.primary"},
        {"betaData", "font.size.sm", "color.text.secondary"},
    }) do
        local label = Text(popup, line[1], line[2], line[3], width-40, y)
        y = y + label:GetStringHeight() + 13
    end
    popup:SetHeight(y + 59)
    popup.ok:SetSize(216, 34)
    if gui.Form.StyleDialogPrimary then gui.Form:StyleDialogPrimary(popup.ok) end
    popup.cancel:SetSize(110, 34)
    popup.cancel:ClearAllPoints()
    popup.cancel:SetPoint("RIGHT", popup.ok, "LEFT", -10, 0)
end

-- Only an explicit acceptance while the owning window is visible may opt in.
function Settings:ConfirmEnable(parent, accept, sync)
    local gui = YUI.GUI2
    if not (parent and parent:IsVisible() and CanEnable() and gui and gui.Overlay and gui.Overlay.CreateConfirmDialog) then return end
    local popup = parent.raidBetaDialog
    if not popup then
        popup = gui.Overlay:CreateConfirmDialog(parent, {
            width=490, title = HUD:T("raid.panel.betaTitle"),
            confirmText = HUD:T("raid.panel.betaAccept"),
            onAccept = function(dialog)
                if dialog:IsVisible() and CanEnable() and not self:IsEnabled() then accept() end
            end,
        })
        StyleWarning(popup)
        popup:HookScript("OnHide", sync)
        popup:SetPoint("CENTER")
        popup:SetClampedToScreen(true)
        popup:SetFrameLevel(parent:GetFrameLevel() + 50)
        parent.raidBetaDialog = popup
    end
    popup:Open()
end

local defaults = HUD:NormalizeRaidMonitorSettings()
local DEFAULT_TARGET_MODE = "emphasize"
local liveRows, draftRows = {}, {}

local function OpenDraft(writing)
    local designer = HUD.Designer
    if not (designer and designer.GetSession) then return nil, "designer-not-open" end
    -- 目录一次可能读取上百行。只有提交时才执行会话、专精和保存状态检查。
    local session = not writing and designer.session
    local code
    if not session then session, code = designer:GetSession() end
    if not session or session.closed then return nil, code or "designer-not-open" end
    local draft = session.draft
    if not (draft and not draft.closed and draft.root) then return nil, "invalid-draft" end
    local ui = HUD.DesignerUI
    if writing and (session.saving or (ui and (ui.saving or ui.busyKind))) then
        return nil, "designer-busy"
    end
    return draft
end

-- 只读快照。设计器仅在明确请求草稿时覆盖读取，运行时始终取已提交方案。
function Settings:Read(useDraft)
    local draft = useDraft and OpenDraft(false)
    if draft then return draft.root.raidMonitor or defaults end
    local profile = HUD.GetConfigProfile and HUD:GetConfigProfile()
    return profile and profile.raidMonitor or defaults
end

local function Resolve(item, row)
    local on = item.visual == true
    if row and row.on ~= nil then on = row.on end
    local roles = (item.tankOnly or item.source == "otherTank") and "T" or row and row.roles or item.who or "ALL"
    -- 原施法条改为计时子项后，不再把旧的组件覆盖带入预览或定位。
    local view = item.kind == "timeline" and item.kind or row and row.view or item.kind
    local small = item.smallText == true
    if row and row.smallText ~= nil then small = row.smallText end
    return on, view, row and row.lead or item.lead or 0, roles, small
end

function Settings:Visual(item, useDraft, preview)
    if not (item and item.uid) then return nil end
    local live = not (useDraft or preview)
    local cache = live and liveRows or draftRows
    local uid = item.uid
    local config = self:Read(useDraft)
    local row = config.vis[uid]
    local on, view, lead, roles, small = Resolve(item, row)
    local targetMode = item.castTarget == true and (row and row.targetMode or DEFAULT_TARGET_MODE) or nil
    -- 仅覆盖本场的显示方式，保留每个技能的草稿、本人行动提示及其他通道。
    if targetMode and live and config.hideTargetsWithBossMod ~= false then
        local pull = HUD.RaidContext and HUD.RaidContext.pull
        if pull and pull.hasBossMod then targetMode = "off" end
    end
    local result = cache[uid]
    if not result or result.on ~= on or result.view ~= view or result.lead ~= lead or result.roles ~= roles
        or result.smallText ~= small or result.targetMode ~= targetMode then
        result = { on = on, view = view, lead = lead, roles = roles, smallText = small, targetMode = targetMode }
        cache[uid] = result
    end
    return result
end

local function Commit(draft, settings)
    if settings.hideTargetsWithBossMod == nil then
        settings.hideTargetsWithBossMod = (draft.root.raidMonitor or defaults).hideTargetsWithBossMod
    end
    local ok, code, changed = HUD.ProfileModel:SetRaidMonitorSettings(draft, settings)
    local ui = HUD.DesignerUI
    if ok and changed and ui and ui.active and ui.RefreshRaidPreview
        and not (HUD.LayoutBridge and HUD.LayoutBridge.raidLayout) then
        ui:RefreshRaidPreview()
    end
    return ok, code, changed
end

function Settings:SetHideTargetsWithBossMod(enabled)
    local draft, code = OpenDraft(true)
    if not draft then return nil, code end
    if type(enabled) ~= "boolean" then return nil, "invalid-settings" end
    local current = draft.root.raidMonitor or defaults
    return Commit(draft, { layout = current.layout, vis = current.vis, hideTargetsWithBossMod = enabled })
end

local function ValidPatch(item, patch)
    if type(patch) ~= "table" then return false end
    if patch.reset == true then return true end
    if patch.on ~= nil and type(patch.on) ~= "boolean" then return false end
    if patch.view ~= nil and not defaults.layout[patch.view] then return false end
    if patch.smallText ~= nil and type(patch.smallText) ~= "boolean" then return false end
    if patch.targetMode ~= nil and (item.castTarget ~= true or not HUD:IsRaidTargetMode(patch.targetMode)) then
        return false
    end
    if patch.lead ~= nil and not (type(patch.lead) == "number"
        and patch.lead >= 0 and patch.lead <= 60) then return false end
    if patch.roles ~= nil and not HUD:IsRaidRoleSet(patch.roles) then return false end
    return patch.on ~= nil or patch.view ~= nil or patch.lead ~= nil or patch.roles ~= nil
        or patch.smallText ~= nil or patch.targetMode ~= nil
end

function Settings:PatchVisuals(changes)
    local draft, code = OpenDraft(true)
    if not draft then return nil, code end
    if type(changes) ~= "table" then return nil, "invalid-settings" end
    local catalog = HUD.RaidCatalog
    if not (catalog and catalog.Get) then return nil, "catalog-unavailable" end
    if catalog.Ensure then catalog:Ensure() end
    local current = draft.root.raidMonitor or defaults
    local vis = {}
    for uid, row in pairs(current.vis) do vis[uid] = row end
    -- 先校验整批，在私有映射中合并。归一化和草稿版本递增各一次。
    for uid, patch in pairs(changes) do
        local item = type(uid) == "string" and catalog:Get(uid)
        if not item or item.uid ~= uid then return nil, "unknown-mechanism" end
        if not ValidPatch(item, patch) then return nil, "invalid-settings" end
        if patch.reset == true then
            vis[uid] = nil
        else
            if (item.tankOnly or item.source == "otherTank") and patch.roles and patch.roles ~= "T" then
                return nil, "invalid-settings"
            end
            local previous = vis[uid]
            local on, view, lead, roles, small = Resolve(item, previous)
            local targetMode = patch.targetMode or (previous and previous.targetMode)
            if patch.smallText ~= nil then small = patch.smallText end
            roles = patch.roles or roles
            if patch.on ~= nil then on = patch.on end
            view = patch.view or view
            lead = patch.lead or lead
            local row = {}
            if on ~= (item.visual == true) then row.on = on end
            if view ~= item.kind then row.view = view end
            if small ~= (item.smallText == true) then row.smallText = small end
            if targetMode and targetMode ~= DEFAULT_TARGET_MODE then row.targetMode = targetMode end
            if lead ~= (item.lead or 0) then row.lead = lead end
            if roles ~= (item.who or "ALL") then row.roles = roles end
            vis[uid] = next(row) and row or nil
        end
    end
    return Commit(draft, { layout = current.layout, vis = vis })
end

function Settings:PatchVisual(item, patch)
    if not (item and item.uid and patch) then return nil, "invalid-settings" end
    return self:PatchVisuals({ [item.uid] = patch })
end

function Settings:PatchLayout(kind, patch)
    local draft, code = OpenDraft(true)
    if not draft then return nil, code end
    if not defaults.layout[kind] or type(patch) ~= "table" then return nil, "invalid-settings" end
    local current = draft.root.raidMonitor or defaults
    local layout = {}
    for key, row in pairs(current.layout) do layout[key] = row end
    if patch.reset then
        layout[kind] = defaults.layout[kind]
    else
        local updated = HUD:CopyValue(layout[kind])
        -- 画布拖拽或手调坐标解除旧锚定。公共位置编辑器可随坐标一起提交新锚点。
        if patch.x ~= nil or patch.y ~= nil then updated.placement = nil end
        for key, value in pairs(patch) do
            if key == "placement" then
                if not HUD:NormalizeRaidPlacement(kind, value, current.layout) then return nil, "invalid-settings" end
            elseif key == "entrance" then
                if not HUD:IsRaidEntrance(value) then return nil, "invalid-settings" end
            elseif key == "outline" then
                if not HUD:IsRaidTextOutline(value) then return nil, "invalid-settings" end
            elseif key == "shape" then
                if kind == "ring" or patch.skin or not HUD:IsRaidIconShape(value) then return nil, "invalid-settings" end
                updated.skin = nil
            elseif key == "skin" then
                if kind == "ring" or not HUD:NormalizeRaidSkin(value) then return nil, "invalid-settings" end
            elseif key == "texts" then
                if not HUD:NormalizeRaidTexts(kind, value) then return nil, "invalid-settings" end
            elseif key == "glow" then
                if not HUD:IsRaidGlow(value) then return nil, "invalid-settings" end
                if not patch.glowAppearance and value ~= updated.glow then updated.glowAppearance = nil end
            elseif key == "glowAppearance" then
                if not HUD:IsRaidGlowAppearance(value) or (patch.glow ~= nil and patch.glow ~= value.style) then
                    return nil, "invalid-settings"
                end
                updated.glow = value.style
            elseif key == "mode" then
                if kind ~= "timeline" or (value ~= "bars" and value ~= "axis") then return nil, "invalid-settings" end
            elseif key == "axisSide" then
                if kind ~= "timeline" or (value ~= "left" and value ~= "right") then return nil, "invalid-settings" end
            elseif key == "fillTexture" then
                if kind ~= "timeline" then return nil, "invalid-settings" end
                value = HUD:NormalizeRaidTimelineTexture(value)
                if not value then return nil, "invalid-settings" end
            elseif type(updated[key]) ~= type(value) then return nil, "invalid-settings" end
            if key == "color" and not value:match("^#%x%x%x%x%x%x$") then return nil, "invalid-settings" end
            if type(value) == "number" and (value ~= value or math.abs(value) == math.huge) then
                return nil, "invalid-settings"
            end
            updated[key] = value
        end
        layout[kind] = updated
    end
    return Commit(draft, { layout = layout, vis = current.vis })
end

function Settings:ResetLayout()
    local draft, code = OpenDraft(true)
    if not draft then return nil, code end
    return Commit(draft, { layout = defaults.layout, vis = (draft.root.raidMonitor or defaults).vis })
end
