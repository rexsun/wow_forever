local YUI = _G.YUI
if not YUI or not YUI.YActionBar then return end

local YAB = YUI.YActionBar
local Client = assert(YAB.Client, "YActionBar client must load before shared runtime")
local Factory = {}
YAB.SecureFactory = Factory

Factory.pools = Factory.pools or { movers = {}, holders = {}, controllers = {}, buttons = {} }
Factory.buttonMeta = Factory.buttonMeta or setmetatable({}, { __mode = "k" })
Factory.strippedButtons = Factory.strippedButtons or setmetatable({}, { __mode = "k" })
Factory.stripCount = Factory.stripCount or 0
Factory.detachedButtons = Factory.detachedButtons or setmetatable({}, { __mode = "k" })
Factory.detachedScriptCount = Factory.detachedScriptCount or 0
Factory.nativeSpecialButtons = Factory.nativeSpecialButtons or setmetatable({}, { __mode = "k" })
Factory.nativeSpecialState = Factory.nativeSpecialState or setmetatable({}, { __mode = "k" })
Factory.nativePetDragGuardInstalled = Factory.nativePetDragGuardInstalled or setmetatable({}, { __mode = "k" })
Factory.nativePetClickRefreshInstalled = Factory.nativePetClickRefreshInstalled or setmetatable({}, { __mode = "k" })
Factory.fallbackPetClickInstalled = Factory.fallbackPetClickInstalled or setmetatable({}, { __mode = "k" })
Factory.nativeSpecialTooltipGuardInstalled = Factory.nativeSpecialTooltipGuardInstalled or setmetatable({}, { __mode = "k" })
Factory.actionPickupClickGuardInstalled = Factory.actionPickupClickGuardInstalled or setmetatable({}, { __mode = "k" })
Factory.actionDragInstalled = Factory.actionDragInstalled or setmetatable({}, { __mode = "k" })
Factory.actionDragRegistered = Factory.actionDragRegistered or setmetatable({}, { __mode = "k" })
Factory.actionDragHideEmpty = Factory.actionDragHideEmpty or setmetatable({}, { __mode = "k" })
Factory.buttonBackend = "owned-actionbar-template-detached/owned-retail-stance-template/native-special-reuse"
Factory.nativeCooldownRegistered = Factory.nativeCooldownRegistered or setmetatable({}, { __mode = "k" })
Factory.nativeCooldownRegisterAttempts = Factory.nativeCooldownRegisterAttempts or 0
Factory.nativeCooldownRegisterFails = Factory.nativeCooldownRegisterFails or 0
Factory.nativeCooldownRegisterAPI = Factory.nativeCooldownRegisterAPI or "none"
Factory.retiredAssistedCombatFrames = Factory.retiredAssistedCombatFrames
    or setmetatable({}, { __mode = "k" })
local NOOP = function() end
local ACTION_FLYOUT_IDENTITY_ATTRIBUTE = "yab-flyout-identity"
local RETAIL_STANCE_BUTTON_CAPACITY = 10
local InitializeActionDragRoot

local function GetYUIFlyoutDirection(button)
    if button and button.GetAttribute then
        local ok, direction = pcall(button.GetAttribute, button, "flyoutDirection")
        if ok and direction then
            return direction
        end
    end
    return "UP"
end

local FULL_HIDDEN_ART_FIELDS = {
    "Icon",
    "icon",
    "SlotArt",
    "SlotBackground",
    "Flash",
    "Border",
    "BorderShadow",
    "FlyoutBorderShadow",
    "NormalTexture",
    "PushedTexture",
    "CheckedTexture",
    "HighlightTexture",
    "Arrow",
    "NewActionTexture",
    "SpellHighlightTexture",
    "SpellHighlightAnim",
    "QuickKeybindHighlightTexture",
    "LevelLinkLockIcon",
    "Count",
    "HotKey",
    "Name",
    "cooldown",
    "Cooldown",
    "chargeCooldown",
    "lossOfControlCooldown",
    "CooldownFlash",
    "AutoCastOverlay",
    "TextOverlayContainer",
    "SpellCastAnimFrame",
    "TargetReticleAnimFrame",
    "InterruptDisplay",
}

local ACTION_SKIN_HIDDEN_FIELDS = {
    "SlotArt",
    "SlotBackground",
    "Flash",
    "Border",
    "BorderShadow",
    "FlyoutBorderShadow",
    "NormalTexture",
    "PushedTexture",
    "CheckedTexture",
    "HighlightTexture",
    "Arrow",
    "NewActionTexture",
    "SpellHighlightTexture",
    "SpellHighlightAnim",
    "QuickKeybindHighlightTexture",
    "LevelLinkLockIcon",
    "CooldownFlash",
    "AutoCastOverlay",
    "SpellCastAnimFrame",
    "TargetReticleAnimFrame",
    "InterruptDisplay",
}

local SPECIAL_SKIN_HIDDEN_FIELDS = {
    "SlotArt",
    "SlotBackground",
    "Flash",
    "Border",
    "BorderShadow",
    "FlyoutBorderShadow",
    "NormalTexture",
    "PushedTexture",
    "CheckedTexture",
    "HighlightTexture",
    "Arrow",
    "NewActionTexture",
    "SpellHighlightTexture",
    "SpellHighlightAnim",
    "QuickKeybindHighlightTexture",
    "LevelLinkLockIcon",
    "CooldownFlash",
    "SpellCastAnimFrame",
    "TargetReticleAnimFrame",
    "InterruptDisplay",
}

local function SafeName(value)
    value = tostring(value or "frame")
    value = value:gsub("[^%w_]", "_")
    return value
end

function Factory:FrameName(kind, id, index)
    local name = "YUI_YActionBar_" .. SafeName(kind) .. "_" .. SafeName(id)
    if index then
        name = name .. "_Button" .. tostring(index)
    end
    return name
end

function Factory:InCombat()
    return YAB.Adapter and YAB.Adapter:InCombat()
end

function Factory:CreateRoot()
    if YAB.Adapter and YAB.Adapter.CanUseSecureRuntime then
        local supported, reason = YAB.Adapter:CanUseSecureRuntime()
        if not supported then return nil, reason end
    end
    if self.root then
        if InitializeActionDragRoot then InitializeActionDragRoot(self.root) end
        return self.root
    end
    if self:InCombat() then return nil, "combat" end
    self.root = CreateFrame("Frame", "YUI_YActionBar_Root", UIParent, "SecureHandlerStateTemplate")
    self.root:SetPoint("CENTER")
    self.root:SetSize(1, 1)
    if self.root.SetFrameStrata then self.root:SetFrameStrata("HIGH") end
    self.root:Show()
    if InitializeActionDragRoot then InitializeActionDragRoot(self.root) end
    return self.root
end

function Factory:CreateHiddenParent()
    if self.hiddenParent then return self.hiddenParent end
    if self:InCombat() then return nil, "combat" end
    local parent = CreateFrame("Frame", "YUI_YActionBar_HiddenParent", UIParent)
    parent:SetAllPoints(UIParent)
    parent:Hide()
    self.hiddenParent = parent
    return parent
end

local function HideRegion(region)
    if not region then return end
    if region.Stop then pcall(region.Stop, region) end
    if region.StopAnimating then pcall(region.StopAnimating, region) end
    if region.SetAlpha then pcall(region.SetAlpha, region, 0) end
    if region.Hide then pcall(region.Hide, region) end
end

local function HideButtonStateTextures(button, checkedTexture)
    if not button then return end
    local getters = {
        "GetNormalTexture",
        "GetPushedTexture",
        "GetCheckedTexture",
        "GetHighlightTexture",
        "GetDisabledTexture",
    }
    for _, getter in ipairs(getters) do
        if button[getter] then
            local ok, region = pcall(button[getter], button)
            if ok and region ~= checkedTexture then HideRegion(region) end
        end
    end
end

local function SuppressActionFlyoutArt(button)
    HideRegion(button and button.Arrow)
    HideRegion(button and button.FlyoutBorderShadow)
    HideRegion(button and button.BorderShadow)
end

local function EnsureActionFlyoutBridge(button)
    if not button then return false end
    if not button.GetPopupDirection then
        button.GetPopupDirection = GetYUIFlyoutDirection
    end
    SuppressActionFlyoutArt(button)
    return type(button.UpdateFlyout) == "function" and type(button.HasPopup) == "function" and type(button.SetPopup) == "function"
end

local function GetButtonIcon(button)
    if not button then return nil end
    if button.icon then return button.icon end
    if button.Icon then return button.Icon end
    local name = button.GetName and button:GetName()
    return name and _G[name .. "Icon"] or nil
end

local function GetControllerDirection(controller)
    if not controller then return "UP" end
    if controller.flyoutDirection then return controller.flyoutDirection end
    if controller.UpdateSpellFlyoutDirection then
        controller:UpdateSpellFlyoutDirection()
    end
    return controller.flyoutDirection or "UP"
end

local function Controller_UpdateSpellFlyoutDirection(self)
    local direction = self.isHorizontal ~= false and "UP" or "LEFT"
    local centerX, centerY = self:GetCenter()
    if not centerX and self.yabMover and self.yabMover.GetCenter then
        centerX, centerY = self.yabMover:GetCenter()
    end
    if centerX and centerY then
        if self.isHorizontal ~= false then
            local halfScreen = (GetScreenHeight and GetScreenHeight() or 768) / 2
            direction = centerY < halfScreen and "UP" or "DOWN"
        else
            local halfScreen = (GetScreenWidth and GetScreenWidth() or 1024) / 2
            direction = centerX > halfScreen and "LEFT" or "RIGHT"
        end
    end
    self.flyoutDirection = direction
    for _, button in ipairs(self.actionButtons or {}) do
        if not Factory:InCombat() and button.SetAttribute and YAB.SecureFactory then
            YAB.SecureFactory:SetSecureAttribute(button, "flyoutDirection", direction)
        end
    end
    return direction
end

local function Controller_GetSpellFlyoutDirection(self)
    return GetControllerDirection(self)
end

local function Controller_UpdateShownButtons(self)
    return true
end

function Factory:CreateBarController(id, holder, mover)
    if self:InCombat() then return nil, "combat" end
    local root = self:CreateRoot()
    if not root then return nil, "no root" end
    local name = self:FrameName("Controller", id)
    local controller = _G[name] or self.pools.controllers[id]
    if not controller then
        controller = CreateFrame("Frame", name, root)
        controller.actionButtons = {}
        controller.GetSpellFlyoutDirection = Controller_GetSpellFlyoutDirection
        controller.UpdateSpellFlyoutDirection = Controller_UpdateSpellFlyoutDirection
        controller.UpdateShownButtons = Controller_UpdateShownButtons
        self.pools.controllers[id] = controller
    end
    controller:SetParent(root)
    controller:ClearAllPoints()
    if holder then controller:SetPoint("CENTER", holder, "CENTER", 0, 0) end
    local width, height = 1, 1
    if holder and holder.GetSize then
        width, height = holder:GetSize()
    end
    controller:SetSize(width or 1, height or 1)
    controller.yabHolder = holder
    controller.yabMover = mover
    controller.yabId = id
    controller:Show()
    return controller
end

function Factory:CreateMover(id)
    if self:InCombat() then return nil, "combat" end
    local name = self:FrameName("Mover", id)
    local mover = _G[name] or self.pools.movers[id]
    if not mover then
        mover = CreateFrame("Frame", name, UIParent)
        self.pools.movers[id] = mover
    end
    mover:SetParent(UIParent)
    mover:EnableMouse(false)
    mover:Show()
    return mover
end

function Factory:CreateHolder(id, config, secure)
    if self:InCombat() then return nil, "combat" end
    local root = self:CreateRoot()
    if not root then return nil, "no root" end
    local name = self:FrameName("Holder", id)
    local holder = _G[name] or self.pools.holders[id]
    if not holder then
        holder = CreateFrame("Frame", name, root, "SecureHandlerStateTemplate")
        self.pools.holders[id] = holder
    end
    holder.yabSecureHolder = true
    holder:SetParent(root)
    holder:SetSize(1, 1)
    if holder.SetFrameStrata then holder:SetFrameStrata("HIGH") end
    if root.GetFrameLevel and holder.SetFrameLevel then
        holder:SetFrameLevel((root:GetFrameLevel() or 1) + 2)
    end
    holder:EnableMouse(false)
    holder:Show()
    return holder
end

local function CreateWithTemplates(name, parent, templates)
    for _, template in ipairs(templates) do
        local ok, frame = pcall(CreateFrame, "CheckButton", name, parent, template)
        if ok and frame then
            frame.yabTemplate = template
            return frame
        end
    end
    return nil
end

local function ClearArrayValueInPlace(list, value)
    if type(list) ~= "table" then return false end
    local cleared = false
    for key, item in pairs(list) do
        if item == value then
            list[key] = nil
            cleared = true
        end
    end
    return cleared
end

local function ClearDirectMappedValue(map, value)
    if type(map) ~= "table" or map[value] == nil then return false end
    map[value] = nil
    return true
end

local function ClearActionMappedValue(actions, action, value)
    if type(actions) ~= "table" or action == nil then return false end
    local frames = actions[action]
    if type(frames) ~= "table" or frames[value] == nil then return false end
    frames[value] = nil
    return true
end

function Factory:DetachActionButtonDispatchers(button)
    if not button then return false end
    local meta = self:GetButtonMeta(button)
    local action = meta and meta.slot or button.yabSlot or button.action

    local eventFrame = _G.ActionBarButtonEventsFrame
    if eventFrame and type(eventFrame.frames) == "table" then
        ClearArrayValueInPlace(eventFrame.frames, button)
    end

    local actionEvents = _G.ActionBarActionEventsFrame
    if actionEvents then
        local registered = type(actionEvents.frames) == "table" and actionEvents.frames[button] ~= nil
        if registered and actionEvents.UnregisterFrame then
            pcall(actionEvents.UnregisterFrame, actionEvents, button)
        end
        ClearDirectMappedValue(actionEvents.frames, button)
        if actionEvents.tooltipOwner == button then
            actionEvents.tooltipOwner = nil
        end
    end

    local updateFrame = _G.ActionBarButtonUpdateFrame
    if updateFrame then
        local registered = type(updateFrame.frames) == "table" and updateFrame.frames[button] ~= nil
        if registered and updateFrame.UnregisterFrame then
            pcall(updateFrame.UnregisterFrame, updateFrame, button)
        end
        ClearDirectMappedValue(updateFrame.frames, button)
    end

    local rangeFrame = _G.ActionBarButtonRangeCheckFrame
    if rangeFrame then
        local frames = type(rangeFrame.actions) == "table" and action ~= nil and rangeFrame.actions[action] or nil
        local registered = type(frames) == "table" and frames[button] ~= nil
        if registered and rangeFrame.UnregisterFrame then
            pcall(rangeFrame.UnregisterFrame, rangeFrame, action, button)
        end
        ClearActionMappedValue(rangeFrame.actions, action, button)
    end

    local usableFrame = _G.ActionBarButtonUsableWatcherFrame
    if usableFrame then
        local frames = type(usableFrame.actions) == "table" and action ~= nil and usableFrame.actions[action] or nil
        local registered = type(frames) == "table" and frames[button] ~= nil
        if registered and usableFrame.UnregisterFrame then
            pcall(usableFrame.UnregisterFrame, usableFrame, action, button)
        end
        ClearActionMappedValue(usableFrame.actions, action, button)
    end

    button.eventsRegistered = false
    button.actionEventsRegistered = false
    button.rangeTimer = nil
    return true
end

local function BuildActionTemplates(definition)
    local templates = {}
    local primary = definition and definition.buttonTemplate
    if primary and primary ~= "" then
        if primary == "ActionBarButtonTemplate" then
            templates[#templates + 1] = primary .. ",SecureActionButtonTemplate"
        end
        templates[#templates + 1] = primary .. ",SecureHandlerStateTemplate"
        templates[#templates + 1] = primary
    end
    if primary ~= "SecureActionButtonTemplate" then
        templates[#templates + 1] = "SecureActionButtonTemplate,SecureHandlerStateTemplate"
        templates[#templates + 1] = "SecureActionButtonTemplate"
    end
    return templates
end

local function MarkStripped(factory, button)
    if not factory.strippedButtons[button] then
        factory.strippedButtons[button] = true
        factory.stripCount = (factory.stripCount or 0) + 1
    end
end

local function CountMapKeys(map)
    local count = 0
    if type(map) ~= "table" then return 0 end
    for _ in pairs(map) do
        count = count + 1
    end
    return count
end

local function CapturePoints(frame)
    local points = {}
    if not (frame and frame.GetNumPoints and frame.GetPoint) then return points end
    for index = 1, frame:GetNumPoints() do
        local point, relativeTo, relativePoint, x, y = frame:GetPoint(index)
        points[index] = { point, relativeTo, relativePoint, x, y }
    end
    return points
end

local function CaptureFrameState(frame)
    local scripts = nil
    if frame.GetScript then
        scripts = {
            OnDragStart = frame:GetScript("OnDragStart"),
            OnReceiveDrag = frame:GetScript("OnReceiveDrag"),
        }
    end
    return {
        parent = frame.GetParent and frame:GetParent() or nil,
        points = CapturePoints(frame),
        alpha = frame.GetAlpha and frame:GetAlpha() or 1,
        shown = frame.IsShown and frame:IsShown() or false,
        mouse = frame.IsMouseEnabled and frame:IsMouseEnabled() or false,
        frameLevel = frame.GetFrameLevel and frame:GetFrameLevel() or nil,
        frameStrata = frame.GetFrameStrata and frame:GetFrameStrata() or nil,
        scripts = scripts,
    }
end

local function RestoreFrameState(frame, state)
    if not frame or not state then return true end
    local ok = true
    if frame.SetParent and state.parent then
        ok = pcall(frame.SetParent, frame, state.parent) and ok
    end
    if frame.SetFrameStrata and state.frameStrata then
        ok = pcall(frame.SetFrameStrata, frame, state.frameStrata) and ok
    end
    if frame.SetFrameLevel and state.frameLevel then
        ok = pcall(frame.SetFrameLevel, frame, state.frameLevel) and ok
    end
    if frame.ClearAllPoints then
        ok = pcall(frame.ClearAllPoints, frame) and ok
    end
    if frame.SetPoint and type(state.points) == "table" then
        for _, point in ipairs(state.points) do
            ok = pcall(frame.SetPoint, frame, point[1], point[2], point[3], point[4], point[5]) and ok
        end
    end
    if frame.SetAlpha then ok = pcall(frame.SetAlpha, frame, state.alpha or 1) and ok end
    if frame.EnableMouse then ok = pcall(frame.EnableMouse, frame, state.mouse == true) and ok end
    if frame.SetScript and state.scripts then
        ok = pcall(frame.SetScript, frame, "OnDragStart", state.scripts.OnDragStart) and ok
        ok = pcall(frame.SetScript, frame, "OnReceiveDrag", state.scripts.OnReceiveDrag) and ok
    end
    if state.shown == true then
        if frame.Show then ok = pcall(frame.Show, frame) and ok end
    elseif frame.Hide then
        ok = pcall(frame.Hide, frame) and ok
    end
    return ok
end

function Factory:CaptureNativeSpecialState(button)
    if not button or self.nativeSpecialState[button] then return true end
    self.nativeSpecialState[button] = CaptureFrameState(button)
    return true
end

function Factory:RestoreNativeSpecialButton(button)
    if not button then return true end
    if self:InCombat() then return false, "combat lockdown" end
    local state = self.nativeSpecialState and self.nativeSpecialState[button]
    local ok = true
    if state then
        ok = RestoreFrameState(button, state)
    end
    if not ok then
        return false, "native special button restore failed"
    end
    if state then
        self.nativeSpecialState[button] = nil
    end
    if self.nativeSpecialButtons then
        self.nativeSpecialButtons[button] = nil
    end
    local meta = self.buttonMeta and self.buttonMeta[button]
    if self.buttonMeta then
        self.buttonMeta[button] = nil
    end
    if meta and meta.barId == "pet" and type(button.SetHotkeys) == "function" then
        pcall(button.SetHotkeys, button)
    end
    if self.nativePetDragGuardInstalled then
        self.nativePetDragGuardInstalled[button] = nil
    end
    if self.nativePetClickRefreshInstalled then
        self.nativePetClickRefreshInstalled[button] = nil
    end
    if self.fallbackPetClickInstalled then
        self.fallbackPetClickInstalled[button] = nil
    end
    return ok
end

function Factory:RestoreNativeSpecialButtons()
    if self:InCombat() then return false, "combat lockdown" end
    local failures = 0
    for button in pairs(self.nativeSpecialButtons or {}) do
        local ok = self:RestoreNativeSpecialButton(button)
        if not ok then failures = failures + 1 end
    end
    return failures == 0, failures > 0 and "native special button restore failed" or nil
end

function Factory:SetButtonMeta(button, meta)
    if not button then return nil end
    self.buttonMeta[button] = meta
    return meta
end

function Factory:GetButtonMeta(button)
    return button and self.buttonMeta and self.buttonMeta[button] or nil
end

function Factory:GetButtonCommand(button)
    local meta = self:GetButtonMeta(button)
    return meta and meta.commandName or button and button.commandName or nil
end

function Factory:GetButtonKey(button)
    local meta = self:GetButtonMeta(button)
    if meta and meta.buttonKey then return meta.buttonKey end
    if meta and meta.barId and meta.index and YAB.Keybinds and YAB.Keybinds.GetButtonKey then
        return YAB.Keybinds:GetButtonKey(meta.barId, meta.index)
    end
    return nil
end

local function GetButtonCooldown(button)
    return button and (button.cooldown or button.Cooldown) or nil
end

local function ProductInCombat()
    return YAB.Adapter and YAB.Adapter.InCombat and YAB.Adapter:InCombat() or false
end

function Factory:GetTooltipMode()
    local db = YAB.GetDB and YAB:GetDB() or nil
    local mode = db and db.interaction and db.interaction.tooltipMode
    return mode == "outOfCombat" and "outOfCombat" or "always"
end

local function SetScriptSafe(frame, scriptName, handler)
    if not (frame and scriptName and type(frame.SetScript) == "function") then return false end
    local ok = pcall(frame.SetScript, frame, scriptName, handler)
    return ok == true
end

local function GetDetachedActionSlot(button)
    if not button then return nil end
    local meta = Factory:GetButtonMeta(button)
    local slot = meta and meta.slot or button.yabSlot or button.action
    if slot == nil and button.GetAttribute then
        local ok, value = pcall(button.GetAttribute, button, "action")
        if ok then slot = value end
    end
    if type(slot) == "number" then return slot end
    return tonumber(slot)
end

local function GetActionSpellID(slot)
    if not (slot and _G.GetActionInfo) then return nil end
    local actionType, id, subType = _G.GetActionInfo(slot)
    if actionType == "spell" then
        return id
    elseif actionType == "macro" and subType == "spell" then
        return id
    end
    return nil
end

local function IsPressHoldSpell(spellID)
    if not spellID then return false end
    local spell = _G.C_Spell
    if spell and type(spell.IsPressHoldReleaseSpell) == "function" then
        local ok, result = pcall(spell.IsPressHoldReleaseSpell, spellID)
        if ok then return result == true end
    end
    if type(_G.IsPressHoldReleaseSpell) == "function" then
        local ok, result = pcall(_G.IsPressHoldReleaseSpell, spellID)
        if ok then return result == true end
    end
    return false
end

local function ApplyPressAndHoldAttributes(button, slot)
    if not (button and button.SetAttribute) or ProductInCombat() then return false end
    local pressAndHold = IsPressHoldSpell(GetActionSpellID(slot))
    pcall(button.SetAttribute, button, "pressAndHoldAction", pressAndHold)
    pcall(button.SetAttribute, button, "typerelease", "actionrelease")
    return true
end

local function NormalizeBoolean(value)
    if value == nil then return nil end
    if value == true or value == 1 or value == "1" then return true end
    if value == false or value == 0 or value == "0" then return false end
    return false
end

local function ReadCVarBool(name)
    if type(_G.GetCVarBool) == "function" then
        local ok, value = pcall(_G.GetCVarBool, name)
        if ok then return NormalizeBoolean(value) end
    end
    if type(_G.GetCVar) == "function" then
        local ok, value = pcall(_G.GetCVar, name)
        if ok then return NormalizeBoolean(value) end
    end
    return nil
end

local function IsActionBarsLocked()
    local settings = _G.Settings
    if settings and type(settings.GetValue) == "function" then
        local ok, value = pcall(settings.GetValue, "lockActionBars")
        if ok then
            local normalized = NormalizeBoolean(value)
            if normalized ~= nil then return normalized end
        end
    end
    return ReadCVarBool("lockActionBars") == true
end

local function ApplyActionButtonClickAttributes(button)
    if not (button and button.SetAttribute) or ProductInCombat() then return false end
    local keyDown = ReadCVarBool("ActionButtonUseKeyDown")
    local locked = IsActionBarsLocked()
    local ok = true
    ok = pcall(button.SetAttribute, button, "useOnKeyDown", keyDown) and ok
    ok = pcall(button.SetAttribute, button, "buttonlock", locked or nil) and ok
    ok = pcall(button.SetAttribute, button, "unlockedpreventdrag", true) and ok
    return ok == true
end

function Factory:ApplyClickAttributes(button)
    return ApplyActionButtonClickAttributes(button)
end

local function CreateClassFlyoutPanel(holder, template)
    local panel = CreateFrame("Frame", nil, holder, template)
    -- Class menus sit above gameplay and design overlays, below tooltips.
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    return panel
end

function Factory:CreateMageScrollPanel(holder)
    if self:InCombat() then return nil end
    local panel = CreateClassFlyoutPanel(holder, "SecureHandlerShowHideTemplate")
    panel:SetAttribute("_onhide", "self:Hide()")
    panel:Hide()
    return panel
end

-- Resolve only native name mappings prepared for this row. A class action may
-- try another prepared member, but an explicitly clicked member never retargets.
local BLESSING_CAST = [[
    if not row then return false end
    local spell = row:GetAttribute("blessing")
    if not spell or spell == 0 then return false end
    local recipient = self
    local index = recipient:GetAttribute("blessing-target-index")
    local targetFrame = index and owner:GetFrameRef("blessing-target" .. index)
    local target = targetFrame and targetFrame:GetAttribute("unit")
    if not target or not UnitExists(target) or UnitIsDead(target) or UnitIsGhost(target) then
        if self:GetAttribute("blessing-member") then return false end
        target = nil
        for i = 1, row:GetAttribute("members") do
            local candidate = row:GetFrameRef("member" .. i)
            local candidateIndex = candidate:GetAttribute("blessing-target-index")
            if candidateIndex ~= index then
                local frame = owner:GetFrameRef("blessing-target" .. candidateIndex)
                local unit = frame and frame:GetAttribute("unit")
                if unit and UnitExists(unit) and not UnitIsDead(unit) and not UnitIsGhost(unit) then
                    recipient, index, target = candidate, candidateIndex, unit
                    break
                end
            end
        end
        if not target then return false end
    end
    local name = recipient:GetAttribute("blessing-target-name")
    local class = row:GetAttribute("class")
    local cast, toolbar = row:GetFrameRef("cast"), row:GetFrameRef("toolbar")
    local changed = owner:GetAttribute("team-class") ~= class
    if changed then owner:SetAttribute("team-class", class) end
    if toolbar and not toolbar:GetAttribute("blessing-bar-enabled") then toolbar = nil end
    for i = 1, 3 do
        local action = i == 1 and owner or i == 2 and cast or toolbar
        if action and (action:GetAttribute("blessing-target-index") ~= index
            or action:GetAttribute("unit1") ~= target or action:GetAttribute("spell1") ~= spell
            or action:GetAttribute("type1") ~= "spell") then
            changed = true
            action:SetAttribute("blessing-target-index", index)
            action:SetAttribute("blessing-target-name", name)
            action:SetAttribute("type1", "spell")
            action:SetAttribute("spell1", spell)
            action:SetAttribute("unit1", target)
            action:SetAttribute("*type-Keybind", "spell")
            action:SetAttribute("*spell-Keybind", spell)
            action:SetAttribute("*unit-Keybind", target)
        end
    end
    if self:GetAttribute("blessing-member") then self:SetAttribute("unit1", target) end
    if changed then owner:CallMethod("TeamClassSelected") end
    owner:CallMethod("TeamBlessingSubmitted", index, spell)
    return nil, true
]]
local BLESSING_CAST_DONE = [[
    local owner = self:GetFrameRef("owner") or self
    owner:CallMethod("TeamBlessingSubmissionEnded")
]]

local CLASS_TOOL_OPEN = [[
    if (button == "LeftButton" or button == "Keybind") and (self:GetAttribute("team-rows") or 0) > 0 then
        if not self:GetAttribute("class-tool-interactive") then return false end
        local owner = self
        local class = owner:GetAttribute("team-class")
        local row = class and owner:GetFrameRef("blessing-row-" .. class)
]] .. BLESSING_CAST .. [[
    end
    if button == "RightButton" and not down then
        local interactive = self:GetAttribute("class-tool-interactive")
        local targetCraft = self:GetAttribute("class-tool-target-craft")
        if (not interactive and not targetCraft) or self:GetAttribute("class-tool-hover-menu") then return end
        local panel = self:GetFrameRef("class-tool-panel")
        if targetCraft and IsControlKeyDown()
            and not IsAltKeyDown() and not IsShiftKeyDown() then
            if panel then panel:Hide() end
            local spell = self:GetAttribute("class-tool-target-spell")
            self:SetAttribute("class-tool-target-spell", nil)
            if not interactive or not spell or SecureCmdOptionParse("[nocombat] allow") ~= "allow" then return false end
            self:SetAttribute("ctrl-type2", "spell")
            self:SetAttribute("ctrl-spell2", spell)
            return nil, true
        end
        if not interactive then return end
        if self:GetAttribute("class-tool-shift-menu") and not IsShiftKeyDown() then
            if panel then panel:Hide() end
            return
        end
        if panel and (self:GetAttribute("class-tool-choices") or 0) > 0 then
            if panel:IsShown() then panel:Hide() else
                local rows = self:GetAttribute("team-rows") or 0
                for i = 1, rows do
                    local row = self:GetFrameRef("team-row" .. i)
                    row:GetFrameRef("choices"):Hide()
                    row:GetFrameRef("members-panel"):Hide()
                end
                if rows > 0 then self:RunAttribute("team-layout") end
                panel:Show()
            end
        end
    end
]]
local CLASS_TOOL_TARGET_CRAFT_DONE = [[
    self:SetAttribute("ctrl-type2", "none")
    self:SetAttribute("ctrl-spell2", nil)
]]
local CLASS_TOOL_SELECT = [[
    if down then return false end
    local owner = self:GetFrameRef("class-tool-owner")
    local panel = self:GetParent()
    if not owner:GetAttribute("class-tool-interactive") then return false end
    if self:GetAttribute("class-tool-cast-only") then
        if button ~= "LeftButton" then return false end
        if owner:GetAttribute("class-tool-enhancement") and (not self:GetAttribute("class-tool-ready")
            or IsAltKeyDown() or SecureCmdOptionParse("[nocombat] allow") ~= "allow") then return false end
        panel:Hide()
        return
    end
    local selectOnRight = self:GetAttribute("class-tool-select-on-right")
    if selectOnRight and button == "LeftButton" then
        panel:Hide()
        return
    end
    if button ~= (selectOnRight and "RightButton" or "LeftButton") then return false end
    local value = self:GetAttribute("class-tool-value")
    owner:SetAttribute("class-tool-selected", value)
    local updatesRight = owner:GetAttribute("class-tool-shift-menu") or owner:GetAttribute("class-tool-paired")
    for _, field in ipairs(newtable("type", "spell", "item", "macrotext", "unit")) do
        local action = self:GetAttribute("selected-" .. field)
        owner:SetAttribute(field .. "1", action)
        owner:SetAttribute("*" .. field .. "-Keybind", action)
        if updatesRight then
            owner:SetAttribute(field .. "2", self:GetAttribute("selected-right-" .. field))
        end
    end
    -- Checked visuals are updated by the ordinary owner refresh, outside this restricted handle API.
    owner:CallMethod("ClassToolSelected", value)
    panel:Hide()
    if selectOnRight then return false end
]]

local ENHANCEMENT_HOVER = [[
    if not self:GetAttribute("class-tool-interactive") or IsAltKeyDown() or IsShiftKeyDown() then return end
    local other = self:GetFrameRef("other-hand-panel")
    if other then other:Hide() end
    if (self:GetAttribute("class-tool-choices") or 0) > 0 then self:GetFrameRef("class-tool-panel"):Show() end
]]
local ENHANCEMENT_CLICK = [[
    self:GetFrameRef("class-tool-panel"):Hide()
    if (button ~= "LeftButton" and button ~= "Keybind") or not self:GetAttribute("class-tool-interactive")
        or not self:GetAttribute("class-tool-ready") or SecureCmdOptionParse("[nocombat] allow") ~= "allow"
        or (button == "LeftButton" and (IsAltKeyDown() or IsShiftKeyDown())) then return false end
]]

local HUNTER_TRACKING_HOVER = [[
    if not self:GetAttribute("class-tool-interactive") or IsAltKeyDown() or IsShiftKeyDown() then return end
    local pet = self:GetFrameRef("hunter-pet-panel")
    if pet then pet:Hide() end
    self:GetFrameRef("class-tool-panel"):Show()
]]

function Factory:CreateClassTool(holder, id, key, hoverMenu, targetCraft)
    if self:InCombat() then return end
    local button = CreateFrame("CheckButton", self:FrameName("ClassTool", id, key), holder,
        hoverMenu and "SecureActionButtonTemplate,SecureHandlerBaseTemplate,SecureHandlerEnterLeaveTemplate"
            or "SecureActionButtonTemplate,SecureHandlerBaseTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    local panel = self:CreateMageScrollPanel(holder)
    local open = CLASS_TOOL_OPEN
    if hoverMenu then
        button:SetAttribute("class-tool-hover-menu", true)
        panel:EnableMouse(true)
        if hoverMenu == "enhancement" then
            button:SetAttribute("class-tool-enhancement", true)
            button:SetAttribute("_onenter", ENHANCEMENT_HOVER)
            open = ENHANCEMENT_CLICK
        elseif id == "aspects" and key == "tracking" then
            button:SetAttribute("_onenter", HUNTER_TRACKING_HOVER)
            open = [[
                self:GetFrameRef("class-tool-panel"):Hide()
                if button == "RightButton" and self:GetAttribute("tracking-native")
                    and SecureCmdOptionParse("[nocombat] allow") == "allow" then return false end
            ]]
        end
    end
    if targetCraft then
        button:SetAttribute("class-tool-target-craft", true)
        button:SetAttribute("ctrl-type2", "none")
    end
    button:SetFrameRef("class-tool-panel", panel)
    local post = targetCraft and CLASS_TOOL_TARGET_CRAFT_DONE
        or id == "paladinTools" and key == "teamBlessing" and BLESSING_CAST_DONE
    button:WrapScript(button, "OnClick", open, post or nil)
    self:SetButtonMeta(button, { barId = id, tool = key })
    self:PrepareClassToolPanel(panel, button, id .. key)
    return button, panel
end

function Factory:PrepareClassToolPanel(panel, opener, suffix)
    if self:InCombat() or panel.classToolClose then return end
    local close = CreateFrame("Button", self:FrameName("ClassToolClose", suffix, 1), panel, "SecureHandlerClickTemplate")
    close:RegisterForClicks("AnyUp")
    close:SetAttribute("_onclick", "self:GetParent():Hide()")
    panel:SetFrameRef("class-tool-close", close)
    panel:SetFrameRef("class-tool-opener", opener)
    panel:SetAttribute("_onshow", [[
        self:SetBindingClick(true, "ESCAPE", self:GetFrameRef("class-tool-close"):GetName(), "LeftButton")
        if not self:GetAttribute("class-tool-persistent") then
            self:RegisterAutoHide(0.4)
            self:AddToAutoHide(self:GetFrameRef("class-tool-opener"))
        end
    ]])
    panel:SetAttribute("_onhide", "self:ClearBindings(); self:UnregisterAutoHide(); self:Hide()")
    panel.classToolClose = close
end

function Factory:CreateClassToolChoice(panel, owner, index)
    if self:InCombat() then return end
    local button = CreateFrame("CheckButton", nil, panel, "SecureActionButtonTemplate,SecureHandlerBaseTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetFrameRef("class-tool-owner", owner)
    button:WrapScript(button, "OnClick", CLASS_TOOL_SELECT)
    owner:SetFrameRef("choice" .. index, button)
    self:SetButtonMeta(button, { barId = self:GetButtonMeta(owner).barId, classToolChoice = true })
    return button
end

-- All target/spell alternatives are prepared out of combat. Click handlers only
-- select those alternatives; ordinary callbacks never repair protected actions.
function Factory:CreateBlessingControl(parent, owner, row, kind, index)
    if self:InCombat() then return end
    local name = (kind == "toolbar" or kind == "manage") and self:FrameName("ClassTool", "paladinBlessings", index or "manage") or nil
    local button = CreateFrame("CheckButton", name, parent, "SecureActionButtonTemplate,SecureHandlerBaseTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("alt-type1", "none")
    if name then button:SetAttribute("blessing-opener-name",name) end
    button:SetFrameRef("owner", owner)
    button:SetFrameRef("row", row)
    self:SetButtonMeta(button, {barId="paladinTools",classToolChoice=true})
    if kind == "manage" then
        button:WrapScript(button, "OnClick", [[
            if down or (button == "LeftButton" and (IsAltKeyDown() or IsShiftKeyDown())) or not self:GetAttribute("blessing-bar-enabled") then return false end
            local owner = self:GetFrameRef("owner")
            if not owner:GetAttribute("class-tool-interactive") then return false end
            local panel = owner:GetFrameRef("class-tool-panel")
            if panel:IsShown() then panel:Hide() else
                for i = 1, owner:GetAttribute("team-rows") do
                    local row = owner:GetFrameRef("team-row" .. i)
                    row:GetFrameRef("choices"):Hide();row:GetFrameRef("members-panel"):Hide()
                end
                if not panel:GetAttribute("blessing-panel-moved") then
                    panel:SetAttribute("blessing-panel-opener",self:GetAttribute("blessing-opener-name"))
                    panel:ClearAllPoints();panel:SetPoint("BOTTOMLEFT",self,"TOPLEFT",0,12)
                end
                owner:RunAttribute("team-layout");panel:Show()
            end
            return false
        ]])
    elseif kind == "choice" then
        button:WrapScript(button, "OnClick", [[
            if down or button ~= "LeftButton" or IsAltKeyDown() then return false end
            local row, owner = self:GetFrameRef("row"), self:GetFrameRef("owner")
            if not owner:GetAttribute("class-tool-interactive") then return false end
            local value = self:GetAttribute("value")
            row:SetAttribute("blessing", value)
            local cast = row:GetFrameRef("cast")
            local index = cast:GetAttribute("blessing-target-index")
            local targetFrame = index and owner:GetFrameRef("blessing-target" .. index)
            local target = targetFrame and targetFrame:GetAttribute("unit")
            cast:SetAttribute("type1", value > 0 and targetFrame and "spell" or "none")
            cast:SetAttribute("spell1", value > 0 and value or nil)
            cast:SetAttribute("unit1", target)
            if value > 0 then cast:Show() else cast:Hide() end
            for i = 1, row:GetAttribute("members") do
                local member = row:GetFrameRef("member" .. i)
                member:SetAttribute("type1", value > 0 and "spell" or "none")
                member:SetAttribute("spell1", value > 0 and value or nil)
            end
            owner:SetAttribute("team-class", row:GetAttribute("class"))
            owner:SetAttribute("blessing-target-index", cast:GetAttribute("blessing-target-index"))
            owner:SetAttribute("blessing-target-name", cast:GetAttribute("blessing-target-name"))
            owner:SetAttribute("type1", value > 0 and targetFrame and "spell" or "none")
            owner:SetAttribute("spell1", value > 0 and value or nil)
            owner:SetAttribute("unit1", target)
            owner:SetAttribute("*type-Keybind", value > 0 and targetFrame and "spell" or "none")
            owner:SetAttribute("*spell-Keybind", value > 0 and value or nil)
            owner:SetAttribute("*unit-Keybind", target)
            local toolbar = row:GetFrameRef("toolbar")
            if toolbar and toolbar:GetAttribute("blessing-bar-enabled") then
                toolbar:SetAttribute("type1", value > 0 and targetFrame and "spell" or "none")
                toolbar:SetAttribute("spell1", value > 0 and value or nil)
                toolbar:SetAttribute("unit1", target)
                toolbar:SetAttribute("*type-Keybind", value > 0 and targetFrame and "spell" or "none")
                toolbar:SetAttribute("*spell-Keybind", value > 0 and value or nil)
                toolbar:SetAttribute("*unit-Keybind", target)
            end
            row:GetFrameRef("choices"):Hide()
            row:CallMethod("SelectionChanged", value)
            return false
        ]])
    elseif kind == "select" then
        button:WrapScript(button, "OnClick", [[
            if down or button ~= "LeftButton" then return false end
            local row, owner = self:GetFrameRef("row"), self:GetFrameRef("owner")
            local menu = row:GetFrameRef("choices")
            if menu:IsShown() then menu:Hide() else
                for i = 1, owner:GetAttribute("team-rows") do owner:GetFrameRef("team-row" .. i):GetFrameRef("choices"):Hide() end
                menu:Show()
            end
            return false
        ]])
    elseif kind == "members" then
        button:WrapScript(button, "OnClick", [[
            if down or button ~= "LeftButton" then return false end
            local row = self:GetFrameRef("row")
            local panel = row:GetFrameRef("members-panel")
            local owner = self:GetFrameRef("owner")
            if panel:IsShown() then panel:Hide() else
                for i = 1, owner:GetAttribute("team-rows") do
                    owner:GetFrameRef("team-row" .. i):GetFrameRef("members-panel"):Hide()
                end
                panel:Show()
            end
            owner:RunAttribute("team-layout")
            return false
        ]])
    else
        button:WrapScript(button, "OnClick", [[
            if down or (button == "LeftButton" and (IsAltKeyDown() or IsShiftKeyDown())) then return false end
            local owner, row = self:GetFrameRef("owner"), self:GetFrameRef("row")
            if button == "RightButton" and self:GetAttribute("blessing-toolbar") then
                if not owner:GetAttribute("class-tool-interactive") then return false end
                local panel = owner:GetFrameRef("class-tool-panel")
                for i = 1, owner:GetAttribute("team-rows") do
                    local other = owner:GetFrameRef("team-row" .. i)
                    other:GetFrameRef("members-panel"):Hide()
                    other:GetFrameRef("choices"):Hide()
                end
                if not panel:GetAttribute("blessing-panel-moved") then
                    panel:SetAttribute("blessing-panel-opener",self:GetAttribute("blessing-opener-name"))
                    panel:ClearAllPoints();panel:SetPoint("BOTTOMLEFT",self,"TOPLEFT",0,12)
                end
                owner:RunAttribute("team-layout");panel:Show()
                return false
            end
            if button ~= "LeftButton" and button ~= "Keybind" then return false end
            if not owner:GetAttribute("class-tool-interactive") then return false end
            if self:GetAttribute("blessing-toolbar") and not self:GetAttribute("blessing-bar-enabled") then return false end
        ]] .. BLESSING_CAST, BLESSING_CAST_DONE)
    end
    return button
end

function Factory:CreateBlessingRow(panel)
    if self:InCombat() then return end
    return CreateFrame("Frame", nil, panel, "SecureHandlerBaseTemplate")
end

-- The engine maintains the name-to-unit mapping even when raid slots reorder.
-- Each prepared member owns one invisible native header and one preallocated child.
function Factory:CreateBlessingTarget(parent)
    if self:InCombat() then return end
    local header=CreateFrame("Frame",nil,parent,"SecureGroupHeaderTemplate")
    header:SetAttribute("_ignore",true)
    header:SetAlpha(0);header:SetPoint("TOPLEFT",parent,"TOPLEFT",0,0)
    for _,flag in ipairs({"showRaid","showParty","showPlayer","showSolo"}) do header:SetAttribute(flag,true) end
    header:SetAttribute("unitsPerColumn",1);header:SetAttribute("maxColumns",1)
    header:SetAttribute("nameList","");header:SetAttribute("sortMethod","NAMELIST")
    local child=CreateFrame("Frame",nil,header,"SecureHandlerBaseTemplate")
    child:SetSize(1,1)
    header:SetAttribute("child1",child)
    header:SetAttribute("_ignore",nil)
    return header,child
end

function Factory:PrepareBlessingTarget(header,name,unit)
    if self:InCombat() then return end
    if header:IsShown() and header:GetAttribute("nameList")==name and header:GetAttribute("child1"):GetAttribute("unit")==unit then return end
    header:Hide()
    header:GetAttribute("child1"):SetAttribute("unit",unit)
    header:SetAttribute("nameList",name)
    SecureGroupHeader_OnLoad(header)
    header:Show()
end

function Factory:ReleaseBlessingTarget(header)
    if self:InCombat() or not header then return end
    if not header:IsShown() and header:GetAttribute("nameList")=="" and not header:IsEventRegistered("GROUP_ROSTER_UPDATE") then return end
    header:Hide();header:UnregisterAllEvents()
    header:SetAttribute("nameList","")
    header:GetAttribute("child1"):SetAttribute("unit",nil)
end

function Factory:PrepareBlessingLayout(owner, rows, layout)
    if self:InCombat() then return end
    owner:SetAttribute("team-rows", #rows)
    owner:SetAttribute("team-layout-top",layout and layout.top or 48)
    owner:SetAttribute("team-layout-left",layout and layout.padding or 10)
    owner:SetAttribute("team-layout-step",layout and layout.rowHeight or 36)
    owner:SetAttribute("team-layout-footer",layout and layout.footer or 34)
    for i, row in ipairs(rows) do
        owner:SetFrameRef("team-row" .. i, row)
        owner:SetFrameRef("blessing-row-" .. row:GetAttribute("class"), row)
    end
    owner:SetAttribute("team-layout", [[
        local panel = self:GetFrameRef("class-tool-panel")
        local y = self:GetAttribute("team-layout-top")
        for i = 1, self:GetAttribute("team-rows") do
            local row = self:GetFrameRef("team-row" .. i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", self:GetAttribute("team-layout-left"), -y)
            y = y + self:GetAttribute("team-layout-step")
            if row:GetFrameRef("members-panel"):IsShown() then y = y + row:GetAttribute("member-height") end
        end
        panel:SetHeight(y + self:GetAttribute("team-layout-footer"))
    ]])
end

function Factory:CreateMageToolButton(holder, key, panel)
    if self:InCombat() then return nil end
    local button = CreateFrame("CheckButton", self:FrameName("MageTool", "mageTools", key), holder,
        "SecureActionButtonTemplate,SecureHandlerBaseTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    self:ApplyClickAttributes(button)
    self:SetButtonMeta(button, { barId = "mageTools", tool = key })
    self:SetSecureAttribute(button, "alt-type1", "none")
    if key == "scroll" then
        button:SetFrameRef("scrolls", panel)
        self:PrepareClassToolPanel(panel, button, "MageScrolls")
        button:WrapScript(button, "OnClick", [[
            if button == "RightButton" and not down then
                local panel = self:GetFrameRef("scrolls")
                if panel:IsShown() then panel:Hide()
                elseif (self:GetAttribute("scroll-count") or 0) > 0 then panel:Show() end
            end
        ]])
    end
    if YAB.ClassTools and YAB.ClassTools.PrepareButton then YAB.ClassTools:PrepareButton(button, "mageTools", key) end
    return button
end

function Factory:ClearMageTool(button)
    for _, key in ipairs({ "type", "type1", "type2", "type3", "spell1", "spell2", "spell3", "macrotext1", "item",
        "unit", "unit1", "unit2", "checkselfcast", "checkfocuscast" }) do
        self:SetSecureAttribute(button, key, nil)
    end
    self:SetSecureAttribute(button, "*type-Keybind", "none")
end

function Factory:ConfigureMageTool(button, key, config, inventory, editing)
    self:ClearMageTool(button)
    self:ApplyClickAttributes(button)
    if editing then return end
    local data, spell = YAB.MageData, YUI.API.Spell
    local function Bind(mouse, id)
        local info = spell.GetInfo(id)
        local name = info and YUI.API.Security.SafeString(info.name)
        self:SetSecureAttribute(button, "type" .. mouse, name and "spell" or nil)
        self:SetSecureAttribute(button, "spell" .. mouse, name)
    end
    self:SetSecureAttribute(button, "unit", key ~= "intellect" and "player" or nil)
    self:SetSecureAttribute(button, "checkselfcast", key == "intellect" or nil)
    self:SetSecureAttribute(button, "checkfocuscast", key == "intellect" or nil)
    if key == "scroll" then
        local target = inventory.target
        local info = spell.GetInfo(data.comprehendSpellID)
        local name = info and YUI.API.Security.SafeString(info.name)
        if target and name and spell.GetKnownState(data.comprehendSpellID) == true then
            self:SetSecureAttribute(button, "type1", "macro")
            -- Bag coordinates cannot be rebound in combat; never target a stale combat slot.
            self:SetSecureAttribute(button, "macrotext1", "/cast [nocombat] " .. name
                .. "\n/use [nocombat] " .. target.bag .. " " .. target.slot)
        end
    elseif key == "intellect" then
        Bind(1, data.intellectSpellID); Bind(2, data.brillianceSpellID)
    else
        Bind(1, YAB.MageTools:ResolveArmor(config.mageArmorLeft))
        Bind(2, YAB.MageTools:ResolveArmor(config.mageArmorRight or "mage"))
    end
    if YAB.ClassTools and YAB.ClassTools.PrepareButton then YAB.ClassTools:PrepareButton(button, "mageTools", key) end
end

function Factory:CreateMageScrollChoice(panel, index)
    if self:InCombat() then return nil end
    local button = CreateFrame("CheckButton", nil, panel, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    self:ApplyClickAttributes(button)
    self:SetButtonMeta(button, { barId = "mageTools", scrollIndex = index })
    panel:WrapScript(button, "OnClick", "return nil, true", [[if not down then self:GetParent():Hide() end]])
    return button
end

function Factory:CreateClassSpellButton(holder, index)
    if self:InCombat() or not (Client.classBars == true and holder) then return nil end
    local button = CreateFrame("CheckButton", self:FrameName("Aspect", "aspects", index),
        holder, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    local key = YAB.Keybinds:GetButtonKey("aspects", index)
    self:SetButtonMeta(button, { barId = "aspects", index = index, buttonKey = key })
    self:ApplyClickAttributes(button)
    return button
end

local TOTEM_SET_PAGE = [[
    local page = ...
    if not page or page < 1 or page > 3 then return end
    if page ~= 1 and not self:GetAttribute("summon" .. page) then return end
    local base = self:GetAttribute("action-base")
    if not base then return end
    for slot = 1, 4 do
        local main = self:GetFrameRef("slot" .. slot)
        if main then
            main:SetAttribute("action", base + (page - 1) * 4 + slot)
            main:SetAttribute("*action-Keybind", base + (page - 1) * 4 + slot)
        end
    end
    for i = 1, self:GetAttribute("selector-count") or 0 do
        local selector = self:GetFrameRef("selector" .. i)
        if selector then
            selector:SetAttribute("action", base + (page - 1) * 4 + selector:GetAttribute("totem-slot"))
        end
    end
    local summon = self:GetFrameRef("summon")
    if summon then
        summon:SetAttribute("spell", self:GetAttribute("summon" .. page))
        summon:SetAttribute("*spell-Keybind", self:GetAttribute("summon" .. page))
    end
    self:SetAttribute("totem-page", page)
    self:CallMethod("TotemPageChanged", page)
]]

local TOTEM_HOVER = [[
    local controller = self:GetFrameRef("totem-controller")
    local panel = self:GetFrameRef("totem-panel")
    if not controller or not panel or not controller:GetAttribute("interactive") then return end
    if self:GetAttribute("class-tool-hover-menu") and (not self:GetAttribute("class-tool-interactive")
        or (self:GetAttribute("class-tool-choices") or 0) == 0) then return end
    for i = 1, controller:GetAttribute("panel-count") do
        local other = controller:GetFrameRef("panel" .. i)
        if other and other ~= panel then other:Hide() end
    end
    panel:Show()
    panel:RegisterAutoHide(0.1)
    panel:AddToAutoHide(self)
    controller:CallMethod("TotemPresentationShown")
]]

local TOTEM_CLOSE_PANELS = [[
    for i = 1, self:GetAttribute("panel-count") do
        local panel = self:GetFrameRef("panel" .. i)
        if panel then panel:Hide() end
    end
]]

local TOTEM_SELECT_PAGE = [[
    if not down and button == "LeftButton" then
        local controller = self:GetFrameRef("totem-controller")
        if controller and controller:GetAttribute("interactive") then
            controller:RunAttribute("set-totem-page", self:GetAttribute("totem-page"))
        end
    end
    return nil, true
]]

local TOTEM_CLOSE_AFTER_CLICK = [[
    if not down and (button == "LeftButton" or button == "RightButton") then
        local panel = self:GetFrameRef("totem-panel")
        if panel then panel:Hide() end
        local controller = self:GetFrameRef("totem-controller")
        if controller and button == "RightButton" and self:GetAttribute("totem-slot") then
            controller:CallMethod("TotemSelectionChanged")
        end
    end
]]

function Factory:CreateTotemController(holder)
    if self:InCombat() or Client.classBars ~= true then return nil end
    local controller = CreateFrame("Frame", nil, holder,
        "SecureHandlerBaseTemplate,SecureHandlerShowHideTemplate")
    controller:SetAttribute("panel-count", 5)
    controller:SetAttribute("set-totem-page", TOTEM_SET_PAGE)
    controller:SetAttribute("_onhide", TOTEM_CLOSE_PANELS)
    controller:SetAttribute("_onshow", [[self:CallMethod("TotemPresentationShown")]])
    return controller
end

function Factory:CreateTotemPanel(holder, controller, index)
    if self:InCombat() or Client.classBars ~= true then return nil end
    local panel = CreateClassFlyoutPanel(holder, "SecureHandlerBaseTemplate,SecureHandlerShowHideTemplate")
    panel:EnableMouse(true)
    panel:SetAttribute("_onhide", [[self:UnregisterAutoHide()]])
    panel:Hide()
    controller:SetFrameRef("panel" .. index, panel)
    return panel
end

function Factory:CreateTotemButton(holder, role, index)
    if self:InCombat() or Client.classBars ~= true then return nil end
    local name = self:FrameName("Totem_" .. role, "totems", index)
    local button = CreateFrame("CheckButton", name, holder,
        "SecureActionButtonTemplate,SecureHandlerEnterLeaveTemplate")
    button:SetID(0)
    button:RegisterForClicks("AnyUp", "AnyDown")
    self:ApplyClickAttributes(button)
    self:SetButtonMeta(button, { barId = "totems", kind = "totems", role = role, index = index })
    return button
end

function Factory:PrepareTotemOpener(button, panel, controller, index)
    if self:InCombat() then return end
    button:SetFrameRef("totem-controller", controller)
    button:SetFrameRef("totem-panel", panel)
    if index then
        controller:SetFrameRef("panel" .. index, panel)
        controller:SetAttribute("panel-count", math.max(controller:GetAttribute("panel-count"), index))
    end
    button:SetAttribute("_onenter", TOTEM_HOVER)
    self:PrepareClassToolPanel(panel, button, button:GetName())
end

function Factory:CloseTotemPanels(controller)
    if not self:InCombat() then controller:Execute(TOTEM_CLOSE_PANELS) end
end

function Factory:PrepareTotemChoice(button, panel, controller, page)
    if self:InCombat() then return end
    button:SetFrameRef("totem-controller", controller)
    button:SetFrameRef("totem-panel", panel)
    if page then button:RegisterForClicks("LeftButtonUp")
    else button:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    button:SetAttribute("useOnKeyDown", false)
    if page then
        button:SetAttribute("totem-page", page)
        panel:WrapScript(button, "OnClick", TOTEM_SELECT_PAGE, TOTEM_CLOSE_AFTER_CLICK)
    else
        panel:WrapScript(button, "OnClick", [[
            local controller = self:GetFrameRef("totem-controller")
            if down or (button ~= "LeftButton" and button ~= "RightButton")
                or not controller or not controller:GetAttribute("interactive") then return false end
            if button == "LeftButton" and self:GetAttribute("spell") == 0 then return false end
            return nil, true
        ]], TOTEM_CLOSE_AFTER_CLICK)
    end
end

function Factory:SetTotemPage(controller, page)
    if self:InCombat() or type(page) ~= "number" or page % 1 ~= 0 or page < 1 or page > 3 then return false end
    controller:Execute("self:RunAttribute('set-totem-page', " .. page .. ")")
    return true
end

function Factory:ApplyTotemBindings(controller, bindings)
    if self:InCombat() then return false end
    ClearOverrideBindings(controller)
    for _, binding in ipairs(bindings) do
        if binding.primaryKey then SetOverrideBindingClick(controller, false, binding.primaryKey, binding.buttonName, binding.clickButton or "LeftButton") end
        if binding.secondaryKey then SetOverrideBindingClick(controller, false, binding.secondaryKey, binding.buttonName, binding.clickButton or "LeftButton") end
    end
    return true
end


function Factory:LinkHunterPanels(button, panel, pet)
    if self:InCombat() or not pet.toggle then return end
    button:SetFrameRef("hunter-pet-panel", pet.panel)
    pet.toggle:SetFrameRef("hunter-tracking-panel", panel)
end

local PET_UTILITY_CLICK_PRE = [[
    if button ~= "LeftButton" and button ~= "Keybind" then return false end
    if button == "LeftButton" and (IsAltKeyDown() or IsShiftKeyDown()) then return false end
    if button == "Keybind" then return nil, "toggle" end
    if self:GetAttribute("yab-pet-utility-drop") then
        if self:GetAttribute("yab-pet-feed-click") then
            self:SetAttribute("yab-pet-feed-click", nil)
            return nil, "feed"
        end
        return false
    end
    return nil, "toggle"
]]
local PET_UTILITY_CLICK_POST = [[
    self:SetAttribute("type", nil)
    if message == "toggle" and self:GetAttribute("yab-pet-utilities-enabled") then
        local tracking = self:GetFrameRef("hunter-tracking-panel")
        if tracking then tracking:Hide() end
        local panel = self:GetFrameRef("petUtilities")
        if panel:IsShown() then panel:Hide() else panel:Show() end
        self:SetAttribute("yab-pet-toggle-this-press", true)
    end
]]
local PET_UTILITY_RESET_DROP = [[
    self:SetAttribute("yab-pet-utility-drop", nil)
    self:SetAttribute("yab-pet-feed-click", nil)
    self:SetAttribute("yab-pet-toggle-this-press", nil)
    self:SetAttribute("type", nil)
]]
local PET_UTILITY_MOUSE_DOWN = PET_UTILITY_RESET_DROP .. [[
    self:SetAttribute("yab-pet-panel-before-press", self:GetFrameRef("petUtilities"):IsShown())
]]
local PET_UTILITY_RECEIVE_DRAG = [[
    if not kind or self:GetAttribute("yab-pet-utility-drop") then return false end
    self:SetAttribute("yab-pet-utility-drop", true)
    self:SetAttribute("type", nil)
    if self:GetAttribute("yab-pet-toggle-this-press") then
        local panel = self:GetFrameRef("petUtilities")
        if self:GetAttribute("yab-pet-panel-before-press") then panel:Show() else panel:Hide() end
        self:SetAttribute("yab-pet-toggle-this-press", nil)
    end
    if kind == "item" and self:GetAttribute("yab-pet-utilities-enabled") then
        self:CallMethod("PreparePetFeed")
    end
    if self:GetAttribute("type") ~= "target" then return false end
    return "message", "feed"
]]
local PET_UTILITY_FEED_POST = [[
    self:SetAttribute("type", nil)
]]
local PET_UTILITY_CLOSE = [[
    if not down then self:GetParent():Hide() end
]]

function Factory:CreatePetUtilityPanel(holder)
    if self:InCombat() or Client.classBars ~= true then return nil end
    local panel = CreateClassFlyoutPanel(holder, "SecureHandlerShowHideTemplate")
    -- A hidden parent must not reopen an old popup when it becomes visible again.
    panel:SetAttribute("_onhide", "self:Hide()")
    panel:Hide()
    local toggle = CreateFrame("CheckButton", self:FrameName("PetUtilityToggle", "aspects", 1), holder,
        "SecureActionButtonTemplate,SecureHandlerMouseUpDownTemplate,SecureHandlerEnterLeaveTemplate")
    toggle:RegisterForClicks("AnyUp")
    toggle:SetFrameRef("petUtilities", panel)
    self:PrepareClassToolPanel(panel, toggle, "HunterUtilities")
    toggle:SetAttribute("unit", "pet")
    toggle:SetAttribute("useOnKeyDown", false)
    -- Native drag scripts supply no button argument. The native friendly-unit
    -- remapping provides it without wrapping the protected action in addon Lua.
    toggle:SetAttribute("helpbutton", "LeftButton")
    toggle:SetScript("OnReceiveDrag", _G.SecureActionButton_OnClick)
    -- A fresh press or entry begins a new drop gesture. The latch survives release
    -- so a trailing click cannot toggle the popup or submit the same food twice.
    toggle:SetAttribute("_onmousedown", PET_UTILITY_MOUSE_DOWN)
    toggle:SetAttribute("_onenter", PET_UTILITY_RESET_DROP)
    toggle:WrapScript(toggle, "OnClick", PET_UTILITY_CLICK_PRE, PET_UTILITY_CLICK_POST)
    toggle:WrapScript(toggle, "OnReceiveDrag", PET_UTILITY_RECEIVE_DRAG, PET_UTILITY_FEED_POST)
    self:SetButtonMeta(toggle, { barId = "aspects", petUtility = true })
    return panel, toggle
end

function Factory:CreatePetUtilityButton(panel, index)
    if self:InCombat() or Client.classBars ~= true then return nil end
    local button = CreateFrame("CheckButton", nil, panel, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    self:SetButtonMeta(button, { barId = "aspects", petUtility = true, utilityIndex = index })
    self:ApplyClickAttributes(button)
    -- Keep the native action handler, then close on release for either click mode.
    panel:WrapScript(button, "OnClick", "return nil, true", PET_UTILITY_CLOSE)
    return button
end

local ACTION_PICKUP_CLICK_GUARD_PRE = [[
    if down and button ~= "Keybind" and ((self:GetAttribute("unlockedpreventdrag") and not self:GetAttribute("buttonlock")) or IsModifiedClick("PICKUPACTION")) then
        local useOnKeyDown = self:GetAttribute("useOnKeyDown")
        if useOnKeyDown ~= false then
            self:SetAttribute("yabPickupToggledOnDown", true)
            self:SetAttribute("yabPickupUseOnKeyDownBackup", useOnKeyDown)
            self:SetAttribute("useOnKeyDown", false)
        end
    end
]]

local ACTION_PICKUP_CLICK_GUARD_RESTORE = [[
    if self:GetAttribute("yabPickupToggledOnDown") then
        self:SetAttribute("useOnKeyDown", self:GetAttribute("yabPickupUseOnKeyDownBackup"))
        self:SetAttribute("yabPickupToggledOnDown", nil)
        self:SetAttribute("yabPickupUseOnKeyDownBackup", nil)
    end
]]

-- Keep keyboard input distinct through PreClick, then use the native left
-- action for both press and release. Mouse pickup guards must not delay keys.
local ACTION_KEYBIND_CLICK = [[
    if button == "Keybind" then return "LeftButton" end
]]

local function InstallActionPickupClickGuard(button, holder)
    if not (button and holder and type(holder.WrapScript) == "function") or ProductInCombat() then return false end
    local installed = Factory.actionPickupClickGuardInstalled
    if installed and installed[button] == holder then return true end
    SetScriptSafe(button, "PreClick", NOOP)
    SetScriptSafe(button, "PostClick", NOOP)
    local okClick = pcall(function()
        holder:WrapScript(button, "OnClick", ACTION_KEYBIND_CLICK)
    end)
    local okPost = pcall(function()
        holder:WrapScript(button, "PostClick", "if not down then return nil, true end", ACTION_PICKUP_CLICK_GUARD_RESTORE)
    end)
    local okDrag = pcall(function()
        holder:WrapScript(button, "OnDragStart", "return 'message', true", ACTION_PICKUP_CLICK_GUARD_RESTORE)
    end)
    local okPre = okClick and okPost and okDrag and pcall(function()
        holder:WrapScript(button, "PreClick", ACTION_PICKUP_CLICK_GUARD_PRE)
    end)
    if okPre and okPost and okDrag then
        installed[button] = holder
        return true
    end
    return false
end

local function ClearDetachedTooltipOwner(button)
    if not button then return end
    local tooltip = _G.GameTooltip
    if tooltip and tooltip.GetOwner and tooltip.Hide then
        local ok, owner = pcall(tooltip.GetOwner, tooltip)
        if ok and owner == button then
            pcall(tooltip.Hide, tooltip)
        end
    end
    local eventFrame = _G.ActionBarButtonEventsFrame
    if eventFrame and eventFrame.tooltipOwner == button then
        eventFrame.tooltipOwner = nil
    end
    local actionEvents = _G.ActionBarActionEventsFrame
    if actionEvents and actionEvents.tooltipOwner == button then
        actionEvents.tooltipOwner = nil
    end
end

local function IsTooltipScopedButton(button)
    if not button then return false end
    if Factory.detachedButtons and Factory.detachedButtons[button] then return true end
    local meta = Factory:GetButtonMeta(button)
    return meta and (meta.barId == "pet" or meta.barId == "stance" or meta.itemBarPrimary or meta.itemBarChoice
        or YAB.ClassTools and YAB.ClassTools:IsClassBar(meta.barId)) or false
end

function Factory:ShouldShowTooltip(button)
    if not ProductInCombat() or self:GetTooltipMode() ~= "outOfCombat" then return true end
    return not IsTooltipScopedButton(button)
end

function Factory:HideRestrictedCombatTooltip()
    if not ProductInCombat() or self:GetTooltipMode() ~= "outOfCombat" then return false end
    local tooltip = _G.GameTooltip
    if not (tooltip and tooltip.GetOwner and tooltip.Hide) then return false end
    local ok, owner = pcall(tooltip.GetOwner, tooltip)
    if not (ok and IsTooltipScopedButton(owner)) then return false end
    pcall(tooltip.Hide, tooltip)
    return true
end

local function GuardNativeSpecialTooltip(button)
    if Factory:ShouldShowTooltip(button) then return end
    ClearDetachedTooltipOwner(button)
end

function Factory:InstallNativeSpecialTooltipGuard(button, kind)
    if not button or (kind ~= "pet" and kind ~= "stance") then return true end
    if self.nativeSpecialTooltipGuardInstalled[button] then return true end
    if type(button.HookScript) ~= "function" then return false end
    local ok = pcall(button.HookScript, button, "OnEnter", GuardNativeSpecialTooltip)
    if ok then self.nativeSpecialTooltipGuardInstalled[button] = true end
    return ok == true
end

local function DetachedActionButtonSetTooltip(button)
    if not button then return end
    if not Factory:ShouldShowTooltip(button) then
        ClearDetachedTooltipOwner(button)
        return
    end
    local tooltip = _G.GameTooltip
    local slot = GetDetachedActionSlot(button)
    if not (tooltip and slot and tooltip.SetAction) then return end
    if _G.GameTooltip_SetDefaultAnchor then
        pcall(_G.GameTooltip_SetDefaultAnchor, tooltip, button)
    elseif tooltip.SetOwner then
        pcall(tooltip.SetOwner, tooltip, button, "ANCHOR_RIGHT")
    end
    pcall(tooltip.SetAction, tooltip, slot)
end

local function DetachedActionButtonOnEnter(button)
    DetachedActionButtonSetTooltip(button)
    local keybindMode = YAB.KeybindMode
    if keybindMode and keybindMode.HandleButtonEnter then
        keybindMode:HandleButtonEnter(button, Factory:GetButtonKey(button))
    end
end

local function DetachedActionButtonOnLeave(button)
    ClearDetachedTooltipOwner(button)
    if button then
        button.UpdateTooltip = nil
    end
end

local function MarkDetached(factory, button)
    if not factory.detachedButtons[button] then
        factory.detachedButtons[button] = true
        factory.detachedScriptCount = (factory.detachedScriptCount or 0) + 1
    end
end

function Factory:RegisterNativeActionCooldown(button, action)
    if not button or self:InCombat() then return false end
    local meta = self:GetButtonMeta(button)
    action = tonumber(action or (meta and meta.slot) or (button.GetAttribute and button:GetAttribute("action")) or button.yabSlot or button.action)
    if not action then return false end

    local cooldown = GetButtonCooldown(button)
    if not cooldown then return false end

    local registered = self.nativeCooldownRegistered
    if type(registered) ~= "table" then
        registered = setmetatable({}, { __mode = "k" })
        self.nativeCooldownRegistered = registered
    end
    if registered[button] == action then
        return true
    end

    local actionBar = _G.C_ActionBar
    if registered[button] ~= nil and actionBar and type(actionBar.UnregisterActionUIButton) == "function" then
        local unregistered = pcall(actionBar.UnregisterActionUIButton, button)
        if not unregistered then
            self.nativeCooldownRegisterFails = (self.nativeCooldownRegisterFails or 0) + 1
        end
        registered[button] = nil
    end

    if actionBar and type(actionBar.RegisterActionUIButton) == "function" then
        self.nativeCooldownRegisterAttempts = (self.nativeCooldownRegisterAttempts or 0) + 1
        self.nativeCooldownRegisterAPI = "C_ActionBar.RegisterActionUIButton"
        local ok = pcall(actionBar.RegisterActionUIButton, button, action, cooldown)
        if ok then
            registered[button] = action
            return true
        end
        self.nativeCooldownRegisterFails = (self.nativeCooldownRegisterFails or 0) + 1
        return false
    end

    if type(_G.SetActionUIButton) == "function" then
        self.nativeCooldownRegisterAttempts = (self.nativeCooldownRegisterAttempts or 0) + 1
        self.nativeCooldownRegisterAPI = "SetActionUIButton"
        local ok = pcall(_G.SetActionUIButton, button, action, cooldown)
        if ok then
            registered[button] = action
            return true
        end
        self.nativeCooldownRegisterFails = (self.nativeCooldownRegisterFails or 0) + 1
        return false
    end

    self.nativeCooldownRegisterAPI = "none"
    return false
end

function Factory:UnregisterNativeActionCooldown(button)
    if not button or self:InCombat() then return false end
    local registered = self.nativeCooldownRegistered
    if type(registered) == "table" then
        registered[button] = nil
    end
    local actionBar = _G.C_ActionBar
    if actionBar and type(actionBar.UnregisterActionUIButton) == "function" then
        local ok = pcall(actionBar.UnregisterActionUIButton, button)
        if not ok then
            self.nativeCooldownRegisterFails = (self.nativeCooldownRegisterFails or 0) + 1
        end
        return ok == true
    end
    return false
end

function Factory:GetNativeCooldownRegistrationStats()
    return {
        nativeRegistered = CountMapKeys(self.nativeCooldownRegistered),
        nativeRegisterAttempts = self.nativeCooldownRegisterAttempts or 0,
        nativeRegisterFails = self.nativeCooldownRegisterFails or 0,
        nativeRegisterAPI = self.nativeCooldownRegisterAPI or "none",
    }
end

function Factory:DisableAssistedCombatRotation(button)
    if not button then return false end
    button.UpdateAssistedCombatRotationFrame = NOOP

    local frame = button.AssistedCombatRotationFrame
    if not frame or self.retiredAssistedCombatFrames[frame] then return true end
    if frame.SetScript then
        pcall(frame.SetScript, frame, "OnUpdate", nil)
    end
    if frame.UnregisterAllEvents then
        pcall(frame.UnregisterAllEvents, frame)
    end
    if frame.Hide then
        pcall(frame.Hide, frame)
    end
    self.retiredAssistedCombatFrames[frame] = true
    return true
end

function Factory:NeutralizeButtonArt(button, mode)
    if not button then return false end
    local icon = GetButtonIcon(button)
    local visual = YAB.Visuals and YAB.Visuals.buttons[button]
    local checkedTexture = visual and visual.nativeChecked and visual.checkedRing or nil

    if icon and button.IconMask and icon.RemoveMaskTexture then
        pcall(icon.RemoveMaskTexture, icon, button.IconMask)
    end
    HideRegion(button.IconMask)

    if mode == "special" then
        for _, field in ipairs(SPECIAL_SKIN_HIDDEN_FIELDS) do
            if button[field] ~= checkedTexture then HideRegion(button[field]) end
        end
        HideButtonStateTextures(button, checkedTexture)
        MarkStripped(self, button)
        return true
    end

    local fields = mode == "action" and ACTION_SKIN_HIDDEN_FIELDS or FULL_HIDDEN_ART_FIELDS
    for _, field in ipairs(fields) do
        if button[field] ~= checkedTexture then HideRegion(button[field]) end
    end
    HideButtonStateTextures(button, checkedTexture)
    local professionQualityOverlay = button.ProfessionQualityOverlayFrame
    if professionQualityOverlay and professionQualityOverlay.Hide then
        pcall(professionQualityOverlay.Hide, professionQualityOverlay)
    end

    button.UpdateButtonArt = NOOP
    self:DisableAssistedCombatRotation(button)
    button.UpdateProfessionQuality = NOOP
    button.ClearProfessionQuality = NOOP
    button.UpdateTypeOverlay = NOOP
    button.ClearTypeOverlay = NOOP
    button.UpdateSpellHighlightMark = NOOP
    button.UpdateHighlightMark = NOOP
    button.UpdateSpellAlert = NOOP
    button.UpdateFlash = NOOP
    if mode == "action" then
        EnsureActionFlyoutBridge(button)
    else
        button.GetPopupDirection = GetYUIFlyoutDirection
    end
    MarkStripped(self, button)
    return true
end

function Factory:SyncActionFlyoutIdentity(button, hasFlyout)
    if not button or self:InCombat() then return false end
    if not EnsureActionFlyoutBridge(button) then return false end
    local desired = hasFlyout == true
    if button.GetAttribute then
        local ok, current = pcall(button.GetAttribute, button, ACTION_FLYOUT_IDENTITY_ATTRIBUTE)
        if ok and current == desired then return true end
    end
    return self:SetSecureAttribute(button, ACTION_FLYOUT_IDENTITY_ATTRIBUTE, desired)
end

function Factory:InitializeNativeActionButton(button)
    if not button or self:InCombat() then return false end
    self:DetachActionButtonDispatchers(button)
    if YAB.Client and YAB.Client.assistedHighlight == true then
        -- Only remove this owned button from a list captured before dispatcher detach.
        local manager = _G.AssistedCombatManager
        local candidates = manager and manager.assistedHighlightCandidateActionButtons
        if candidates then candidates[button] = nil end
        local highlight = button.AssistedCombatHighlightFrame
        if highlight then
            local animation = highlight.Flipbook and highlight.Flipbook.Anim
            if animation and animation.Stop then animation:Stop() end
            if highlight.Hide then highlight:Hide() end
        end
    end
    button.OnEvent = NOOP
    button.OnUpdate = NOOP
    button.Update = NOOP
    button.UpdateAction = NOOP
    button.UpdatePressAndHoldAction = NOOP
    button.UpdateCooldown = NOOP
    button.UpdateTooltip = nil
    button.SetTooltip = DetachedActionButtonSetTooltip
    button.ActionBarActionButtonDerivedMixin_OnEvent = NOOP
    button.ActionBarActionButtonDerivedMixin_OnPostClick = NOOP
    button.ActionBarActionButtonDerivedMixin_OnEnter = DetachedActionButtonOnEnter
    button.ActionBarActionButtonDerivedMixin_OnLeave = DetachedActionButtonOnLeave
    button.ActionBarActionButtonDerivedMixin_OnShow = NOOP
    button.ActionBarActionButtonDerivedMixin_OnHide = NOOP
    button.ActionBarButtonMixin_OnEnter = DetachedActionButtonOnEnter
    button.ActionBarButtonMixin_OnLeave = DetachedActionButtonOnLeave
    if button.UnregisterAllEvents then
        button:UnregisterAllEvents()
    end
    SetScriptSafe(button, "OnEvent", NOOP)
    SetScriptSafe(button, "OnUpdate", nil)
    -- Detach native interaction scripts once. Replacing them during page sync
    -- would discard the visual hooks and secure click wrappers installed later.
    if not self.detachedButtons[button] then
        SetScriptSafe(button, "OnShow", NOOP)
        SetScriptSafe(button, "OnHide", NOOP)
        SetScriptSafe(button, "OnEnter", DetachedActionButtonOnEnter)
        SetScriptSafe(button, "OnLeave", DetachedActionButtonOnLeave)
        SetScriptSafe(button, "PostClick", nil)
    end
    EnsureActionFlyoutBridge(button)
    self:DetachActionButtonDispatchers(button)
    MarkDetached(self, button)
    return true
end

local ACTION_DRAG_START_SECURE = [[
    if self:GetAttribute("yab-action-active") ~= true then return false end
    if self:GetAttribute("buttonlock") and not IsModifiedClick("PICKUPACTION") then return false end
    local slot = self:GetAttribute("action")
    if not slot or not HasAction(slot) then return false end
    if self:GetAttribute("yabPickupToggledOnDown") then
        self:SetAttribute("useOnKeyDown", self:GetAttribute("yabPickupUseOnKeyDownBackup"))
        self:SetAttribute("yabPickupToggledOnDown", nil)
        self:SetAttribute("yabPickupUseOnKeyDownBackup", nil)
    end
    control:RunAttribute("SetActionGridReason", true, 2)
    return "action", slot
]]

local ACTION_RECEIVE_DRAG_SECURE = [[
    if self:GetAttribute("yab-action-active") ~= true or not kind then return false end
    local slot = self:GetAttribute("action")
    if not slot then return false end
    return "action", slot
]]

local ACTION_GRID_REASON_SECURE = [[
    local show, reason = ...
    local current = yabActionGridMask or 0
    local previous = current
    if show then
        if current % (reason * 2) < reason then current = current + reason end
    elseif current % (reason * 2) >= reason then
        current = current - reason
    end
    if current == previous then return end
    yabActionGridMask = current
    local wasActive = previous > 0
    local active = current > 0
    if active == wasActive then return end
    self:SetAttribute("yab-action-grid-active", active or nil)
    for button in pairs(yabActionButtons) do
        if button:GetAttribute("yab-action-active") == true
            and button:GetAttribute("yab-hide-empty") == true
            and not HasAction(button:GetAttribute("action") or 0) then
            if active or (button:GetAttribute("yab-sequence") and button:GetAttribute("type") == "click") then
                button:Show(true)
            else
                button:Hide(true)
            end
        end
    end
]]

local ACTION_GRID_RESET_SECURE = [[
    if (yabActionGridMask or 0) == 0 then return end
    yabActionGridMask = 0
    self:SetAttribute("yab-action-grid-active", nil)
    for button in pairs(yabActionButtons) do
        if button:GetAttribute("yab-action-active") == true
            and button:GetAttribute("yab-hide-empty") == true
            and not (button:GetAttribute("yab-sequence") and button:GetAttribute("type") == "click")
            and not HasAction(button:GetAttribute("action") or 0) then
            button:Hide(true)
        end
    end
]]

local ACTION_GRID_MONITOR_SECURE = [[
    if name ~= "showgrid" then return end
    value = value or 0
    for reason = 2, 4, 2 do
        control:RunAttribute("SetActionGridReason", value % (reason * 2) >= reason, reason)
    end
]]

InitializeActionDragRoot = function(root)
    if not root or root:GetAttribute("yab-action-drag-ready") == true or ProductInCombat() then
        return root and root:GetAttribute("yab-action-drag-ready") == true
    end
    root:SetAttribute("SetActionGridReason", ACTION_GRID_REASON_SECURE)
    root:SetAttribute("ResetActionGrid", ACTION_GRID_RESET_SECURE)
    root:Execute([[
        yabActionButtons = table.new()
        yabActionGridMask = 0
    ]])
    local monitor = _G.ActionButton1
    if not monitor then return false end
    local ok = pcall(function()
        root:WrapScript(monitor, "OnAttributeChanged", ACTION_GRID_MONITOR_SECURE)
    end)
    if not ok then return false end
    root:SetAttribute("yab-action-drag-ready", true)
    return true
end

function Factory:InstallActionDragGuard(button)
    if not button or self:InCombat() or not self.detachedButtons[button] then return false end
    local root = self:CreateRoot()
    if not root or not InitializeActionDragRoot(root) then return false end
    if self.actionDragInstalled[button] ~= root then
        local dragOk = pcall(function()
            root:WrapScript(button, "OnDragStart", ACTION_DRAG_START_SECURE)
        end)
        local receiveOk = dragOk and pcall(function()
            root:WrapScript(button, "OnReceiveDrag", ACTION_RECEIVE_DRAG_SECURE)
        end)
        if not receiveOk then return false end
        self.actionDragInstalled[button] = root
    end
    if self.actionDragRegistered[button] ~= root then
        root:SetFrameRef("yabActionButton", button)
        root:Execute([[
            local button = self:GetFrameRef("yabActionButton")
            yabActionButtons[button] = true
        ]])
        self.actionDragRegistered[button] = root
    end
    button:SetAttribute("yab-action-active", true)
    return true
end

function Factory:UpdateActionDragButton(button, active, hideEmpty)
    if not button or self:InCombat() or not self.detachedButtons[button] then return false end
    if active == true then
        if not self:InstallActionDragGuard(button) then return false end
        hideEmpty = hideEmpty == true
        if self.actionDragHideEmpty[button] ~= hideEmpty then
            button:SetAttribute("yab-hide-empty", hideEmpty or nil)
            self.actionDragHideEmpty[button] = hideEmpty
        end
        return true
    end
    local root = self.actionDragRegistered[button]
    button:SetAttribute("yab-action-active", nil)
    button:SetAttribute("yab-hide-empty", nil)
    self.actionDragHideEmpty[button] = nil
    if root then
        root:SetFrameRef("yabActionButton", button)
        root:Execute([[
            local button = self:GetFrameRef("yabActionButton")
            yabActionButtons[button] = nil
        ]])
        self.actionDragRegistered[button] = nil
    end
    return true
end

function Factory:ResetActionDragGrid()
    if self:InCombat() then return false end
    local root = self.root
    if not (root and root:GetAttribute("yab-action-drag-ready") == true) then return true end
    local ok = pcall(root.Execute, root, [[ self:RunAttribute("ResetActionGrid") ]])
    return ok == true
end

function Factory:RefreshActionButtonClickAttributes(reason)
    if self:InCombat() then
        if YAB.Drivers and YAB.Drivers.Queue then
            local factory = self
            return YAB.Drivers:Queue(reason or "action-click-attributes", function()
                factory:RefreshActionButtonClickAttributes(reason)
            end)
        end
        return false
    end
    local ok = true
    for button in pairs(self.detachedButtons or {}) do
        local meta = self:GetButtonMeta(button)
        if meta and meta.slot and meta.barId then
            ok = ApplyActionButtonClickAttributes(button) ~= false and ok
        end
    end
    if YAB.ClassBars and YAB.ClassBars.active.aspects then
        for _, button in pairs(YAB.ClassBars.pool) do
            ok = ApplyActionButtonClickAttributes(button) ~= false and ok
        end
        local utilities = YAB.ClassBars.petUtilities
        for _, button in pairs(utilities and utilities.pool or {}) do
            ok = ApplyActionButtonClickAttributes(button) ~= false and ok
        end
    end
    self.actionClickAttributeRefreshReason = reason
    return ok
end

function Factory:SetSecureAttribute(button, attr, value)
    if not button or not attr or not button.SetAttribute or self:InCombat() then return false end
    local ok = pcall(button.SetAttribute, button, attr, value)
    return ok == true
end

function Factory:SetSpellAction(button, spellID)
    if not button or self:InCombat() then return false end
    self:SetSecureAttribute(button, "type", "spell")
    self:SetSecureAttribute(button, "type1", "spell")
    self:SetSecureAttribute(button, "spell", spellID)
    self:SetSecureAttribute(button, "spell1", spellID)
    return true
end

function Factory:ConfigureBarController(controller, record, config, width, height)
    if not controller then return end
    controller.actionButtons = record and record.buttons or controller.actionButtons or {}
    controller.numRows = tonumber(config and config.rows) or 1
    controller.isHorizontal = (tonumber(width) or 1) >= (tonumber(height) or 1)
    controller.yabMover = record and record.mover or controller.yabMover
    controller.yabHolder = record and record.holder or controller.yabHolder
    if width and height then controller:SetSize(width, height) end
    controller:UpdateSpellFlyoutDirection()
end

function Factory:SyncActionButtonState(button, holder, controller, barId, index, page)
    if not button or self:InCombat() then return false end
    self:DisableAssistedCombatRotation(button)
    local definition = YAB.Adapter and YAB.Adapter:GetActionBarDefinition(barId) or nil
    if barId ~= "main" and YAB.Adapter then
        page = YAB.Adapter:GetActionBarPageForBar(barId, page)
    end
    page = tonumber(page) or 1
    index = tonumber(index) or 1
    local slot = YAB.Adapter and YAB.Adapter:GetActionSlot(page, index) or (((page - 1) * 12) + index)
    local commandPrefix = definition and definition.commandNamePrefix or "ACTIONBUTTON"
    local commandName = commandPrefix .. tostring(index)

    if holder then
        button:SetParent(holder)
        if holder.GetFrameLevel and button.SetFrameLevel then
            button:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
        end
    end
    button:SetID(index)
    button:RegisterForClicks("AnyDown", "AnyUp")
    self:InitializeNativeActionButton(button)
    local sequence = YAB.Sequences and button:GetAttribute("gse-secure") == true
    if not sequence then
        button:SetAttribute("type", "action")
        button:SetAttribute("type1", "action")
    end
    button:SetAttribute("typerelease", "actionrelease")
    button:SetAttribute("useparent-actionpage", false)
    button:SetAttribute("useparent-unit", false)
    button:SetAttribute("useparent*", false)
    if sequence then button:SetAttribute("actionpage", page) end
    button:SetAttribute("action", slot)
    button:SetAttribute("action1", slot)
    button:SetAttribute("action2", slot)
    if not sequence then button:SetAttribute("actionpage", page) end
    button:SetAttribute("flyoutDirection", GetControllerDirection(controller))
    button.action = slot
    button.buttonType = definition and definition.buttonType or "ACTIONBUTTON"
    button.commandName = commandName
    button.bindingAction = commandName
    local buttonKey = YAB.Keybinds and YAB.Keybinds.GetButtonKey and YAB.Keybinds:GetButtonKey(barId, index) or nil
    self:NeutralizeButtonArt(button, "action")
    self:SetButtonMeta(button, {
        barId = barId,
        index = index,
        page = page,
        slot = slot,
        commandName = commandName,
        buttonKey = buttonKey,
        controller = controller,
        holder = holder,
    })
    button.commandName = commandName
    button.bindingAction = commandName
    ApplyPressAndHoldAttributes(button, slot)
    ApplyActionButtonClickAttributes(button)
    self:InstallActionDragGuard(button)
    InstallActionPickupClickGuard(button, holder)
    self:RegisterNativeActionCooldown(button, slot)
    return true
end

-- The secure page driver has already applied the action attributes. Keep the
-- owned button's fixed setup and interaction wrappers while reconciling its slot.
function Factory:SyncActionButtonPage(button, holder, controller, barId, index, page)
    if not button or self:InCombat() then return false end
    local meta = self:GetButtonMeta(button)
    page = tonumber(page) or 1
    index = tonumber(index) or 1
    local slot = YAB.Adapter and YAB.Adapter:GetActionSlot(page, index) or (((page - 1) * 12) + index)
    if barId ~= "main" or not self.detachedButtons[button]
        or not meta or meta.barId ~= barId or meta.index ~= index
        or meta.holder ~= holder or meta.controller ~= controller
        or not button.GetParent or button:GetParent() ~= holder
        or not button.GetAttribute
        or button:GetAttribute("action") ~= slot
        or button:GetAttribute("action1") ~= slot
        or button:GetAttribute("action2") ~= slot
        or button:GetAttribute("actionpage") ~= page
        or button:GetAttribute("flyoutDirection") ~= GetControllerDirection(controller) then
        return self:SyncActionButtonState(button, holder, controller, barId, index, page)
    end
    button.action = slot
    meta.page = page
    meta.slot = slot
    ApplyPressAndHoldAttributes(button, slot)
    ApplyActionButtonClickAttributes(button)
    EnsureActionFlyoutBridge(button)
    self:RegisterNativeActionCooldown(button, slot)
    return true
end

function Factory:CreateActionButton(holder, controller, barId, index, page)
    if self:InCombat() then return nil, "combat" end
    local definition = YAB.Adapter and YAB.Adapter:GetActionBarDefinition(barId) or nil
    local name = self:FrameName("Action", barId, index)
    local button = _G[name] or self.pools.buttons[name]
    if not button then
        button = CreateWithTemplates(name, holder, BuildActionTemplates(definition))
        if not button then
            return nil, "secure action button template unavailable"
        end
        if definition and definition.buttonTemplate == "ActionBarButtonTemplate" and not tostring(button.yabTemplate or ""):find("ActionBarButtonTemplate", 1, true) then
            return nil, "ActionBarButtonTemplate unavailable"
        end
        self.pools.buttons[name] = button
    end
    if definition and definition.buttonTemplate == "ActionBarButtonTemplate" and not tostring(button.yabTemplate or ""):find("ActionBarButtonTemplate", 1, true) then
        return nil, "ActionBarButtonTemplate unavailable"
    end
    self:SyncActionButtonState(button, holder, controller, barId, index, page)
    button:Show()
    return button
end

local NATIVE_SPECIAL_BUTTON_PREFIX = {
    pet = "PetActionButton",
    stance = "StanceButton",
    possess = "PossessButton",
}

local NATIVE_SPECIAL_COMMAND_PREFIX = {
    pet = "BONUSACTIONBUTTON",
    stance = "SHAPESHIFTBUTTON",
}

local function ProductMedia(path)
    local Assets = YUI and YUI.Assets
    if Assets and Assets.Product then
        return Assets:Product(YAB.PRODUCT_ID or "yactionbar", path)
    end
    return "Interface\\AddOns\\" .. (YUI and YUI.AddonName or "YUI") .. "\\Products\\YActionBar\\Media\\" .. tostring(path or "")
end

local VEHICLE_EXIT_ICON = ProductMedia("icons\\vehicle-exit-modern.tga")

local function QueueNativePetRefresh(reason)
    if YAB.BarManager and YAB.BarManager.QueueSpecialRefresh then
        YAB.BarManager:QueueSpecialRefresh("pet", reason or "pet-refresh")
    end
end

local function NativePetActionDragAllowed()
    local locked = false
    local settings = _G.Settings
    if settings and type(settings.GetValue) == "function" then
        local ok, value = pcall(settings.GetValue, "lockActionBars")
        locked = ok and value == true
    end
    if not locked then return true end
    return _G.IsModifiedClick and _G.IsModifiedClick("PICKUPACTION") == true
end

local function NativePetButtonOnDragStart(button)
    if ProductInCombat() or not NativePetActionDragAllowed() then return end
    if button and button.SetChecked then
        button:SetChecked(false)
    end
    if _G.PickupPetAction then
        pcall(_G.PickupPetAction, button and button.GetID and button:GetID() or 0)
    end
    QueueNativePetRefresh("pet-drag")
end

local function NativePetButtonOnReceiveDrag(button)
    if ProductInCombat() then return end
    if _G.GetCursorInfo then
        local cursorType = _G.GetCursorInfo()
        if cursorType and cursorType ~= "petaction" then return end
    end
    if button and button.SetChecked then
        button:SetChecked(false)
    end
    if _G.PickupPetAction then
        pcall(_G.PickupPetAction, button and button.GetID and button:GetID() or 0)
    end
    QueueNativePetRefresh("pet-drag")
end

local function NativePetButtonOnClick()
    QueueNativePetRefresh("pet-click")
end

local function FallbackPetButtonOnClick(button, mouseButton)
    if mouseButton ~= "RightButton" then
        QueueNativePetRefresh("pet-click")
        return
    end
    if ProductInCombat() then return end
    if _G.TogglePetAutocast then
        pcall(_G.TogglePetAutocast, button and button.GetID and button:GetID() or 0)
    end
    QueueNativePetRefresh("pet-autocast")
end

function Factory:InstallNativePetDragGuard(button)
    if not button or self:InCombat() then return false end
    if self.nativePetDragGuardInstalled[button] then return true end
    if button.RegisterForDrag then
        pcall(button.RegisterForDrag, button, "LeftButton")
    end
    local dragOk = SetScriptSafe(button, "OnDragStart", NativePetButtonOnDragStart)
    local receiveOk = SetScriptSafe(button, "OnReceiveDrag", NativePetButtonOnReceiveDrag)
    if dragOk and receiveOk then
        self.nativePetDragGuardInstalled[button] = true
        return true
    end
    return false
end

function Factory:InstallNativePetClickRefresh(button)
    if not button then return false end
    if self.nativePetClickRefreshInstalled[button] then return true end
    if type(button.HookScript) ~= "function" then return false end
    local ok = pcall(button.HookScript, button, "OnClick", NativePetButtonOnClick)
    if ok then
        self.nativePetClickRefreshInstalled[button] = true
        return true
    end
    return false
end

function Factory:InstallFallbackPetClick(button)
    if not button then return false end
    if self.fallbackPetClickInstalled[button] then return true end
    if type(button.HookScript) ~= "function" then return false end
    local ok = pcall(button.HookScript, button, "OnClick", FallbackPetButtonOnClick)
    if ok then
        self.fallbackPetClickInstalled[button] = true
        return true
    end
    return false
end

function Factory:GetNativeSpecialButton(kind, index)
    if Client.nativeSpecialButtons ~= true then return nil end
    local prefix = NATIVE_SPECIAL_BUTTON_PREFIX[kind]
    return prefix and _G[prefix .. tostring(index)] or nil
end

function Factory:PrepareNativeSpecialButton(holder, kind, index)
    local button = self:GetNativeSpecialButton(kind, index)
    if not button then return nil end
    self:CaptureNativeSpecialState(button)
    if kind == "pet" then
        if not self:InstallNativePetDragGuard(button) then
            return nil
        end
        self:InstallNativePetClickRefresh(button)
    end
    button:SetParent(holder)
    if holder.GetFrameLevel and button.SetFrameLevel then
        button:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
    end
    button:SetID(index)
    self:NeutralizeButtonArt(button, "special")
    local commandPrefix = NATIVE_SPECIAL_COMMAND_PREFIX[kind]
    local buttonKey = YAB.Keybinds and YAB.Keybinds.GetButtonKey and YAB.Keybinds:GetButtonKey(kind, index) or nil
    self:SetButtonMeta(button, {
        barId = kind,
        index = index,
        buttonKey = buttonKey,
        commandName = commandPrefix and (commandPrefix .. tostring(index)) or nil,
        nativeSpecial = true,
    })
    self:InstallNativeSpecialTooltipGuard(button, kind)
    self.nativeSpecialButtons[button] = true
    button:Show()
    return button
end

function Factory:CreatePetButton(holder, index)
    if self:InCombat() then return nil, "combat" end
    local nativeButton = self:PrepareNativeSpecialButton(holder, "pet", index)
    if nativeButton then return nativeButton end
    local name = self:FrameName("Pet", "pet", index)
    local button = _G[name] or self.pools.buttons[name]
    if not button then
        button = CreateWithTemplates(name, holder, { "SecureActionButtonTemplate" })
        if not button then return nil, "pet template unavailable" end
        self.pools.buttons[name] = button
    end
    button:SetParent(holder)
    if holder.GetFrameLevel and button.SetFrameLevel then
        button:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
    end
    button:SetID(index)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("type", nil)
    button:SetAttribute("type1", "pet")
    button:SetAttribute("type2", nil)
    button:SetAttribute("action", index)
    button:SetAttribute("action1", index)
    self:InstallFallbackPetClick(button)
    self:NeutralizeButtonArt(button)
    local commandName = "BONUSACTIONBUTTON" .. tostring(index)
    self:SetButtonMeta(button, {
        barId = "pet",
        index = index,
        buttonKey = YAB.Keybinds and YAB.Keybinds.GetButtonKey and YAB.Keybinds:GetButtonKey("pet", index) or nil,
        commandName = commandName,
    })
    button:Show()
    return button
end

function Factory:CreateOwnedRetailStanceButton(holder, index)
    if Client.ownedStanceButtons ~= true then return nil, "unsupported version" end
    if self:InCombat() then return nil, "combat" end
    local name = self:FrameName("Stance", "stance", index)
    local button = _G[name] or self.pools.buttons[name]
    if not button then
        button = CreateWithTemplates(name, holder, { "StanceButtonTemplate" })
        if not button then return nil, "stance template unavailable" end
        self.pools.buttons[name] = button
    elseif button.yabTemplate ~= "StanceButtonTemplate" then
        return nil, "stance template mismatch"
    end
    button:SetParent(holder)
    if holder.GetFrameLevel and button.SetFrameLevel then
        button:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
    end
    button:SetID(index)
    self:NeutralizeButtonArt(button, "special")
    local commandName = "SHAPESHIFTBUTTON" .. tostring(index)
    local buttonKey = YAB.Keybinds and YAB.Keybinds.GetButtonKey
        and YAB.Keybinds:GetButtonKey("stance", index) or nil
    self:SetButtonMeta(button, {
        barId = "stance",
        index = index,
        buttonKey = buttonKey,
        commandName = commandName,
        ownedStanceTemplate = true,
    })
    button.commandName = commandName
    button.bindingAction = commandName
    self:InstallNativeSpecialTooltipGuard(button, "stance")
    return button
end

function Factory:PrecreateRetailStanceButtons(holder)
    if Client.ownedStanceButtons ~= true then return true end
    if self:InCombat() then return false, "combat" end
    for index = 1, RETAIL_STANCE_BUTTON_CAPACITY do
        local button, reason = self:CreateOwnedRetailStanceButton(holder, index)
        if not button then return false, reason end
        button:Hide()
    end
    return true
end

function Factory:CreateStanceButton(holder, index)
    if self:InCombat() then return nil, "combat" end
    if Client.ownedStanceButtons == true then
        local button, reason = self:CreateOwnedRetailStanceButton(holder, index)
        if not button then return nil, reason end
        button:Show()
        return button
    end
    local name = self:FrameName("Stance", "stance", index)
    local button = _G[name] or self.pools.buttons[name]
    if not button then
        button = CreateWithTemplates(name, holder, { "SecureActionButtonTemplate" })
        if not button then return nil, "stance template unavailable" end
        self.pools.buttons[name] = button
    end
    button:SetParent(holder)
    if holder.GetFrameLevel and button.SetFrameLevel then
        button:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
    end
    button:SetID(index)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "spell")
    button:SetAttribute("type1", "spell")
    self:NeutralizeButtonArt(button)
    local commandName = "SHAPESHIFTBUTTON" .. tostring(index)
    self:SetButtonMeta(button, {
        barId = "stance",
        index = index,
        buttonKey = YAB.Keybinds and YAB.Keybinds.GetButtonKey and YAB.Keybinds:GetButtonKey("stance", index) or nil,
        commandName = commandName,
    })
    button:Show()
    return button
end

function Factory:CreatePossessButton(holder, index)
    if self:InCombat() then return nil, "combat" end
    local nativeButton = self:PrepareNativeSpecialButton(holder, "possess", index)
    if nativeButton then return nativeButton end
    local name = self:FrameName("Possess", "possess", index)
    local button = _G[name] or self.pools.buttons[name]
    if not button then
        button = CreateWithTemplates(name, holder, { "SecureActionButtonTemplate" })
        if not button then return nil, "possess template unavailable" end
        self.pools.buttons[name] = button
    end
    button:SetParent(holder)
    if holder.GetFrameLevel and button.SetFrameLevel then
        button:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
    end
    button:SetID(index)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "spell")
    button:SetAttribute("type1", "spell")
    self:NeutralizeButtonArt(button)
    self:SetButtonMeta(button, {
        barId = "possess",
        index = index,
        buttonKey = YAB.Keybinds and YAB.Keybinds.GetButtonKey and YAB.Keybinds:GetButtonKey("possess", index) or nil,
    })
    button:Show()
    return button
end

function Factory:CreateVehicleExitButton(holder)
    if self:InCombat() then return nil, "combat" end
    local name = self:FrameName("VehicleExit", "vehicleExit", 1)
    local button = _G[name] or self.pools.buttons[name]
    if not button then
        button = CreateWithTemplates(name, holder, { "SecureActionButtonTemplate" })
        if not button then return nil, "vehicle exit template unavailable" end
        self.pools.buttons[name] = button
    end
    button:SetParent(holder)
    if holder and holder.GetFrameLevel and button.SetFrameLevel then
        button:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
    end
    button:SetID(1)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("type", "leavevehicle")
    button:SetAttribute("type1", "leavevehicle")
    button:SetAttribute("type2", "leavevehicle")
    button:SetAttribute("useparent*", false)
    button.commandName = nil
    button.bindingAction = nil
    if not button.icon then
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
        button.icon = icon
    end
    if button.icon then
        button.icon:SetTexture(VEHICLE_EXIT_ICON)
        button.icon:SetTexCoord(0, 1, 0, 1)
        button.icon:Show()
    end
    self:SetButtonMeta(button, {
        barId = "vehicleExit",
        index = 1,
        buttonKey = YAB.Keybinds and YAB.Keybinds.GetButtonKey and YAB.Keybinds:GetButtonKey("vehicleExit", 1) or nil,
        externalSpecial = true,
        ownedSpecial = true,
    })
    button:Show()
    return button
end

function Factory:GetPoolStats()
    local movers, holders, controllers, buttons = 0, 0, 0, 0
    for _ in pairs(self.pools.movers) do movers = movers + 1 end
    for _ in pairs(self.pools.holders) do holders = holders + 1 end
    for _ in pairs(self.pools.controllers) do controllers = controllers + 1 end
    for _ in pairs(self.pools.buttons) do buttons = buttons + 1 end
    local nativeCooldown = self:GetNativeCooldownRegistrationStats()
    return {
        movers = movers,
        holders = holders,
        controllers = controllers,
        buttons = buttons,
        strippedButtons = self.stripCount or 0,
        buttonBackend = self.buttonBackend,
        detachedActionButtons = self.detachedScriptCount or 0,
        nativeSpecialButtons = CountMapKeys(self.nativeSpecialButtons),
        nativeCooldownRegistered = nativeCooldown.nativeRegistered or 0,
        nativeCooldownRegisterFails = nativeCooldown.nativeRegisterFails or 0,
        nativeCooldownRegisterAPI = nativeCooldown.nativeRegisterAPI or "none",
    }
end
