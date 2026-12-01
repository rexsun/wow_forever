local _, YUI = ...
YUI = _G.YUI or YUI
local S = YUI and YUI.Sound
if not S then return end
local E = {}
local recoveryEdits = setmetatable({}, { __mode = 'k' })
S.EditorModel = E
E.PresetPresentation={['devourer-transform']={tooltipSpellID=1217607},['brewmaster-elixir']={tooltipSpellID=455139},['bone-shield']={tooltipSpellID=195181},['arcane-soul']={tooltipSpellID=451038},['boiling-point']={tooltipSpellID=1265968}}
-- Only confirmed specialization relationships; never merge spells by name.
E.SpellFamilies={
    [65]={[432459]=375576,[200025]=53563},
    [264]={[443454]=378081},
}
E.SpellFamilyScopes={[65]='PALADIN:65',[264]='SHAMAN:264'}
-- Reviewed spell-object compatibility, not a conversion of every CDM base ID.
-- Lifebloom's activation marker is not its cast identity; preserve saved rules.
E.CDMSpellAliases={[105]={[1227806]=33763},[256]={[356085]=355897}}
function E:CanonicalSpellID(id,spec)
    local families=YUI.IsRetail and self.SpellFamilies[spec]
    local aliases=YUI.IsRetail and self.CDMSpellAliases[spec]
    return aliases and aliases[id] or families and families[id] or id
end
local function Text(key) return YUI.Locale:Get('Core')['sound.center.' .. key] end
local function Client() return YUI.IsForever and 'forever' or YUI.IsRetail and 'mainline' or YUI.IsWrath and 'wrath' or 'mists' end
local coldPower = S.RuleModel and S.RuleModel.COLD_POWER_AURA_ID and {
    kind='aura', id=S.RuleModel.COLD_POWER_AURA_ID, unit='cdm', specs=S.RuleModel.COLD_POWER_SPEC_IDS,
    order=-10, coldPower=true,
}
local function IsColdPowerAura(object)
    return YUI.IsForever and coldPower and S.RuleModel:IsColdPowerAura(object)
end
local function Copy(raw)
    if type(raw)~='table' then return raw end
    local value={}; for key,item in pairs(raw) do value[key]=Copy(item) end; return value
end
E.Copy=Copy
-- Same use-spell IDs and durations as YHUD's quick timed buff presets.
E.PotionBuffs={
    {kind='spellGroup',id='burst-potion',duration=30},
    {id=1236616,duration=30}, -- Light's Potential
    {id=1236994,duration=30}, -- Recklessness
    {id=1236551,duration=18}, -- Invisibility
}
function E:PotionBuff(object)
    if not YUI.IsRetail then return end
    for _,preset in ipairs(self.PotionBuffs) do if (preset.kind or 'spell')==object.kind and preset.id==object.id then return preset end end
end
function E:PickerKind(object,extension)
    if extension or object.kind=='equipmentAura' or object.kind=='totem' or self:PotionBuff(object) then return 'aura' end
    if object.kind=='slot' or object.kind=='itemGroup' then return 'item' end
    return object.kind
end
function E:Definition(object)
    if IsColdPowerAura(object) then return coldPower end
    for _,row in ipairs(S.ObjectDefinitions or {}) do
        if row.client==Client() and row.kind==object.kind and row.id==object.id then return row end
    end
end
function E:CastOnly(object)
    local row=self:Definition(object)
    return row and row.castOnly==true or false
end
function E:ReceivedBuff(object)
    return object.kind=='aura' and object.unit=='received' and YUI.HelpfulBuffs
        and YUI.HelpfulBuffs.byID[object.id]
end
function E:ObjectCategory(object)
    if object.kind=='event' then return 'general' end
    if self:ReceivedBuff(object) then return 'general' end
    return (self:IsRacial(object) or self:PotionBuff(object) or object.kind=='equipmentAura' or object.kind=='slot'
        or object.kind=='item' or object.kind=='itemGroup') and 'general' or 'class'
end
-- Cold editor context only; loading scope is not the selected spell's owner.
function E:VoiceClass(rule,displaySpec)
    local object=rule.object
    if object.kind=='event' then return 'events' end
    if self:ReceivedBuff(object) then return 'buffs' end
    if self:ObjectCategory(object)=='general' then return 'general' end
    local definition=self:Definition(object)
    local specs=definition and definition.specs
    local class
    local settings=YUI.Settings
    for _,group in ipairs(settings and settings.GetSpecSelectionGroups and settings:GetSpecSelectionGroups({}) or {}) do
        for _,info in ipairs(group.specs or {}) do
            local matches=not specs and info.specID==displaySpec
            for _,id in ipairs(specs or {}) do if id==info.specID then matches=true;break end end
            if matches then
                local token=info.classInfo.token
                if class and class~=token then return 'all' end
                class=token
            end
        end
    end
    return class
end
function E:IsRacial(object)
    local racial=YUI.API and YUI.API.Racial
    return racial and racial.GetEntry(object.id,object.kind)~=nil or false
end
function E:CurrentSpec()
    local manager=YUI.Settings and YUI.Settings.ConfigSets
    local key=manager and manager.GetCurrentSpecializationKey and manager:GetCurrentSpecializationKey()
    return type(key)=='string' and tonumber(key:match(':(%d+)$')),key
end
function E:RuleSpec(rule)
    local current,key=self:CurrentSpec()
    if rule.specs then
        for _,value in ipairs(rule.specs) do if value==key then return current end end
        return tonumber(rule.specs[1]:match(':(%d+)$')) or -1
    end
    for _,value in ipairs(rule.exceptSpecs or {}) do if value==key then return -1 end end
    return current
end
function E:DisplayID(object,spec)
    if YUI.IsForever and object.kind=='spell' and S.ForeverCatalog then
        local id=S.ForeverCatalog:DisplayID(object.id,spec)
        if id~=object.id then return id end
    end
    local aura=YUI.IsRetail and object.kind=='aura' and object.unit~='received' and self:Definition(object)
    local auraBase=aura and aura.auraDisplayBase
    if object.kind~='spell' and not auraBase then return object.id end
    local api=YUI.API.Spell
    local racial=YUI.API.Racial
    if self:IsRacial(object) then return racial.ResolveKnownSpellID(object.id) or object.id end
    if spec==nil then
        local specs=object.specs
        if not specs then local definition=self:Definition(object); specs=definition and definition.specs end
        if specs then
            local current=self:CurrentSpec();spec=-1
            for _,id in ipairs(specs) do if id==current then spec=current; break end end
        end
    end
    local id=auraBase or self:CanonicalSpellID(object.id,spec or self:CurrentSpec())
    local display=api.GetEffectiveSpellID and api.GetEffectiveSpellID(id,spec) or id
    if auraBase then
        -- Only reviewed aura family members may follow the skill's talent display.
        for _,member in ipairs(aura.memberIDs or {}) do if display==member then return display end end
        return auraBase
    end
    return display
end
function E:RefreshCatalog(readNativeAuraEntries)
    self.displayIDs=nil
    if S.ForeverCatalog then return S.ForeverCatalog:Refresh(self) end
    if self.currentCatalog and self.currentCatalog.spec~=self:CurrentSpec() then self.currentCatalog=nil end
    if not YUI.IsRetail or InCombatLockdown and InCombatLockdown() then return end
    local manager=YUI.Settings and YUI.Settings.ConfigSets
    local key=manager and manager.GetCurrentSpecializationKey and manager:GetCurrentSpecializationKey()
    local spec=type(key)=='string' and tonumber(key:match(':(%d+)$'))
    local api=YUI.API and YUI.API.CooldownViewer
    if not spec or not api or not api.ReadEntries then return end
    local entries
    if readNativeAuraEntries then entries=readNativeAuraEntries()
    else entries=api:ReadEntries({includeHidden=true,allowUnlearned=true}) end
    if type(entries)~='table' or #entries==0 then return end
    local rows,seen,nativeAliases,nativeEntries={},{},{},{}
    local common=YUI.Monitor and YUI.Monitor.CommonSources
    local function Add(kind,id,charges,native)
        if issecretvalue and issecretvalue(id) then return end
        if issecretvalue and issecretvalue(charges) then charges=nil end
        if type(id)~='number' or id<1 or id==math.huge or id%1~=0 or #rows>=512 then return end
        local identity=kind..':'..id
        if seen[identity] then return end
        seen[identity]=true
        rows[#rows+1]={kind=kind,id=id,charges=charges,specs={spec},client='mainline',
            nativeCooldownID=native and native.cooldownID,memberIDs=native and native.memberIDs}
    end
    for index,entry in ipairs(entries) do
        if index>512 then break end
        if entry.sourceCategory=='essential' or entry.sourceCategory=='utility' then
            if not entry.equipSlot then Add('spell',entry.spellID,entry.charges) end
        elseif not entry.equipSlot and not tostring(entry.sourceCategory):match('^equipSlot') then
            local native=common and common.DescribeNativeAuraCatalogEntry and common:DescribeNativeAuraCatalogEntry(entry)
            if native then
                Add('aura',native.id,nil,native)
                nativeEntries[native.id]=native
                for id in pairs(native.members) do nativeAliases[id]=native.id end
            elseif type(entry.linkedSpellIDs)=='table' and #entry.linkedSpellIDs>0 then
                for index,id in ipairs(entry.linkedSpellIDs) do
                    if index>32 then break end
                    Add('aura',id)
                end
            elseif (entry.sourceCategory=='trackedBuff' or entry.sourceCategory=='trackedBar')
                and (entry.linkedSpellIDs==nil or type(entry.linkedSpellIDs)=='table' and #entry.linkedSpellIDs==0)
                and (not entry.overrideSpellID or entry.overrideSpellID==entry.spellID)
                and (not entry.overrideTooltipSpellID or entry.overrideTooltipSpellID==entry.spellID) then
                Add('aura',entry.spellID)
            end
        end
    end
    self.currentCatalog={spec=spec,rows=rows,nativeAliases=nativeAliases,nativeEntries=nativeEntries}
    self.catalogDirty=nil
end
function E:HasCharges(object,spec)
    if object.kind~='spell' then return false end
    if spec==nil then
        local definition=self:Definition(object)
        if definition and definition.specs then
            spec=-1
            local current=self:CurrentSpec()
            for _,id in ipairs(definition.specs) do if id==current then spec=current; break end end
        end
    end
    local id=self:DisplayID(object,spec)
    local current=self:CurrentSpec()
    local api=YUI.API.Spell
    if (not spec or spec==current) and api.GetChargeCapability then
        local capability=api.GetChargeCapability(id)
        if capability~=nil then return capability end
    end
    -- Native/catalog charge flags describe recharge storage, not the number
    -- of uses granted by the selected talents. Never promote them to capacity.
    if YUI.IsRetail or YUI.IsForever then return nil end
    for _,definition in ipairs(self.currentCatalog and self.currentCatalog.rows or {}) do
        if (not spec or spec==current) and self.currentCatalog.spec==current and definition.kind=='spell' and definition.id==object.id and type(definition.charges)=='boolean' then return definition.charges end
    end
    for _,definition in ipairs(S.ObjectDefinitions or {}) do
        if definition.client==Client() and definition.kind=='spell' and definition.id==id then return definition.charges end
    end
end
function E:ObjectInfo(object, extension, spec)
    if IsColdPowerAura(object) then return Text('coldPower'),132097 end
    if object.kind=='event' then
        local entry=S.EventDefinitions and S.EventDefinitions.byID[object.id]
        return entry and S.EventDefinitions:Text(object.id) or tostring(object.id),entry and entry.icon or 134400
    end
    local kind,id=object.kind,self:DisplayID(object,spec)
    local name,icon
    local received=self:ReceivedBuff(object)
    if received and received.displaySpellID then id=received.displaySpellID end
    if received and received.nameKey then
        name,icon=YUI.Locale:Get('Core')[received.nameKey],YUI.API.Spell.GetTexture(id)
    elseif kind=='spellGroup' then name,icon=Text('burstPotionBuff'),7548911
    elseif extension=='bone-shield' then name,icon=Text('boneShield'),YUI.API.Spell.GetTexture(195181)
    elseif extension=='boiling-point' then name,icon=Text('boilingPoint'),YUI.API.Spell.GetTexture(1265968)
    elseif extension=='devourer-transform' or extension=='brewmaster-elixir' then name,icon=Text('extra.'..extension),YUI.API.Spell.GetTexture(object.id)
    elseif extension then name,icon=Text('arcaneForecast'),YUI.API.Spell.GetTexture(451038)
    elseif kind=='equipmentAura' then name,icon=Text(id==13 and 'trinketAura1' or 'trinketAura2'),YUI.API.Item.GetInventoryItemTexture and YUI.API.Item.GetInventoryItemTexture('player',id) or 134400
    elseif kind=='slot' then name,icon=Text(id==13 and 'upperTrinket' or 'lowerTrinket'),YUI.API.Item.GetInventoryItemTexture and YUI.API.Item.GetInventoryItemTexture('player',id) or 134400
    elseif kind=='itemGroup' then name,icon=Text(id=='health-potion' and 'healthPotion' or 'burstPotion'),id=='health-potion' and 134829 or 7548911
    elseif kind=='item' then
        name=YUI.API.Item.GetName(id); icon=YUI.API.Item.GetIcon(id)
    else
        name=YUI.API.Spell.GetName(id); icon=YUI.API.Spell.GetTexture(id)
        local aura=YUI.IsRetail and kind=='aura' and object.unit~='received' and self:Definition(object)
        if aura and aura.auraIconSpellID then icon=YUI.API.Spell.GetTexture(aura.auraIconSpellID) or icon end
        if S.ForeverCatalog then name=S.ForeverCatalog:DisplayName(id,name) end
    end
    return name or ('#'..tostring(id)),icon or object.icon or 134400
end
function E:PotionMembers(object)
    local ids
    if (object.kind=='spellGroup' or object.kind=='itemGroup') and object.id=='burst-potion' then
        ids={241308,241288,271887,241292,241296,271890}
    elseif object.kind=='itemGroup' then
        local common=YUI.Monitor and YUI.Monitor.CommonSources
        local group=common and common.GetPresetItemGroup and common:GetPresetItemGroup(object.id)
        ids=group and group.params.itemIDs
    end
    local rows,seen={},{}
    for _,id in ipairs(ids or {}) do
        local name=YUI.API.Item.GetName(id) or ('#'..id)
        if not seen[name] then
            seen[name]=true
            rows[#rows+1]={name=name,icon=YUI.API.Item.GetIcon(id) or 134400}
        end
    end
    return rows
end
function E:ObjectDetails(object,extension,spec,cache)
    if object.kind=='event' then return S.EventDefinitions:Text('testingHint') end
    if self:ReceivedBuff(object) then return Text('receivedBuffDetails') end
    local potion=self:PotionBuff(object)
    if potion then return string.format(Text('potionSummary'),potion.duration) end
    if extension=='bone-shield' then return Text('boneShieldDetails') end
    if extension=='boiling-point' then return Text('boilingPointDetails') end
    if extension=='devourer-transform' or extension=='brewmaster-elixir' then return Text('extra.'..extension..'.details') end
    if extension then return string.format(Text('forecastLoad'),'|cffffd100'..(YUI.API.Spell.GetName(449619) or '#449619')..'|r') end
    if object.kind=='aura' then
        for _,row in ipairs(self:Objects('class',spec,'','aura',cache,'details')) do
            for _,id in ipairs(row.memberIDs or {}) do
                if id==object.id and #row.memberIDs>1 then
                    local ids=Copy(row.memberIDs); table.sort(ids)
                    return 'ID '..table.concat(ids,' / '),true
                end
            end
        end
    end
    if object.kind=='slot' or object.kind=='equipmentAura' then
        local api=YUI.API.Item;local id=api.GetInventoryItemID and api.GetInventoryItemID('player',object.id)
        return id and api.GetName(id) or Text('emptyTrinket')
    end
    local common=YUI.Monitor and YUI.Monitor.CommonSources
    local group=common and object.kind=='itemGroup' and common.GetPresetItemGroup and common:GetPresetItemGroup(object.id)
    if group then
        local names,seen={},{}
        for _,id in ipairs(group.params.itemIDs) do
            local name=YUI.API.Item.GetName(id) or ('#'..id)
            if not seen[name] then names[#names+1]=name; seen[name]=true end
        end
        return table.concat(names,' / ')
    end
    local display=self:DisplayID(object,spec)
    return object.kind=='itemGroup' and Text(object.id=='health-potion' and 'healthPotion' or 'burstPotion') or ('ID '..tostring(object.id)..(display~=object.id and (' → '..display) or ''))
end
function E:BuildObjectRows(category,spec,kind)
    if self.catalogDirty then self:RefreshCatalog() end
    if kind=='event' then
        local rows={}
        if not YUI.IsRetail and not YUI.IsForever then return rows end
        local group=category:match('^events:(.+)$')
        for _,entry in ipairs(S.EventDefinitions.rows) do
            if not group or entry.group==group then
                rows[#rows+1]={object={kind='event',id=entry.id,unit='player'},
                    name=S.EventDefinitions:Text(entry.id),icon=entry.icon,category='general',order=entry.order,memberIDs={entry.id}}
            end
        end
        return rows
    end
    local rows,seen={},{}
    local catalog=self.currentCatalog
    local native=not spec or catalog and (spec==catalog.spec or S.ForeverCatalog and S.ForeverCatalog:Matches(catalog,spec))
    local currentSpec=category=='all' and self:CurrentSpec() or nil
    local function Add(object,extension)
        if YUI.IsForever and object.id==52127 then return end
        -- Unresolved Build 69814 native links must not return via the live catalog.
        if object.kind=='aura' and (object.id==434112 or object.id==439841) then return end
        local displayKind=self:PickerKind(object,extension)
        if kind and displayKind~=kind and not (kind=='item' and (object.kind=='slot' or object.kind=='itemGroup')) then return end
        local received=self:ReceivedBuff(object)
        local aura=YUI.IsRetail and object.kind=='aura' and not received and self:Definition(object)
        if aura and aura.auraPickerID then return end
        local nativeCatalog=not received and not IsColdPowerAura(object) and native and catalog
        local alias=nativeCatalog and nativeCatalog.nativeAliases and nativeCatalog.nativeAliases[object.id]
        if object.kind=='aura' and alias and alias~=object.id then return end
        local entry=object.kind=='aura' and nativeCatalog and nativeCatalog.nativeEntries and nativeCatalog.nativeEntries[object.id]
        if self:IsRacial(object) then
            if category~='racial' and category~='all' then return end
            local member=YUI.API.Racial.GetEntry(object.id,object.kind)
            object={kind=object.kind,id=object.kind=='spell' and member.spellID or object.id}
        elseif category=='racial' then return end
        local objectCategory=self:ObjectCategory(object)
        if category=='general' and objectCategory~='general' or category=='class' and objectCategory~='class' then return end
        if object.kind=='spell' and not extension and spec then
            local id=self:CanonicalSpellID(object.id,spec)
            if id~=object.id then
                object=Copy(object);object.id=id
            end
        end
        local name,icon=self:ObjectInfo(object,extension,spec)
        local identity=object.kind..':'..object.id..':'..tostring(extension)..(received and ':received' or '')
        if seen[identity] then return end
        seen[identity]=true
        local sorting=spec and object.sortBySpec and object.sortBySpec[spec] or object.sortBase or {}
        rows[#rows+1]={object={kind=object.kind,id=object.id,unit=received and 'received' or object.kind=='aura' and 'cdm' or 'player'},name=name,icon=icon,
            displayID=self:DisplayID(object,spec),extension=extension,coldPower=object.coldPower,category=self:ObjectCategory(object),specs=object.specs,order=object.order or 1000,pvp=sorting.pvp==true,cooldown=sorting.cooldown,
            nativeCooldownID=entry and entry.cooldownID or (YUI.IsForever and object.nativeCooldownID or nil),
            nativeMemberIDs=entry and entry.memberIDs or object.memberIDs,
            auraFamilyIDs=aura and aura.auraDisplayBase and aura.memberIDs}
        if currentSpec and objectCategory=='class' then
            for _,id in ipairs(object.specs or {}) do
                if id==currentSpec then rows[#rows].currentSpec=true; break end
            end
        end
    end
    local racial=YUI.API and YUI.API.Racial
    if racial and (category=='racial' or category=='all' or category=='general') then
        for _,member in ipairs(racial.GetEntries()) do
            Add({kind='spell',id=member.spellID})
            if racial.GetEntry(member.spellID,'aura') then Add({kind='aura',id=member.spellID}) end
        end
    end
    if (YUI.IsRetail or YUI.IsForever) and kind=='aura' and category~='class' then
        for index,preset in ipairs(YUI.HelpfulBuffs and YUI.HelpfulBuffs.soundEntries or {}) do
            Add({kind='aura',id=preset.id,unit='received',order=index})
        end
        if YUI.IsRetail then
            Add({kind='equipmentAura',id=13,order=-9});Add({kind='equipmentAura',id=14,order=-8})
            for i,preset in ipairs(self.PotionBuffs) do
                if preset.kind=='spellGroup' or preset.id==1236551 then Add({kind=preset.kind or 'spell',id=preset.id,order=-8+i}) end
            end
        end
    end
    if category~='class' then
        Add({kind='slot',id=13,order=-4}); Add({kind='slot',id=14,order=-3})
        if YUI.IsRetail then
            Add({kind='itemGroup',id='health-potion',order=-2}); Add({kind='itemGroup',id='burst-potion',order=-1})
        end
    end
    if category~='general' and category~='racial' and YUI.IsRetail and (not spec or spec==62) then
        Add({kind='spell',id=365350,specs={62},order=-10},'arcane-soul')
    end
    if category~='general' and category~='racial' and YUI.IsRetail and (not spec or spec==250) then
        Add({kind='spell',id=195181,specs={250},order=-11},'bone-shield')
        Add({kind='spell',id=1265968,specs={250},order=-10},'boiling-point')
    end
    if category~='general' and category~='racial' and YUI.IsRetail then
        if not spec or spec==1480 then Add({kind='spell',id=1217607,specs={1480},order=-10},'devourer-transform') end
        if not spec or spec==268 then Add({kind='spell',id=455139,specs={268},order=-10},'brewmaster-elixir') end
    end
    if YUI.IsForever and coldPower then
        for _,id in ipairs(coldPower.specs) do
            if not spec or spec==id then Add(coldPower);break end
        end
    end
    for _,object in ipairs(S.ObjectDefinitions or {}) do
        local replaced=S.ForeverCatalog and catalog and object.specs and S.ForeverCatalog:Matches(catalog,object.specs[1])
        if object.client==Client() and not object.retiredCDM and not replaced and not self:PotionBuff(object) then
            local matches=not spec or not object.specs
            for _,id in ipairs(object.specs or {}) do if id==spec then matches=true end end
            if matches then Add(object) end
        end
    end
    if category~='general' and catalog and native then
        for _,object in ipairs(catalog.rows) do if not self:PotionBuff(object) then Add(object) end end
    end
    table.sort(rows,function(a,b)
        if a.currentSpec~=b.currentSpec then return a.currentSpec==true end
        if a.order~=b.order then return a.order<b.order end
        if a.pvp~=b.pvp then return not a.pvp end
        if a.cooldown~=b.cooldown then return (a.cooldown or -1)>(b.cooldown or -1) end
        if a.name~=b.name then return a.name<b.name end
        return tostring(a.object.id)<tostring(b.object.id)
    end)
    -- Native relationships take precedence over name-only presentation groups.
    local result,byName={},{}
    local preferred={}
    for _,object in ipairs(catalog and catalog.rows or {}) do
        if object.kind=='aura' then preferred[object.id]=true end
    end
    for _,row in ipairs(rows) do
        local id=row.object.id
        local name=row.name
        local canGroup=row.object.kind=='aura' and row.object.unit~='received' and not row.extension and name~='#'..tostring(id)
            and not IsColdPowerAura(row.object)
            and not (self.auraMergeExceptions and self.auraMergeExceptions[id])
        -- A reviewed display family cannot absorb another spec's same-name aura.
        local groupKey=name..':'..row.object.unit..':'..tostring(row.pvp)..':'..tostring(row.nativeCooldownID or '')
            ..':'..tostring(row.auraFamilyIDs and row.object.id or '')
        local previous=canGroup and byName[groupKey]
        if previous then
            previous.memberIDs[#previous.memberIDs+1]=id
            if preferred[id] and not preferred[previous.object.id] then previous.object.id=id; previous.icon=row.icon end
            if previous.specs and row.specs then
                for _,specID in ipairs(row.specs) do
                    local exists=false
                    for _,old in ipairs(previous.specs) do if old==specID then exists=true end end
                    if not exists then previous.specs[#previous.specs+1]=specID end
                end
            else previous.specs=nil end
        else
            row.memberIDs=row.nativeMemberIDs and #row.nativeMemberIDs>0 and Copy(row.nativeMemberIDs) or {id}; row.specs=Copy(row.specs)
            result[#result+1]=row
            if canGroup then byName[groupKey]=row end
        end
    end
    return result
end
-- The editor owns at most three materialized directories, never one per query/spec.
function E:ObjectRows(category,spec,kind,cache,slot)
    if self.catalogDirty then self:RefreshCatalog() end
    if not cache then return self:BuildObjectRows(category,spec,kind) end
    local client,current,locale=Client(),self:CurrentSpec(),YUI.Locale:Current()
    if cache.definitions~=S.ObjectDefinitions or cache.catalog~=self.currentCatalog
        or cache.client~=client or cache.currentSpec~=current or cache.locale~=locale
        or cache.exceptions~=self.auraMergeExceptions then
        cache.browse,cache.all,cache.details=nil,nil,nil
        cache.definitions,cache.catalog,cache.client=S.ObjectDefinitions,self.currentCatalog,client
        cache.currentSpec,cache.locale,cache.exceptions=current,locale,self.auraMergeExceptions
    end
    slot=slot or 'browse'
    local key=category..':'..tostring(spec)..':'..tostring(kind)
    local entry=cache[slot]
    if not entry or entry.key~=key then
        entry={key=key,rows=self:BuildObjectRows(category,spec,kind),spellIDs={},itemIDs={}}
        for _,row in ipairs(entry.rows) do
            local object=row.object
            local ids=object.kind=='item' and entry.itemIDs
                or (object.kind=='spell' or object.kind=='aura' or object.kind=='totem') and entry.spellIDs
            if ids then
                ids[object.id]=true
                if row.displayID then ids[row.displayID]=true end
                for _,id in ipairs(row.memberIDs or {}) do ids[id]=true end
            end
        end
        cache[slot]=entry
    end
    return entry.rows,entry
end
function E:Objects(category,spec,query,kind,cache,slot)
    local result,cached=self:ObjectRows(category,spec,kind,cache,slot)
    local filtered,lower={},query and query:lower()
    local searchNames=cached and cached.searchNames
    if cached and not searchNames then searchNames={}; cached.searchNames=searchNames end
    for _,row in ipairs(result) do
        local matches=not query or query=='' or row.name:lower():find(lower,1,true)
        if query and query~='' and (row.object.kind=='spell' and spec or row.auraFamilyIDs) then
            local names=searchNames and searchNames[row]
            if not names then
                names={}
                local baseName=YUI.API.Spell.GetName(row.object.id)
                if baseName then names[#names+1]={name=baseName:lower()} end
                for _,id in ipairs(row.auraFamilyIDs or {}) do
                    local name=YUI.API.Spell.GetName(id)
                    if name then names[#names+1]={name=name:lower()} end
                end
                for alias,base in pairs(YUI.IsRetail and self.SpellFamilies[spec] or {}) do
                    if base==row.object.id then
                        local name=YUI.API.Spell.GetName(alias)
                        names[#names+1]={id=tostring(alias),name=name and name:lower()}
                        if cached then cached.spellIDs[alias]=true end
                    end
                end
                for alias,base in pairs(YUI.IsRetail and self.CDMSpellAliases[spec] or {}) do
                    if base==row.object.id then
                        local name=YUI.API.Spell.GetName(alias)
                        names[#names+1]={id=tostring(alias),name=name and name:lower()}
                        if cached then cached.spellIDs[alias]=true end
                    end
                end
                if searchNames then searchNames[row]=names end
            end
            for _,entry in ipairs(names) do
                if entry.id and entry.id:find(query,1,true) or entry.name and entry.name:find(lower,1,true) then matches=true end
            end
        end
        if query and tostring(row.displayID):find(query,1,true) then matches=true end
        for _,id in ipairs(row.memberIDs) do
            if query and tostring(id):find(query,1,true) then matches=true end
        end
        if matches then filtered[#filtered+1]=row end
    end
    return filtered
end
-- Browse-only expansion: leave the catalog, native identities and saved rules intact.
function E:BrowseObjects(category,spec,query,kind,relatedSpecs,cache)
    if kind=='event' then return self:Objects(category,spec,query,kind,cache) end
    query=(query or ''):match('^%s*(.-)%s*$')
    local rows=self:Objects(category=='buffs' and 'general' or category,spec,query,kind,cache)
    if category=='buffs' or category=='general' then
        local filtered={}
        for _,row in ipairs(rows) do
            local received=self:ReceivedBuff(row.object)
            if category=='buffs' and received or category=='general' and not received then filtered[#filtered+1]=row end
        end
        rows=filtered
    end
    if query=='' or category=='all' then return rows end
    local result,seen,related,other={},{},{},{}
    local function Key(row,id)
        return row.object.kind..':'..tostring(id)..':'..tostring(row.object.unit)..':'..tostring(row.extension)
    end
    local function Add(row,target)
        if seen[Key(row,row.object.id)] then return end
        for _,id in ipairs(row.memberIDs or {}) do if seen[Key(row,id)] then return end end
        seen[Key(row,row.object.id)]=true
        for _,id in ipairs(row.memberIDs or {}) do seen[Key(row,id)]=true end
        target[#target+1]=row
    end
    for _,row in ipairs(rows) do Add(row,result) end
    for _,row in ipairs(self:Objects('all',nil,query,kind,cache,'all')) do
        local sameClass=false
        if category=='class' then
            for _,id in ipairs(row.specs or {}) do if relatedSpecs and relatedSpecs[id] then sameClass=true;break end end
        end
        Add(row,sameClass and related or other)
    end
    for _,row in ipairs(related) do result[#result+1]=row end
    for _,row in ipairs(other) do result[#result+1]=row end
    return result
end
function E:ManualObject(kind,id,spec)
    if self.catalogDirty then self:RefreshCatalog() end
    if (kind~='spell' and kind~='aura') or type(id)~='number' or id%1~=0 or id<1 or id>2147483647 then return nil,'invalid-object' end
    if YUI.IsForever and coldPower and id==coldPower.id then
        if kind~=coldPower.kind then return nil,'object-kind-mismatch' end
        return {object={kind=kind,id=id,unit=coldPower.unit},specs=Copy(coldPower.specs),coldPower=true}
    end
    if kind=='spell' then
        local racial=YUI.API.Racial
        local member=racial and racial.GetEntry(id)
        -- nil/all deliberately preserves the entered ID; explicit specs resolve
        -- against their own mapping, never the current character by accident.
        id=member and member.spellID or spec and spec>0 and YUI.API.Spell.GetBaseSpellID and YUI.API.Spell.GetBaseSpellID(id,spec) or id
        id=self:CanonicalSpellID(id,spec)
    end
    local exact,other=false,false
    for _,definitions in ipairs({S.ObjectDefinitions or {},self.currentCatalog and self.currentCatalog.rows or {}}) do
        for _,row in ipairs(definitions) do
            if row.client==Client() and (row.id==id or row.kind=='spell' and self:DisplayID(row)==id) then
                if row.kind==kind then exact=true else other=true end
            end
        end
    end
    if other and not exact then return nil,'object-kind-mismatch' end
    local name=YUI.API.Spell.GetName(id)
    return {object={kind=kind,id=id,unit=kind=='aura' and 'cdm' or 'player'},unverified=not exact or not name}
end
function E:TriggerLabel(rule,spec)
    local stage=rule.trigger.coldPower and S.RuleModel:ColdPowerStage(rule.trigger) or nil
    if stage~=nil then
        return stage==0 and Text('coldPowerMissing') or string.format(Text('coldPowerRemaining'),stage)
    end
    if rule.object.kind=='event' then
        local label=S.EventDefinitions:Text(rule.object.id,'when')
        return rule.object.id=='repair-needed' and string.format(label,(rule.trigger.params or {}).threshold or 20) or label
    end
    local lossDelay=tonumber(rule.trigger.lossDelay) or 0
    if rule.trigger.event=='auraRemoved' and lossDelay>0 then
        return string.format(Text('auraLossDelayed'),tostring(lossDelay))
    end
    if rule.object.kind=='equipmentAura' then return Text(rule.trigger.event=='auraAdded' and 'equipmentAuraAdded' or 'equipmentAuraRemoved') end
    if rule.trigger.extension=='bone-shield' then return string.format(Text('boneShieldWhen'),rule.trigger.value or '?') end
    if rule.trigger.extension=='boiling-point' then return Text('boilingPointWhen') end
    if rule.trigger.extension=='devourer-transform' then return string.format(Text('extra.devourer-transform.when'),rule.trigger.value or 38) end
    if rule.trigger.extension=='brewmaster-elixir' then return Text(rule.trigger.event=='ready' and 'extra.brewmaster-elixir.ready' or 'extra.brewmaster-elixir.cooldown') end
    if rule.trigger.extension then return Text('forecastWhen') end
    local trigger=rule.trigger
    if trigger.event=='cast' or trigger.event=='castAfter' and trigger.value==0 then return Text('castImmediate') end
    if self:PotionBuff(rule.object) and trigger.duration then
        return trigger.event=='timerRemaining' and string.format(Text('potionBefore'),trigger.value) or Text(trigger.event=='timerStarted' and 'potionUsed' or 'potionEnded')
    end
    if trigger.event=='ready' then
        local charges=self:HasCharges(rule.object,spec or self:RuleSpec(rule))
        return Text(charges==true and 'fullCharges' or 'cooldownReady')
    end
    local label=Text(trigger.event)
    if trigger.event=='castAfter' or trigger.event=='auraRemaining' or trigger.event=='timerRemaining' then return string.format(label,trigger.value) end
    if trigger.event=='auraStacks' then return string.format(label,trigger.operator=='ge' and '≥' or '≤',trigger.value) end
    return label
end
function E:ForecastPartLabel(sound,ending,voiceLabel)
    local kind=ending and (sound.endingKind or 'voice') or (sound.introKind or 'voice')
    local value=ending and sound.ending or sound.value
    if kind=='none' then return Text('none') end
    if not value or value=='' then return Text('playContent') end
    if kind=='voice' then return voiceLabel and voiceLabel(value) or S:GetEntryLabel(value) end
    if kind=='system' and S.GetSoundChoices then
        for _,choice in ipairs(S:GetSoundChoices({source=kind})) do
            if choice.value==kind..':'..value then return choice.text end
        end
    end
    return value
end
function E:ForecastIntroDuration(sound)
    local prefs=S:GetPreferences()
    local options=S:GetPlaybackOptions(prefs);options.fallbackTTS=false
    return S:GetForecastIntroDuration(sound,options)
end
function E:SoundLabel(sound,voiceLabel)
    if sound.kind=='boneShield' or sound.kind=='eventWindow' then
        return self:ForecastPartLabel(sound,nil,voiceLabel)..' / '..self:ForecastPartLabel(sound,true,voiceLabel)
    end
    if sound.kind=='voice' then return voiceLabel and voiceLabel(sound.value) or S:GetEntryLabel(sound.value) end
    if sound.kind=='forecast' then
        local digits={}
        for i=sound.countdown,1,-1 do digits[#digits+1]=tostring(i) end
        return self:ForecastPartLabel(sound,nil,voiceLabel)..' → '..table.concat(digits,Text('countdownSeparator'))..' → '..self:ForecastPartLabel(sound,true,voiceLabel)
    end
    return sound.value
end

local sourceDigits={'VC-6b86b273','VC-d4735e3a','VC-4e074085','VC-4b227777','VC-ef2d127d',
    'VC-e7f6c011','VC-7902699b','VC-2c624232','VC-19581e27','VC-4a44dc15'}
-- Settings-only snapshot; no source discovery or allocations on combat events.
function E:SoundSources(sound,prefs)
    local result={parts={},packIds={}}
    local options=S:GetPlaybackOptions(prefs)
    if sound.kind=='forecast' then options.fallbackTTS=false end
    local seen,labels={},{}
    local function Part(kind,value,roleKey,digit)
        if kind=='none' then return end
        local resource,code
        if kind=='voice' then resource,code=S:ResolveEntry(value,options) end
        local origin=kind=='voice' and S:ParseSpecialVoice(value)
        local packId=resource and resource.packId or origin
        local sourceKind=resource and resource.kind or kind=='voice' and 'missing' or kind
        local label=packId and S:GetVoicePackLabel(packId) or Text(sourceKind=='missing' and 'packNoRecording' or sourceKind)
        local identity=packId or sourceKind
        if not seen[identity] then
            seen[identity]=true;labels[#labels+1]=label
            if packId then result.packIds[#result.packIds+1]=packId end
        end
        result.parts[#result.parts+1]={role=roleKey and Text(roleKey),roleKey=roleKey,digit=digit,
            value=value,packId=packId,kind=sourceKind,label=label,
            entryLabel=kind=='voice' and S:GetEntryLabel(value) or self:ForecastPartLabel({introKind=kind,value=value}),issue=code}
    end
    if sound.kind=='forecast' or sound.kind=='eventWindow' or sound.kind=='boneShield' then
        Part(sound.introKind or 'voice',sound.value,'sourceIntro')
        if sound.kind=='forecast' then
            for i=sound.countdown,1,-1 do Part('voice',sourceDigits[i],'sourceCountdown',i) end
        end
        Part(sound.endingKind or 'voice',sound.ending,'sourceEnding')
    else Part(sound.kind,sound.value) end
    result.label=#labels>1 and Text('sourceMixed') or labels[1] or Text('none')
    return result
end
function E:Preview(rule)
    S:StopPreview()
    if rule.sound.kind=='eventWindow' or rule.sound.kind=='boneShield' then return S:PreviewEventWindow(rule.sound) end
    if rule.sound.kind=='forecast' then
        local duration=self:ForecastIntroDuration(rule.sound)
        if not duration then return nil,'invalid-forecast-duration' end
        return S:StartForecast(S.Runtime.previewOwner,GetTime()+duration+(rule.sound.introKind=='none' and 0 or rule.sound.gap)+rule.sound.countdown+S.FORECAST_VOICE_LEAD,rule.sound)
    end
    return S:Submit(S.Runtime.previewOwner,'preview',rule.sound,true)
end
function E:DefaultLossDelay(object)
    return S.RuleModel:DefaultLossDelay(object)
end
function E:Begin(index,category,spec)
    local token,code=S.RuleStore:BeginEdit(); if not token then return nil,code end
    if index and not token.rules[index] then return nil,'stale-editor' end
    if category=='events' and not index then
        local entry=S.EventDefinitions.rows[1]
        return {token=token,rule={object={kind='event',id=entry.id,unit='player'},
            trigger={event='occurred',params=assert(S.EventDefinitions:Normalize(entry.id))},
            category='general',enabled=true,talents={},sound={kind='voice',value=entry.voice}}}
    end
    local object={kind=category=='general' and 'slot' or 'spell',id=category=='general' and 13 or 0,unit='player'}
    if not index then
        if category=='general' then spec=nil
        elseif not spec and YUI.Settings and YUI.Settings.GetCurrentSpecSelectionKey then spec=YUI.Settings:GetCurrentSpecSelectionKey() end
        local specId=YUI.IsForever and S.ForeverCatalog and S.ForeverCatalog:BrowseSpec(spec)
            or type(spec)=='string' and tonumber(spec:match(':(%d+)$')) or nil
        for _,candidate in ipairs(self:Objects(category or 'class',specId,nil,category=='general' and 'item' or 'spell')) do
            if not candidate.extension then object=Copy(candidate.object); break end
        end
    end
    local event=object.kind=='aura' and 'auraAdded' or 'ready'
    return {token=token,index=index,rule=index and Copy(token.rules[index]) or {
        object=object,trigger={event=event},
        category=category or 'class',enabled=true,talents={},
        specs=category~='general' and spec and (YUI.IsForever and S.ForeverCatalog and S.ForeverCatalog:ClassSpecs(spec) or {spec}) or nil,sound={kind='voice',value=''} }}
end
function E:Save(edit)
    local rule,code=S.RuleModel:Normalize(edit.rule); if not rule then return nil,code end
    if rule.sound.kind=='forecast' then
        local duration,locked=self:ForecastIntroDuration(rule.sound)
        if not duration then return nil,'invalid-forecast-duration' end
        if locked then rule.sound.introDuration=nil end
    end
    local rules=Copy(edit.token.rules)
    if rule.object.kind=='event' then
        for index,other in ipairs(rules) do
            if other.object.kind=='event' and other.object.id==rule.object.id and index~=edit.index then
                if edit.index then return nil,'conflicting-entry' end
                rules[index]=rule
                return S.RuleStore:CommitEdit(edit.token,rules,S.Runtime)
            end
        end
    end
    rules[edit.index or (#rules+1)]=rule
    local recovery = recoveryEdits[edit]
    if recovery then
        local ok, why = recovery.provider:CommitRecovery(recovery.prepared, edit.token, rules, S.Runtime)
        if ok then recoveryEdits[edit] = nil end
        return ok, why
    end
    return S.RuleStore:CommitEdit(edit.token,rules,S.Runtime)
end
function E:BeginRecovery(provider, key)
    local prepared, code = provider:PrepareRecovery(key)
    if not prepared then return nil, code end
    local edit, why = self:Begin(nil, prepared.rule.category, prepared.rule.specs and prepared.rule.specs[1])
    if not edit then return nil, why end
    edit.rule = prepared.rule
    recoveryEdits[edit] = { provider = provider, prepared = prepared }
    return edit
end
function E:Change(index,action)
    local token,code=S.RuleStore:BeginEdit(); if not token then return nil,code end
    if not token.rules[index] then return nil,'stale-editor' end
    if action=='delete' then table.remove(token.rules,index)
    else token.rules[index].enabled=not token.rules[index].enabled end
    return S.RuleStore:CommitEdit(token,token.rules,S.Runtime)
end
return E
