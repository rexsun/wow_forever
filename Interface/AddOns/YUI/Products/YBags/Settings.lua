local YUI=_G.YUI
local B=YUI and YUI.YBags
if not B then return end
local S,G,A=YUI.Settings,YUI.GUI2,YUI.API.Bags
local Render
local pageWidth=740
local forever=B.client=="forever"
local tabs=forever and {"general","bags","bank","guild","rules","cache"} or {"appearance","rules","deposit","currencies","cache"}
local sections={bags={"layout","currencies"},bank={"personal","shared"}}
local aliases={appearance="general",layout="bags",currencies="bags",personal="bank",shared="bank",deposit="guild"}
local state={rule=1,target="bank",currencyQuery="",peerDraft="",currencyKind="currency",currencyID=""}
function B:SetSettingsRoute(tab,subtab)
    if tab==nil then tab,subtab=self.SettingsTab,self.SettingsSubtab end
    if forever then
        if aliases[tab] then subtab,tab=tab,aliases[tab] end
        if tab=="bags" then subtab=subtab=="currencies" and "currencies" or "layout"
        elseif tab=="bank" then subtab=subtab=="shared" and "shared" or "personal"
        else
            subtab=nil
            if tab~="guild" and tab~="cache" and tab~="rules" then tab="general" end
        end
    else
        if tab=="bags" then tab=subtab=="currencies" and "currencies" or "appearance"
        elseif tab=="bank" or tab=="personal" or tab=="shared" or tab=="guild" then
            state.target=tab=="guild" and "guild" or (tab=="shared" or subtab=="shared") and "shared" or "bank"
            tab="deposit"
        elseif tab~="deposit" and tab~="currencies" and tab~="cache" and tab~="rules" then tab="appearance" end
        subtab=nil
    end
    self.SettingsTab,self.SettingsSubtab=tab,subtab
end
local function T(key) return B:T(key) end
local function Rerender(parent) S:ClearConfig(parent);Render(parent) end
local function Action(label,callback,tone)
    return {type="button",text=label,controlWidth=176,height=26,onClick=callback,tone=tone}
end
local function Input(label,value,set)
    return {type="custom",label=label,render=function(container,control,width)
        local committed=tostring(value or "")
        local function Commit(owner)
            local text=owner:GetText()
            if text~=committed then committed=text;set(text) end
        end
        local edit=G.Form:CreateEditBox(container,{width=math.min(width,control.width or width),height=26,text=committed,
            autoFocus=false,placeholder=control.placeholder,searchPlaceholder=control.searchPlaceholder,onFocusLost=Commit})
        edit:SetMaxLetters(160)
        edit:SetScript("OnEnterPressed",function(owner) Commit(owner);owner:ClearFocus() end)
        edit:SetScript("OnEscapePressed",function(owner) owner:SetText(committed);owner:ClearFocus() end)
        return edit
    end}
end
local function Group(options,key,fields,columns)
    options[#options+1]={type="custom",retainedFields=fields,render=function(container,x,y,width)
        width=math.min(width,pageWidth)
        if key then
            local divider=G:CreateDivider(container,{label=T(key),width=width,height=22,alignLeft=true})
            divider:SetPoint("TOPLEFT",x,y)
        end
        local offset=key and 30 or 0
        local _,w,h=S:RenderAlignedFields(container,{x=x,y=y-offset,width=width,columns=columns or 2,
            labelPosition="top",minColumnWidth=220,columnGap=24,rowGap=8,rowHeight=28,fields=fields})
        return w,h+offset
    end}
end
local function Summary(label,text)
    return {type="custom",label=label,span="full",render=function(container,_,width)
        local line=G:CreateText(container,text,12,"color.text.secondary");line:SetWidth(width);line:SetJustifyH("LEFT");line:SetWordWrap(true)
        line:SetHeight(math.max(18,line:GetStringHeight()));return line
    end}
end
local function Check(label,get,set)
    return {type="checkbox",label=label,get=get,set=set}
end
local function Select(label,options,get,set)
    return {type="dropdown",label=label,options=options,get=get,set=set}
end
local function ShortSelect(label,options,get,set)
    local field=Select(label,options,get,set)
    field.layoutPreset="inlineSelector"
    return field
end
local function Options(ids,prefix)
    local result={};for _,id in ipairs(ids) do result[#result+1]={value=id,text=T(prefix..id)} end;return result
end
local function Confirm(text,callback)
    S:ShowConfirmPopup(text,callback,{titleText=T("action.confirm"),acceptTone="danger"})
end
local textPreview
local function ItemTextPreview(parent,width)
    if textPreview then
        textPreview:SetParent(parent);textPreview:ClearAllPoints();textPreview:Show()
    else
        textPreview=B:CreateBadgeSettingsPreview(parent)
    end
    textPreview:Fit(width)
    return textPreview
end
function B:RefreshBadgeSettingsPreview()
    if textPreview and textPreview:IsVisible() then textPreview:RefreshText(self:GetConfig().slotSize) end
end
local function InlineWindowFields(options,fields,group)
    for _,field in ipairs(fields) do
        field.labelPosition,field.labelWidth="left",96
        field.minControlWidth=field.minControlWidth or 140
    end
    Group(options,group or "settings.group.window",fields)
end
local function General(parent,options,c)
    local function SetRecipeTint(key,value) c[key]=value;B.View:RefreshRecipeTints() end
    local preview
    local function RefreshPreview()
        if preview then preview:RefreshText(c.slotSize) end
    end
    local function SetItemText(key,value)
        if c[key]==value then return end
        c[key]=value
        B.View:RefreshItemText()
        RefreshPreview()
    end
    local iconSkin={type="custom",label=T("settings.icon_skin"),span="full",minControlWidth=180,
        render=function(container,_,width)
            return G.Form:CreateIconSkinControl(container,{
                width=math.min(248,width),product=B.PRODUCT_ID,native=true,builtinOnly=true,
                getPopupAnchor=function() return S.Elements and S.Elements.frame or parent end,
                getStyle=function() return B:GetIconSkin() end,
                getContext=function() return {groupId=B:GetConfig().skin} end,
                set=function(style) B:SetIconSkin(style);RefreshPreview() end,
            })
        end}
    InlineWindowFields(options,{
        ShortSelect(T("settings.skin"),Options({"native","minimal"},"skin."),function() return c.skin end,function(v)
            c.skin=v;B.View:ApplySkin()
            if iconSkin.widget then iconSkin.widget:Refresh() end
            RefreshPreview()
        end),
        iconSkin,
        {type="slider",label=T("settings.opacity"),min=.6,max=1,step=.05,get=function() return c.opacity end,set=function(v) c.opacity=v;B.View:ApplySkin(true) end},
    },"settings.group.shared_appearance")
    local defaultFont=B:GetDefaultItemFont()
    local badges=Action(T("badges.title"),function(owner) B:OpenBadgeSettings(owner or parent) end)
    badges.type,badges.span,badges.relief,badges.searchKey="custom","full","hairline","badges.title"
    badges.render=function(container,control)
        local button=G.Form:CreateButton(container,control)
        button.gui2SurfaceToken="color.interaction.primary"
        button.gui2HoverSurfaceToken="color.interaction.primaryHover"
        button.gui2PressedSurfaceToken="color.interaction.primaryPressed"
        button.gui2BorderToken,button.gui2HoverBorderToken,button.gui2PressedBorderToken=
            "color.border.accent","color.border.accent","color.border.accent"
        button.gui2TextColorKey,button.gui2HoverTextColorKey,button.gui2PressedTextColorKey=
            "color.badge.text","color.badge.text","color.badge.text"
        button:RefreshTheme()
        return button
    end
    local inventoryTooltip=Check(T("settings.show_inventory_tooltip"),function() return c.showInventoryTooltip~=false end,
        function(v) c.showInventoryTooltip=v==true end)
    inventoryTooltip.searchKey="settings.show_inventory_tooltip"
    Group(options,"settings.group.items",{
        {type="font",label=T("settings.item_font"),searchKey="settings.item_font",
            get=function() return c.itemFont=="default" and defaultFont or c.itemFont end,
            set=function(v) SetItemText("itemFont",v==defaultFont and "default" or v) end},
        {type="slider",label=T("settings.item_text_scale"),searchKey="settings.item_text_scale",min=80,max=130,step=1,
            instantUpdate=false,get=function() return c.itemTextScale end,set=function(v) SetItemText("itemTextScale",v) end},
        {type="custom",label=T("settings.item_text_preview"),span="full",render=function(container,_,width)
            preview=ItemTextPreview(container,width);RefreshPreview();return preview
        end},
        badges,
        Check(T("settings.tint_unusable_recipes"),function() return c.tintUnusableRecipes end,function(v) SetRecipeTint("tintUnusableRecipes",v) end),
        Check(T("settings.tint_known_recipes"),function() return c.tintKnownRecipes end,function(v) SetRecipeTint("tintKnownRecipes",v) end),
        inventoryTooltip,
        {type="slider",label=T("settings.inventory_character_limit"),searchKey="settings.inventory_character_limit",min=1,max=20,step=1,
            get=function() return c.inventoryCharacterLimit end,set=function(v) c.inventoryCharacterLimit=v end},
    })
    local autoOpenTrade=Check(T("settings.auto_open_trade"),function() return c.autoOpenTrade==true end,
        function(v) c.autoOpenTrade=v==true end)
    autoOpenTrade.tooltip=T("settings.auto_open_trade_hint")
    autoOpenTrade.searchKey="settings.auto_open_trade"
    Group(options,"settings.group.interactions",{autoOpenTrade})
end
local function BagLayout(parent,options,c)
    local function Set(key,value)
        c[key]=value;B.View:Invalidate();B:RefreshVisible(true);B.View:ApplySkin(true)
    end
    InlineWindowFields(options,{
        ShortSelect(T("settings.layout"),Options({"category","single"},"layout."),function() return c.layout end,function(v)
            if B.View.windows.player then B.View.windows.player.layout=nil end
            Set("layout",v);Rerender(parent)
        end),
        Check(T("settings.auto_size"),function() return c.autoSize end,function(v) Set("autoSize",v);Rerender(parent) end),
        {type="slider",label=T("settings.slot_size"),min=30,max=48,step=1,get=function() return c.slotSize end,set=function(v)
            Set("slotSize",v)
            if not forever and textPreview then textPreview:RefreshText(v) end
        end},
        {type="slider",label=T("settings.columns"),tooltip=T("settings.columns_hint"),min=6,max=24,step=1,disabled=c.autoSize,
            get=function() return c.columns end,set=function(v) Set("columns",v) end},
    })
    local subnames=Check(T("settings.subnames"),function() return c.showSubnames end,function(v) Set("showSubnames",v) end)
    local aggregate=Check(T("settings.aggregate"),function() return c.aggregateItems end,function(v) Set("aggregateItems",v) end)
    subnames.disabled,aggregate.disabled=c.layout=="single",c.layout=="single"
    subnames.tooltip,aggregate.tooltip=T("settings.category_hint"),T("settings.category_hint")
    local clearRecent=Action(T("action.clear_recent"),function() B.Actions:ClearRecent() end,"default")
    local collectRecent=Check(T("settings.collect_recent_on_sort"),function() return c.collectRecentOnSort end,function(value)
        c.collectRecentOnSort=value==true
    end)
    local function UpdateRecentControls()
        clearRecent.disabled,collectRecent.disabled=not c.showRecentItems,not c.showRecentItems
        if clearRecent.widget then clearRecent.widget:SetDisabled(clearRecent.disabled) end
        if collectRecent.widget then collectRecent.widget:SetDisabled(collectRecent.disabled) end
    end
    local showRecent=Check(T("settings.show_recent_items"),function() return c.showRecentItems end,function(value)
        if B:SetShowRecentItems(value) then UpdateRecentControls() end
    end)
    showRecent.disabled,showRecent.tooltip,showRecent.searchKey=c.layout=="single",T("settings.category_hint"),"settings.show_recent_items"
    collectRecent.searchKey="settings.collect_recent_on_sort"
    UpdateRecentControls()
    local fields={subnames,aggregate,showRecent,collectRecent,clearRecent,
        ShortSelect(T("settings.empty"),Options({"all","one"},"empty."),function() return c.emptyMode end,function(v) Set("emptyMode",v) end),
    }
    if forever then
        local cleanup=Check(T("quest_cleanup.title"),function() return c.questCleanupEnabled end,
            function(value) B:SetQuestCleanupEnabled(value) end)
        cleanup.tooltip,cleanup.searchKey=T("settings.quest_cleanup_hint"),"quest_cleanup.title"
        fields[#fields+1]=cleanup
        local cleanupTooltip=Check(T("settings.show_quest_cleanup_tooltip"),function() return c.showQuestCleanupTooltip end,
            function(value) c.showQuestCleanupTooltip=value==true end)
        cleanupTooltip.tooltip=T("settings.show_quest_cleanup_tooltip_hint")
        cleanupTooltip.searchKey="settings.show_quest_cleanup_tooltip"
        fields[#fields+1]=cleanupTooltip
        local function RefreshCombinedLayout()
            local w=B.View.windows.player
            if B.active and w then
                if w.open then B.View:Layout(w,true)
                elseif not YUI.API.Bags.InCombat() then
                    w.prepared=false
                    B.View:PreparePlayer()
                end
            end
        end
        local function Wrap(key,option)
            local field=Check(T(key),function() return c[option] end,function(v)
                if c[option]==v then return end
                c[option]=v
                RefreshCombinedLayout()
            end)
            field.disabled,field.tooltip,field.searchKey=c.layout~="single",T("settings.combined_hint"),key
            return field
        end
        local direction=ShortSelect(T("settings.combined_sort_direction"),Options({"forward","reverse"},"sort_direction."),
            function() return c.combinedSortDirection end,function(v) c.combinedSortDirection=v end)
        direction.disabled,direction.tooltip,direction.searchKey=c.layout~="single",T("settings.combined_hint"),"settings.combined_sort_direction"
        fields[#fields+1]=direction
        fields[#fields+1]=Wrap("settings.combined_wrap_special_bags","combinedWrapSpecialBags")
        fields[#fields+1]=Wrap("settings.combined_wrap_junk","combinedWrapJunk")
    end
    Group(options,"settings.group.items",fields)
    if forever and B.Crates then
        local function Option(key)
            local label="crate."..key
            local field=Check(T(label),function() return c.crates[key] end,function(value)
                c.crates[key]=value==true
                B.Crates:SettingsChanged(key)
            end)
            field.searchKey=label
            return field
        end
        local shortcut=Option("shortcut")
        shortcut.tooltip=T("crate.shortcutHint")
        Group(options,"crate.title",{Option("enabled"),shortcut,Option("animation"),Option("sound")})
    end
end
local function Bank(parent,options,c)
    local bank=c.bankView
    local layout=ShortSelect(T("settings.bank_layout"),Options({"category","single"},"layout."),function() return bank.layout end,function(v)
        B:SetBankViewOption("layout",v);Rerender(parent)
    end)
    layout.searchKey="settings.bank_layout"
    local fields={
        layout,
        Check(T("settings.auto_size"),function() return bank.autoSize end,function(v)
            B:SetBankViewOption("autoSize",v);Rerender(parent)
        end),
        {type="slider",label=T("settings.slot_size"),min=30,max=48,step=1,
            get=function() return bank.slotSize end,set=function(v) B:SetBankViewOption("slotSize",v) end},
        {type="slider",label=T("settings.columns"),tooltip=T("settings.columns_hint"),min=6,max=24,step=1,disabled=bank.autoSize,
            get=function() return bank.columns end,set=function(v) B:SetBankViewOption("columns",v) end},
    }
    fields[2].searchKey,fields[3].searchKey,fields[4].searchKey="settings.bank_auto_size","settings.bank_slot_size","settings.bank_columns"
    Group(options,"settings.group.window",fields)
    local subnames=Check(T("settings.subnames"),function() return bank.showSubnames end,function(v)
        B:SetBankViewOption("showSubnames",v)
    end)
    subnames.disabled=bank.layout=="single"
    subnames.tooltip=T("settings.category_hint")
    local empty=ShortSelect(T("settings.empty"),Options({"all","one"},"empty."),function() return bank.emptyMode end,function(v)
        B:SetBankViewOption("emptyMode",v)
    end)
    subnames.searchKey,empty.searchKey="settings.bank_subnames","settings.bank_empty"
    Group(options,"settings.group.items",{subnames,empty})
end

local function Rules(parent,options)
    options[#options+1]={type="custom",render=function(container,x,y,width)
        local panel,used,height=B:RenderCategoryRules(container,{width=width})
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT",x,y)
        return used,height
    end}
end
local function Deposit(parent,options,c,target)
    local rule=c.deposit[target or state.target]
    local fields={}
    if not target then
        fields[1]=Select(T("deposit.target"),Options({"bank","shared","guild"},"cache."),function() return state.target end,function(v) state.target=v;Rerender(parent) end)
    end
    local mode=Select(T("deposit.mode"),Options({"materials","existing","custom"},"deposit."),function() return rule.mode end,function(v) rule.mode=v;Rerender(parent) end)
    fields[#fields+1]=mode
    Group(options,"settings.group.deposit_rule",fields)
    local filters={
        Input(T("rules.contains"),rule.contains,function(v) rule.contains=v end),
        Input(T("rules.exclude"),rule.exclude,function(v) rule.exclude=v end),
        Input(T("deposit.keep"),rule.keep,function(v) rule.keep=math.max(0,math.min(100000,math.floor(tonumber(v) or 0))) end),
    }
    filters[3].controlWidth=120
    if target then
        local prefix="settings."..target.."_"
        mode.searchKey=prefix.."mode"
        filters[1].searchKey,filters[2].searchKey,filters[3].searchKey=prefix.."contains",prefix.."exclude",prefix.."keep"
    end
    if rule.mode=="custom" then
        local classes=YUI.API.Bags.ClassOptions();table.insert(classes,1,{value=-1,text=T("rules.all")})
        filters[#filters+1]=Select(T("rules.class"),classes,function() return rule.classID or -1 end,function(v) rule.classID=v~=-1 and v or nil end)
    end
    Group(options,"settings.group.deposit_filter",filters)
end
local function Guild(parent,options,c)
    local view=c.guildView
    Group(options,"settings.group.guild_display",{
        {type="slider",label=T("settings.guild_slot_size"),min=30,max=48,step=1,
            get=function() return view.slotSize end,set=function(v) B:SetGuildViewOption("slotSize",v) end},
        Check(T("settings.guild_subnames"),function() return view.showSubnames end,function(v) B:SetGuildViewOption("showSubnames",v) end),
    })
    Deposit(parent,options,c,"guild")
    Group(options,nil,{Summary(nil,T("deposit.preset_scope"))},1)
end
local function Currencies(parent,options,c)
    local function Key(entry) return entry.kind..":"..entry.id end
    local function Selected()
        for _,entry in ipairs(c.tracked) do if Key(entry)==state.tracked then return entry end end
        return c.tracked[1]
    end
    local order=Select(T("currency.order"),function()
        local values={}
        for _,entry in ipairs(c.tracked) do
            local info=B.Currency:Info(entry.kind,entry.id)
            values[#values+1]={value=Key(entry),text=info.name or tostring(entry.id),icon=info.icon}
        end
        return values
    end,function()
        local entry=Selected()
        return entry and Key(entry)
    end,function(v) state.tracked=v end)
    order.placeholder=T("settings.no_tracked_currency")
    local RefreshOrder
    local first=Action(T("currency.first"),function()
        local entry=Selected()
        if entry and #c.tracked>1 then B.Currency:First(entry.kind,entry.id);B.View:UpdateCurrencies();RefreshOrder() end
    end,"default")
    order.disabled,first.disabled=#c.tracked<2,#c.tracked<2
    RefreshOrder=function()
        local disabled=#c.tracked<2
        if order.widget then
            order.widget:SetValue(order.get(),{silent=true,animate=false,force=true})
            order.widget:SetDisabled(disabled)
            if order.labelRegion then G:SetTextColorKey(order.labelRegion,disabled and "color.text.disabled" or "color.text.primary") end
        end
        if first.widget then first.widget:SetDisabled(disabled) end
    end
    Group(options,"settings.group.tracked_currency",{order,first})

    local currencyID=Input(T("currency.custom_id"),state.currencyID,function(v) state.currencyID=v end)
    currencyID.controlWidth=148
    local add=Action(T("currency.add"),function()
        if B.Currency:Track(state.currencyKind,state.currencyID) then state.currencyID="";B.View:UpdateCurrencies();Rerender(parent)
        else B:Notify("currency.add_failed") end
    end)
    Group(options,"settings.group.custom_currency",{
        Select(T("currency.custom_type"),Options({"currency","item"},"currency.kind."),function() return state.currencyKind end,function(v) state.currencyKind=v end),
        currencyID,add,
    })

    local search=Input(T("action.search"),state.currencyQuery,function(v) if state.currencyQuery~=v then state.currencyQuery=v;Rerender(parent) end end)
    search.span="full";search.controlWidth=360;search.placeholder=T("settings.currency_search");search.searchPlaceholder=true
    local fields={search}
    for _,entry in ipairs(B.Currency:Candidates(state.currencyQuery)) do
        local id,kind=entry.id,entry.kind
        fields[#fields+1]=Check("|T"..tostring(entry.icon or 134400)..":16|t "..(entry.name or tostring(id)),function()
            for _,value in ipairs(c.tracked) do if value.kind==kind and value.id==id then return true end end
            return false
        end,function(v)
            if v then B.Currency:Track(kind,id) else B.Currency:Untrack(kind,id) end
            B.View:UpdateCurrencies();RefreshOrder()
        end)
    end
    if #fields==1 then fields[2]=Summary(nil,T("settings.no_matching_currency")) end
    Group(options,"settings.group.currency_list",fields)
end
local function RecordRow(name,actions,character)
    return {type="custom",span="full",render=function(container,_,width)
        local row=G:CreateFrame(container,{width=width,height=28})
        local gap=8
        local buttonWidth=math.min(124,math.floor((width-(#actions-1)*gap)/#actions))
        local remaining=width-#actions*buttonWidth-(#actions-1)*gap-16
        local portraitSize,left=character and 24 or 0,character and 50 or 0
        local stacked=remaining-left<160
        local title=name
        if character then
            local anchor=stacked and "TOPLEFT" or "LEFT"
            local race,_,r,g,b=A.CharacterAppearance(character)
            local portrait=B.Appearance:Portrait(row,portraitSize)
            portrait:SetPoint(anchor,0,0)
            B.Appearance:IdentityIcon(portrait,race and "atlas:"..race or 133785,.03)
            local classIcon=B.Appearance:ClassIconSlot(row,14)
            classIcon:SetPoint(anchor,30,stacked and -5 or 0)
            classIcon:SetShown(B.Appearance:ClassIcon(classIcon,character.classFile))
            title=string.format("|cff%02x%02x%02x%s|r",math.floor(r*255+.5),math.floor(g*255+.5),
                math.floor(b*255+.5),(name:gsub("|","||")))
            if character.realm and character.realm~="" then title=title.." · "..character.realm:gsub("|","||") end
        end
        local label=G:CreateText(row,title,"font.size.md",character and "color.text.secondary" or "color.text.primary")
        label:SetWidth(math.max(1,(stacked and width or remaining)-left))
        label:SetJustifyH("LEFT");label:SetWordWrap(true)
        if label.SetNonSpaceWrap then label:SetNonSpaceWrap(true) end
        local height=label:GetStringHeight() or 0
        label:SetPoint(stacked and "TOPLEFT" or "LEFT",left,stacked and math.min(0,(height-portraitSize)/2) or 0)
        local titleHeight=math.max(portraitSize,height)
        row:SetHeight(stacked and titleHeight+34 or math.max(28,titleHeight))
        for index,action in ipairs(actions) do
            local button=G.Form:CreateButton(row,{text=action.text,width=buttonWidth,height=26,onClick=action.onClick,tone=action.tone})
            button:SetPoint(stacked and "BOTTOMRIGHT" or "RIGHT",-(#actions-index)*(buttonWidth+gap),0)
        end
        return row
    end}
end
local function Cache(parent,options)
    B.Cache.db=B:GetCacheDB()
    local peer=Input(T("sync.peer"),state.peerDraft,function(v) state.peerDraft=v end)
    local add=Action(T("sync.add"),function()
        if state.peerDraft~="" and B.Sync:Trust(state.peerDraft) then state.peerDraft="";Rerender(parent) end
    end)
    local peerFields={peer,add}
    local peers={}
    for name in pairs(B.Cache.db.peers) do peers[#peers+1]=name end
    table.sort(peers)
    for _,name in ipairs(peers) do
        peerFields[#peerFields+1]=RecordRow(name,{
            Action(T("sync.request"),function() if not B.Sync:Request(name) then B:Notify("sync.unavailable") end end),
            Action(T("sync.forget"),function() B.Sync:Forget(name);Rerender(parent) end,"default"),
        })
    end
    Group(options,"settings.group.trusted",peerFields)

    local records=B.Cache:List()
    local recordFields={}
    for _,entry in ipairs(records) do
        local key,character=entry.key,entry.data
        recordFields[#recordFields+1]=RecordRow(character.name,{
            Action(T("cache.delete"),function()
                Confirm(T("cache.delete_confirm"),function() B.Cache:Forget(key);Rerender(parent) end)
            end,"danger"),
        },character)
    end
    if #records==0 then recordFields[1]=Summary(nil,T("cache.none")) end
    Group(options,"settings.group.records",recordFields,1)
    if #records>0 then Group(options,"settings.group.cleanup",{
        Action(T("cache.delete_all"),function()
            Confirm(T("cache.delete_all_confirm"),function() B.Cache:Forget();Rerender(parent) end)
        end,"danger"),
    },1) end
end
local function Navigation(parent,ids,selected,main)
    return {type="custom",render=function(container,x,y,width)
        width=math.min(width,pageWidth)
        local bar=G.Form:CreateUnderlineTabs(container,{width=width,height=main and 26 or 30,overflow="scroll",
            showBaseline=not main,gap=16,value=selected,items=Options(ids,"settings.tab."),
            onChange=function(_,value)
                if main then B:SetSettingsRoute(main,value) else B:SetSettingsRoute(value) end
                Rerender(parent)
            end})
        bar:SetPoint("TOPLEFT",x,y);return width,bar:GetHeight()+4
    end}
end
Render=function(parent)
    local c=B:GetConfig()
    if parent.HookScript and not parent.ybagsSettingsConfig then
        parent:HookScript("OnShow",function(frame)
            if frame.ybagsSettingsConfig~=B:GetConfig() then Rerender(frame) end
        end)
    end
    parent.ybagsSettingsConfig=c
    B:SetSettingsRoute()
    local tab,subtab=B.SettingsTab,B.SettingsSubtab
    local options={{type="custom",render=function(container,x,y,width)
        width=math.min(width,pageWidth)
        local header=G:CreateFrame(container,{width=width,height=32})
        header:SetPoint("TOPLEFT",x,y)
        local title=G:CreateText(header,T("product.title"),"font.size.title","color.text.heading");title:SetPoint("LEFT",0,0)
        if tab=="general" or tab=="appearance" then
            local open=G.Form:CreateButton(header,{text=T("action.open"),width=math.min(144,math.floor(width*.42)),height=28,disabled=B.conflict~=nil,
                onClick=function() B:OpenBagsFromSettings() end})
            open:SetPoint("RIGHT",0,0)
            if S.Search then S.Search:Bind({searchKey="action.open"},open) end
        end
        return width,32
    end},Navigation(parent,tabs,tab)}
    if subtab then options[#options+1]=Navigation(parent,sections[tab],subtab,tab) end
    if B.conflict then Group(options,nil,{Summary(nil,string.format(T("settings.conflict"),B.conflict))},1) end
    if tab=="bank" and subtab=="shared" then Deposit(parent,options,c,"shared")
    elseif tab=="bank" then Bank(parent,options,c)
    elseif tab=="guild" then Guild(parent,options,c)
    elseif tab=="bags" and subtab=="currencies" then Currencies(parent,options,c)
    elseif tab=="bags" then BagLayout(parent,options,c)
    elseif tab=="rules" then Rules(parent,options)
    elseif tab=="deposit" then Deposit(parent,options,c)
    elseif tab=="currencies" then Currencies(parent,options,c)
    elseif tab=="cache" then Cache(parent,options)
    else
        General(parent,options,c)
        if not forever then BagLayout(parent,options,c) end
    end
    S:RenderConfig(parent,options)
    parent.ybagsSettingsTab,parent.ybagsSettingsSubtab=tab,subtab
end
local order=S.ModuleOrder
if type(order)=="table" then
    local found=false
    for _,id in ipairs(order) do if id==B.SETTINGS_ENTRY then found=true end end
    if not found then
        local index=#order+1
        for n,id in ipairs(order) do if id=="ymap.settings" or id=="suite.settings.sound" then index=n;break end end
        table.insert(order,index,B.SETTINGS_ENTRY)
    end
end
S:RegisterModule("YBags",133633,Render,{id=B.SETTINGS_ENTRY,product=B.PRODUCT_ID,scope=B.PRODUCT_ID,
    titleKey="product.title",titleNamespace="YBags",navTitleKey="product.nav",navTitleNamespace="YBags",navToggle={moduleId=B.PRODUCT_ID}})
if S.Search then
    local function Catalog(route,keys) S.Search:RegisterCatalog(B.SETTINGS_ENTRY,"YBags",route,keys) end
    local bagKeys="settings.layout settings.auto_size settings.subnames settings.aggregate settings.show_recent_items settings.collect_recent_on_sort settings.empty settings.columns settings.slot_size action.clear_recent"
    if forever then
        bagKeys=bagKeys.." quest_cleanup.title settings.show_quest_cleanup_tooltip settings.combined_sort_direction settings.combined_wrap_special_bags settings.combined_wrap_junk"
    end
    Catalog(forever and "general" or "appearance","action.open settings.skin settings.icon_skin settings.opacity settings.item_font settings.item_text_scale badges.title settings.tint_known_recipes settings.tint_unusable_recipes settings.show_inventory_tooltip settings.inventory_character_limit settings.auto_open_trade")
    Catalog(forever and "layout" or "appearance",bagKeys)
    if forever then
        Catalog("personal","settings.bank_layout settings.bank_auto_size settings.bank_slot_size settings.bank_columns settings.bank_subnames settings.bank_empty")
        Catalog("shared","settings.shared_mode settings.shared_contains settings.shared_exclude settings.shared_keep")
        Catalog("guild","settings.guild_slot_size settings.guild_subnames settings.guild_mode settings.guild_contains settings.guild_exclude settings.guild_keep")
    else Catalog("deposit","deposit.target deposit.mode deposit.keep rules.contains rules.exclude") end
    Catalog("rules","rules.add")
    Catalog("currencies","currency.order currency.first currency.custom_type currency.custom_id currency.add")
    Catalog("cache","sync.peer sync.add")
    S.Search:RegisterRoute(B.SETTINGS_ENTRY,function(tab,key)
        if forever and tab=="appearance" and key and (" "..bagKeys.." "):find(" "..key.." ",1,true) then tab="layout" end
        B:SetSettingsRoute(tab)
    end)
end
