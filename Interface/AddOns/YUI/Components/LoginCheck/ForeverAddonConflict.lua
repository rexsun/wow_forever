local _, addonTable = ...
local YUI = _G.YUI or addonTable
if not (YUI and YUI.IsForever and YUI.LoginFlow) then return end

local System = YUI.API.System
local Frame = YUI.API.Frame
local Security = YUI.API.Security
local L = YUI.Locale:Get("LoginCheck")
local features = {
    { key = "action_bars", module = "YActionBar", addon = "EllesmereUIActionBars" },
    { key = "bags", module = "YBags", addon = "EllesmereUIBags" },
    { key = "minimap", module = "YMap", addon = "EllesmereUIMinimap" },
    { key = "chat", module = "YChat", addon = "EllesmereUIChat" },
    { key = "quest_tracker", module = "YQuestTracker", addon = "EllesmereUIQuestTracker" },
    { key = "cooldowns", module = "YHUD", addon = "EllesmereUICooldownManager" },
    { key = "nameplates", yuiAddon = "Platynator", addon = "EllesmereUINameplates" },
}

local function T(key)
    return L["popup.forever_conflicts." .. key]
end

local function GetYMapMinimap()
    local db = YUI.YMap and YUI.YMap:GetDB()
    local minimap = type(db) == "table" and db.minimap
    return type(minimap) == "table" and minimap or nil
end

local function IsAddOnActive(name)
    -- The second result means loading has finished on Forever.
    local ok, _, loaded = pcall(System.IsAddOnLoaded, name)
    return ok and loaded == true and System.GetAddOnEnabledState(name, true) == true
end

local function HasConflict(feature)
    if not IsAddOnActive(feature.addon) then return false end
    if feature.yuiAddon then return IsAddOnActive(feature.yuiAddon) end
    local module = YUI[feature.module]
    if not (module and module.IsEnabled and module:IsEnabled() == true) then return false end
    if feature.key ~= "minimap" then return true end
    local yuiMinimap = GetYMapMinimap()
    local db = _G._EMM_DB
    local profile = type(db) == "table" and db.profile
    local otherMinimap = type(profile) == "table" and profile.minimap
    return yuiMinimap ~= nil and yuiMinimap.enabled == true
        and type(otherMinimap) == "table" and otherMinimap.enabled == true
end

local function GetIgnoreStorage()
    local global = YUI.DB:GetGlobal("suite")
    local character = YUI.Player:GetCharacterKey()
    if type(global) == "table" and type(character) == "string" and character ~= "" then
        return global, character
    end
end

local function FindConflicts()
    local global, character = GetIgnoreStorage()
    local ignored = global and global.ignoredForeverAddonConflicts
    ignored = type(ignored) == "table" and ignored[character]
    local conflicts = {}
    for _, feature in ipairs(features) do
        if (type(ignored) ~= "table" or ignored[feature.key] ~= true) and HasConflict(feature) then
            conflicts[#conflicts + 1] = feature
        end
    end
    return conflicts
end

local function RememberConflicts(conflicts)
    local global, character = GetIgnoreStorage()
    if not global then return end
    local ignored = global.ignoredForeverAddonConflicts
    if type(ignored) ~= "table" then
        ignored = {}
        global.ignoredForeverAddonConflicts = ignored
    end
    if type(ignored[character]) ~= "table" then ignored[character] = {} end
    for _, feature in ipairs(conflicts) do
        ignored[character][feature.key] = true
    end
end

local function CheckAddOnDependents(targets)
    local count = System.GetNumAddOns()
    if count < 1 then return false end
    for index = 1, count do
        local name = System.GetAddOnInfo(index)
        if type(name) ~= "string" or name == "" then return false end
        if not targets[name:lower()] then
            local enabled = System.GetAddOnEnabledState(name, true)
            if enabled == nil then return false end
            if enabled then
                local dependencies = System.GetRequiredAddOnDependencies(name)
                if not dependencies then return false end
                for _, dependency in ipairs(dependencies) do
                    if targets[dependency:lower()] then return false, name end
                end
            end
        end
    end
    return true
end

local function GetAddOnToChange(feature, keepYUI)
    return keepYUI and feature.addon or feature.yuiAddon
end

local function SetConflictSideEnabled(feature, keepYUI, enabled)
    local addon = GetAddOnToChange(feature, keepYUI)
    if addon then
        return System.SetCurrentCharacterAddOnEnabled(addon, enabled)
    end
    if feature.key == "minimap" then
        local minimap = GetYMapMinimap()
        if not minimap then return false end
        -- Store the small-map switch for the reload without refreshing the world map.
        minimap.enabled = enabled
        return true
    end
    local module = YUI[feature.module]
    return YUI.Module:SetEnabledForReload(module.PRODUCT_ID, enabled) and module:IsEnabled() == enabled
end

local function ApplyChoice(conflicts, keepYUI)
    local addonsToDisable = {}
    for _, feature in ipairs(conflicts) do
        local addon = GetAddOnToChange(feature, keepYUI)
        if addon then addonsToDisable[addon:lower()] = true end
    end
    local saveAddOns = next(addonsToDisable) ~= nil
    if saveAddOns then
        local ok, canDisable, dependent = pcall(CheckAddOnDependents, addonsToDisable)
        if not ok or not canDisable then
            return false, ok and dependent and T("dependent"):format(dependent) or T("apply_failed")
        end
    end
    local failedAt
    for index, feature in ipairs(conflicts) do
        local ok, applied = pcall(SetConflictSideEnabled, feature, keepYUI, false)
        if not ok or not applied then
            failedAt = index
            break
        end
    end
    if not failedAt and (not saveAddOns or System.SaveAddOns()) then return true end

    local restored = true
    for index = failedAt or #conflicts, 1, -1 do
        local ok, applied = pcall(SetConflictSideEnabled, conflicts[index], keepYUI, true)
        if not ok or not applied then restored = false end
    end
    if saveAddOns and not System.SaveAddOns() then restored = false end
    return false, T(restored and "apply_failed" or "rollback_failed")
end

local dialog
local rowHeight = 28

local function SetDialogStatus(text, isWarning)
    dialog.note:SetText(text)
    YUI.GUI2:SetTextColorKey(dialog.note, isWarning and "color.state.warning" or "color.text.secondary")
    dialog:SetHeight(189 + dialog.intro:GetStringHeight() + dialog.list:GetHeight() + dialog.note:GetStringHeight())
end

local function SetDialogConflicts(conflicts)
    dialog.conflicts = conflicts
    dialog.title:SetText(T(#conflicts == 1 and "title_one" or "title_many"):format(#conflicts))
    dialog.list:SetHeight(#conflicts * rowHeight + 12)
    for index, row in ipairs(dialog.rows) do
        local feature = conflicts[index]
        if feature then
            row:SetText("•  " .. T(feature.key))
            row:Show()
        else
            row:Hide()
        end
    end
    SetDialogStatus(T("reload"))
end

local function Dismiss()
    if dialog.reloadChoice == nil and dialog.conflicts and dialog.ignore:GetChecked() then
        RememberConflicts(dialog.conflicts)
    end
    dialog:Hide()
end

local function TryReload()
    dialog.applying = true
    -- Forever reload needs the hardware click and its button to stay visible.
    local ok, result = pcall(Frame.ReloadUI)
    if ok and result ~= false then
        dialog:Hide()
        return
    end
    dialog.applying = false
    local retry = dialog.reloadChoice and dialog.useYUI or dialog.useEllesmere
    local other = dialog.reloadChoice and dialog.useEllesmere or dialog.useYUI
    retry:SetText(T("retry_reload"))
    other:SetDisabled(true)
    dialog.ignore:SetDisabled(true)
    SetDialogStatus(T("reload_failed"), true)
end

local function Choose(keepYUI)
    if dialog.applying or not dialog.conflicts then return end
    if Security.InCombatLockdown() then
        SetDialogStatus(T("combat"), true)
        return
    end
    if dialog.reloadChoice ~= nil then
        TryReload()
        return
    end

    local current = FindConflicts()
    if #current == 0 then
        dialog:Hide()
        return
    end
    for index = 1, math.max(#current, #dialog.conflicts) do
        if current[index] ~= dialog.conflicts[index] then
            dialog.ignore:SetChecked(false, true)
            SetDialogConflicts(current)
            SetDialogStatus(T("changed"), true)
            return
        end
    end

    dialog.applying = true
    local applied, message = ApplyChoice(current, keepYUI)
    if not applied then
        dialog.applying = false
        SetDialogStatus(message, true)
        return
    end
    if dialog.ignore:GetChecked() then RememberConflicts(current) end
    dialog.reloadChoice = keepYUI
    TryReload()
end

local function CreateDialog()
    local gui = YUI.GUI2
    local form = gui.Form
    local width = math.min(500, UIParent:GetWidth() - 32)
    local contentWidth = width - 40
    local panel = gui:CreatePanel(UIParent, {
        width = width, height = 320, surface = "color.surface.popup", border = "color.popup.border", shadow = true,
    })
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:EnableMouse(true)
    panel:Hide()

    local header = gui:CreatePanel(panel, { width = width - 2, height = 52, surface = "color.surface.header", border = false })
    header:SetPoint("TOP", 0, -1)
    local icon = gui:CreatePanel(header, { width = 26, height = 26, surface = "color.control.bg", border = "color.state.warning" })
    icon:SetPoint("LEFT", 19, 0)
    gui:CreateText(icon, "!", "font.size.lg", "color.state.warning"):SetPoint("CENTER")
    panel.title = gui:CreateText(header, "", "font.size.title", "color.text.primary", "LEFT")
    panel.title:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    panel.title:SetPoint("RIGHT", header, "RIGHT", -19, 0)

    panel.intro = gui:CreateText(panel, T("intro"), "font.size.lg", "color.text.primary", "LEFT")
    panel.intro:SetPoint("TOPLEFT", 20, -65)
    panel.intro:SetWidth(contentWidth)
    panel.intro:SetWordWrap(true)
    panel.list = gui:CreatePanel(panel, { width = contentWidth, surface = "color.surface.sunken", border = "color.border.default" })
    panel.list:SetPoint("TOPLEFT", panel.intro, "BOTTOMLEFT", 0, -12)
    panel.rows = {}
    for index = 1, #features do
        local row = gui:CreateText(panel.list, "", "font.size.md", "color.text.primary", "LEFT")
        row:SetSize(contentWidth - 26, rowHeight)
        row:SetPoint("TOPLEFT", 13, -6 - (index - 1) * rowHeight)
        panel.rows[index] = row
    end
    panel.note = gui:CreateText(panel, "", "font.size.md", "color.text.secondary", "LEFT")
    panel.note:SetWidth(contentWidth)
    panel.note:SetPoint("TOPLEFT", panel.list, "BOTTOMLEFT", 0, -12)
    panel.note:SetWordWrap(true)

    panel:HookScript("OnHide", function(self)
        if not self:IsShown() then self.conflicts = nil end
    end)

    local buttonWidth = (contentWidth - 12) / 2
    local useYUI = form:CreateButton(panel, {
        text = T("use_yui"), width = buttonWidth, height = 34, tone = "success",
        onClick = function() Choose(true) end,
    })
    useYUI:RegisterForClicks("LeftButtonUp")
    useYUI:SetPoint("BOTTOMRIGHT", -20, 50)
    YUI.Settings:ApplySolidHeaderButton(useYUI,
        "color.badge.green", "color.badge.green", "color.badge.green.hover", "color.badge.green.pressed")
    panel.useYUI = useYUI
    local useEllesmere = form:CreateButton(panel, {
        text = T("use_ellesmere"), tooltip = T("use_ellesmere_tooltip"), width = buttonWidth, height = 34,
        tone = "danger", relief = "hairline",
        onClick = function() Choose(false) end,
    })
    useEllesmere:RegisterForClicks("LeftButtonUp")
    useEllesmere:SetPoint("BOTTOMLEFT", 20, 50)
    gui:ApplyButtonStyle(useEllesmere, "dangerFilled")
    panel.useEllesmere = useEllesmere

    panel.ignore = form:CreateCheckbox(panel, { text = T("ignore"), width = contentWidth - 145, height = 26 })
    panel.ignore:SetPoint("BOTTOMLEFT", 20, 12)
    local later = form:CreateTextLink(panel, { text = T("later"), width = 138, height = 26, onClick = Dismiss })
    later:SetPoint("BOTTOMRIGHT", -20, 12)
    gui:EnableEscapeClose(panel, function(frame)
        -- Keep consuming Esc until the player clicks one of the choices.
        frame:EnableKeyboard(true)
    end)
    return panel
end

function YUI.LoginFlow:CheckForeverAddonConflict(isEnabled)
    local function CheckAndShow()
        if not isEnabled() then return end
        local conflicts = FindConflicts()
        if #conflicts == 0 then return end
        if Security.InCombatLockdown() then
            YUI.Event:Once("PLAYER_REGEN_ENABLED", CheckAndShow, self)
            return
        end
        dialog = dialog or CreateDialog()
        dialog.applying = false
        dialog.reloadChoice = nil
        dialog.useYUI:SetText(T("use_yui"))
        dialog.useYUI:SetDisabled(false)
        dialog.useEllesmere:SetText(T("use_ellesmere"))
        dialog.useEllesmere:SetDisabled(false)
        dialog.ignore:SetDisabled(false)
        dialog.ignore:SetChecked(false, true)
        SetDialogConflicts(conflicts)
        YUI.GUI2:ShowModalScrim(dialog)
        dialog:Show()
    end

    local layoutPrompt = YUI.Settings.ConfirmFrame
    if YUI.EditMode and layoutPrompt and layoutPrompt.confirmOwner == YUI.EditMode and layoutPrompt:IsShown() then
        local waiting = true
        layoutPrompt:HookScript("OnHide", function(frame)
            if not waiting or frame:IsShown() then return end
            waiting = false
            C_Timer.After(0, CheckAndShow)
        end)
        return
    end
    CheckAndShow()
end
