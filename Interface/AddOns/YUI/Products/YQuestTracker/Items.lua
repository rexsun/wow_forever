local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local Items = { pool = {}, activeCount = 0, combatRail = { pool = {}, activeCount = 0 } }
P.Items = Items

local Security = YUI.API and YUI.API.Security
local EMPTY_ACTIONS = {}
local ReadClickIndex

local function InCombat()
    local check = Security and Security.InCombatLockdown or _G.InCombatLockdown
    return check and check()
end

local function IsSecret(value)
    local check = Security and Security.IsSecretValue or _G.issecretvalue
    return check and check(value)
end

local function IsNumber(value)
    return not IsSecret(value) and type(value) == "number"
end

local function IsID(value)
    return IsNumber(value) and value > 0 and value % 1 == 0
end

local function HideTooltip(host, animateReturn)
    if Items.tooltipHost == host then Items.tooltipHost, Items.tooltipTitle, Items.tooltipCharges = nil, nil, nil end
    local view = P.View
    if view then
        view:ClearScrollHover(host)
        view:ClearItemHover(host, animateReturn)
    end
    local tooltip = _G.GameTooltip
    if tooltip and tooltip:IsOwned(host) then tooltip:Hide() end
end

local function OnLeave(host)
    HideTooltip(host, true)
    if P.View then P.View:UpdateScrollbar() end
end

local function QuestTooltipTitle(questID)
    local quest = P:GetQuest(questID)
    local title = quest and quest.title
    if IsSecret(title) or type(title) ~= "string" or title == "" then return tostring(questID) end
    return title
end

local function ShowTooltip(host)
    local tooltip = _G.GameTooltip
    if not host.questID or InCombat() or not host:IsVisible() then return end
    local anchor = host.visualAnchor
    if not anchor or anchor.questID ~= host.questID then return end
    local view = P.View
    if view then view:HighlightItem(anchor, host) end
    if view and anchor.scrollTooltip and view:DeferScrollTooltip(host, ShowTooltip) then return end
    if not tooltip then return end
    tooltip:SetOwner(host, view and view:GetItemTooltipAnchor(anchor) or "ANCHOR_LEFT")
    local title = QuestTooltipTitle(host.questID)
    if host.itemMode == "quest" and tooltip.SetQuestLogSpecialItem then
        local index = ReadClickIndex(host)
        if not index then tooltip:Hide(); return end
        tooltip:SetQuestLogSpecialItem(index)
    elseif host.itemID then
        tooltip:SetHyperlink(host.itemLink or ("item:" .. host.itemID))
    else
        tooltip:SetText(title)
    end
    tooltip:AddDoubleLine(P:T("item.quest", "Quest"), title)
    tooltip:Show()
    Items.tooltipHost, Items.tooltipTitle, Items.tooltipCharges = host, title, host.itemCharges
end

function Items:RefreshTooltip()
    local host, tooltip = self.tooltipHost, _G.GameTooltip
    if host and tooltip and tooltip:IsOwned(host) and tooltip:IsShown()
        and (host.itemCharges ~= self.tooltipCharges or QuestTooltipTitle(host.questID) ~= self.tooltipTitle) then
        ShowTooltip(host)
    end
end

local function Rect(frame, uiScale)
    if not frame or not frame:IsVisible() then return end
    local alpha = frame:GetEffectiveAlpha()
    if not IsNumber(alpha) or alpha <= 0 then return end
    local left, bottom, width, height = frame:GetRect()
    if not (IsNumber(left) and IsNumber(bottom) and IsNumber(width) and IsNumber(height))
        or width <= 0 or height <= 0 then return end
    local scale = frame:GetEffectiveScale()
    if not IsNumber(scale) or scale <= 0 then return end
    scale = scale / uiScale
    return left * scale, bottom * scale, width * scale, height * scale, scale
end

function Items:HasCombatRail()
    local group = self.combatRail
    return group.activeCount > 0 and not group.clipped
end

function Items:GetCombatRailPoint(rail)
    local root = _G.UIParent
    local scale = root:GetEffectiveScale()
    if not IsNumber(scale) or scale <= 0 then return end
    local rootLeft, rootBottom = Rect(root, scale)
    local left, bottom, _, height, ratio = Rect(rail, scale)
    if rootLeft and left then
        return (left - rootLeft) / ratio, (bottom + height - rootBottom) / ratio
    end
end

local function ClearBinding(host)
    if host:IsShown() then host:Hide() end
    HideTooltip(host)
    if host.questID and not host:SetActions(EMPTY_ACTIONS) then return false end
    host.questID, host.itemID, host.itemLink = nil, nil, nil
    host.itemIcon, host.itemMode = nil, nil
    host.visualAnchor = nil
    return true
end

local function IsCarriedUseItem(itemID, item)
    local api = _G.C_Item
    if not (api and api.GetItemCount and api.IsEquippableItem and api.GetItemSpell) then return false end
    local count = api.GetItemCount(itemID, false, false, false, false)
    if item then item.carriedCount = IsNumber(count) and count or false end
    if not IsID(count) then return false end
    local equippable = api.IsEquippableItem(itemID)
    if IsSecret(equippable) or equippable ~= false then return false end
    local _, spellID = api.GetItemSpell(itemID)
    return IsID(spellID)
end

local function NativeItemClick()
    local mixin = _G.QuestObjectiveItemButtonMixin
    return mixin and mixin.OnClick
end

local function ItemMode(questID, item)
    if IsSecret(item) or type(item) ~= "table" or not IsID(questID) then return end
    local link, icon = item.link, item.icon
    if IsSecret(link) or IsSecret(icon) or IsSecret(item.id) then return end
    if not IsID(icon) and (type(icon) ~= "string" or icon == "") then return end
    if link ~= nil and type(link) ~= "string" then return end
    if IsID(item.id) and link then
        local linkID = link:match("|Hitem:(%d+)") or link:match("^item:(%d+)")
        if tonumber(linkID) ~= item.id then return end
    end

    if IsID(item.id) then
        -- Reuse the binding check for bag comparisons, never for click validation.
        local ok, carried = pcall(IsCarriedUseItem, item.id, item)
        if not ok then item.carriedCount = false end
        if ok and carried == true then return item.fromBags and "bag" or "item" end
    end
    if not item.fromBags and type(NativeItemClick()) == "function" and IsID(item.index) then return "quest" end
end

function ReadClickIndex(host)
    local questLog = _G.C_QuestLog
    local ok, index = pcall(function()
        local id = host.questID
        if not id then return end
        local failed = questLog.IsFailed(id)
        if IsSecret(failed) or failed ~= false then return end
        local ready = questLog.ReadyForTurnIn(id)
        if IsSecret(ready) or (ready ~= nil and type(ready) ~= "boolean") then return end
        local index = questLog.GetLogIndexForQuestID(id)
        if not IsID(index) then return end
        local currentID = questLog.GetQuestIDForLogIndex(index)
        if IsSecret(currentID) or currentID ~= id then return end
        if host.itemMode == "bag" then
            if not ready and IsCarriedUseItem(host.itemID) then return index end
            return
        end
        local link, icon, _, showWhenComplete = _G.GetQuestLogSpecialItemInfo(index)
        if IsSecret(link) then return end
        if ready and (IsSecret(showWhenComplete) or showWhenComplete ~= true) then return end
        if host.itemID then
            if type(link) == "string"
                and tonumber(link:match("|Hitem:(%d+)") or link:match("^item:(%d+)")) == host.itemID then return index end
        elseif not IsSecret(icon) and link == host.itemLink and icon == host.itemIcon then
            return index
        end
    end)
    if ok then return index end
end

local function RejectClick(host)
    ClearBinding(host)
    P:RequestRefresh()
end

local function ValidateClick(host)
    if not InCombat() and not ReadClickIndex(host) then RejectClick(host) end
end

local function ClickQuestItem(host, button)
    if InCombat() or not host:IsVisible() then return end
    local index = ReadClickIndex(host)
    local click = NativeItemClick()
    if not index or type(click) ~= "function" then RejectClick(host); return end
    -- The native handler resolves this quest's special-use action from the
    -- current log index. Run it only within this host's hardware click.
    host:SetAttribute("questLogIndex", index)
    local ok
    if Security then
        ok = Security.SafeCall("YQuestTracker.SpecialItemClick", click, host, button)
    else
        ok = pcall(click, host, button)
    end
    host:SetAttribute("questLogIndex", nil)
    if not ok then P:Notify(P:T("item.unavailable")) end
end

local function RefreshCooldown(host)
    if not host.cooldown then return end
    local start, duration, enabled
    if host.itemMode == "quest" then
        local query = _G.GetQuestLogSpecialItemCooldown
        local index = type(query) == "function" and ReadClickIndex(host)
        if index then
            local ok, from, length, state = pcall(query, index)
            if ok and not IsSecret(state) then
                start, duration, enabled = from, length, state == 1 or state == true
            end
        end
    else
        local api = YUI.API and YUI.API.Item
        if api and api.GetCooldown and host.itemID then
            local ok, cooldown = pcall(api.GetCooldown, host.itemID)
            if ok and not IsSecret(cooldown) and type(cooldown) == "table" and not IsSecret(cooldown.isEnabled) then
                start, duration, enabled = cooldown.startTime, cooldown.duration, cooldown.isEnabled
            end
        end
    end
    if enabled and IsNumber(start) and IsNumber(duration) and duration > 0 then
        host.cooldown:SetCooldown(start, duration)
    else
        host.cooldown:SetCooldown(0, 0)
    end
end

function Items:RefreshCooldowns()
    if InCombat() then return end
    for index = 1, self.activeCount do RefreshCooldown(self.pool[index]) end
    local group = self.combatRail
    for index = 1, group.activeCount do RefreshCooldown(group.pool[index]) end
end

local function EnsureLayer(group, gui, keepInCombat)
    if group.layer then return group.layer end
    if not (_G.RegisterStateDriver and _G.UnregisterStateDriver and _G.SecureHandlerWrapScript
        and gui and gui.Secure and gui.Secure.CreateActionHost) then return end
    local layer = CreateFrame("Frame", nil, _G.UIParent, "SecureHandlerStateTemplate")
    if keepInCombat then
        -- Clip the whole rail offscreen when the view is withdrawn in combat.
        -- Clipping changes neither the protected geometry nor the bindings.
        layer:SetPoint("TOPRIGHT", _G.UIParent, "BOTTOMLEFT", -1, -1)
        layer:SetSize(1, 1)
    else
        layer:SetAllPoints(_G.UIParent)
    end
    layer:Hide()
    group.layer = layer
    return layer
end

local function EnsureHost(group, index, gui, layer, keepInCombat)
    local host = group.pool[index]
    if host then return host end
    host = gui.Secure:CreateActionHost(layer, {
        useOnKeyDown = false, clicks = "LeftButtonUp", compatActionClicks = false,
        actionKeyOrder = { "left" }, actionAttrs = { "type", "item" },
        onEnter = ShowTooltip, onLeave = OnLeave,
    })
    if not host then return end
    host:Hide()
    host:ClearAllPoints()
    host:SetScript("OnHide", HideTooltip)
    if not keepInCombat then
        -- Refuse clicks before the visibility driver has hidden this layer.
        _G.SecureHandlerWrapScript(host, "OnClick", layer, [[
            if SecureCmdOptionParse("[combat] combat") then return false end
        ]])
    end
    if type(_G.GetQuestLogSpecialItemCooldown) == "function" or (YUI.API and YUI.API.Item and YUI.API.Item.GetCooldown) then
        host.cooldown = CreateFrame("Cooldown", nil, host, "CooldownFrameTemplate")
        host.cooldown:SetAllPoints(host)
        host.cooldown:EnableMouse(false)
        host.cooldown:SetDrawEdge(false)
        host.cooldown:SetSwipeTexture(gui:GetIconCooldownTexture(P.ItemAppearance.shape, P.ItemAppearance.border))
    end
    host.charges = gui:CreateText(host, "", "font.size.sm")
    host.charges:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -3, 2)
    group.pool[index] = host
    return host
end

local function Bind(host, questID, item, mode)
    if questID ~= host.questID or item.id ~= host.itemID or item.link ~= host.itemLink
        or item.icon ~= host.itemIcon or mode ~= host.itemMode then
        if not ClearBinding(host) then return false end
        local action = mode == "quest" and { kind = "custom", onClick = ClickQuestItem }
            or { kind = "item", item = "item:" .. item.id, beforeClick = ValidateClick }
        if not host:SetActions({ left = action }) then return false end
        host.questID, host.itemID, host.itemLink = questID, item.id, item.link
        host.itemIcon, host.itemMode = item.icon, mode
        RefreshCooldown(host)
    end
    local charges = IsID(item.charges) and item.charges > 1 and item.charges or ""
    if host.itemCharges ~= charges then
        host.charges:SetText(charges)
        host.itemCharges = charges
    end
    return true
end

local function Place(host, anchor, layer, left, bottom, width, height, keepInCombat)
    local moved = host.left ~= left or host.bottom ~= bottom or host.width ~= width or host.height ~= height
    if moved or host.visualAnchor ~= anchor then
        HideTooltip(host)
        host.visualAnchor = anchor
    end
    if moved then
        host:ClearAllPoints()
        if keepInCombat then
            host:SetPoint("BOTTOMLEFT", layer, "TOPRIGHT", left + 1, bottom + 1)
        else
            host:SetPoint("BOTTOMLEFT", layer, "BOTTOMLEFT", left, bottom)
        end
        host:SetSize(width, height)
        host.left, host.bottom, host.width, host.height = left, bottom, width, height
    end
    local strata, level = anchor:GetFrameStrata(), anchor:GetFrameLevel() + 1
    if host.strata ~= strata then
        host:SetFrameStrata(strata)
        host.strata = strata
    end
    if host.level ~= level then
        host:SetFrameLevel(level)
        host.level = level
    end
    if not host:IsShown() then host:Show() end
end

local function FinishGroup(group, count)
    for index = count + 1, group.activeCount do ClearBinding(group.pool[index]) end
    group.activeCount = count
    local layer = group.layer
    if not layer then return end
    if count == 0 then
        if layer:IsShown() then layer:Hide() end
    else
        if group.clipped then
            layer:SetClipsChildren(false)
            group.clipped = nil
        end
        if not layer:IsShown() then layer:Show() end
    end
end

-- The view supplies fresh geometry after scroll/layout.
function Items:Sync(slots, viewport, rail)
    if InCombat() then return false, "combat" end
    local combatRail = self.combatRail
    if not slots or #slots == 0 then
        FinishGroup(self, 0)
        FinishGroup(combatRail, 0)
        return true
    end

    local gui, root = YUI.GUI2, _G.UIParent
    local uiScale = root:GetEffectiveScale()
    if not IsNumber(uiScale) or uiScale <= 0 then
        FinishGroup(self, 0)
        FinishGroup(combatRail, 0)
        return false, "unavailable"
    end
    local rootLeft, rootBottom = Rect(root, uiScale)
    local currentViewport, viewLeft, viewBottom, viewWidth, viewHeight
    local count, railCount, unavailable = 0, 0, false
    for _, slot in ipairs(slots) do
        local anchor = slot.anchor
        local targetViewport = slot.viewport or viewport
        if targetViewport ~= currentViewport then
            currentViewport = targetViewport
            viewLeft, viewBottom, viewWidth, viewHeight = Rect(targetViewport, uiScale)
        end
        local left, bottom, width, height = Rect(anchor, uiScale)
        if left and (not slot.clipped or (viewLeft and left >= viewLeft and bottom >= viewBottom
            and left + width <= viewLeft + viewWidth and bottom + height <= viewBottom + viewHeight)) then
            local item = slot.item
            local mode = ItemMode(slot.questID, item)
            local keepInCombat = rail ~= nil and targetViewport == rail and mode ~= "quest"
            local group = keepInCombat and combatRail or self
            local index = (keepInCombat and railCount or count) + 1
            local layer = rootLeft and mode and EnsureLayer(group, gui, keepInCombat)
            local host = layer and EnsureHost(group, index, gui, layer, keepInCombat)
            if host and Bind(host, slot.questID, item, mode) then
                Place(host, anchor, layer, left - rootLeft, bottom - rootBottom, width, height, keepInCombat)
                if keepInCombat then railCount = index else count = index end
            else
                unavailable = true
            end
        end
    end
    if count > 0 and not self.driverRegistered then
        -- A missing noncombat branch keeps the layer hidden until Sync.
        _G.RegisterStateDriver(self.layer, "visibility", "[combat] hide")
        self.driverRegistered = true
    end
    FinishGroup(self, count)
    FinishGroup(combatRail, railCount)
    if unavailable then return false, "unavailable" end
    return true
end

function Items:Stop()
    local group = self.combatRail
    if InCombat() then
        if group.activeCount > 0 and not group.clipped then
            group.layer:SetClipsChildren(true)
            group.clipped = true
            for index = 1, group.activeCount do HideTooltip(group.pool[index]) end
        end
        return false, "combat"
    end
    FinishGroup(self, 0)
    FinishGroup(group, 0)
    if self.driverRegistered then
        _G.UnregisterStateDriver(self.layer, "visibility")
        self.driverRegistered = nil
    end
    return true
end

function Items:OnCombatStarted()
    local host = self.tooltipHost
    if host then HideTooltip(host) end
end

function Items:OnCombatEnded()
    -- Only the next view Sync may publish actions using current slots.
    return self:Stop()
end
