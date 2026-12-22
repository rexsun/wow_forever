local _,YUI=...
YUI=_G.YUI or YUI
local B=YUI and YUI.YBags
if not B then return end

local A,S=YUI.API.Bags,YUI.API.Security
local QuestItemData=YUI.QuestItemData
local Guide=B.QuestCleanupGuide
local Cleanup={items={},quests={}}
B.QuestCleanup=Cleanup

local function Text(key,...)
    local value=B:T("quest_cleanup."..key)
    return select("#",...)>0 and value:format(...) or value
end

local function PlayerWindow()
    local w=B.View and B.View.windows.player
    if w and w.open then return w end
end

function Cleanup:IsSupported() return YUI.IsForever==true end

function Cleanup:Invalidate(guideOnly)
    if not self.enabled then return end
    wipe(self.items)
    if not guideOnly then
        wipe(self.quests)
        self.active,self.needed,self.logComplete,self.objectivesPending=nil,nil,nil,nil
    end
    self.dirty=true
    if B.active and PlayerWindow() then B:QueueFlush() end
end

local function GuideChanged() Cleanup:Invalidate(true) end

local function AddonLoaded(_,name)
    if name~="Polestar" then return end
    Guide:Attach(GuideChanged)
    GuideChanged()
end

local function QuestLogUpdated()
    if Cleanup.active and (not Cleanup.logComplete or Cleanup.objectivesPending) then Cleanup:Invalidate() end
end

local function QuestDataLoaded(_,questID,success)
    if Cleanup.objectivesPending and S.SafeBoolean(success)==true and Cleanup.active[S.SafeNumber(questID)] then
        Cleanup:Invalidate()
    end
end

function Cleanup:Enable()
    if self.enabled or not self:IsSupported() then return end
    self.enabled=true
    local data=B.QuestCleanupData
    local build=A.QuestCleanupBuild()
    self.clientBuild=build
    self.reviewedCompatible=data and QuestItemData and QuestItemData.IsCompatible(data.build,build)
    if B.LoadQuestItemRelations and QuestItemData and QuestItemData.IsCompatible(B.QuestItemRelationsBuild,build) then
        B.QuestItemRelations=B.QuestItemRelations or B.LoadQuestItemRelations()
        if B.LoadQuestUsage and QuestItemData.IsCompatible(B.QuestUsageBuild,build) then
            self.usage=B.LoadQuestUsage()
        end
    else
        B.QuestItemRelations=nil
    end
    Guide:Attach(GuideChanged)
    YUI.Event:On("ADDON_LOADED",AddonLoaded,self)
    YUI.Event:On("QUEST_LOG_UPDATE",QuestLogUpdated,self)
    YUI.Event:On("QUEST_DATA_LOAD_RESULT",QuestDataLoaded,self)
    B.Stats.listeners=B.Stats.listeners+3
end

function Cleanup:Disable()
    if not self.enabled then return end
    self.enabled=nil
    self:Cancel()
    Guide:Detach()
    YUI.Event:OffOwner(self)
    B.Stats.listeners=B.Stats.listeners-3
    wipe(self.items);wipe(self.quests)
    B.QuestItemRelations=nil
    self.usage=nil
    self.active,self.needed,self.logComplete,self.objectivesPending,self.dirty=nil,nil,nil,nil,nil
    self.clientBuild=nil
    self.reviewedCompatible=nil
end

function Cleanup:Refresh()
    if self.dirty and PlayerWindow() then
        self.dirty=nil
        if B.View.RefreshQuestCleanup then B.View:RefreshQuestCleanup() end
    end
end

local function QuestTitle(questID)
    return A.QuestCleanupTitle(questID) or Text("quest_id",questID)
end

local function ReputationReason(use,clientBuild)
    local quests={}
    for i,questID in ipairs(use.quests) do
        local key="quest_name_"..questID
        local name=Text(key)
        if name=="quest_cleanup."..key then name=QuestTitle(questID) end
        quests[i]=Text("reputation_quest",name)
    end
    local message=Text("reason_reputation",table.concat(quests,Text("reputation_or")),
        use.amount,Text("faction_"..use.faction),use.reputation)
    if use.vendor and QuestItemData.IsCompatible(use.vendorBuild,clientBuild) then
        message=message..Text("reason_vendor_reward")
    end
    return message
end

function Cleanup:QuestState(questID)
    local state=self.quests[questID]
    if state then return state end
    local active,complete,repeatable
    if self.active[questID] then active=true
    else active,complete,repeatable=A.QuestCleanupState(questID) end
    state={active=active,complete=complete,repeatable=repeatable}
    self.quests[questID]=state
    return state
end

local function Result(status,reason,questID)
    if status=="unknown" then return {status=status,discardBlocked=true} end
    return {status=status,reason=questID and Text(reason,QuestTitle(questID)) or Text(reason),
        reasonKey=reason,questID=questID,discardBlocked=status~="clear"}
end

local function UserProtected(item)
    local config=B:GetConfig()
    return config.favorites[tostring(item.itemID)] or config.locks[item.key]
end

local function UsageQuest(active,usage)
    if type(usage)~="table" then return end
    for index=2,#usage,2 do
        if active[usage[index]] then return usage[index] end
    end
end

function Cleanup:Classify(item,record,neededBy,generated,use,usage)
    if neededBy then return Result("active","reason_active",neededBy) end
    if item.questID then
        if item.questVisual=="starter" then return Result("keep","reason_starter",item.questID) end
        if item.questVisual=="item" or self:QuestState(item.questID).active==true then
            return Result("active","reason_active",item.questID)
        end
    end
    if generated and generated[1]~=0 then return Result("keep","reason_starter",generated[1]) end
    if use and self.logComplete then return Result("keep","reason_reuse") end
    local associationKnown=false
    if record and record.byproduct then
        local state=self:QuestState(record[1])
        if state.active~=false or state.complete~=true or state.repeatable~=false then
            return Result("keep","role_byproduct")
        end
    end
    if record then
        local unfinished,repeatable,unreadable
        for _,questID in ipairs(record) do
            associationKnown=associationKnown or item.questID==questID
            local state=self:QuestState(questID)
            if state.active==true then return Result("active","reason_active",questID) end
            if state.repeatable==true then repeatable=repeatable or questID end
            if state.active==false and state.complete==false then unfinished=unfinished or questID end
            if state.active~=false or state.complete~=true or state.repeatable~=false then unreadable=true end
        end
        if use then return Result("keep","reason_reuse") end
        if repeatable then return Result("keep","reason_repeatable",repeatable) end
        if unfinished then return Result("keep",record.starter and "reason_starter" or "reason_unfinished",unfinished) end
        if record.keep then return Result("keep","reason_reuse") end
        if not unreadable and #record>0 and record.questOnly and record.verified and item.classID==(record.classID or 12)
            and self.reviewedCompatible and self.logComplete and not self.objectivesPending
            and (not record.since or usage and QuestItemData.IsCompatible(record.since,self.clientBuild))
            and (item.questID==nil or associationKnown) then
            -- The usage index may add a dependency. It never supplies discard approval.
            if type(usage)=="table" then
                for index=2,#usage,2 do
                    local state=self:QuestState(usage[index])
                    if state.active==true then return Result("active","reason_active",usage[index]) end
                    if state.active~=false or state.complete~=true or state.repeatable~=false then
                        return Result("keep","role_"..usage[1])
                    end
                end
            end
            if generated then
                for index=2,#generated do
                    local questID=generated[index]
                    local state=self:QuestState(questID)
                    if state.active==true then return Result("active","reason_active",questID) end
                    if state.repeatable==true then return Result("keep","reason_repeatable",questID) end
                    if state.active==false and state.complete==false then
                        return Result("keep","reason_unfinished",questID)
                    end
                    if state.active~=false or state.complete~=true or state.repeatable~=false then
                        return Result("unknown")
                    end
                end
            end
            local protected=Guide:Read(item.itemID)
            if protected==true then return Result("keep","reason_guide") end
            if protected==nil then return Result("unknown") end
            if record.byproduct then return Result("clear","reason_byproduct") end
            if type(usage)=="table" and usage[1]=="read" then return Result("clear","reason_read") end
            if #record==1 then return Result("clear","reason_done_quest",record[1]) end
            return Result("clear","reason_done")
        end
    end
    if use then return Result("keep","reason_reuse") end
    return Result("unknown")
end

local function ActiveQuest(active,quests)
    if not quests then return end
    for _,questID in ipairs(quests) do
        if active[questID] then return questID end
    end
end

function Cleanup:Resolve(item,record,generated,neededBy,use,usage)
    neededBy=neededBy or ActiveQuest(self.active,generated) or UsageQuest(self.active,usage)
        or use and ActiveQuest(self.active,use.quests)
    -- 普通消耗品和只核实了交付用途的记录，依靠角色当前日志确认任务关系。
    if record and (record.ordinary or record.activeOnly) and not neededBy then
        local questID=item.questID
        if questID and self.active[questID] then
            neededBy=questID
        else
            for _,related in ipairs(record) do
                if self.active[related] or record.activeOnly and self:QuestState(related).active==true then
                    neededBy=related;break
                end
            end
        end
        if not neededBy then
            if record.ordinary then return end
            record=nil
        end
    end
    if item.quest or item.questID or item.classID==12 or record or neededBy or use or generated and generated[1]~=0 then
        local result=self:Classify(item,record,neededBy,generated,use,usage)
        if usage then
            local role=type(usage)=="table" and usage[1] or usage
            if result.status=="unknown" then result=Result("keep","role_"..role) end
            result.role=role
        end
        result.itemID=item.itemID
        return result
    end
end

function Cleanup:MaterialHint(result)
    if result.materialQuestID then return Text("reason_material_candidate",QuestTitle(result.materialQuestID)) end
end

function Cleanup:Get(item)
    if not self.enabled or not item or not item.itemID or item.empty or item.held or item.space=="keyring" then return end
    if not self.active then
        local active,needed,complete,pending=A.QuestCleanupLog()
        self.active,self.needed,self.logComplete,self.objectivesPending=active or {},needed or {},complete,pending
    end
    local id=item.itemID
    local neededBy=self.needed[id] or self.needed[item.name]
    local cache=self.items[id]
    local result
    if cache and cache.questID==item.questID and cache.visual==item.questVisual and cache.classID==item.classID
        and cache.quest==item.quest and cache.neededBy==neededBy then
        result=cache.result
    else
        local record,generated,materials,use=B:GetQuestItemRelation(id,true)
        local usage=self.usage and self.usage[id]
        if record and record.byproduct and not QuestItemData.IsCompatible(record.since,self.clientBuild) then
            record=nil
        end
        if use and not QuestItemData.IsCompatible(use.sourceBuild,self.clientBuild) then use=nil end
        if not (record or generated or materials or use or neededBy or item.quest or item.questID or item.classID==12) then return end
        result=self:Resolve(item,record,generated,neededBy,use,usage)
        if result and use then
            result.reason=ReputationReason(use,self.clientBuild)
            result.reputation=true
        end
        local materialQuestID=(not result or result.status~="clear") and ActiveQuest(self.active,materials)
        if materialQuestID then
            result=result or {discardBlocked=true}
            result.materialQuestID=materialQuestID
        end
        cache={questID=item.questID,visual=item.questVisual,classID=item.classID,quest=item.quest,
            neededBy=neededBy,result=result}
        self.items[id]=cache
    end
    if result and result.status and result.status~="unknown" and UserProtected(item) then
        if not cache.marked then
            local marked=Result("keep","reason_marked")
            marked.itemID,marked.role,marked.detailSource=id,result.role,result
            cache.marked=marked
        end
        return cache.marked
    end
    return result
end

-- Build detail rows only for a tooltip or a non-empty search. Never scan the bag here.
local function RowOrder(a,b)
    if a.priority~=b.priority then return a.priority<b.priority end
    return a.order<b.order
end

function Cleanup:Details(result)
    if not result.itemID or not self.active or result.status=="unknown" then return end
    if result.rows then return result.rows end
    if result.detailSource then
        result.rows=self:Details(result.detailSource)
        return result.rows
    end
    local rows,seen={},{}
    local function Add(id,amount)
        if not id or id==0 then return end
        if seen[id] then
            if amount and amount>0 then seen[id].amount=amount end
            return
        end
        local state=self:QuestState(id)
        local active=state.active or result.status=="active" and id==result.questID
        local done=not active and state.complete and state.repeatable==false
        local row={id=id,name=QuestTitle(id),amount=amount,active=active,done=done,
            priority=active and 1 or done and 3 or 2,order=#rows+1}
        rows[#rows+1],seen[id]=row,row
    end
    local id=result.itemID
    local record,generated=B:GetQuestItemRelation(id,true)
    local usage=self.usage and self.usage[id]
    if result.status=="active" then Add(result.questID) end
    if record and not record.byproduct then
        for _,questID in ipairs(record) do Add(questID) end
    end
    if type(usage)=="table" then
        for i=2,#usage,2 do Add(usage[i],usage[i+1]) end
    end
    if generated then
        for _,questID in ipairs(generated) do Add(questID) end
    end
    if #rows>1 then table.sort(rows,RowOrder) end
    result.rows=rows
    return rows
end

function Cleanup:Hint(result,rows)
    if not rows or not result.role then return result.reason end
    local total,ready=0,true
    for _,row in ipairs(rows) do
        if not row.active then break end
        row.ready=A.QuestCleanupReady(row.id)==true
        if not row.ready then ready=false end
        if total and row.amount and row.amount>0 then total=total+row.amount else total=nil end
    end
    if result.reputation or result.reasonKey=="reason_guide" or result.reasonKey=="reason_repeatable"
        or result.reasonKey=="reason_reuse" or result.reasonKey=="reason_marked" then return result.reason end
    if result.status=="clear" then
        if result.role=="read" or result.role=="byproduct" then return result.reason end
        return Text("hint_done")
    end
    if result.status=="active" then
        -- 多项任务可能各自可交，但结算时会消耗同一批材料。
        if total and total>1 and (not ready or rows[2] and rows[2].active) then
            local carried=A.ItemCount(result.itemID)
            if carried and carried<total then return Text("hint_missing",total-carried) end
            if carried and not ready then return Text("hint_collected") end
        end
        if ready and rows[1] and rows[1].active then return Text("hint_ready") end
        return Text("hint_active")
    end
    if result.reasonKey=="reason_starter" then return Text("role_starter") end
    if result.role=="delivery" and #rows>1 then
        local record=B.QuestCleanupData[result.itemID]
        if record and record.followup then
            local first,second=self.quests[record[1]],self.quests[record[2]]
            if first and first.active==false and first.complete and first.repeatable==false
                and second and second.active==false and second.complete==false and second.repeatable==false then
                return Text("hint_followup")
            end
        end
        return Text("hint_links",#rows)
    end
    return Text("role_"..result.role)
end

function Cleanup:RowHint(row)
    if row.active then
        local label=Text(row.ready and "hint_ready" or "hint_active")
        if row.amount and row.amount>0 then return Text("hint_need_active",label,row.amount) end
        return label
    end
    if row.done then return Text("hint_done") end
    if row.amount and row.amount>0 then return Text("hint_need",row.amount) end
    local state=self.quests[row.id]
    if state and state.repeatable then return Text("hint_repeat") end
    if state and state.active==false and state.complete==false then return Text("hint_idle") end
    return Text("hint_related")
end

function Cleanup:MatchesQuest(result,query)
    local rows=self:Details(result)
    if not rows then return false end
    local term=query:match("^%s*(.-)%s*$"):lower()
    for _,row in ipairs(rows) do
        if row.name:lower():find(term,1,true) or tostring(row.id)==term then return true end
    end
    return false
end

local function CanDiscard()
    local w=PlayerWindow()
    local runtime=B.Runtime
    return Cleanup.enabled and B.active and w and w.questCleanup and not A.InCombat() and not A.CursorBusy()
        and not B.bankOpen and not B.guildOpen and A.Context()=="travel"
        and not (runtime and (runtime.merchantOpen or runtime.tradeOpen or runtime.mailOpen or runtime.auctionOpen or runtime.socketOpen))
        and not (B.BankView and B.BankView.bagDrag)
        and not B.Actions:BlocksItemInput() and not B.Actions.nativeSort and not B.Actions.queue
end

function Cleanup:Cancel()
    local request=self.request
    self.request=nil
    if request and request.timeout then
        request.timeout:Cancel()
        B.Stats.timers=B.Stats.timers-1
    end
    local dialog=self.dialog
    if dialog and dialog:IsShown() then dialog:Hide() end
end

local function Stop(key)
    Cleanup:Cancel()
    B:Notify("quest_cleanup."..key)
end

local function CanDiscardStack(expected,current)
    if expected.status~="clear" then return end
    if not A.MatchesQuestCleanupStack(expected,current) or UserProtected(current) then return end
    local result=Cleanup:Get(current)
    return result and not result.discardBlocked and result.status==expected.status and result.reason==expected.reason
end

function Cleanup:Observe(settled)
    local request=self.request
    if not request or not request.waiting or request.submitting then return end
    if A.QuestCleanupPopup() or A.CursorBusy() then return end
    local discarded=A.QuestCleanupDiscarded(request.items[request.index])
    if discarded==true then
        if request.timeout then
            request.timeout:Cancel();request.timeout=nil
            B.Stats.timers=B.Stats.timers-1
        end
        request.waiting=nil
        request.index=request.index+1
        if request.index>#request.items then self:Cancel()
        elseif CanDiscard() then self.dialog:ShowRequest(request)
        else Stop("blocked") end
    elseif settled then
        Stop("failed")
    end
end

function Cleanup:OnInput(event)
    local request=self.request
    if not request then return end
    if event=="PLAYER_REGEN_DISABLED" then self:Cancel()
    elseif event=="CURSOR_CHANGED" and request.waiting then B:QueueFlush() end
end

local function Accept()
    local request=Cleanup.request
    if not request or request.waiting or request.submitting then return false end
    if not CanDiscard() then Stop("blocked");return false end
    -- A click may follow a quest change before the batched view refresh.
    Cleanup:Invalidate()
    local expected=request.items[request.index]
    if not CanDiscardStack(expected,A.Slot(expected.bag,expected.slot)) then Stop("changed");return false end
    request.submitting=true
    local state=A.DeleteQuestCleanupStack(expected)
    request.submitting=nil
    if Cleanup.request~=request then return false end
    if not state then Stop("failed");return false end
    request.waiting=true
    Cleanup.dialog.ok:SetEnabled(false)
    if state=="confirmation" then
        request.hiding=true
        Cleanup.dialog:Hide()
        request.hiding=nil
    end
    request.timeout=C_Timer.NewTimer(30,function()
        if Cleanup.request~=request then return end
        request.timeout=nil
        B.Stats.timers=B.Stats.timers-1
        Cleanup:Observe(true)
        if request.waiting and Cleanup.request==request then Stop("failed") end
    end)
    B.Stats.timers=B.Stats.timers+1
    B:MarkBag(expected.bag)
    Cleanup:Observe(false)
    return false
end

local function Dialog(w)
    if Cleanup.dialog then return Cleanup.dialog end
    local dialog=B.View:CreateQuestCleanupConfirmation(w,Accept)
    dialog:HookScript("OnHide",function()
        local request=Cleanup.request
        if request and not request.hiding then Cleanup:Cancel() end
    end)
    Cleanup.dialog=dialog
    return dialog
end

function Cleanup:Request(items,status)
    if self.request or status~="clear" then return end
    if not CanDiscard() then return Stop("blocked") end
    local selected,seen={},{}
    for _,item in ipairs(items) do
        local key=item.bag and item.slot and (item.bag..":"..item.slot)
        if key and not seen[key] and not UserProtected(item) then
            local bag=B.Model.bags[item.bag]
            local model=bag and bag.slots[item.slot]
            local result=self:Get(model)
            if not result or result.status~=status or not item.link or model~=item then return Stop("changed") end
            if result.discardBlocked then return Stop("blocked") end
            local current=A.Slot(item.bag,item.slot)
            local snapshot={bag=item.bag,slot=item.slot,guid=item.guid or current and current.guid,itemID=item.itemID,link=item.link,
                count=item.count,name=item.name or item.link,icon=item.icon or 134400,quality=item.quality,status=status,reason=result.reason}
            if not CanDiscardStack(snapshot,current) then return Stop("changed") end
            seen[key]=true
            selected[#selected+1]=snapshot
        end
    end
    if #selected==0 then return end
    local dialog=Dialog(PlayerWindow())
    self.request={items=selected,index=1,status=status}
    dialog:ShowRequest(self.request)
end
