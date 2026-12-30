local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local Security, Unit = YUI.API.Security, YUI.API.Unit
local Secret, Boolean, String = Security.IsSecretValue, Security.SafeBoolean, Security.SafeString
local next, pairs, ipairs, wipe = next, pairs, ipairs, wipe
local function Readable(t)
    return not Secret(t) and type(t) == "table" and Security.CanAccessTable(t) ~= false
end

local function MemberId(unit)
    local name, realm = UnitFullName(unit)
    name, realm = String(name), String(realm)
    if not name or name == "" or name == UNKNOWNOBJECT then return end
    if not realm or realm == "" then realm = Unit.GetKnownRealmName() end
    if not realm or realm == "" then return end
    return name .. "-" .. realm:gsub("%s+", ""), name
end

function A:IsOfficer(m)
    if not m or not m.online then return false end
    if self.preview then return m.officer == true end
    return MemberId(m.unit) == m.id and
        (Boolean(UnitIsGroupLeader(m.unit)) == true or Boolean(UnitIsGroupAssistant(m.unit)) == true)
end

local function Highest(ranks)
    local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell or IsSpellKnown
    if not known then return end
    for i = #ranks, 1, -1 do
        local ok, has = pcall(known, ranks[i])
        if not ok or Boolean(has) == nil then return end
        if has then return ranks[i], i end
    end
    return 0, 0
end

local function Learn(m)
    local talent = YUI.API.Talent
    local info = talent and talent.GetCurrentConfigurationSpecializationInfo()
    local spec = info and info.classFile == m.class and info.treeIndex or nil
    local changed = spec ~= m.spec
    m.spec = spec
    for _, key in ipairs(A.keys) do
        local b = A.buffs[key]
        if b.class == m.class then
            local spell = Highest(b.ranks)
            local boost = 0
            if b.talents then boost = select(2, Highest(b.talents)) or 0 end
            if spell ~= m.skills[key] or boost ~= m.boosts[key] then changed = true end
            m.skills[key], m.boosts[key] = spell, boost
        end
    end
    return changed
end

-- 同一成员换小队时保留已确认的施法能力，绝不把旧 token 的光环给下一个人。
function A:ReadRoster(learn)
    local raid, n = IsInRaid(), math.max(1, GetNumGroupMembers())
    local me = MemberId("player")
    local members, byId, units = {}, {}, {}
    local changed, incomplete = self.me ~= me, false
    for i = 1, math.min(40, n) do
        local unit = raid and ("raid" .. i) or i == 1 and "player" or ("party" .. (i - 1))
        local id, name = MemberId(unit)
        local class = String(select(2, UnitClass(unit)))
        if id and class and not byId[id] then
            local m = self.byId[id]
            if not m or m.class ~= class then
                m = { id = id, class = class, skills = {}, boosts = {}, auras = {}, instances = {} }
            end
            local group = raid and Security.SafeNumber(select(3, GetRaidRosterInfo(i))) or 1
            local role = String(UnitGroupRolesAssigned(unit)) or "NONE"
            local online = Boolean(UnitIsConnected(unit)) == true
            if self.members[i] ~= m or m.group ~= group or m.online ~= online or m.role ~= role
                or m.unit ~= unit then changed = true end
            if online and m.online == false then
                wipe(m.skills); wipe(m.boosts)
                m.spec = nil
            end
            m.me, m.group, m.unit, m.role, m.online = id == me, group, unit, role, online
            m.short, m.name = name, name
            members[#members + 1], byId[id], units[unit] = m, m, m
            if m.me then
                units.player = m
                if (learn or not m.learned) and Learn(m) then changed = true end
                m.learned = true
            end
        else
            incomplete = true
        end
    end
    local seen = {}
    for _, m in ipairs(members) do
        local duplicate = seen[m.short]
        if duplicate then m.name, duplicate.name = m.id, duplicate.id end
        seen[m.short] = m
    end
    -- 末位暂时无名时，前面的 token 都没变，仍要撤掉上一轮的末位和计数。
    incomplete = incomplete or not byId[me]
    if #self.members ~= #members or self.incomplete ~= incomplete then changed = true end
    self.members, self.byId, self.byUnit, self.me = members, byId, units, me
    self.incomplete = incomplete
    local edit = not incomplete and self:IsOfficer(byId[me])
    if edit ~= self.edit then changed = true end
    self.edit = edit
    return changed, incomplete
end

local function ChangedInstances(ids, instances)
    if not Readable(ids) then return true end
    local hit
    for i = 1, #ids do
        local id = ids[i]
        if Secret(id) or type(id) ~= "number" then return true end
        local key = instances[id]
        if key then
            if key == true or (hit and hit ~= id) then return true end
            hit = id
        end
    end
    return hit
end

-- false 忽略，数字表示仅更新已知实例，true 表示需要完整复查该成员。
function A:Relevant(m, update)
    if (not m.known and not m.partial) or m.noInstance or not Readable(update)
        or Boolean(update.isFullUpdate) ~= false then return true end
    local added, updated, removed = update.addedAuras, update.updatedAuraInstanceIDs, update.removedAuraInstanceIDs
    if Secret(added) or Secret(updated) or Secret(removed) then return true end
    if added then
        if not Readable(added) then return true end
        for i = 1, #added do
            local aura = added[i]
            if not Readable(aura) or Secret(aura.spellId) or not aura.spellId or self.auraKeys[aura.spellId] then return true end
        end
    end
    if removed and ChangedInstances(removed, m.instances) then return true end
    return (updated and ChangedInstances(updated, m.instances)) or false
end

local scratch = {}
local function SingleKey(m, id)
    local key = m.instances[id]
    if not key then return end
    -- 同类多等级并存时，单读一个实例无法判断哪个持续最久。
    for other, kind in pairs(m.instances) do
        if kind == key and other ~= id then return end
    end
    return key
end

local function Collect(m, instance)
    local partial
    if not m.me then
        if Boolean(UnitIsVisible(m.unit)) ~= true then return false, "hidden" end
        -- 距离只限制缺失判断。超出施法距离的可见队友仍可能有公开的增益。
        local inside, checked = UnitInRange(m.unit)
        if not Secret(checked) and checked == true and not Secret(inside) and inside == false then
            partial = "far"
        end
    end
    -- 部分受限时只更新仍可核实的实例，不能据此把其他项从待确认改成缺失。
    if type(instance) == "number" and C_UnitAuras.GetAuraDataByAuraInstanceID
        and (partial == m.readReason or (not partial and m.partial and m.readReason == "restricted")) then
        local key = SingleKey(m, instance)
        if key then
            A.stats.singleReads = A.stats.singleReads + 1
            local aura = C_UnitAuras.GetAuraDataByAuraInstanceID(m.unit, instance)
            if Readable(aura) and not Secret(aura.spellId) and not Secret(aura.auraInstanceID)
                and not Secret(aura.expirationTime) then
                local t = aura.expirationTime
                if aura.auraInstanceID == instance and A.auraKeys[aura.spellId] == key
                    and type(t) == "number" and (t == 0 or t > A.now) then
                    return true, key, t
                end
            end
        end
    end
    wipe(m.instances)
    m.noInstance = false
    A.stats.fullReads = A.stats.fullReads + 1
    local list = C_UnitAuras.GetUnitAuras(m.unit, "HELPFUL")
    if not Readable(list) then return false end
    for i = 1, #list do
        local aura = list[i]
        local accessible = Readable(aura)
        if not accessible or Secret(aura.spellId) or not aura.spellId then
            -- true 标记无法识别的实例。它变化时复查整人，其他已知实例仍可单读。
            partial = "restricted"
            local id = accessible and aura.auraInstanceID
            if Secret(id) or type(id) ~= "number" then m.noInstance = true else m.instances[id] = true end
        else
            local key = A.auraKeys[aura.spellId]
            if key then
                local t, id = aura.expirationTime, aura.auraInstanceID
                if Secret(id) or type(id) ~= "number" then m.noInstance = true else m.instances[id] = key end
                local old = scratch[key]
                if Secret(t) or type(t) ~= "number" then
                    -- 已知是哪项增益，仅其时间不可读。false 与未发现该增益的 nil 区分。
                    if old == nil then scratch[key] = false end
                elseif t == 0 or (t > A.now and (not old or old ~= 0 and t > old)) then
                    scratch[key] = t
                end
            end
        end
    end
    return true, nil, nil, partial
end

-- 同时处于正常覆盖区间的续时只影响临期时刻，不改变名单或可见倒计时。
local function StoreTime(m, key, t, changed)
    local old = m.auras[key]
    if old == t then return changed end
    m.auras[key] = t
    if changed == true or not A.enabled[key] or A.state[key].blocked or not A:Target(A.live, m, key) then return changed end
    local cutoff = A.now + A.cfg.threshold * 60
    if old and t and (old == 0 or old >= cutoff) and (t == 0 or t >= cutoff) then
        A.state[key].retime = true
        return "retime"
    end
    return true
end

function A:Scan(m, canRead, instance)
    self.stats.scans = self.stats.scans + 1
    local dead = Boolean(UnitIsDeadOrGhost(m.unit))
    wipe(scratch)
    local known, reason, partial = false, nil, nil
    if m.online and dead == false and canRead then
        local ok, readable, key, t, limit = pcall(Collect, m, instance)
        if ok and readable then
            if key then return StoreTime(m, key, t, false) end
            known, reason, partial = limit == nil, limit, limit ~= nil
        else
            reason = not ok and "failed" or key or "restricted"
            wipe(scratch)
            wipe(m.instances)
        end
    else
        if m.online and dead == false then reason = "restricted" end
        wipe(m.instances)
    end
    local changed = m.dead ~= dead or m.known ~= known or m.readReason ~= reason
    m.dead, m.known, m.readReason, m.partial = dead, known, reason, partial
    for _, key in ipairs(self.keys) do
        changed = StoreTime(m, key, scratch[key], changed)
    end
    return changed
end

function A:Condition(m, key)
    if not self.enabled[key] or self.state[key].blocked or not self:Target(self.live, m, key) then return nil end
    if not m.online or m.dead or (not m.known and not m.partial) then return "unknown" end
    local t = m.auras[key]
    if t == false then return "unknown" end
    if not t or t > 0 and t <= self.now then
        return m.known and "missing" or "unknown"
    end
    if t > 0 and t - self.now < self.cfg.threshold * 60 then return "soon" end
    return "ok"
end

local owners = {}
local sorting
local function Earlier(a, b)
    local ta, tb = A.byId[a].auras[sorting], A.byId[b].auras[sorting]
    if ta == tb then return a < b end
    return ta < tb
end

local function NextTime(due, status, t)
    if t and t > 0 and (status == "ok" or status == "soon") then
        local boundary = status == "soon" and t or t - A.cfg.threshold * 60 + 0.01
        if not due or boundary < due then return boundary end
    end
    return due
end

-- 一批内同一个增益只重算一次，保留其他增益的最近唤醒时间。
function A:Retime()
    local due
    self.stats.retimes = self.stats.retimes + 1
    for _, key in ipairs(self.keys) do
        local s = self.state[key]
        if s.retime then
            s.retime, s.deadline = nil, nil
            for _, m in ipairs(self.members) do
                local t = m.auras[key]
                if t and t > 0 then
                    s.deadline = NextTime(s.deadline, self:Condition(m, key), t)
                end
            end
        end
        if s.deadline and (not due or s.deadline < due) then due = s.deadline end
    end
    self.deadline = due
end

-- 未上报技能的在线同职业仍是候选。离线、明确未学和根本没有这个职业要分别提示。
local function Supply(key)
    local class = A.buffs[key].class
    local result = "absent"
    for _, m in ipairs(A.members) do
        if m.class == class then
            if m.online then
                local spell = m.skills[key]
                if spell and spell > 0 then return "available" end
                if not spell then result = "unverified"
                elseif result ~= "unverified" then result = "unlearned" end
            elseif result == "absent" then result = "offline" end
        end
    end
    return A.incomplete and result ~= "unverified" and "incomplete" or result
end

local function CheckProviders()
    A.stats.rosterChecks = A.stats.rosterChecks + 1
    wipe(A.unavailableKeys)
    for _, key in ipairs(A.keys) do
        local s = A.state[key]
        s.supply = A.enabled[key] and Supply(key) or nil
        s.blocked = s.supply ~= "available" and s.supply ~= "unverified"
        if s.supply and s.blocked then
            -- 无人能加时，不能用空的祝福分配表推断该项没有适用职业。
            for _, m in ipairs(A.members) do
                if A:Target(nil, m, key) then
                    A.unavailableKeys[#A.unavailableKeys + 1] = key
                    break
                end
            end
        end
    end
end

-- 光环增删和临期变化不重新判断阵容。
function A:Summarize(aurasOnly)
    if not aurasOnly then CheckProviders() end
    local due
    wipe(self.visibleKeys)
    self.stats.passes = self.stats.passes + 1
    for _, key in ipairs(self.keys) do
        local s = self.state[key]
        wipe(s.owners)
        wipe(s.soon)
        wipe(s.missing)
        wipe(s.unknown)
        wipe(owners)
        s.targets = 0
        s.retime, s.deadline = nil, nil
        if self.enabled[key] and not s.blocked then
            for _, m in ipairs(self.members) do
                local status = self:Condition(m, key)
                if status then
                    s.targets = s.targets + 1
                    local owner = self:Owner(self.live, m, key)
                    if owner and not owners[owner] then
                        s.owners[#s.owners + 1], owners[owner] = owner, true
                    end
                    local list = s[status]
                    if list then list[#list + 1] = m.id end
                    s.deadline = NextTime(s.deadline, status, m.auras[key])
                end
            end
            if #s.soon > 1 then
                sorting = key
                table.sort(s.soon, Earlier)
            end
            if s.targets > 0 then self.visibleKeys[#self.visibleKeys + 1] = key end
            if s.deadline and (not due or s.deadline < due) then due = s.deadline end
        end
    end
    self.deadline = due
end
