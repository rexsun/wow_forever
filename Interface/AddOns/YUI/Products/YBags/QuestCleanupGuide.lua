local _,YUI=...
YUI=_G.YUI or YUI
local B=YUI and YUI.YBags
if not B then return end

local S,System=YUI.API.Security,YUI.API.System
local Adapter={}
B.QuestCleanupGuide=Adapter

local currentVersion="0.5.0.3"
local eventsByVersion={
    ["0.4.4.2"]={"GUIDE_CHANGED","STEP_CHANGED","QUESTDB_LOADED","QUESTDB_STARTED"},
    [currentVersion]={"GUIDE_CHANGED","STEP_CHANGED","QUESTDB_LOADED","QUESTDB_STARTED",
        "QUESTDB_UPDATED","TABS_CHANGED","ROUTE_CHOSEN","GUIDES_REGISTERED","PACKS_CHANGED"},
}

local function Field(value,key)
    if S.IsSecretValue(value) or type(value)~="table" or not S.CanAccessTable(value) then return end
    local field=rawget(value,key)
    if not S.IsSecretValue(field) then return field end
end

local function Call(fn,...)
    if type(fn)~="function" then return false end
    local ok,value=pcall(fn,...)
    if ok and not S.IsSecretValue(value) then return true,value end
    return false
end

function Adapter:Detach()
    for _,handle in ipairs(self.handles or {}) do Call(self.off,handle) end
    self.handles,self.off,self.failed,self.changed,self.available=nil,nil,nil,nil,nil
    self.provider,self.current=nil,nil
end

function Adapter:Attach(changed)
    self:Detach()
    local ok,loaded=Call(System and System.IsAddOnLoaded,"Polestar")
    self.available=nil
    if ok and loaded==false then self.available=false end
    if not ok or loaded~=true then return end
    local valid,version=Call(System.GetAddOnMetadata,"Polestar","Version")
    local addon=rawget(_G,"Polestar")
    local events=valid and eventsByVersion[version]
    if not events or Field(Field(addon,"API"),"version")~=1 then return end
    local on,off=Field(addon,"On"),Field(addon,"Off")
    if type(on)~="function" or type(off)~="function" then return end
    self.handles,self.off={},off
    for _,event in ipairs(events) do
        local registered,handle=Call(on,event,changed)
        if not registered or not handle then self:Detach();return end
        self.handles[#self.handles+1]=handle
    end
    self.provider,self.current=addon,version==currentVersion
    self.available,self.changed=true,changed
end

local function Fail(self)
    self.failed=true
    if self.changed then self.changed() end
end

-- true 增加保留依据，false 仅表示没有指南保护，nil 表示无法核实。
function Adapter:Read(itemID)
    if S.IsSecretValue(itemID) or type(itemID)~="number" or itemID<1 or itemID%1~=0 then return end
    if self.available==false then return false end
    if self.available~=true or self.failed then return end
    local addon=rawget(_G,"Polestar")
    if S.IsSecretValue(addon) or not rawequal(addon,self.provider) then return Fail(self) end
    local api=Field(addon,"API")
    if Field(api,"version")~=1 then return Fail(self) end
    local apiNegative=true
    if self.current then
        local valid,needed=Call(Field(api,"IsItemNeeded"),itemID)
        if valid and needed==true then return true end
        -- 公开接口会把任务库缺失或底层 nil 也折算为 false，仍须核对原始结果和指南。
        apiNegative=valid and needed==false
    end
    local db=Field(addon,"QuestDB")
    local ok,needed=Call(Field(db,"IsItemNeeded"),itemID)
    if ok and needed==true then return true end
    local keptOK,step=Call(Field(Field(addon,"QoL"),"Kept"),itemID)
    if keptOK and type(step)=="number" and step>=1 and step%1==0 then return true end
    local guidesOK,guides=Call(Field(Field(addon,"Engine"),"ItemGuides"),itemID)
    local match=Field(Field(Field(guides,1),"guide"),"id")
    if guidesOK and type(match)=="string" and match~="" then return true end
    if apiNegative and ok and needed==false and keptOK and step==nil and guidesOK and guides==nil then
        if not self.current then return false end
        local known,running=Call(Field(db,"IsRunning"))
        if known and running==true then return false end
        -- 任务库启动时会通知重查，暂未运行无需锁定为接口故障。
        if known and running==false then return end
    end
    Fail(self)
end
