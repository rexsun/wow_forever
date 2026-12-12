local ADDON_NAME, addon = ...
local YUI = _G.YUI or addon
local Glow = YUI and YUI.InteractionGlow
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not Glow or (bootstrap and bootstrap.productEnabled == false) then return end

local Security, System = YUI.API.Security, YUI.API.System
local Options = {}
Glow.ClientOptions = Options

local objectIcons = { name = "SoftTargetIconGameObject", value = "1" }
local entries = {
    { name = "SoftTargetInteract", value = "3", acceptable = "2" },
    objectIcons,
    { name = "SoftTargetIconInteract", value = "0" },
    { name = "SoftTargetNameplateInteract", value = "0" },
    { name = "SoftTargetInteractRange", minimum = 15 },
    { name = "SoftTargetInteractArc", value = "2" },
    { name = "SoftTargetInteractRangeIsHard", value = "0", restoreOnGamepad = true },
    { name = "SoftTargetInteractOnlyInRange", value = "0", restoreOnGamepad = true },
    { name = "nameplateGameObjectMaxDistance", minimum = 60, restoreOnGamepad = true },
}
local byEventName = {}
for _, entry in ipairs(entries) do byEventName[entry.name:lower()] = entry end
local gamepadSeen

local function Read(entry)
    return Security.SafeString(System.GetCVarSafe(entry.name))
end

local function NeedsOverride(entry, current)
    if entry.minimum then
        local distance = tonumber(current)
        return distance and distance < entry.minimum
    end
    return current ~= entry.value and current ~= entry.acceptable
end

local function GamepadMode()
    local input = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
    local gamepad = Enum and Enum.InputDeviceInterfaceType and Enum.InputDeviceInterfaceType.Gamepad
    if not (input and gamepad) then return false end
    local ok, value = pcall(input)
    value = ok and Security.SafeNumber(value)
    if type(value) == "number" then return value == gamepad end
end

local function OptionsLoaded()
    local ready = C_CVar and C_CVar.AreCVarsLoaded
    if not ready then return true end
    local ok, value = pcall(ready)
    return ok and Security.SafeBoolean(value) == true
end

local function CanChange(entry)
    local state = System.GetCVarWriteState(entry.name)
    if state == "SECURE" then
        -- Try the allowlisted temporary settings only outside combat lockdown.
        -- The native API still decides whether the write is permitted.
        return Security.SafeBoolean(Security.InCombatLockdown()) == false
    end
    return state == "WRITABLE" or state == "UNKNOWN"
end

local function WriteTemp(entry, value)
    local setTemp = C_CVar and C_CVar.SetTempCVar
    if setTemp and CanChange(entry) and pcall(setTemp, entry.name, tostring(value)) then
        return Read(entry)
    end
end

function Options.HandlesEvent(name)
    name = Security.SafeString(name)
    if not name then return false end
    name = name:lower()
    return byEventName[name] ~= nil
end

function Options.OwnsHiddenObjectIcons()
    return objectIcons.applied ~= nil and objectIcons.previous == "0"
end

function Options.BeginSettling()
    for _, entry in ipairs(entries) do entry.reclaimed = nil end
end

function Options.Begin()
    gamepadSeen = nil
    for _, entry in ipairs(entries) do
        entry.yielded, entry.pendingReset = nil, nil
    end
    Options.BeginSettling()
end

function Options.NoteInputTransition()
    if GamepadMode() == true then gamepadSeen = true end
end

function Options.Sync(allowSet, settling)
    local gamepad = GamepadMode()
    if gamepad then return Options.Release(gamepad) end
    if gamepad == nil or not OptionsLoaded() then return end

    for _, entry in ipairs(entries) do
        local current = Read(entry)
        if current then
            -- A setup reset must expose the exact previous value.
            -- Each settling window gets at most one reclaim per entry.
            local canReclaim = (settling and not entry.reclaimed) or (gamepadSeen and not entry.restoreOnGamepad)
            if entry.applied and current ~= entry.applied then
                entry.applied = nil
                entry.pendingReset = canReclaim and current == entry.previous
                entry.yielded = not entry.pendingReset
            elseif entry.pendingReset and (not canReclaim or current ~= entry.previous) then
                entry.pendingReset, entry.yielded = nil, true
            end
            if allowSet and not entry.applied and not entry.yielded and NeedsOverride(entry, current) then
                local reclaiming = entry.pendingReset
                if reclaiming then entry.pendingReset, entry.reclaimed = nil, true end
                local applied = WriteTemp(entry, entry.minimum or entry.value)
                if applied and applied ~= current then
                    entry.applied, entry.previous = applied, current
                elseif reclaiming then
                    entry.yielded = true
                end
            end
        end
    end
    gamepadSeen = nil
end

function Options.Release(gamepad)
    if gamepad == nil then gamepad = GamepadMode() end
    local removeTemp = C_CVar and C_CVar.RemoveTempCVar
    local pending = false
    for _, entry in ipairs(entries) do
        entry.pendingReset = nil
        if gamepad == true and not entry.restoreOnGamepad then
            entry.applied = nil
        elseif entry.applied then
            local current = gamepad ~= nil and Read(entry)
            if current and current ~= entry.applied then
                entry.applied, entry.yielded = nil, true
            elseif current and removeTemp and CanChange(entry) and pcall(removeTemp, entry.name) then
                local restored = Read(entry)
                -- The native override slot has no owner. An equal readback could be the saved value.
                if restored and restored ~= entry.applied and restored ~= entry.previous then
                    WriteTemp(entry, entry.previous)
                end
                entry.applied = nil
            else
                pending = true
            end
        end
    end
    return not pending
end
