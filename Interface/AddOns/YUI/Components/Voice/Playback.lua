local _, YUI = ...
YUI = _G.YUI or YUI
if not (YUI and YUI.Sound) then return end
local S=YUI.Sound
local Playback={}
Playback.__index=Playback
S.Playback=Playback

function Playback.New(adapter)
    assert(type(adapter)=='table' and adapter.now and adapter.schedule and adapter.cancel and adapter.play)
    return setmetatable({adapter=adapter,queue={},owners={},pending={},serial=0,
        stats={submitted=0,expired=0,rejected=0,completed=0,canceled=0}},Playback)
end

function Playback:_Finish(receipt,reason)
    if self.busy~=receipt then return end
    -- TTS 可能在 play 返回前同步通知失败，也可能稍后才失败。
    if receipt.ticket and reason=='play-failed' then
        receipt.ticket.failure=receipt.ticket.failure or reason
    end
    if receipt.ticket and receipt.ticket.prepare and reason=='finished' then
        receipt.ticket.finishedAt=self.adapter.now()
    end
    self.adapter.cancel(self,'completion')
    self.busy=nil
    self.pending[receipt.owner][receipt.key]=nil
    if not next(self.pending[receipt.owner]) then self.pending[receipt.owner]=nil end
    if reason=='finished' or reason=='stopped' then self.stats.completed=self.stats.completed+1
    else self.stats.rejected=self.stats.rejected+1 end
    if self.adapter.result then pcall(self.adapter.result,receipt,reason) end
    self:Pump()
end

function Playback:_Stop(receipt)
    if receipt and receipt.resource.preview and receipt.resource.kind=='tts' and self.adapter.stopPreviewTTS then
        local called, stopped = pcall(self.adapter.stopPreviewTTS, receipt.token)
        return called and stopped == true
    end
    if not (receipt and receipt.handle and self.adapter.stop) then return false end
    local called, stopped = pcall(self.adapter.stop, receipt.handle)
    return called and stopped == true
end

function Playback:_Unavailable(receipt,reason)
    receipt.unavailable=true
    self.adapter.cancel(self,'completion')
    if self.adapter.result then pcall(self.adapter.result,receipt,reason) end
end

function Playback:_ScheduleCheck(at)
    local called,ok=pcall(self.adapter.schedule,self,'completion',at,Playback._Check)
    if called and ok==true then return true end
    local receipt=self.busy
    if receipt then
        if self:_Stop(receipt) then self:_Finish(receipt,'stopped')
        else self:_Unavailable(receipt,'completion-schedule-failed') end
    end
    return false
end

function Playback:Hold(owner)
    self.owners[owner] = true
end

function Playback:ReleaseHold(owner)
    self.owners[owner] = nil
    self:Pump()
end

function Playback:PreemptFile(incoming)
    local receipt = self.busy
    if not receipt then return true end
    local prior = receipt.ticket and receipt.ticket.raidPriority
    -- 团本只能抢占自己的低优先录音。职业、预览及其他来源不交给团本控制。
    if incoming and (not prior or prior >= incoming.raidPriority) then return false end
    -- An active utterance has no independently stoppable file handle.
    -- Keep its receipt until its own completion event releases the queue.
    if not receipt.handle then return false end
    if prior then
        -- 两次完成检查之间可能已自然结束。此时仍可抵消同轮重复口令。
        if self.adapter.isPlaying then
            local called, playing = pcall(self.adapter.isPlaying, receipt.handle)
            if called and playing == false then self:_Finish(receipt, 'finished'); return true end
        end
        -- 普通倒数不能截断本人危险和已确认的现场指令。
        if not incoming and prior > 1 then return false end
    end
    if not self:_Stop(receipt) then return false end
    if prior then receipt.ticket.failure = 'preempted' end
    self:_Finish(receipt, 'preempted')
    return true
end

function Playback:_Check()
    local receipt=self.busy
    if not receipt then return end
    local now=self.adapter.now()
    if receipt.handle and self.adapter.isPlaying then
        local called,playing=pcall(self.adapter.isPlaying,receipt.handle)
        if called and playing==false then
            -- 只有自然结束的准备录音参与两秒判定。取消、抢占和调度失败不算播完。
            self:_Finish(receipt,receipt.ticket and receipt.ticket.prepare and 'finished' or 'stopped')
            return
        end
        if called and playing==true then self:_ScheduleCheck(now+0.1); return end
    end
    if now>=receipt.deadline then
        -- Unknown playback cannot safely release the next serialized request.
        if receipt.resource.duration and self:_Stop(receipt) then self:_Finish(receipt,'stopped'); return end
        self:_Unavailable(receipt,'completion-unavailable')
        return
    end
    self:_ScheduleCheck(now+0.1)
end

function Playback:Complete(token, success)
    if self.busy and self.busy.token==token then self:_Finish(self.busy,success==false and 'play-failed' or 'finished') end
end

local function LiveHead(self, now)
    local queue = self.queue
    while queue[1] do
        local job = queue[1]
        local ticket = job.ticket
        -- 只检查等待起播的请求，已经播放的语音保留原完成流程。
        if now <= job.expiresAt and not (ticket and ticket.startBefore and now >= ticket.startBefore) then
            return job
        end
        table.remove(queue, 1)
        if ticket then ticket.failure = 'expired' end
        local pending = self.pending[job.owner]
        pending[job.key] = nil
        if not next(pending) then self.pending[job.owner] = nil end
        self.stats.expired = self.stats.expired + 1
    end
end

function Playback:Pump()
    if self.pumping or not self.queue[1] or next(self.owners) then return end
    if self.busy then
        -- 只让仍有效的队首抢播。释放外部占用也走这里，同项的预告与确认音保持原有交接。
        local first=LiveHead(self,self.adapter.now())
        if first and first.ticket and first.ticket.raidPriority and self.busy.owner~=first.owner then
            self:PreemptFile(first.ticket)
        end
        return
    end
    self.pumping=true
    while not self.busy and #self.queue>0 do
        local now=self.adapter.now()
        local job=LiveHead(self,now)
        if not job then break end
        table.remove(self.queue,1)
        self.serial=self.serial+1
        local receipt={owner=job.owner,key=job.key,token=self.serial,resource=job.resource,
            deadline=job.expiresAt+(job.resource.duration or 0)}
        if job.ticket then receipt.ticket=job.ticket end
        self.busy=receipt
        local called,ok,handle=pcall(self.adapter.play,job.resource,receipt.token)
        if job.ticket and not job.ticket.failure then
            if called and ok then
                job.ticket.started=true
                if job.ticket.raidPriority then job.ticket.startedAt=now end
                if (job.ticket.prepare or job.ticket.lock) and job.resource.kind=='file' then
                    job.ticket.fileStarted=not job.resource.notificationFallbackUsed
                end
            else job.ticket.failure=called and type(handle)=='string' and handle or 'play-failed' end
        end
        if self.busy==receipt then
            if not called or not ok then self:_Finish(receipt,'play-failed')
            else
                receipt.handle=handle
                receipt.deadline=job.expiresAt+(job.resource.duration or 0)
                self:_ScheduleCheck(now+(job.resource.duration or 0.1))
            end
        end
    end
    self.pumping=nil
end

function Playback:Submit(owner,key,resource,expiresAt,ticket)
    local now=self.adapter.now()
    if owner==nil or type(key)~='string' or type(resource)~='table' or type(expiresAt)~='number'
        or expiresAt~=expiresAt or expiresAt==math.huge or expiresAt<now then return false,'invalid-request' end
    if resource.duration~=nil and (type(resource.duration)~='number' or resource.duration~=resource.duration
        or resource.duration<=0 or resource.duration>86400) then return false,'invalid-request' end
    if self.pending[owner] and self.pending[owner][key] then return false,'duplicate-request' end
    if self.busy and self.busy.unavailable then return false,'completion-unavailable' end
    if #self.queue>=128 then self.stats.rejected=self.stats.rejected+1; return false,'queue-budget' end
    self.pending[owner]=self.pending[owner] or {}
    self.pending[owner][key]=true
    local job={owner=owner,key=key,resource=resource,expiresAt=expiresAt}
    if ticket then job.ticket=ticket end
    local pos=#self.queue+1
    local priority=ticket and ticket.raidPriority
    if priority then
        -- 只在已有团本位置间移动，其他来源保留原位，同级按提交顺序播放。
        for i=pos-1,1,-1 do
            local queued=self.queue[i]
            local rank=queued.ticket and queued.ticket.raidPriority
            if rank then
                if rank>=priority then break end
                self.queue[pos],pos=queued,i
            end
        end
    end
    self.queue[pos]=job
    self.stats.submitted=self.stats.submitted+1
    self:Pump()
    return true
end

local function CancelAt(self,i)
    local job=table.remove(self.queue,i)
    if job.ticket then job.ticket.failure='canceled' end
    local pending=self.pending[job.owner]
    if pending then
        pending[job.key]=nil
        if not next(pending) then self.pending[job.owner]=nil end
    end
    self.stats.canceled=self.stats.canceled+1
end

-- 忽略已出队的请求。即使关闭声音去重，也只撤回原来那一次。
function Playback:CancelPending(ticket)
    if not ticket or ticket.started or ticket.failure then return false end
    for i=#self.queue,1,-1 do
        if self.queue[i].ticket==ticket then CancelAt(self,i); return true end
    end
    return false
end

function Playback:CancelQueued(owner)
    for i=#self.queue,1,-1 do
        if self.queue[i].owner==owner then CancelAt(self,i) end
    end
end

function Playback:CancelOwner(owner)
    self:CancelQueued(owner)
    local pending=self.pending[owner]
    local receipt=self.busy
    if receipt and receipt.owner==owner then
        if self:_Stop(receipt) then
            self.adapter.cancel(self,'completion')
            self.busy=nil
        else
            -- TTS or a failed file stop retains its completion receipt so
            -- canceling a page cannot release overlapping ordinary speech.
            receipt.canceled=true
            if pending and not next(pending) then self.pending[owner]=nil end
            return
        end
    end
    self.pending[owner]=nil
    self:Pump()
end

function Playback:CancelAll()
    self:Hold(self)
    for owner in pairs(self.pending) do self:CancelOwner(owner) end
    self:ReleaseHold(self)
end

return Playback
