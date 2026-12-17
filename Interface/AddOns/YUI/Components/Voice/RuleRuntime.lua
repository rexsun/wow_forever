local _, YUI = ...
YUI = _G.YUI or YUI
if not (YUI and YUI.Sound and YUI.Sound.RuleModel) then return end
local Model=YUI.Sound.RuleModel
local Runtime={}
Runtime.__index=Runtime
YUI.Sound.RuleRuntime=Runtime
local function IsReady(binding)
    if binding.sourceType=='class-extra-monitor' then return false end
    return binding.rule.trigger.event=='ready' or binding.rule.trigger.event=='charge'
        and binding.sourceType=='spell-cooldown'
end
local function EffectiveSpellID(object)
    local id=object.id
    local editor=YUI.Sound.EditorModel
    if editor and editor.CanonicalSpellID then id=editor:CanonicalSpellID(id,editor:CurrentSpec()) end
    local api=YUI.API and YUI.API.Spell
    return api and api.GetEffectiveSpellID and api.GetEffectiveSpellID(id) or id
end

-- Temporary, opt-in timing capture. Owned listener/deadline; no saved variables.
local Timing={enabled=false}
YUI.Sound.DebugTiming=Timing
local timingHooks=setmetatable({},{__mode='k'})
local timingProbes={}
local function TimingPublic(value)
    if type(issecretvalue)=='function' and issecretvalue(value) then return nil end
    return value
end
local function TimingFrameSpell(frame)
    if type(frame.GetSpellID)~='function' then return nil end
    local ok,id=pcall(frame.GetSpellID,frame)
    if ok then
        id=TimingPublic(id)
        if type(id)=='number' then return id end
    end
end
local function TimingAvailable(frame)
    if not Timing.enabled then return end
    local id=TimingFrameSpell(frame)
    if Timing:Watches(id) then Timing:Record('native-available',id) end
end
local function TimingProbeDone(frame)
    if Timing:Watches(frame.timingSpellID) and not frame.timingSetting then
        Timing:Record('probe-done',frame.timingSpellID)
    end
end
function Timing:SampleCooldowns()
    if not self.enabled then return end
    local api=C_Spell
    if not (api and type(api.GetSpellCooldown)=='function') then return end
    for id,probe in pairs(self.cooldownProbes or {}) do
        if not self.enabled then break end
        local ok,info=pcall(api.GetSpellCooldown,id)
        info=ok and TimingPublic(info) or nil
        local active,gcd
        if type(info)=='table' and not (issecrettable and issecrettable(info)) then
            active,gcd=info.isActive,info.isOnGCD
        end
        -- Deliberately no fallback: prove that the ignoreGCD=true call itself works.
        local durationOK,duration=false,nil
        if type(api.GetSpellCooldownDuration)=='function' then
            durationOK,duration=pcall(api.GetSpellCooldownDuration,id,true)
        end
        local setOK,shownOK,shown=false,false,nil
        if durationOK and TimingPublic(duration)~=nil then
            probe.timingSetting=true
            setOK=pcall(probe.SetCooldownFromDurationObject,probe,duration,true)
            probe.timingSetting=false
            if setOK then shownOK,shown=pcall(probe.IsShown,probe) end
        end
        self:Record('api-ready-probe',id,active,gcd,durationOK,setOK,shownOK,shown)
    end
end
function Timing:StartCooldownDiagnostics()
    if not self.enabled or not YUI.IsRetail then return end
    self.cooldownProbes={}
    local count=0
    local engine=YUI.Sound.Runtime and YUI.Sound.Runtime.engine
    local candidates={}
    for _,binding in ipairs(engine and engine.bindings or {}) do
        local rule=binding.rule
        local id=TimingPublic(binding.spellID or rule.object.id)
        if rule.object.kind=='spell' and IsReady(binding) and type(id)=='number' then candidates[id]=true end
    end
    local context=YUI.Sound.Runtime and YUI.Sound.Runtime.context
    local registry=context and context.eligibility
    for _,record in pairs(registry and registry.records or {}) do
        local id=TimingPublic(record.id)
        if type(id)=='number' then candidates[id]=true end
    end
    for id in pairs(candidates) do
        if self.enabled and count<32 and CreateFrame and UIParent then
            count=count+1
            local probe=timingProbes[count]
            if not probe then
                probe=CreateFrame('Cooldown',nil,UIParent,'CooldownFrameTemplate')
                probe:SetSize(1,1);probe:SetPoint('TOPLEFT',UIParent,'TOPLEFT',-8,-8)
                probe:SetAlpha(0);probe:EnableMouse(false)
                probe:SetScript('OnCooldownDone',TimingProbeDone)
                timingProbes[count]=probe
            end
            probe.timingSpellID=id
            self.cooldownProbes[id]=probe
            self:Record('probe-watch',id)
        end
    end
    self:Record('probe-coverage',count,32)
    if not self.enabled then return end
    -- Snapshot coverage at Start. Re-run Start after changing the native viewer layout.
    for _,name in ipairs({'EssentialCooldownViewer','UtilityCooldownViewer'}) do
        local viewer=_G[name]
        local pool=viewer and viewer.itemFramePool
        local scanned,matched=0,0
        if pool and type(pool.EnumerateActive)=='function' then
            for frame in pool:EnumerateActive() do
                if not self.enabled then break end
                scanned=scanned+1
                if scanned>512 then break end
                local id=TimingFrameSpell(frame)
                if self:Watches(id) then
                    matched=matched+1
                    local supported=type(frame.TriggerAvailableAlert)=='function' and type(hooksecurefunc)=='function'
                    if supported and not timingHooks[frame] then
                        local ok=pcall(hooksecurefunc,frame,'TriggerAvailableAlert',TimingAvailable)
                        if ok then timingHooks[frame]=true end
                    end
                    self:Record('native-watch',id,name,timingHooks[frame]==true)
                end
            end
        end
        self:Record('native-coverage',name,scanned,matched)
    end
    if self.enabled and count>0 and YUI.Event and YUI.Event.On then
        YUI.Event:On('SPELL_UPDATE_COOLDOWN','SampleCooldowns',self)
        self:SampleCooldowns()
    end
end
local function TimingValue(value)
    if type(issecretvalue)=='function' and issecretvalue(value) then return '<secret>' end
    local kind=type(value)
    if kind=='string' then return value:gsub('[\r\n\t]',' '):sub(1,200) end
    if kind=='number' or kind=='boolean' or kind=='nil' then return tostring(value) end
    return '<'..kind..'>'
end
function Timing:Start()
    self:Finish()
    self.rows={};self.identities=setmetatable({},{__mode='k'});self.serial=0
    self.samples={};self.spells={}
    self.started=GetTime();self.enabled=true;self.stopReason=nil
    self:Record('start','sound-timing-v4')
    local context=YUI.Sound.Runtime and YUI.Sound.Runtime.context
    local registry=context and context.eligibility
    if registry then
        self:Record('eligibility-context',self:Identity(registry),context.spec,YUI.ProductId)
        for key,record in pairs(registry.records) do
            if not self.enabled then break end
            self:WatchSpell(key);self:WatchSpell(record.base);self:WatchSpell(record.id)
            self:Record('eligibility-snapshot',key,self:Identity(registry),record.base,record.id,record.state,record.origin)
        end
    end
    local engine=YUI.Sound.Runtime and YUI.Sound.Runtime.engine
    for _,binding in ipairs(engine and engine.bindings or {}) do
        if not self.enabled then break end
        local rule=binding.rule
        local source=binding.handle and binding.handle.source
        if rule.object.kind=='spell' then
            self.spells[rule.object.id]=true
            if binding.spellID then self.spells[binding.spellID]=true end
            if source and source.params and source.params.chargeSpellID then self.spells[source.params.chargeSpellID]=true end
            for _,id in ipairs(binding.sourceParams and binding.sourceParams.spellIDs or {}) do self:WatchSpell(id) end
        end
        self:Record('binding',self:Identity(binding),rule.id,rule.object.id,rule.trigger.event,
            source and source.key,binding.fallbackRequired,binding.directAuraID,binding.issue)
        self:Record('binding-sound',self:Identity(binding),rule.sound.kind,rule.sound.value)
        local state=source and source.state
        if state then self:Record('binding-state',self:Identity(binding),state.sequence,state.present,state.nativeEvent,state.generation) end
    end
    self:StartCooldownDiagnostics()
    if not self.enabled then return end
    if YUI.Event and YUI.Event.On then YUI.Event:On('UNIT_SPELLCAST_SUCCEEDED','OnCast',self,{unit='player'}) end
    if YUI.Monitor and YUI.Monitor.ScheduleTask then
        local ok=YUI.Monitor:ScheduleTask(self,'debug-timing-stop',GetTime()+600,Timing.Timeout)
        if not ok then self:Finish('capture-schedule-failed') end
    end
end
function Timing:WatchSpell(id)
    if not self.enabled or not self.spells then return end
    id=TimingPublic(id)
    if type(id)=='number' then self.spells[id]=true end
end
function Timing:Finish(reason)
    self.enabled=false
    for _,probe in pairs(self.cooldownProbes or {}) do
        probe.timingSpellID=nil
        if probe.Clear then probe:Clear() end
        probe:Hide()
    end
    self.cooldownProbes=nil
    if reason then self.stopReason=reason end
    if YUI.Event and YUI.Event.OffOwner then YUI.Event:OffOwner(self) end
    if YUI.Monitor and YUI.Monitor.CancelTasks then YUI.Monitor:CancelTasks(self) end
end
function Timing:Timeout() self:Finish('capture-limit') end
function Timing:Watches(spellID)
    if not self.enabled or type(issecretvalue)=='function' and issecretvalue(spellID) then return false end
    return self.spells and self.spells[spellID]==true
end
function Timing:OnCast(_,unit,_,spellID)
    if self:Watches(spellID) then self:Record('cast-success',spellID,unit) end
end
function Timing:Identity(object)
    if not object then return nil end
    local id=self.identities[object]
    if not id then self.serial=self.serial+1;id=self.serial;self.identities[object]=id end
    return id
end
function Timing:Record(stage,...)
    if not self.enabled then return end
    if GetTime()-self.started>=600 or #self.rows>=1200 then
        self:Finish('capture-limit');return
    end
    local fields={string.format('%.3f',GetTime()-self.started),stage}
    for index=1,select('#',...) do fields[#fields+1]=TimingValue(select(index,...)) end
    if stage=='ready-observe' or stage=='ready-mode' or stage:sub(1,4)=='api-'
        or stage=='eligibility-read' or stage=='eligibility-refresh' then
        local key=stage..':'..fields[3]
        local sample=table.concat(fields,'\t',3)
        if self.samples[key]==sample then return end
        self.samples[key]=sample
    end
    self.rows[#self.rows+1]=table.concat(fields,'\t')
end
function Timing:Stop() self:Record('stop');self:Finish() end
function Timing:Export()
    self:Stop()
    local value='YUI sound-timing-v4 (seconds; capture limited to 600s / 1200 rows; '..(self.stopReason or 'manual-stop')..')\n'..table.concat(self.rows or {},'\n')
    if YUI.Settings and YUI.Settings.ShowCopyPopup then
        YUI.Settings:ShowCopyPopup('YUI Sound Timing',value,{multiline=true})
    end
    return value
end
local function TraceBinding(stage,binding,a,b,c,d)
    if not Timing.enabled then return end
    local rule=binding.rule
    Timing:Record(stage,Timing:Identity(binding),rule.id,rule.object.id,rule.trigger.event,a,b,c,d)
end

local function Public(value)
    if type(issecretvalue)=='function' and issecretvalue(value) then return nil end
    return value
end

local function Number(value)
    value=Public(value)
    if type(value)=='number' and value==value and value~=math.huge and value~=-math.huge then return value end
end

local function Boolean(value)
    value=Public(value)
    if type(value)=='boolean' then return value end
end

local Eligibility=YUI.Sound.SpellEligibility

local function EligibleForPlayback(binding,id)
    local allowed,reason=Eligibility.Allows(binding.runtime.context(),binding.rule,id,true)
    TraceBinding('eligibility-playback',binding,allowed,allowed and 'allow' or reason,id)
    return allowed
end

local function Selected(rule,context)
    if rule.enabled==false then return false,'disabled' end
    if rule.specs then
        local found=false
        for _,spec in ipairs(rule.specs) do if context.spec==spec then found=true; break end end
        if not found then return false,'specialization-mismatch' end
    else
        for _,spec in ipairs(rule.exceptSpecs or {}) do if spec==context.spec then return false,'specialization-excluded' end end
    end
    for id,expected in pairs(rule.talents or {}) do
        local actual=context.talents and context.talents[id]
        if actual~=expected then return false,actual==nil and 'talent-unknown' or 'talent-mismatch',id end
    end
    return true
end
Runtime.IsSelected=Selected

function Runtime.New(monitor,resolver,play,context)
    return setmetatable({monitor=monitor,resolver=resolver,play=play,context=context,
        bindings={},enabled=true,readyGeneration=0,stats={observations=0,triggered=0,unknown=0},issues={}},Runtime)
end

function Runtime:IsReadyBinding(binding)
    return (YUI.IsRetail or YUI.IsForever) and type(binding)=='table' and binding.runtime==self
        and binding.rule.object.kind=='spell' and IsReady(binding)
end

function Runtime:IsReadySuppressed()
    if self.readySuppressed and self.resumeReady then self.resumeReady() end
    return self.readySuppressed==true
end

local function DelayedCast(binding)
    binding.pendingCast=nil
    local runtime = binding.runtime
    if binding.active and runtime.enabled then
        runtime.stats.triggered = runtime.stats.triggered + 1
        runtime.play(binding.rule, binding)
    end
end

local function AuraDeadline(binding)
    binding.auraWakeAt = nil
    if binding.active and binding.handle then
        binding.runtime.monitor:RefreshSourceNow(binding.handle.source, 'aura-threshold', true)
    end
end

local function TimerRemaining(binding,key)
    if not binding.active or not binding.runtime.enabled then return end
    local source=binding.handle and binding.handle.source
    local timer=source and source.timers and source.timers[key]
    if not timer or GetTime()>timer.endsAt then return end
    binding.runtime.stats.triggered=binding.runtime.stats.triggered+1
    binding.runtime.play(binding.rule,binding)
end

local function ObserveTimer(binding,state)
    local self,rule=binding.runtime,binding.rule
    local sequence=Number(state.sequence)
    if not sequence or sequence==binding.previous then return end
    binding.previous=sequence
    if state.phase=='reset' then self.monitor:CancelTasks(binding); return end
    if state.phase=='started' and rule.trigger.policy=='restart' then self.monitor:CancelTasks(binding) end
    if not self.enabled then return end
    local fire=state.phase=='started' and rule.trigger.event=='timerStarted'
        or state.phase=='ended' and rule.trigger.event=='timerEnded'
        or state.phase=='ended' and rule.trigger.event=='timerRemaining' and rule.trigger.value==0
    if state.phase=='started' and rule.trigger.event=='timerRemaining' then
        local at=Number(state.endsAt)
        if at then
            local ok,code=self.monitor:ScheduleTask(binding,state.timerID,at-rule.trigger.value,TimerRemaining)
            if not ok then binding.issue=code end
        end
    elseif fire then
        self.stats.triggered=self.stats.triggered+1
        self.play(rule,binding)
    end
end

local function CancelAuraLoss(binding)
    if binding.lossSequence then binding.runtime.monitor:CancelTask(binding,'aura-loss-confirm') end
    binding.lossSequence=nil
end
local function NativeMemberPresence(binding,state)
    if Public(state.issue)~=nil then return end
    local members=state.nativeMemberStates
    if members and binding.nativeAuraIDs then
        local known=false
        for _,id in ipairs(binding.nativeAuraIDs) do
            local present=members[id] and Public(members[id].present)
            if present==true then return true end
            known=known or present==false
        end
        if known then return false end
        return
    end
    local member=members and members[binding.nativeAuraID]
    local present=member and Public(member.present)
    if type(present)=='boolean' then return present end
end
local function ConfirmAuraLoss(binding)
    local sequence=binding.lossSequence
    binding.lossSequence=nil
    local source=binding.handle and binding.handle.source
    local state=source and source.state
    if not binding.active or not binding.runtime.enabled or not state
        or Number(state.sequence)~=sequence
        or Public(state.issue)~=nil then return end
    if binding.nativeAuraID then
        if NativeMemberPresence(binding,state)~=false then return end
    elseif Public(state.nativeEvent)~='auraRemoved' then return end
    TraceBinding('aura-loss-confirm',binding,sequence,binding.rule.trigger.lossDelay)
    binding.runtime.stats.triggered=binding.runtime.stats.triggered+1
    binding.runtime.play(binding.rule,binding)
end
local function ObserveNativeMember(binding,state)
    local self,rule=binding.runtime,binding.rule
    local sequence=Number(state.sequence)
    local previousSequence=binding.nativeSequence
    binding.nativeSequence=sequence
    if binding.nativeAuraUnit then
        -- The engine owns exact-member file playback. Native callbacks must not
        -- submit a second sound or require the protected member identity.
        CancelAuraLoss(binding)
        local issue=Public(state.issue)
        if binding.nativeSourceIssue~=issue then
            binding.nativeSourceIssue=issue
            if YUI.Event and YUI.Event.Emit then YUI.Event:Emit('YUI_MONITOR_SOURCE_STATUS_CHANGED',binding.sourceKey) end
        end
        binding.issue=issue or binding.auraPlaybackIssue
        return
    end
    local present=NativeMemberPresence(binding,state)
    local oldIssue=binding.issue
    binding.issue=state.nativeIdentityUnknown and 'native-aura-binding-unavailable' or nil
    if oldIssue~=binding.issue and previousSequence~=nil and sequence~=previousSequence and YUI.Event and YUI.Event.Emit then
        YUI.Event:Emit('YUI_MONITOR_SOURCE_STATUS_CHANGED',binding.sourceKey)
    end
    if present~=false then CancelAuraLoss(binding)
    elseif binding.lossSequence then binding.lossSequence=sequence end
    if not sequence or previousSequence==nil or sequence==previousSequence or present==nil or not self.enabled then return end
    local eventID=Number(state.nativeEventAuraID)
    local matched=eventID==binding.nativeAuraID
    for _,id in ipairs(binding.nativeAuraIDs or {}) do if eventID==id then matched=true end end
    if not matched then return end
    local event=Public(state.nativeEvent)
    if event~=rule.trigger.event then return end
    if event=='auraRemoved' and (rule.trigger.lossDelay or 0)>0 then
        local ok,code=self.monitor:ScheduleTask(binding,'aura-loss-confirm',GetTime()+rule.trigger.lossDelay/1000,ConfirmAuraLoss)
        if ok then binding.lossSequence=sequence else binding.issue=code end
        return
    end
    self.stats.triggered=self.stats.triggered+1
    self.play(rule,binding)
end
local function ObserveAura(binding, state)
    local self, rule = binding.runtime, binding.rule
    TraceBinding('aura-observe',binding,state.sequence,state.nativeEvent,state.present,binding.nativeSequence)
    if binding.nativeAuraID then return ObserveNativeMember(binding,state) end
    if binding.handle and binding.handle.source.sourceType and (binding.handle.source.sourceType.id == 'native-aura-signal' or binding.handle.source.sourceType.id == 'native-equipment-aura' or binding.handle.source.sourceType.id=='native-totem-signal') then
        local sequence = Number(state.sequence)
        local previous = binding.nativeSequence
        binding.nativeSequence = sequence
        if binding.lossSequence and (sequence~=binding.lossSequence or Public(state.nativeEvent)~='auraRemoved'
            or Public(state.issue)~=nil) then
            TraceBinding('aura-loss-cancel',binding,sequence,state.nativeEvent)
            CancelAuraLoss(binding)
        end
        if sequence and previous ~= nil and sequence ~= previous and state.nativeEvent == rule.trigger.event and self.enabled then
            if rule.trigger.event=='auraRemoved' and (rule.trigger.lossDelay or 0)>0 then
                local ok,code=self.monitor:ScheduleTask(binding,'aura-loss-confirm',GetTime()+rule.trigger.lossDelay/1000,ConfirmAuraLoss)
                if ok then binding.lossSequence=sequence else binding.issue=code end
                TraceBinding('aura-loss-queue',binding,sequence,rule.trigger.lossDelay,ok,code)
                return
            end
            TraceBinding('aura-trigger',binding,sequence,previous)
            self.stats.triggered = self.stats.triggered + 1
            self.play(rule, binding)
        end
        return
    end
    local event, present = rule.trigger.event, Public(state.present)
    local identity = Public(state.unitGUID)
    local value, dueAt
    if type(identity) == 'string' and type(present) == 'boolean' then
        if event == 'auraAdded' or event == 'auraRemoved' then value = present
        elseif event=='auraStackUp' or event=='auraStackDown' then
            value=present and Number(state.stacks) or nil
        elseif not present then value = false
        elseif event == 'auraStacks' then
            local count = Number(state.stacks)
            if count then
                if rule.trigger.operator == 'ge' then value = count >= rule.trigger.value
                else value = count <= rule.trigger.value end
            end
        elseif event == 'auraRemaining' then
            local ending = Number(state.expirationTime)
            if ending and ending > 0 then
                local now = GetTime()
                value = ending > now and ending - now <= rule.trigger.value
                if ending - rule.trigger.value > now then dueAt = ending - rule.trigger.value end
            end
        end
    end
    if binding.auraWakeAt ~= dueAt then
        binding.auraWakeAt = dueAt
        if dueAt and self.enabled then
            local ok, code = self.monitor:ScheduleTask(binding, 'aura-threshold', dueAt, AuraDeadline)
            if not ok then binding.auraWakeAt, binding.issue = nil, code end
        else self.monitor:CancelTask(binding, 'aura-threshold') end
    end
    local previous = binding.previous
    local fire = binding.identity == identity and previous ~= nil and value ~= nil
        and (event=='auraStackUp' and value>previous or event=='auraStackDown' and value<previous
            or event == 'auraRemoved' and previous == true and value == false
            or event ~= 'auraRemoved' and previous == false and value == true)
    binding.identity, binding.previous = identity, value
    if fire and self.enabled then
        self.stats.triggered = self.stats.triggered + 1
        self.play(rule, binding)
    end
end

local function CompletionState(binding)
    binding.readyCompletionActive=nil
    local api=YUI.API and YUI.API.Spell
    local handle=binding.completionHandle
    if not (api and handle) then return nil end
    local getter=binding.completionMode=='charge' and api.GetChargeDurationObject or api.GetCooldownDurationObject
    local duration=getter and getter(binding.spellID or binding.rule.object.id,true)
    if not duration then return nil,true end
    local active,resolved=api.ArmCooldownCompletion(handle,duration)
    if resolved==true then
        local value=Public(active)
        if type(value)=='boolean' then binding.readyCompletionActive=value end
        return active
    end
end

-- Flat public evidence on the existing binding; allocate a receipt only when
-- readiness actually passes confirmation. These fields never drive decisions.
local function RememberReadyArm(binding,state,captured,charges,completionActive,baseline)
    captured=captured and not charges
    local reason
    if captured and not charges then reason='cooldown-event'
    elseif baseline==true then reason='recovery-baseline'
    elseif charges then reason='charge-state'
    elseif Public(state.cooldownGCDResolved)==true then reason='public-state'
    elseif Public(state.cooldownGCDResolved)==false then reason='native-fallback'
    else reason='source-state' end
    binding.readyArmReason=reason
    binding.readyArmedAt=GetTime()
    binding.readyArmCompletion=Boolean(completionActive)
    binding.readyArmGCDResolved=Boolean(state.cooldownGCDResolved)
    binding.readyEvidenceSequence=captured and Number(state.readyStartSequence) or nil
    binding.readyEvidenceAt=captured and Number(state.readyStartObservedAt) or nil
    binding.readyEvidenceStart=captured and Number(state.readyStartTime) or nil
    binding.readyEvidenceDuration=captured and Number(state.readyStartDuration) or nil
    binding.readyEvidenceEnabled=nil
    if captured then binding.readyEvidenceEnabled=Boolean(state.readyStartEnabled) end
end

local function ClearReadyPending(binding)
    binding.readyPending,binding.readyRetry,binding.readyDelayed=nil,nil,nil
end

local function CancelReady(binding)
    if binding.readyPending then binding.runtime.monitor:CancelTask(binding,'ready-confirm') end
    ClearReadyPending(binding)
end

local function ResetReady(binding)
    CancelReady(binding)
    binding.previous=nil
    binding.readyFallbackAt=nil
    binding.readyArmReason=nil
    local source=binding.readyCaptureSource
    binding.readyStartSequence=Number(source and source.state.readyStartSequence) or 0
end

-- Only an inconclusive expiry gets extra checks. Cover a normal GCD without
-- ticking, using the same cancellable task as the next-frame confirmation.
local readyRetryDelays={0.05,0.25,1.55}
local QueueReady
local function ConfirmReady(binding)
    local retry=binding.readyRetry or 0
    ClearReadyPending(binding)
    local runtime=binding.runtime
    if runtime:IsReadySuppressed() then ResetReady(binding);return end
    if not binding.active or not runtime.enabled or binding.previous~=true then return end
    local api=YUI.API and YUI.API.Spell
    local id=binding.spellID or binding.rule.object.id
    local currentID=EffectiveSpellID(binding.rule.object)
    local forever=YUI.IsForever and YUI.Sound.ForeverCatalog
    if forever then
        local resolved,_,handled=forever:CooldownID(binding.rule.object.id)
        if handled then currentID=resolved and (api and api.GetEffectiveSpellID and api.GetEffectiveSpellID(resolved) or resolved) end
    end
    if currentID~=id then
        binding.previous=nil; return
    end
    if not EligibleForPlayback(binding,id) then
        binding.previous=nil;binding.readyFallbackAt=nil;return
    end
    local reader=api and (binding.readyHasCharges and api.ReadChargeRuleState or api.ReadCooldownRuleState)
    local active,resolved,retryable
    if reader then
        if binding.readyHasCharges then active,resolved=reader(id)
        else active,resolved,retryable=reader(id,nil,true) end
    end
    TraceBinding('ready-confirm',binding,active,resolved,binding.previous,id)
    if resolved~=true or type(active)~='boolean' then
        -- A retry must not age a short, unverified timer past the 1.6s filter.
        if retryable and retry<#readyRetryDelays
            and (not binding.readyFallbackAt or GetTime()-binding.readyFallbackAt>=1.6) then
            QueueReady(binding,retry+1)
        end
        runtime.stats.unknown=runtime.stats.unknown+1;return
    end
    -- The widget is only a wake-up signal. A fresh public running cooldown
    -- vetoes a cleared duration object, including temporary free casts.
    if active then CompletionState(binding);return end
    if not binding.readyHasCharges then
        local casting,castResolved
        if api.ReadPlayerCastRuleState then casting,castResolved=api.ReadPlayerCastRuleState(id) end
        TraceBinding('ready-cast',binding,casting,castResolved)
        if castResolved~=true then runtime.stats.unknown=runtime.stats.unknown+1;return end
        if casting then return end
    end
    local fallbackAt=binding.readyFallbackAt
    binding.readyFallbackAt=nil
    binding.previous=false
    if fallbackAt and GetTime()-fallbackAt<1.6 then
        TraceBinding('ready-short-filter',binding,GetTime()-fallbackAt)
        return
    end
    TraceBinding('ready-trigger',binding)
    runtime.stats.triggered=runtime.stats.triggered+1
    local receipt={reason=binding.readyArmReason,armedAt=binding.readyArmedAt,
        armCompletion=binding.readyArmCompletion,armGCDResolved=binding.readyArmGCDResolved,
        startSequence=binding.readyEvidenceSequence,startObservedAt=binding.readyEvidenceAt,
        startTime=binding.readyEvidenceStart,duration=binding.readyEvidenceDuration,
        startEnabled=binding.readyEvidenceEnabled,completionActive=binding.readyCompletionActive,
        fallbackAt=fallbackAt,confirmedActive=active,confirmedResolved=resolved,
        effectiveSpellID=id,hasCharges=binding.readyHasCharges==true}
    runtime.play(binding.rule,binding,nil,receipt)
end

QueueReady=function(binding,retry)
    if binding.runtime:IsReadySuppressed() then ResetReady(binding);return end
    if not binding.active or not binding.runtime.enabled or binding.previous~=true then return end
    -- Bring early checks forward on fresh signals, but reserve the last one
    -- for the far side of a GCD even if duplicate callbacks arrive in bursts.
    if binding.readyPending and (not binding.readyDelayed or binding.readyRetry==#readyRetryDelays) then return end
    -- GetTime is frame-stable. An epsilon keeps a scheduler flush in this
    -- frame from consuming the candidate; the next frame performs one read.
    local delay=retry and readyRetryDelays[retry] or 0.000001
    local ok,code=binding.runtime.monitor:ScheduleTask(binding,'ready-confirm',GetTime()+delay,ConfirmReady)
    TraceBinding('ready-queue',binding,ok,code,binding.previous)
    if ok then
        binding.readyPending=true
        binding.readyRetry=retry or binding.readyRetry
        binding.readyDelayed=retry~=nil
    else binding.issue=code end
end

local function CooldownCompleted(binding)
    if binding.runtime:IsReadyBinding(binding) and binding.runtime:IsReadySuppressed() then ResetReady(binding);return end
    if not binding.active then return end
    local active,missingClock=CompletionState(binding)
    if (YUI.IsRetail or YUI.IsForever) and binding.rule.object.kind=='spell' then
        -- The finished clock can disappear before its callback. Wake the
        -- existing check only; it still requires public readiness to play.
        if active==false or (missingClock and binding.completionMode=='cooldown') then QueueReady(binding) end
        return
    end
    if active~=false then return end
    local wasActive=binding.previous==true
    binding.previous=false
    if wasActive and binding.runtime.enabled then
        binding.runtime.stats.triggered=binding.runtime.stats.triggered+1
        binding.runtime.play(binding.rule,binding)
    end
end

local function ClassExtraAlert(binding)
    local self, rule = binding.runtime, binding.rule
    local state = binding.handle and binding.handle.source.state
    if not (binding.active and self.enabled and state and state.resolved and state.active
        and state.session == binding.extraSession and not binding.extraFired) then return end
    if GetTime() < state.startTime + rule.trigger.value then return end
    binding.extraFired = true
    self.stats.triggered = self.stats.triggered + 1
    self.play(rule, binding)
end
local function ObserveClassExtra(binding, state)
    local self, rule = binding.runtime, binding.rule
    if state.resolved ~= true then return end
    if rule.trigger.extension == 'brewmaster-elixir' then
        if state.isEnabled == false then binding.extraPrevious = nil; return end
        local active, previous = state.active == true, binding.extraPrevious
        binding.extraPrevious = active
        if binding.extraResetSequence ~= state.resetSequence then
            binding.extraResetSequence = state.resetSequence
            return
        end
        if previous ~= nil and previous ~= active and self.enabled
            and ((rule.trigger.event == 'ready' and not active) or (rule.trigger.event == 'cooldownStarted' and active)) then
            self.stats.triggered = self.stats.triggered + 1
            self.play(rule, binding)
        end
        return
    end
    self.monitor:CancelTask(binding, 'class-extra-alert')
    if not state.active then binding.extraSession, binding.extraFired = nil, nil; return end
    local due = state.startTime + rule.trigger.value
    if binding.extraSession ~= state.session then
        binding.extraSession = state.session
        binding.extraFired = GetTime() >= due
    end
    if self.enabled and not binding.extraFired then
        if GetTime() >= due then ClassExtraAlert(binding)
        else self.monitor:ScheduleTask(binding, 'class-extra-alert', due, ClassExtraAlert) end
    end
end

local function ObserveColdPower(binding, state, baseline)
    local cycle = Number(state.coldPowerCycle)
    if not cycle or cycle <= 0 or binding.coldPowerHandledCycle == cycle then return end

    local stage = Number(state.coldPowerStage)
    local target = binding.coldPowerStage
    local available = Boolean(state.available)
    if baseline then
        -- A deadline can be due before the shared source has published its stage.
        local start, duration = Number(state.startTime), Number(state.duration)
        if (stage and stage <= target) or (target > 0 and available == true
            and start and duration and GetTime() >= start + duration - target) then
            binding.coldPowerHandledCycle = cycle
        end
        return
    end
    if stage ~= target then return end
    binding.coldPowerHandledCycle = cycle
    local self = binding.runtime
    if not self.enabled or Boolean(state.resolved) ~= true or available ~= (stage > 0) then return end
    self.stats.triggered = self.stats.triggered + 1
    self.play(binding.rule, binding)
end

local function Observe(binding,state,sourceKey,reason,forced,baseline)
    local self=binding.runtime
    if not binding.active then return end
    if self:IsReadyBinding(binding) and self:IsReadySuppressed() then ResetReady(binding);return end
    self.stats.observations=self.stats.observations+1
    if binding.coldPowerStage ~= nil then
        ObserveColdPower(binding, state, baseline == true)
        return
    end
    local rule=binding.rule
    if rule.trigger.extension=='devourer-transform' or rule.trigger.extension=='brewmaster-elixir' then
        ObserveClassExtra(binding,state); return
    end
    local completionActive
    if rule.object.kind=='spell' and IsReady(binding) then
        local api=YUI.API and YUI.API.Spell
        local mode=Public(state.hasCharges)==true and 'charge' or 'cooldown'
        if api and api.AcquireCooldownCompletion and api.ArmCooldownCompletion and api.ReleaseCooldownCompletion then
            if binding.completionHandle and binding.completionMode~=mode then
                api.ReleaseCooldownCompletion(binding.completionHandle);binding.completionHandle=nil
            end
            if not binding.completionHandle then
                binding.completionHandle=api.AcquireCooldownCompletion(binding,binding.spellID or rule.object.id,mode,CooldownCompleted)
                binding.completionMode=mode
            end
            completionActive=CompletionState(binding)
        end
    end
    if binding.handle and binding.handle.source and binding.handle.source.sourceType and binding.handle.source.sourceType.id=='native-charge-signal' then
        local sequence=Number(state.sequence)
        TraceBinding('charge-observe',binding,sequence,binding.nativeSequence)
        local previous=binding.nativeSequence; binding.nativeSequence=sequence
        if sequence and previous~=nil and sequence~=previous and self.enabled
            and EligibleForPlayback(binding,binding.spellID) then
            TraceBinding('charge-trigger',binding,sequence,previous)
            self.stats.triggered=self.stats.triggered+1; self.play(rule,binding)
        end
        return
    end
    if rule.trigger.extension=='bone-shield' then
        local sequence=Number(state.stackSequence)
        local previous=binding.stackSequence;binding.stackSequence=sequence
        if sequence and previous~=nil and sequence~=previous and self.enabled then
            self.stats.triggered=self.stats.triggered+1;self.play(rule,binding,'stacks')
        end
    end
    if rule.trigger.extension=='boiling-point' then
        local manual,ending=Number(state.manualSequence),Number(state.endSequence)
        local oldManual,oldEnding=binding.manualSequence,binding.endSequence
        local sequence,previous=Number(state.sequence),binding.previous
        binding.previous=sequence
        binding.manualSequence,binding.endSequence=manual,ending
        if not self.enabled or state.phase=='reset' then binding.windowArmed=nil;return end
        if manual and oldManual~=nil and manual~=oldManual then
            self.stats.triggered=self.stats.triggered+1;self.play(rule,binding,'manual')
        end
        if ending and oldEnding~=nil and ending~=oldEnding and binding.windowArmed then
            self.stats.triggered=self.stats.triggered+1;self.play(rule,binding)
        end
        if not state.available then binding.windowArmed=nil
        elseif sequence and previous~=nil and sequence~=previous then binding.windowArmed=true end
        return
    end
    if rule.trigger.extension=='bone-shield' then
        local sequence=Number(state.sequence)
        local previous=binding.previous;binding.previous=sequence
        if not self.enabled or state.phase=='reset' then binding.windowArmed=nil;return end
        if sequence and previous~=nil and sequence~=previous then
            local fire=state.phase=='ended' and binding.windowArmed
            binding.windowArmed=state.phase=='started' or nil
            if fire then self.stats.triggered=self.stats.triggered+1;self.play(rule,binding) end
        end
        return
    end
    if rule.trigger.duration then ObserveTimer(binding,state); return end
    if rule.object.kind=='aura' or rule.object.kind=='equipmentAura' or rule.object.kind=='totem' then ObserveAura(binding,state); return end
    if rule.trigger.event=='cast' or rule.trigger.event=='castAfter' then
        local sequence, at=Number(state.sequence),Number(state.castAt)
        if not sequence or sequence<=0 or not at or sequence==binding.previous then return end
        binding.previous=sequence
        if not self.enabled then return end
        if rule.trigger.extension then
            binding.targetAt=Number(state.targetAt)
            self.stats.triggered=self.stats.triggered+1
            self.play(rule,binding)
        elseif rule.trigger.event=='cast' or rule.trigger.value==0 then
            self.stats.triggered=self.stats.triggered+1
            self.play(rule,binding)
        elseif not binding.pendingCast then
            local ok,code=self.monitor:ScheduleTask(binding,'cast-delay',at+rule.trigger.value,DelayedCast)
            if not ok then binding.issue=code else binding.pendingCast=true end
        end
        return
    end
    if Public(state.secret)==true or Public(state.available)~=true then
        binding.readyStartSequence=Number(state.readyStartSequence) or 0
        binding.previous=nil; self.stats.unknown=self.stats.unknown+1; return
    end
    local value,fire
    if IsReady(binding) or rule.trigger.event=='cooldownStarted' then
        if Public(state.hasCharges)==true and Public(state.chargeReadResolved)==false
            or Public(state.hasCharges)~=true and Public(state.cooldownReadResolved)==false then
            binding.readyStartSequence=Number(state.readyStartSequence) or 0
            binding.previous=nil; self.stats.unknown=self.stats.unknown+1; return
        end
        if Public(state.cooldownStateSecret)==true or Public(state.chargeStateSecret)==true then
            binding.readyStartSequence=Number(state.readyStartSequence) or 0
            binding.previous=nil; self.stats.unknown=self.stats.unknown+1; return
        end
        if Public(state.hasCharges)==true then value=Public(state.chargeActive)
        else value=Public(state.cooldownActive) end
        if rule.object.kind=='slot' then
            local start,duration=Number(state.startTime),Number(state.duration)
            local enabled=Public(state.isEnabled)
            if not start or not duration or enabled==false or enabled==0 or enabled==nil then
                binding.previous=nil; return
            end
            local now=GetTime()
            value=duration>0 and start+duration>now
            if binding.identity~=Number(state.itemID) then binding.slotCooldownEnd=nil end
            if value then
                local spell=YUI.API and YUI.API.Spell
                local gcd=spell and spell.GetCooldown and spell.GetCooldown(61304)
                local gcdStart=gcd and Number(gcd.startTime)
                local gcdDuration=gcd and Number(gcd.duration)
                if gcdStart and gcdDuration then
                    local gcdOnly=gcdDuration>0 and math.abs(start-gcdStart)<0.001
                        and math.abs(duration-gcdDuration)<0.001
                    if gcdOnly then
                        -- A transient GCD cannot arm ready, or end a known longer cooldown early.
                        value=binding.slotCooldownEnd~=nil and binding.slotCooldownEnd>now
                    else binding.slotCooldownEnd=start+duration end
                elseif duration<=2 then
                    -- Unreadable GCD metadata is not evidence of a real short cooldown.
                    binding.previous=nil; return
                else binding.slotCooldownEnd=start+duration end
            else binding.slotCooldownEnd=nil end
        end
        if type(value)~='boolean' then binding.previous=nil; return end
        if (YUI.IsRetail or YUI.IsForever) and rule.object.kind=='spell' and IsReady(binding) then
            TraceBinding('ready-mode',binding,state.hasCharges,state.maxCharges,state.castCount,state.chargeActive,state.cooldownGCDResolved)
            TraceBinding('ready-observe',binding,value,completionActive,binding.previous,state.spellID)
            local identity=Number(state.spellID)
            local charges=Public(state.hasCharges)==true
            local sequence=Number(state.readyStartSequence) or 0
            local captured=sequence~=binding.readyStartSequence
                and Number(state.readyStartSpellID)==identity
            binding.readyStartSequence=sequence
            local unverifiedStart=not charges and value==true and Public(state.cooldownGCDResolved)==false
            if binding.readyRetry and value==true and (captured or completionActive==true
                or Public(state.cooldownGCDResolved)==true) then
                CancelReady(binding)
            end
            local newCycle=binding.identity~=identity or binding.readyHasCharges~=charges or binding.previous~=true
            if (captured and not charges or value==true and (not unverifiedStart or completionActive==true))
                and (newCycle or captured or binding.readyArmReason=='native-fallback' and Public(state.cooldownGCDResolved)==true) then
                RememberReadyArm(binding,state,captured,charges,completionActive,baseline)
            end
            if newCycle then
                binding.readyFallbackAt=nil
            end
            if captured or charges or (value==true and Public(state.cooldownGCDResolved)==true) then
                -- Explicit evidence upgrades this cycle; do not filter known short cooldowns.
                binding.readyFallbackAt=nil
            elseif unverifiedStart and completionActive==true then
                -- The ignore-GCD native timer supplies a fallback start. Only newly
                -- armed cycles need the 1.6s filter; preserve an already verified cycle.
                -- A recovery baseline is an existing running cooldown, not a
                -- newly observed start. Ordinary new cycles keep the short filter.
                if newCycle and baseline~=true then binding.readyFallbackAt=GetTime() end
            end
            if unverifiedStart and completionActive==true then unverifiedStart=false end
            if binding.identity~=identity or binding.readyHasCharges~=charges then
                CancelReady(binding)
                binding.identity,binding.readyHasCharges,binding.previous=identity,charges,value
                if unverifiedStart then binding.previous=nil end
                if completionActive==false then binding.previous=false end
                if not captured or charges then return end
            end
            if captured and not charges then
                if binding.previous~=true then TraceBinding('ready-start-captured',binding,sequence,identity) end
                binding.previous=true
            end
            -- Missing metadata without a running native timer cannot establish a start.
            if unverifiedStart then return end
            if binding.previous==true and (value==false or completionActive==false) then
                QueueReady(binding)
            elseif value==true and completionActive==false then
                -- Expiry does not necessarily update the shared snapshot.
                -- A stale running flag cannot rearm an already completed cycle.
                return
            else binding.previous=value end
            return
        end
        if completionActive~=nil then value=completionActive end
        if IsReady(binding) then fire=binding.previous==true and value==false
        else fire=binding.previous==false and value==true end
    elseif rule.trigger.event=='charge' then
        if Public(state.chargeReadResolved)==false then binding.previous=nil; return end
        if Public(state.chargeCountSecret)==true then binding.previous=nil; return end
        value=Number(state.currentCharges)
        if not value then binding.previous=nil; return end
        fire=binding.previous~=nil and value>binding.previous
    else
        return
    end
    -- New identities are baselines, never fabricated ready/charge edges.
    local identity=Number(state.itemID) or Number(state.spellID)
    if Number(state.groupIdentity) then identity=state.groupIdentity end
    if binding.identity~=identity then fire=false end
    binding.identity,binding.previous=identity,value
    if fire and self.enabled then
        self.stats.triggered=self.stats.triggered+1
        self.play(rule,binding)
    end
end

function Runtime:SetReadySuppressed(suppressed)
    if suppressed then
        self.readySuppressed=true
        self.readyGeneration=self.readyGeneration+1
        for _,binding in ipairs(self.bindings) do
            if self:IsReadyBinding(binding) then ResetReady(binding) end
        end
        return true
    end
    -- Refresh while still suppressed, then discard every old edge before
    -- observing the fresh state. Shared sources are read only once per resume.
    local generation,seen=self.readyGeneration,{}
    for _,binding in ipairs(self.bindings) do
        local source=binding.handle and binding.handle.source
        if self:IsReadyBinding(binding) and source and not seen[source] then
            seen[source]=true
            self.monitor:RefreshSourceNow(source,'sound-world-ready',true)
        end
    end
    if generation~=self.readyGeneration then return false end
    self.readySuppressed=false
    for _,binding in ipairs(self.bindings) do
        if self:IsReadyBinding(binding) then
            ResetReady(binding)
            local source=binding.handle and binding.handle.source
            if source and source.initialized then Observe(binding,source.state,nil,nil,nil,true) end
        end
    end
    return generation==self.readyGeneration
end

-- Cold, normalized rule/source comparison; never compare live source state.
local function SameValue(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for key,value in pairs(a) do if not SameValue(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end

local function ReleaseBinding(self,binding)
    TraceBinding('binding-release',binding,binding.previous,binding.readyPending,binding.completionHandle~=nil,binding.sourceKey)
    binding.active=false
    if binding.readyCaptureSource then
        local source=binding.readyCaptureSource
        if binding.readyCaptureEnabled then source.readyConsumers=math.max(0,(source.readyConsumers or 1)-1) end
        binding.readyCaptureSource=nil
    end
    ClearReadyPending(binding)
    binding.readyFallbackAt=nil
    if binding.completionHandle then
        YUI.API.Spell.ReleaseCooldownCompletion(binding.completionHandle)
        binding.completionHandle=nil
    end
    self.monitor:ReleaseSource(binding.handle)
    self.monitor:CancelTasks(binding)
end

local preparedLibraries=setmetatable({},{__mode='k'})

function Runtime:Prepare(rules)
    local normalized,code=Model:NormalizeLibrary(rules)
    if not normalized then return nil,code end
    local token,keys={},{}
    for i,rule in ipairs(normalized) do keys[i]=Model:Key(rule) end
    preparedLibraries[token]={rules=normalized,keys=keys}
    return token
end

local function ApplyRules(self,normalized,preserveBindings,preserveUnchanged,prepared,changed,readNativeAuraEntries)
    local staged,issues,acquiredBindings,retained,candidates={},{},{},{},{}
    local library=prepared and preparedLibraries[prepared]
    local partial=prepared and preserveBindings and self.prepared==prepared
        and self.preparedSelections and changed~=nil
    local selections=prepared and {}
    local previous,previousIssues={},{}
    if partial then
        for _,binding in ipairs(self.bindings) do previous[binding.rule]=binding end
        for _,issue in ipairs(self.issues) do previousIssues[issue.key]=issue end
    end
    if preserveBindings then
        for _,binding in ipairs(self.bindings) do
            local rule=binding.rule
            local event=rule.trigger.event
            local spell=rule.object.kind=='spell'
                and (event=='cast' or event=='castAfter' or event=='ready'
                    or event=='charge' or event=='cooldownStarted')
            local nativeAura=rule.object.kind=='aura' and (binding.sourceType=='native-aura-signal' or binding.sourceType=='received-aura-sound')
                and binding.nativeAuraUnit=='player' and (event=='auraAdded' or event=='auraRemoved')
                and binding.handle and binding.handle.active
                and self.monitor.Data.sources[binding.sourceKey]==binding.handle.source
            local unchanged=preserveUnchanged and binding.handle and binding.handle.active
                and self.monitor.Data.sources[binding.sourceKey]==binding.handle.source
            if binding.active and (spell or nativeAura or unchanged or binding.coldPowerStage~=nil) then
                candidates[Model:Key(rule)]=binding
            end
        end
    end
    for index,rule in ipairs(normalized) do
        local key=library and library.keys[index] or Model:Key(rule)
        local selected,selectionReason=Selected(rule,self.context())
        if selections then selections[index]=selected end
        -- Composite/native rules retain their resolver's dependency checks.
        -- A reminder key can span exclusive spec/talent rows. Reuse the exact
        -- prepared row only while its selection result is unchanged.
        local scoped=partial and self.preparedSelections[index]==selected
            and rule.object.kind=='spell' and not rule.trigger.extension
        local kept=scoped and not changed[rule.object.id] and previous[rule]
        local unchanged=kept and kept.active and kept.handle and kept.handle.active
            and self.monitor.Data.sources[kept.sourceKey]==kept.handle.source
        local untouched=scoped and not changed[rule.object.id] and (not kept or unchanged)
        if untouched then
            if unchanged then retained[kept]=true;staged[#staged+1]=kept end
            if selected and previousIssues[key] then issues[#issues+1]=previousIssues[key] end
        else
            if selected then
                local old=candidates[Model:Key(rule)]
                if old and not SameValue(old.rule,rule) then old=nil end
                local resolved,source,reason=pcall(self.resolver,rule,old,self.context(),readNativeAuraEntries)
                if not resolved then
                    for _,old in ipairs(acquiredBindings) do self.monitor:ReleaseSource(old.handle) end
                    return nil,'source-resolution-failed'
                end
                if not source then
                    issues[#issues+1]={key=Model:Key(rule),reason=reason or 'unsupported-condition'}
                    if Timing.enabled then Timing:Record('binding-skip',rule.id,rule.object.id,rule.trigger.event,reason) end
                else
                    if old and not retained[old] and SameValue(old.rule,rule)
                        and old.sourceKey==source.key and old.sourceType==source.type
                        and SameValue(old.sourceParams,source.params)
                        and old.nativeAuraID==source.nativeAuraID and old.nativeAuraUnit==source.nativeAuraUnit then
                        retained[old]=true;staged[#staged+1]=old
                    else
                        local binding={runtime=self,rule=rule,active=false,spellID=source.params and source.params.spellID,
                            sourceKey=source.key,sourceType=source.type,sourceParams=source.params,
                            nativeAuraID=source.nativeAuraID,nativeAuraUnit=source.nativeAuraUnit,
                            nativeAuraIDs=source.nativeAuraIDs,
                            coldPowerStage=source.type=='yhud.forever-cold-power' and Model:ColdPowerStage(rule.trigger) or nil}
                        local acquired,handle,why=pcall(self.monitor.AcquireSource,self.monitor,binding,source.key,source.type,source.params,Observe)
                        if not acquired or not handle then
                            for _,old in ipairs(acquiredBindings) do self.monitor:ReleaseSource(old.handle) end
                            return nil,acquired and why or 'source-acquisition-failed'
                        end
                        binding.handle=handle; staged[#staged+1]=binding
                        acquiredBindings[#acquiredBindings+1]=binding
                    end
                end
            elseif Timing.enabled then
                Timing:Record('binding-skip',rule.id,rule.object.id,rule.trigger.event,selectionReason)
            end
        end
    end
    for _,binding in ipairs(self.bindings) do
        if not retained[binding] then ReleaseBinding(self,binding) end
    end
    self.rules,self.bindings,self.issues=normalized,staged,issues
    self.prepared=prepared
    self.preparedSelections=selections
    if prepared then self.stats.preparedApplies=(self.stats.preparedApplies or 0)+1 end
    if partial then self.stats.partialApplies=(self.stats.partialApplies or 0)+1 end
    if Timing.enabled then
        for binding in pairs(retained) do TraceBinding('binding-retain',binding,binding.previous,binding.readyPending) end
    end
    for _,binding in ipairs(acquiredBindings) do
        binding.active=true
        if Timing.enabled then
            if binding.rule.object.kind=='spell' then
                Timing:WatchSpell(binding.rule.object.id);Timing:WatchSpell(binding.spellID)
                for _,id in ipairs(binding.sourceParams and binding.sourceParams.spellIDs or {}) do Timing:WatchSpell(id) end
            end
            TraceBinding('binding-create',binding,binding.sourceKey,binding.sourceType)
        end
        -- Acquiring an initialized shared source may produce no change on its
        -- next read. Capture its current public state as a silent baseline.
        local source=binding.handle.source
        if (YUI.IsRetail or YUI.IsForever) and source and binding.rule.object.kind=='spell' and IsReady(binding) then
            binding.readyCaptureEnabled=self.enabled
            if self.enabled then source.readyConsumers=(source.readyConsumers or 0)+1 end
            binding.readyCaptureSource=source
            binding.readyStartSequence=Number(source.state.readyStartSequence) or 0
        end
        if source and source.sourceType and (source.sourceType.id == 'native-aura-signal' or source.sourceType.id=='native-charge-signal') then
            binding.nativeSequence = Number(source.state.sequence)
        end
        if source and binding.rule.trigger.extension=='bone-shield' then binding.stackSequence=Number(source.state.stackSequence) end
        if source and binding.rule.trigger.extension=='boiling-point' then
            binding.manualSequence=Number(source.state.manualSequence)
            binding.endSequence=Number(source.state.endSequence)
        end
        if source and (binding.rule.trigger.extension=='boiling-point' or binding.rule.trigger.extension=='bone-shield') then binding.previous=Number(source.state.sequence) end
        if binding.nativeAuraUnit then
            binding.nativeSourceIssue=Public(source and source.state.issue)
        end
        if source and source.initialized then
            if binding.rule.trigger.duration or binding.rule.trigger.event=='cast' or binding.rule.trigger.event=='castAfter' then
                binding.previous=Number(source.state.sequence)
            end
            Observe(binding,source.state,nil,nil,nil,binding.coldPowerStage~=nil)
        end
    end
    return true,nil,retained
end

function Runtime:Apply(rules,preserveBindings,preserveUnchanged,readNativeAuraEntries)
    local normalized,code=Model:NormalizeLibrary(rules)
    if not normalized then return nil,code end
    return ApplyRules(self,normalized,preserveBindings,preserveUnchanged,nil,nil,readNativeAuraEntries)
end

function Runtime:ApplyPrepared(token,preserveBindings,preserveUnchanged,changed,readNativeAuraEntries)
    local prepared=preparedLibraries[token]
    if not prepared then return nil,'invalid-prepared-library' end
    return ApplyRules(self,prepared.rules,preserveBindings,preserveUnchanged,token,changed,readNativeAuraEntries)
end

function Runtime:Stop(affected)
    if not affected then self.prepared=nil;self.preparedSelections=nil end
    local retained={}
    for _,binding in ipairs(self.bindings) do
        if not affected or affected[binding] then ReleaseBinding(self,binding)
        else retained[#retained+1]=binding end
    end
    self.bindings=retained
end

function Runtime:SetEnabled(enabled)
    self.enabled=enabled==true
    for _,binding in ipairs(self.bindings) do
        local source=binding.readyCaptureSource
        if source then
            if binding.readyCaptureEnabled~=self.enabled then
                source.readyConsumers=math.max(0,(source.readyConsumers or 0)+(self.enabled and 1 or -1))
                binding.readyCaptureEnabled=self.enabled
                binding.readyStartSequence=Number(source.state.readyStartSequence) or 0
            end
        end
    end
    if not self.enabled then
        for _,binding in ipairs(self.bindings) do
            self.monitor:CancelTasks(binding)
            ClearReadyPending(binding)
            binding.readyFallbackAt=nil
            if binding.readyCaptureSource then
                binding.readyStartSequence=Number(binding.readyCaptureSource.state.readyStartSequence) or 0
            end
            binding.lossSequence=nil
            if (YUI.IsRetail or YUI.IsForever) and binding.rule.object.kind=='spell' and IsReady(binding) then binding.previous=nil end
            binding.auraWakeAt=nil
            binding.pendingCast=nil
            binding.windowArmed=nil
        end
    else
        for _,binding in ipairs(self.bindings) do
            if binding.rule.trigger.extension=='devourer-transform' or binding.rule.trigger.extension=='brewmaster-elixir' then
                local state=binding.handle.source.state
                if binding.rule.trigger.extension=='devourer-transform' and state.active
                    and GetTime() >= state.startTime + binding.rule.trigger.value then
                    binding.extraSession,binding.extraFired=state.session,true
                end
                ObserveClassExtra(binding,state)
            elseif binding.coldPowerStage~=nil then
                if binding.handle.source.initialized then ObserveColdPower(binding,binding.handle.source.state,true) end
            elseif (binding.rule.object.kind=='aura' or binding.rule.object.kind=='equipmentAura' or binding.rule.object.kind=='totem') and binding.handle.source.initialized then
                ObserveAura(binding,binding.handle.source.state)
            end
        end
    end
end

local function ChargeCapability(id,previous)
    local api=YUI.API and YUI.API.Spell
    local current=api and api.GetChargeCapability and api.GetChargeCapability(id)
    if current~=nil then return current end
    -- An unchanged live binding retains confirmed capacity during restricted reads.
    if previous and previous.spellID==id then
        if previous.sourceType=='spell-cooldown' then return previous.sourceParams.hasCharges end
        if previous.sourceType=='native-charge-signal' then return true end
    end
end

function Runtime.ResolveCommon(rule,previous,context,readNativeAuraEntries)
    local o,event=rule.object,rule.trigger.event
    if rule.trigger.coldPower then
        local spec = context and context.spec
        if not YUI.IsForever or not spec or not spec:match('^MAGE:%d+$') then
            return nil,'specialization-mismatch'
        end
        local common = YUI.Monitor and YUI.Monitor.CommonSources
        if not (common and common.DescribeColdPower) then return nil,'source-unavailable' end
        return common:DescribeColdPower()
    end
    if rule.trigger.extension=='devourer-transform' or rule.trigger.extension=='brewmaster-elixir' then
        local common=YUI.Monitor and YUI.Monitor.CommonSources
        if not (common and common.DescribeClassExtra) then return nil,'source-unavailable' end
        return common:DescribeClassExtra(rule.trigger.extension)
    end
    if rule.trigger.extension=='bone-shield' then
        local common=YUI.Monitor and YUI.Monitor.CommonSources
        if not (common and common.DescribeBoneShield) then return nil,'source-unavailable' end
        return common:DescribeBoneShield(rule.trigger.value)
    end
    if rule.trigger.extension=='boiling-point' then
        local common=YUI.Monitor and YUI.Monitor.CommonSources
        if not (common and common.DescribeBoilingPoint) then return nil,'source-unavailable' end
        return common:DescribeBoilingPoint()
    end
    if o.kind=='spell' then
        local racial=YUI.API and YUI.API.Racial
        local id=o.id
        if racial and racial.GetEntry(id) then
            id=racial.ResolveKnownSpellID(id)
            if not id then return nil,'spell-not-known' end
        end
        if YUI.IsForever and YUI.Sound.ForeverCatalog and not rule.trigger.extension
            and (event=='ready' or event=='charge' or event=='cooldownStarted') then
            local resolved,reason,handled=YUI.Sound.ForeverCatalog:CooldownID(id)
            if handled and not resolved then return nil,reason end
            id=resolved or id
        end
        id=EffectiveSpellID({kind=o.kind,id=id,unit=o.unit})
        local allowed,why=Eligibility.Allows(context,rule,id)
        if not allowed then return nil,why end
        o={kind=o.kind,id=id,unit=o.unit}
    end
    local common=YUI.Monitor and YUI.Monitor.CommonSources
    if not common then return nil,'source-unavailable' end
    local racial=YUI.API and YUI.API.Racial
    if o.kind=='aura' and racial and racial.GetEntry(o.id,'aura') and not racial.ResolveKnownSpellID(o.id) then
        return nil,'spell-not-known'
    end
    if o.kind=='totem' then
        if not common.DescribeTotem then return nil,'source-unavailable' end
        return common:DescribeTotem(o.id,event)
    end
    if event=='charge' then
        local useNative=true
        if YUI.IsRetail or YUI.IsForever then
            local charges=ChargeCapability(o.id,previous)
            if charges==nil then return nil,'charge-capability-unknown' end
            useNative=charges==true
        end
        if useNative then
            if not common.DescribeNativeCharge then return nil,'native-charge-unavailable' end
            return common:DescribeNativeCharge(o.id,o.unit)
        end
    end
    if rule.trigger.duration then
        if o.kind=='spellGroup' and not YUI.IsRetail then return nil,'source-unavailable' end
        if not common.RegisterCastTimerSourceType then return nil,'source-unavailable' end
        local ok,code=common:RegisterCastTimerSourceType(); if not ok then return nil,code end
        if o.kind=='spellGroup' then
            local source=common:DescribeCastTimer(1236616,o.unit,rule.trigger.duration,rule.trigger.policy)
            source.key='cast-timer-group:'..o.unit..':'..o.id
            source.params.spellIDs={[1236616]=true,[1236994]=true,[1295132]=true,[1236998]=true,[1238443]=true,[1295015]=true}
            return source
        end
        return common:DescribeCastTimer(o.id,o.unit,rule.trigger.duration,rule.trigger.policy)
    end
    if o.kind=='equipmentAura' then
        if not common.DescribeEquipmentAura then return nil,'source-unavailable' end
        return common:DescribeEquipmentAura(o.id,event)
    end
    if o.kind=='aura' then
        if o.unit=='received' then
            return YUI.HelpfulBuffs:DescribeSound(o.id,event)
        end
        if common.DescribeNativeAuraSignal then
            local signal = common:DescribeNativeAuraSignal(o.id, 'cdm', event,readNativeAuraEntries)
            if signal then return signal end
        end
        return nil,'native-aura-binding-unavailable'
    end
    if o.kind=='spell' and (event=='cast' or event=='castAfter') then
        if rule.trigger.extension then
            if not common.RegisterCastPredictionSourceType then return nil,'source-unavailable' end
            local typeID,code=common:RegisterCastPredictionSourceType(rule.trigger.extension)
            if not typeID then return nil,code end
            return {key=typeID..':'..o.unit..':'..o.id,type=typeID,
                params={spellID=o.id,unit=o.unit,extension=rule.trigger.extension}}
        end
        local forever=YUI.IsForever and YUI.Sound.ForeverCatalog
        if forever and forever.DescribeCast then
            local source,code,handled=forever:DescribeCast(rule.object.id,o.unit)
            if handled then return source,code end
            if o.unit=='player' then
                local api=YUI.API and YUI.API.Spell
                local actual=api and api.GetPlayerCastSpellID and api.GetPlayerCastSpellID(o.id)
                if not actual then return nil,actual==false and 'spell-cast-unavailable' or 'spell-known-unknown' end
                o.id=actual
            end
        end
        local ok,code=common:RegisterCastSourceType(); if not ok then return nil,code end
        return {key='cast:'..o.unit..':'..o.id,type='spell-cast',params={spellID=o.id,unit=o.unit}}
    end
    if event~='ready' and event~='charge' and event~='cooldownStarted' then return nil,'condition-not-connected' end
    if o.kind=='itemGroup' then
        if not common.GetPresetItemGroup then return nil,'source-unavailable' end
        local source,code=common:GetPresetItemGroup(o.id)
        if not source then return nil,code end
        local ok; ok,code=common:RegisterItemGroupSourceType()
        if not ok then return nil,code end
        return source
    end
    if o.kind=='spell' then
        local ok,code=common:RegisterSpellSourceType(); if not ok then return nil,code end
        local hasCharges
        local client=YUI.IsForever and 'forever' or YUI.IsRetail and 'mainline' or YUI.IsWrath and 'wrath' or 'mists'
        for _, object in ipairs(YUI.Sound.ObjectDefinitions or {}) do
            if object.kind=='spell' and object.id==o.id and object.client==client then hasCharges=object.charges; break end
        end
        local current=ChargeCapability(o.id,previous)
        if (YUI.IsRetail or YUI.IsForever) and current==nil then return nil,'charge-capability-unknown' end
        local editor=YUI.Sound.EditorModel
        if current==nil and editor and editor:DisplayID(rule.object)==o.id then current=editor:HasCharges(rule.object) end
        if current~=nil then hasCharges=current end
        return {key='spell:'..o.id,type='spell-cooldown',params={spellID=o.id,chargeSpellID=o.id,hasCharges=hasCharges}}
    elseif o.kind=='slot' then
        local ok,code=common:RegisterSlotSourceType(); if not ok then return nil,code end
        return {key='slot:'..o.id,type='yhud.inventory-slot-cooldown',params={slotID=o.id}}
    elseif o.kind=='item' then
        local family=common.GetItemFamily and common:GetItemFamily(o.id)
        if family then
            local ok,code=common:RegisterItemGroupSourceType(); if not ok then return nil,code end
            return family
        end
        local ok,code=common:RegisterItemSourceType(); if not ok then return nil,code end
        return {key='item:'..o.id,type='item-cooldown',params={itemID=o.id}}
    end
    return nil,'source-not-connected'
end

return Runtime
