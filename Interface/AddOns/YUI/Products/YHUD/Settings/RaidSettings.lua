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
    return sound and not sound.raidFaulted and not (HUD.IsRaidFaulted and HUD:IsRaidFaulted())
        and sound.RaidRules and sound.IsRaidMonitorEnabled and sound.SetRaidMonitorEnabled
end

-- 两个入口都立即写入当前角色的声音偏好，不改动设计器草稿。
function Settings:SetEnabled(enabled)
    local sound = YUI.Sound
    if type(enabled) ~= "boolean" or not (sound and sound.SetRaidMonitorEnabled)
        or enabled and not CanEnable() then return false end
    if self:IsEnabled() == enabled then return true end
    local ok, code = sound:SetRaidMonitorEnabled(enabled)
    local ui = HUD.DesignerUI
    if ok and ui and type(ui.RefreshMonitorModules) == "function" and self:IsEnabled() == enabled then
        -- 页签是可选的，刷新失败也要让面板结束写入并回读角色开关。
        pcall(ui.RefreshMonitorModules, ui)
    end
    return ok, code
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
            if gate:IsVisible() and CanEnable() and not self:IsEnabled() then request(true) end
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
    if settings.prepare == nil then settings.prepare = (draft.root.raidMonitor or defaults).prepare end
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

-- 只有逐项核过起点和轮次的技能才允许提前说话。分组只用于开关，不从类别推断。
local prepare = {
    -- 提前量和开关按分组，预告文案和现场行动分别选择。
    ["3052.3483.flood"] = { kind = "aoe", lead = 3, who = "H", textKey = "heal" },
    ["3052.3487.orb"] = { kind = "share", lead = 3.5, who = "ALL" },
    ["2981.3346.cue1269872"] = { kind = "aoe", lead = 3, who = "ALL" },
    ["3052.3488.rain"] = { kind = "aoe", lead = 3, who = "ALL" },
    ["3052.3489.pierce"] = { kind = "heavy", lead = 2.5, who = "TH" },
    ["3052.3484.breaker"] = { kind = "heavy", lead = 2.5, who = "TH" },
    ["3052.3484.pulse"] = { kind = "aoe", lead = 3, who = "ALL" },
    ["3052.3488.slash"] = { kind = "share", lead = 3.5, who = "ALL" },
    ["2981.3341.starfall"] = { kind = "move", lead = 4, who = "ALL" },
    ["2981.3337.treants"] = { kind = "adds", lead = 3, who = "D" },
    -- 单项默认勾选，和通用预告共享提前语音总开关及提前量。
    ["3052.3490.cue1292753"] = { kind = "kick", lead = 2, who = "T", cue = true },
    ["3052.3488.cue1296016"] = { kind = "marks", lead = 3, who = "ALL", cue = true },
    ["2981.3349.cue1269585"] = { kind = "fear", lead = 3, who = "ALL", cue = true },
    ["3052.3490.cue1292836"] = { kind = "avatar", lead = 5, who = "TD", cue = true },
    ["2981.3345.cue1287664"] = { kind = "returning", lead = 5, who = "D", cue = true },
    ["2981.3343.cue1288961"] = { kind = "multi", lead = 5, who = "ALL", cue = true },
}
Settings.prepare = prepare

function Settings:PrepareLead(item, role)
    local spec = item and prepare[item.uid]
    if not spec or (role ~= "T" and role ~= "H" and role ~= "D")
        or spec.who ~= "ALL" and not spec.who:find(role, 1, true) then return end
    local options = self:Read().prepare or defaults.prepare
    if options.enabled == false or options[spec.kind] == false or options[item.uid] == false then return end
    return spec.lead + (options.timing == "early" and .5 or options.timing == "late" and -.5 or 0), spec
end

function Settings:PatchPrepare(field, value)
    local draft, code = OpenDraft(true)
    if not draft then return nil, code end
    if field == "timing" then
        if value ~= "early" and value ~= "late" and value ~= "normal" then return nil, "invalid-settings" end
    elseif type(value) ~= "boolean" or not (prepare[field] or field == "enabled" or field == "heavy"
        or field == "aoe" or field == "share" or field == "move" or field == "adds") then
        return nil, "invalid-settings"
    end
    local current, options = draft.root.raidMonitor or defaults, {}
    for k, v in pairs(current.prepare or defaults.prepare) do options[k] = v end
    -- 详情页展示本项的有效状态。打开时一并恢复所需的上级开关，一次写入同一份草稿。
    if value == true and prepare[field] then
        options.enabled, options[prepare[field].kind] = true, nil
    end
    options[field] = value
    return Commit(draft, { layout = current.layout, vis = current.vis, prepare = options })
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
    local vis, options = {}
    for uid, row in pairs(current.vis) do vis[uid] = row end
    -- 先校验整批，在私有映射中合并。归一化和草稿版本递增各一次。
    for uid, patch in pairs(changes) do
        local item = type(uid) == "string" and catalog:Get(uid)
        if not item or item.uid ~= uid then return nil, "unknown-mechanism" end
        if not ValidPatch(item, patch) then return nil, "invalid-settings" end
        if patch.reset == true then
            vis[uid] = nil
            -- 仅恢复当前首领的单项。手动关闭的全局预警、分组和其他首领保持不变。
            if patch.resetPrepare and prepare[uid] and current.prepare and current.prepare[uid] == false then
                if not options then
                    options = {}
                    for k, v in pairs(current.prepare) do options[k] = v end
                end
                options[uid] = nil
            end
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
    return Commit(draft, { layout = current.layout, vis = vis, prepare = options })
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
            elseif key == "mode" or key == "axisSide" or key == "barStyle" or key == "barFinish" or key == "alertMode" then
                if kind ~= "timeline" or not HUD:IsRaidTimelineChoice(key, value) then return nil, "invalid-settings" end
            elseif key == "barPalettes" then
                if kind ~= "timeline" or not HUD:IsRaidBarPalettes(value) then return nil, "invalid-settings" end
            elseif key == "fillTexture" then
                if kind ~= "timeline" then return nil, "invalid-settings" end
                value = HUD:NormalizeRaidTimelineTexture(value)
                if not value then return nil, "invalid-settings" end
            elseif type(updated[key]) ~= type(value) then return nil, "invalid-settings" end
            if (key == "color" or key == "alertColor") and not value:match("^#%x%x%x%x%x%x$") then
                return nil, "invalid-settings"
            end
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
