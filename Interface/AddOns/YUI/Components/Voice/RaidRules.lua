local _, namespace = ...
local YUI = _G.YUI or namespace
local S = YUI and YUI.Sound
if not (YUI and YUI.IsForever and S) or S.RaidRules then return end

local R = { active = {}, native = {}, status = {}, previewOwner = {}, caller = false }
S.RaidRules = R
local effects = { tone = 'sfx-sonar-double', bell = 'sfx-bell-bright', alarm = 'sfx-alarm-double' }
local activeEdges = { cast=true, timer=true, phase=true, derived=true, bossAura=true }

-- Use the same bundled files for preview, queued calls and native aura bindings.
-- Resolve once after the Forever catalog has applied its client filter.
local commonClips = S.RuleModel and S.RuleModel.RAID_COMMON_CLIPS or {}
local commonFiles = {}
if S.ResolveEntry then
    local options = { packId='yui.default', fallbackTTS=false }
    for _, id in ipairs(commonClips) do
        local sound = S:ResolveEntry(id, options)
        if sound and sound.kind == 'file' then
            commonFiles[id] = sound.value:match('([^/\\:]+%.ogg)$')
        end
    end
end

local function MatchesRecommended(uid, clip)
    local name = commonFiles[clip] or (effects[clip] and clip)
    return name and S.RaidClips and name == S.RaidClips[uid]
end

local function Native(item)
    return item.source == 'aura' or item.source == 'otherTank'
end

-- 仅限坦克的指令不能被旧职责覆盖或团长、助理全听放宽。
local function TankOnly(item)
    return item.tankOnly == true or item.source == 'otherTank'
end

local function Playable(item)
    return item and item.visualOnly ~= true and type(item.voice) == 'string' and item.voice ~= ''
end

local function Verified(item)
    return Playable(item) and item.status ~= 'verify' and (Native(item) or activeEdges[item.source])
end

local function Item(uid)
    return R.provider and R.provider:Get(uid)
end

local function CanIncrease()
    local api = YUI.API and YUI.API.Sound
    return api and api.SupportsRaidAuraIncrease and api.SupportsRaidAuraIncrease() == true or false
end

local function Effective(item, override)
    local enabled = Verified(item) and item.audio == true or false
    if override.enabled ~= nil then enabled = override.enabled end
    local clip = override.clip
    if not clip or MatchesRecommended(item.uid, clip) then clip = 'native' end
    local defaultTrigger = S.RuleModel:DefaultRaidTrigger(item.uid, item)
    return { enabled = enabled, clip = clip,
        trigger = defaultTrigger and (override.trigger or defaultTrigger), defaultTrigger = defaultTrigger,
        roles = TankOnly(item) and 'T' or override.roles or item.audioWho or item.who or 'ALL',
        lead = item.source == 'timer' and (override.lead or item.soundLead or item.lead or 0) or nil,
        throttle = override.throttle or item.throttle or 0 }
end

function R:ReadEffective(uid)
    local item = Item(uid)
    if not item then return nil, 'unknown-raid-rule' end
    if item.visualOnly == true then return nil, 'raid-source-unavailable' end
    local store = S.RuleStore
    if not (store and store.ReadRaid) then return nil, 'raid-storage-unavailable' end
    local overrides, version = store:ReadRaid(uid)
    if not overrides then return nil, version end
    local result = Effective(item, overrides)
    if result.trigger then result.canIncrease = CanIncrease() end
    local state = self.status[uid]
    result.revision = version
    result.registered = state and state.registered or 0
    result.requested = state and state.requested or 0
    result.issue = state and state.issue or self.issue
    return result
end

function R:IsEnabled()
    return S.IsRaidMonitorEnabled ~= nil and S:IsRaidMonitorEnabled() == true
end

function R:SetEnabled(value)
    if not S.SetRaidMonitorEnabled then return nil, 'sound-unavailable' end
    return S:SetRaidMonitorEnabled(value)
end

-- Only catalog keys reach this resolver. A profile cannot supply a file path.
function R:ResolveClip(key)
    local name = commonFiles[key] or (S.RaidClips and S.RaidClips[key])
    if type(key) == 'string' and not commonFiles[key] then
        local item = Item(key:match('^(.+):removed$') or key)
        -- 旧机制退出目录且不再映射录音时，不要把残留请求降级成提示音。
        if not item and not name then return nil, 'unknown-raid-rule' end
        if item and item.visualOnly == true then return nil, 'raid-source-unavailable' end
    end
    local assets = YUI.Assets
    local kind, file
    if S.Resolve then kind, file = S:Resolve('system:' .. (effects[name] or effects.tone)) end
    local tone = kind == 'file' and { kind = kind, value = file } or nil
    if type(name) == 'string' and name:match('^[^/\\:]+%.ogg$') and assets and assets.Bundle then
        local path = assets:Bundle('voice-default', name)
        if path then return { kind = 'file', value = path, notificationFallback = tone } end
    end
    if tone then return tone end
    return nil, 'aura-sound-file-required'
end

local function Selection(item, clip, removed)
    if item.testTargetAura and clip == 'native' then return { kind = 'system', value = effects.alarm } end
    if clip == 'native' or (removed and commonFiles[clip]) then
        return { kind = 'raidClip', value = removed and item.uid .. ':removed' or item.uid }
    elseif commonFiles[clip] then
        return { kind = 'raidClip', value = clip }
    elseif effects[clip] then
        return { kind = 'system', value = effects[clip] }
    elseif clip == 'tts' and not Native(item) then
        -- 推荐音效的文案只有“提示音”，手动选朗读时改读机制名称。
        local effect = S.RaidClips and effects[S.RaidClips[item.uid]]
        return { kind = 'tts', value = effect and item.name or item.voice }
    end
end

function R:Choices(uid)
    local item, out = Item(uid), {}
    if not Playable(item) then return out end
    local loc = YUI.Locale and YUI.Locale:Get('Core') or {}
    out[1] = { value = 'native', text = loc['sound.center.voiceRecommended'] or item.voice }
    local general = loc['sound.center.general']
    for _, id in ipairs(commonClips) do
        if commonFiles[id] and not MatchesRecommended(uid, id) then
            local label = S:GetEntryLabel(id)
            out[#out+1] = { value = id, text = general and general .. ' · ' .. label or label }
        end
    end
    for _, clip in ipairs({'tone','bell','alarm'}) do
        local def = S.systemSounds and S.systemSounds[effects[clip]]
        if def and def.file and not MatchesRecommended(uid, clip) then
            out[#out + 1] = {value = clip, text = loc[def.labelKey] or def.label}
        end
    end
    if not Native(item) and S.Runtime and S.Runtime.tts and S.Runtime.tts.api and S.Runtime.tts.api.SpeakText then
        out[#out + 1] = {value = 'tts', text = loc['sound.center.tts'] or 'TTS'}
    end
    return out
end

function R:PatchMany(changes)
    local store = S.RuleStore
    if not (store and store.ReadRaid and store.BeginEdit and store.CommitEdit) then return nil, 'raid-storage-unavailable' end
    if type(changes) ~= 'table' then return nil, 'invalid-raid-rule' end
    local token, why = store:BeginEdit()
    if not token then return nil, why end
    local rows, changed = token.raid or {}, false
    for uid, patch in pairs(changes) do
        local item = Item(uid)
        if not item or type(patch) ~= 'table' then return nil, 'invalid-raid-rule' end
        if item.visualOnly == true then return nil, 'raid-source-unavailable' end
        local old = rows[uid]
        if patch.reset == true then
            for key in pairs(patch) do if key ~= 'reset' then return nil, 'invalid-raid-rule' end end
            if old then rows[uid], changed = nil, true end
        else
            if TankOnly(item) and patch.roles ~= nil and patch.roles ~= 'T' then return nil, 'invalid-raid-rule' end
            local valid, code = S.RuleModel:NormalizeRaidOverrides({[uid]=patch}, nil, self.provider)
            if not valid then return nil, code end
            if not Verified(item) then return nil, 'raid-source-unavailable' end
            if (patch.trigger == 'auraApplicationsIncreased' or patch.trigger == 'auraAddedOrIncreased')
                and not CanIncrease() then
                return nil, 'aura-sound-unavailable'
            end
            local row, defaults = old or {}, Effective(item, {})
            for key, value in pairs(patch) do
                if value == defaults[key] then value = nil end
                if row[key] ~= value then row[key], changed = value, true end
            end
            rows[uid] = next(row) and row or nil
        end
    end
    if not changed then return true end
    token.raid = rows
    -- Commit emits the shared rules event after the whole batch is installed.
    return store:CommitEdit(token, token.rules)
end

function R:Patch(uid, patch)
    if type(uid) ~= 'string' or type(patch) ~= 'table' then return nil, 'invalid-raid-rule' end
    return self:PatchMany({[uid]=patch})
end

function R:StopPreview()
    local runtime = S.Runtime
    if runtime and runtime.playback then runtime.playback:CancelOwner(self.previewOwner) end
end

function R:Preview(uid)
    if not self:IsEnabled() then return nil, 'sound-disabled' end
    local item = Item(uid)
    if not Playable(item) or not (S.Runtime and S.Runtime.active and S.Submit) then return nil, 'sound-unavailable' end
    local row, why = self:ReadEffective(uid)
    if not row then return nil, why end
    local selection = Selection(item, row.clip)
    if not selection then return nil, 'aura-sound-file-required' end
    self:StopPreview()
    return S:Submit(self.previewOwner, uid, selection, true)
end

-- The extra feed is limited to team signals. Personal targets, auras, tank
-- handoffs and assigned duties still use the player's own eligibility.
function R:CanCall(item)
    if not Verified(item) or TankOnly(item) or item.personal or item.requiresAssignment then return false end
    local source, edge = item.source, item.edge
    return source == 'cast' and edge ~= 'firstOrPersonal' or source == 'timer' or source == 'bossAura'
        or source == 'phase' or source == 'derived' and
            (edge == 'otherAuraAdded' or edge == 'bothHealthPublic' or edge == 'addPresent')
end

local function Accepts(item, row, ctx, caller)
    if TankOnly(item) then return ctx.role == 'T' end
    local who, role = row.roles, ctx.role
    return who == 'ALL' or (role == 'T' or role == 'H' or role == 'D') and who:find(role, 1, true) ~= nil
        or caller and R:CanCall(item)
end

function R:WantsEvent(item)
    local owner = self.active[item.uid]
    if item.testTargetAura then
        local state = self.status[item.uid]
        if state and state.registered > 0 then return false end
    end
    return owner ~= nil and owner.item == item and item.visualOnly ~= true
end

local function AddNative(requests, members, item, row, unit, event, file, channel, overridden)
    local ids = item.ids or {item.id}
    for _, id in ipairs(ids) do
        if type(id) == 'number' and id > 0 and id % 1 == 0 then
            local slot = event .. ':' .. unit .. ':' .. id
            local wanted = { raid=true, native=false, uid=item.uid, event=event, unit=unit,
                spellID=id, file=file, channel=channel, throttle=row.throttle, overridden=overridden,
                options={throttleSeconds=row.throttle, confirmedOtherTank=item.source=='otherTank'} }
            if event == 'auraApplicationsIncreased' and not CanIncrease() then
                -- An older embedded Core may only recognize Added and Removed.
                wanted.file, wanted.resourceIssue = nil, 'aura-sound-unavailable'
            elseif not file then wanted.resourceIssue = 'aura-sound-file-required' end
            local member = {slot=slot, wanted=wanted}
            -- 全副本预注册仍按原规则工作，逐槽状态仅分配给当前首领的两位副坦。
            local ctx = R.context
            if item.source == 'otherTank' and ctx and ctx.boss == item.boss and ctx.otherTanks
                and (unit == ctx.otherTanks[1] or unit == ctx.otherTanks[2]) then member.trackUnit = true end
            members[#members+1] = member
            local previous = requests[slot]
            if not previous or overridden and not previous.overridden
                or overridden == previous.overridden and item.uid < previous.uid then requests[slot] = wanted end
        end
    end
end

local function NativeFile(item, clip, prefs, removed)
    local selection = Selection(item, clip, removed)
    local resource = selection and S.Runtime:Resolve(selection, prefs)
    return resource and resource.kind == 'file' and resource.value or nil
end

local function CompileNative(requests, members, item, row, ctx, prefs, overridden)
    local units = item.source == 'otherTank' and ctx.otherTanks or nil
    if item.source == 'otherTank' and not units then return end
    local function Edge(event, file)
        if units then
            for _, unit in ipairs(units) do AddNative(requests,members,item,row,unit,event,file,prefs.channel,overridden) end
        else
            AddNative(requests,members,item,row,item.testTargetAura and 'target' or 'player',
                event,file,prefs.channel,overridden)
        end
    end
    local file = NativeFile(item, row.clip, prefs, false)
    if row.trigger == 'auraAddedOrIncreased' then
        -- 两个原生事件各有句柄，增层能力缺失时仍保留获得提醒。
        Edge('auraAdded', file)
        Edge('auraApplicationsIncreased', file)
    else
        Edge(row.trigger or 'auraAdded', file)
    end
    if type(item.removedVoice) == 'string' and item.removedVoice ~= '' then
        Edge('auraRemoved', NativeFile(item, row.clip, prefs, true))
    end
end

-- Publish actual handles, including failures which still occupy a retired slot.
local function AddResult(state, registered, issue)
    state.requested = state.requested + 1
    if registered then state.registered = state.registered + 1
    elseif issue == 'aura-sound-conflict' or not state.issue then state.issue = issue end
end

local function Changed(a,b)
    if not a or not b then return a ~= b end
    return a.issue ~= b.issue or a.registered ~= b.registered or a.requested ~= b.requested
end

-- 仅提供已编译的注册结果，不重读配置，也不把句柄、音频路径传给反馈。
function R:BindingStatus(uid, unit)
    local state = self.status[uid]
    if unit then state = state and state.units and state.units[unit] end
    return state and state.requested or 0, state and state.registered or 0, state and state.issue or self.issue
end

function R:PublishAuras(_, desired, registrations, same)
    local states = {}
    for _, member in ipairs(self.native) do
        local slot, wanted = member.slot, member.wanted
        local state = states[wanted.uid] or {requested=0, registered=0}
        states[wanted.uid] = state
        local winner, actual = desired[slot], registrations[slot]
        local issue
        if not same(winner, wanted) then issue = 'aura-sound-conflict'
        elseif not same(actual, wanted) then
            issue = winner.resourceIssue or winner.issue or 'aura-sound-registration-pending'
        end
        AddResult(state, not issue, issue)
        if member.trackUnit then
            state.units = state.units or {}
            local peer = state.units[wanted.unit] or {requested=0, registered=0}
            state.units[wanted.unit] = peer
            AddResult(peer, not issue, issue)
        end
    end
    for slot, actual in pairs(registrations) do
        if actual.uid and not same(desired[slot], actual) then
            local state = states[actual.uid] or {requested=0, registered=0}
            state.issue = 'aura-sound-removal-failed'
            states[actual.uid] = state
        end
    end
    local old, changed = self.status, false
    self.status = states
    for uid, state in pairs(states) do
        local prior = old[uid]
        if Changed(prior, state) then changed = true; break end
        if state.units and prior.units then
            for token, peer in pairs(state.units) do
                if Changed(prior.units[token],peer) then changed = true; break end
            end
            if changed then break end
        end
    end
    if not changed then for uid in pairs(old) do if not states[uid] then changed=true; break end end end
    if changed and YUI.Event then YUI.Event:Emit('YUI_SOUND_BINDING_STATUS_CHANGED') end
    return next(states) ~= nil
end

local function CompileEvents(active, boss, ctx, rows, caller, watching)
    for _, item in ipairs(boss.items) do
        if (not watching or item.raidWide) and not Native(item) and Verified(item) then
            local row = Effective(item, rows[item.uid] or {})
            if row.enabled and Accepts(item, row, ctx, caller) then
                local old = R.active[item.uid]
                if old and old.epoch == ctx.epoch and old.clip == row.clip and old.item == item
                    and old.throttle == row.throttle then
                    active[item.uid] = old
                else
                    active[item.uid] = {item=item, epoch=ctx.epoch, clip=row.clip,
                        throttle=row.throttle, sound=Selection(item,row.clip)}
                end
            end
        end
    end
end

local function PlayerDead(ctx)
    if ctx.dead then return true end
    -- 退战后没有首领战的死亡快照。释放灵魂也会收到 PLAYER_ALIVE。
    local events = YUI.API and YUI.API.SoundEvents
    if not ctx.boss and events and events.Dead then return events.Dead('player') end
    local unit = YUI.API and YUI.API.Unit
    return unit and unit.IsDead and unit.IsDead('player') or false
end

-- 倒地不拆本团本已生效的本人和换坦声音。名单与开关重新核对，
-- 只沿用同一槽的原句柄，不能新装，也不能让死亡清除效果触发消失音。
local function KeepRaidHandles(aura, requests, members)
    for slot, wanted in pairs(requests) do
        if (wanted.unit ~= 'player' and not wanted.options.confirmedOtherTank)
            or (wanted.event ~= 'auraAdded' and wanted.event ~= 'auraApplicationsIncreased')
            or not aura:HasRaidHandle(slot, wanted) then requests[slot] = nil end
    end
    for i = #members, 1, -1 do
        if not requests[members[i].slot] then
            members[i] = members[#members]
            members[#members] = nil
        end
    end
end

function R:Refresh(callerOnly, playerDied)
    local runtime, ctx = S.Runtime, self.context
    if callerOnly and not ctx then return end
    local enabled = self:IsEnabled()
    local prefs = enabled and ctx and runtime and runtime.active and S:GetPreferences()
    local raid = ctx and self.provider and self.provider:GetRaid(ctx.map)
    local aura = runtime and runtime.auraPlayback
    local enabledHere = raid and prefs and prefs.enabled
    local dead = playerDied or enabledHere and PlayerDead(ctx)
    local playable = enabledHere and dead == false
    local watching = enabledHere and dead and ctx.dead and ctx.watchRaid and ctx.boss and ctx.epoch
    -- 两个死亡回调先后顺序不固定。战斗、地图或职责变化时不沿用旧注册。
    local prior = self.nativeContext
    local retain = enabledHere and dead and not callerOnly and aura and aura.raidOwner == self
        and prior and ctx.boss and ctx.epoch and prior.epoch == ctx.epoch and prior.map == ctx.map
        and prior.boss == ctx.boss and prior.role == ctx.role
    local caller = playable and ctx.rank and S.IsRaidCallerEnabled and S:IsRaidCallerEnabled(ctx.rank) or false
    if callerOnly and self.caller == caller then return end
    local rows, why
    if (playable or retain or watching) and S.RuleStore and S.RuleStore.ReadRaid then rows, why = S.RuleStore:ReadRaid() end
    self.issue = playable and not rows and (why or 'raid-storage-unavailable') or nil
    self.resumePending = enabled and ctx and not playable or nil
    self.caller = caller and rows ~= nil
    local active, requests, members = {}
    if not callerOnly then requests, members = {}, {} end
    if rows then
        for _, boss in ipairs(raid.bosses) do
            local current = boss.boss == ctx.boss
            if current and (playable or watching) then CompileEvents(active, boss, ctx, rows, caller, watching) end
            -- Rank never grants a player aura or another tank's handoff.
            if not callerOnly and (playable or retain and not boss.practice) then
                for _, item in ipairs(boss.items) do
                    -- A manual practice pull may have no public caster identity.
                    -- Keep the event owner as fallback only if binding fails.
                    local targetTest = boss.practice and current and item.testTargetAura
                    if (Native(item) or targetTest) and Verified(item)
                        and (playable or item.source == 'aura' and not item.helpful or item.source == 'otherTank') then
                        local override = rows[item.uid]
                        local row = Effective(item, override or {})
                        if row.enabled and Accepts(item, row, ctx, false) then
                            CompileNative(requests,members,item,row,ctx,prefs,override ~= nil)
                        end
                    end
                end
            end
        end
    end
    self:ReplaceActive(active, not enabled or dead)
    if callerOnly then return end
    if retain then KeepRaidHandles(aura, requests, members) end
    self.native = members
    self.nativeContext = #members > 0 and ctx or nil
    if aura and aura.SyncRaid then aura:SyncRaid(requests, self, dead)
    elseif #members > 0 then self.status, self.issue = {}, 'aura-sound-unavailable' end
end

function R:ReplaceActive(active, stopPreview)
    local playback = S.Runtime and S.Runtime.playback
    if playback and (stopPreview or next(self.active)) then
        -- Retire the entire batch before the shared queue can start another cue.
        playback:Hold(self)
        if stopPreview then self:StopPreview() end
        for uid, owner in pairs(self.active) do
            if owner ~= active[uid] then playback:CancelOwner(owner) end
        end
        playback:ReleaseHold(self)
    end
    self.active = active
end

function R:Suspend(playerDied)
    if playerDied and self.context and self.context.boss then
        self:Refresh(false, true)
        return true
    end
    self:ReplaceActive({}, true)
    self.caller = false
    self.native, self.nativeContext = {}, nil
    self.resumePending = self.context ~= nil
end

-- Fail closed. Do not call the failed compiler again, clear other sound owners,
-- or leave the shared queue held if a raid cancellation failed mid-batch.
function R:Quarantine()
    local runtime, active = S.Runtime, self.active
    self.context, self.nativeContext, self.resumePending, self.caller = nil, nil, nil, false
    self.active, self.native, self.status = {}, {}, {}
    local playback = runtime and runtime.playback
    if playback then
        pcall(playback.Hold, playback, self)
        pcall(playback.CancelOwner, playback, self.previewOwner)
        for _, owner in pairs(active) do pcall(playback.CancelOwner, playback, owner) end
        pcall(playback.ReleaseHold, playback, self)
    end
    local aura = runtime and runtime.auraPlayback
    if aura and (aura.raidOwner or aura.raid) then
        aura.raid, aura.raidOwner = nil, nil
        pcall(aura.Install, aura, true)
    end
end

function R:SetProvider(provider)
    if self.provider == provider then return end
    self.provider = provider
    if provider then
        if provider.Ensure then provider:Ensure() end
    else self.context = nil end
    self:Refresh()
    self:StopPreview()
end

function R:SetContext(ctx, rankOnly)
    local caller = self.caller
    self.context = ctx
    self:Refresh(rankOnly)
    if self.caller ~= caller and YUI.Event then YUI.Event:Emit('YUI_SOUND_BINDING_STATUS_CHANGED') end
end

-- A nearby unconfirmed long cast may request only this shared warning sound.
-- Keep it on the normal owner, channel and throttle, never the spoken order.
local warningTone = { kind = 'system', value = effects.alarm }
function R:Notify(item, edge)
    local owner = item and self.active[item.uid]
    if not owner or owner.item ~= item or item.visualOnly == true or not owner.sound
        or not (S.Runtime and S.Runtime.active and S.Submit) then return false end
    -- The encounter runtime confirms and correlates alternate public casts
    -- (e.g. Deep Breath and Putrefaction) with their primary edge.
    local candidate = edge == 'novaTone' and item.uid == '249.1084.nova'
    -- 笼罩落地只响警示音。共用声音开关、职责和队列，单独限频，不重读准备口令。
    if edge == 'success' and item.uid == '3052.3490.veil' then
        local now = GetTime()
        if owner.nextImpact and now < owner.nextImpact then return false, 'throttled' end
        local ok, why = S:Submit(owner, item.uid .. ':impact', warningTone)
        if ok then owner.nextImpact = now + owner.throttle end
        return ok, why
    end
    if not candidate and edge ~= item.source and not (edge == 'cast' and item.castIDs and #item.castIDs > 0) then return false end
    local now = GetTime()
    if owner.nextAt and now < owner.nextAt then return false, 'throttled' end
    local ok, why = S:Submit(owner, item.uid, candidate and warningTone or owner.sound)
    if ok and owner.throttle > 0 then owner.nextAt = now + owner.throttle end
    return ok, why
end
