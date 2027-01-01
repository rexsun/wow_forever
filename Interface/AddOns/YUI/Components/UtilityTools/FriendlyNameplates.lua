local ADDON_NAME, addonTable = ...
local YUI = _G.YUI or addonTable
if not YUI or not YUI.Components then return end
-- 由常用小工具统一管理设置与生命周期。
if not (YUI.IsRetail or YUI.IsForever) then return end

local Feature = {}
local City = {}
YUI.UtilityToolsNameplates = Feature

local API = YUI.API or {}
local System = API.System or {}
local Security = API.Security or {}
local Frame = API.Frame or {}

local FRIENDLY_PLAYERS_CVAR = "nameplateShowFriendlyPlayers"
local FRIENDLY_NPCS_CVAR = "nameplateShowFriendlyNpcs"
local PLATYNATOR_ADDON_NAME = "Platynator"

local FRIENDLY_PET_CVARS = {
    "nameplateShowFriendlyPlayerMinions",
    "nameplateShowFriendlyPlayerPets",
    "nameplateShowFriendlyPlayerGuardians",
    "nameplateShowFriendlyPlayerTotems",
    "nameplateShowFriendlyMinions",
    "nameplateShowFriendlyPets",
    "nameplateShowFriendlyGuardians",
    "nameplateShowFriendlyTotems",
}

local FRIENDLY_PET_CVAR_SET = {}

local CVAR_WRITE_STATE_WRITABLE = "WRITABLE"
local CVAR_WRITE_STATE_SECURE = "SECURE"
local CVAR_WRITE_STATE_READ_ONLY = "READ_ONLY"
local CVAR_WRITE_STATE_MISSING = "MISSING"
local CVAR_WRITE_STATE_UNKNOWN = "UNKNOWN"

for _, cvar in ipairs(FRIENDLY_PET_CVARS) do
    FRIENDLY_PET_CVAR_SET[cvar] = true
end

local function IsPlatynatorLoaded()
    return YUI.IsRetail and System.IsAddOnLoadedSafe and System.IsAddOnLoadedSafe(PLATYNATOR_ADDON_NAME) or false
end

local function IsCVarEnabled(value)
    return value == "1" or value == 1 or value == true
end

local function IsDungeon()
    local kind = System.GetCombatLogContext()
    return kind == "party" or kind == "raid"
end

local function WorldReady()
    return not YUI.Lifecycle or YUI.Lifecycle:IsReady("YUI_WORLD_READY")
end

local function IsInCombat()
    if Security.InCombatLockdown then
        return Security.InCombatLockdown() and true or false
    end

    if InCombatLockdown then
        return InCombatLockdown() and true or false
    end

    return false
end

local function GetCVarWriteState(cvar)
    if System.GetCVarWriteState then
        return System.GetCVarWriteState(cvar)
    end

    if System.GetCVarSafe and System.GetCVarSafe(cvar) ~= nil then
        return CVAR_WRITE_STATE_UNKNOWN
    end

    return CVAR_WRITE_STATE_MISSING
end

local function ApplyCVarValue(cvar, value, inCombat)
    if not System.GetCVarSafe then
        return false
    end

    local current = System.GetCVarSafe(cvar)
    if current == nil then
        return false
    end

    value = tostring(value)
    if tostring(current) == value then
        return false
    end

    local state = GetCVarWriteState(cvar)
    if state == CVAR_WRITE_STATE_READ_ONLY or state == CVAR_WRITE_STATE_MISSING then
        return false
    end
    if state == CVAR_WRITE_STATE_SECURE then
        return inCombat
    end
    if state == CVAR_WRITE_STATE_UNKNOWN and inCombat then
        return true
    end
    if state ~= CVAR_WRITE_STATE_WRITABLE and state ~= CVAR_WRITE_STATE_UNKNOWN then
        return false
    end

    if not System.SetCVarSafe then
        return false
    end

    local ok = System.SetCVarSafe(cvar, value)
    return not ok and inCombat
end

local function SuppressFriendlyPetNameplates(inCombat)
    if not IsPlatynatorLoaded() then
        return false
    end

    local retryAfterCombat = false
    for _, cvar in ipairs(FRIENDLY_PET_CVARS) do
        if ApplyCVarValue(cvar, "0", inCombat) then
            retryAfterCombat = true
        end
    end
    return retryAfterCombat
end

local function SyncFriendlyNameplateCVars()
    local value = System.GetCVarSafe and System.GetCVarSafe(FRIENDLY_PLAYERS_CVAR) or nil
    if value == nil then
        return false
    end

    local inCombat = IsInCombat()
    local retryAfterCombat = ApplyCVarValue(FRIENDLY_NPCS_CVAR, value, inCombat)
    if SuppressFriendlyPetNameplates(inCombat) then
        retryAfterCombat = true
    end

    return retryAfterCombat
end

function Feature:SyncCurrentState()
    if not self.enabled then
        return
    end

    if YUI.IsForever and self:GetPreferences() and IsDungeon() then
        self.syncPending = false
        return
    end
    self.syncPending = SyncFriendlyNameplateCVars()
end

function Feature:OnCVarUpdate(event, cvar, value)
    if cvar == FRIENDLY_PLAYERS_CVAR then
        if YUI.IsForever then
            -- 联动只跟随玩家开关的实际变化，忽略初始化、独立写入及其重复通知。
            local current = System.GetCVarSafe(cvar)
            if current == nil or current == self.lastPlayerValue then return end
            self.lastPlayerValue = current
            if not WorldReady() then return end
        end
        self:SyncCurrentState()
    elseif YUI.IsRetail and FRIENDLY_PET_CVAR_SET[cvar] then
        local current = System.GetCVarSafe and System.GetCVarSafe(cvar) or value
        if IsCVarEnabled(current) then
            self:SyncCurrentState()
        end
    end
end

function Feature:OnPlayerRegenEnabled()
    if not self.enabled or not self.syncPending then
        return
    end

    self.syncPending = false
    self:SyncCurrentState()
end

function Feature:OnForbiddenNamePlateUnitAdded(event, unit)
    if IsPlatynatorLoaded() and Frame.SuppressPlatynatorFriendlyNamePlate then
        Frame.SuppressPlatynatorFriendlyNamePlate(unit, true)
    end
end

function Feature:OnNamePlateUnitAdded(event, unit)
    if IsPlatynatorLoaded() and Frame.SuppressPlatynatorFriendlyNamePlate then
        Frame.SuppressPlatynatorFriendlyNamePlate(unit, false)
    end
end

function Feature:OnNamePlateUnitRemoved(event, unit)
    if Frame.ClearPlatynatorFriendlyNamePlateSuppression then
        Frame.ClearPlatynatorFriendlyNamePlateSuppression(unit, event == "FORBIDDEN_NAME_PLATE_UNIT_REMOVED")
    end
end

function Feature:Enable(skipInitialSync)
    if self.enabled then return end
    YUI.Event:OffOwner(self)
    self.enabled = true
    self.syncPending = false
    if YUI.IsForever then self.lastPlayerValue = System.GetCVarSafe(FRIENDLY_PLAYERS_CVAR) end

    local platynatorLoaded = IsPlatynatorLoaded()
    if Frame.SetPlatynatorFriendlyNamePlateSuppressionEnabled then
        Frame.SetPlatynatorFriendlyNamePlateSuppressionEnabled(platynatorLoaded)
    end

    self.cvarHandle = YUI.Event:On("CVAR_UPDATE", "OnCVarUpdate", self)
    self.regenHandle = YUI.Event:On("PLAYER_REGEN_ENABLED", "OnPlayerRegenEnabled", self)

    if platynatorLoaded then
        self.nameplateHandle = YUI.Event:On("NAME_PLATE_UNIT_ADDED", "OnNamePlateUnitAdded", self)
        self.forbiddenNameplateHandle = YUI.Event:On("FORBIDDEN_NAME_PLATE_UNIT_ADDED", "OnForbiddenNamePlateUnitAdded", self)
        self.nameplateRemovedHandle = YUI.Event:On("NAME_PLATE_UNIT_REMOVED", "OnNamePlateUnitRemoved", self)
        self.forbiddenNameplateRemovedHandle = YUI.Event:On("FORBIDDEN_NAME_PLATE_UNIT_REMOVED", "OnNamePlateUnitRemoved", self)
    end

    if not skipInitialSync then self:SyncCurrentState() end
end

function Feature:Disable()
    if not self.enabled then return end
    YUI.Event:OffOwner(self)
    self.enabled = false
    self.syncPending = false
    self.lastPlayerValue = nil

    if Frame.SetPlatynatorFriendlyNamePlateSuppressionEnabled then
        Frame.SetPlatynatorFriendlyNamePlateSuppressionEnabled(false)
    end

    self.cvarHandle = nil
    self.regenHandle = nil
    self.nameplateHandle = nil
    self.forbiddenNameplateHandle = nil
    self.nameplateRemovedHandle = nil
    self.forbiddenNameplateRemovedHandle = nil
end

function Feature:GetStats()
    return {
        enabled = self.enabled == true,
        syncPending = self.syncPending == true,
        cityPending = self.cityPending == true,
        cityTimer = City.timer ~= nil,
        listeners = (self.enabled and (self.nameplateHandle and 6 or 2) or 0) + (self.cityListeners or 0),
    }
end

if not YUI.IsForever then return end

local ROUND = "YUI · 01 · 初心（圆角）"
local SQUARE = "YUI · 02 · 方寸（直角）"
local capitals = { [1453] = true, [1454] = true, [1455] = true,
    [1456] = true, [1457] = true, [1458] = true }

local function Profiles()
    if not System.IsAddOnLoadedSafe or not System.IsAddOnLoadedSafe(PLATYNATOR_ADDON_NAME) then return end
    local config = _G.PLATYNATOR_CONFIG
    local profiles = type(config) == "table" and config.Profiles
    local name = _G.PLATYNATOR_CURRENT_PROFILE
    if type(profiles) == "table" and type(name) == "string" and type(profiles[name]) == "table" then
        return profiles, name
    end
end

function Feature:GetProfileChoice()
    local profiles, name = Profiles()
    if not profiles or type(profiles[ROUND]) ~= "table" or type(profiles[SQUARE]) ~= "table" then return end
    return name == ROUND and "round" or name == SQUARE and "square" or "other"
end

function Feature:SwitchProfile(choice)
    local current = self:GetProfileChoice()
    if not current or current == choice or IsInCombat() or not Frame.ReloadUI then return end
    if System.GetAddOnEnabledState and System.GetAddOnEnabledState(PLATYNATOR_ADDON_NAME) ~= true then return end
    local name = choice == "round" and ROUND or choice == "square" and SQUARE
    if not name then return end
    -- 仅切换当前角色绑定。配置内容由插件在重载时初始化。
    _G.PLATYNATOR_CURRENT_PROFILE = name
    Frame.ReloadUI()
end

local function Preferences()
    local profiles, name = Profiles()
    if not profiles then return end
    local prefs = profiles[name].show_nameplates
    if type(prefs) == "table" and type(prefs.friendlyPlayer) == "boolean"
        and type(prefs.friendlyNPC) == "boolean" then
        return prefs, name, profiles[name].show_friendly_in_instances_1
    end
end

function Feature:GetPreferences()
    return Preferences()
end

local function ReadFlag(cvar)
    local value = System.GetCVarSafe(cvar)
    if IsCVarEnabled(value) then return "1" end
    if value == "0" or value == 0 or value == false then return "0" end
end

local function WriteFlag(cvar, value)
    local track = cvar == FRIENDLY_PLAYERS_CVAR and Feature.enabled
    local before = ReadFlag(cvar)
    if track then Feature.lastPlayerValue = value end
    if before == value then return true end
    local written = System.SetCVarSafe(cvar, value)
    local current = ReadFlag(cvar)
    -- 写入成功但读回暂不可用时，仍按目标值识别自己的延迟通知。
    if track then Feature.lastPlayerValue = current or (written and value or before) end
    return current == value, current == nil
end

-- 长期偏好与当次主城内的临时显隐分开。外部切换配置或修改偏好时按新配置恢复。
local function RefreshVisit(visit, prefs, profile)
    if not prefs then return end
    local changed = profile ~= visit.profile
    if visit.players and (changed or prefs.friendlyPlayer ~= visit.playerPref) then
        visit.players = prefs.friendlyPlayer and "1" or "0"
    end
    if visit.npcs and (changed or prefs.friendlyNPC ~= visit.npcPref) then
        visit.npcs = prefs.friendlyNPC and "1" or "0"
    end
    visit.profile, visit.playerPref, visit.npcPref = profile, prefs.friendlyPlayer, prefs.friendlyNPC
end

function Feature:SetPreference(key, enabled)
    local prefs, name = Preferences()
    if not prefs or IsInCombat() or (key ~= "friendlyPlayer" and key ~= "friendlyNPC") then return false end
    local player = key == "friendlyPlayer"
    local cvar = player and FRIENDLY_PLAYERS_CVAR or FRIENDLY_NPCS_CVAR
    if IsDungeon() then
        -- 副本内保留插件规则，出本时只应用本次修改过的项。
        if not City.pending or City.pending.prefs ~= prefs then City.pending = { prefs = prefs } end
        City.pending[key] = true
        City:Listen()
    elseif not WriteFlag(cvar, enabled and "1" or "0") then
        return false
    end
    prefs[key] = enabled == true
    local visit = City.char and City.char.friendlyNameplateVisit
    if visit then RefreshVisit(visit, prefs, name) end
    return true
end

-- 只在延迟处理期间观察显隐。连续切换两次即使回到原值，也不能让旧快照覆盖新操作。
local wait = {}
local function ChangedWhileWaiting(cvar)
    local initial = wait[cvar]
    if initial == nil then return false end
    if initial == false then return true end
    local current = ReadFlag(cvar)
    return current ~= nil and current ~= initial
end

function wait:OnCVarUpdate(_, cvar)
    if cvar ~= FRIENDLY_PLAYERS_CVAR and cvar ~= FRIENDLY_NPCS_CVAR then return end
    if self[cvar] == nil then
        -- 初值不可读时，第一条明确的开启通知也要保护。
        self[cvar] = ReadFlag(cvar)
        if self[cvar] == "1" then self[cvar] = false end
    elseif ChangedWhileWaiting(cvar) then
        self[cvar] = false
    end
end

-- 已在城外手动切换，直接回城时以新选择作为下次出城的值。城内地图抖动仍保留同城状态。
local function ReconcileOutsideChanges(visit, returning)
    if not wait.outside or not visit then return end
    if visit.players and ChangedWhileWaiting(FRIENDLY_PLAYERS_CVAR) then
        visit.players = returning and ReadFlag(FRIENDLY_PLAYERS_CVAR) or nil
    end
    if visit.npcs and ChangedWhileWaiting(FRIENDLY_NPCS_CVAR) then
        visit.npcs = returning and ReadFlag(FRIENDLY_NPCS_CVAR) or nil
    end
end

function City:SaveLocalState()
    local visit = self.char and self.char.friendlyNameplateVisit
    if visit then
        ReconcileOutsideChanges(visit, false)
        if not visit.players and not visit.npcs then
            self.char.friendlyNameplateVisit = nil
        elseif self.current == visit.map then
            visit.localPlayers = visit.players and ReadFlag(FRIENDLY_PLAYERS_CVAR)
            visit.localNPCs = visit.npcs and ReadFlag(FRIENDLY_NPCS_CVAR)
        end
    end
end

local function RetryCity()
    City.timer = nil
    City:Update("retry")
end

function City:Defer(delay, outside)
    if outside then wait.outside = true end
    if not Feature.cityPending then
        Feature.cityPending = true
        wait[FRIENDLY_PLAYERS_CVAR] = ReadFlag(FRIENDLY_PLAYERS_CVAR)
        wait[FRIENDLY_NPCS_CVAR] = ReadFlag(FRIENDLY_NPCS_CVAR)
        YUI.Event:On("CVAR_UPDATE", "OnCVarUpdate", wait)
        Feature.cityListeners = 7
    end
    if delay and not self.timer then
        self.timer = C_Timer.NewTimer(delay, RetryCity)
    end
end

function City:ClearWait()
    if self.timer then self.timer:Cancel(); self.timer = nil end
    if not Feature.cityPending then return end
    YUI.Event:OffOwner(wait)
    wait.outside = nil
    wait[FRIENDLY_PLAYERS_CVAR], wait[FRIENDLY_NPCS_CVAR] = nil, nil
    Feature.cityPending, Feature.cityListeners = false, 6
end

function City:Stop()
    self:ClearWait()
    YUI.Event:OffOwner(self)
    self.current, self.char, self.active = nil, nil, nil
    self.skippedMap, self.failures = nil, nil
    self.skipPlayers, self.skipNPCs = nil, nil
    Feature.cityPending, Feature.cityListeners = false, 0
end

-- 有进城前的快照才接管该项。城内只处理刚勾选或刚取消的项，不重置另一项的手动状态。
local function UpdateCityFlag(visit, key, localKey, cvar, hide, entering, restore, manual, uncertain)
    local saved = visit[key]
    if saved ~= nil and saved ~= "0" and saved ~= "1" then
        saved = capitals[visit.map] and "1" or nil
        visit[key] = saved
    end
    restore = restore or saved
    local localValue = visit[localKey]
    visit[localKey] = nil
    if hide then
        if saved and not entering then return end
        local previous = restore or ReadFlag(cvar)
        if not previous then return end
        local value = saved and localValue == "1" and "1" or "0"
        if manual then
            visit[key] = previous
        else
            -- 写后暂时无法回读时仍保留进城前的值，避免实际已隐藏却没有恢复依据。
            local applied, unreadable = WriteFlag(cvar, value)
            if applied or unreadable then visit[key] = previous end
        end
    elseif restore then
        if not manual and not (uncertain and restore == "0") and not WriteFlag(cvar, restore) then
            return saved ~= nil
        end
        visit[key] = nil
    end
end

function City:ResolveTarget(kind, visit, event)
    -- 战场、竞技场等实例直接出城，即使地图尚为空或仍指向上个主城。
    local map = kind == "none" and System.GetPlayerMapID and System.GetPlayerMapID()
    local uncertain = self.enabled and (not kind or (kind == "none" and not map))
    if uncertain then
        -- 已确认出本且没有主城快照时，直接结算副本内修改的偏好，不留到下次换区。
        if not visit and self.pending and kind == "none" then return nil end
        -- 地图短暂缺失先复核一次。仍不确定则只恢复显示，同城地图恢复时不再隐藏。
        if not visit and not Feature.cityPending then return nil, true, true end
        if event ~= "retry" and not self.skippedMap and not self.failures and C_Timer and C_Timer.NewTimer then
            self:Defer(0.25)
            return nil, true, true
        end
        self.skippedMap = self.current or (visit and visit.map) or self.skippedMap
    elseif self.skippedMap ~= map then
        self.skippedMap = nil
    end
    if self.enabled and not uncertain and map ~= self.skippedMap and capitals[map] then return map end
    return nil, uncertain
end

function City:Update(event)
    local char = self.char
    -- 首次进入世界后再读取地图和插件初始化后的开关，避免把加载中的状态记作城外状态。
    if not WorldReady() then return end
    local visit = char and char.friendlyNameplateVisit
    if visit and type(visit) ~= "table" then char.friendlyNameplateVisit, visit = nil, nil end
    local kind = System.GetCombatLogContext()
    local dungeon = kind == "party" or kind == "raid"
    local target, uncertain, waiting = self:ResolveTarget(kind, visit, event)
    if waiting then return end
    if target and wait.outside then ReconcileOutsideChanges(visit, true) end
    local entering = target ~= self.current
    -- 隐藏失败就让该项保持显示，本次进城不随区域通知反复尝试。
    if entering or not self.players then self.skipPlayers = nil end
    if entering or not self.npcs then self.skipNPCs = nil end
    local hidePlayers = target ~= nil and self.players and not self.skipPlayers
    local hideNPCs = target ~= nil and self.npcs and not self.skipNPCs
    if (not self.pending or dungeon) and target == self.current
        and (visit and visit.players ~= nil or false) == hidePlayers
        and (visit and visit.npcs ~= nil or false) == hideNPCs then
        self:ClearWait()
        self.failures = nil
        if not self.enabled and not self.pending then self:Stop() end
        return
    end
    if self.failures and event and not entering
        and (self.timer or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS") then return end
    if IsInCombat() then
        self:Defer(nil, not target)
        return
    end
    local manualPlayers = ChangedWhileWaiting(FRIENDLY_PLAYERS_CVAR)
    local manualNPCs = ChangedWhileWaiting(FRIENDLY_NPCS_CVAR)
    self:ClearWait()
    local prefs, name, instanceRule = Preferences()
    visit = visit or {}
    RefreshVisit(visit, prefs, name)
    -- 同城重载恢复手动选择，跨主城传送重新隐藏。旧版快照包含两项，未再勾选的一项立即恢复。
    if visit.map ~= target then visit.localPlayers, visit.localNPCs = nil, nil end
    local players, npcs
    if dungeon and prefs then
        if instanceRule == "never" then players, npcs = "0", "0"
        elseif instanceRule == "name_only" then players, npcs = "1", "0"
        elseif instanceRule == "always" then players, npcs = "1", "1" end
        if not visit.players then players = nil end
        if not visit.npcs then npcs = nil end
    elseif not dungeon and not uncertain and self.pending then
        if self.pending.prefs == prefs then
            if self.pending.friendlyPlayer then players = prefs.friendlyPlayer and "1" or "0" end
            if self.pending.friendlyNPC then npcs = prefs.friendlyNPC and "1" or "0" end
        end
        self.pending = nil
    end
    Feature.syncPending = false
    local retryPlayers = UpdateCityFlag(visit, "players", "localPlayers", FRIENDLY_PLAYERS_CVAR,
        hidePlayers, entering, players, manualPlayers, uncertain)
    local retryNPCs = UpdateCityFlag(visit, "npcs", "localNPCs", FRIENDLY_NPCS_CVAR,
        hideNPCs, entering, npcs, manualNPCs, uncertain)
    if hidePlayers and not visit.players then self.skipPlayers = true end
    if hideNPCs and not visit.npcs then self.skipNPCs = true end
    visit.map, self.current = target, target
    if char then char.friendlyNameplateVisit = (visit.players or visit.npcs) and visit or nil end
    if retryPlayers or retryNPCs then
        self.failures = (self.failures or 0) + 1
        if self.failures <= 2 and C_Timer and C_Timer.NewTimer then
            self:Defer(self.failures == 1 and 0.25 or 1, not target)
            return
        end
        -- 保留未恢复项，等待下次进入世界、换区或脱战，无常驻定时器。
        if self.enabled then self:Defer(nil, not target) end
    else
        self.failures = nil
    end
    if not self.enabled and not self.pending then self:Stop() end
end

function City:OnRegen()
    if Feature.cityPending and not self.timer then self:Update() end
end

function City:Listen()
    if self.active then return end
    self.active = true
    YUI.Event:On("PLAYER_ENTERING_WORLD", "Update", self)
    YUI.Event:On("ZONE_CHANGED_NEW_AREA", "Update", self)
    YUI.Event:On("ZONE_CHANGED", "Update", self)
    YUI.Event:On("ZONE_CHANGED_INDOORS", "Update", self)
    YUI.Event:On("PLAYER_REGEN_ENABLED", "OnRegen", self)
    YUI.Event:On("PLAYER_LOGOUT", "SaveLocalState", self)
    Feature.cityListeners = 6
end

function Feature:ConfigureCities(players, npcs, char, toolEnabled)
    if toolEnabled == false then City.pending = nil end
    if not char then return end
    local enabled = players or npcs
    if not City.active and not enabled and not char.friendlyNameplateVisit then return end
    City.players, City.npcs = players, npcs
    City.enabled, City.char = enabled, char
    City:Listen()
    City:Update()
end
