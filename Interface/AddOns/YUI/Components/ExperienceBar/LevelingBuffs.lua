local _, addonTable = ...
local YUI = _G.YUI or addonTable
if not YUI then return end

local Buffs = { supported = YUI.IsForever == true }
YUI.ExperienceBarBuffs = Buffs
local GUI, Event, Model = YUI.GUI2, YUI.Event, YUI.ExperienceBarModel
local Unit, Security = YUI.API and YUI.API.Unit, YUI.API and YUI.API.Security
local L = Buffs.supported and YUI.Locale:Get("ExperienceBar")

-- wowf 1.60.1.71619：仅收录 AuraDescription 引用 $?a1243969 的限时效果。
-- 1243969 本身没有计时，普通饱食也会重用名称和图标。429961 只是铺开睡袋。
-- 这 13 个「进食充分」法术使用同一枚增益图标，缺失和预览也沿用它。
local food = { icon = 133943, title = "buff.food", help = "buff.food.help", ids = {
    1248406, 1248420, 1248421, 1248422, 1248688, 1249519, 1249520,
    1249521, 1249523, 1249907, 1249926, 1249927, 1319310,
} }
local bag = { item = 211527, title = "buff.bag", help = "buff.bag.help", ids = { 429959 } }
local tracked = {}
for _, id in ipairs(food.ids) do tracked[id] = food end
tracked[bag.ids[1]] = bag

local anchors = {
    right = { "LEFT", "RIGHT", 14, 0 }, left = { "RIGHT", "LEFT", -14, 0 },
    bl = { "TOPLEFT", "BOTTOMLEFT", 0, -9 }, br = { "TOPRIGHT", "BOTTOMRIGHT", 0, -9 },
    tl = { "BOTTOMLEFT", "TOPLEFT", 0, 9 }, tr = { "BOTTOMRIGHT", "TOPRIGHT", 0, 9 },
}
local countStyle = { size = 16, outline = "outlineShadow", color = { 1, 234/255, 46/255, 1 } }
local timeStyle = { size = 12, outline = "outlineShadow", color = { 1, 1, 1, 1 } }
local missingStyle = { size = timeStyle.size, outline = timeStyle.outline, color = { 226/255, 195/255, 142/255, 1 } }
local captionWidth, captionHeight = 0, 0
local group, running, preview, size, position
local visual, notify, showMissing, showTime, showCount, compact
local native, restricted, playerTrusted
local nativeShown = false
local listeners = 0

-- 初次载入时物品资料可能还未就绪。只在首次显示、进入世界和悬停时补查。
local function ResolveBagIcon()
    if bag.itemIcon then return end
    local item, spell = YUI.API.Item, YUI.API.Spell
    local icon = Model.ReadNumber(item and item.GetIcon, bag.item)
    if icon and icon > 0 then
        bag.itemIcon = true
    else
        icon = Model.ReadNumber(spell and spell.GetTexture, bag.ids[1])
    end
    if icon and icon > 0 and bag.icon ~= icon then
        bag.icon = icon
        if bag.slot then bag.slot:SetIcon(icon) end
    end
end

local function HideTooltip(slot)
    if GameTooltip and GameTooltip:IsOwned(slot) then YUI.HideGameTooltip() end
end

local function ShowTooltip(entry)
    local tip = GameTooltip
    if not tip or not running or not entry.state then return end
    if entry == bag then ResolveBagIcon() end
    tip:SetOwner(entry.slot, "ANCHOR_RIGHT")
    if entry.state == "active" and entry.instance and tip.SetUnitAuraByAuraInstanceID then
        tip:SetUnitAuraByAuraInstanceID("player", entry.instance)
    else
        tip:SetText(L[entry.title], 1, .85, .52)
        if preview then tip:AddLine(L["preview.short"], .69, .73, .82) end
        if entry.state == "missing" or entry.state == "placeholder" then
            tip:AddLine(L["buff.inactive"], .92, .75, .50)
        else
            tip:AddLine(L["buff.active"], .54, .88, .68)
        end
        tip:AddLine(L[entry.help], .9, .91, .96, true)
    end
    tip:Show()
end

-- 只量本地静态样本。单锚点保留文字自然宽度，避免像素取整或描边导致省略号。
local function Label(slot, sample, style)
    local label = GUI:CreateText(slot, sample or "", style.size, "CENTER")
    GUI:ApplyFontAppearance(label, style)
    label:SetWordWrap(false)
    label:SetPoint("TOP", slot, "BOTTOM", 0, 0)
    if not sample then return label end
    captionWidth = math.max(captionWidth, Model.ReadNumber(label.GetUnboundedStringWidth or label.GetStringWidth, label) or 0)
    captionHeight = math.max(captionHeight, Model.ReadNumber(label.GetStringHeight, label) or 0)
    return label
end

local function CreateIcon(parent, entry, initialSize)
    local slot = GUI:CreateIconSlot(parent, {
        variant = "bare", size = initialSize, icon = entry.icon, shape = "theme", animate = false,
        border = "medium", borderColor = { 0, 0, 0, 1 }, countSink = true,
    })
    slot:SetMouseClickEnabled(false)
    local shadow, refresh = GUI:CreateShapeShadow(slot), slot.RefreshTheme
    slot.RefreshTheme = function(self)
        refresh(self)
        GUI:ApplyShapeShadow(shadow, { enabled = true, shape = self.gui2Shape },
            { anchor = self, width = self.gui2IconBaseSize, height = self.gui2IconBaseSize })
    end
    GUI:ApplyFontAppearance(slot.count, countStyle)
    slot.count:ClearAllPoints()
    slot.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 1, -1)
    slot.count:SetWordWrap(false)
    return slot
end

local function CreateSlot(entry, initialSize)
    local slot = CreateIcon(group, entry, initialSize)
    -- nil 表示未知。首次读取受限时 Paint 不会切换状态，初始也必须隐藏。
    slot:Hide()
    entry.slot = slot
    -- 仅接收指针移动，固定详情、右键设置、预览拖动仍交给经验条。
    slot:SetMouseMotionEnabled(true)
    slot:SetScript("OnEnter", function() ShowTooltip(entry) end)
    slot:SetScript("OnLeave", HideTooltip)
    slot:SetScript("OnHide", HideTooltip)
    entry.time = Label(slot, entry == food and "59m" or "60m", timeStyle)
    entry.time:SetText("")
    entry.missing = Label(slot, L["buff.missing"], missingStyle)
end

-- 受限时不读写原生子控件。期间变更的外观和文字开关在恢复访问后补齐。
local function SyncAuraStyle(entry, view)
    if view.size == size and view.icon == entry.icon and view.rounded == GUI.roundedEnabled
        and view.showTime == showTime and view.showCount == showCount then return end
    if view.size and (not Unit.CanAccessAuraRegion(view.slot) or not Unit.CanAccessAuraRegion(view.time)
        or not Unit.CanAccessAuraRegion(view.count)) then return end
    local slot = view.slot
    if view.icon ~= entry.icon then
        slot:SetIcon(entry.icon)
        view.icon = entry.icon
    end
    if slot.gui2IconBaseSize ~= size then slot:SetIconAppearance({ size = size, shape = "theme" }) end
    slot:RefreshTheme()
    view.time:SetShown(showTime)
    view.count:SetShown(showCount)
    view.size, view.rounded, view.showTime, view.showCount = size, GUI.roundedEnabled, showTime, showCount
end

-- 原生按钮在获得增益时填入名称，移除时清空。让裁剪框跟随名称右沿，
-- 只在空名时露出固定在图标下方的文字。Lua 不读取名称、宽度或按钮显隐。
local function CreateMissingCaption(entry, slot)
    local name = GUI:CreateText(slot, "", 32, "LEFT")
    name:SetAlpha(0)
    name:SetWordWrap(false)
    name:SetPoint("LEFT", entry.slot, "BOTTOM", 0, 0)
    local clip = GUI:CreateFrame(entry.slot, { mouse = false, template = "DisableUntrustedLayoutScriptsTemplate" })
    clip:SetClipsChildren(true)
    clip:SetSize(math.max(40, captionWidth + 12), math.max(48, captionHeight * 2 + 12))
    clip:SetPoint("CENTER", name, "RIGHT", 0, 0)
    local host = GUI:CreateFrame(clip, {
        mouse = false, allPoints = entry.slot, template = "DisableUntrustedLayoutScriptsTemplate",
    })
    entry.combatMissing = Label(host, nil, missingStyle)
    entry.combatMissing:SetText(L["buff.missing"])
    entry.combatMissing:Hide()
    return name
end

-- 普通图标兼作灰色底图，原生按钮只在增益生效时覆盖它。
local function InitializeAura(frame, index, handle)
    local entry = index == 1 and food or bag
    frame:SetAllPoints(entry.slot)
    frame:SetFrameLevel(entry.slot:GetFrameLevel() + 1)
    local slot = CreateIcon(frame, entry, size)
    slot:SetAllPoints(frame)
    slot:SetMouseMotionEnabled(false)
    local view = { slot = slot, time = Label(slot, nil, timeStyle), count = slot.count, icon = entry.icon }
    SyncAuraStyle(entry, view)
    local name = frame.SetSpellName and CreateMissingCaption(entry, slot)
    handle[entry] = view
    return {
        spellName = name,
        applicationCount = slot.count,
        durationText = { target = view.time, options = { textFormatter = GUI:GetDurationTextFormatter(0) } },
    }
end

local function PrepareNative()
    if native then
        SyncAuraStyle(food, native[food])
        SyncAuraStyle(bag, native[bag])
    elseif Unit.EnsureFilteredAuraDisplay() then
        native = Unit.CreateFilteredAuraDisplay(group, {
            unit = "player", filter = "HELPFUL", showTooltip = true,
            slots = { { key = "food", spellIDs = food.ids }, { key = "bag", spellIDs = bag.ids } },
            initializeFrame = InitializeAura,
        })
        if native then
            -- 原生初始化回调失败时可能仍返回容器，不能接管半成品。
            if not native[food] or not native[bag] then
                Unit.ReleaseFilteredAuraDisplay(native)
                native = nil
                return
            end
            native.proxy:Hide()
        end
    end
end

local function ShowNative(show)
    if not native or nativeShown == show then return end
    nativeShown = show
    native.proxy:SetShown(show)
end

local function Resize(entry, point, offset)
    local slot = entry.slot
    if slot.gui2IconBaseSize ~= size then slot:SetIconAppearance({ size = size, shape = "theme" }) end
    slot:ClearAllPoints()
    slot:SetPoint(point, group, point, offset, 0)
    slot:RefreshTheme()
end

-- 移动框先于光环绑定计算尺寸。用实际文字列预留空间，缩小图标不缩小字。
function Buffs:Dimensions(parent, iconSize, noCaption)
    if not group then
        group = GUI:CreateFrame(parent, { mouse = false })
        group:Hide()
        group:SetScript("OnHide", function() if running then Buffs:Stop() end end)
        CreateSlot(food, iconSize)
        CreateSlot(bag, iconSize)
    end
    return Model.BuffDimensions(iconSize, noCaption, captionWidth, captionHeight)
end

local function Layout(parent, db)
    ResolveBagIcon()
    local nextSize = math.max(20, math.min(64, Model.Number(db.buffSize) or 30))
    local anchor = anchors[db.buffPosition] or anchors.bl
    local noCaption = not showTime and not showMissing
    local width, height, column = Buffs:Dimensions(parent, nextSize, noCaption)
    if group:GetParent() ~= parent then
        group:SetParent(parent)
        position = nil
    end
    if size ~= nextSize or compact ~= noCaption then
        compact = noCaption
        size = nextSize
        local inset = (column - size) * .5
        group:SetSize(width, height)
        Resize(food, "TOPLEFT", inset)
        Resize(bag, "TOPRIGHT", -inset)
    end
    if position ~= anchor then
        group:ClearAllPoints()
        group:SetPoint(anchor[1], parent, anchor[2], anchor[3], anchor[4])
        position = anchor
    end
end

local function Unbind(entry)
    -- 切换原生显示只解绑文字，击杀估算仍使用已确认的实例和到期时间。
    if not entry.slot then return end
    if entry.bound then
        entry.binding:SetEnabled(false)
        entry.binding:SetToDefaults()
        entry.bound = nil
    end
    entry.time:SetText("")
end

local function Paint(entry, state, count)
    if entry.state ~= state then
        if entry.state == "active" or entry.state == "sample" then Unbind(entry) end
        local placeholder = state == "placeholder"
        entry.state = state
        local slot = entry.slot
        if not visual then return end
        slot:SetShown(state ~= nil)
        if state then
            local missing = state == "missing" or placeholder
            slot.icon:SetDesaturated(missing)
            local shade = missing and 0.60 or 1
            slot.icon:SetVertexColor(shade, shade, shade)
            entry.missing:SetShown(state == "missing" and showMissing)
            if entry.combatMissing then entry.combatMissing:SetShown(placeholder and showMissing) end
            entry.time:SetShown(not missing and showTime)
            if state == "sample" then entry.time:SetText("45m") end
            if placeholder then HideTooltip(slot)
            elseif missing and GameTooltip and GameTooltip:IsOwned(slot) then ShowTooltip(entry) end
        else
            HideTooltip(slot)
        end
    end
    if not visual then return end
    if not showCount then count = nil end
    if entry.count ~= count then
        entry.slot:SetCount(count)
        entry.count = count
    end
end

local function Forget(entry)
    -- 保留法术编号作为下次公开查询的首选。
    entry.bonus, entry.instance, entry.expires = 0, nil, nil
end

local function Remember(entry, id, aura)
    local instance = Model.Number(aura.auraInstanceID)
    if not instance or instance <= 0 then return end
    local expires = Model.Number(aura.expirationTime)
    local count = Model.Number(aura.applications)
    -- 0 表示已生效的单层光环。新实例不能沿用上一份计时或层数。
    local bonus = entry == food and 5 or (count and math.min(3, math.max(1, count)))
    if restricted and instance == entry.instance and id == entry.spell then
        expires = expires or entry.expires
        bonus = bonus or entry.bonus
    end
    entry.spell, entry.instance, entry.expires = id, instance, expires
    entry.bonus = bonus or 0
    return instance, expires, count
end

-- 倒计时不可用时保留已确认的增益和层数，避免沿用旧实例的时间。
local function ActivateWithoutTimer(entry, count)
    if entry.bound then Unbind(entry) end
    Paint(entry, "active", count)
    if visual and GameTooltip and GameTooltip:IsOwned(entry.slot) then ShowTooltip(entry) end
end

local function Activate(entry, id, aura)
    local previous, previousEnd = entry.instance, entry.expires
    local instance, expires, count = Remember(entry, id, aura)
    if not instance then Forget(entry); return Paint(entry, nil) end
    count = count and count > 1 and count or nil
    if not visual or not showTime then return ActivateWithoutTimer(entry, count) end
    if entry.bound and instance == previous and expires and expires == previousEnd then
        return Paint(entry, "active", count)
    end
    local duration = Unit.GetAuraDurationObject("player", instance)
    if Security.IsSecretValue(duration) then duration = nil end
    if not duration and expires and expires > 0 then
        local seconds = Model.Number(aura.duration)
        if seconds and seconds > 0 then
            entry.fallback = entry.fallback or C_DurationUtil.CreateDuration()
            entry.fallback:SetTimeFromEnd(expires, seconds)
            duration = entry.fallback
        end
    end
    if not duration then return ActivateWithoutTimer(entry, count) end
    Paint(entry, "active", count)
    local binding = entry.binding or C_DurationUtil.CreateDurationTextBinding()
    if not entry.bound then
        entry.binding = binding
        binding:SetFontString(entry.time)
        binding:SetFormatter(GUI:GetDurationTextFormatter(0))
        binding:SetExpiredText("")
        binding:SetZeroDurationText("")
    end
    binding:SetDuration(duration)
    if not entry.bound then binding:SetEnabled(true) end
    entry.bound = true
    if GameTooltip and GameTooltip:IsOwned(entry.slot) then ShowTooltip(entry) end
end

local function Readable(value)
    return not Security.IsSecretValue(value) and type(value) == "table" and Security.CanAccessTable(value) == true
end

local function Read(id)
    local aura, reason = Unit.GetPlayerAuraBySpellID(id)
    if reason or Security.IsSecretValue(aura) then return nil, false end
    if aura == nil then return nil, true end
    if Readable(aura) and Model.Number(aura.spellId) == id then return aura, true end
    return nil, false
end

local function Refresh(entry, canMiss)
    -- 续时、叠层和新获得只需一次精确查询。旧实例消失时再找同组替代。
    local first = entry.added or entry.spell or entry.ids[1]
    local aura, known = Read(first)
    if aura then return Activate(entry, first, aura) end
    canMiss = canMiss and known
    for i = 1, #entry.ids do
        local id = entry.ids[i]
        if id ~= first then
            aura, known = Read(id)
            if aura then return Activate(entry, id, aura) end
            canMiss = canMiss and known
        end
    end
    -- 同伴的睡袋也可以提供增益，背包条件只影响缺失提示。
    Forget(entry)
    Paint(entry, canMiss and (entry ~= bag or bag.owned) and "missing" or nil)
end

-- 增量只关注新增的目标法术及两个已绑定的实例。更新与移除合并后各刷新一次。
local function MarkChanges(list, added)
    if Security.IsSecretValue(list) then return false end
    if list == nil then return true end
    if not Readable(list) then return false end
    for i = 1, #list do
        local value = list[i]
        if added then
            if not Readable(value) then return false end
            local id = Model.Number(value.spellId)
            if not id then return false end
            local entry = tracked[id]
            if entry then entry.dirty, entry.added = true, id end
        else
            local instance = Model.Number(value)
            if not instance then return false end
            if instance == food.instance then food.dirty = true end
            if instance == bag.instance then bag.dirty = true end
        end
    end
    return true
end

-- 战斗中重载或首次启用没有战前记录。只补读明确公开的光环。
local function RestorePublicBonus(entry)
    for i = 1, #entry.ids do
        local id = entry.ids[i]
        if Unit.IsAuraNeverSecret(id) then
            local aura, known = Read(id)
            if aura and Remember(entry, id, aura) then return end
            if known and id == entry.spell then Forget(entry) end
        end
    end
end

local function UpdateBonusInstances(list, removed)
    if not Readable(list) then return end
    for i = 1, #list do
        local instance = Model.Number(list[i])
        local entry = instance and (instance == food.instance and food or instance == bag.instance and bag)
        if entry then
            if removed then
                Forget(entry)
            else
                local aura = Read(entry.spell)
                if aura then Remember(entry, entry.spell, aura) end
            end
        end
    end
end

-- 只认公开的增量。无法读取不代表增益消失，也不从原生图标读取任何数据。
local function UpdateBonuses(unit, update)
    if not playerTrusted or Security.IsSecretValue(unit) or unit ~= "player" or not Readable(update) then return end
    UpdateBonusInstances(update.removedAuraInstanceIDs, true)
    UpdateBonusInstances(update.updatedAuraInstanceIDs, false)
    local added = update.addedAuras
    if not Readable(added) then return end
    for i = 1, #added do
        local aura = added[i]
        if Readable(aura) then
            local id = Model.Number(aura.spellId)
            local entry = tracked[id]
            if entry then Remember(entry, id, aura) end
        end
    end
end

local function ReadBagOwnership()
    local item = YUI.API.Item
    local count = Model.ReadNumber(item and item.GetCount, bag.item, false, false, false, false)
    local owned = count and count > 0
    local changed = bag.owned ~= owned
    bag.owned, bag.recheck = owned, nil
    return changed
end

local function UseNative(restore)
    restricted = true
    playerTrusted = Unit.IsPlayerHelpfulAuraIdentityTrusted()
    if not playerTrusted then
        Forget(food)
        Forget(bag)
    elseif restore then
        RestorePublicBonus(food)
        RestorePublicBonus(bag)
        if visual and native then ReadBagOwnership() end
    end
    local display = visual and native ~= nil and playerTrusted
    Paint(food, display and "placeholder" or nil)
    Paint(bag, display and bag.owned and "placeholder" or nil)
    ShowNative(display)
end

local function Update(event, unit, update)
    if restricted and event == "UNIT_AURA" then return UpdateBonuses(unit, update) end
    -- 进入限制的通知早于 API 变为受限，解除通知则在恢复之后发出。
    if event == "ADDON_RESTRICTION_STATE_CHANGED" then
        local kind, state = Model.Number(unit), Model.Number(update)
        local types = Enum.AddOnRestrictionType
        if kind and kind ~= types.Combat and kind ~= types.Encounter
            and kind ~= types.ChallengeMode and kind ~= types.PvPMatch then return end
        if state and state ~= Enum.AddOnRestrictionState.Inactive then return UseNative() end
    elseif event == "PLAYER_REGEN_ENABLED" and not restricted and food.state and bag.state then
        -- 解除限制时已得到两个确定结果，无需再次读取。
        return
    end
    if event == "BAG_UPDATE_DELAYED" then
        if restricted then bag.recheck = true; return end
        if not ReadBagOwnership() or bag.state == "active" then return end
        if not bag.owned then return Paint(bag, nil) end
    elseif visual and event == "PLAYER_ENTERING_WORLD" then
        bag.owned = nil
        ResolveBagIcon()
        PrepareNative()
    end
    food.added, bag.added = nil, nil
    food.dirty = event ~= "BAG_UPDATE_DELAYED" and (event ~= "PLAYER_REGEN_ENABLED" or restricted or not food.state)
    bag.dirty = event ~= "PLAYER_REGEN_ENABLED" or restricted or not bag.state
    local uncertain = false
    if event == "UNIT_AURA" then
        if Security.IsSecretValue(unit) or unit ~= "player" then return end
        if Security.IsSecretValue(update) or (update ~= nil and
            (not Readable(update) or Security.IsSecretValue(update.isFullUpdate))) then
            uncertain = true
        elseif update and not update.isFullUpdate then
            food.dirty, bag.dirty = false, false
            if not MarkChanges(update.addedAuras, true) or not MarkChanges(update.updatedAuraInstanceIDs)
                or not MarkChanges(update.removedAuraInstanceIDs) then
                food.dirty, bag.dirty, uncertain = true, true, true
            end
            if not food.dirty and not bag.dirty then return end
        end
    end
    -- 限制解除可能早于脱战。只显示击杀估算时也要等到能确认缺失再重查。
    local blocked = Unit.IsAuraRestricted()
    local canMiss = blocked == false and Unit.CanConfirmAuraAbsence()
    if blocked == true or (blocked == false and not canMiss and (not visual or native)) then
        return UseNative(not event or event == "PLAYER_ENTERING_WORLD")
    end
    if restricted then
        restricted, playerTrusted = nil, nil
        ShowNative(false)
        if visual and native then PrepareNative() end
    end
    if visual and (bag.owned == nil or bag.recheck) and event ~= "UNIT_AURA" and event ~= "BAG_UPDATE_DELAYED" then
        ReadBagOwnership()
    end
    if blocked == nil or not Unit.IsPlayerHelpfulAuraIdentityTrusted() then
        Forget(food)
        Forget(bag)
        Paint(food, nil)
        Paint(bag, nil)
        return
    end
    canMiss = not uncertain and canMiss
    if food.dirty then Refresh(food, canMiss) end
    if bag.dirty then Refresh(bag, canMiss) end
end

local function ConfirmedBonus(entry)
    -- 没有可确认的到期时间时，仅在直接读取光环的阶段计入。
    if restricted and (not entry.expires or entry.expires <= 0) then return 0 end
    return entry.bonus or 0
end

local function OnEvent(event, unit, update)
    if not running or preview then return end
    local beforeFood, beforeBag = ConfirmedBonus(food), ConfirmedBonus(bag)
    local foodEnd, bagEnd = food.expires, bag.expires
    Update(event, unit, update)
    if notify and (beforeFood ~= ConfirmedBonus(food) or beforeBag ~= ConfirmedBonus(bag)
        or (beforeFood > 0 and foodEnd ~= food.expires) or (beforeBag > 0 and bagEnd ~= bag.expires)) then notify() end
end

local function Estimate(entry, now)
    local bonus = ConfirmedBonus(entry)
    if bonus == 0 then return 0 end
    local expires = entry.expires
    if expires and expires > 0 then
        if expires <= now then return 0 end
        return bonus, expires
    end
    return bonus
end

function Buffs:GetBonuses(now)
    now = now or GetTime()
    local extra, foodEnd = Estimate(food, now)
    local stacks, bagEnd = Estimate(bag, now)
    local nextEnd = foodEnd and bagEnd and math.min(foodEnd, bagEnd) or foodEnd or bagEnd
    return extra == 5, stacks, nextEnd
end

function Buffs:Stop(keepBonuses)
    if not running then return end
    running, preview = false, false
    ShowNative(false)
    restricted, playerTrusted = nil, nil
    bag.owned, bag.recheck, notify = nil, nil, nil
    if not keepBonuses then
        food.spell, bag.spell = nil, nil
        Forget(food)
        Forget(bag)
    end
    if listeners > 0 then Event:OffOwner(self); listeners = 0 end
    Paint(food, nil)
    Paint(bag, nil)
    if group then group:Hide() end
end

function Buffs:Apply(frame, db, isPreview, onBonusChanged)
    if not self.supported or not db or not frame or not frame:IsVisible() then
        return self:Stop()
    end
    isPreview = isPreview == true
    local icons = db.showBuffs == true
    if not icons and (isPreview or not onBonusChanged) then return self:Stop() end
    if running and (preview ~= isPreview or visual ~= icons or (visual and group:GetParent() ~= frame)
        or showMissing ~= (db.showBuffMissing ~= false) or showCount ~= (db.showBuffCount ~= false)
        or showTime ~= (db.showBuffTime ~= false)) then
        self:Stop(restricted and not isPreview and not preview)
    end
    visual, notify = icons, onBonusChanged
    showMissing, showCount, showTime = db.showBuffMissing ~= false, db.showBuffCount ~= false, db.showBuffTime ~= false
    if visual then
        Layout(frame, db)
        if not isPreview then PrepareNative() end
    end
    if running then return end
    running, preview = true, isPreview
    if preview then
        Paint(food, "missing")
        Paint(bag, "sample", 3)
        food.bonus, bag.bonus = 0, 3
    else
        Event:On("UNIT_AURA", OnEvent, self, { unit = "player" })
        Event:On("PLAYER_ENTERING_WORLD", OnEvent, self)
        Event:On("ADDON_RESTRICTION_STATE_CHANGED", OnEvent, self)
        Event:On("PLAYER_REGEN_ENABLED", OnEvent, self)
        if visual then Event:On("BAG_UPDATE_DELAYED", OnEvent, self) end
        listeners = visual and 5 or 4
        Update()
    end
    if visual then group:Show() end
end

function Buffs:Stats()
    return listeners, 0
end
