local ADDON_NAME, addonTable = ...
local YUI = _G.YUI or addonTable
if not YUI or not YUI.Components then return end
-- 由常用小工具统一管理设置与生命周期。
if not (YUI.IsRetail or YUI.IsForever) then return end

local Feature = {}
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
            if current == self.lastPlayerValue then return end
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
        listeners = (self.enabled and (self.nameplateHandle and 6 or 2) or 0) + (self.cityListeners or 0),
    }
end

if not YUI.IsForever then return end

local ROUND = "YUI · 01 · 初心（圆角）"
local SQUARE = "YUI · 02 · 方寸（直角）"
local capitals = { [1453] = true, [1454] = true, [1455] = true,
    [1456] = true, [1457] = true, [1458] = true }
local City = {}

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
    if value ~= nil then return IsCVarEnabled(value) and "1" or "0" end
end

local function WriteFlag(cvar, value)
    local track = cvar == FRIENDLY_PLAYERS_CVAR and Feature.enabled
    if track then Feature.lastPlayerValue = value end
    if ReadFlag(cvar) == value then return true end
    local applied = System.SetCVarSafe(cvar, value) and ReadFlag(cvar) == value
    if track and not applied then Feature.lastPlayerValue = ReadFlag(cvar) end
    return applied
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

function City:SaveLocalState()
    local visit = self.char and self.char.friendlyNameplateVisit
    if visit and self.current == visit.map then
        visit.localPlayers = visit.players and ReadFlag(FRIENDLY_PLAYERS_CVAR)
        visit.localNPCs = visit.npcs and ReadFlag(FRIENDLY_NPCS_CVAR)
    end
end

function City:Stop()
    YUI.Event:OffOwner(self)
    self.current, self.char, self.active = nil, nil, nil
    Feature.cityPending, Feature.cityListeners = false, 0
end

-- 有进城前的快照才接管该项。城内只处理刚勾选或刚取消的项，不重置另一项的手动状态。
local function UpdateCityFlag(visit, key, localKey, cvar, hide, entering, restore)
    local saved = visit[key]
    restore = restore or saved
    if hide then
        if saved and not entering then return end
        local previous = restore or ReadFlag(cvar)
        if not previous then return end
        local value = saved and visit[localKey] or "0"
        if WriteFlag(cvar, value) then visit[key] = previous end
    elseif restore and WriteFlag(cvar, restore) then
        visit[key] = nil
    end
    visit[localKey] = nil
end

function City:Update()
    local char = self.char
    -- 首次进入世界后再读取地图和插件初始化后的开关，避免把加载中的状态记作城外状态。
    if not WorldReady() then return end
    local visit = char and char.friendlyNameplateVisit
    local dungeon = IsDungeon()
    local map = not dungeon and System.GetPlayerMapID and System.GetPlayerMapID()
    if self.enabled and not dungeon and not map then return end
    local target = self.enabled and capitals[map] and map or nil
    local hidePlayers = target ~= nil and self.players
    local hideNPCs = target ~= nil and self.npcs
    if (not self.pending or dungeon) and target == self.current
        and (visit and visit.players ~= nil or false) == hidePlayers
        and (visit and visit.npcs ~= nil or false) == hideNPCs then
        Feature.cityPending = false
        if not self.enabled and not self.pending then self:Stop() end
        return
    end
    if IsInCombat() then
        Feature.cityPending = true
        return
    end
    Feature.cityPending = false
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
    elseif not dungeon and self.pending then
        if self.pending.prefs == prefs then
            if self.pending.friendlyPlayer then players = prefs.friendlyPlayer and "1" or "0" end
            if self.pending.friendlyNPC then npcs = prefs.friendlyNPC and "1" or "0" end
        end
        self.pending = nil
    end
    local entering = target ~= self.current
    Feature.syncPending = false
    UpdateCityFlag(visit, "players", "localPlayers", FRIENDLY_PLAYERS_CVAR, hidePlayers, entering, players)
    UpdateCityFlag(visit, "npcs", "localNPCs", FRIENDLY_NPCS_CVAR, hideNPCs, entering, npcs)
    visit.map, self.current = target, target
    if char then char.friendlyNameplateVisit = (visit.players or visit.npcs) and visit or nil end
    if not self.enabled and not self.pending then self:Stop() end
end

function City:OnRegen()
    if Feature.cityPending then self:Update() end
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
