local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.classBars == true) then return end

local Security, Spell, Unit = YUI.API.Security, YUI.API.Spell, YUI.API.Unit
local Tools = YAB.ClassTools
-- Forever 1.60.1.71619. Keep profession tracking and non-spell filters out
-- of the spellbook, selection, cancellation and automatic placement paths.
local SPELLS = { 1494, 19883, 19884, 19878, 19882, 19879, 19880, 19885 }
local Tracking = { pool = {}, entries = {}, choices = {}, byID = {},
    visual = { hasAction = true, usable = true, aspectActiveStyle = "dimOthers" } }
YAB.HunterTracking = Tracking

function Tracking:IsTrackingSpell(value)
    for _, id in ipairs(SPELLS) do if value == id then return true end end
    return false
end

function Tracking:ProvidesSpell(id)
    return self.interactive == true and self.byID[id] ~= nil
end

local function Leave(button)
    if GameTooltip and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function Enter(button)
    local tip, record = GameTooltip, Tracking.record
    if not tip or not record or not Tracking.interactive or Tools.drag then return end
    if YAB:GetDB().interaction.tooltipMode == "outOfCombat" and YAB.Adapter:InCombat() then return end
    local main = button == Tracking.button
    local entry = main and Tracking.byID[Tracking.activeID or Tracking.selected] or Tracking.entries[button]
    if not entry then return end
    local locale = YUI.Locale:Get("YActionBar")
    tip:SetOwner(button, "ANCHOR_RIGHT")
    Tools:TooltipIconTitle(tip, entry.name, entry.texture)
    Tools:TooltipSpellEffect(tip, entry.id)
    local action = main and Tracking.byID[Tracking.selected] or entry
    Tools:TooltipAction(tip, "LeftButton", action.name, action.texture)
    if main then
        Tools:TooltipAction(tip, "RightButton", locale["class_tools.cancel_tracking"])
        Tools:TooltipEffect(tip, locale["class_tools.hover_choices"], "secondary")
        Tools:TooltipSettings(tip, button)
    end
    tip:Show()
end

-- A CheckButton can toggle its own check even when the secure action failed.
-- Only a public client observation is allowed to light a tracking icon.
local function PostClick(button, mouse, down)
    if not down and button == Tracking.button and mouse == "RightButton"
        and Tracking.interactive and Tracking.nativeCancel and not Tracking.useAuras and not Tools.drag then
        YUI.API.Map.CancelActiveTrackingSpell(Tracking.byID)
    end
    local entry = Tracking.entries[button]
    button:SetChecked(entry and entry.id == Tracking.activeID or button == Tracking.button and Tracking.activeID ~= nil)
end

local function Hook(button)
    button:HookScript("OnEnter", Enter)
    button:HookScript("OnLeave", Leave)
    button:HookScript("OnHide", Leave)
    button:HookScript("PostClick", PostClick)
end

local function Remember(id)
    local config = YAB:GetDB().specialBars.aspects
    config.classToolSelected = config.classToolSelected or {}
    if config.classToolSelected.tracking == id then return end
    config.classToolSelected.tracking = id
    Tools:Invalidate()
    if YAB.ConfigSets then
        YAB.ConfigSets:SaveActiveSetting("aspects", "classToolSelected", config.classToolSelected, "class-tool-selection", Tracking)
    end
end

local function Paint(self, force)
    local state, id = self.visual, self.activeID or self.selected
    local entry = self.byID[id]
    local checked = self.activeID ~= nil
    if force or state.actionID ~= id or state.checked ~= checked then
        state.actionID, state.texture, state.checked, state.aspectDimmed = id, entry.texture, checked, not checked
        YAB.Visuals:UpdateButton(self.button, state, "full")
        if GameTooltip and GameTooltip:IsOwned(self.button) then Enter(self.button) end
    end
    for _, choice in ipairs(self.choices) do
        local item = self.entries[choice]
        local selected = item.id == self.activeID
        if force or item.checked ~= selected then
            item.checked = selected
            YAB.Visuals:UpdateButton(choice, item, "full")
        end
    end
end

-- The existing secure selector has already changed both mouse and Keybind
-- attributes before calling this method. Do not assume the spell succeeded.
local function Selected(button, id)
    if button ~= Tracking.button or not Tracking:ProvidesSpell(id) then return end
    Tracking.selected, Tracking.pendingID = id, nil
    Remember(id)
    Paint(Tracking)
end

local function PreparePrimary(self, id)
    local factory, button = YAB.SecureFactory, self.button
    local action = self.interactive and self.byID[id].action or nil
    factory:SetSecureAttribute(button, "class-tool-selected", id)
    factory:SetSecureAttribute(button, "type1", action and "macro" or nil)
    factory:SetSecureAttribute(button, "macrotext1", action)
    factory:SetSecureAttribute(button, "*type-Keybind", action and "macro" or "none")
    factory:SetSecureAttribute(button, "*macrotext-Keybind", action)
    self.selected = id
end

function Tracking:ReadTracking(force)
    if not self.visible then return end
    local map, id, matched, writable = YUI.API.Map, nil, 0, false
    if map and map.GetActiveTrackingSpell then id, matched, writable = map.GetActiveTrackingSpell(self.byID) end
    self.useAuras = not id and matched < #self.choices
    -- An index readable now may be restricted in combat. Keep the learned
    -- spell macro armed, and use the native row alone outside combat when possible.
    local native = self.interactive and writable and not self.useAuras
    if native ~= self.nativeCancel and not YAB.Adapter:InCombat() then
        YAB.SecureFactory:SetSecureAttribute(self.button, "tracking-native", native)
        self.nativeCancel = native
    end
    self.mapDirty, self.auraDirty = nil, nil
    self:Observe(id, force)
end

function Tracking:Observe(id, force)
    if self.useAuras and Unit.GetPlayerAuraBySpellID then
        for _, button in ipairs(self.choices) do
            local spell = self.entries[button].id
            if Unit.GetPlayerAuraBySpellID(spell) then id = spell; break end
        end
    end
    local changed = id ~= self.activeID
    if changed and id and self.interactive then
        Remember(id)
        -- A change from the native minimap may occur in combat. Defer only
        -- the protected mouse/key action, not the actual active icon.
        self.pendingID = id ~= self.selected and id or nil
    end
    if self.pendingID and not YAB.Adapter:InCombat() then
        PreparePrimary(self, self.pendingID)
        self.pendingID, changed = nil, true
    end
    if not changed and not force then return end
    self.activeID = id
    Paint(self, force)
end

function Tracking:OnEvent(event)
    if not self.visible then return end
    if event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        self.mapDirty = true
    elseif event == "UNIT_AURA" and self.useAuras then
        self.auraDirty = true
    elseif event == "UPDATE_BINDINGS" then
        self.bindingDirty = true
    end
end

function Tracking:Refresh(record)
    if not self.visible or self.record ~= record then return end
    local force = self.force
    self.force = nil
    if force or self.bindingDirty then
        local text = record.configSnapshot.showHotkeys and YAB.Keybinds:GetBindingText("aspects.tracking") or ""
        if self.visual.hotkeyText ~= text then self.visual.hotkeyText, force = text, true end
        self.bindingDirty = nil
    end
    if self.mapDirty then
        self:ReadTracking(force)
    elseif self.auraDirty then
        self.auraDirty = nil
        self:Observe(nil, force)
    elseif force then Paint(self, true) end
end

local function Release(button)
    local manager = YAB.BarManager
    Leave(button)
    button:Hide()
    YAB.Visuals:ReleaseButton(button)
    manager.buttonConfigSnapshots[button], manager.mouseoverRecords[button] = nil, nil
end

local function ReleaseChoice(button)
    local factory = YAB.SecureFactory
    Tracking.entries[button] = nil
    factory:SetSecureAttribute(button, "type", nil)
    factory:SetSecureAttribute(button, "macrotext", nil)
    factory:SetSecureAttribute(button, "selected-type", nil)
    factory:SetSecureAttribute(button, "selected-macrotext", nil)
    factory:SetSecureAttribute(button, "class-tool-value", nil)
    Release(button)
end

function Tracking:Stop()
    wipe(self.byID)
    if not self.visible then return end
    local factory, button = YAB.SecureFactory, self.button
    self.visible, self.interactive, self.activeID, self.record, self.pendingID = nil, nil, nil, nil, nil
    self.nativeCancel = nil
    self.panel:Hide()
    YAB.BarManager.mouseoverRecords[self.panel] = nil
    factory:SetSecureAttribute(button, "class-tool-interactive", false)
    factory:SetSecureAttribute(button, "tracking-native", nil)
    factory:SetSecureAttribute(button, "type2", nil)
    factory:SetSecureAttribute(button, "macrotext2", nil)
    PreparePrimary(self, nil)
    Tools:ReleaseButton(button)
    Release(button)
    for _, choice in ipairs(self.choices) do ReleaseChoice(choice) end
    wipe(self.choices)
    YAB.BarManager:SyncClassBarEvents()
end

local function ReadSpell(self, id)
    local known = Security.SafeBoolean(Spell.GetKnownState(id))
    if known == false then self.byID[id] = nil; return end
    local entry = self.byID[id]
    local info = known and Spell.GetInfo(id)
    local name = info and Security.SafeString(info.name)
    if not name or name == "" or name:find("[%c;%[%]]") then
        -- A restricted read cannot add an unconfirmed spell or erase a
        -- previously confirmed one. The aspect bar already retries on unlock.
        YAB.ClassBars.aspectBookIncomplete = true
        return entry
    end
    if not entry then
        entry = { id = id, actionID = id, hasAction = true, usable = true }
        self.byID[id] = entry
    end
    if entry.name ~= name then entry.name, entry.action = name, "/cast !" .. name end
    entry.texture = Security.SafeNumber(info.originalIconID) or Security.SafeNumber(info.iconID) or entry.texture
    return entry
end

local function PrepareChoice(self, record, index, entry, interactive)
    local factory = YAB.SecureFactory
    if not self.button then
        self.button, self.panel = factory:CreateClassTool(record.holder, "aspects", "tracking", true)
        self.button.ClassToolSelected = Selected
        Hook(self.button)
    end
    local choice = self.pool[index]
    if not choice then
        choice = factory:CreateClassToolChoice(self.panel, self.button, index)
        self.pool[index] = choice
        Hook(choice)
    end
    self.choices[index], self.entries[choice] = choice, entry
    factory:SetSecureAttribute(choice, "class-tool-value", entry.id)
    factory:SetSecureAttribute(choice, "selected-type", interactive and "macro" or nil)
    factory:SetSecureAttribute(choice, "selected-macrotext", interactive and entry.action or nil)
    factory:SetSecureAttribute(choice, "type", interactive and "macro" or nil)
    factory:SetSecureAttribute(choice, "macrotext", interactive and entry.action or nil)
    YAB.BarManager.buttonConfigSnapshots[choice] = record.configSnapshot
    record.classButtons[#record.classButtons + 1] = choice
    choice:Show()
end

function Tracking:Build(record, config)
    if not Tools:IsButtonEnabled("aspects", "tracking", config) then self:Stop(); return end
    local factory, manager = YAB.SecureFactory, YAB.BarManager
    local interactive = not record.classBarEditing and not manager.bindPresentationActive
    local count, cancel = 0, {}
    if self.panel then self.panel:Hide() end
    for _, id in ipairs(SPELLS) do
        local entry = ReadSpell(self, id)
        if entry then
            count = count + 1
            cancel[count] = "/cancelaura " .. id
            PrepareChoice(self, record, count, entry, interactive)
        end
    end
    if count == 0 then self:Stop(); return end
    for index = #self.choices, count + 1, -1 do
        ReleaseChoice(self.choices[index])
        self.choices[index] = nil
    end
    local button, panel, wasVisible = self.button, self.panel, self.visible
    self.record, self.visible, self.interactive = record, true, interactive
    self.force, self.mapDirty, self.pendingID = true, true, nil
    if not self.byID[self.activeID] then self.activeID = nil end
    panel:SetParent(record.holder)
    button:SetParent(record.holder)
    factory:LinkHunterPanels(button, panel, YAB.ClassBars.petUtilities)
    factory:SetSecureAttribute(button, "class-tool-interactive", interactive)
    factory:SetSecureAttribute(button, "type2", interactive and "macro" or nil)
    factory:SetSecureAttribute(button, "macrotext2", interactive and table.concat(cancel, "\n") or nil)
    local saved = config.classToolSelected and config.classToolSelected.tracking
    PreparePrimary(self, self.byID[saved] and saved or self.entries[self.choices[1]].id)
    Tools:PrepareButton(button, "aspects", "tracking")
    if not interactive then factory:SetSecureAttribute(button, "*type-Keybind", "none") end
    manager.buttonConfigSnapshots[button] = record.configSnapshot
    record.buttons[#record.buttons + 1] = button
    record.classButtons[#record.classButtons + 1] = panel
    button:Show()
    if not wasVisible then manager:SyncClassBarEvents() end
end

function Tracking:Layout(record, width, height, spacing)
    if self.record ~= record then return end
    local snapshot = record.configSnapshot
    for _, choice in ipairs(self.choices) do
        choice:SetSize(width, height)
        YAB.Skins:ApplyButton(choice, YAB.Skins:Normalize("default"), {
            size = snapshot.size, width = width, height = height, zoom = snapshot.iconZoom, snapshot = snapshot })
    end
    YAB.ClassBars:LayoutFlyout(self.panel, self.button, self.choices, width, height, spacing, snapshot.flyoutDirection)
end
