local _, OSG = ...
local adapter = {}
OSG.adapters.YUI = adapter

local UTILITY = {
  NameplateOutline = { field = "nameplateOutline", default = true, runtime = "UtilityToolsNameplateOutline" },
  FriendlyNameplates = { field = "syncFriendlyNameplates", default = false, runtime = "UtilityToolsNameplates" },
}

-- Forever uses configuration-specialization IDs, not retail spec IDs. Class resources
-- (mana, rage, energy, combo points, Maelstrom Weapon) are YHUD's and never written here.
local CLASS_SPECS = {
  WARRIOR = { 11650, 11657, 11670 }, PALADIN = { 11486, 11541, 11559 }, HUNTER = { 11372, 11371, 11370 },
  ROGUE = { 11580, 11573, 11572 }, PRIEST = { 11608, 11615, 11622 }, SHAMAN = { 11326, 11363, 11362 },
  MAGE = { 11582, 11594, 11601 }, WARLOCK = { 11629, 11636, 11637 }, DRUID = { 11328, 11347, 11340 },
}
local FORMS = { "caster", "moonkin", "cat", "bear", "travel" }
local pendingRefresh = {}
-- MapUtils owns flight points and zone crossings; YUI's other map markers stay on.
local MARKERS = { FlightMarkers = "travel.flight", CrossingMarkers = "travel.crossing" }
local DISENCHANT_CONFIG, DISENCHANT_FIELD = "ProfessionAssistant_Config", "showDisenchantValue"
-- YUI component features guarded through YUI's own switch, which runs their disable callback.
local FEATURES = { AuctionHelper = "auction helper", InteractionGlow = "interaction glow" }
local PLAYER_RESOURCES = { PlayerHealth = { "health" }, PlayerCast = { "cast" } }

local function LiveProfile()
  local yui = _G.YUI
  if not (type(yui) == "table" and type(yui.DB) == "table" and type(yui.DB.GetProfile) == "function") then
    return nil, "YUI database API is unavailable"
  end
  local profile = yui.DB:GetProfile("suite")
  if type(profile) ~= "table" then return nil, "YUI has not finished loading" end
  return profile
end

local function Profiles(live)
  local list, seen = { { name = "active profile", store = live } }, { [live] = true }
  local profiles = type(_G.YUI_DB) == "table" and _G.YUI_DB.profiles
  for name, profile in pairs(type(profiles) == "table" and profiles or {}) do
    if type(profile) == "table" and not seen[profile] then
      seen[profile] = true
      list[#list + 1] = { name = tostring(name), store = profile }
    end
  end
  return list
end

local function UtilityState(key)
  local live, problem = LiveProfile()
  if not live then return nil, problem end
  local spec = UTILITY[key]
  local runtime = _G.YUI[spec.runtime]
  if not (type(runtime) == "table" and type(runtime.Disable) == "function") then
    return nil, "YUI nameplate runtime API is unavailable"
  end
  return { spec = spec, runtime = runtime, profiles = Profiles(live) }
end

local function UtilityOn(profile, spec)
  local store = type(profile.Components) == "table" and profile.Components or {}
  local config = type(store.UtilityTools_Config) == "table" and store.UtilityTools_Config or {}
  local value = config[spec.field]
  if value == nil and spec.field == "syncFriendlyNameplates" then value = store.SyncFriendlyNameplates end
  if value == nil then value = spec.default end
  return value == true
end

local function ResourceState()
  local live, problem = LiveProfile()
  if not live then return nil, problem end
  local hud = _G.YUI.YHUD
  if not (type(hud) == "table" and type(hud.GetConfigProfile) == "function"
    and type(hud.OnLifecycleConfigChanged) == "function") then
    return nil, "YHUD configuration/refresh API is unavailable"
  end
  local canonical = hud:GetConfigProfile()
  if not (type(canonical) == "table" and type(canonical.resources) == "table"
    and type(canonical.resources.byGroup) == "table") then
    return nil, "YHUD resource schema is unavailable"
  end
  local configs, castGroups, nativeCast, seen = {}, {}, {}, {}
  local function Visit(node, name)
    if type(node) ~= "table" or seen[node] then return end
    seen[node] = true
    local groups = type(node.groups) == "table" and node.groups.items
    for _, group in pairs(type(groups) == "table" and groups or {}) do
      if type(group) == "table" and group.layout == "resource" and group.contentPolicy == "cast-only" then
        castGroups[#castGroups + 1] = { store = group, name = name }
      end
    end
    if type(node.playerCast) == "table" then
      nativeCast[#nativeCast + 1] = { store = node.playerCast, name = name }
    end
    if type(node.resources) == "table" and type(node.resources.byGroup) == "table" then
      for _, config in pairs(node.resources.byGroup) do
        if type(config) == "table" then configs[#configs + 1] = { store = config, name = name } end
      end
    end
    for _, child in pairs(node) do Visit(child, name) end
  end
  Visit(canonical, "active HUD")
  for _, profile in ipairs(Profiles(live)) do Visit(profile.store, profile.name) end
  return { hud = hud, configs = configs, castGroups = castGroups, nativeCast = nativeCast }
end

-- A context edited in YUI's resource manager reads itemsByContext instead of bySpec.
local function GuardedContextItems(config, key)
  local found, guarded = {}, {}
  for _, resource in ipairs(PLAYER_RESOURCES[key]) do guarded[resource] = true end
  local contexts = type(config.itemsByContext) == "table" and config.itemsByContext or {}
  for _, items in pairs(contexts) do
    for _, item in ipairs(type(items) == "table" and items or {}) do
      if type(item) == "table" and guarded[item.id] and item.enabled == true then found[#found + 1] = item end
    end
  end
  return found
end

-- Player health and cast are opt-in upstream, so only an explicit true counts.
local function ResourceOn(config, key)
  for class, specs in pairs(CLASS_SPECS) do
    local byClass = type(config.bySpec) == "table" and config.bySpec[class]
    for _, spec in ipairs(specs) do
      local selected = type(byClass) == "table" and (byClass[tostring(spec)] or byClass[spec]) or {}
      for _, resource in ipairs(PLAYER_RESOURCES[key]) do
        if type(selected) == "table" and selected[resource] == true then return true end
      end
    end
  end
  local forms = type(config.formOverrides) == "table" and config.formOverrides.DRUID or {}
  for _, spec in ipairs(CLASS_SPECS.DRUID) do
    local overrides = type(forms) == "table" and (forms[tostring(spec)] or forms[spec]) or {}
    for _, form in ipairs(FORMS) do
      local override = type(overrides) == "table" and overrides[form]
      local enabled = type(override) == "table" and override.enabled or {}
      for _, resource in ipairs(PLAYER_RESOURCES[key]) do
        if type(enabled) == "table" and enabled[resource] == true then return true end
      end
    end
  end
  return #GuardedContextItems(config, key) > 0
end

local function Ensure(parent, key)
  if type(parent[key]) ~= "table" then parent[key] = {} end
  return parent[key]
end

local function DisableResources(config, resourceKey)
  local bySpec = Ensure(config, "bySpec")
  for class, specs in pairs(CLASS_SPECS) do
    local byClass = Ensure(bySpec, class)
    for _, spec in ipairs(specs) do
      local key = tostring(spec)
      if byClass[key] == nil and type(byClass[spec]) == "table" then byClass[key] = byClass[spec] end
      local selected = Ensure(byClass, key)
      for _, resource in ipairs(PLAYER_RESOURCES[resourceKey]) do selected[resource] = false end
    end
  end
  local forms = Ensure(Ensure(config, "formOverrides"), "DRUID")
  for _, spec in ipairs(CLASS_SPECS.DRUID) do
    local key = tostring(spec)
    if forms[key] == nil and type(forms[spec]) == "table" then forms[key] = forms[spec] end
    local overrides = Ensure(forms, key)
    for _, form in ipairs(FORMS) do
      local enabled = Ensure(Ensure(overrides, form), "enabled")
      for _, resource in ipairs(PLAYER_RESOURCES[resourceKey]) do enabled[resource] = false end
    end
  end
  for _, item in ipairs(GuardedContextItems(config, resourceKey)) do item.enabled = false end
end

local function ChatState()
  local live, problem = LiveProfile()
  if not live then return nil, problem end
  local chat = _G.YUI.YChat
  if not (type(chat) == "table" and type(chat.GetMessageFilter) == "function"
    and type(chat.SetMessageFilterEnabled) == "function") then
    return nil, "YChat message filter API is unavailable"
  end
  local active = chat:GetMessageFilter()
  if type(active) ~= "table" then return nil, "YChat has not finished loading" end
  local stored = {}
  for _, profile in ipairs(Profiles(live)) do
    local db = profile.store.YChat
    if type(db) == "table" and db.messageFilter ~= active then
      stored[#stored + 1] = { name = profile.name, db = db }
    end
  end
  return { chat = chat, active = active, stored = stored }
end

-- YChat normalizes a missing filter, or one without enabled == false, to on.
local function StoredChatFilterOn(db)
  return type(db.messageFilter) ~= "table" or db.messageFilter.enabled ~= false
end

local function ReadChatFilter()
  local state, problem = ChatState()
  if not state then return nil, problem end
  if state.active.enabled ~= false then return true end
  for _, profile in ipairs(state.stored) do
    if StoredChatFilterOn(profile.db) then return true end
  end
  return false
end

local function RevertChatFilter()
  local state, problem = ChatState()
  if not state then return false, problem end
  local names = {}
  for _, profile in ipairs(state.stored) do
    if StoredChatFilterOn(profile.db) then
      if type(profile.db.messageFilter) ~= "table" then profile.db.messageFilter = {} end
      profile.db.messageFilter.enabled = false
      if profile.name ~= "active profile" then names[#names + 1] = profile.name end
    end
  end
  if state.active.enabled ~= false then
    local done, reason = state.chat:SetMessageFilterEnabled(false)
    if not done then return false, "YChat refresh failed: " .. tostring(reason) end
  end
  table.sort(names)
  return true, false, names
end

local function MarkerState()
  local live, problem = LiveProfile()
  if not live then return nil, problem end
  local markers = type(_G.YUI.YMap) == "table" and _G.YUI.YMap.Markers
  if not (type(markers) == "table" and type(markers.GetConfig) == "function") then
    return nil, "YUI map marker API is unavailable"
  end
  local active = markers:GetConfig()
  if not (type(active) == "table" and type(active.serviceFilters) == "table") then
    return nil, "YUI map marker schema is unavailable"
  end
  local stored = {}
  for _, profile in ipairs(Profiles(live)) do
    local config = type(profile.store.YMap) == "table" and profile.store.YMap.markers
    if type(config) == "table" and config ~= active then
      stored[#stored + 1] = { name = profile.name, config = config }
    end
  end
  return { active = active, stored = stored }
end

local function MarkerOn(config, marker)
  return type(config.serviceFilters) ~= "table" or config.serviceFilters[marker] ~= false
end

local function ReadMarkers(key)
  local state, problem = MarkerState()
  if not state then return nil, problem end
  if MarkerOn(state.active, MARKERS[key]) then return true end
  for _, profile in ipairs(state.stored) do
    if MarkerOn(profile.config, MARKERS[key]) then return true end
  end
  return false
end

-- YUI's marker provider rereads the filters each time the map opens or changes.
local function RevertMarkers(key)
  local state, problem = MarkerState()
  if not state then return false, problem end
  local marker, names = MARKERS[key], {}
  state.active.serviceFilters[marker] = false
  for _, profile in ipairs(state.stored) do
    if MarkerOn(profile.config, marker) then
      Ensure(profile.config, "serviceFilters")[marker] = false
      if profile.name ~= "active profile" then names[#names + 1] = profile.name end
    end
  end
  table.sort(names)
  return true, false, names
end

local function DisenchantState()
  local yui = _G.YUI
  local components = type(yui) == "table" and yui.Components
  local feature = type(components) == "table" and type(components.features) == "table"
    and components.features.ProfessionAssistant
  local tooltip = type(yui) == "table" and yui.ProfessionAssistantTooltip
  if not (type(feature) == "table" and type(components.GetStore) == "function" and type(tooltip) == "table"
    and type(tooltip.GetStats) == "function" and type(tooltip.Configure) == "function") then
    return nil, "YUI disenchant value API is unavailable"
  end
  local active = components:GetStore(feature.product)
  if type(active) ~= "table" then return nil, "YUI has not finished loading" end
  local stores, seen = { { name = "active profile", store = active } }, { [active] = true }
  local profiles = type(_G.YUI_DB) == "table" and _G.YUI_DB.profiles
  for name, profile in pairs(type(profiles) == "table" and profiles or {}) do
    local store = type(profile) == "table" and profile.Components
    if type(store) == "table" and not seen[store] then
      seen[store] = true
      stores[#stores + 1] = { name = tostring(name), store = store }
    end
  end
  return { tooltip = tooltip, stores = stores }
end

-- ProfessionAssistant_Config fills showDisenchantValue = true while it is unset.
local function DisenchantOn(store)
  local config = store[DISENCHANT_CONFIG]
  return type(config) ~= "table" or config[DISENCHANT_FIELD] ~= false
end

local function PricesShown(tooltip)
  local stats = tooltip.GetStats()
  return type(stats) == "table" and stats.prices == true, stats
end

local function ReadDisenchant()
  local state, problem = DisenchantState()
  if not state then return nil, problem end
  if PricesShown(state.tooltip) then return true end
  for _, entry in ipairs(state.stores) do
    if DisenchantOn(entry.store) then return true end
  end
  return false
end

-- Configure with prices off drops the value line and YUI's wrapper around Auctionator's tooltip
-- at once; the Enchanting material breakdown keeps its own state.
local function RevertDisenchant()
  local state, problem = DisenchantState()
  if not state then return false, problem end
  local names = {}
  for _, entry in ipairs(state.stores) do
    if DisenchantOn(entry.store) then
      Ensure(entry.store, DISENCHANT_CONFIG)[DISENCHANT_FIELD] = false
      if entry.name ~= "active profile" then names[#names + 1] = entry.name end
    end
  end
  local shown, stats = PricesShown(state.tooltip)
  if shown then state.tooltip.Configure(true, false, stats.details == true) end
  table.sort(names)
  return true, false, names
end

local function RevealState()
  local live, problem = LiveProfile()
  if not live then return nil, problem end
  local map = _G.YUI.YMap
  local runtime = type(map) == "table" and map.MapReveal
  if not (type(runtime) == "table" and type(runtime.Disable) == "function"
    and type(map.GetDB) == "function") then
    return nil, "YUI map reveal API is unavailable"
  end
  local db = map:GetDB()
  local active = type(db) == "table" and type(db.worldMap) == "table" and db.worldMap.reveal
  if type(active) ~= "table" then return nil, "YUI map reveal schema is unavailable" end
  local stored = {}
  for _, profile in ipairs(Profiles(live)) do
    local worldMap = type(profile.store.YMap) == "table" and profile.store.YMap.worldMap
    if type(worldMap) == "table" and worldMap.reveal ~= active then
      stored[#stored + 1] = { name = profile.name, worldMap = worldMap }
    end
  end
  return { runtime = runtime, active = active, stored = stored }
end

-- YMap normalizes a missing reveal table, or one without enabled == false, to on.
local function StoredRevealOn(worldMap)
  return type(worldMap.reveal) ~= "table" or worldMap.reveal.enabled ~= false
end

local function ReadMapReveal()
  local state, problem = RevealState()
  if not state then return nil, problem end
  if state.active.enabled ~= false then return true end
  for _, profile in ipairs(state.stored) do
    if StoredRevealOn(profile.worldMap) then return true end
  end
  return false
end

local function RevertMapReveal()
  local state, problem = RevealState()
  if not state then return false, problem end
  local names = {}
  state.active.enabled = false
  for _, profile in ipairs(state.stored) do
    if StoredRevealOn(profile.worldMap) then
      Ensure(profile.worldMap, "reveal").enabled = false
      if profile.name ~= "active profile" then names[#names + 1] = profile.name end
    end
  end
  state.runtime:Disable()
  table.sort(names)
  return true, false, names
end

local function FeatureState(key)
  local components = type(_G.YUI) == "table" and _G.YUI.Components
  local features = type(components) == "table" and components.features
  local feature = type(features) == "table" and features[key]
  if not (type(feature) == "table" and type(components.SetFeatureEnabled) == "function"
    and type(components.GetStore) == "function") then
    return nil, "YUI " .. FEATURES[key] .. " API is unavailable"
  end
  local active = components:GetStore(feature.product)
  if type(active) ~= "table" then return nil, "YUI has not finished loading" end
  local stored = {}
  local profiles = type(_G.YUI_DB) == "table" and _G.YUI_DB.profiles
  for name, profile in pairs(type(profiles) == "table" and profiles or {}) do
    local store = type(profile) == "table" and profile.Components
    if type(store) == "table" and store ~= active then
      stored[#stored + 1] = { name = tostring(name), store = store }
    end
  end
  return { components = components, feature = feature, active = active, stored = stored }
end

-- YUI's Components store leaves a feature unset until it initializes, then uses its default.
local function FeatureOn(store, feature, key)
  local value = store[key]
  if value == nil then return feature.default == true end
  return value == true
end

local function ReadFeature(key)
  local state, problem = FeatureState(key)
  if not state then return nil, problem end
  local running = type(state.components.initializedFeatureStates) == "table"
    and state.components.initializedFeatureStates[key] == true
  if running or FeatureOn(state.active, state.feature, key) then return true end
  for _, profile in ipairs(state.stored) do
    if FeatureOn(profile.store, state.feature, key) then return true end
  end
  return false
end

-- SetFeatureEnabled runs the feature's own callback, so the auction panel or glow goes at once.
local function RevertFeature(key)
  local state, problem = FeatureState(key)
  if not state then return false, problem end
  local names = {}
  for _, profile in ipairs(state.stored) do
    if FeatureOn(profile.store, state.feature, key) then
      profile.store[key] = false
      names[#names + 1] = profile.name
    end
  end
  state.components:SetFeatureEnabled(key, false)
  table.sort(names)
  return true, false, names
end

local function CleanupState()
  local live, problem = LiveProfile()
  if not live then return nil, problem end
  local bags = _G.YUI.YBags
  if not (type(bags) == "table" and type(bags.SetQuestCleanupEnabled) == "function"
    and type(bags.GetConfig) == "function") then
    return nil, "YUI Bags quest cleanup API is unavailable"
  end
  local active = bags:GetConfig()
  if type(active) ~= "table" then return nil, "YUI Bags has not finished loading" end
  local stored = {}
  for _, profile in ipairs(Profiles(live)) do
    local db = profile.store.YBags
    if type(db) == "table" and db ~= active then stored[#stored + 1] = { name = profile.name, db = db } end
  end
  return { bags = bags, active = active, stored = stored }
end

-- YUI Bags normalizes a missing value to on (Forever only, where the cleanup exists).
local function CleanupOn(db)
  return db.questCleanupEnabled ~= false
end

local function ReadCleanup()
  local state, problem = CleanupState()
  if not state then return nil, problem end
  local running = type(state.bags.QuestCleanup) == "table" and state.bags.QuestCleanup.enabled == true
  if running or CleanupOn(state.active) then return true end
  for _, profile in ipairs(state.stored) do
    if CleanupOn(profile.db) then return true end
  end
  return false
end

-- SetQuestCleanupEnabled stops the cleanup and refreshes the open bag window at once.
local function RevertCleanup()
  local state, problem = CleanupState()
  if not state then return false, problem end
  local names = {}
  for _, profile in ipairs(state.stored) do
    if CleanupOn(profile.db) then
      profile.db.questCleanupEnabled = false
      if profile.name ~= "active profile" then names[#names + 1] = profile.name end
    end
  end
  if CleanupOn(state.active) then state.bags:SetQuestCleanupEnabled(false) end
  table.sort(names)
  return true, false, names
end

function adapter.Knows(key)
  return UTILITY[key] ~= nil or PLAYER_RESOURCES[key] ~= nil
    or key == "ChatKeywordFilter" or MARKERS[key] ~= nil or key == "MapReveal"
    or key == "QuestCleanup" or key == "DisenchantValue" or FEATURES[key] ~= nil
end

function adapter.Read(key)
  if FEATURES[key] then return ReadFeature(key) end
  if key == "QuestCleanup" then return ReadCleanup() end
  if key == "ChatKeywordFilter" then return ReadChatFilter() end
  if MARKERS[key] then return ReadMarkers(key) end
  if key == "MapReveal" then return ReadMapReveal() end
  if key == "DisenchantValue" then return ReadDisenchant() end
  if PLAYER_RESOURCES[key] then
    local state, problem = ResourceState()
    if not state then return nil, problem end
    if pendingRefresh[key] then return true end
    for _, config in ipairs(state.configs) do if ResourceOn(config.store, key) then return true end end
    if key == "PlayerCast" then
      for _, group in ipairs(state.castGroups) do if group.store.enabled ~= false then return true end end
      for _, config in ipairs(state.nativeCast) do if config.store.hideNative == true then return true end end
    end
    return false
  end
  local state, problem = UtilityState(key)
  if not state then return nil, problem end
  if state.runtime.enabled then return true end
  for _, profile in ipairs(state.profiles) do
    if UtilityOn(profile.store, state.spec) then return true end
  end
  return false
end

function adapter.Revert(key)
  if FEATURES[key] then return RevertFeature(key) end
  if key == "QuestCleanup" then return RevertCleanup() end
  if key == "ChatKeywordFilter" then return RevertChatFilter() end
  if MARKERS[key] then return RevertMarkers(key) end
  if key == "MapReveal" then return RevertMapReveal() end
  if key == "DisenchantValue" then return RevertDisenchant() end
  if PLAYER_RESOURCES[key] then
    local state, problem = ResourceState()
    if not state then return false, problem end
    local changed = {}
    for _, config in ipairs(state.configs) do
      if ResourceOn(config.store, key) then
        DisableResources(config.store, key)
        changed[config.name] = true
      end
    end
    if key == "PlayerCast" then
      for _, group in ipairs(state.castGroups) do
        if group.store.enabled ~= false then
          group.store.enabled = false
          changed[group.name] = true
        end
      end
      for _, config in ipairs(state.nativeCast) do
        if config.store.hideNative == true then
          config.store.hideNative = false
          changed[config.name] = true
        end
      end
    end
    pendingRefresh[key] = true
    local ok, result, reason = pcall(state.hud.OnLifecycleConfigChanged, state.hud)
    if not ok or result == false or (result == nil and reason ~= nil) then
      return false, "YHUD refresh failed: " .. tostring(ok and reason or result)
    end
    pendingRefresh[key] = nil
    local names = {}
    for name in pairs(changed) do if name ~= "active HUD" then names[#names + 1] = name end end
    table.sort(names)
    return true, false, names
  end
  local state, problem = UtilityState(key)
  if not state then return false, problem end
  local names = {}
  for _, profile in ipairs(state.profiles) do
    if UtilityOn(profile.store, state.spec) then
      local store = Ensure(profile.store, "Components")
      Ensure(store, "UtilityTools_Config")[state.spec.field] = false
      if key == "FriendlyNameplates" then store.SyncFriendlyNameplates = nil end
      if profile.name ~= "active profile" then names[#names + 1] = profile.name end
    end
  end
  state.runtime:Disable()
  table.sort(names)
  return true, false, names
end

function adapter.Watch(onChange)
  local hud = _G.YUI and _G.YUI.YHUD
  if hud and type(hud.OnLifecycleConfigChanged) == "function" then
    hooksecurefunc(hud, "OnLifecycleConfigChanged", onChange)
  end
  local chat = _G.YUI and _G.YUI.YChat
  if chat and type(chat.SetMessageFilterEnabled) == "function" then
    hooksecurefunc(chat, "SetMessageFilterEnabled", onChange)
  end
  local components = _G.YUI and _G.YUI.Components
  if components and type(components.SetFeatureEnabled) == "function" then
    hooksecurefunc(components, "SetFeatureEnabled", onChange)
  end
  local bags = _G.YUI and _G.YUI.YBags
  if bags and type(bags.SetQuestCleanupEnabled) == "function" then
    hooksecurefunc(bags, "SetQuestCleanupEnabled", onChange)
  end
  local tooltip = _G.YUI and _G.YUI.ProfessionAssistantTooltip
  if type(tooltip) == "table" and type(tooltip.Configure) == "function" then
    hooksecurefunc(tooltip, "Configure", onChange)
  end
end
