-- Only public observations cross this boundary. Unknown never means false or removed.
local YUI = _G.YUI
local YHUD = YUI and YUI.YHUD
if not YHUD or YUI.IsForever ~= true or YHUD.RaidAPI then return end

local API = {}
YHUD.RaidAPI = API
local secret = _G.issecretvalue
local function Public(value)
    if secret and secret(value) then return nil end
    return value
end
API.Public = Public

function API.IsClearInterrupt(raw)
    if secret and secret(raw) then return false end
    return raw == nil or raw == "" or raw == false or raw == "0000000000000000"
end

local function Readable(value)
    if not Public(value) or type(value) ~= "table" then return false end
    local security = YUI.API and YUI.API.Security
    return not (security and security.CanAccessTable) or security.CanAccessTable(value)
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return Public(value) end
end

local function Number(value)
    value = Public(value)
    if type(value) == "number" then return value end
end
API.Number = Number

function API.Now()
    local system = YUI.API and YUI.API.System
    return system and system.GetTime and system.GetTime() or Read(_G.GetTime) or 0
end

function API.Map()
    local system = YUI.API and YUI.API.System
    if not (system and system.GetCombatLogContext) then return end
    local kind, difficulty, id = system.GetCombatLogContext()
    if kind == "raid" or kind == "party" then return id, difficulty, kind end
end

function API.InProgress()
    local encounter = _G.C_InstanceEncounter
    if encounter and encounter.IsEncounterInProgress then
        return Read(encounter.IsEncounterInProgress)
    end
    return Read(_G.IsEncounterInProgress)
end

function API.Dead()
    return Read(_G.UnitIsDeadOrGhost, "player") == true
end

function API.PlayerRank()
    local api = YUI.API and YUI.API.Unit
    return api and api.GetPlayerRaidRank and api.GetPlayerRaidRank()
end

local roles = { TANK = "T", HEALER = "H", DAMAGER = "D" }
-- 名单核验时，明确的本人身份可以否决过时的“不同人”。普通光环增量仍走快速路径。
local function DistinctTank(unit, verify)
    local same = Read(_G.UnitIsUnit, unit, "player")
    if same == true then return false end
    if same == false and not verify then return true end
    local peer = API.PeerIdentity(unit)
    local player = peer and API.PeerIdentity("player")
    if player then return peer ~= player, peer end
    if same == false then return true, peer end
    return nil
end

-- 仅本次公开身份相同才排重。旧名单只用于择优，先保留未注销的位置，再保留原人的位置。
-- current[团队位置] 为资格，current[公开玩家 GUID] 为本次选中的位置。
local function CheckTank(unit, current, previous)
    local eligible, peer = DistinctTank(unit, true)
    if not eligible or not peer or not current then return eligible end
    local first = current[peer]
    if first then
        local prefer = previous and previous[unit] and (not previous[first] or previous[peer] == unit)
        if not prefer then return false end
        current[first] = false
    end
    current[peer] = unit
    return true
end

function API.Roster(previous)
    local me = roles[Read(_G.UnitGroupRolesAssigned, "player")] or "UNKNOWN"
    local tanks, owners = {}
    if me == "T" and Read(_G.IsInRaid) == true then
        local size = Read(_G.GetNumGroupMembers)
        owners = {}
        for index = 1, math.min(40, type(size) == "number" and size or 0) do
            local unit = "raid" .. index
            if Read(_G.UnitGroupRolesAssigned, unit) == "TANK" then
                owners[unit] = CheckTank(unit, owners, previous)
                if owners[unit] then tanks[#tanks + 1] = unit end
            end
        end
        for i = #tanks, 1, -1 do
            if not owners[tanks[i]] then table.remove(tanks, i) end
        end
    end
    return me, tanks, API.PlayerRank(), owners
end

function API.HasSpellTarget(unit)
    return Read(_G.UnitShouldDisplaySpellTargetName, unit) == true
end

-- 现场复核需要区分明确不显示、不可读取和接口缺失。
function API.CastTargetFlag(unit)
    local value = Read(_G.UnitShouldDisplaySpellTargetName, unit)
    if type(value) == "boolean" then return value end
end

-- 仅取公开返回的有无。受限、接口缺失和调用失败都不能当成无目标。
function API.CastTargetPresent(unit)
    if type(_G.UnitSpellTargetName) ~= "function" then return end
    local ok, value = pcall(_G.UnitSpellTargetName, unit)
    if not ok or secret and secret(value) then return end
    if value == nil then return false end
    if type(value) == "string" then return value ~= "" end
end

function API.CastPower(unit)
    local api = YUI.API and YUI.API.Unit
    return Number(Read(api and api.GetPowerType, unit))
end

-- 名字可能只允许显示。只交给本次调用的原生文字控件，不缓存、拼接或写入反馈。
function API.SpellTargetName(unit)
    if _G.UnitShouldDisplaySpellTargetName and not API.HasSpellTarget(unit) then return end
    if not _G.UnitSpellTargetName then return end
    local ok, name = pcall(_G.UnitSpellTargetName, unit)
    if ok and (secret and secret(name) or type(name) == "string" and name ~= "") then return name end
end

local function MatchesPlayer(target)
    if type(target) ~= "string" or target == "" then return false, false end
    if target:find("-", 1, true) then
        local me = Read(_G.GetUnitName, "player", true)
        if type(me) ~= "string" or me == "" then return false, false end
        return target == me, true
    end
    local me = API.Name("player")
    if not me then return false, false end
    if target ~= me then return false, true end
    -- A short name must be unambiguous across all group members.
    local size = Read(_G.GetNumGroupMembers)
    if type(size) ~= "number" or size > 40 then return false end
    if size <= 1 then return true, true end
    local raid = Read(_G.IsInRaid)
    if raid == nil then return false end
    local prefix = raid and "raid" or "party"
    for i = 1, raid and size or size - 1 do
        local token = prefix .. i
        local name = API.Name(token)
        if not name or name == target and Read(_G.UnitIsUnit, token, "player") ~= true then return false end
    end
    return true, true
end

function API.TargetsPlayer(unit)
    local name = API.SpellTargetName(unit)
    local mine, known = MatchesPlayer(Public(name))
    return mine, known, name
end

function API.Hostile(unit)
    return Read(_G.UnitCanAttack, "player", unit) == true
end

-- A protected return, a disappearing unit and a confirmed false are distinct.
function API.Attackable(unit)
    if Read(_G.UnitExists, unit) ~= true then return end
    local v = Read(_G.UnitCanAttack, "player", unit)
    if type(v) == "boolean" then return v end
end

function API.TargetPresent(unit)
    if Read(_G.UnitIsVisible, unit) ~= true then return end
    local v = Read(_G.UnitExists, unit .. "target")
    if type(v) == "boolean" then return v end
end

function API.UsesRage(unit)
    local api = YUI.API and YUI.API.Unit
    local rage = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Rage
    if not (rage and api and api.GetPowerType) then return end
    local kind = api.GetPowerType(unit)
    if kind ~= nil then return kind == rage end
end

-- Preserve the skull sentinel and keep unknown levels distinct from normal mobs.
function API.Level(unit)
    return Number(Read(_G.UnitLevel, unit))
end

function API.HostileBoss(unit)
    return API.Level(unit) == -1 and API.Hostile(unit)
end

-- 新增姓名板可能尚未就绪，只有明确存活的敌方精英才能充当匿名化身。
function API.LiveSkullElite(unit)
    return API.HostileBoss(unit) and Read(_G.UnitClassification, unit) == "elite"
        and Read(_G.UnitIsDead, unit) == false
end

-- 只在新敌对姓名板上调用。受限、不可用和明确脱战必须区分。
function API.IdleAdd(unit)
    local level = API.Level(unit)
    return level and level > 0 and Read(_G.UnitAffectingCombat, unit) == false
end

function API.SameBoss(unit)
    return Read(_G.UnitIsUnit, unit, "boss1") == true
end

function API.SameUnit(unit, other)
    return Read(_G.UnitIsUnit, unit, other) == true
end

function API.IsTarget(unit)
    return unit == "target" or Read(_G.UnitIsUnit, unit, "target") == true
end

local function CreatureID(guid)
    return tonumber((guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")))
end

function API.NPC(unit)
    local guid = Read(_G.UnitGUID, unit)
    if type(guid) == "string" then return CreatureID(guid), guid end
end

function API.IsPeer(unit)
    return Read(_G.UnitIsUnit, unit, "player") == false
end

function API.RaidSize()
    if Read(_G.IsInRaid) ~= true then return 0 end
    return math.min(40, Number(Read(_G.GetNumGroupMembers)) or 0)
end

-- 只用于议会匿名首领的候选筛选，未知资源不能当法力。
function API.UsesMana(unit)
    local api = YUI.API and YUI.API.Unit
    local mana = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana
    return mana ~= nil and api and Read(api.GetPowerType, unit) == mana
end

-- 仅在内存比较同一团队槽位。不可读时不能视为仍是原成员。
function API.PeerIdentity(unit)
    local guid = Read(_G.UnitGUID, unit)
    if type(guid) == "string" and guid:match("^Player%-") then return guid end
end

function API.ConfirmedDead(unit)
    return Read(_G.UnitIsDead, unit) == true
end

-- Only a public negative from a cached 20-yard hostile probe may suppress
-- a warning. A range library's lower bound alone can include failed checks.
function API.GuardRange(unit)
    local items = _G.C_Item
    if not items or Read(items.IsItemDataCachedByID, 1191) ~= true then return 0 end
    local near = Read(items.IsItemInRange, 1191, unit)
    if near == true then return 1 end
    if near ~= false then return 0 end
    local api = YUI.API and YUI.API.Unit
    if api and api.GetRangeEstimate then
        -- Reject a contradictory close spell range. Do not repeat item probes.
        local ok, _, upper = pcall(api.GetRangeEstimate, unit, true, true, 0)
        upper = ok and Number(upper)
        if upper and upper <= 20 then return 0 end
    end
    return 2
end

-- Roster changes are coalesced. Never trust the previously selected raid
-- token by itself while a role change or roster reorder is pending.
function API.IsOtherTank(unit)
    return Read(_G.UnitGroupRolesAssigned, unit) == "TANK"
        and Read(_G.UnitGroupRolesAssigned, "player") == "TANK" and DistinctTank(unit) == true
end

-- 首值决定是否立刻注销原生获得音，第二值表示能否继续显示。身份或职责未知时只撤图。
function API.TankDisqualified(unit, current, previous)
    local role = roles[Read(_G.UnitGroupRolesAssigned, unit)]
    local me = roles[Read(_G.UnitGroupRolesAssigned, "player")]
    if role and role ~= "T" or me and me ~= "T" then return true end
    if not role or not me then return DistinctTank(unit, true) == false end
    local eligible = CheckTank(unit, current, previous)
    return eligible == false, eligible
end

function API.Name(unit)
    local name = Read(_G.UnitName, unit)
    if type(name) == "string" and name ~= "" then return name end
end

function API.Bar(value)
    value = Public(value)
    if type(value) == "number" or type(value) == "string" and value ~= "" then return value end
end

function API.SpellName(id)
    -- Only a public catalog key may be resolved. Never look up a raw cast ID.
    id = Number(id)
    if not id or id <= 0 then return end
    local spell = YUI.API and YUI.API.Spell
    local name = Read(spell and spell.GetName, id)
    if type(name) == "string" and name ~= "" then return name end
end

-- Display-only sink. Keep opaque arguments out of lookup caches, comparisons,
-- logs and timers. The UI can reject a setter without disabling the encounter.
local function Paint(spell, id, label, texture)
    local name = spell.GetSpellName(id)
    local icon = spell.GetSpellTexture(id)
    if not (secret and secret(name)) and (type(name) ~= "string" or name == "") then return false end
    if not (secret and secret(icon)) and not icon then return false end
    texture:SetTexture(icon)
    label:SetText(name)
    return true
end

function API.PaintCast(id, label, texture)
    local spell = _G.C_Spell
    if not (spell and spell.GetSpellName and spell.GetSpellTexture and label and texture) then return false end
    local ok, painted = pcall(Paint, spell, id, label, texture)
    return ok and painted == true
end

-- Only diagnostic callers ask for these three observations. Classify before
-- comparing anything, and never carry a raw identifier out of the adapter.
local function Probe(fn, ...)
    if type(fn) ~= "function" then return nil, -2 end
    local ok, v = pcall(fn, ...)
    if not ok then return nil, -2 end
    if secret and secret(v) then return nil, -1 end
    if v == nil then return nil, 0 end
    return v, -3
end

function API.VisibilityActor(unit, actors, index)
    local guid, identity = Probe(_G.UnitGUID, unit)
    if type(guid) == "string" then
        local n = CreatureID(guid)
        if n and n > 0 and n <= 2147483647 then identity = n end
    end
    local attack, hostile = Probe(_G.UnitCanAttack, "player", unit)
    if type(attack) == "boolean" then hostile = attack and 1 or 0
    elseif attack == nil and hostile == 0 then hostile = -2 end
    local level, skull = Probe(_G.UnitLevel, unit)
    if type(level) == "number" then skull = level == -1 and 1 or 0
    elseif level == nil and skull == 0 then skull = -2 end
    local actor = identity == -1 and -1 or 0
    if identity > 0 then
        -- Per-pull equality label. No raw GUID passes into the saved run.
        if not actors[guid] then actors[guid] = index end
        actor = actors[guid]
    end
    return identity, hostile, skull, actor
end

function API.Cast(unit, channel, observe, row)
    local api = YUI.API and YUI.API.Unit
    if not api then return end
    local fn
    if channel then fn = api.GetChannelInfo else fn = api.GetCastingInfo end
    if not fn then fn = api.GetCastInfo end
    local info = fn and fn(unit)
    if not Readable(info) then return end
    local kind = Public(info.isChannel)
    if kind ~= nil and kind ~= channel then return end
    if observe and row then observe(row, info) end
    local ends, starts = Number(info.endTimeMS), Number(info.startTimeMS)
    local name = Public(info.name)
    return Number(info.spellID), ends and ends / 1000, API.Bar(info.castBarID),
        type(name) == "string" and name or nil,
        starts and ends and ends > starts and (ends - starts) / 1000 or nil,
        true, info.nameRaw, -- 原始名称仅供本次原生绘制，不参与身份匹配。
        Public(info.notInterruptibleKnown) == true and Public(info.notInterruptible) == false,
        Public(info.notInterruptibleKnown) == true and type(Public(info.notInterruptible)) == "boolean"
end

-- 原生按钮在自身安全上下文中按驱散类型着色，插件不查询纹理或光环身份。
function API.BindDispelBorder(button, rim, lines, colors, fallback)
    local styles = _G.Enum and _G.Enum.CustomAuraButtonDispelTypeTextureStyle
    if not (button.AddDispelTypeTexture and styles and styles.PreserveAsset) then return end
    local options = { style = styles.PreserveAsset, showAlways = true }
    if _G.CreateColor then
        local values = { None = _G.CreateColor(fallback[1], fallback[2], fallback[3]) }
        for name, rgb in pairs(colors) do values[name] = _G.CreateColor(rgb[1], rgb[2], rgb[3]) end
        options.customDispelColorMap = values
    end
    if rim then
        pcall(button.AddDispelTypeTexture, button, rim, options)
    elseif lines then
        for _, line in ipairs(lines) do pcall(button.AddDispelTypeTexture, button, line, options) end
    end
end

-- Only request exact identities when public. Validate both presence and absence.
function API.Aura(unit, ids, observe, wantDuration)
    local api = YUI.API and YUI.API.Unit
    if not (api and api.GetUnitAuraBySpellID) then return nil end
    if unit ~= "player" and Read(_G.UnitIsVisible, unit) ~= true then
        return nil, nil, nil, nil, nil, "notVisible"
    end
    local uncertain = false
    for i = 1, #ids do
        local id = ids[i]
        local restricted = Read(_G.C_Secrets and _G.C_Secrets.ShouldSpellAuraBeSecret, id)
        if restricted == true or (restricted == nil
            and not (api.IsAuraNeverSecret and api.IsAuraNeverSecret(id))
            and not (api.CanConfirmAuraAbsence and api.CanConfirmAuraAbsence())) then
            uncertain = true
            if observe then observe(unit, id, restricted == true and -1 or -2) end
        else
            local aura, err
            if unit == "player" and api.GetPlayerAuraBySpellID then
                aura, err = api.GetPlayerAuraBySpellID(id)
            else
                aura, err = api.GetUnitAuraBySpellID(unit, id)
            end
            if Readable(aura) and Number(aura.spellId) == id then
                if observe then observe(unit, id, 1, aura) end
                local dispel = Public(aura.dispelName)
                local own
                if unit == "player" then
                    local source = Public(aura.isFromPlayerOrPlayerPet)
                    if type(source) == "boolean" then own = source end
                end
                return true, Number(aura.expirationTime), Number(aura.applications), Number(aura.auraInstanceID),
                    type(dispel) == "string" and dispel or nil, nil, wantDuration and Number(aura.duration) or nil, own
            elseif (secret and (secret(aura) or secret(err))) or aura or err then
                uncertain = true
                if observe then
                    local hidden = (secret and (secret(aura) or secret(err))) or err == "aura-result-secret"
                        or (secret and Readable(aura) and secret(aura.spellId))
                    observe(unit, id, hidden and -1 or -2)
                end
            elseif observe then
                observe(unit, id, 0)
            end
        end
    end
    if not uncertain then return false end
end

-- Use the instance id only for updating/canceling a *known* event, never as a spell id.
function API.NativeList()
    local timeline = _G.C_EncounterTimeline
    local list = Read(timeline and timeline.GetEventList)
    if Readable(list) then return list end
end

function API.NativeEvent(eventID)
    eventID = Number(eventID)
    local timeline = _G.C_EncounterTimeline
    local enums = _G.Enum
    local state = enums and enums.EncounterTimelineEventState
    local source = enums and enums.EncounterTimelineEventSource
    if not (timeline and eventID and state and source) then return end
    local status = Read(timeline.GetEventState, eventID)
    if status == state.Finished then return "finished" end
    if status == state.Canceled then return "removed" end
    if status == state.Paused then return "paused" end
    if status ~= state.Active then return end
    local info = Read(timeline.GetEventInfo, eventID)
    if not Readable(info) or Public(info.source) ~= source.Encounter or Number(info.id) ~= eventID then return end
    local id = Number(info.spellID)
    if not id or id <= 0 then return end
    local remaining = Read(timeline.GetEventTimeRemaining, eventID)
    if type(remaining) ~= "number" or remaining <= 0 then return end
    return "active", id, API.Now() + remaining
end
