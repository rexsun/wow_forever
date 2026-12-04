local _,YUI=...
YUI=_G.YUI or YUI
local B=YUI and YUI.YBags
if not B then return end

local S,System=YUI.API.Security,YUI.API.System
local Adapter={}
B.QuestCleanupGuide=Adapter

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
end

function Adapter:Attach(changed)
    self:Detach()
    local ok,loaded=Call(System and System.IsAddOnLoaded,"Polestar")
    self.available=nil
    if ok and loaded==false then self.available=false end
    if not ok or loaded~=true then return end
    local valid,version=Call(System.GetAddOnMetadata,"Polestar","Version")
    local addon=rawget(_G,"Polestar")
    if not valid or version~="0.4.4.2" or Field(Field(addon,"API"),"version")~=1 then return end
    local on,off=Field(addon,"On"),Field(addon,"Off")
    if type(on)~="function" or type(off)~="function" then return end
    self.handles,self.off={},off
    for _,event in ipairs({"GUIDE_CHANGED","STEP_CHANGED","QUESTDB_LOADED","QUESTDB_STARTED"}) do
        local registered,handle=Call(on,event,changed)
        if not registered or handle==nil then self:Detach();return end
        self.handles[#self.handles+1]=handle
    end
    self.available,self.changed=true,changed
end

-- Only a confirmed positive answer adds protection. An incompatible provider is unknown.
function Adapter:Read(itemID)
    if self.available==false then return false end
    if self.available~=true or self.failed then return end
    local addon=rawget(_G,"Polestar")
    local ok,needed=Call(Field(Field(addon,"QuestDB"),"IsItemNeeded"),itemID)
    if ok and needed==true then return true end
    local keptOK,step=Call(Field(Field(addon,"QoL"),"Kept"),itemID)
    if keptOK and type(step)=="number" and step>=1 and step%1==0 then return true end
    local guidesOK,guides=Call(Field(Field(addon,"Engine"),"ItemGuides"),itemID)
    local match=Field(Field(Field(guides,1),"guide"),"id")
    if guidesOK and type(match)=="string" and match~="" then return true end
    if ok and needed==false and keptOK and step==nil and guidesOK and guides==nil then return false end
    self.failed=true
    if self.changed then self.changed() end
end
