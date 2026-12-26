local _, YUI = ...
YUI = _G.YUI or YUI
local S = YUI and YUI.Sound
if not S then return end
local A = {}; A.__index = A; S.AuraPlayback = A
local TASK, DELAY, RETRY_DELAY, MAX_RETRIES = 'aura-sync', 0.5, 0.1, 3

local function Same(a, b)
    return a and b and a.native == b.native and a.event == b.event and a.unit == b.unit
        and a.spellID == b.spellID and a.file == b.file and a.channel == b.channel
        and a.resourceIssue == b.resourceIssue and a.throttle == b.throttle
end

function A.New(api, monitor, event, resolve)
    return setmetatable({ api = api, monitor = monitor, event = event, resolve = resolve,
        skills = {}, desired = {}, registrations = {}, retries = 0 }, A)
end

function A:Listen(enabled)
    if enabled and not self.listening and self.event then
        self.event:On('PLAYER_REGEN_ENABLED', 'OnRegen', self, { moduleId = 'sound.aura-playback' })
        if YUI.IsForever and S.RaidRules then
            self.event:On('ADDON_RESTRICTION_STATE_CHANGED', 'OnRegen', self, { moduleId = 'sound.aura-playback' })
        end
        self.listening = true
    elseif not enabled and self.listening then
        self.event:OffOwner(self)
        self.listening = nil
    end
end

-- Bindings can be replaced without replacing their engine-owned sound handles.
function A:Publish()
    local families = {}
    for _,wanted in pairs(self.skills) do
        if (wanted.binding.rule.trigger.extension=='boiling-point' or wanted.binding.rule.trigger.extension=='bone-shield') then wanted.binding.issue=nil end
    end
    for key, wanted in pairs(self.skills) do
        local active = self.registrations[wanted.slot or key]
        if wanted.family then
            local state = families[wanted.binding] or { registered = true }
            families[wanted.binding] = state
            state.registered = state.registered and active ~= nil and Same(active, wanted)
            state.issue = state.issue or wanted.resourceIssue or wanted.issue
        else
        local binding = wanted.binding
        local oldIssue,oldRegistered=binding.auraPlaybackIssue,binding.directAuraRegistered
        local shadowed = wanted.slot and self.desired[wanted.slot] ~= wanted and
            (wanted.native or not Same(self.desired[wanted.slot], wanted))
        local blocked = not wanted.native or active ~= nil or shadowed
        if not blocked and binding.fallbackRequired then
            local sequence = binding.handle.source.state.sequence
            if not (issecretvalue and issecretvalue(sequence)) and type(sequence) == 'number' then
                binding.nativeSequence = sequence
            end
        end
        binding.fallbackRequired = blocked or nil
        binding.directAuraID = active and active.id or nil
        local issue=shadowed and 'aura-sound-conflict' or wanted.resourceIssue or wanted.issue
        binding.directAuraRegistered=not wanted.native and active~=nil and Same(active,wanted) or nil
        if binding.nativeAuraUnit and not issue and not binding.directAuraRegistered then
            issue='aura-sound-registration-pending'
        end
        binding.auraPlaybackIssue=issue
        if binding.rule.trigger.extension=='boiling-point' or binding.rule.trigger.extension=='bone-shield' then binding.issue=binding.issue or issue
        else
            local state=binding.handle.source.state
            binding.issue=issue or state.issue or not binding.nativeAuraUnit and state.nativeIdentityUnknown
                and 'native-aura-binding-unavailable' or nil
        end
        if binding.nativeAuraUnit and (oldIssue~=issue or oldRegistered~=binding.directAuraRegistered)
            and self.event and self.event.Emit then
            -- Registration is output state, not a change to the monitored source.
            self.event:Emit('YUI_SOUND_BINDING_STATUS_CHANGED',binding.sourceKey)
        end
        end
    end
    for binding, state in pairs(families) do
        local oldIssue, oldRegistered = binding.auraPlaybackIssue, binding.directAuraRegistered
        local issue = state.issue or not state.registered and 'aura-sound-registration-pending' or nil
        binding.fallbackRequired = true
        binding.directAuraID = nil
        binding.directAuraRegistered = state.registered or nil
        binding.auraPlaybackIssue, binding.issue = issue, issue
        if (oldIssue ~= issue or oldRegistered ~= binding.directAuraRegistered)
            and self.event and self.event.Emit then
            self.event:Emit('YUI_SOUND_BINDING_STATUS_CHANGED', binding.sourceKey)
        end
    end
    if self.raidOwner then
        local ok, pending = S:RunRaidCallback(self.raidOwner.PublishAuras, self.raidOwner,
            self.raid, self.desired, self.registrations, Same)
        if not ok then return end
        -- Keep reporting failed removals until the last retired handle is gone.
        if not self.raid and not pending then self.raidOwner = nil end
    end
end

function A:Schedule(delay)
    local ok, code = self.monitor:ScheduleTask(self, TASK, GetTime() + delay, A.Reconcile)
    self.scheduled = ok and true or nil
    if not ok then
        self.lastIssue = code
        self:Listen(true)
    end
end

function A:OnRegen()
    self.retries = 0
    self:Listen(false)
    self:Schedule(DELAY)
end

function A:Reconcile()
    self.scheduled = nil
    local failed, pending, removalFailed, issue = false, nil, false, nil
    local blockedRaid, unconfirmedTank
    for key, active in pairs(self.registrations) do
        local wanted = self.desired[key]
        if not wanted or wanted.native or not Same(active, wanted) then
            if self.api.RemoveAura and self.api.RemoveAura(active.id) then
                self.registrations[key] = nil
            else
                failed, removalFailed = true, true
                if active.uid then
                    blockedRaid = blockedRaid or {}
                    blockedRaid[active.uid] = true
                end
                if wanted then wanted.issue = 'aura-sound-removal-failed' end
            end
        end
    end
    for key, wanted in pairs(self.desired) do
        if not wanted.native and wanted.file and not self.registrations[key] then
            local id, code
            if wanted.raid and blockedRaid and blockedRaid[wanted.uid] then
                code = 'aura-sound-removal-failed'
            elseif wanted.raid and self.retries > 0 and (wanted.issue == 'aura-sound-combat-pending'
                or wanted.issue == 'aura-sound-restriction-pending') then
                -- 旧槽注销重试不必重查整团待装项。解限事件会重置重试计数。
                code = wanted.issue
            elseif not self.api.RegisterAura or wanted.raid and not self.api.SupportsRaidAura then
                code = 'aura-sound-unavailable'
            else
                id, code = self.api.RegisterAura(wanted.event, wanted.unit, wanted.spellID, wanted.file,
                    wanted.channel, wanted.options)
            end
            if not (issecretvalue and issecretvalue(id)) and type(id)=='number' and id>=0 and id<math.huge and id%1==0 then
                self.registrations[key] = { id = id, event = wanted.event, unit = wanted.unit,
                    spellID = wanted.spellID, file = wanted.file, channel = wanted.channel, native = false,
                    throttle = wanted.throttle, raid = wanted.raid, uid = wanted.uid }
                wanted.issue = nil
            else
                wanted.issue = code or 'aura-sound-registration-failed'
                if code == 'aura-sound-combat-pending' or code == 'aura-sound-restriction-pending' then pending = code
                elseif wanted.raid and code == 'aura-sound-tank-unconfirmed' then
                    unconfirmedTank, issue = true, code
                elseif wanted.issue == 'aura-sound-registration-failed' then failed = true
                else issue = wanted.issue end
            end
        elseif self.registrations[key] and Same(self.registrations[key], wanted) then
            wanted.issue = nil
        elseif wanted.native and not self.registrations[key] then
            wanted.issue = nil
        end
    end
    self.lastIssue = removalFailed and 'aura-sound-removal-failed'
        or pending or failed and 'aura-sound-registration-failed' or issue
    -- 名单可能早于可公开的坦克身份。只延后核验一次，仍不明确就等下次名单刷新。
    -- 新槽等待脱战不应阻止旧团本槽注销，否则换位后可能继续为错误的队友发声。
    self:Listen(pending or failed)
    local retry = blockedRaid or not pending and (failed or unconfirmedTank and self.retries == 0)
    if retry and self.retries < MAX_RETRIES then
        self.retries = self.retries + 1
        self:Schedule(RETRY_DELAY)
    elseif not failed and not pending then
        self.retries = 0
    end
    self:Publish()
    return self.lastIssue == nil, self.lastIssue
end

function A:Clear(keepRaid)
    local changed = next(self.desired) ~= nil
    if not changed and next(self.registrations) and self.lastIssue then
        self:Listen(true)
        return nil, self.lastIssue
    end
    for _, wanted in pairs(self.skills) do
        wanted.binding.directAuraID = nil
        wanted.binding.directAuraRegistered = nil
        -- Keep retired bindings gated while cleanup is pending.
        wanted.binding.fallbackRequired = true
    end
    self.skills = {}
    if keepRaid and self.raid then return self:Install(true) end
    self.desired, self.raid = {}, nil
    if changed then self.retries = 0 end
    self.monitor:CancelTask(self, TASK)
    self.scheduled = nil
    -- Removal has no registration combat gate; mute/stop attempts cleanup now.
    return self:Reconcile()
end

-- Logical rules can share one client registration. Keep the two input sets
-- independent so a skill refresh cannot discard instance-wide registrations.
local function Slot(wanted)
    return wanted.event .. ':' .. wanted.unit .. ':' .. wanted.spellID
end

function A:Install(immediate)
    local desired, changed = self.skills, false
    if YUI.IsForever and S.RaidRules then
        desired = {}
        for key, wanted in pairs(self.skills) do
            local slot = type(wanted.unit)=='string' and type(wanted.spellID)=='number'
                and not (issecretvalue and issecretvalue(wanted.spellID)) and Slot(wanted) or key
            wanted.slot = slot
            if not desired[slot] or key < desired[slot].skillKey then
                desired[slot], wanted.skillKey = wanted, key
            end
        end
        if self.raid then
            for slot, wanted in pairs(self.raid) do
                if not desired[slot] then desired[slot] = wanted end
            end
        end
    end
    for key, wanted in pairs(desired) do
        local old = self.desired[key]
        if Same(old, wanted) then
            wanted.issue = old.issue
            -- Roster evidence may settle between a delayed attempt and the next snapshot.
            if immediate and wanted.issue=='aura-sound-tank-unconfirmed' then changed=true end
        else changed = true end
    end
    for key in pairs(self.desired) do
        if not desired[key] then changed = true; break end
    end
    self.desired = desired
    if changed then
        self.retries = 0
        if immediate then
            self.monitor:CancelTask(self, TASK)
            return self:Reconcile()
        end
        self:Schedule(DELAY)
    end
    self:Publish()
    return self.lastIssue == nil, self.lastIssue
end

-- 死亡时只能沿用获胜且仍有真实句柄的团本规则。职业规则、待注册、
-- 注销失败的旧槽，以及音频或节流已经改变的槽都不能借此重新注册。
function A:HasRaidHandle(slot, wanted)
    local active = self.registrations[slot]
    return active and active.raid and active.uid == wanted.uid and Same(active, wanted)
        and self.raid and self.raid[slot] == self.desired[slot] and Same(self.raid[slot], wanted)
end

function A:SyncRaid(requests, owner, dead)
    if not next(requests) then
        if not self.raidOwner then return true end
        requests = nil
    end
    self.raid, self.raidOwner = requests, owner
    -- 团本死亡通知可能早于职业停机。合并清场，避免先安装待更新的职业声音再注销。
    if dead and next(self.skills) then return self:Clear(true) end
    return self:Install(true)
end

function A:Sync(bindings, preferences)
    if (YUI.IsRetail ~= true and YUI.IsForever ~= true) or not preferences.enabled then return self:Clear() end
    local desired = {}
    for _, binding in ipairs(bindings) do
        local rule = binding.rule
        if rule.trigger.extension=='bone-shield' then
            binding.fallbackRequired=nil;binding.directAuraID=nil;binding.issue=nil
        elseif rule.trigger.extension=='boiling-point' then
            binding.fallbackRequired=nil;binding.directAuraID=nil;binding.issue=nil
        elseif binding.coldPowerStage == nil and rule.object.kind == 'aura'
            and (rule.trigger.event == 'auraAdded' or rule.trigger.event == 'auraRemoved') then
            binding.fallbackRequired = true
            local source = binding.handle.source
            self.monitor:RefreshSourceNow(source, 'aura-playback-bind', true)
            local nativeSource = source.sourceType and source.sourceType.id == 'native-aura-signal'
            local native = not not (nativeSource and not binding.nativeAuraUnit)
            local key = S.RuleModel:Key(rule)
            local wanted = { binding = binding, native = native, event = rule.trigger.event,
                unit = binding.nativeAuraUnit or rule.object.unit, spellID = binding.nativeAuraUnit and binding.nativeAuraID or nativeSource
                    and source.params and source.params.spellID or rule.object.id, channel = preferences.channel }
            if not native then
                if binding.nativeAuraUnit and source.state.issue then wanted.resourceIssue=source.state.issue
                elseif binding.nativeAuraUnit and rule.trigger.event=='auraRemoved' and (rule.trigger.lossDelay or 0)>0 then
                    wanted.resourceIssue='aura-sound-delay-unavailable'
                else
                    local resource = self.resolve(rule.sound, preferences)
                    if resource and resource.kind == 'file' then wanted.file = resource.value
                    else wanted.resourceIssue = 'aura-sound-file-required' end
                end
            end
            local ids = binding.nativeAuraIDs
            if ids and #ids > 1 then
                for _, id in ipairs(ids) do
                    local member = {}
                    for field, value in pairs(wanted) do member[field] = value end
                    member.spellID, member.family = id, true
                    local memberKey = key .. ':' .. id
                    desired[memberKey] = member
                end
            else
                desired[key] = wanted
            end
        end
    end
    for key, old in pairs(self.skills) do
        if not desired[key] or desired[key].binding ~= old.binding then
            old.binding.directAuraID = nil
            old.binding.directAuraRegistered = nil
            old.binding.fallbackRequired = true
        end
    end
    self.skills = desired
    return self:Install(false)
end
return A
