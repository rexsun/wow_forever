local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.classBars == true) then return end
local Mage = { pool = {}, choices = {}, states = {}, inventoryDirty = true, auraDirty = true }
YAB.MageTools = Mage
local Data, Spell, Item, Unit, Security = YAB.MageData, YUI.API.Spell, YUI.API.Item, YUI.API.Unit, YUI.API.Security
local function Text(key) return YUI.Locale:Get("YActionBar")["class_tools." .. key] end
local function Number(value) return Security.SafeNumber(value) end
local function Info(id) return Spell.GetInfo(id) end
local function Name(id) local info = Info(id); return info and Security.SafeString(info.name) end
local function Icon(id) local info = Info(id); return info and (Number(info.originalIconID) or Number(info.iconID)) end
local TIMER_KEYS = { "intellect", "armor" }

local function Now()
    local system = YUI.API.System
    return system and system.GetTime and Number(system.GetTime())
end

function Mage:ClearComprehension()
    self.comprehension = nil
    local output = YUI.InfoOutput
    if output and output.ClearOwner then output:ClearOwner(self) end
end

local function ScrollHidden()
    Mage:ClearComprehension()
end

function Mage:PublishReceipt(itemID, count)
    local record = YAB.BarManager and YAB.BarManager.bars.mageTools
    local scroll = self.pool.scroll
    if not (record and not record.classBarEditing and scroll and scroll:IsVisible()) then return false end
    local output = YUI.InfoOutput
    if not (output and output.Push) then return true end
    local info = Item.GetInfo(itemID)
    local name = info and Security.SafeString(info.name)
    if not name then return false, "item-data" end
    local quality = Number(info.quality)
    if quality and Item.GetQualityColor then
        local _, _, _, hex = Item.GetQualityColor(quality)
        hex = Security.SafeString(hex)
        if hex and hex:match("^%x%x%x%x%x%x%x%x$") then name = "|c" .. hex .. name .. "|r" end
    end
    local icon = Number(info.texture) or Security.SafeString(info.texture)
    if not icon then
        local fallback = Item.GetIcon(itemID)
        icon = Number(fallback) or Security.SafeString(fallback) or 134400
    end
    local message = name
    if count > 1 then message = message .. " ×" .. count end
    -- The receipt is confirmed even when the shared queue declines it.
    output:Push(self, string.format(Text("received"), message), { icon = icon, iconBefore = name })
    return true
end

-- Correlate successful player casts with actual carried-bag conversion. No
-- localized loot parsing, optimistic result, polling, or per-cast timer.
function Mage:CheckComprehensionResult()
    local pending, inventory, now = self.comprehension, self.inventory, Now()
    if not pending then return end
    if not now or now > pending.expires then self.comprehension = nil; return end
    if not (inventory and inventory.available) then return end
    local budget = math.min(pending.succeeded, math.max(0, pending.beforeTotal - inventory.total)) - pending.reported
    if budget > 0 then
        for itemID, count in pairs(inventory.decodedCounts) do
            local gained = math.min(budget, count - (pending.beforeCounts[itemID] or 0) - (pending.reportedCounts[itemID] or 0))
            if gained > 0 then
                local handled, reason = self:PublishReceipt(itemID, gained)
                if handled then
                    pending.reportedCounts[itemID] = (pending.reportedCounts[itemID] or 0) + gained
                    pending.reported, budget = pending.reported + gained, budget - gained
                elseif reason == "item-data" and not pending.requested[itemID] and Item.RequestLoadDataByID then
                    pending.requested[itemID] = true; Item.RequestLoadDataByID(itemID)
                end
                if budget == 0 then break end
            end
        end
    end
    if pending.waiting == 0 and pending.reported >= pending.succeeded then self.comprehension = nil end
end

function Mage:OnComprehensionCast(event, unit, ...)
    if Security.SafeString(unit) ~= "player" then return end
    local sent = event == "UNIT_SPELLCAST_SENT"
    local rawGUID, rawID
    if sent then rawGUID, rawID = select(2, ...) else rawGUID, rawID = ... end
    local castGUID, spellID = Security.SafeString(rawGUID), Number(rawID)
    if spellID ~= Data.comprehendSpellID or not castGUID then return end
    local now = Now()
    if not now then return end
    local pending = self.comprehension
    if pending and now > pending.expires then pending = nil; self.comprehension = nil end
    if sent then
        local record = YAB.BarManager and YAB.BarManager.bars.mageTools
        if not (record and not record.classBarEditing and self.pool.scroll and self.pool.scroll:IsVisible()) then return end
        if not pending then
            self:ReadInventory(); self.inventoryDirty = nil
            local inventory = self.inventory
            if not inventory.available or inventory.total == 0 then return end
            pending = { beforeTotal = inventory.total, beforeCounts = inventory.decodedCounts,
                casts = {}, requested = {}, reportedCounts = {}, waiting = 0, succeeded = 0, reported = 0 }
            self.comprehension = pending
        end
        if pending.casts[castGUID] ~= nil or pending.waiting + pending.succeeded >= 16 then return end
        pending.casts[castGUID], pending.waiting = false, pending.waiting + 1
        pending.expires = now + 8
    elseif pending and pending.casts[castGUID] == false then
        pending.waiting = pending.waiting - 1
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            pending.casts[castGUID], pending.succeeded = true, pending.succeeded + 1
            pending.expires = now + 8
        else pending.casts[castGUID] = nil end
        self:CheckComprehensionResult()
    end
end

function Mage:InitializeDB(db)
    if db.mageToolsVersion == 1 then return end
    local config = db.specialBars and db.specialBars.mageTools
    if config then
        if config.mageArmorLeft == "mage" and config.mageArmorMiddle == "ice" and config.mageArmorRight == "frost" then
            config.mageArmorLeft, config.mageArmorRight = "auto", "mage"
        end
        config.mageArmorMiddle = nil
    end
    db.mageToolsVersion = 1
end

function Mage:ResolveArmor(binding)
    if binding == "mage" then return Data.armorSpells.mage end
    return Spell.GetKnownState(Data.armorSpells.ice) == true and Data.armorSpells.ice or Data.armorSpells.frost
end

function Mage:SetMissingGlow(entry, shown)
    shown = shown == true and entry.glowEnabled == true
    if entry.glow and entry.glowShown ~= shown then
        entry.glow:SetGlowShown(shown)
        entry.glowShown = shown
    end
end

-- At most two owned effects. Layout, textures and the selected animation are
-- prepared OOC; aura events only change the requested visibility state.
function Mage:PrepareMissingGlows(record, config)
    local gui = YUI.GUI2
    if not (gui and gui.CreateGlow) then return end
    local params = config.mageMissingBuffGlow or YAB.Defaults.specialBars.mageTools.mageMissingBuffGlow
    if YAB.ConfigSets and YAB.ConfigSets.NormalizeMageGlow then
        params = YAB.ConfigSets:NormalizeMageGlow(params) or YAB.Defaults.specialBars.mageTools.mageMissingBuffGlow
    end
    for _, button in ipairs(record.buttons) do
        local entry = self.states[button]
        if entry and entry.key ~= "scroll" then
            entry.glowEnabled = params.style ~= "none"
            if entry.glowEnabled then
                local options = YAB:CopyValue(params)
                options.hidden, options.restrictedParent, options.skinOwner = true, true, button
                options.trustedWidth, options.trustedHeight = button:GetWidth(), button:GetHeight()
                options.trustedFrameLevel = button:GetFrameLevel() + 6
                options.trustedFrameStrata = button:GetFrameStrata()
                options.shape, options.targetShape = record.configSnapshot.skin, record.configSnapshot.skin
                entry.glow = gui:CreateGlow(button, options)
                -- Prime the selected component's animation while creation is safe.
                if entry.glow then entry.glow:SetGlowShown(true); entry.glow:SetGlowShown(false) end
                entry.glowShown = false
            else self:SetMissingGlow(entry, false) end
        end
    end
end

function Mage:ApplyMissingGlowSettings(config)
    if YAB.Adapter:InCombat() then
        YAB.ClassBars.configDirty.mageTools, YAB.ClassBars.pending = true, true
        return
    end
    local record = YAB.BarManager and YAB.BarManager.bars.mageTools
    if not (record and YAB.ClassBars.active.mageTools) then return end
    self:PrepareMissingGlows(record, config)
    for _, button in ipairs(record.buttons) do
        local entry = self.states[button]
        if entry then self:SetMissingGlow(entry, entry.visual.missingBuff) end
    end
end

function Mage:ReleaseBuffTimer(entry)
    YAB.ClassTools:ReleaseAuraTimer(entry)
end

-- The native subtree owns its clock. Only its public proxy is touched after
-- initialization; secure action hosts and the ordinary visual remain separate.
function Mage:RefreshBuffTimerStyle(button)
    local entry = self.states[button]
    if not entry or entry.key == "scroll" or not entry.timerWanted then return end
    if YAB.Adapter:InCombat() then
        YAB.ClassBars.pending, YAB.ClassBars.configDirty.mageTools = true, true
        return
    end
    if not self.nativeTimersReady then return end
    local style = YAB.Visuals:CaptureStatusTimerStyle(button, true)
    if not style then return end
    YAB.ClassTools:SyncAuraTimer(entry, button, "mage-" .. entry.key, Data.auraFamilies[entry.key], style)
end

function Mage:PrepareBuffTimers(record)
    self.nativeTimersReady = Unit.EnsureFilteredAuraDisplay
        and Unit.EnsureFilteredAuraDisplay() == true
        and type(YAB.Visuals.CaptureStatusTimerStyle) == "function"
    for _, key in ipairs(TIMER_KEYS) do
        local button = self.pool[key]
        local entry = button and self.states[button]
        if entry then
            if not self.nativeTimersReady or not entry.timerWanted then self:ReleaseBuffTimer(entry)
            else self:RefreshBuffTimerStyle(button) end
        end
    end
end

-- Pure selection: the displayed quantity never changes until the next bag snapshot.
function Mage:SelectScrolls(slots, rank, level)
    local result = { eligible = 0, locked = 0, decoded = {}, decodedCounts = {}, rank = rank, level = level, total = 0, available = true }
    local seen = {}
    for _, slot in ipairs(slots or {}) do
        local required = Data.untranslated[slot.itemID]
        if required then
            result.total = result.total + slot.count
            if rank and required <= rank then
                result.eligible = result.eligible + slot.count
                if not result.target and not slot.locked then result.target = slot end
            elseif rank then
                result.locked = result.locked + slot.count
                result.minimum = math.min(result.minimum or required, required)
            end
        elseif Data.decoded[slot.itemID] then
            result.decodedCounts[slot.itemID] = (result.decodedCounts[slot.itemID] or 0) + slot.count
            if level and level >= Data.decoded[slot.itemID] and not seen[slot.itemID] then
                seen[slot.itemID] = true
                result.decoded[#result.decoded + 1] = slot.itemID
            end
        end
    end
    return result
end

local scrollIDs
function Mage:ReadInventory()
    if not scrollIDs then
        scrollIDs = {}
        for id in pairs(Data.untranslated) do scrollIDs[id] = true end
        for id in pairs(Data.decoded) do scrollIDs[id] = true end
    end
    self.powder = Number(Item.GetCount(Data.powderItemID, false, false, false, false))
    local slots = Item.ReadCarriedSlots and Item.ReadCarriedSlots(scrollIDs)
    if not slots then self.inventory = { eligible = 0, locked = 0, decoded = {}, decodedCounts = {}, total = 0, available = false }; return end
    local profession = YUI.API.Profession
    local rank = profession and profession.GetSkillLineRank and profession.GetSkillLineRank(Data.skillLineID)
    local level = Number(Unit.GetPlayerLevel())
    self.inventory = self:SelectScrolls(slots, rank, level)
    self:CheckComprehensionResult()
end

function Mage:GetButtonKeys(config)
    if YAB.UtilityTools then return YAB.UtilityTools:GetPreviewKeys("mageTools", config) end
    local keys = {}
    if config.mageScroll ~= false then keys[#keys + 1] = "scroll" end
    if config.mageIntellect ~= false then keys[#keys + 1] = "intellect" end
    if config.mageArmor ~= false then keys[#keys + 1] = "armor" end
    return keys
end

function Mage:GetSampleSpellID(position, config)
    if YAB.UtilityTools then return YAB.UtilityTools:GetSampleSpellID("mageTools", position, config) end
    local key = self:GetButtonKeys(config)[position]
    return key == "scroll" and Data.comprehendSpellID or key == "intellect" and Data.intellectSpellID
        or key == "armor" and self:ResolveArmor(config.mageArmorLeft)
end

function Mage:GetTooltipSpell(spellID)
    local family = Data.buffRanks[spellID]
    if not family then return spellID end
    if not self.tooltipBuffRanks then self.tooltipBuffRanks = {} end
    local cached = self.tooltipBuffRanks[spellID]
    if cached ~= nil then return cached or nil end
    for index = #family, 1, -1 do
        local rankID = family[index]
        local known = Spell.GetKnownState(rankID)
        if known == true then
            self.tooltipBuffRanks[spellID] = rankID
            return rankID
        elseif known == nil then
            self.tooltipBuffRanksIncomplete = true
            break
        end
    end
    self.tooltipBuffRanks[spellID] = false
end

function Mage:ShowTooltip(button)
    local entry = self.states[button]
    if not entry then return end
    if not YAB.SecureFactory:ShouldShowTooltip(button) then
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        return
    end
    local tip, config = GameTooltip, YAB.ClassTools:GetConfig("mageTools")
    tip:SetOwner(button, "ANCHOR_RIGHT")
    local tools = YAB.ClassTools
    if entry.itemID then
        tip:SetItemByID(entry.itemID); tools:TooltipNativeTitle(tip)
        tip:AddLine(" ")
        tools:TooltipAction(tip, "LeftButton", Text("use"), Item.GetIcon(entry.itemID))
        tip:Show(); return
    end
    tools:TooltipTitle(tip, Text(entry.key))
    local leftSpell = entry.key == "scroll" and Data.comprehendSpellID
        or entry.key == "intellect" and Data.intellectSpellID
        or self.armorLeft or self:ResolveArmor(config.mageArmorLeft)
    local descriptionSpell = self:GetTooltipSpell(leftSpell)
    leftSpell = descriptionSpell or leftSpell
    local leftType = entry.key == "scroll" and "macro" or "spell"
    if descriptionSpell and button:GetAttribute("type1") == leftType and Spell.GetKnownState(descriptionSpell) ~= false then
        tools:TooltipSpellEffect(tip, descriptionSpell)
    end
    if entry.key == "scroll" then
        local inventory = self.inventory
        local unknown = not inventory or inventory.available == false or inventory.rank == nil
        local unavailable = unknown and Text("state_unknown")
            or inventory.eligible == 0 and Text("no_scrolls") or nil
        tools:TooltipSpell(tip, "LeftButton", leftSpell, unavailable, nil, unknown and "secondary" or nil)
        local decodedUnknown = not inventory or inventory.available == false
        tools:TooltipAction(tip, "RightButton", Text("usable_scrolls"), Item.GetIcon(213548),
            decodedUnknown and Text("state_unknown") or not (inventory and #inventory.decoded > 0) and Text("no_usable_scrolls") or nil,
            nil, decodedUnknown and "secondary" or nil)
        if not unknown and inventory.total > 0 then
            tip:AddLine(" ")
            tip:AddLine(string.format(Text("eligible"), inventory.eligible), 1, 1, 1, true)
            if inventory.locked > 0 then
                tip:AddLine(string.format(Text("insufficient"), inventory.locked, inventory.rank, inventory.minimum), 1, 0.2, 0.2, true)
            end
        end
    elseif entry.key == "intellect" then
        tools:TooltipSpell(tip, "LeftButton", leftSpell)
        local count = self.powder
        local rightSpell = self:GetTooltipSpell(Data.brillianceSpellID) or Data.brillianceSpellID
        tools:TooltipSpell(tip, "RightButton", rightSpell,
            count == nil and Text("state_unknown") or count == 0 and Text("missing") or nil,
            nil, count == nil and "secondary" or nil)
        tip:AddLine(" ")
        local tone = count == nil and "secondary" or count == 0 and "requirement" or "heading"
        tip:AddLine(YUI.GUI2.Tooltip:IconText(string.format(Text("action_row"), Text("powder"),
            YUI.GUI2.Tooltip:ColorText(count or "—", tone)), Item.GetIcon(Data.powderItemID) or Data.powderIcon), 1, 1, 1, true)
    else
        tools:TooltipSpell(tip, "LeftButton", leftSpell)
        local rightSpell = self.armorRight or self:ResolveArmor(config.mageArmorRight or "mage")
        tools:TooltipSpell(tip, "RightButton", self:GetTooltipSpell(rightSpell) or rightSpell)
    end
    tools:TooltipSettings(tip, button)
    tip:Show()
end

local function Enter(button) Mage:ShowTooltip(button) end
local function Leave() GameTooltip:Hide() end
local function Click(button, mouse, down)
    if down or mouse ~= "LeftButton" then return end
    if IsAltKeyDown() then
        YAB.ClassTools.previewClass = "MAGE"
        YAB:OpenSettings(YAB.ClassTools:GetSettingsBarId("mageTools"), "class")
    elseif Mage.states[button].key == "scroll" and not (Mage.inventory and Mage.inventory.target) then
        local inventory = Mage.inventory
        local message = inventory and inventory.locked > 0 and string.format(Text("rank_required"), inventory.rank, inventory.minimum)
            or inventory and inventory.total > 0 and Text("skill_unknown") or Text("no_scrolls")
        UIErrorsFrame:AddMessage(message, 1, 0.2, 0.2)
    end
end

-- Compare with the prepared secure actions. The live counts can also be
-- refreshed by a cast receipt before the queued bag update runs.
function Mage:CheckBagBindings(record)
    self.inventoryDirty, self.bagDirty = nil, nil
    self:ReadInventory()
    local inventory, prepared = self.inventory, self.preparedInventory
    self.lastBagAction = "rebuild"
    if not prepared or not inventory.available or not prepared.available or not self.panel
        or #prepared.decoded ~= self.panel.choiceCount then return true end
    local target, old = inventory.target, prepared.target
    local moved = (target == nil) ~= (old == nil) or target and old
        and (target.bag ~= old.bag or target.slot ~= old.slot or target.itemID ~= old.itemID)
    local changed = #inventory.decoded ~= #prepared.decoded
    for i, id in ipairs(inventory.decoded) do
        if prepared.decoded[i] ~= id then changed = true; break end
    end
    if not moved and not changed then self.lastBagAction = "unchanged"; return false end
    if YAB.Adapter:InCombat() then self.lastBagAction = "deferred"; return true end
    if not inventory.level or not inventory.rank or not record or record.classBarEditing
        or YAB.ClassBars.pending or YAB.ClassBars.configDirty.mageTools then return true end
    local reason = moved and (changed and "both" or "target") or "choices"
    if not self:UpdateScrollBindings(record, reason) then return true end
    self.preparedInventory, self.lastBagAction = inventory, reason
    return false
end

local function ScrollPanelShown()
    if YAB.ClassBars.active.mageTools then Mage:RefreshChoices() end
end

local function HasItemSpell(id)
    local _, spellID = Item.GetSpell(id)
    return Number(spellID) ~= nil
end

local function LayoutScrollChoices(self, snapshot)
    YAB.ClassBars:LayoutFlyout(self.panel, self.pool.scroll, self.choices,
        snapshot.size, snapshot.buttonHeight or snapshot.size, snapshot.spacing, snapshot.flyoutDirection, true)
end

-- Called only after a fresh bag read. The scroll panel and its choices form
-- the prefix of classButtons; utility menus following them keep their hosts.
function Mage:UpdateScrollBindings(record, reason)
    local scroll, panel, manager = self.pool.scroll, self.panel, YAB.BarManager
    local snapshot, buttons = record.configSnapshot, record.classButtons
    if YAB.Adapter:InCombat() or not snapshot or not panel or not scroll or not scroll:IsShown()
        or not buttons or buttons[1] ~= panel or manager.buttonConfigSnapshots[scroll] ~= snapshot
        or manager.buttonsByKey["mageTools.scroll"] ~= scroll then return false end
    local previous = panel.choiceCount
    if reason ~= "target" then
        for index = 1, previous do
            local button = self.choices[index]
            if not button or buttons[index + 1] ~= button or not button:IsShown()
                or self.states[button].itemID ~= self.preparedInventory.decoded[index] then return false end
        end
        -- Let the full builder request missing item data and bind only valid choices.
        for _, id in ipairs(self.inventory.decoded) do
            if not HasItemSpell(id) then return false end
        end
    end
    if reason ~= "choices" then
        -- Use the same nocombat macro and Keybind suffix as initial creation.
        YAB.SecureFactory:ConfigureMageTool(scroll, "scroll", YAB.ClassTools:GetConfig("mageTools"), self.inventory, false)
        local action = Security.SafeString(scroll:GetAttribute("type1"))
        local macro = Security.SafeString(scroll:GetAttribute("macrotext1"))
        if action ~= Security.SafeString(scroll:GetAttribute("*type-Keybind"))
            or macro ~= Security.SafeString(scroll:GetAttribute("*macrotext-Keybind"))
            or (self.inventory.target and (action ~= "macro" or not macro))
            or (not self.inventory.target and (action or macro)) then return false end
    end
    if reason ~= "target" then
        panel:Hide()
        if not self:BuildChoices(record, true) then return false end
        if panel.choiceCount ~= previous then
            LayoutScrollChoices(self, snapshot)
            manager:ApplyMouseoverVisibility(record)
        end
    end
    return true
end

function Mage:Build(record, config, inventoryRead)
    local manager, factory = YAB.BarManager, YAB.SecureFactory
    if record.classBarEditing then self:ClearComprehension() end
    for _, entry in pairs(self.states) do self:SetMissingGlow(entry, false) end
    self.armorLeft, self.armorRight = self:ResolveArmor(config.mageArmorLeft), self:ResolveArmor(config.mageArmorRight or "mage")
    self.auraDirty = true
    if not inventoryRead then self:ReadInventory() end
    self.inventoryDirty, self.bagDirty = nil, nil
    record.buttons, record.classButtons = {}, {}
    if not self.panel then
        self.panel = factory:CreateMageScrollPanel(record.holder)
        self.panel:HookScript("OnShow", ScrollPanelShown)
    end
    self.panel:Hide()
    for _, key in ipairs({ "scroll", "intellect", "armor" }) do
        local button = self.pool[key]
        if not button then
            button = factory:CreateMageToolButton(record.holder, key, self.panel)
            self.pool[key], self.states[button] = button, { key = key, visual = {} }
            button:SetScript("OnEnter", Enter); button:SetScript("OnLeave", Leave)
            button:HookScript("PostClick", Click)
            if key == "scroll" then button:HookScript("OnHide", ScrollHidden) end
        end
        local entry = self.states[button]
        local id = key == "scroll" and Data.comprehendSpellID or key == "intellect" and Data.intellectSpellID
            or self.armorLeft
        entry.texture = Icon(id) or (key == "scroll" and Data.comprehendIcon)
        local enabled = YAB.ClassTools:IsButtonEnabled("mageTools", key, config)
        entry.timerWanted = key ~= "scroll" and enabled and not record.classBarEditing
        if not entry.timerWanted then self:ReleaseBuffTimer(entry) end
        factory:ConfigureMageTool(button, key, config, self.inventory, record.classBarEditing)
        manager.buttonConfigSnapshots[button] = record.configSnapshot
        if enabled then
            record.buttons[#record.buttons + 1] = button; button:Show()
        else button:Hide() end
    end
    self.auraNames = {}
    for _, id in ipairs({ Data.intellectSpellID, Data.brillianceSpellID }) do
        local name = Name(id); if name then self.auraNames[name] = "intellect" end
    end
    for _, id in pairs(Data.armorSpells) do local name = Name(id); if name then self.auraNames[name] = "armor" end end
    self:BuildChoices(record)
    self.preparedInventory = self.inventory
    if YAB.UtilityTools then YAB.UtilityTools:Build(record, config, true) end
    record.configSnapshot.buttons = math.max(#record.buttons, 1)
    record.classToolPrepared = YAB.ClassTools and YAB.ClassTools.GetLayoutButtons ~= nil
    manager:ApplyLayout(record, config, YAB:GetDB())
    if YAB.UtilityTools then YAB.UtilityTools:Layout(record) end
    self:PrepareBuffTimers(record)
    self:PrepareMissingGlows(record, config)
    LayoutScrollChoices(self, record.configSnapshot)
end

function Mage:BuildChoices(record, partial)
    local factory, manager = YAB.SecureFactory, YAB.BarManager
    local previous = partial and self.panel.choiceCount or 0
    local count = 0
    for _, itemID in ipairs(self.inventory.decoded) do
        if partial or HasItemSpell(itemID) then
            count = count + 1
            local button = self.choices[count]
            if not button then
                button = factory:CreateMageScrollChoice(self.panel, count)
                self.choices[count], self.states[button] = button, { visual = {}, cooldown = {} }
                button:SetScript("OnEnter", Enter); button:SetScript("OnLeave", Leave)
            end
            if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
            if not partial or count > previous or self.states[button].itemID ~= itemID then
                local typed = factory:SetSecureAttribute(button, "type", not record.classBarEditing and "item" or nil)
                local bound = factory:SetSecureAttribute(button, "item", "item:" .. itemID)
                if partial and not (typed and bound) then return false end
                self.states[button].itemID = itemID
            end
            if not partial or count > previous then
                manager.buttonConfigSnapshots[button] = record.configSnapshot
                button:SetSize(record.configSnapshot.size, record.configSnapshot.size)
                YAB.Skins:ApplyButton(button, YAB.Skins:Normalize("default"), { size = record.configSnapshot.size, snapshot = record.configSnapshot })
                button:Show()
            end
        elseif Item.RequestLoadDataByID then Item.RequestLoadDataByID(itemID) end
    end
    record.classButtons[1] = self.panel
    for index = previous, count + 1, -1 do table.remove(record.classButtons, index + 1) end
    for index = previous + 1, count do table.insert(record.classButtons, index + 1, self.choices[index]) end
    self.panel.choiceCount = count
    self.choicesDirty = count > 0
    if not partial or previous ~= count then
        local ok = factory:SetSecureAttribute(self.pool.scroll, "scroll-count", record.classBarEditing and 0 or count)
        if partial and not ok then return false end
    end
    for index = count + 1, partial and previous or #self.choices do
        local button = self.choices[index]
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        if button:IsShown() then
            button:Hide()
            factory:SetSecureAttribute(button, "type", nil)
            factory:SetSecureAttribute(button, "item", nil)
        end
        manager.buttonConfigSnapshots[button], manager.mouseoverRecords[button] = nil, nil
    end
    return true
end

function Mage:Refresh(record, usableOnly)
    -- The scroll host reflects only the prepared inventory. Its open item
    -- choices and owned tooltips still consume live usability changes.
    local reuseScroll = usableOnly and not self.inventoryDirty and not self.bagDirty
        and not self.choicesDirty and self.inventory and self.inventory.available
    local inventory = self.inventory or { eligible = 0, decoded = {} }
    if self.inventoryDirty then self:ReadInventory(); inventory = self.inventory; self.inventoryDirty = nil end
    local refreshAuras = self.auraDirty
    if refreshAuras then
        local auras, unavailable
        if Unit.ReadHelpfulTimersByName then
            auras, unavailable = Unit.ReadHelpfulTimersByName("player", self.auraNames or {})
        end
        self.aurasReady = type(auras) == "table"
        self.auras = self.auras or {}
        self.auraUnavailable = unavailable
        for _, key in ipairs(TIMER_KEYS) do
            if self.aurasReady and (auras[key] or not (unavailable and unavailable[key])) then
                self.auras[key] = auras[key]
            end
        end
        self.auraDirty = nil
    end
    for _, button in ipairs(record.buttons) do
        local entry = self.states[button]
        -- Intellect and armor only render aura state. Bag and cooldown bursts
        -- still update the scroll, its open choices and any owned tooltip.
        if entry and not refreshAuras and (entry.key ~= "scroll" or reuseScroll) and entry.visual.hasAction then
            if GameTooltip:IsOwned(button) then self:ShowTooltip(button) end
        elseif entry then
        local state, key = entry.visual, entry.key
        local aura = self.auras and self.auras[key]
        local known = self.aurasReady == true and not (self.auraUnavailable and self.auraUnavailable[key])
        state.missingBuff = key ~= "scroll" and known and aura == nil
        -- The native colour layer follows restricted presence without exposing
        -- it to Lua. Its ordinary fallback must stay grey even in combat.
        state.auraIconOverlay = entry.auraDisplay ~= nil and entry.timerStyle ~= nil and entry.timerStyle.iconLevel ~= nil
        state.hasAction, state.texture = true, aura and aura.icon or entry.texture
        state.usable = key ~= "scroll" or inventory.eligible > 0 or #inventory.decoded > 0
        state.count = key == "scroll" and inventory.eligible or nil
        state.countText = key == "scroll" and tostring(inventory.eligible) or ""
        state.cooldownIsStatus = key ~= "scroll"
        if entry.auraDisplay then
            state.cooldownEnable, state.cooldownDuration, state.cooldownStart = false, 0, 0
            state.cooldownDurationObject = nil
        elseif refreshAuras and key ~= "scroll" then
            local durationObject = aura and Unit.GetAuraDurationObject
                and Unit.GetAuraDurationObject("player", aura.auraInstanceID)
            if durationObject then
                state.cooldownDurationObject, state.cooldownEnable = durationObject, true
                state.cooldownDuration = aura.duration
                state.cooldownStart = aura.duration and aura.expirationTime and aura.expirationTime - aura.duration or nil
            elseif aura and aura.duration and aura.expirationTime then
                state.cooldownEnable = aura.duration > 0
                state.cooldownDuration = aura.duration
                state.cooldownStart = aura.expirationTime - aura.duration
            elseif known and not aura then
                state.cooldownEnable, state.cooldownDuration, state.cooldownStart = false, 0, 0
            end
        end
        YAB.Visuals:UpdateButton(button, state, "full")
        if state.cooldownDurationObject then
            state.cooldownDurationObject, state.cooldownDuration, state.cooldownStart = nil, nil, nil
        end
        self:SetMissingGlow(entry, state.missingBuff)
        if GameTooltip:IsOwned(button) then self:ShowTooltip(button) end
        end
    end
    if (self.panel.choiceCount or 0) > 0 and (self.choicesDirty or self.panel:IsShown()) then self:RefreshChoices() end
end

-- Always read live counts and cooldowns on open, including while secure item
-- bindings are frozen in combat. Only the existing visual regions are updated.
function Mage:RefreshChoices()
    self.choicesDirty = nil
    for index = 1, self.panel.choiceCount or 0 do
        local button = self.choices[index]
        local entry = self.states[button]
        local state = entry.visual
        local cooldown = Item.ReadItemCooldown(entry.itemID, entry.cooldown)
        state.hasAction, state.texture = true, cooldown and cooldown.icon or Item.GetIcon(entry.itemID)
        state.usable = Security.SafeBoolean(Item.IsUsable(entry.itemID)) == true
        state.count = Number(Item.GetCount(entry.itemID, false, false, false, false))
        state.countText = state.count and state.count > 1 and tostring(state.count) or ""
        state.cooldownStart, state.cooldownDuration = cooldown and cooldown.startTime or 0, cooldown and cooldown.duration or 0
        state.cooldownEnable = cooldown and cooldown.isEnabled == true or false
        YAB.Visuals:UpdateButton(button, state, "full")
    end
end

function Mage:OnEvent(event, ...)
    if YAB.ClassBars.mageCastEvents[event] then self:OnComprehensionCast(event, ...); return end
    local itemID = ...
    if event == "PLAYER_ENTERING_WORLD" then self:ClearComprehension() end
    if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD"
        or self.tooltipBuffRanksIncomplete and (event == "ADDON_RESTRICTION_STATE_CHANGED" or event == "PLAYER_REGEN_ENABLED") then
        self.tooltipBuffRanks, self.tooltipBuffRanksIncomplete = nil, nil
    end
    if event == "BAG_UPDATE_DELAYED" then
        self.inventoryDirty, self.bagDirty = true, true
        return
    end
    if event == "GET_ITEM_INFO_RECEIVED" then
        itemID = Number(itemID)
        if not Data.decoded[itemID] then
            if itemID == Data.powderItemID then self.powder = Number(Item.GetCount(Data.powderItemID, false, false, false, false)) end
            return
        end
        if Security.SafeBoolean((select(2, ...))) and HasItemSpell(itemID) then
            -- Retry receipts and reconcile the current bag, even if this reply
            -- arrived after the scroll was consumed or moved.
            self.inventoryDirty, self.bagDirty, self.choicesDirty = true, true, true
            return
        end
    end
    if event == "UNIT_AURA" or event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD"
        or event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then self.auraDirty = true end
    if event == "SKILL_LINES_CHANGED" or event == "GET_ITEM_INFO_RECEIVED"
        or event == "SPELLS_CHANGED" or event == "PLAYER_LEVEL_UP" or event == "PLAYER_ENTERING_WORLD" then
        self.inventoryDirty = true
        YAB.ClassBars.configDirty.mageTools = true
    end
end

function Mage:Stop()
    if YAB.UtilityTools then YAB.UtilityTools:Stop("mageTools") end
    self:ClearComprehension()
    for _, entry in pairs(self.states) do self:SetMissingGlow(entry, false) end
    if self.panel then
        self.panel:Hide()
        YAB.BarManager.mouseoverRecords[self.panel] = nil
    end
    for button in pairs(self.states) do
        self:ReleaseBuffTimer(self.states[button])
        self.states[button].timerWanted = nil
        YAB.SecureFactory:ClearMageTool(button)
        if YAB.ClassTools and YAB.ClassTools.ReleaseButton then YAB.ClassTools:ReleaseButton(button) end
        button:Hide(); YAB.Visuals:ReleaseButton(button)
        YAB.BarManager.buttonConfigSnapshots[button], YAB.BarManager.mouseoverRecords[button] = nil, nil
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end
    self.inventory, self.auras, self.powder, self.auraNames = nil, nil, nil, nil
    self.preparedInventory, self.bagDirty, self.choicesDirty, self.lastBagAction = nil, nil, nil, nil
    self.tooltipBuffRanks, self.tooltipBuffRanksIncomplete = nil, nil
    self.aurasReady, self.auraUnavailable, self.armorLeft, self.armorRight = nil, nil, nil, nil
    self.inventoryDirty, self.auraDirty = true, true
    self.nativeTimersReady = nil
end
