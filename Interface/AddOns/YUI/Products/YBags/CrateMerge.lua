local YUI=_G.YUI
local B=YUI and YUI.YBags
if not B or not YUI.IsForever then return end
local A=YUI.API.Bags
local Merge={}
B.CrateMerge=Merge

local function Available()
    local actions=B.Actions
    return B.active and not A.InCombat() and not A.ItemUseIsTargeting() and A.Context()=="travel"
        and not B.bankOpen and not B.guildOpen and not B.Runtime.tradeOpen and not B.BankView.bagDrag
        and not B.Deposit.bagDeposit and not actions.nativeSort and not actions.externalCarrySort
        and not actions.carryBatch and not B.Runtime.finalCarryBatch and not actions.carrySortRecovery
end

local function Readable(item)
    local bag=B.Model.bags[item.bag]
    return bag and B.Runtime.kind[item.bag]=="bags" and B.Runtime.readable[item.bag]
        and bag.space~="keyring" and item.slot>=1 and item.slot<=bag.capacity
end

local function SameItem(item,expected)
    return item and item.bag==expected.bag and item.slot==expected.slot and item.guid==expected.guid
        and not item.guidRetained and item.bound==expected.bound and B.Classification:SameStack(item,expected)
        and not B.Actions:SortProtected(item)
end

local function Larger(a,b)
    if a.count~=b.count then return a.count>b.count end
    if a.bag~=b.bag then return a.bag<b.bag end
    return a.slot<b.slot
end

-- 只读调用方提供的物理格。相同 ID 仍可能有不同链接或绑定状态。
local function Plan(slots,need)
    local groups,seen={},{}
    local best
    for _,item in ipairs(slots) do
        if item.itemID~=slots[1].itemID or item.members then return end
        if item.guid and item.guid~="" and item.link and item.link~="" and not item.guidRetained
            and (item.maxStack or 0)>=need and Readable(item) and not B.Actions:SortProtected(item) then
            local current,err=A.Slot(item.bag,item.slot)
            if err or not SameItem(current,item) or current.count~=item.count or seen[current.guid] then return end
            seen[current.guid]=true
            if current.count>=need then return {} end
            local key=B.Classification:StackKey(current)
            if key and A.Fits(current,B.Model.bags[current.bag]) then
                local group=groups[key]
                if not group then group={total=0,largest=current};groups[key]=group end
                group[#group+1]=current
                group.total=group.total+current.count
                if Larger(current,group.largest) then group.largest=current end
                if group.total>=need and (not best or Larger(group.largest,best.largest)) then best=group end
            end
        end
    end
    if not best then return end
    table.sort(best,Larger)
    local target,steps=best[1],{}
    local total=target.count
    for i=2,#best do
        local source=best[i]
        if B.Classification:SameStack(source,target) and A.Fits(source,B.Model.bags[target.bag]) then
            local amount=math.min(source.count,need-total)
            steps[#steps+1]={source=source,target=target,combine=true,itemID=source.itemID,link=source.link,
                guid=source.guid,bound=source.bound,sourceCount=source.count,targetCount=total,
                count=amount<source.count and amount or nil}
            total=total+amount
            if total==need then return steps end
        end
    end
end

local function EnterCombat()
    Merge:Cancel()
end

local function SessionValid(validate)
    local ok,valid=pcall(validate)
    return ok and valid and Available()
end

local function Release(self)
    local done=self.done
    self.queue,self.validate,self.done=nil,nil,nil
    YUI.Event:OffOwner(self)
    B.Stats.listeners=math.max(0,B.Stats.listeners-1)
    return done
end

-- false 表示未接单，不回调。接单后即使首步同步中断，也只从 Finish 回调一次。
function Merge:Start(slots,need,validate,done)
    if self.queue or B.Actions.queue or type(slots)~="table" or #slots==0
        or type(need)~="number" or need<1 or need~=math.floor(need)
        or type(validate)~="function" or type(done)~="function"
        or not Available() or A.CursorBusy() or not SessionValid(validate) then return false end
    local steps=Plan(slots,need)
    if not steps or self.queue or B.Actions.queue or A.CursorBusy() then return false end
    if #steps==0 then done(true);return true end
    self.queue,self.validate,self.done=steps,validate,done
    YUI.Event:On("PLAYER_REGEN_DISABLED",EnterCombat,self)
    B.Stats.listeners=B.Stats.listeners+1
    if not B.Actions:Start(steps,"crate-merge") and self.queue==steps then
        Release(self)
        return false
    end
    return true
end

function Merge:Cancel()
    if self.queue and B.Actions.queue==self.queue then B.Actions:Stop("cancelled") end
end

function Merge:Finish(queue,reason)
    if self.queue~=queue then return end
    local done=Release(self)
    if reason=="complete" then done(true)
    else done(false,reason or "interrupted") end
end

function Merge:Validate(queue)
    local valid=self.queue==queue and SessionValid(self.validate)
    if B.Actions.queue~=queue then return false end
    if not valid or A.CursorBusy() then B.Actions:Stop("invalid");return false end
    return true
end

function Merge:Matches(op,source,target)
    return Readable(op.source) and Readable(op.target)
        and SameItem(source,op.source) and source.count==op.sourceCount
        and SameItem(target,op.target) and target.count==op.targetCount
        and target.count+(op.count or source.count)<=target.maxStack
end

-- 只归还确证来自本步的光标。拾取或放置都可能同步关闭界面并启动别的队列。
function Merge:Reject(queue,op,reason)
    if B.Actions.queue==queue then
        local cursor=A.CursorItem()
        if cursor and cursor.itemID==op.itemID then A.ClearItemCursorFromSlot(op.source.bag,op.source.slot,op.itemID) end
        if B.Actions.queue==queue then B.Actions:Stop(reason) end
    end
    return false
end

function Merge:CanDrop(queue,op,picked)
    if B.Actions.queue~=queue then return false end
    if not SessionValid(self.validate) then return self:Reject(queue,op,"invalid") end
    if B.Actions.queue~=queue then return false end
    local cursor=A.CursorItem()
    if not picked or not cursor or cursor.itemID~=op.itemID
        or not A.ItemOnCursorFromSlot(op.source.bag,op.source.slot,op.itemID,true) then
        return self:Reject(queue,op,"pickup")
    end
    local current,err=A.Slot(op.target.bag,op.target.slot)
    if err or not Readable(op.source) or not Readable(op.target) or not SameItem(current,op.target)
        or current.count~=op.targetCount or B.Actions:SortProtected(op.source) then
        return self:Reject(queue,op,"changed")
    end
    return B.Actions.queue==queue
end

-- 通用队列还会核对两端数量及解锁状态。未知身份等下一次回执，明确换物立即停。
function Merge:CheckReceipt(waiting,source,sourceError,target,targetError)
    if not self:Validate(self.queue) or B.Actions.waiting~=waiting then return false end
    if sourceError or targetError or not Readable(waiting.source) or not Readable(waiting.target)
        or not target or target.locked or not target.guid or source and (source.locked or not source.guid) then return false end
    if not SameItem(target,waiting.target) or source and not SameItem(source,waiting.source)
        or target.count~=waiting.target.count and target.count~=waiting.expectedTarget
        or source and source.count~=waiting.source.count and source.count~=waiting.expectedSource then
        B.Actions:Stop("changed");return false
    end
    -- 空格也可能是整个包已不可用，须核实当前容量。
    return source~=nil or B.Deposit:GuildSourceSlotExists(waiting.source.bag,waiting.source.slot)
end
