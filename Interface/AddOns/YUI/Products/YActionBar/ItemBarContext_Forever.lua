local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.id == "forever" and YAB.Client.itemBars) then return end

local Rules = YAB.ItemBarTrinkets
local GUI = YUI.GUI2
local Context = { labels = {}, worn = {}, targetKinds = {}, reminders = 0, updates = 0 }
YAB.ItemBarContext = Context

local EMPTY = {}
local confirmedColor, estimatedColor
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t "
local TARGET_COOLDOWN, TARGET_LIFETIME = 12, 6
local ZONE_COOLDOWN, ZONE_LIFETIME = 15, 4
local TERRAIN_SETTLE, AURA_DELAY = 5, .25
local TRACK_HEIGHT = 3
local Wake

-- Zone debounce must not discard a pending target or reset its countdown.
-- Schedule only the earlier deadline, even while both are active.
local function Arm()
    if Context.waking then return end
    local due = Context.deadline
    if Context.zoneDue and (not due or Context.zoneDue < due) then due = Context.zoneDue end
    if Context.proofDue and (not due or Context.proofDue < due) then due = Context.proofDue end
    if Context.armed == due then return end
    if Context.timer then Context.timer:Cancel() end
    Context.armed, Context.timer = due, nil
    if due then
        local delay = math.max(0, due - GetTime())
        Context.timer = C_Timer.NewTimer(delay, Wake)
    end
end

function Context:Dismiss()
    self.deadline, self.pendingTarget, self.pendingZone = nil, nil, nil
    if self.notice and self.notice:IsShown() then self.notice:Hide() end
    Arm()
end

local function ApplyLabelSize(text, size)
    if text.itemBarFontSize == size then return end
    local font = text:GetFont()
    GUI:ApplyFontAppearance(text, { font = font, size = size, outline = "outlineShadow" })
    text.itemBarFontSize = size
end

local function CreateLabel(parent, color, align, size)
    local text = GUI:CreateText(parent, "", "font.size.sm", color, align)
    ApplyLabelSize(text, size or select(2, text:GetFont()))
    text:SetWordWrap(false)
    return text
end

-- Reserve both conditions and a check before the menu opens. Set names are
-- independent of trinket IDs, even if their numeric identifiers coincide.
function Context:Measure(panel, descriptor, sets, size)
    -- Descriptors are replaced on equipment/layout changes. The two slots
    -- share one candidates list, and changing pages needs no font measurements.
    if descriptor.labelSize == size then return descriptor.labelWidth, descriptor.labelHeight, descriptor.labelWidths end
    local width, height = 0, 0
    local widths
    local text = panel.itemBarMeasure
    if text then ApplyLabelSize(text, size) end
    for _, choice in ipairs(descriptor.options) do
        local rule = not sets and Rules:Get(choice.id)
        local name = sets and choice.name or rule and Rules:Label(rule)
        if name and name ~= "" then
            if not text then
                text = CreateLabel(panel, "color.text.primary", "RIGHT", size)
                text:Hide()
                panel.itemBarMeasure = text
            end
            text:SetText(CHECK .. name)
            local span = math.ceil(text:GetStringWidth()) + 7
            widths = widths or {}
            widths[choice] = span
            width = math.max(width, span)
            height = math.max(height, math.ceil(text:GetStringHeight()), size)
        end
    end
    if sets then width = math.min(width, size * 12 + 7) end
    descriptor.labelSize, descriptor.labelWidth, descriptor.labelHeight = size, width, height
    descriptor.labelWidths = widths
    return width, height, widths
end

local function PaintRim(view)
    if not confirmedColor then
        confirmedColor = { GUI:GetColor("color.tooltip.success") }
        estimatedColor = { GUI:GetColor("color.tooltip.heading") }
    end
    local family = GUI:GetIconBorderFamily(view.rimShape, "medium")
    local strokes = family and GUI.IconAppearanceBorderTextures[family]
    GUI:PaintIconStateTexture(view.rim, view.rimShape, view.estimated and estimatedColor or confirmedColor, strokes and strokes[2])
end

local function SetMatched(view, matched, estimated)
    if view.estimated ~= estimated then
        view.estimated = estimated
        PaintRim(view)
    end
    view.rim:SetShown(matched)
    if view.tint then view.tint:SetShown(matched and not estimated) end
end

local function Match(rule)
    local match, both = Rules:Match(rule, Context.zone, Context.target)
    if not match and rule.target and Context.guessedTarget then
        local guess = Rules:Match(rule, nil, Context.guessedTarget) or Rules:Match(rule, nil, Context.otherGuess)
        if guess then return guess, nil, true end
    end
    return match, both
end

local function Repaint(view, rule)
    local match, both, estimated = Match(rule)
    if view.rule == rule and view.match == match and view.both == both and view.estimated == estimated then return end
    view.rule, view.match, view.both = rule, match, both
    if view.text then
        local prefix = estimated and "|cffffd100? |r" or match and CHECK or ""
        view.text:SetText(prefix .. Rules:Label(rule, match, both, estimated))
        view.text:Show()
    end
    SetMatched(view, match ~= nil, estimated)
    Context.updates = Context.updates + 1
end

function Context:AddEstimate(tip, id)
    if not self.guessedTarget or not self.record then return end
    local rule = Rules:Get(id)
    if not rule then return end
    local match, _, estimated = Match(rule)
    if estimated then
        local strings = YUI.Locale:Get("YActionBar")
        local r, g, b = GUI:GetColor("color.tooltip.heading")
        tip:AddLine(string.format(strings["item_bars.trinket.estimated"], strings["item_bars.trinket.tag." .. match]),
            r, g, b, true)
    end
end

function Context:ClearLabel(button)
    local view = self.labels[button]
    if view and view.width then
        button:SetHitRectInsets(0, 0, 0, 0)
        view.width, view.padding, view.height = nil, nil, nil
        view.rule, view.match = nil, nil
        view.plate:Hide()
        view.text:Hide()
        SetMatched(view, false)
    end
end

local function BindRim(view, button, skin)
    local visual = YAB.Visuals.buttons and YAB.Visuals.buttons[button]
    local icon = visual and visual.icon or button
    local shape = visual and visual.runtimeSkin or skin or "square"
    if view.rimAnchor ~= icon then
        view.rim:ClearAllPoints()
        view.rim:SetAllPoints(icon)
        view.rimAnchor = icon
    end
    if view.rimShape ~= shape then
        view.rimShape = shape
        PaintRim(view)
    end
end

function Context:Bind(button, entry, metrics, skin)
    local sets, size, padding = metrics.sets, metrics.fontSize, metrics.pad
    local span = entry and metrics.widths and metrics.widths[entry]
    local width, height = math.min(span or 0, metrics.rail), metrics.labelHeight
    local rule = not sets and entry and Rules:Get(entry.id)
    local name = sets and entry and entry.name
    if width <= 0 or not rule and (not name or name == "") then self:ClearLabel(button); return end
    local view = self.labels[button]
    if not view then
        local plate = GUI:CreateSolidRoundedSurface(button, {
            surface = "color.surface.popup", radiusKey = "layout.radius.badge", mouse = false,
        })
        plate:SetPoint("RIGHT", button, "LEFT", -1, 0)
        plate:SetAlpha(.92)
        local tint = GUI:CreateTexture(plate, "color.state.success", "BORDER")
        tint:SetPoint("TOPLEFT", plate, "TOPLEFT", 1, -1)
        tint:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -1, 1)
        tint:SetAlpha(.12)
        local label = CreateLabel(plate, "color.text.primary", "CENTER", size)
        label:SetPoint("CENTER", plate, "CENTER", 0, 0)
        local rim = GUI:CreateTexture(button, { layer = "OVERLAY", subLevel = 7 })
        view = { text = label, rim = rim, plate = plate, tint = tint }
        self.labels[button] = view
    else
        ApplyLabelSize(view.text, size)
    end
    BindRim(view, button, skin)
    -- Only the out-of-combat layout path writes hit rectangles. Use the
    -- same secure choice for the label so both hover and click stay native.
    local gap = (metrics.row - height) * .5
    if view.width ~= width or view.padding ~= padding or view.height ~= height or view.gap ~= gap then
        button:SetHitRectInsets(-width, 0, -padding, -padding)
        view.plate:SetSize(width - 1, height)
        view.text:SetWidth(width - 5)
        -- The native hit rectangle is as tall as the icon. Keep the two
        -- transparent strips beside a tall icon inert, without proxy clicks.
        if gap > 0 then
            if not view.above then
                view.above = GUI:CreateFrame(view.plate, { mouse = true })
                view.below = GUI:CreateFrame(view.plate, { mouse = true })
                view.above:SetPoint("BOTTOMRIGHT", view.plate, "TOPRIGHT", 1, 0)
                view.below:SetPoint("TOPRIGHT", view.plate, "BOTTOMRIGHT", 1, 0)
            end
            view.above:SetSize(width, gap)
            view.below:SetSize(width, gap)
        end
        if view.above then
            view.above:SetShown(gap > 0)
            view.below:SetShown(gap > 0)
        end
        view.width, view.padding, view.height, view.gap = width, padding, height, gap
    end
    if not view.plate:IsShown() then view.plate:Show() end
    if sets then
        view.rule, view.match = nil, nil
        local equipped = entry.isEquipped == true
        view.text:SetText(equipped and CHECK .. "|cffb6ff90" .. name .. "|r" or name)
        view.text:Show()
        SetMatched(view, equipped)
    else
        Repaint(view, rule)
    end
end

local function IsAvailable(record)
    return record and record.enabled and not record.editing and not YAB.BarManager.bindPresentationActive
        and not YAB.Adapter:InCombat() and not YAB.ItemBars.pendingStop
end

local function NoticeHidden(notice)
    notice.nextZone = nil
    if notice.progressAnimation then
        notice.progressAnimation:Stop()
        notice.progressAnimation = nil
    end
    if notice:IsShown() then notice:Hide() end
    Context.deadline = nil
    Arm()
end

local function ReminderSize(record)
    local rules = YAB.SpecialBars
    local size = rules:NormalizeItemFlyoutSize("itemReminderFontSize", record.config.itemReminderFontSize)
    return size > 0 and size or rules.itemFlyoutLimits.itemReminderFontSize.default
end

local function CreateNotice(holder, size)
    local notice = GUI:CreatePanel(holder, {
        surface = "color.surface.popup", border = "color.popup.border", radiusKey = "layout.radius.badge",
    })
    notice:Hide()
    notice:SetFrameStrata("DIALOG")
    notice:EnableMouse(false)
    notice:SetClampedToScreen(true)
    notice.title = CreateLabel(notice, "color.tooltip.heading", "LEFT", size)
    notice.benefit = CreateLabel(notice, "color.tooltip.success", "LEFT", size)
    notice.track = GUI:CreateTexture(notice, "color.control.hover", "BACKGROUND")
    notice.progress = GUI:CreateTexture(notice, "color.accent.primary", "ARTWORK")
    notice.track:SetPoint("BOTTOMLEFT", notice, "BOTTOMLEFT", 0, 0)
    notice.progress:SetPoint("BOTTOMLEFT", notice, "BOTTOMLEFT", 0, 0)
    notice.progress:SetHeight(TRACK_HEIGHT)
    if GUI.AddCornerLayer then
        GUI:AddCornerLayer(notice, notice.track)
        GUI:AddCornerLayer(notice, notice.progress)
    end
    notice.tween = {
        owner = notice, target = notice.progress, key = "notice-progress",
        from = 1, to = 0, easing = "linear",
        onUpdate = function(fraction)
            notice.fraction = fraction
            notice.progress:SetWidth(math.max(.01, notice.barWidth * fraction))
        end,
    }
    notice:HookScript("OnHide", NoticeHidden)
    return notice
end

local function LayoutNotice(notice, holder, size)
    local top = holder:GetTop()
    if not top then return end
    ApplyLabelSize(notice.title, size)
    ApplyLabelSize(notice.benefit, size)
    local iconSize = math.max(16, size + 3)
    notice.title:SetText(GUI.Tooltip:IconText(notice.itemName, notice.itemIcon, iconSize))
    local scale = UIParent:GetEffectiveScale() / holder:GetEffectiveScale()
    local limit = math.floor(UIParent:GetWidth() * scale) - 8
    notice.title:SetWidth(0)
    notice.benefit:SetWidth(0)
    local nameWidth, effectWidth = math.ceil(notice.title:GetStringWidth()), math.ceil(notice.benefit:GetStringWidth())
    local lineHeight = math.ceil(math.max(iconSize, notice.title:GetStringHeight(), notice.benefit:GetStringHeight()))
    local height = lineHeight + 8 + TRACK_HEIGHT
    notice.barWidth = nameWidth + effectWidth + 19
    local stacked = notice.barWidth > limit
    if stacked then
        notice.barWidth = math.min(limit, math.max(nameWidth, effectWidth) + 12)
        if nameWidth > limit - 12 then notice.title:SetWidth(limit - 12) end
        if effectWidth > limit - 12 then notice.benefit:SetWidth(limit - 12) end
        height = height + lineHeight + 2
    end
    if notice.stacked ~= stacked then
        notice.title:ClearAllPoints()
        notice.benefit:ClearAllPoints()
        if stacked then
            notice.title:SetPoint("TOPLEFT", notice, "TOPLEFT", 6, -4)
            notice.benefit:SetPoint("TOPLEFT", notice.title, "BOTTOMLEFT", 0, -2)
        else
            notice.title:SetPoint("LEFT", notice, "LEFT", 6, TRACK_HEIGHT * .5)
            notice.benefit:SetPoint("LEFT", notice.title, "RIGHT", 7, 0)
        end
        notice.stacked = stacked
    end
    notice:SetSize(notice.barWidth, height)
    notice.track:SetSize(notice.barWidth, TRACK_HEIGHT)
    notice.progress:SetWidth(math.max(.01, notice.barWidth * notice.fraction))
    notice:ClearAllPoints()
    local above = top + height + 5 <= UIParent:GetHeight() * scale
    notice:SetPoint(above and "BOTTOMRIGHT" or "TOPRIGHT", holder, above and "TOPRIGHT" or "BOTTOMRIGHT", 0, above and 5 or -5)
    return true
end

function Context:RefreshNoticeSize()
    local notice = self.notice
    if not (notice and notice:IsShown() and IsAvailable(self.record)) then return end
    local size = ReminderSize(self.record)
    if notice.title.itemBarFontSize ~= size then LayoutNotice(notice, self.record.holder, size) end
end

local function RefreshMenu(menu, zoneChanged, targetChanged)
    if not menu or not menu.panel:IsVisible() then return end
    for _, button in ipairs(menu.choices) do
        local view = Context.labels[button]
        local rule = view and view.rule
        if rule and (rule.target and targetChanged or not rule.target and zoneChanged) then
            Repaint(view, rule)
        end
    end
end

-- Allocate only during equipment sync. Target changes never alter anchors,
-- hit regions, menu descriptors or secure actions.
local function BindWorn(slot, record, rule)
    local view = Context.worn[slot]
    if not rule then
        if view and view.rule then
            view.rule, view.match = nil, nil
            view.rim:Hide()
        end
        return
    end
    local button = record.primary[slot]
    if not view or view.button ~= button then
        if view then view.rim:Hide() end
        view = { button = button, rim = GUI:CreateTexture(button, { layer = "OVERLAY", subLevel = 7 }) }
        Context.worn[slot] = view
    end
    BindRim(view, button, record.configSnapshot.skin)
    Repaint(view, rule)
end

local function RefreshWorn(zoneChanged, targetChanged)
    for slot = 1, 2 do
        local view = Context.worn[slot]
        local rule = view and view.rule
        if rule and (rule.target and targetChanged or not rule.target and zoneChanged) then
            Repaint(view, rule)
        end
    end
end

local function SetRaid(world)
    if Context.world == world then return end
    Context.world, Context.wipe = world, nil
    YAB.BarManager:SyncItemBarEvents()
end

function Context:OnEncounterEnd(id, success)
    self.wipe = nil
    if not YUI.API.Security.IsSecretValue(id) and type(id) == "number"
        and not YUI.API.Security.IsSecretValue(success) and success == 0 then self.wipe = id end
    if IsAvailable(self.record) then self:OnEvent("ZONE_CHANGED") end
end

-- Evidence belongs to this visit only. In particular two rooms of a raid
-- can have the same base flags. Never carry an observed bonus across them.
local function BeginVisit(area, room)
    -- Pausing for combat or editing does not make a buff from the same
    -- verified room stale. A different or unknown room needs a fresh instance.
    if not area or Context.area ~= area or Context.room ~= room then
        Context.oldAura1, Context.oldAura2 = Context.aura1, Context.aura2
    end
    Context.flag1, Context.flag2 = nil, nil
    Context.proven = nil
    Context.stableAt = GetTime() + TERRAIN_SETTLE
    Context.watchBuffs = Context.probe1 or Context.probe2
    Context.proofDue = Context.watchBuffs and Context.stableAt
end

local function CurrentTerrain()
    if not Context.proven then return Context.baseZone end
    return bit.bor(Context.baseZone or 0, Context.proven)
end

-- A brief visit may end before the delayed check. Record the public
-- instance of an already mapped bonus now, without adding any new flags.
local function RememberMappedAura(rule, base, previous)
    if not rule or not base or not Rules:Match(rule, base) then return previous end
    local _, id = Rules:ReadTerrainBuff(rule)
    return id or previous
end

local function SampleTerrain(moved)
    local base, area, room, roomID, world = Rules:ReadZone()
    SetRaid(world)
    Context.roomID = roomID
    if not moved and Context.stableAt and not Context.baseZone and base then
        -- Map readiness can lag behind the equipment aura on world entry.
        Context.baseZone, Context.area, Context.room = base, area, room
    elseif not Context.stableAt or Context.baseZone ~= base or Context.area ~= area
        or Context.room ~= room or (moved and not area) then
        BeginVisit(area, room)
        Context.baseZone, Context.area, Context.room = base, area, room
        if Context.watchBuffs and not YAB.ItemBars.equipmentDirty and IsAvailable(Context.record) then
            Context.aura1 = RememberMappedAura(Context.probe1, base, Context.aura1)
            Context.aura2 = RememberMappedAura(Context.probe2, base, Context.aura2)
        end
    end
    return CurrentTerrain()
end

local function SampleTarget()
    local target, guess, other
    if Context.hasTarget then
        target, guess, other = Rules:ReadTarget(Context.world, Context.roomID, Context.wipe)
    end
    local changed = guess ~= Context.guessedTarget or other ~= Context.otherGuess
    Context.guessedTarget, Context.otherGuess = guess, other
    return target, changed
end

function Context:OpenTrinkets(menu)
    if not self.record then return end
    -- Opening cancels the pending notice. The target may have died since
    -- PLAYER_TARGET_CHANGED, before the notice got to recheck it.
    -- A room name can settle after the last zone event or world entry.
    if IsAvailable(self.record) then
        self.zone = SampleTerrain(self.zoneDue)
        self.target = SampleTarget()
        RefreshWorn(true, true)
        Arm()
    end
    RefreshMenu(menu, true, true)
end

local function RefreshVisible(zoneChanged, targetChanged)
    local record = Context.record
    RefreshWorn(zoneChanged, targetChanged)
    for slot = 1, 2 do
        RefreshMenu(record.menus[record.primary[slot]], zoneChanged, targetChanged)
    end
end

local function Eligible(entry, firstID, secondID)
    return entry.usable and not entry.locked and firstID ~= entry.id and secondID ~= entry.id
end

local function EquippedIDs()
    local equipped = YAB.ItemBars.equipment.trinkets
    return equipped[1] and equipped[1].id, equipped[2] and equipped[2].id
end

local function EquippedProbe(equipment, slot)
    if equipment.trinketReadable and equipment.trinketReadable[slot] == false then return end
    local item = equipment.trinkets[slot]
    local rule = item and Rules:Get(item.id)
    if rule and rule.terrainAura then return rule end
end

-- Coalesce UNIT_AURA bursts into the existing wake-up. Retain the ability
-- to withdraw a provisional addition when the equipment aura leaves.
function Context:OnAura(update)
    if not self.watchBuffs or self.proofDue or not IsAvailable(self.record)
        or not Rules:BuffChanged(update, self) then return end
    self.proofDue = math.max(self.stableAt, GetTime() + AURA_DELAY)
    Arm()
end

local function RemindersAllowed(record)
    return record.config.itemReminderRaidOnly ~= true or YAB.ItemBars.inRaidInstance == true
end

local function ShowNotice(allowTarget, allowZone)
    local record = Context.record
    if not IsAvailable(record) or not RemindersAllowed(record) then return end
    -- A second zone event may arrive just before a pending notice or a
    -- target-to-terrain handoff. Never spend the cooldown on the old zone.
    if allowZone and Context.zoneDue then
        Context.pendingTarget, Context.pendingZone = allowTarget, allowZone
        Context.deadline = Context.zoneDue
        return
    end
    -- The target can die during debounce without PLAYER_TARGET_CHANGED.
    local current, changed = SampleTarget()
    if Context.target ~= current or changed then
        Context.target = current
        RefreshVisible(false, true)
    end
    if not record.holder:IsVisible() or YAB.ItemBars.tooltip
        or record.holder:GetEffectiveAlpha() < .1 then return end
    for _, bar in pairs(YAB.ItemBars.records) do
        for _, menu in pairs(bar.menus) do
            if menu.panel:IsVisible() then return end
        end
    end
    local first, benefit, count, hasTerrain = nil, nil, 0, false
    local firstID, secondID = EquippedIDs()
    local seen = {}
    for _, entry in ipairs(Context.options) do
        local id = entry.id
        local rule = Rules:Get(id)
        if rule and not seen[id] and Eligible(entry, firstID, secondID)
            and (rule.target and allowTarget or not rule.target and allowZone) then
            local match = Rules:Match(rule, Context.zone, Context.target)
            local effect = match and Rules:Benefit(rule, match)
            if effect then
                seen[id] = true
                count = count + 1
                if not rule.target then hasTerrain = true end
                if not first or rule.target and not Rules:Get(first.id).target then
                    first, benefit = entry, effect
                end
            end
        end
    end
    if not first then return end
    local now = GetTime()
    local targeted = Rules:Get(first.id).target
    local duration = targeted and TARGET_LIFETIME or ZONE_LIFETIME
    local holder = record.holder
    local size = ReminderSize(record)
    local notice = Context.notice or CreateNotice(holder, size)
    Context.notice = notice
    notice.itemID, notice.targeted, notice.fraction = first.id, targeted, 1
    notice.match = Rules:Match(Rules:Get(first.id), Context.zone, Context.target)
    notice.nextZone = targeted and hasTerrain or nil
    notice.itemName, notice.itemIcon = first.name or tostring(first.id), first.icon
    if count > 1 then
        local strings = YUI.Locale:Get("YActionBar")
        benefit = benefit .. "  " .. string.format(strings["item_bars.hint.others"], count - 1)
    end
    notice.benefit:SetText(benefit)
    if not LayoutNotice(notice, holder, size) then return end
    notice:Show()
    if YUI.Animation then
        notice.tween.duration = duration
        notice.progressAnimation = YUI.Animation:Tween(notice.tween)
    end
    Context[targeted and "lastTarget" or "lastZone"] = now
    Context.reminders = Context.reminders + 1
    Context.deadline = now + duration
end

local function StillCarried(id)
    local firstID, secondID = EquippedIDs()
    for _, entry in ipairs(Context.options) do
        if entry.id == id and Eligible(entry, firstID, secondID) then return true end
    end
    return false
end

local function Refresh(zone, force, retarget)
    local target, guessChanged = SampleTarget()
    local allowed = RemindersAllowed(Context.record)
    force = force or Context.reminderAllowed ~= allowed
    Context.reminderAllowed = allowed
    local zoneChanged, targetChanged = Context.zone ~= zone, Context.target ~= target or guessChanged
    if not force and not zoneChanged and not targetChanged and not (retarget and target) then return end
    local now = GetTime()
    local tryTarget = target and Context.targetKinds[target] and (force or targetChanged or retarget)
        and (not Context.lastTarget or now - Context.lastTarget >= TARGET_COOLDOWN)
    local tryZone = zone and (force or zoneChanged)
        and (not Context.lastZone or now - Context.lastZone >= ZONE_COOLDOWN)
    if not force and not zoneChanged and not targetChanged and not tryTarget then return end
    Context.zone, Context.target = zone, target
    if force or zoneChanged or targetChanged then RefreshVisible(force or zoneChanged, force or targetChanged) end
    -- The raid filter only controls popups. Keep the flyout useful anywhere.
    if not allowed then
        if Context.deadline then Context:Dismiss() end
        return
    end
    local notice = Context.notice
    if notice and notice:IsShown() then
        local relevant = notice.targeted and not targetChanged or not notice.targeted and not tryTarget
            and (not zoneChanged or Rules:Match(Rules:Get(notice.itemID), zone, target) == notice.match)
        if notice.targeted and zoneChanged then notice.nextZone = tryZone end
        if relevant and (not force or StillCarried(notice.itemID)) then return end
        tryZone = tryZone or notice.nextZone
        Context:Dismiss()
    end
    if targetChanged or force then Context.pendingTarget = nil end
    if zoneChanged or force then Context.pendingZone = nil end
    Context.pendingTarget = tryTarget or Context.pendingTarget
    Context.pendingZone = tryZone or Context.pendingZone
    if not (Context.pendingTarget or Context.pendingZone) then
        Context.deadline = nil
    elseif not Context.deadline or targetChanged and tryTarget or zoneChanged and tryZone and not Context.pendingTarget then
        Context.deadline = now + .4
    end
    Arm()
end

function Context:RefreshReminderPolicy()
    if IsAvailable(self.record) and self.reminderAllowed ~= RemindersAllowed(self.record) then
        Refresh(SampleTerrain())
        Arm()
    end
end

local function CheckProbe(rule, prior, instance)
    if not rule then return end
    local flag, id = Rules:ReadTerrainBuff(rule)
    if flag == nil then return prior, instance end -- no public evidence
    if not flag then return end
    if id and (id == Context.oldAura1 or id == Context.oldAura2) then
        -- The same aura instance was already present in the previous room.
        -- It cannot prove a new terrain which the local map doesn't list.
        return nil, id
    end
    return flag, id
end

local function CheckTerrainBuffs()
    local bars = YAB.ItemBars
    if bars.equipmentDirty then
        -- Let the existing equipment flush re-arm the check even when the
        -- snapshot did not change. Do not read a stale slot or poll for it.
        Context.proofDeferred, bars.contextDirty = true, true
        return
    end
    if not bars.equipment then return end
    local unit = YUI.API.Unit
    if unit and unit.IsAuraRestricted and unit.IsAuraRestricted() == true then return end
    local first, second = EquippedProbe(bars.equipment, 1), EquippedProbe(bars.equipment, 2)
    if first ~= Context.probe1 or second ~= Context.probe2 then return end
    local a, id1 = CheckProbe(first, Context.flag1, Context.aura1)
    local b, id2 = CheckProbe(second ~= first and second, Context.flag2, Context.aura2)
    Context.aura1, Context.aura2 = id1, id2
    if a == Context.flag1 and b == Context.flag2 then return end
    Context.flag1, Context.flag2 = a, b
    Context.proven = (a or b) and bit.bor(a or 0, b or 0)
    Refresh(CurrentTerrain())
end

Wake = function()
    Context.timer, Context.armed = nil, nil
    if not IsAvailable(Context.record) then Context:Pause(); return end
    Context.waking = true
    local now = GetTime()
    if Context.zoneDue and Context.zoneDue <= now then
        local area, room, recheck = Context.area, Context.room, Context.zoneRecheck
        Context.zoneDue, Context.zoneRecheck = nil, nil
        local zone = SampleTerrain(true)
        if not recheck and area and area == Context.area and room == Context.room then
            -- Once only: some transfers still report the old room at 150 ms.
            Context.zoneDue, Context.zoneRecheck = now + .5, true
        end
        Refresh(zone)
    end
    if Context.proofDue and Context.proofDue <= now then
        Context.proofDue = nil
        CheckTerrainBuffs()
    end
    if Context.deadline and Context.deadline <= now then
        local target, zone = Context.pendingTarget, Context.pendingZone
        Context.deadline, Context.pendingTarget, Context.pendingZone = nil, nil, nil
        if target or zone then
            ShowNotice(target, zone)
        else
            -- A zone change cannot cut short a target suggestion. Recheck
            -- the new terrain when it expires, unless the user dismissed it.
            local nextZone = Context.notice and Context.notice.nextZone
            Context:Dismiss()
            if nextZone then ShowNotice(false, true) end
        end
    end
    Context.waking = nil
    Arm()
end

function Context:OnEvent(event)
    if self.paused or not IsAvailable(self.record) then return end
    if event == "ZONE_CHANGED_NEW_AREA" and not RemindersAllowed(self.record) then
        self.reminderAllowed = false
        self:Dismiss()
    end
    if event == "PLAYER_TARGET_CHANGED" then
        Refresh(self.zone, false, true)
    else
        self.zoneDue, self.zoneRecheck = GetTime() + .15, nil
        if self.proofDue and self.proofDue < self.zoneDue then self.proofDue = self.zoneDue end
        Arm()
    end
end

function Context:Pause()
    self.paused = true
    self.guessedTarget, self.otherGuess = nil, nil
    for slot = 1, 2 do BindWorn(slot) end
    self.zoneDue, self.zoneRecheck = nil, nil
    self.proofDue, self.watchBuffs, self.probe1, self.probe2 = nil, nil, nil, nil
    self.proven, self.stableAt, self.baseZone = nil, nil, nil
    self.proofDeferred = nil
    self.flag1, self.flag2 = nil, nil
    self:Dismiss()
end

function Context:Stop()
    self:Pause()
    self.world, self.roomID, self.wipe = nil, nil, nil
    self.hasTarget = nil
    local active = self.record
    wipe(self.targetKinds)
    self.record, self.options, self.zone, self.target = nil, nil, nil, nil
    if active then YAB.BarManager:SyncItemBarEvents() end
    self.lastTarget, self.lastZone, self.reminderAllowed = nil, nil, nil
    self.area, self.room = nil, nil
    self.aura1, self.aura2, self.oldAura1, self.oldAura2 = nil, nil, nil, nil
end

function Context:Sync(record)
    if record and record.enabled and (record.editing or YAB.BarManager.bindPresentationActive) then self:Pause(); return end
    local desc = IsAvailable(record) and (record.byIndex[1] or record.byIndex[2])
    if not desc then self:Stop(); return end
    local options = desc.options or EMPTY
    local activate = not self.record
    local changed = not self.options or #self.options ~= #options
    -- Index eligible target types during equipment sync, never on retarget.
    local firstID, secondID = EquippedIDs()
    local hasTarget, hasTerrain = false, false
    local equipment = YAB.ItemBars.equipment
    for slot = 1, 2 do
        local worn = record.byIndex[slot]
        local readable = not equipment.trinketReadable or equipment.trinketReadable[slot] ~= false
        local rule = readable and worn and worn.entry and Rules:Get(worn.entry.id)
        if rule then
            if rule.target then hasTarget = true else hasTerrain = true end
        end
        BindWorn(slot, record, rule)
    end
    wipe(self.targetKinds)
    for i, entry in ipairs(options) do
        local previous = self.options and self.options[i]
        changed = changed or not previous or previous.id ~= entry.id
            or previous.locked ~= entry.locked or previous.usable ~= entry.usable
        local rule = Rules:Get(entry.id)
        if rule then
            if rule.target then hasTarget = true else hasTerrain = true end
            if rule.target and rule.gain and Eligible(entry, firstID, secondID) then
                for j = 1, #rule do self.targetKinds[rule[j]] = true end
            end
        end
    end
    if not hasTarget and not hasTerrain then self:Stop(); return end
    self.record, self.options = record, options
    self.paused = nil
    if activate or hasTarget ~= self.hasTarget then
        self.hasTarget = hasTarget
        YAB.BarManager:SyncItemBarEvents()
    end
    local first = hasTerrain and EquippedProbe(equipment, 1) or nil
    local second = hasTerrain and EquippedProbe(equipment, 2) or nil
    local probeChanged = first ~= self.probe1 or second ~= self.probe2
    if probeChanged then
        if first ~= self.probe1 then self.flag1 = nil end
        if second ~= self.probe2 then self.flag2 = nil end
        self.proven = (self.flag1 or self.flag2) and bit.bor(self.flag1 or 0, self.flag2 or 0)
    end
    self.probe1, self.probe2 = first, second
    local zone
    if self.area and self.baseZone and not self.zoneDue then
        zone = CurrentTerrain()
    else
        zone = SampleTerrain(self.zoneDue)
    end
    if probeChanged or self.proofDeferred then
        self.proofDeferred = nil
        self.watchBuffs = first or second
        self.proofDue = self.watchBuffs and math.max(self.stableAt, GetTime() + AURA_DELAY)
    end
    Refresh(zone, changed)
    Arm()
    self:RefreshNoticeSize()
end
