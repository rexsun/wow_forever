local _, YUI = ...

YUI.API = YUI.API or {}
YUI.WOW_API = YUI.WOW_API or {}

local Sound = YUI.API.Sound or {}
YUI.API.Sound = Sound

local Legacy = YUI.WOW_API

local function IsSecret(value)
    return type(issecretvalue) == "function" and issecretvalue(value)
end

local volumeCVars = { Master='Sound_MasterVolume', SFX='Sound_SFXVolume',
    Dialog='Sound_DialogVolume', Music='Sound_MusicVolume', Ambience='Sound_AmbienceVolume' }

-- Settings-only read of the channel slider, not effective mixed output volume.
-- Missing or protected values remain unknown; never write global sound CVars.
function Sound.GetChannelVolume(channel)
    if IsSecret(channel) or type(channel)~='string' then return nil end
    local name=volumeCVars[channel]
    local getter=C_CVar and C_CVar.GetCVar or GetCVar
    if not name or type(getter)~='function' then return nil end
    local ok,value=pcall(getter,name)
    if not ok or IsSecret(value) then return nil end
    value=tonumber(value)
    if not value or value~=value or value<0 or value>1 then return nil end
    return math.floor(value*100+0.5)
end

-- Read only: never change the player's global sound preference to play a preview.
function Sound.GetOutputIssue()
    local getter = C_CVar and C_CVar.GetCVarBool or GetCVarBool
    if type(getter) ~= 'function' then return end
    local ok, enabled = pcall(getter, 'Sound_EnableAllSound')
    if ok and not IsSecret(enabled) and enabled == false then return 'game-sound-disabled' end
end

function Sound.PlayFile(file, channel)
    if IsSecret(file) or IsSecret(channel) then return false, nil end
    local fileType = type(file)
    if (fileType ~= "string" and fileType ~= "number")
        or type(PlaySoundFile) ~= "function" then
        return false, nil
    end

    local ok, played, handle = pcall(PlaySoundFile, file, channel)
    if not ok or IsSecret(played) or played ~= true or IsSecret(handle) then
        return false, nil
    end
    return true, handle
end

function Sound.PlayKit(soundKitId, channel)
    if IsSecret(soundKitId) or IsSecret(channel) then return false, nil end
    if type(soundKitId) ~= "number" or type(PlaySound) ~= "function" then
        return false, nil
    end

    local ok, played, handle = pcall(PlaySound, soundKitId, channel)
    if not ok or IsSecret(played) or played ~= true or IsSecret(handle) then
        return false, nil
    end
    return true, handle
end

Legacy.PlaySoundFile = Sound.PlayFile
Legacy.PlaySound = Sound.PlayKit

-- Unknown is distinct from stopped; callers must not advance a serialized
-- queue on an unavailable or protected playback-state result.
function Sound.IsPlaying(handle)
    if type(issecretvalue) == "function" and issecretvalue(handle) then return nil end
    if type(handle) ~= "number" or not (C_Sound and C_Sound.IsPlaying) then return nil end
    local ok, playing = pcall(C_Sound.IsPlaying, handle)
    if not ok or (type(issecretvalue) == "function" and issecretvalue(playing)) then return nil end
    if type(playing) ~= "boolean" then return nil end
    return playing
end

function Sound.Stop(handle)
    if type(issecretvalue) == "function" and issecretvalue(handle) then return false end
    if type(handle) ~= "number" or type(StopSound) ~= "function" then return false end
    return pcall(StopSound, handle)
end

-- A roster snapshot, never an arbitrary unit token from saved settings, grants
-- permission to bind a particular other tank. Recheck the token at the API edge.
local function PublicCall(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local ok, value = pcall(fn, ...)
    if ok and not IsSecret(value) then return value end
end

local function IsRaidTank(unit, options)
    if YUI.IsForever ~= true or not options or IsSecret(options.confirmedOtherTank)
        or options.confirmedOtherTank ~= true or type(unit) ~= 'string' then return false end
    local slot = unit:match('^raid([1-9]%d?)$')
    return slot ~= nil and tonumber(slot) <= 40 and PublicCall(IsInRaid) == true
        and PublicCall(UnitExists, unit) == true and PublicCall(UnitIsUnit, unit, 'player') == false
        and PublicCall(UnitGroupRolesAssigned, 'player') == 'TANK'
        and PublicCall(UnitGroupRolesAssigned, unit) == 'TANK'
end

Sound.SupportsRaidAura = true
-- Raid rules choose exactly one native edge. Never substitute Added on older clients.
function Sound.SupportsRaidAuraIncrease()
    local triggers = Enum and Enum.UnitAuraSoundTrigger
    local edge = triggers and triggers.ApplicationsIncreased
    return YUI.IsForever == true and Sound.SupportsRaidAura == true
        and not IsSecret(edge) and type(edge) == 'number' and edge >= 0 and edge % 1 == 0
        and edge ~= triggers.Added and edge ~= triggers.Removed
        and type(C_UnitAuras) == 'table' and type(C_UnitAuras.AddAuraSound) == 'function'
        and type(C_UnitAuras.RemoveAuraSound) == 'function'
end

function Sound.RegisterAura(event, unit, spellID, file, channel, options)
    if (YUI.IsRetail~=true and YUI.IsForever~=true) or not (C_UnitAuras and type(C_UnitAuras.AddAuraSound)=='function'
        and type(C_UnitAuras.RemoveAuraSound)=='function') then return nil,'aura-sound-unavailable' end
    if IsSecret(event) or IsSecret(unit) or IsSecret(spellID) or IsSecret(file) or IsSecret(channel) then return nil,'invalid-aura-sound' end
    if IsSecret(options) or options~=nil and type(options)~='table' then return nil,'invalid-aura-sound' end
    local throttle
    if options then
        throttle=options.throttleSeconds
        if IsSecret(throttle) or throttle~=nil and (type(throttle)~='number' or throttle~=throttle
            or throttle<0 or throttle>5) then return nil,'invalid-aura-sound' end
    end
    local triggers=Enum and Enum.UnitAuraSoundTrigger
    local trigger
    if event=='auraApplicationsIncreased' then
        if not options or not Sound.SupportsRaidAuraIncrease() then return nil,'aura-sound-unavailable' end
        trigger=triggers.ApplicationsIncreased
    elseif triggers then
        trigger=event=='auraAdded' and triggers.Added or event=='auraRemoved' and triggers.Removed
    end
    if options and IsSecret(options.confirmedOtherTank) then return nil,'invalid-aura-sound' end
    if options and options.confirmedOtherTank then
        if not IsRaidTank(unit,options) then return nil,'aura-sound-tank-unconfirmed' end
    elseif unit~='player' and unit~='target' and unit~='focus' then return nil,'invalid-aura-sound' end
    if trigger==nil or trigger==false
        or type(spellID)~='number' or spellID<=0 or spellID>=math.huge or spellID%1~=0
        or (type(file)~='string' and type(file)~='number')
        or type(file)=='string' and file==''
        or type(file)=='number' and (file<=0 or file>=math.huge or file%1~=0) then return nil,'invalid-aura-sound' end
    local lockdown = YUI.API.Combat and YUI.API.Combat.InCombatLockdown or InCombatLockdown
    if lockdown then
        local ok, locked = pcall(lockdown)
        if not ok or IsSecret(locked) or locked then return nil,'aura-sound-combat-pending' end
    end
    local restricted = options and YUI.API.Unit and YUI.API.Unit.IsAuraRestricted
    if options and not restricted then return nil,'aura-sound-unavailable' end
    if restricted then
        local ok, active = pcall(restricted)
        if not ok or IsSecret(active) or active~=false then return nil,'aura-sound-restriction-pending' end
    end
    local ok,id=pcall(C_UnitAuras.AddAuraSound,trigger,{unitToken=unit,spellID=spellID,
        soundFileName=type(file)=='string' and file or nil,soundFileID=type(file)=='number' and file or nil,
        outputChannel=channel,throttleSeconds=throttle})
    if not ok or IsSecret(id) or type(id)~='number' or id<0 or id>=math.huge or id%1~=0 then return nil,'aura-sound-registration-failed' end
    return id
end

function Sound.RemoveAura(id)
    if IsSecret(id) or type(id)~='number' or id<0 or id>=math.huge or id%1~=0
        or not (C_UnitAuras and type(C_UnitAuras.RemoveAuraSound)=='function') then return false end
    local ok, result=pcall(C_UnitAuras.RemoveAuraSound,id)
    return ok and not IsSecret(result) and result~=false
end
