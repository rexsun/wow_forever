local _, YUI = ...
if not YUI.IsForever then return end

local System = YUI.API.System
local Frames = {}
YUI.InstallerStyleFrames = Frames

local function IsActive(name)
    return System.DoesAddOnExist(name)
        and System.GetAddOnEnabledState(name, true) == true
        and System.IsAddOnLoadedSafe(name)
end

local function SupportsCorners(provider, texture)
    if type(provider.RoundedStyleOK) == "function" then
        return provider.RoundedStyleOK(texture)
    end
    return texture == nil or texture == "solid"
end

local function ApplyUnits(provider, ns, profile, rounded)
    if ns.UF_Blizz and ns.UF_Blizz() then return end
    for _, unit in ipairs({ "player", "target", "focus" }) do
        local settings = profile[unit]
        if type(settings) == "table"
            and (not profile.enabledFrames or profile.enabledFrames[unit] ~= false)
            and (not profile.frameSource or profile.frameSource[unit] ~= "blizzard")
            and (not ns.GetUnitFrameSource or ns.GetUnitFrameSource(unit) == "eui")
            and SupportsCorners(provider, settings.borderTexture) then
            settings.cornerRadius = rounded and 8 or 0
        end
    end
end

local function ApplyGroups(provider, ns, profile, rounded)
    if ns.RF_Stock and ns.RF_Stock() then return end
    local radius = rounded and 6 or 0
    if SupportsCorners(provider, profile.borderTexture) then
        profile.cornerRadius = radius
    end
    -- 小队只在对应分区独立且已有覆盖值时单写，否则沿用团队半径。
    local section = ns._PARTY_KEY_SECTION and ns._PARTY_KEY_SECTION.cornerRadius or "indicators"
    local sync = profile.partySyncSections
    if type(sync) == "table" and sync[section] == false
        and rawget(profile, "party_cornerRadius") ~= nil
        and SupportsCorners(provider, profile.party_borderTexture or profile.borderTexture) then
        profile.party_cornerRadius = radius
    end
end

local function ApplyModule(name, apply, rounded)
    if not IsActive(name) then return end
    local provider = _G.EllesmereUI
    local modules = provider and provider._ModuleNS
    local ns = modules and modules[name]
    local profile = ns and ns.db and ns.db.profile
    if type(profile) ~= "table" then return false end
    -- 只改当前配置，由向导结束时的统一重载生效，不触发框体布局刷新。
    apply(provider, ns, profile, rounded)
    return true
end

function Frames:Apply(rounded)
    if type(rounded) ~= "boolean" then return false end
    if not IsActive("EllesmereUI") then return end
    local unitsOK, units = pcall(ApplyModule, "EllesmereUIUnitFrames", ApplyUnits, rounded)
    local groupsOK, groups = pcall(ApplyModule, "EllesmereUIRaidFrames", ApplyGroups, rounded)
    if not unitsOK or not groupsOK or units == false or groups == false then return false end
    return units or groups
end
