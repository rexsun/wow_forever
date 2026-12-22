local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.id == "forever") then return end

-- The editor discovers visible buttons one frame after the drag starts.
-- Leave native frames, saved bindings and the editor's private tables alone.
local Sequences = {}
YAB.Sequences = Sequences

local function InCombat()
    return YAB.Adapter:InCombat()
end

function Sequences:RestoreDrag()
    local manager = self.manager
    local layers = manager.sequenceDrag
    self.ending = nil
    if not layers then return end
    manager.sequenceDrag = nil
    for record, saved in pairs(layers) do
        local holder = saved.holder
        holder:SetFrameStrata(saved.strata)
        holder:SetFrameLevel(saved.level)
        if record.holder == holder and manager.bars[record.id] == record then
            manager:ApplyRecordEmptySlotVisibility(record)
            manager:UpdateMouseoverAlpha(record, false)
        end
    end
end

function Sequences:BeginDrag()
    local manager = self.manager
    if not manager or not manager.runtimeActive or InCombat() or manager.bindPresentationActive then return end
    self:RestoreDrag()
    local layers = {}
    manager.sequenceDrag = layers
    for _, record in pairs(manager.bars) do
        local holder = record.holder
        if record.kind == "action" and record.emptySlotReady and holder and holder:IsVisible() then
            local strata, level = holder:GetFrameStrata(), holder:GetFrameLevel()
            layers[record] = { holder = holder, strata = strata, level = level }
            if strata ~= "TOOLTIP" and strata ~= "FULLSCREEN_DIALOG" and strata ~= "FULLSCREEN" then
                holder:SetFrameStrata("DIALOG")
                holder:SetFrameLevel(math.max(level, 100))
            end
            manager:ApplyRecordEmptySlotVisibility(record)
            manager:UpdateMouseoverAlpha(record, false)
        end
    end
end

-- A sequence occupies the button, not the game's action slot. A state-specific
-- binding may yield to a real spell on another page of the very same button.
function Sequences:IsShowing(button)
    return self.bound and self.bound[button] and button:GetAttribute("type") == "click"
end

function Sequences:SyncButton(button)
    local bound = button:GetAttribute("gse-secure") == true or nil
    if self.bound[button] == bound then return end
    self.bound[button] = bound
    -- Explicit type1 would mask the executor's secure switch between click/action.
    if bound then
        button:SetAttribute("type1", nil)
    else
        button:SetAttribute("type1", "action")
    end
    button:SetAttribute("yab-sequence", bound)
    local slot = button:GetAttribute("action")
    if slot and self.manager.runtimeActive then
        self.manager:QueueSlotRefresh(slot, "sequence-binding", "full")
    end
end

function Sequences:Sync()
    local manager = self.manager
    if not manager then return end
    self.queued = nil
    if InCombat() then self.pending = true; return end
    self.pending = nil
    for _, record in pairs(manager.bars) do
        if record.kind == "action" and record.buttons then
            for _, button in ipairs(record.buttons) do
                self:SyncButton(button)
            end
        end
    end
    if self.ending then self:RestoreDrag() end
end

function Sequences:ScheduleSync()
    if not self.manager or self.queued then return end
    if InCombat() then self.pending = true; return end
    self.queued = true
    self.manager:ScheduleRefresh()
end

function Sequences:EndDrag()
    if not self.manager or not self.manager.sequenceDrag then return end
    -- Drag-ended precedes the actual drop. Also handle cancel/no target.
    self.ending = true
    self:ScheduleSync()
end

function Sequences:Start(manager)
    if not self.manager then
        local system = YUI.API and YUI.API.System
        if not (system and system.IsAddOnLoaded and system.IsAddOnLoaded("GSE")) then return end
        local bus = _G.LibStub and _G.LibStub("AceEvent-3.0", true)
        if not (bus and bus.RegisterMessage and bus.UnregisterMessage) then return end
        self.manager, self.bus = manager, bus
        self.bound = setmetatable({}, { __mode = "k" })
        bus.RegisterMessage(self, "GSE_SEQUENCE_DRAG_STARTED", "BeginDrag")
        bus.RegisterMessage(self, "GSE_SEQUENCE_DRAG_ENDED", "EndDrag")
        bus.RegisterMessage(self, "GSE_ACTIONBAR_OVERRIDES_UPDATED", "Sync")
        manager.sequences = self
    end
    self:ScheduleSync()
end

function Sequences:Stop()
    if not self.manager then return end
    self.bus.UnregisterMessage(self, "GSE_SEQUENCE_DRAG_STARTED")
    self.bus.UnregisterMessage(self, "GSE_SEQUENCE_DRAG_ENDED")
    self.bus.UnregisterMessage(self, "GSE_ACTIONBAR_OVERRIDES_UPDATED")
    self.queued = nil
    self:RestoreDrag()
    for button in pairs(self.bound) do
        button:SetAttribute("yab-sequence", nil)
        button:SetAttribute("type1", "action")
    end
    self.manager.sequences = nil
    self.manager, self.bus, self.bound, self.pending, self.ending = nil, nil, nil, nil, nil
end
