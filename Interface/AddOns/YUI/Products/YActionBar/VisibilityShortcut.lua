local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not YAB then return end

local Shortcut = { gates = {}, targets = {}, scope = {} }
YAB.VisibilityShortcut = Shortcut

local NAME = "YUIFlareVisibilityToggle"
local COMMAND = "CLICK " .. NAME .. ":LeftButton"
local CHANGED = "YUI_YACTIONBAR_VISIBILITY_SHORTCUT_CHANGED"
local ordinary = {}
for _, id in ipairs(YAB.BAR_ORDER) do ordinary[id] = true end

-- Only the outer frames belong to this button. The inner visibility drivers
-- keep evaluating combat, targets, forms and other conditions while hidden.
local TOGGLE = [[
    local count = self:GetAttribute("barCount") or 0
    if count == 0 or self:GetAttribute("editing") then return end
    local hidden = not self:GetAttribute("manualHide")
    for i = 1, count do
        local gate = self:GetFrameRef("bar" .. i)
        if hidden then gate:Hide(true) else gate:Show(true) end
    end
    self:SetAttribute("manualHide", hidden)
]]

local function InCombat()
    return YAB.Adapter:InCombat()
end

local function Changed()
    YUI.Event:Emit(CHANGED)
end

function Shortcut:GetCommand()
    return COMMAND
end

function Shortcut:IsHidden()
    return self.button and self.button:GetAttribute("manualHide") == true or false
end

local function Record(id)
    if id == "questItems" then
        local items = YAB.QuestItems
        return items and items.active and items.record
    end
    local items = YAB.ItemBars
    local item = items and items.records and items.records[id]
    if item then return item.enabled and item end
    return YAB.BarManager.bars[id]
end

-- Keep shared class bars portable across characters. Only the current
-- character's actual bar can be a target, never the settings preview.
local function SettingsId(id, db)
    local tools = YAB.ClassTools
    if tools and tools:IsClassBar(id) then return tools:GetSettingsBarId(id, db) end
    return id
end

function Shortcut:GetBarIds()
    local utility = { "pet", "stance" }
    local tools = YAB.ClassTools
    if tools then
        local id = tools:GetPlayerBarId()
        if id then utility[#utility + 1] = SettingsId(id, YAB:GetDB()) end
        if id == "paladinTools" then utility[#utility + 1] = "paladinBlessings" end
    end
    if YAB.Client.questItems then utility[#utility + 1] = "questItems" end
    if YAB.Client.itemBars then
        utility[#utility + 1] = "equipmentTools"
        utility[#utility + 1] = "consumables"
    end
    return YAB.BAR_ORDER, utility
end

function Shortcut:IsAvailable(id)
    local db = YAB:GetDB()
    if id == "classTools" then id = YAB.ClassTools and YAB.ClassTools:GetPlayerBarId() end
    local cfg = db.bars[id] or db.specialBars[id]
    if YAB.ClassTools and YAB.ClassTools:IsClassBar(id) then
        cfg = YAB.ClassTools:GetConfig(id, db)
    end
    return cfg and cfg.enabled == true or false
end

local function Selected(id, db)
    local mask = db.interaction.visibilityShortcutBars
    if not mask or not next(mask) then return ordinary[id] == true end
    return mask[SettingsId(id, db)] == true
end

function Shortcut:IsSelected(id)
    return self:IsAvailable(id) and Selected(id, YAB:GetDB())
end

local function RefreshHover()
    local manager = YAB.BarManager
    for _, id in ipairs(Shortcut.targets) do
        local record = Record(id)
        if record and record.yabMouseoverEnabled and record.configSnapshot then
            manager:UpdateMouseoverAlpha(record, false)
        end
    end
end

local function AfterClick()
    if not Shortcut.running or #Shortcut.targets == 0 or Shortcut.editing then return end
    if not Shortcut:IsHidden() then RefreshHover() end
    Changed()
end

function Shortcut:Restore(silent)
    if InCombat() then return false end
    if self:IsHidden() then
        self.button:SetAttribute("manualHide", nil)
        for _, id in ipairs(self.targets) do self.gates[id]:Show() end
        RefreshHover()
        if not silent then Changed() end
    end
    return true
end

function Shortcut:UpdateEditing()
    if not self.running or InCombat() then return end
    local editing = YAB.BarManager.bindPresentationActive == true
        or (YUI.Layout and YUI.Layout.IsEditing and YUI.Layout:IsEditing() == true) or false
    if self.editing == editing then return end
    self.editing = editing
    self.button:SetAttribute("editing", editing)
    if editing then self:Restore() end
end

-- Install lazily on bound, selected bars. The frame pool, like the holder
-- pool, is bounded by the product's bar IDs. Do not move the layout anchor.
function Shortcut:Attach(record)
    local id, holder = record.id, record.holder
    if not self.scope[id] or not holder then return end
    local gate = self.gates[id]
    if gate and holder:GetParent() == gate and gate.selected then return end
    if InCombat() then return end
    local parent = holder:GetParent()
    if not gate then
        gate = CreateFrame("Frame", nil, parent, "SecureHandlerBaseTemplate")
        gate:SetSize(1, 1)
        gate:SetPoint("CENTER", parent, "CENTER")
        gate:EnableMouse(false)
        self.gates[id] = gate
    elseif parent ~= gate and gate:GetParent() ~= parent then
        gate:SetParent(parent)
        gate:ClearAllPoints()
        gate:SetPoint("CENTER", parent, "CENTER")
    end
    if parent ~= gate then holder:SetParent(gate) end
    -- The main bar has a separate mouse-motion surface outside its holder.
    if id == "main" and record.controller and record.controller:GetParent() ~= gate then
        gate.proxyParent = record.controller:GetParent()
        record.controller:SetParent(gate)
    end
    if gate.selected then return end
    if self:IsHidden() then gate:Hide() end
    gate.selected = true
    local n = #self.targets + 1
    self.targets[n] = id
    self.button:SetFrameRef("bar" .. n, gate)
    self.button:SetAttribute("barCount", n)
end

function Shortcut:Detach(id, releasedRecord)
    local gate = self.gates[id]
    if not gate or not gate.selected or InCombat() then return end
    local targets = self.targets
    local n = #targets
    for i = 1, n do
        if targets[i] == id then
            if i < n then
                targets[i] = targets[n]
                self.button:SetFrameRef("bar" .. i, self.gates[targets[i]])
            end
            targets[n] = nil
            break
        end
    end
    self.button:SetAttribute("barCount", n - 1)
    gate.selected = nil
    local record = releasedRecord or Record(id)
    if record and record.holder:GetParent() == gate then record.holder:SetParent(gate:GetParent()) end
    if record and record.controller and record.controller:GetParent() == gate then
        record.controller:SetParent(gate.proxyParent)
    end
    gate.proxyParent = nil
    gate:Show()
    if n == 1 then self:Restore() end
end

function Shortcut:Sync(reset)
    if not self.running then return end
    if InCombat() then
        self.pending = true
        self.resetPending = self.resetPending or reset
        return
    end
    local api = YUI.API.KeyBindings
    local bound = api and api.Keys(COMMAND) ~= nil or false
    self.pending, self.resetPending = nil, nil
    if not reset and self.bound == bound then return end
    self.bound = bound
    self:Restore(true)
    local scope = {}
    if bound then
        local normal, utility = self:GetBarIds()
        local db = YAB:GetDB()
        for _, ids in ipairs({ normal, utility }) do
            for _, id in ipairs(ids) do
                local actual = id == "classTools" and YAB.ClassTools:GetPlayerBarId() or id
                if Selected(actual, db) then scope[actual] = true end
            end
        end
    end
    self.scope = scope
    for i = #self.targets, 1, -1 do
        local id = self.targets[i]
        if not scope[id] or not Record(id) then self:Detach(id) end
    end
    for id in pairs(scope) do
        local record = Record(id)
        if record then self:Attach(record) end
    end
    Changed()
end

function Shortcut:SetScope(selection)
    if InCombat() then return false, "combat" end
    local sets, db = YAB.ConfigSets, YAB:GetDB()
    local mask = sets:NormalizeVisibilityShortcutBars(selection)
    local old = db.interaction.visibilityShortcutBars
    -- Only replace editable choices. Other classes and disabled bars may
    -- already have explicit selections in this shared profile.
    local normal, utility = self:GetBarIds()
    local editable, any = {}, false
    for _, ids in ipairs({ normal, utility }) do
        for _, id in ipairs(ids) do
            if self:IsAvailable(id) then
                editable[id] = true
                if mask[id] then any = true end
            end
        end
    end
    if not any then return false, "empty" end
    for id in pairs(mask) do if not editable[id] then mask[id] = nil end end
    for id in pairs(sets:NormalizeVisibilityShortcutBars(old or {})) do
        if not editable[id] then mask[id] = true end
    end
    db.interaction.visibilityShortcutBars = mask
    local ok, saved, err = pcall(sets.SaveActiveGlobalSetting, sets, "interaction", "visibilityShortcutBars", mask,
        "settings:visibility-shortcut", self)
    local direct = saved == nil and (err == "set_not_found" or err == "provider_not_found"
        or err == "config-sets-unavailable" or err == "config-sets-service-unavailable")
    if not ok or not (saved or direct) then
        db.interaction.visibilityShortcutBars = old
        return false, ok and err or saved
    end
    self:Sync(true)
    return true
end

function Shortcut:OnEvent(event, providerId)
    if event == "YUI_CONFIG_SET_ACTIVE_CHANGED" then
        if providerId == YAB.PRODUCT_ID then self:Sync(true) end
    elseif event == "UPDATE_BINDINGS" then
        self:Sync(false)
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UpdateEditing()
        if self.pending then self:Sync(self.resetPending) end
    end
end

function Shortcut:Start()
    if self.running or InCombat() then return end
    if not self.button then
        local button = CreateFrame("Button", NAME, UIParent, "SecureHandlerClickTemplate")
        button:SetSize(1, 1)
        button:SetPoint("CENTER")
        button:EnableMouse(false)
        button:RegisterForClicks("LeftButtonUp")
        button:SetAttribute("_onclick", TOGGLE)
        button:SetScript("PostClick", AfterClick)
        self.button = button
    end
    _G["BINDING_NAME_" .. COMMAND] = YUI.Locale:Get("YActionBar")["settings.visibility_shortcut.command"]
    self.running = true
    self:UpdateEditing()
    YAB:RegisterVisibilityShortcutEvents(self)
    self:Sync(true)
end

function Shortcut:Stop()
    if not self.running or InCombat() then return end
    self:Restore(true)
    YUI.Event:OffOwner(self)
    for i = #self.targets, 1, -1 do self:Detach(self.targets[i]) end
    self.scope = {}
    self.running, self.bound, self.pending, self.resetPending = nil, nil, nil, nil
end
