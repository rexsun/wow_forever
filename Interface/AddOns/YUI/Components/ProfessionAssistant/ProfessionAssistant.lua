local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end
local Components, Event = YUI.Components, YUI.Event
local API, M, View = YUI.API.ProfessionAssistant, YUI.ProfessionAssistantModel, YUI.ProfessionAssistantView
local BagEntry = YUI.ProfessionAssistantBagEntry
local Cooldowns = YUI.ProfessionAssistantCooldowns
local Tooltip, Value = YUI.ProfessionAssistantTooltip, YUI.ProfessionAssistantDisenchantValue
local L = YUI.Locale:Get("ProfessionAssistant")
local PRODUCT = YUI:GetAddonProductId(ADDON_NAME, "suite") or "suite"
local KEY, MODULE = "ProfessionAssistant", "component.professionassistant"
local DEFAULTS = { themeStyle = "auto", bagnonEntry = true, showDisenchantValue = true,
    resultAnimation = true, resultSound = true, cooldownRecipes = {} }
local function GetConfig()
    return Components:EnsureConfig("ProfessionAssistant_Config", DEFAULTS, PRODUCT)
end
local function ThemeStyle()
    local config = GetConfig()
    local style = config.themeStyle
    return (style == "native" or style == "dark") and style or "auto"
end
local owner, cleanupOwner = {}, {}
local active, batch, driver = false, false, false
local state, items, byGUID, filtered, protectedItems = M.New(), {}, {}, {}, {}
local view, pending, timeout, attempt, newResult
local previewItems, savedState
local entries, bagHooks = {}, setmetatable({}, { __mode = "k" })
local eventCount, refreshCount, listeners = 0, 0, 0
local Refresh, Schedule, Open, Close, AttachBags, Render, AddPreviewItems

local function UpdateTooltip()
    Tooltip.Configure(active, GetConfig().showDisenchantValue, active and API.HasEnchanting())
end

local function Message(key)
    if UIErrorsFrame then UIErrorsFrame:AddMessage(L[key], 1, .82, 0) end
end
local function CancelTimer(which)
    if which then which:Cancel() end
end
local function EndAttempt(consumed)
    CancelTimer(timeout); timeout = nil
    if attempt and attempt.succeeded and (consumed or not API.Exists(attempt.guid)) then
        local loot = attempt.loot
        local lootValue, estimate
        if attempt.lootComplete then lootValue, estimate = Value.GetLootTotal(loot, attempt.item) end
        local completed, index = M.Complete(state, attempt.guid, loot, lootValue, estimate)
        if batch and completed and state.slots[index].comparison then newResult = index end
    end
    attempt = nil
end
Close = function()
    batch = false
    CancelTimer(pending); pending = nil
    EndAttempt()
    newResult = nil
    if view then
        view.feedback:Stop()
        if view.confirm then view.confirm:Hide() end
    end
    if savedState then state = savedState end
    previewItems, savedState = nil, nil
    GameTooltip:Hide()
    if view and not API.InCombat() then
        view.left:Hide(); view.right:Hide(); view.root:Hide()
        if driver then UnregisterStateDriver(view.root, "combat"); driver = false end
    end
end

local function BeforeCast(host, entry)
    if API.InCombat() then return end
    host:SetAttribute("type1", nil)
    host:SetAttribute("target-bag", nil)
    host:SetAttribute("target-slot", nil)
    local item = entry and entry.item
    if not active or not API.Known() or attempt or not item or item.preview or previewItems
        or M.IsProtected(state, item) then return end
    if GetNumLootItems() > 0 or UnitCastingInfo("player") or UnitChannelInfo("player") then return end
    local live = API.Read(item.bag, item.slot)
    if not live or live.guid ~= item.guid or M.IsProtected(state, live) then Schedule(); Message("changed"); return end
    if not M.Approved(live, entry.approved) then
        Schedule()
        return
    end
    host:SetAttribute("spell1", API.spellID)
    host:SetAttribute("target-bag", live.bag)
    host:SetAttribute("target-slot", live.slot)
    host:SetAttribute("type1", "spell")
    CancelTimer(pending); pending = nil
    attempt = { guid = live.guid, item = live }
    -- Only one watchdog during an actual user-initiated cast; no idle polling.
    timeout = C_Timer.NewTimer(15, function()
        timeout = nil
        EndAttempt()
        Schedule()
    end)
end

Render = function()
    if view and batch and not API.InCombat() then
        local index = newResult
        newResult = nil
        View.Render(view, state, state.protectedOnly and protectedItems or filtered, attempt ~= nil, #protectedItems)
        -- 只消费结算后的首次可见刷新。重绘、换皮肤和重新打开不重放。
        local entry = index and state.slots[index]
        if entry and entry.comparison then
            view.feedback:Play(view.queue[index].materials[1], entry.comparison, GetConfig())
        end
    end
end
local function Refilter(resetOffset)
    if resetOffset then view.offset = 0 end
    filtered, protectedItems = M.Filter(state, items)
    Render()
end
local function ToggleProtection(item)
    local live = byGUID[item.guid]
    if not batch or attempt or API.InCombat() or not live then return end
    M.SetProtected(state, live.guid, not M.IsProtected(state, live), live.defaultProtected)
    Refilter()
end
local function ConfirmItem(approved)
    if not approved or not batch or attempt or API.InCombat() or state.protectedOnly then return end
    local live = byGUID[approved.guid]
    if not live or not M.Approved(live, approved) then Message("changed"); return end
    if M.Add(state, live, approved) then Render() end
end
local function ToggleItem(item)
    if not batch or attempt or API.InCombat() then return end
    if state.protectedOnly or M.IsProtected(state, item) then return end
    local index = M.Contains(state, item.guid)
    if index then state.slots[index] = nil; Render(); return end
    local live = byGUID[item.guid]
    if not live or M.Capacity(state) == 0 then return end
    if not M.Approved(live) then View.Confirm(view, live, ConfirmItem); return end
    if M.Add(state, live) then Render() end
end
local function EnsureView()
    if view then return end
    view = View.Create({
        theme = ThemeStyle,
        close = Close, render = Render,
        preview = function() AddPreviewItems() end,
        getQuality = function() return state.qualityLimit end,
        quality = function(value) state.qualityLimit = value; Refilter(true) end,
        getMaxLevel = function() return state.maxLevel end,
        getLevels = function() return state.levels end,
        level = function(value) state.maxLevel = value; Refilter(true) end,
        remove = function(index)
            if attempt or API.InCombat() then return end
            if state.slots[index] and not state.slots[index].done then state.slots[index] = nil; Render() end
        end,
        add = ToggleItem,
        protect = ToggleProtection,
        showProtected = function()
            if attempt or API.InCombat() then return end
            state.protectedOnly = not state.protectedOnly
            view.offset = 0
            Render()
        end,
        clear = function()
            if attempt or API.InCombat() then return end
            M.Clear(state)
            Render()
        end,
        addBatch = function()
            if attempt or API.InCombat() or state.protectedOnly then return end
            M.Batch(state, filtered, true)
            Render()
        end,
        cast = function(host)
            local entry = batch and M.Next(state)
            BeforeCast(host, entry)
        end,
    })
end
local function EnableDriver()
    EnsureView()
    if not driver then
        RegisterStateDriver(view.root, "combat", "[combat] 1; 0")
        driver = true
    end
end

local function OnBagShow() if active and not API.InCombat() then AttachBags(); Schedule() end end
AttachBags = function()
    if not active or API.InCombat() then return end
    local function Attach(container, showEntry)
        if not container then return end
        if not bagHooks[container] then
            bagHooks[container] = true
            container:HookScript("OnShow", OnBagShow)
        end
        if showEntry and not entries[container] then
            entries[container] = View.Entry(container, { click = function()
                if not active then return end
                if not API.Known() then Message("unknown"); return end
                Open()
            end })
        end
        if entries[container] then
            View.PlaceEntry(entries[container], container)
            entries[container]:SetShown(showEntry and active and API.Known())
        end
    end
    Attach(ContainerFrameCombinedBags, true)
    for i = 1, NUM_CONTAINER_FRAMES or 13 do
        local container = _G["ContainerFrame" .. i]
        Attach(container, container and container.GetBagID and container:GetBagID() == 0)
    end
    if BagEntry then BagEntry:Refresh() end
end

Refresh = function()
    if not active or API.InCombat() then return end
    if not batch then return end
    -- Publish the next bag snapshot after loot and target removal agree.
    if attempt then
        if not attempt.lootClosed or API.Exists(attempt.guid) then return end
        EndAttempt(true)
    end
    refreshCount = refreshCount + 1
    if previewItems and YUI.IsDev ~= true then
        state, savedState, previewItems = savedState, nil, nil
    end
    if previewItems then
        items, byGUID = previewItems, {}
        for _, item in ipairs(items) do byGUID[item.guid] = item end
    else
        items, byGUID = API.Scan()
        Value.UpdateVendorHints(items, GetConfig().showDisenchantValue ~= false)
    end
    if M.Reconcile(state, byGUID) then Message("risk.changed") end
    AttachBags()
    Refilter()
end
Schedule = function(event)
    if pending or not active or API.InCombat() or not batch then return end
    if attempt and (not attempt.lootClosed or (event and event ~= "BAG_UPDATE_DELAYED")) then return end
    pending = C_Timer.NewTimer(.05, function() pending = nil; Refresh() end)
end
Open = function()
    if not active then return end
    if API.InCombat() then Message("combat"); return end
    if not API.Known() then Message("unknown"); return end
    EnableDriver()
    if not batch then
        state.protectedOnly = false
        view.offset = 0
    end
    batch = true
    View.Raise(view)
    view.root:Show(); view.left:Show(); view.right:Show()
    Refresh()
end

AddPreviewItems = function()
    if YUI.IsDev ~= true or not active or API.InCombat() or attempt then return end
    Open()
    if not batch then return end
    if not previewItems then
        savedState, previewItems = state, {}
        state = M.New()
        state.preview = true
    end
    local first = #previewItems
    for i = first + 1, first + 10 do
        previewItems[i] = { guid = "Preview-" .. i, preview = true,
            name = string.format(L["dev.item"], i), icon = 132853, quality = 2,
            level = 1 + (i - 1) % math.max(1, UnitLevel("player")), boe = i % 2 == 0 }
    end
    Refresh()
end

local function SettleClosedLoot()
    if not attempt.ownsLoot or not attempt.snapshotClosed or attempt.lootClosed then return end
    attempt.lootClosed = true
    if not API.Exists(attempt.guid) then
        EndAttempt(true)
    else
        -- Container updates may arrive after the loot window closes.
        timeout = C_Timer.NewTimer(5, function() timeout = nil; EndAttempt(); Schedule() end)
    end
    Schedule()
end

local function AcceptLoot()
    if not attempt.ownsLoot and attempt.sources and M.OwnsLoot(attempt, attempt.sources) then
        attempt.loot, attempt.lootComplete, attempt.ownsLoot = attempt.snapshot, attempt.snapshotComplete, true
        CancelTimer(timeout); timeout = nil
        SettleClosedLoot()
    end
end
local function OnEvent(event, ...)
    eventCount = eventCount + 1
    if event == "PLAYER_REGEN_DISABLED" then
        Close()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if view then
            view.left:Hide(); view.right:Hide(); view.root:Hide()
            if driver then UnregisterStateDriver(view.root, "combat"); driver = false end
        end
        AttachBags()
    elseif event == "SKILL_LINES_CHANGED" then
        UpdateTooltip()
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        UpdateTooltip()
        AttachBags()
    elseif event == "ADDON_LOADED" then
        Tooltip.OnAddonLoaded(...)
        AttachBags()
    elseif event == "UNIT_SPELLCAST_START" then
        local unit, castGUID, spell = ...
        if unit == "player" and attempt and spell == API.spellID then attempt.castGUID = castGUID; Render() end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, castGUID, spell = ...
        if unit == "player" and attempt and spell == API.spellID and (not attempt.castGUID or attempt.castGUID == castGUID) then
            attempt.castGUID, attempt.succeeded = castGUID, true
            AcceptLoot()
        end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        local unit, castGUID, spell = ...
        if unit == "player" and attempt and spell == API.spellID and (not attempt.castGUID or attempt.castGUID == castGUID) then
            EndAttempt(); Schedule()
        end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        if attempt and not attempt.ownsLoot then
            local loot, sources, complete = API.Loot()
            -- Keep the earliest matching snapshot; auto-loot may already clear later events.
            if #sources > 0 then
                attempt.snapshot, attempt.sources, attempt.snapshotComplete = loot, sources, complete
                attempt.snapshotClosed = nil
                AcceptLoot()
            end
        end
    elseif event == "LOOT_CLOSED" then
        if attempt and attempt.snapshot then
            attempt.snapshotClosed = true
            SettleClosedLoot()
        end
    else Schedule(event) end
end

local function ReleaseSecure()
    if API.InCombat() then return end
    if BagEntry then BagEntry:Refresh() end
    if view then
        view.root:Hide(); view.left:Hide(); view.right:Hide()
        if driver then UnregisterStateDriver(view.root, "combat"); driver = false end
    end
    for _, entry in pairs(entries) do entry:SetShown(active and API.Known()) end
    Event:OffOwner(cleanupOwner)
end
local function UpdateBagEntry()
    if not BagEntry then return end
    if active and GetConfig().bagnonEntry ~= false then BagEntry:Enable(Open) else BagEntry:Disable() end
end
local function Toggle(enabled)
    Event:OffOwner(owner)
    listeners = 0
    Close()
    active = enabled == true
    if Cooldowns then
        if active then Cooldowns:SetPreferences(GetConfig().cooldownRecipes) end
        Cooldowns:SetEnabled(active)
    end
    UpdateBagEntry()
    UpdateTooltip()
    state = M.New()
    if active then
        local global = YUI.DB:GetGlobal(PRODUCT)
        if type(global) == "table" then
            if type(global.ProfessionAssistantProtectedItems) ~= "table" then global.ProfessionAssistantProtectedItems = {} end
            state.protected = global.ProfessionAssistantProtectedItems
        end
    end
    items, byGUID, filtered, protectedItems = {}, {}, {}, {}
    if not API.InCombat() then
        for _, entry in pairs(entries) do entry:SetShown(active and API.Known()) end
    end
    if not active then
        if API.InCombat() then Event:On("PLAYER_REGEN_ENABLED", ReleaseSecure, cleanupOwner)
        else ReleaseSecure() end
        return
    end
    Event:OffOwner(cleanupOwner)
    local events = { "ADDON_LOADED", "SPELLS_CHANGED", "SKILL_LINES_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "GET_ITEM_INFO_RECEIVED", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED",
        "EQUIPMENT_SETS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP",
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }
    for _, event in ipairs(events) do
        Event:On(event, OnEvent, owner, event:match("^UNIT_") and { unit = "player" } or nil)
        listeners = listeners + 1
    end
    AttachBags()
end

local Feature = { id = KEY, name = L["name"], description = L["description"], default = true,
    tags = { "实用功能" }, order = 308,
    product = PRODUCT, storageKey = KEY, sourceRoot = "Components\\ProfessionAssistant", versions = { "forever" },
    assetFolders = { "Components\\ProfessionAssistant\\Media" },
    modSwitchImage = "modswitch\\professionassistant-bg.png", modSwitchImageCrop = false,
    toolboxManaged = true, settingsMode = "inline",
    callback = function(enabled) if enabled then YUI.Module:Enable(MODULE) else YUI.Module:Disable(MODULE) end end }
-- Optional entry points use the same runtime and learned-spell gates as bag entries.
YUI.ProfessionAssistant = Feature
Feature.Cooldowns = Cooldowns
function Feature:IsAvailable()
    return active and API.Known() == true
end
function Feature:Open()
    if not self:IsAvailable() or API.InCombat() then return false end
    Open()
    return true
end

local function CooldownPreferenceField()
    return {
        type = "specMultiSelect", label = L["cooldowns.preferences"], span = "full",
        panelWidth = 540, specButtonWidth = 230, defaultSelected = false,
        groups = function() return Cooldowns:GetPreferenceGroups() end,
        summaryFormatter = function(selected, total) return L["cooldowns.selection"]:format(selected, total) end,
        get = function() return Cooldowns:GetPreferenceSelection(GetConfig().cooldownRecipes) end,
        set = function(value)
            local config = GetConfig()
            config.cooldownRecipes = Cooldowns:ApplyPreferenceSelection(config.cooldownRecipes, value)
            Cooldowns:SetPreferences(config.cooldownRecipes)
        end,
    }
end

function Feature:OpenCooldownPreferences(anchor, owner)
    local settings = YUI.Settings
    if not Cooldowns or not anchor or API.InCombat()
        or not (settings and type(settings.OpenSpecMultiSelectDropdown) == "function") then return end
    local field = CooldownPreferenceField()
    field.owner = owner
    return settings:OpenSpecMultiSelectDropdown(anchor, field)
end

function Feature:GetOptions()
    local options = {
        { type = "button", label = L["enchanting"], width = 180, onClick = Open },
        { type = "dropdown", label = L["theme"], width = 180, get = ThemeStyle,
            options = { { text = L["theme.auto"], value = "auto" }, { text = L["theme.native"], value = "native" },
                { text = L["theme.dark"], value = "dark" } },
            set = function(value)
                local config = GetConfig()
                config.themeStyle = (value == "native" or value == "dark") and value or "auto"
                if view and not API.InCombat() then View.RefreshAppearance(view) end
            end },
        { type = "checkbox", text = L["bagEntry.enabled"], tooltip = L["bagEntry.tooltip"],
            get = function() return GetConfig().bagnonEntry ~= false end,
            set = function(value)
                GetConfig().bagnonEntry = value == true
                UpdateBagEntry()
            end },
        { type = "checkbox", text = L["tooltip.valueEnabled"], tooltip = L["tooltip.valueSetting"],
            get = function() return GetConfig().showDisenchantValue ~= false end,
            set = function(value)
                GetConfig().showDisenchantValue = value == true
                UpdateTooltip()
                if batch and not previewItems then
                    Value.UpdateVendorHints(items, value == true)
                    Render()
                end
            end },
        { type = "checkbox", text = L["result.animation"], tooltip = L["result.animationHint"],
            get = function() return GetConfig().resultAnimation ~= false end,
            set = function(value)
                GetConfig().resultAnimation = value == true
                if not value and view then view.feedback:StopAnimation() end
            end },
        { type = "checkbox", text = L["result.sound"], tooltip = L["result.soundHint"],
            get = function() return GetConfig().resultSound ~= false end,
            set = function(value)
                GetConfig().resultSound = value == true
                if not value and view then view.feedback:StopSound() end
            end },
    }
    if YUI.IsDev == true then
        table.insert(options, 2, { type = "button", label = L["dev.add"], width = 180, onClick = AddPreviewItems })
    end
    if Cooldowns then
        local fields = {CooldownPreferenceField()}
        options[#options + 1] = {type = "custom", width = 480, fields = fields,
            render = function(parent, x, y, width)
                local _, w, h = YUI.Settings:RenderAlignedFields(parent, {
                    x = x, y = y, width = math.min(width or 480, 480), columns = 1, fields = fields,
                })
                return w, h
            end}
    end
    return options
end
function Feature:GetStats()
    return { active = active, listeners = listeners, timers = (pending and 1 or 0) + (timeout and 1 or 0),
        events = eventCount, refreshes = refreshCount, pending = pending ~= nil, casting = attempt ~= nil,
        resultPlays = view and view.feedback.plays or 0, resultAnimating = view and view.feedback.handle ~= nil or false,
        queueCapacity = 9, inventoryPool = view and 25 or 0, idleTickers = 0, tooltip = Tooltip.GetStats() }
end
YUI.Module:Register({ id = MODULE, owner = owner, product = PRODUCT,
    dependencies = { "core.db", "core.event", "core.locale", "core.api" },
    getEnabled = function() return Components:IsEnabled(KEY) end,
    OnEnable = function() Toggle(true) end,
    OnDisable = function() Toggle(false) end,
    OnProfileChanged = function() Toggle(Components:IsEnabled(KEY)) end })
Components:RegisterFeature(KEY, Feature)
