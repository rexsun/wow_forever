local Y = _G.YUI
local B = Y and Y.YBags
if not B or not Y.IsForever then return end

local G, A = Y.GUI2, Y.API.Bags
local V = {slots={}, rows={}, offset=0}
B.CrateView = V
local GOLD, LIGHT, GREEN, DIM, RED = "ffffd477", "fff6e6cb", "ff7cddb0", "ff9ca7b4", "ffff977d"
local NEXT = {1,.77,.19,1}
local function T(key) return B:T("crate."..key) end
local function Color(text, hex) return "|c"..hex..text.."|r" end
local function Money(price)
    return price and A.MoneyText(price, 12) or T("unpriced")
end
local function Short(name)
    return (name:gsub("^.-：",""):gsub("^.-: ",""))
end
local function Theme()
    return B:GetConfig().skin == "native" and "native" or "dark"
end
local function Text(parent, x, y, width, font, align)
    local line = G:CreateText(parent, "", font or "font.size.md", "color.text.primary")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetWidth(width)
    line:SetJustifyH(align or "LEFT")
    line:SetWordWrap(false)
    line:SetShadowOffset(1,-1)
    return line
end

local ROWS = 4
local WIDTH, HEIGHT = 340, 444
local milestones = {[5]="five",[10]="ten",[20]="twenty"}
local unpack = unpack or table.unpack

local function Tip(owner, itemID, hint)
    GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
    if itemID then GameTooltip:SetItemByID(itemID) end
    if hint then GameTooltip:AddLine(hint,1,.82,.35,true) end
    GameTooltip:Show()
    V.tip=owner
end
local function Leave(owner)
    if owner and V.tip~=owner then return end
    if V.tip and GameTooltip:IsOwned(V.tip) then GameTooltip:Hide() end
    V.tip=nil
end

-- 原生皮肤使用与分解助手相同的标题栏、关闭键与主按钮。暗色皮肤沿用 GUI2。
local function StyleWindow(frame, context)
    if A.InCombat() then return end
    local native=context.source=="native"
    local heading=frame.heading
    heading:ClearAllPoints()
    heading:SetPoint("TOP",0,native and -6 or -16)
    heading:SetFont(heading:GetFont(),native and 14 or 18,"")
    heading:SetShadowOffset(1,-1)
    frame.nativeClose:SetShown(native)
    frame.close:SetShown(not native)
    local r,g,b=G.WindowAppearance:GetAccentColor(context)
    if native then r,g,b=1,.82,0 elseif not r then r,g,b=G:GetColor("color.text.accent") end
    heading:SetTextColor(r,g,b)
    local border=context.border or {G:GetColor("color.border.default")}
    if native then border={.48,.40,.24,1} end
    frame.rule:SetColorTexture(border[1],border[2],border[3],.55)
    local action=frame.action
    action.native:SetShown(native)
    action.modern:SetShown(not native)
    G.WindowAppearance:ApplyFont(action.modern.text,context)
    action:Feedback()
    for _,link in ipairs(frame.links) do
        link.accent={r,g,b}
        G.WindowAppearance:ApplyFont(link.text,context)
        link:RefreshTheme()
    end
    if frame.stock then
        local bg=native and {.12,.10,.07,1} or context.background
        local active=native and {.30,.19,.07,1} or "color.control.active"
        local accent={r,g,b,1}
        for _,b in ipairs({frame.stock,frame.price}) do
            b.gui2SurfaceToken,b.gui2BorderToken=bg,border
            b.gui2TextColorKey="color.text.secondary"
            b.gui2HoverSurfaceToken,b.gui2HoverBorderToken=active,accent
            b.gui2PressedSurfaceToken,b.gui2PressedBorderToken=bg,accent
            b.gui2SelectedSurfaceToken,b.gui2SelectedBorderToken=active,accent
            b.gui2SelectedTextColorKey=accent
            b:RefreshTheme()
        end
    end
    if frame.scroll and frame.scroll.gui2VirtualThumb then
        frame.scroll.gui2VirtualThumb:SetColorTexture(r,g,b,1)
        frame.scroll.gui2VirtualTrack:SetColorTexture(border[1],border[2],border[3],.6)
    end
end

local function PaintLink(self)
    if not self:IsEnabled() then self.text:SetTextColor(G:GetColor("color.text.disabled"))
    elseif self.hovered then self.text:SetTextColor(G:GetColor("color.text.primary"))
    elseif self.accent then self.text:SetTextColor(unpack(self.accent)) end
end
local function Link(frame,parent,label,x,y,width,click)
    local b=G:CreateButtonFrame(parent,{width=width,height=24})
    b:SetPoint("TOPLEFT",x,-y)
    b.text=G:CreateText(b,label,"font.size.md","color.text.accent")
    b.text:SetPoint("RIGHT")
    b.text:SetWidth(width)
    b.text:SetJustifyH("RIGHT")
    b.text:SetWordWrap(false)
    b.RefreshTheme=PaintLink
    b.text.RefreshTheme=function() PaintLink(b) end
    b:SetScript("OnEnter",function(self) self.hovered=true; PaintLink(self) end)
    b:SetScript("OnLeave",function(self) self.hovered=false; PaintLink(self); Leave(self) end)
    b:SetScript("OnHide",function(self) self.hovered=false; Leave(self) end)
    b:SetScript("OnClick",click)
    frame.links[#frame.links+1]=b
    return b
end
local function EnableLink(link,enabled)
    link:SetEnabled(enabled)
    PaintLink(link)
end

local function Feedback(self,state)
    if not self.enabled then state="disabled" else state=state or "normal" end
    self.modern:SetState(state)
    local button=self.native
    if self.enabled then
        local down=state=="pressed"
        button:SetButtonState(down and "PUSHED" or "NORMAL")
        local paint=button:GetScript(down and "OnMouseDown" or "OnMouseUp")
        if paint then paint(button,"LeftButton") end
    end
    if state=="hover" or state=="pressed" then button:LockHighlight() else button:UnlockHighlight() end
end
local function SetAction(self,label,enabled)
    self.modern:SetText(label)
    self.native:SetText(label)
    self.enabled=enabled==true
    self.native:SetEnabled(self.enabled)
    self.modern:SetEnabled(self.enabled)
    self:Feedback(self.inside and "hover" or "normal")
end
local function Action(frame,click)
    local f=G:CreateFrame(frame,{width=160,height=32,mouse=false})
    f:SetPoint("BOTTOM",0,16)
    f.native=G:CreateButtonFrame(f,{template="UIPanelButtonTemplate"})
    f.modern=G:CreateButton(f,"",160,32)
    f.Feedback,f.Update=Feedback,SetAction
    for _,button in ipairs({f.native,f.modern}) do
        button:SetAllPoints(f)
        if click then button:SetScript("OnClick",click) else button:EnableMouse(false) end
    end
    frame.action=f
    return f
end

function V:Raise()
    if A.InCombat() then return end
    for _, f in ipairs({self.left,self.right}) do
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetToplevel(true)
        f:Raise()
    end
end
local function Window(root,title,close)
    local f=G:CreateFrame(root,{width=WIDTH,height=HEIGHT,movable=true,clamped=true})
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnMouseDown",function() V:Raise() end)
    f:SetScript("OnDragStart",function() if not A.InCombat() then f:StartMoving() end end)
    f:SetScript("OnDragStop",function() if not A.InCombat() then f:StopMovingOrSizing() end end)
    f.links={}
    f.heading=G:CreateText(f,title,"font.size.lg","color.text.accent")
    f.close=G:CreateButtonFrame(f,{width=24,height=24})
    f.close:SetPoint("TOPRIGHT",-3,-3)
    for _,angle in ipairs({math.pi/4,-math.pi/4}) do
        local line=G:CreateTexture(f.close,{layer="ARTWORK"})
        line:SetColorTexture(G:GetColor("color.text.primary"))
        line:SetSize(13,2)
        line:SetPoint("CENTER")
        line:SetRotation(angle)
    end
    f.close:SetScript("OnClick",close)
    f.nativeClose=G:CreateButtonFrame(f,{template="UIPanelCloseButton",width=24,height=24})
    f.nativeClose:SetPoint("TOPRIGHT",-2,1)
    f.nativeClose:SetScript("OnClick",close)
    f.rule=G:CreateTexture(f,{layer="ARTWORK"})
    f.rule:SetHeight(1)
    f.rule:SetPoint("BOTTOMLEFT",22,57)
    f.rule:SetPoint("BOTTOMRIGHT",-22,57)
    return f
end

-- 空格、遮罩、悬停层都跟随背包图标形状，避免圆角外露出深色方块。
local function Tile(parent,cx,cy,size,click,passive)
    local slot=G:CreateIconSlot(parent,{size=size,variant="bare",onClick=click,animate=false,crop=true})
    slot:SetPoint("CENTER",parent,"TOPLEFT",cx,-cy)
    slot:EnableMouse(not passive)
    if click then
        slot:RegisterForClicks("LeftButtonUp")
        slot:SetScript("OnClick",click)
        slot:SetScript("OnMouseDown",nil)
        slot:SetScript("OnMouseUp",nil)
    end
    slot.size=size
    if passive then return slot end
    slot.surface=G:CreateTexture(slot,"color.surface.sunken","BACKGROUND")
    slot.surface:SetAllPoints()
    slot.glow=G:CreateTexture(slot,{layer="OVERLAY",subLevel=1})
    slot.glow:SetAllPoints(slot.icon)
    slot.glow:SetColorTexture(1,1,1,.14)
    slot.glow:Hide()
    slot.badge=G:CreateText(slot,"","font.size.sm","color.text.primary")
    slot.badge:SetShadowOffset(1,-1)
    slot.badge:SetDrawLayer("OVERLAY",6)
    slot.badge:SetFont(slot.badge:GetFont(),12,"OUTLINE")
    slot:SetScript("OnEnter",function(self)
        if not self.id then return end
        self.glow:SetShown(self.hint~=nil)
        Tip(self,self.id,self.hint)
    end)
    local function ResetHover(self)
        self.glow:Hide()
        Leave(self)
    end
    slot:SetScript("OnLeave",ResetHover)
    slot:SetScript("OnHide",ResetHover)
    return slot
end

local DONE={.31,.77,.54,1}
local function Paint(slot,id,icon,mode,label,hint)
    local style=B.Appearance.iconRecipe
    local shape,zoom=style and style.shape or "square",style and style.zoom or .03
    if slot.id~=id or slot.hint~=hint then
        if slot.glow then slot.glow:Hide() end
        Leave(slot)
    end
    slot.id,slot.hint=id,hint
    if slot.mode~=mode or slot.shape~=shape or slot.zoom~=zoom then
        slot.mode,slot.shape,slot.zoom=mode,shape,zoom
        local border=mode=="next" and "extraThick" or "thin"
        slot:SetIconAppearance({size=slot.size,shape=shape,zoom=zoom,border=border})
        slot:SetIconBorderColor(mode=="next" and NEXT or mode=="done" and DONE or "color.border.default")
        if slot.surface then
            local mask=G:GetIconAppearanceMask(shape,border) and slot.gui2IconAppearanceMask
            if slot.maskApplied~=mask then
                if slot.maskApplied then
                    slot.surface:RemoveMaskTexture(slot.maskApplied)
                    slot.glow:RemoveMaskTexture(slot.maskApplied)
                end
                if mask then slot.surface:AddMaskTexture(mask); slot.glow:AddMaskTexture(mask) end
                slot.maskApplied=mask
            end
            slot.badge:SetPoint("BOTTOM",slot.icon,"BOTTOM",0,shape=="diamond" and 7 or 4)
        end
    end
    if slot.asset~=icon or not slot.initialized then
        slot.asset,slot.initialized=icon,true
        slot:SetIcon(icon)
        slot.icon:SetShown(icon~=nil)
    end
    slot.icon:SetAlpha(mode=="done" and .58 or mode=="future" and .76 or 1)
    if slot.surface then
        slot.surface:SetShown(not icon)
        slot.badge:SetText(label or "")
    end
end

local function RowHint(row)
    local data=row.data
    if not data then return end
    local e=data.selected
    local hint=e.reason and T(e.reason) or e.available>0 and T("addHint"):format(e.available) or T("reserved")
    Tip(row,e.box,hint)
end
local function MakeRow(parent,index,c)
    local row=G:CreateButtonFrame(parent,{width=296,height=66})
    row:SetPoint("TOPLEFT",19,-80-(index-1)*69)
    row.fill=G:CreateTexture(row,{layer="BACKGROUND"})
    row.fill:SetAllPoints()
    row.hover=G:CreateTexture(row,{layer="HIGHLIGHT"})
    row.hover:SetAllPoints()
    row.hover:SetColorTexture(1,.82,.35,.09)
    row.icon=Tile(row,27,33,42,nil,true)
    row.title=Text(row,56,6,166)
    row.count=Text(row,223,7,67,"font.size.sm","RIGHT")
    row.mat=Tile(row,64,33,16,nil,true)
    row.name=Text(row,77,27,149,"font.size.sm")
    row.price=Text(row,56,46,229,"font.size.sm")
    row.change=Link(parent,row,T("swap"),229,22,61,function()
        if row.data then Leave(); c:Choose(row.data) end
    end)
    row.change:HookScript("OnEnter",function()
        if not row.data then return end
        GameTooltip:SetOwner(row.change,"ANCHOR_RIGHT")
        GameTooltip:SetText(T("materials"))
        for _,e in ipairs(row.data.choices) do
            local name=(row.data.selected==e and "|cffffd477> " or "|cffefefef")..e.matName.." ×"..e.need.."|r"
            GameTooltip:AddDoubleLine(name,e.reason and T(e.reason) or Money(e.price),1,1,1,.87,.85,.75)
        end
        GameTooltip:AddLine(T("pinHint"),.8,.8,.8,true)
        GameTooltip:Show()
        V.tip=row.change
    end)
    row:RegisterForClicks("LeftButtonUp","RightButtonUp")
    row:SetScript("OnClick",function(_,mouse)
        if row.canAdd then Leave(); c:Add(row.data,mouse=="RightButton") end
    end)
    row:SetScript("OnEnter",RowHint)
    row:SetScript("OnLeave",Leave)
    row:SetScript("OnHide",Leave)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel",function(_,delta) V:Scroll(c,delta) end)
    return row
end

local function MakeAction(parent,root,c)
    local face=Action(parent)
    -- 只有上层安全按钮接收点击。下面两种外观只显示状态。
    local b=CreateFrame("Button","YUIBagsCrateAction",parent,"SecureActionButtonTemplate")
    b:SetAllPoints(face)
    b:SetFrameLevel(face:GetFrameLevel()+3)
    b:RegisterForClicks("LeftButtonUp")
    b:SetAttribute("useOnKeyDown",false)
    b:SetScript("PreClick",c.PreClick)
    b:SetScript("PostClick",c.PostClick)
    b:HookScript("OnEnter",function() face.inside=true; face:Feedback("hover") end)
    b:HookScript("OnLeave",function() face.inside=false; face:Feedback() end)
    b:HookScript("OnMouseDown",function(_,key) if key=="LeftButton" then face:Feedback("pressed") end end)
    b:HookScript("OnMouseUp",function() face:Feedback(face.inside and "hover" or "normal") end)
    b:HookScript("OnHide",function() face.inside=false; if not A.InCombat() then face:Feedback() end end)
    root:WrapScript(b,"OnClick",[[
        if button ~= "LeftButton" or not self:GetAttribute("crate-ready")
            or SecureCmdOptionParse("[combat] combat; peace") ~= "peace" then return false end
    ]])
    V.cast,V.host=face,b
end

function V:Create(c)
    local root=CreateFrame("Frame",nil,UIParent,"SecureHandlerStateTemplate")
    root:Hide()
    root:SetAllPoints(UIParent)
    root:SetAttribute("_onstate-combat",[[if newstate=="1" then self:ClearBindings(); self:Hide() end]])
    local function Close() c:Close() end
    root:HookScript("OnHide", Close)
    self.root=root
    self.escape=G:CreateFrame(UIParent,{width=1,height=1,mouse=false,hidden=true})
    B.View:RegisterEscape(self.escape)
    self.escape:SetScript("OnHide",Close)
    local left,right=Window(root,T("title"),Close),Window(root,T("inventory"),Close)
    self.left,self.right=left,right
    left:SetPoint("CENTER",UIParent,"CENTER",-175,0)
    right:SetPoint("TOPLEFT",left,"TOPRIGHT",10,0)
    self.progress=Text(left,24,48,205,"font.size.lg")
    self.clear=Link(left,left,T("clear"),234,44,81,function() c:Clear() end)
    self.track=G:CreateTexture(left,"color.surface.sunken","ARTWORK")
    self.track:SetSize(296,2)
    self.track:SetPoint("TOPLEFT",22,-69)
    self.fill=G:CreateTexture(left,{layer="ARTWORK",subLevel=1})
    self.fill:SetHeight(2)
    self.fill:SetPoint("LEFT",self.track,"LEFT")
    self.fill:SetColorTexture(unpack(NEXT))
    for i=1,9 do
        self.slots[i]=Tile(left,98+((i-1)%3)*72,107+math.floor((i-1)/3)*72,60,function(owner)
            if owner.index and owner.index>=c.head then Leave(); c:Remove(owner.index) end
        end)
    end
    self.box=Tile(left,48,319,50)
    self.plus=Text(left,74,309,20,"font.size.lg","CENTER")
    self.material=Tile(left,120,319,50)
    self.focus=Text(left,156,292,163,"font.size.lg")
    self.need=Text(left,156,313,163,"font.size.md")
    self.held=Text(left,156,334,163,"font.size.sm")
    self.finish=Text(left,22,302,296,"font.size.lg","CENTER")
    self.detail=Text(left,22,331,296,"font.size.md","CENTER")
    self.message=Text(left,20,352,300,"font.size.md","CENTER")
    self.message:SetWordWrap(true)
    self.message:SetHeight(31)
    self.message:SetJustifyV("MIDDLE")
    self.fx=B.CrateFeedback.New(left)
    MakeAction(left,root,c)

    local function Policy(key,x,width)
        local b=G:CreateButton(right,T(key),width,26)
        b:SetPoint("TOPLEFT",x,-43)
        b:SetScript("OnClick",function()
            if c.config.policy~=key then c:Policy() end
        end)
        b:HookScript("OnEnter",function(owner) Tip(owner,nil,T("policyHint")) end)
        b:HookScript("OnLeave",Leave)
        return b
    end
    self.stock=Policy("stock",20,106)
    self.price=Policy("price",130,106)
    right.stock,right.price=self.stock,self.price
    self.refresh=Link(right,right,T("refresh"),240,44,78,function() c:Refresh(true) end)
    for i=1,ROWS do self.rows[i]=MakeRow(right,i,c) end
    self.scroll=G:CreateVirtualScrollBar(right,{width=11,height=273,onFirstIndexChanged=function(first)
        if c.open and not A.InCombat() then self:Scroll(c,self.offset+1-first) end
    end})
    self.scroll:SetPoint("TOPRIGHT",-10,-80)
    right.scroll=self.scroll
    right:EnableMouseWheel(true)
    right:SetScript("OnMouseWheel",function(_,delta) self:Scroll(c,delta) end)
    self.empty=Text(right,22,165,296,"font.size.md","CENTER")
    self.empty:SetWordWrap(true)
    self.empty:SetHeight(86)
    self.cost=Text(right,20,360,300,"font.size.md","CENTER")
    self.add=Action(right,function() c:Add() end)
    for _,frame in ipairs({left,right}) do
        G.WindowAppearance:Register(frame,{themeProvider=Theme,heading=frame.heading,role="helper",
            blizzardWindow="professions",nativeBorderOverflow=true,onRefresh=StyleWindow})
    end
end

-- 一页固定九箱。满页封箱期间和最后一箱完成后都停在刚完成的那页。
local function PageOffset(c,size)
    local anchor=c.fullPage and c.done or math.min(c.head,#c.queue)
    return math.floor(math.max(0,anchor-1)/size)*size
end
function V:ResultSlot(c)
    return self.slots[c.done-PageOffset(c,#self.slots)]
end

function V:Scroll(c,delta)
    local nextOffset=math.min(math.max(0,#c.rows-ROWS),math.max(0,self.offset-delta))
    if self.offset==nextOffset then return end
    Leave()
    self.offset=nextOffset
    self:Inventory(c)
end

function V:Inventory(c)
    local busy=c.attempt or c.merge
    local n=#c.rows
    self.offset=math.min(self.offset,math.max(0,n-ROWS))
    self.scroll:SetScrollState(self.offset+1,n,ROWS,true)
    local stock=c.config.policy=="stock"
    self.stock:SetEnabled(not busy)
    self.price:SetEnabled(not busy)
    self.stock:SetState(busy and "disabled" or stock and "selected" or "normal")
    self.price:SetState(busy and "disabled" or not stock and "selected" or "normal")
    EnableLink(self.refresh,not busy)
    self.refresh.text:SetText(T(c.problem=="split" and "prepare" or "refresh"))
    self.empty:SetShown(n==0)
    self.empty:SetText(T(c.items and "empty" or "waiting"))
    for i,row in ipairs(self.rows) do
        local data=c.rows[self.offset+i]
        local e=data and data.selected
        if V.tip==row.change and data~=row.data then Leave() end
        row.data=data
        row:SetShown(e~=nil)
        row.canAdd=e~=nil and e.available>0 and not busy and not c.items.locked
        if e then
            Paint(row.icon,e.box,e.icon,"inventory")
            Paint(row.mat,e.mat,e.matIcon,"inventory")
            row.icon.icon:SetDesaturated(e.available==0)
            row.title:SetText(Color(Short(e.name).." ×"..data.total,e.available>0 and LIGHT or DIM))
            row.name:SetText(Color(e.matName.." ×"..e.need,e.reason and DIM or GOLD))
            local quote=e.price and T("unitCost"):format(Money(e.price)) or T("unpriced")
            if e.reason=="missing" then quote=T("lack"):format(e.need-e.owned) end
            row.price:SetText(Color(T("held"):format(e.owned).."    ·    "..quote,DIM))
            EnableLink(row.change,not busy and #data.choices>1)
            row.change.text:SetText(T(c.prefs[e.box] and "pinned" or "swap"))
            row.count:SetText(e.available>0 and Color(T("can"):format(e.available),GREEN)
                or data.queued==data.total and Color(T("queued"),DIM)
                or e.reason and Color(T(e.reason),RED) or Color(T("reserved"),DIM))
            row.fill:SetColorTexture(.78,.61,.29,e.available>0 and .10 or .035)
            row.hover:SetShown(row.canAdd)
            if V.tip==row then RowHint(row) end
        end
    end
    self.cost:SetText(c.available>0 and T("cost"):format(Money(c.cost),c.estimate)
        or c.head<=#c.queue and T("review") or "")
    self.add:Update(T("add"):format(c.available),not busy and c.available>0 and c.items and not c.items.locked)
end

-- 预览仅展示可加入的第一种材料，入队后始终以固定的队首为准。
local function Suggested(c)
    if c.done~=0 or not c.items or c.items.locked then return end
    for _,row in ipairs(c.rows) do
        if row.selected and row.selected.available>0 then return row.selected end
    end
end
local function Preview(self,c,entry)
    local e=entry or Suggested(c)
    self.box:SetShown(e~=nil)
    self.material:SetShown(e~=nil)
    self.plus:SetText(e and Color("+",GOLD) or "")
    self.finish:SetShown(not e)
    self.detail:SetShown(not e)
    self.focus:SetShown(e~=nil)
    self.need:SetShown(e~=nil)
    self.held:SetShown(e~=nil)
    if e then
        Paint(self.box,e.box,e.icon,entry and "next" or "preview")
        Paint(self.material,e.mat,e.matIcon,"material","×"..e.need)
        self.focus:SetText(Color(Short(e.name),GOLD))
        self.need:SetText(Color(e.matName.." ×"..e.need,LIGHT))
        local held=c.items and c.items[e.mat] and c.items[e.mat].total or 0
        local status=not entry and "suggested" or c.attempt and "packing" or "next"
        self.held:SetText(T(status).."   ·   "..T("held"):format(held))
    elseif c.done>0 then
        self.finish:SetText(Color(T("result"):format(c.done),GREEN))
        self.detail:SetText(T("elapsed"):format(math.floor(c.elapsed/60),c.elapsed%60))
    else
        self.finish:SetText(T(c.items and "unavailable" or "waiting"))
        self.detail:SetText(#c.rows>0 and T("chooseOther") or "")
    end
end

function V:RenderQueue(c)
    local offset=PageOffset(c,#self.slots)
    for i,slot in ipairs(self.slots) do
        local index=offset+i
        local entry=c.queue[index]
        local result=c.results[index]
        slot.index=entry and index or nil
        if entry and index<=c.done then
            Paint(slot,result and result.id or entry.box,result and result.icon or entry.icon,"done",Color(T("sealed"),GREEN))
        elseif entry then
            local nextBox=index==c.head
            Paint(slot,entry.box,entry.icon,nextBox and "next" or "future",nextBox and Color(T("next"),GOLD) or tostring(index),
                T("removeHint"):format(entry.matName,entry.need))
        else
            Paint(slot,nil,nil,"empty")
        end
    end
end

function V:Render(c)
    local n=#c.queue
    local e=c.queue[c.head]
    self.progress:SetText(n==0 and T("waitingQueue") or not e and Color(T("complete"),GOLD)
        or T("progress"):format(c.done,n))
    self.track:SetShown(n>0)
    self.fill:SetShown(c.done>0)
    self.fill:SetWidth(math.max(1,296*c.done/math.max(n,1)))
    EnableLink(self.clear,n>0 and not c.attempt)
    self:RenderQueue(c)
    Preview(self,c,e)
    local msg=c.merge and "merging" or c.attempt and "hold" or c.notice or c.problem or (e and milestones[c.done])
    local text
    if msg then text=Color(T(msg),(not c.merge and (c.notice or c.problem)) and RED or GOLD)
    elseif c.done>0 then text=Color(T("favor"):format(c.done,c.favor),GREEN)
    elseif e then text=T("noAuto")
    elseif c.available>0 then text=T("single") end
    self.message:SetText(text or "")
    local label=T(c.merge and "merging" or c.attempt and "packing" or "pack")
    self.cast:Update(label..(c.config.shortcut and "   [F8]" or ""),c.ready and not c.merge and not c.attempt)
    self:Inventory(c)
end

local function ReleaseDriver()
    V.root:Hide()
    ClearOverrideBindings(V.root)
    UnregisterStateDriver(V.root,"combat")
    Y.Event:OffOwner(V)
    V.deferred=nil
end

function V:Bind(config)
    if A.InCombat() then return end
    ClearOverrideBindings(self.root)
    if config.shortcut and self.root:IsVisible() then
        SetOverrideBindingClick(self.root,true,"F8","YUIBagsCrateAction","LeftButton")
    end
end

function V:Show(c)
    if self.deferred then ReleaseDriver() end
    self.offset=0
    RegisterStateDriver(self.root,"combat","[combat] 1; 0")
    G.WindowAppearance:Refresh(self.left)
    G.WindowAppearance:Refresh(self.right)
    self.root:Show()
    self.escape:Show()
    self:Raise()
    self:Bind(c.config)
end

function V:Hide()
    Leave()
    self.escape:Hide()
    for _,row in ipairs(self.rows) do row.data=nil end
    if A.InCombat() then
        if not self.deferred then
            self.deferred=true
            Y.Event:On("PLAYER_REGEN_ENABLED",ReleaseDriver,self)
        end
    else
        ReleaseDriver()
    end
end
