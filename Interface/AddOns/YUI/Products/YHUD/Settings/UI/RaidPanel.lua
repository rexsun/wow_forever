local YUI = _G.YUI
local HUD, GUI = YUI and YUI.YHUD, YUI and YUI.GUI2
if not (YUI and YUI.IsForever and HUD and GUI and GUI.Form) or HUD.RaidPanel then return end

local Panel = { role = "ALL", query = "", rows = {}, mode = "settings" }
HUD.RaidPanel = Panel
local Form = GUI.Form
local ROW_STEP = 54
local DETAIL_INSET = 14
-- 表头与行共用两个 48 宽的列中心，切到声音页时试听和开关仍对齐。
local COLUMN_A, COLUMN_B = -72, -24
local BOTH_TRIGGER = "auraAddedOrIncreased"
local roles = { "T", "H", "D" }
local function T(key, ...)
    local s = HUD:T("raid.panel." .. key)
    if select("#", ...) > 0 then return string.format(s, ...) end
    return s
end
local function Rules() return YUI.Sound and YUI.Sound.RaidRules end
local function HasVoice(item)
    return item and item.visualOnly ~= true and type(item.voice) == "string" and item.voice ~= ""
end
local function Available(item) return item.status ~= "verify" and item.source ~= "unavailable" end
local function ImmediateOnly(item) return item.uid == "2981.3344.mycosis" end
local function Draft()
    local ui, designer = HUD.DesignerUI, HUD.Designer
    local session = designer and designer.session
    if ui and ui.active and not ui.saving and not ui.busyKind and session and not session.closed
        and not session.saving and session.draft and not session.draft.closed then return session.draft end
end
local function Visual(item)
    local settings = HUD.RaidSettings
    if settings and settings.Visual then return settings:Visual(item, Draft() ~= nil, true) end
    return { on = item.visual == true, view = item.kind, lead = item.lead or 0 }
end
local function Sound(item)
    local rules = Rules()
    if rules and rules.ReadEffective and HasVoice(item) then return rules:ReadEffective(item.uid) end
end
local function TankOnly(item)
    return item.tankOnly or item.source == "otherTank"
end
local function Audience(item, row)
    return row and row.roles or item.who or "ALL"
end
local function Includes(set, role)
    return role == "ALL" or set == "ALL" or set:find(role, 1, true) ~= nil
end
local function ChangeRole(set, role, include)
    local result = ""
    for _, who in ipairs(roles) do
        if who == role and include or who ~= role and Includes(set, who) then result = result..who end
    end
    if result ~= "" then return result == "THD" and "ALL" or result end
end

-- A filtered row switch edits just that role. The detail master stays
-- independent, so muting an entire channel keeps its role assignments.
local function ScopePatch(item, data, role, enabled, key)
    if role == "ALL" then return { [key] = enabled } end
    if not data or TankOnly(item) and role ~= "T" then return end
    local set = Audience(item, data)
    if not data[key] then
        if enabled then return { [key] = true, roles = role } end
        return
    end
    if Includes(set, role) == enabled then return end
    local updated = ChangeRole(set, role, enabled)
    if updated then return { roles = updated } end
    return { [key] = false }
end
local function Stop()
    local rules = Rules()
    if rules and rules.StopPreview then rules:StopPreview() end
end
local function CloseMenu()
    local menu = GUI.DropdownFrame
    local owner = menu and menu:IsShown() and menu.anchor
    while owner do
        if owner == Panel.frame then GUI:CloseDropdown(false); return true end
        owner = owner:GetParent()
    end
end
function Panel:HandleEscape()
    if not (self.frame and self.frame:IsShown()) then return false end
    if not CloseMenu() then
        if self.confirm and self.confirm:IsShown() then self.confirm:Hide() else self:Close() end
    end
    return true
end
local function Match(value, query)
    return value ~= nil and tostring(value):lower():find(query, 1, true) ~= nil
end
function Panel:Filter()
    local rows, query = self.rows, self.query:match("^%s*(.-)%s*$"):lower()
    self.searching = query ~= ""
    local count, selected = 0, nil
    local function AddBoss(boss)
        for _, item in ipairs(boss.items) do
            local hasVoice = HasVoice(item)
            if (self.mode ~= "sound" or hasVoice)
                -- Keep recommended rows reachable after a role is switched off.
                and (Includes(item.who or "ALL", self.role)
                    or self.mode ~= "sound" and Includes(Audience(item, Visual(item)), self.role)
                    or hasVoice and Includes(Audience(item, Sound(item)), self.role))
                and (query == "" or Match(boss.name, query) or Match(item.name, query)
                    or Match(item.categoryName, query)
                    or item.dispel and Match(HUD:T("raid.catalog.category." .. item.category), query)
                    or Match(item.id, query) or Match(item.action, query)
                    or hasVoice and (Match(item.voice, query) or Match(item.removedVoice, query))) then
                count = count + 1
                rows[count] = item
                if item.uid == self.uid then selected = item end
            end
        end
    end
    if self.searching then
        for _, raid in ipairs(HUD.RaidCatalog.raids) do
            for _, boss in ipairs(raid.bosses) do AddBoss(boss) end
        end
    else AddBoss(self.boss) end
    for i = #rows, count + 1, -1 do rows[i] = nil end
    self.item = selected or rows[1]
    self.uid = self.item and self.item.uid
end

function Panel:Finish(ok, message)
    self.notice = message or (not ok and "error" or nil)
    if ok and self.role ~= "ALL" then self:Filter() end
    self:Refresh()
    return ok
end
function Panel:SetSound(item, patch)
    if self.locked then return false end
    local rules = Rules()
    if not (rules and rules.Patch and item and HasVoice(item)) then return self:Finish(false, "noSound") end
    if not Available(item) then return self:Finish(false, "unavailable") end
    if ImmediateOnly(item) and patch.throttle and patch.throttle ~= 0 then return self:Finish(false) end
    Stop()
    self.writing = true
    local ok = rules:Patch(item.uid, patch)
    self.writing = nil
    return self:Finish(ok)
end
function Panel:SetVisual(item, patch)
    if self.locked then return false end
    local settings = HUD.RaidSettings
    if not (item and Draft() and settings and settings.PatchVisual) then return self:Finish(false, "readonly") end
    if not Available(item) then return self:Finish(false, "unavailable") end
    return self:Finish(settings:PatchVisual(item, patch) == true)
end
-- 两个页签共用布局草稿。即使从声音页进入，也不把预警写入即时声音偏好。
function Panel:SetPrepare(field, on)
    if self.locked or not self.frame:IsVisible() then return false end
    local settings = HUD.RaidSettings
    if not (Draft() and settings and settings.PatchPrepare) then return self:Finish(false, "readonly") end
    return self:Finish(settings:PatchPrepare(field, on) == true)
end
function Panel:ToggleRole(channel, role)
    local item = self.item
    if not item or TankOnly(item) or not Available(item) then return end
    local audio = channel == "audio"
    if audio and not HasVoice(item) then return end
    local row = audio and Sound(item) or Visual(item)
    local set = Audience(item, row)
    local nextSet = ChangeRole(set, role, not Includes(set, role))
    if not nextSet then return self:Finish(false, "lastRole") end
    if audio then return self:SetSound(item, {roles=nextSet}) end
    return self:SetVisual(item, {roles=nextSet})
end

function Panel:ToggleRow(item, audio, on)
    if audio and not HasVoice(item) then return end
    local row = audio and Sound(item) or Visual(item)
    local patch = ScopePatch(item, row, self.role, on, audio and "enabled" or "on")
    if not patch then return self:Refresh() end
    if audio then return self:SetSound(item, patch) end
    return self:SetVisual(item, patch)
end
function Panel:Bulk(action)
    if self.locked then return false end
    if self.searching or not self.boss then return end
    local reset, enabled = action == "reset", action == "allOn"
    local voices, visuals = {}, {}
    local settings, rules = HUD.RaidSettings, Rules()
    local editVisual = self.mode == "settings" and Draft() and settings and settings.PatchVisuals
    for _, item in ipairs(reset and self.boss.items or self.rows) do
        if reset or Available(item) then
            if HasVoice(item) then
                voices[item.uid] = reset and {reset=true} or ScopePatch(item, Sound(item), self.role, enabled, "enabled")
            end
            if editVisual then
                visuals[item.uid] = reset and {reset=true, resetPrepare=true} or ScopePatch(item, Visual(item), self.role, enabled, "on")
            end
        end
    end
    local wroteSound = false
    if next(voices) then
        if not (rules and rules.PatchMany) then return self:Finish(false, "noSound") end
        Stop()
        self.writing = true
        wroteSound = rules:PatchMany(voices)
        self.writing = nil
        if not wroteSound then return self:Finish(false) end
    end
    if next(visuals) and not settings:PatchVisuals(visuals) then
        return self:Finish(false, wroteSound and "partial" or "error")
    end
    return self:Finish(true, reset and "restored" or "applied")
end
function Panel:Preview(item)
    if self.locked or not HasVoice(item) then return end
    local rules = Rules()
    if not (rules and rules.Preview and rules:Preview(item.uid)) then
        self:Finish(false, "previewFailed")
    end
end
function Panel:Design(locate)
    if self.locked then return false end
    local ui, item = HUD.DesignerUI, self.item
    if not (ui and ui.active and ui.OpenRaidMode and item and self.frame:IsShown()) then
        return self:Finish(false, "demoFailed")
    end
    -- 切换设计模式时弹窗会先关闭。跨本搜索的结果可能不属于左栏当前首领。
    local origin = {
        mode = self.mode, boss = self.boss.boss, uid = item.uid, role = self.role, query = self.query,
        owner = self.scaleOwner, nav = self.nav:GetVerticalScroll(), list = self.list:GetVerticalScroll(),
        detail = self.detail:GetVerticalScroll(),
    }
    local kind = Visual(item).view
    if not ui:OpenRaidMode(item.uid, not locate, origin) then return self:Finish(false, "demoFailed") end
    if locate and ui.SelectRaidComponent then ui:SelectRaidComponent(kind) end
    if not locate and ui.SetRaidFullPreview then ui:SetRaidFullPreview(true) end
    self:Close()
end

local function Label(parent, text, size, color)
    return GUI:CreateText(parent, text or "", size or "font.size.md", color or "color.text.primary", "LEFT")
end
local function Button(parent, text, width, click, tone)
    return Form:CreateButton(parent, {text=text, width=width, height=28, onClick=click, tone=tone or "default"})
end
local function Switch(parent, set, tooltip)
    return Form:CreateSwitch(parent, {variant="compact", set=set, tooltip=tooltip})
end
local function Drop(parent, options, set)
    return Form:CreateDropdown(parent, {width=136, height=28, options=options, set=set})
end
local function Option(value, text) return {value=value, text=text} end
local function At(widget, x, y, width)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", x, -y)
    if width then widget:SetWidth(width) end
    widget:Show()
end
local function Scroll(parent)
    return GUI:CreateScrollFrame(parent, {width=180, height=200, childWidth=180, autoHide=true})
end
local function Box(parent, surface)
    return GUI:CreatePanel(parent, {surface=surface or "color.surface.panel", border="color.border.subtle"})
end

-- Rows own a background and a left rule. Their artwork is never a control
-- glyph and must remain in its original colours in every theme/state.
local function PaintSelection(row)
    row.selection:SetShown(row.selected)
    row.stripe:SetShown(row.selected)
    row.hover:SetShown(row.over and not row.selected or false)
    if row.portrait and row.boss then
        local surface = row.selected and "color.control.active" or row.over and "color.surface.raised" or nil
        if row.modelBoss ~= row.boss or row.modelSurface ~= surface then
            row.modelBoss, row.modelSurface = row.boss, surface
            HUD.RaidPortrait:Set(row.portrait, row.boss, surface ~= nil, surface)
        end
    end
end

local function SelectRow(row, active)
    row.selected = active
    PaintSelection(row)
end
local function ChoiceRow(parent, click)
    local row = GUI:CreateButtonFrame(parent, {width=200, height=ROW_STEP-2, onClick=click})
    row.selection = GUI:CreateTexture(row, {paint="color.control.active", layer="BACKGROUND"})
    row.selection:SetAllPoints(row)
    row.hover = GUI:CreateTexture(row, {paint="color.surface.raised", layer="BACKGROUND"})
    row.hover:SetAllPoints(row)
    row.stripe = GUI:CreateTexture(row, {paint="color.border.accent", width=3})
    row.stripe:SetPoint("TOPLEFT"); row.stripe:SetPoint("BOTTOMLEFT")
    if GUI.InitTextureCorners and GUI.AddCornerLayer then
        GUI:InitTextureCorners(row, row.selection, {border=false}, "control")
        GUI:AddCornerLayer(row, row.hover)
        GUI:AddCornerLayer(row, row.stripe)
    end
    row:SetScript("OnEnter", function(self) self.over=true; PaintSelection(self) end)
    row:SetScript("OnLeave", function(self) self.over=nil; PaintSelection(self) end)
    row:SetScript("OnHide", function(self)
        self.over, self.modelSurface, self.modelBoss = nil, nil, nil
        if self.portrait then HUD.RaidPortrait:Clear(self.portrait) end
    end)
    return row
end

-- 与 YUI 鸣谢页共用品质渐变。只缓存列表显示文字，搜索和播报仍用原名。
local epicStart, epicEnd = { .64, .21, .93 }, { .9, .4, 1 }
local legendaryStart, legendaryEnd = { 1, .5, 0 }, { 1, .84, 0 }
local bossNames = {}
local function BossName(boss)
    if not bossNames[boss] then
        local f = YUI.F
        if not (f and f.GetGradientText) then return boss.name end
        bossNames[boss] = f:GetGradientText(boss.name, boss.isFinal and legendaryStart or epicStart,
            boss.isFinal and legendaryEnd or epicEnd)
    end
    return bossNames[boss]
end

-- 模型占用序号和文字之间的整段行高，悬停、选中时不移动文字。
local portraitLeft = 27
local function NewBoss(parent, side)
    local row = ChoiceRow(parent, function(owner) Panel:SelectBoss(owner.boss) end)
    row.number = Label(row, "", "font.size.sm", "color.text.secondary")
    row.number:SetPoint("LEFT", 7, 0)
    row.number:SetWidth(18)
    if HUD.RaidPortrait then
        row:SetClipsChildren(true)
        row.portrait = HUD.RaidPortrait:Create(row, side, true)
        row.portrait:SetPoint("TOPLEFT", row, "TOPLEFT", portraitLeft, 0)
        row.portrait:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", portraitLeft, 0)
    end
    row.label = Label(row)
    row.sub = Label(row, "", "font.size.sm", "color.text.secondary")
    return row
end

function Panel:PaintBosses()
    local bosses = self.raid.bosses
    local compact = #bosses > 8
    local step = compact and math.max(36, math.min(46, math.floor(self.nav:GetHeight()/#bosses))) or 58
    local side, modelWidth = compact and 30 or 38, compact and 44 or 56
    self.bossStep = step
    for i = 1, math.max(#bosses, #self.navPool) do
        local boss, btn = bosses[i], self.navPool[i]
        if boss then
            if not btn then
                btn = NewBoss(self.nav.child, side)
                self.navPool[i] = btn
            end
            if btn.boss ~= boss then
                btn.boss = boss
                btn.number:SetText(string.format("%02d", i))
                btn.label:SetText(BossName(boss))
                GUI:SetTextColorKey(btn.sub, boss.isFinal and "color.text.rewardHeading" or "color.text.secondary")
                if boss.isFinal then
                    btn.sub:SetText(boss.finalLabel..(compact and "" or " · "..T("bossCount", #boss.items)))
                elseif not compact then
                    btn.sub:SetText(T("bossCount", #boss.items))
                end
            end
            if btn.portrait and btn.portraitSize ~= side then
                btn.portraitSize = side
                btn.portrait:SetWidth(modelWidth)
                btn.portrait.face:SetSize(side, side)
            end
            local x = btn.portrait and portraitLeft+modelWidth+5 or 32
            local width = self.nav.child:GetWidth()
            local single = compact and not boss.isFinal
            btn.label:SetWordWrap(not boss.isFinal)
            btn.label:SetWidth(width-x-4)
            btn.label:SetHeight(single and step-4 or compact and 16 or 30)
            btn.label:ClearAllPoints()
            btn.label:SetPoint("LEFT", x, single and 0 or compact and 7 or 9)
            if single then
                btn.sub:Hide()
            else
                At(btn.sub, x, compact and math.floor(step/2)+1 or boss.isFinal and 28 or 33, width-x-4)
            end
            btn:SetHeight(step-2)
            At(btn, 0, (i-1)*step, width)
            SelectRow(btn, boss.boss == (self.item and self.item.boss or self.boss.boss))
        elseif btn then btn.boss = nil; btn:Hide() end
    end
    GUI:FitScrollContent(self.nav, #bosses*step)
end

-- 机制类型描述风险或处理方式，与声音职责、可修改的视觉分组分别展示。
local categoryColors = {
    Poison="color.state.success", Magic="color.state.info", Curse="color.badge.purple",
    Disease="color.badge.orange", Bleed="color.state.error",
    aoe="color.state.error", enrage="color.state.error",
    tankBuster="color.state.warning", tankSwap="color.state.warning", frontal="color.state.warning",
    debuff="color.badge.pink", control="color.badge.pink", target="color.badge.pink", fixate="color.badge.pink",
    ground="color.badge.orange", avoid="color.badge.orange", knockback="color.badge.orange",
    move="color.state.info", spread="color.state.info", share="color.state.info", timeline="color.state.info",
    dispel="color.state.success", rescue="color.state.success", clear="color.state.success", buff="color.state.success",
    interrupt="color.text.rewardHeading", adds="color.text.rewardHeading", balance="color.text.rewardHeading",
    summon="color.text.rewardHeading",
    burst="color.text.rewardHeading",
}

-- 派生提醒可能借用触发光环的 ID，时间轴和待核验条目也不作为技能展示。
local spellSources = { aura=true, bossAura=true, otherTank=true, cast=true, timer=true, phase=true }
local tipOwner
local function HideSpellTip(slot)
    if not slot or slot ~= tipOwner then return end
    tipOwner = nil
    if GameTooltip and GameTooltip:IsOwned(slot) then YUI.HideGameTooltip() end
end
local function ShowSpellTip(slot)
    local id, tip = slot.spellID, GameTooltip
    if not id or not (tip and tip.SetSpellByID) then return end
    tipOwner = slot
    tip:SetOwner(slot, "ANCHOR_RIGHT")
    tip:ClearLines()
    local ok, shown = pcall(tip.SetSpellByID, tip, id)
    if not ok or not shown then HideSpellTip(slot) end
end
local function SpellIcon(parent, size)
    local slot = GUI:CreateIconSlot(parent, {variant="bare", shape="roundedSquare", size=size,
        border="thin", crop=true, animate=false})
    slot:SetScript("OnEnter", ShowSpellTip)
    slot:SetScript("OnLeave", HideSpellTip)
    slot:HookScript("OnHide", HideSpellTip)
    slot:SetMouseMotionEnabled(true)
    slot:SetPropagateMouseMotion(true)
    slot:SetMouseClickEnabled(false)
    return slot
end
local function BindSpellIcon(slot, item)
    if slot.raidItem == item then return end
    HideSpellTip(slot)
    slot.raidItem, slot.spellID = item, nil
    if not item then return end
    slot:SetIcon(item.icon or 134400)
    local id = item.id
    if Available(item) and spellSources[item.source] and type(id) == "number" and id > 0 and id % 1 == 0 then
        slot.spellID = id
    end
end

local function NewRow(parent)
    local row = ChoiceRow(parent, function(owner)
        CloseMenu()
        if Panel.uid ~= owner.item.uid then Stop() end
        Panel.uid, Panel.item, Panel.notice = owner.item.uid, owner.item, nil
        Panel.detail:SetVerticalScroll(0)
        Panel:Refresh()
    end)
    row.spellIcon = SpellIcon(row, 40)
    row.spellIcon:SetPoint("LEFT", 10, 0)
    row.name = Label(row)
    row.name:SetPoint("TOPLEFT", row.spellIcon, "TOPRIGHT", 8, 0)
    row.category = Label(row)
    row.sub = Label(row, "", "font.size.md", "color.text.secondary")
    row.context = Label(row, "", "font.size.sm", "color.text.secondary")
    row.context:SetPoint("BOTTOMLEFT", row.spellIcon, "BOTTOMRIGHT", 8, 0)
    for _, label in ipairs({row.name, row.category, row.sub, row.context}) do
        label:SetWordWrap(false)
    end
    row.audio = Switch(row, function(on) Panel:ToggleRow(row.item, true, on) end)
    row.visual = Switch(row, function(on) Panel:ToggleRow(row.item, false, on) end)
    row.visual:SetPoint("CENTER", row, "RIGHT", COLUMN_B, 0)
    row.play = Form:CreateIconButton(row, {size=24, icon=GUI:GetSettingsIcon("play"),
        tooltip=HUD:T("designer.sound.preview"), onClick=function() Panel:Preview(row.item) end})
    row.play:SetPoint("CENTER", row, "RIGHT", COLUMN_A, 0)
    row.dash = Label(row, "—", nil, "color.text.secondary")
    row.dash:SetPoint("CENTER", row, "RIGHT", COLUMN_A, 0)
    return row
end

local function PaintMechanic(row, item, role, view, searching, width)
    if row.item == item and row.infoRole == role and row.infoView == view
        and row.infoSearch == searching and row.infoWidth == width then return end
    row.item, row.infoRole, row.infoView, row.infoSearch, row.infoWidth = item, role, view, searching, width
    BindSpellIcon(row.spellIcon, item)
    row.name:SetText(item.name)
    -- 普通时间轴的名称已经说明类型和分组，狂暴等专属分类仍保留。
    local namedTimeline = item.category == "timeline" and view == "timeline"
    row.category:SetShown(not namedTimeline)
    row.category:SetText(item.categoryName)
    GUI:SetTextColorKey(row.category, categoryColors[item.dispel] or categoryColors[item.category])
    local audience = role and T("role."..role) or T("different")
    local group = not namedTimeline and T("view."..view)
    local context = not Available(item) and T("verify") or nil
    if searching then
        local boss = HUD.RaidCatalog:GetBoss(item.boss)
        context = (context and context.." · " or "")..boss.name
    end
    local textRight = width + COLUMN_A - row.audio:GetWidth()/2 - 6
    local room = textRight - 10 - row.spellIcon:GetWidth() - 8
    local available = namedTimeline and room or math.max(1, room - math.ceil(row.category:GetStringWidth()) - 6)
    local summary = namedTimeline and audience or group.." · "..audience
    row.sub:SetTextScale(1)
    -- 窄列先把完整职责移到第三行。只有分组自身仍放不下时才缩小，复用前恢复原字号。
    if group and row.sub:GetUnboundedStringWidthForText(summary) > available then
        summary = group
        local groupWidth = row.sub:GetUnboundedStringWidthForText(group)
        if groupWidth > available then row.sub:SetTextScale(available/groupWidth) end
        context = audience..(context and " · "..context or "")
    end
    row.name:SetWidth(room)
    local first = namedTimeline and row.sub or row.category
    first:ClearAllPoints()
    first:SetPoint(context and "LEFT" or "BOTTOMLEFT", row.spellIcon,
        context and "RIGHT" or "BOTTOMRIGHT", 8, 0)
    if not namedTimeline and row.wasTimeline ~= false then
        row.sub:ClearAllPoints()
        row.sub:SetPoint("LEFT", row.category, "RIGHT", 6, 0)
    end
    row.wasTimeline = namedTimeline
    row.sub:SetText(summary)
    row.sub:SetWidth(available)
    if context then
        row.context:SetText(context)
        row.context:SetWidth(room)
        row.context:Show()
    else
        row.context:Hide()
    end
end

local function Seconds(values, zeroKey)
    local options = {}
    for _, n in ipairs(values) do options[#options+1] = Option(n, n == 0 and T(zeroKey) or T("seconds", n)) end
    return options
end

local function AudienceButtons(parent, channel)
    local group = GUI:CreateFrame(parent, {height=24, width=168})
    for _, who in ipairs(roles) do
        local role = who
        local btn = Form:CreateButton(group, {text=T("role."..role), width=52, height=24,
            textLeftPadding=3, textRightPadding=3,
            tone="default", selectedTextColorKey="color.text.primary",
            selectedSurface="color.control.active", selectedBorder="color.border.accent",
            onClick=function() Panel:ToggleRole(channel, role) end})
        group[role] = btn
        btn.bar = GUI:CreateTexture(btn, {paint="color.border.accent", height=2, layer="OVERLAY"})
        btn.bar:SetPoint("BOTTOMLEFT", 1, 1); btn.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    return group
end

local function PaintAudience(group, title, toggle, item, row, enabled, room, y)
    local all = Audience(item, row)
    local parent = group:GetParent()
    local wrap = room < 180
    local unit = math.floor(((wrap and parent:GetWidth() or math.min(room, 192))-6)/3)
    local center = -y - group:GetHeight()/2
    title:ClearAllPoints()
    title:SetPoint("LEFT", parent, "TOPLEFT", 0, center)
    title:Show()
    toggle:ClearAllPoints()
    toggle:SetPoint("RIGHT", parent, "TOPRIGHT", 0, center)
    toggle:Show()
    group:ClearAllPoints()
    group:SetWidth(3*unit+6)
    if wrap then
        group:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y-28)
    else
        group:SetPoint("RIGHT", toggle, "LEFT", -10, 0)
    end
    group:Show()
    for i, role in ipairs(roles) do
        local btn, selected = group[role], Includes(all, role)
        At(btn, (i-1)*(unit+3), 0, unit)
        btn:SetDisabled(not enabled or TankOnly(item))
        btn:SetSelected(selected)
        btn.bar:SetShown(selected)
    end
    return y+(wrap and 58 or 30)
end

function Panel:CreateDetail()
    local parent = self.detail.child
    local d = {}
    self.fields = d
    d.icon = SpellIcon(parent, 44)
    d.icon:SetPoint("TOPLEFT", 0, 0)
    self.detail:HookScript("OnVerticalScroll", function() HideSpellTip(d.icon) end)
    d.name = Label(parent, "", "font.size.lg", "color.text.heading")
    d.owner = Label(parent, "", "font.size.md", "color.text.secondary")
    d.facts = Box(parent, "color.control.bg")
    d.risk = Label(d.facts, T("risk"), nil, "color.state.warning")
    d.response = Label(d.facts, T("action"), nil, "color.state.success")
    d.why, d.action = Label(d.facts), Label(d.facts)
    d.roleNote = Label(parent, "", "font.size.sm", "color.text.secondary")
    d.voice = Label(parent, T("soundTitle"), nil, "color.text.heading")
    d.audioRoles = AudienceButtons(parent, "audio")
    d.prepareTitle = Label(parent, "", "font.size.sm", "color.text.secondary")
    d.prepare = Switch(parent, function(on)
        if self.item then self:SetPrepare(self.item.uid, on) end
    end)
    d.audio = Switch(parent, function(on) self:SetSound(self.item, {enabled=on}) end)
    d.clip = Drop(parent, function() return self.clips or {} end, function(value)
        self:SetSound(self.item, {clip=value})
    end)
    d.play = Button(parent, HUD:T("designer.sound.preview"), 82, function() self:Preview(self.item) end)
    d.play:SetPoint("LEFT", d.clip, "RIGHT", 8, 0)
    d.soundTriggerText = Label(parent, T("soundTrigger"))
    self.increaseOption = Option("auraApplicationsIncreased", T("onIncrease"))
    self.bothOption = Option(BOTH_TRIGGER, T("onBoth"))
    self.triggerOptions = {Option("auraAdded", T("onAdded")), self.increaseOption}
    d.soundTrigger = Drop(parent, self.triggerOptions, function(value)
        self:SetSound(self.item, {trigger=value})
    end)
    d.triggerHint = Label(parent, "", "font.size.sm", "color.text.secondary")
    d.gapText = Label(parent, T("gap"))
    local gaps = Seconds({0,1,2,3,4,5}, "every")
    local immediate = {gaps[1]}
    d.gap = Drop(parent, function()
        return self.item and ImmediateOnly(self.item) and immediate or gaps
    end, function(value)
        self:SetSound(self.item, {throttle=value})
    end)
    d.soundLeadText = Label(parent, T("soundLead"))
    local soundTimes = {}
    for n = 0, 60 do soundTimes[#soundTimes+1] = Option(n, n == 0 and T("now") or T("seconds", n)) end
    d.soundLead = Drop(parent, soundTimes, function(seconds)
        if self.mode == "sound" and self.item and self.item.source == "timer" then
            self:SetSound(self.item, {lead=seconds})
        end
    end)
    d.volume = Label(parent, "", "font.size.sm", "color.text.secondary")
    d.visualTitle = Label(parent, T("visualTitle"), nil, "color.text.heading")
    d.visualRoles = AudienceButtons(parent, "visual")
    d.visual = Switch(parent, function(on) self:SetVisual(self.item, {on=on}) end)
    d.view = Drop(parent, function()
        local options = {}
        if self.item then
            for _, kind in ipairs({"aura","ring","cast","alert","timeline"}) do
                if kind == "alert" and self.item.kind ~= "timeline" then
                    options[#options+1] = Option("alert", T("alertLarge"))
                    options[#options+1] = Option("alertSmall", T("alertSmall"))
                elseif (kind == "timeline") == (self.item.kind == "timeline") then
                    options[#options+1] = Option(kind, T("view."..kind))
                end
            end
        end
        return options
    end, function(value)
        if value == "alert" or value == "alertSmall" then
            self:SetVisual(self.item, {view="alert",smallText=value=="alertSmall"})
        else
            self:SetVisual(self.item, {view=value})
        end
    end)
    d.locate = Button(parent, T("locate"), 82, function() self:Design(true) end)
    d.locate:SetPoint("LEFT", d.view, "RIGHT", 8, 0)
    d.targetModeText = Label(parent, T("targetMode"))
    d.targetMode = Drop(parent, {
        Option("emphasize", T("targetMode.emphasize")),
        Option("all", T("targetMode.all")),
        Option("self", T("targetMode.self")),
        Option("off", T("targetMode.off")),
    }, function(value)
        if self.mode == "settings" and self.item and self.item.castTarget == true then
            self:SetVisual(self.item, {targetMode=value})
        end
    end)
    d.hideTargetsText = Label(parent, T("hideTargetsWithBossMod"))
    d.hideTargets = Switch(parent, function(on)
        if self.locked or self.mode ~= "settings" or not (self.item and self.item.castTarget) then return end
        if not Draft() then return self:Finish(false, "readonly") end
        return self:Finish(HUD.RaidSettings:SetHideTargetsWithBossMod(on) == true)
    end, T("hideTargetsWithBossModTip"))
    d.leadText = Label(parent, T("lead"))
    d.lead = Drop(parent, function()
        local values = {0,3,5,8}
        local current = self.item and Visual(self.item).lead
        if current and current ~= 0 and current ~= 3 and current ~= 5 and current ~= 8 then
            values[#values+1] = current; table.sort(values)
        end
        return Seconds(values, "now")
    end, function(value) self:SetVisual(self.item, {lead=value}) end)
    d.note = Label(parent, "", "font.size.sm", "color.state.warning")
    -- 演示入口独立于滚动内容，窄屏或长提示下仍可直接点击。
    d.demo = Button(self.right, T("demo"), 200, function() self:Design(false) end, "accent")
    d.demo:SetPoint("BOTTOMLEFT", 16, DETAIL_INSET)
end

local function Paragraph(widget, text, x, y, width)
    widget:SetText(text or "")
    widget:SetWordWrap(true)
    widget:SetHeight(0)
    At(widget, x, y, width)
    return y + math.max(15, widget:GetStringHeight()) + 7
end
local function VolumeText(clip)
    local prefs = YUI.Sound and YUI.Sound.GetPreferences and YUI.Sound:GetPreferences()
    if clip == "tts" then
        return T("ttsVolume").."   "..(prefs and prefs.volume and prefs.volume.."%" or "—")
            .."\n"..T("ttsVolumeHint")
    end
    local api = YUI.API and YUI.API.Sound
    local volume = prefs and api and api.GetChannelVolume and api.GetChannelVolume(prefs.channel)
    return T("volume").."   "..(volume and volume.."%" or "—").."\n"..T("volumeHint")
end

local function ClearSample(panel)
    local card = panel.previewCard
    if not (card and card.renderer) then return end
    card.renderer:ClearMechanismPreview(card.canvas)
    card.renderer = nil
    card:Hide()
end

-- 小样固定在详情滚动区下方。独立于每次重排都会隐藏的表单字段，切换视觉时仍能看到。
local function FinishDetail(panel, contentHeight, item, vis, cfg, editable, alert)
    local view = item and panel.mode == "settings" and HUD.RaidView
    if not (view and view.PreviewMechanism and view.ClearMechanismPreview) then view = nil end
    local card = panel.previewCard
    if card and card.renderer ~= view then ClearSample(panel) end
    local room = panel.right:GetHeight() - 2*DETAIL_INSET
    local bottom = 0
    if item and panel.mode == "settings" then
        local demo = panel.fields.demo
        demo:SetWidth(panel.detail.child:GetWidth())
        demo:Show()
        bottom = demo:GetHeight()+8
        room = room-bottom
    end
    if view then
        if not card then
            card = Box(panel.right, "color.control.bg")
            panel.previewCard = card
            card:SetPoint("BOTTOMLEFT", 16, DETAIL_INSET+bottom)
            card.title = Label(card, "", "font.size.sm", "color.text.secondary")
            card.title:SetPoint("TOPLEFT", 9, -6)
            card.title:SetWordWrap(true)
            card.canvas = GUI:CreateFrame(card, {mouse=false})
            card.canvas:SetPoint("BOTTOMLEFT", 6, 5)
            card.canvas:SetClipsChildren(true)
        end
        local w = panel.detail.child:GetWidth()
        local sample = not editable or not vis.on or not cfg or cfg.show == false
            or not Includes(Audience(item, vis), panel.role)
        card.title:SetWidth(w-18)
        local title = T(sample and "visualSample" or "visualPreview", T("view."..vis.view))
        -- 读条、光环和时间轴保留各自小样，附带的点名示例放在标题旁。
        local target = vis.view ~= "alert" and item.castTarget and alert and alert.show
            and view.PreviewTarget and view:PreviewTarget(item, vis, true)
        card.title:SetText(target and title.."    "..target or title)
        local header = math.max(15, card.title:GetStringHeight()) + 14
        local h = math.max(80, math.min(106, math.floor(room/5), room-contentHeight-header-8))
        local height = h + header
        card:SetSize(w, height)
        if card.canvas:GetWidth() ~= w-12 or card.canvas:GetHeight() ~= h then
            card.canvas:SetSize(w-12, h)
        end
        card.renderer = view
        card:Show()
        room = room-height-8
    end
    if panel.detail:GetHeight() ~= room then panel.detail:SetHeight(room) end
    GUI:FitScrollContent(panel.detail, contentHeight)
    if view then view:PreviewMechanism(card.canvas, item, vis, cfg) end
end

local function TriggerHint(audio)
    if not audio.canIncrease then
        return audio.trigger == "auraApplicationsIncreased" and "increaseUnavailable" or "gainOnly"
    end
    return audio.trigger == BOTH_TRIGGER and "bothHint" or "increaseHint"
end

local function PlaceDropdown(title, dropdown, width, y, controlWidth)
    controlWidth = controlWidth or 140
    local x = width-controlWidth
    At(dropdown, x, y, controlWidth)
    title:ClearAllPoints()
    title:SetPoint("LEFT", dropdown, "LEFT", -x, 0)
    title:Show()
end

function Panel:PaintDetail()
    if self.locked then return end
    if not self.frame:IsShown() then return end
    local d, item = self.fields, self.item
    self.clips = nil
    -- Child widgets of the facts card inherit its visibility.
    for _, widget in pairs(d) do
        if widget ~= d.icon then widget:Hide() end
    end
    BindSpellIcon(d.icon, item)
    local w = self.detail.child:GetWidth()
    if not item then
        d.icon:Hide()
        Paragraph(d.note, T("choose"), 0, 8, w)
        FinishDetail(self, 48)
        return
    end
    local vis, audio, rules = Visual(item), Sound(item), Rules()
    local ui, settings, draft = HUD.DesignerUI, HUD.RaidSettings, Draft()
    local editable = Available(item) and draft and settings and settings.PatchVisual
    local design = ui and ui.active and ui.OpenRaidMode
    d.icon:Show()
    local y = Paragraph(d.name, item.name, 56, 0, w-56)
    if item.id then
        y = Paragraph(d.owner, "ID "..item.id, 56, y, w-56)
        if y-7 <= d.icon:GetHeight() then
            d.owner:ClearAllPoints()
            d.owner:SetPoint("BOTTOMLEFT", d.icon, "BOTTOMRIGHT", 12, 0)
        end
    else
        d.name:ClearAllPoints()
        d.name:SetPoint("LEFT", d.icon, "RIGHT", 12, 0)
    end
    y = math.max(52, y+3)
    At(d.facts, 0, y, w)
    local indent = math.max(d.risk:GetStringWidth(), d.response:GetStringWidth()) + 20
    local padding = self.right:GetHeight() < 520 and 6 or 10
    At(d.risk, 10, padding)
    local line = Paragraph(d.why, item.why, indent, padding, w-indent-10)
    At(d.response, 10, line)
    line = Paragraph(d.action, item.action, indent, line, w-indent-10)
    d.facts:SetHeight(line+math.max(1, padding-6))
    y = y+d.facts:GetHeight()+10
    if Available(item) and (item.tankOnly or item.source == "otherTank") then
        local hint = item.tankOnly and "pickupOnly" or "tankOnly"
        y = Paragraph(d.roleNote, T(hint), 0, y, w)+5
    end
    local hasVoice = HasVoice(item)
    -- 声音和视觉共用较长标题的宽度，窄窗口下两组职责同时换行。
    local room = w - math.max(d.voice:GetStringWidth(), d.visualTitle:GetStringWidth()) - d.visual:GetWidth() - 20
    if hasVoice then
        d.audio:SetValue(audio and audio.enabled == true, true)
        d.audio:SetDisabled(not (Available(item) and audio and rules.Patch))
        y = PaintAudience(d.audioRoles, d.voice, d.audio, item, audio, Available(item) and audio and rules.Patch, room, y)
        local choices = rules and rules.Choices and rules:Choices(item.uid) or {}
        self.clips = {}
        local available = false
        local recommended = item.uid == "3052.3487.orb" and T("orbRotation") or item.voice
        for i, opt in ipairs(choices) do
            self.clips[i] = opt.value == "native" and opt.text ~= recommended
                and Option(opt.value, opt.text.." · "..recommended) or opt
            if audio and opt.value == audio.clip then available = true end
        end
        if audio and not available then
            self.clips[#self.clips+1] = {value=audio.clip, text=T("clipUnavailable"), disabled=true}
        end
        At(d.clip, 0, y, w-90)
        d.clip:SetValue(audio and audio.clip, true)
        d.clip:RefreshOptions()
        if #self.clips == 0 then d.clip.text:SetText(T("noClip")) end
        d.clip:SetDisabled(not (Available(item) and audio and rules.Patch and #choices > 0))
        d.play:Show()
        d.play:SetDisabled(not (available and rules.Preview))
        y = y+38
        local spec = settings and settings.prepare and settings.prepare[item.uid]
        if spec and draft then
            local options = settings:Read(true).prepare or {}
            local ready = audio and audio.enabled
            local enabled = options.enabled ~= false and options[spec.kind] ~= false
            local prefix = spec.cue and "designer.raid.prepareLabel." or "designer.raid.prepare."
            local caption = HUD:T(prefix .. (spec.textKey or spec.kind))
            local label = not ready and "prepareMuted" or not enabled and "prepareOff" or "prepareTitle"
            local title = string.format(HUD:T("designer.raid." .. label), caption)
            At(d.prepare, 0, y)
            d.prepare:SetValue(ready and enabled and options[item.uid] ~= false or false, true)
            d.prepare:SetDisabled(not (editable and ready))
            local width = d.prepare:GetWidth()
            local bottom = Paragraph(d.prepareTitle, title, width+8, y+4, w-width-8)
            -- 整行文字可点。包含换行后的文字，在下一行之前留出间隙。
            d.prepare:SetHitRectInsets(0, width-w, 0, math.min(0, d.prepare:GetHeight()-(bottom-y-4)))
            y = math.max(y + 32, bottom)
        end
        if audio and audio.trigger then
            PlaceDropdown(d.soundTriggerText, d.soundTrigger, w, y)
            -- 选回单触发后仍可恢复双触发。换坦等单选规则不提供第三项。
            self.triggerOptions[3] = audio.defaultTrigger == BOTH_TRIGGER and self.bothOption or nil
            if self.increaseOption.disabled ~= (not audio.canIncrease)
                and GUI.DropdownFrame and GUI.DropdownFrame.anchor == d.soundTrigger then CloseMenu() end
            self.increaseOption.disabled = not audio.canIncrease
            self.bothOption.disabled = not audio.canIncrease
            d.soundTrigger:SetValue(audio.trigger, true)
            d.soundTrigger:RefreshOptions()
            d.soundTrigger:SetDisabled(not (Available(item) and rules.Patch)
                or not audio.canIncrease and audio.trigger == "auraAdded")
            y = Paragraph(d.triggerHint, T(TriggerHint(audio)), 0, y+32, w)
        end
        if self.mode == "sound" then
            if item.source == "timer" then
                PlaceDropdown(d.soundLeadText, d.soundLead, w, y)
                d.soundLead:SetValue((audio and audio.lead) or item.soundLead or item.lead or 0, true)
                d.soundLead:SetDisabled(not (Available(item) and audio and rules.Patch))
                y = y+36
            end
            PlaceDropdown(d.gapText, d.gap, w, y)
            d.gap:SetValue(audio and audio.throttle or 0, true)
            d.gap:SetDisabled(not (Available(item) and audio and rules.Patch)
                or (ImmediateOnly(item) and audio.throttle == 0))
            y = y+39
            y = Paragraph(d.volume, VolumeText(audio and audio.clip), 0, y, w)
        end
    end
    local config
    if self.mode == "settings" then
        config = settings and settings.Read and settings:Read(draft ~= nil)
        d.visual:SetValue(vis.on, true)
        d.visual:SetDisabled(not editable)
        y = PaintAudience(d.visualRoles, d.visualTitle, d.visual, item, vis, editable, room, y)
        At(d.view, 0, y, w-90)
        d.view:SetValue(vis.view == "alert" and vis.smallText and "alertSmall" or vis.view, true)
        d.view:SetDisabled(not editable or item.kind == "timeline")
        d.locate:Show()
        d.locate:SetDisabled(not design)
        y = y+36
        if item.castTarget == true then
            PlaceDropdown(d.targetModeText, d.targetMode, w, y, 200)
            d.targetMode:SetValue(vis.targetMode, true)
            d.targetMode:SetDisabled(not editable)
            y = y+36
            local toggle, label = d.hideTargets, d.hideTargetsText
            label:SetWidth(w-toggle:GetWidth()-8)
            label:SetWordWrap(true)
            local height = math.max(toggle:GetHeight(), label:GetStringHeight())
            At(toggle, w-toggle:GetWidth(), y+(height-toggle:GetHeight())/2)
            label:ClearAllPoints()
            label:SetPoint("LEFT", toggle, "LEFT", toggle:GetWidth()-w, 0)
            label:Show()
            toggle:SetValue(not config or config.hideTargetsWithBossMod ~= false, true)
            toggle:SetDisabled(not (draft and settings and settings.SetHideTargetsWithBossMod))
            y = y+height+10
        end
    end
    if self.mode == "settings" and (item.source == "timer" or (item.lead and item.lead > 0)) then
        d.leadText:SetText(T("lead"))
        PlaceDropdown(d.leadText, d.lead, w, y)
        d.lead:SetValue(vis.lead, true)
        d.lead:RefreshOptions()
        d.lead:SetDisabled(not editable or self.mode == "sound")
        y = y+35
    end
    local notes = {}
    if audio and audio.enabled and YUI.Sound.IsRaidCaller and YUI.Sound:IsRaidCaller()
        and rules.CanCall and rules:CanCall(item) then notes[#notes+1] = T("callerActive") end
    if hasVoice and not audio then notes[#notes+1] = T("noSound") end
    -- 已注册获得提醒时，上方已说明缺少加层能力，避免再提示整条注册失败。
    local gainOnly = audio and audio.trigger == BOTH_TRIGGER and not audio.canIncrease
        and audio.issue == "aura-sound-unavailable" and audio.registered > 0
    if audio and audio.issue and not gainOnly then
        local center = YUI.Settings and YUI.Settings.SoundCenter
        notes[#notes+1] = center and center.RuntimeIssueText and center:RuntimeIssueText(audio.issue) or T("bindingIssue")
    end
    if item.source == "unavailable" then notes[#notes+1] = T("unavailable")
    elseif item.status == "verify" then notes[#notes+1] = T("unverified") end
    if hasVoice and item.removedVoice then notes[#notes+1] = T("removed").."   "..item.removedVoice end
    local layout
    if self.mode == "settings" then
        layout = config and config.layout and config.layout[vis.view]
        if layout and layout.show == false then notes[#notes+1] = T("hidden") end
        if not vis.on then notes[#notes+1] = T("visualOff") end
    end
    if #notes > 0 then
        y = Paragraph(d.note, table.concat(notes, "\n"), 0, y, w)
    elseif self.mode == "settings" then
        -- 最后一项没有后继控件，扣掉下拉之间的空隙，避免只为留白生成滚动条。
        y = y-7
    end
    if self.mode == "settings" then
        d.demo:SetDisabled(not design)
    end
    FinishDetail(self, y, item, vis, layout, editable, config and config.layout.alert)
end
function Panel:PaintRows(scrolling)
    if self.locked or not self.list or not self.frame:IsShown() then return end
    if scrolling and tipOwner and tipOwner ~= self.fields.icon then HideSpellTip(tipOwner) end
    local scroll, soundMode = self.list, self.mode == "sound"
    local first = math.floor(scroll:GetVerticalScroll() / ROW_STEP) + 1
    local visible = math.ceil(scroll:GetHeight() / ROW_STEP) + 1
    if scrolling and self.firstRow == first and self.visibleRows == visible then return end
    self.firstRow, self.visibleRows = first, visible
    local rules, width = Rules(), scroll.child:GetWidth()
    for i = 1, math.max(visible, #self.pool) do
        local index = first + i - 1
        local item = i <= visible and self.rows[index]
        local row = self.pool[i]
        if item then
            if not row then row = NewRow(scroll.child); self.pool[i] = row end
            At(row, 0, (index-1)*ROW_STEP, width)
            local vis, audio = Visual(item), Sound(item)
            SelectRow(row, item.uid == self.uid)
            GUI:SetTextColorKey(row.name, row.selected and "color.text.heading" or "color.text.primary")
            local vRoles, aRoles = Audience(item, vis), Audience(item, audio)
            local role = soundMode and aRoles or vRoles
            if not soundMode and audio and aRoles ~= vRoles then role = nil end
            PaintMechanic(row, item, role, vis.view, self.searching, width)
            if row.soundMode ~= soundMode then
                row.soundMode = soundMode
                row.audio:ClearAllPoints()
                row.audio:SetPoint("CENTER", row, "RIGHT", soundMode and COLUMN_B or COLUMN_A, 0)
            end
            row.audio:SetValue(audio and audio.enabled and Includes(aRoles, self.role) or false, true)
            row.audio:SetDisabled(not (Available(item) and audio and rules.Patch))
            local hasVoice = HasVoice(item)
            row.audio:SetShown(hasVoice)
            row.dash:SetShown(not soundMode and not hasVoice)
            row.play:SetShown(soundMode and hasVoice)
            row.play:SetDisabled(not (audio and rules.Preview))
            row.visual:SetShown(not soundMode)
            row.visual:SetDisabled(not (Available(item) and Draft() and HUD.RaidSettings and HUD.RaidSettings.PatchVisual))
            row.visual:SetValue(vis.on and Includes(vRoles, self.role), true)
        elseif row then
            BindSpellIcon(row.spellIcon, nil)
            row.item = nil
            row:Hide()
        end
    end
end

local function AlignScroll(scroll, x, y, w, h)
    At(scroll, x, y, w)
    scroll:SetHeight(h)
    scroll.child:SetWidth(w)
end

function Panel:Layout()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if sw <= 12 or sh <= 12 then return end
    local settings = YUI.Settings
    local scale = self.frame.yuiSettingsScaleRoot and settings.GetWindowScale and settings:GetWindowScale() or 1
    local w = math.max(890, math.min(1120, (sw-36)/scale))
    local h = math.max(465, math.min(650, (sh-48)/scale))
    self.frame:SetScale(math.min(scale, (sw-12)/w, (sh-12)/h))
    if self.locked then
        self.frame:SetSize(490, 300)
        return
    end
    self.frame:SetSize(w, h)
    local rail = math.floor(w*.224)
    local middle = math.floor(w*.38)
    local body = h-102
    At(self.rail, 0, 53, rail); self.rail:SetHeight(body)
    At(self.middle, rail, 53, middle); self.middle:SetHeight(body)
    At(self.right, rail+middle, 53, w-rail-middle); self.right:SetHeight(body)
    At(self.map, 10, 13, rail-20)
    At(self.raidInfo, 14, 50, rail-24)
    AlignScroll(self.nav, 6, 71, rail-20, body-77)
    At(self.search, 10, 12, middle-20)
    At(self.roles, middle-123, 48, 112)
    self.summary:SetWidth(middle-144)
    At(self.columns, 10, 86, middle-28); self.columns:SetHeight(26)
    AlignScroll(self.list, 10, 114, middle-28, body-153)
    AlignScroll(self.detail, 16, DETAIL_INSET, w-rail-middle-42, body-2*DETAIL_INSET)
    self:PaintRows()
end

function Panel:SelectBoss(boss)
    if not boss then return end
    CloseMenu()
    Stop()
    self.boss, self.raid = boss, HUD.RaidCatalog:GetRaid(boss.map)
    self.uid, self.query, self.notice = nil, "", nil
    self.search:SetValue("", true)
    self.list:SetVerticalScroll(0); self.detail:SetVerticalScroll(0)
    self:Filter()
    self:Refresh()
end
function Panel:ScopeChanged()
    HideSpellTip(tipOwner)
    CloseMenu()
    Stop()
    self.notice = nil
    self.list:SetVerticalScroll(0); self.detail:SetVerticalScroll(0)
    self:Filter()
    self:Refresh()
end
function Panel:ChangeMode(mode)
    if self.locked then return end
    if self.mode == mode then return end
    self.mode = mode
    self:ScopeChanged()
end

function Panel:ConfirmReset()
    if self.locked or not self.boss or self.searching then return end
    local dialog = self.confirm
    if not dialog then
        dialog = GUI.Overlay:CreateConfirmDialog(self.frame, {title=T("resetTitle"), confirmText=T("reset"),
            onAccept=function()
                if self.resetBoss == self.boss and self.resetMode == self.mode and self.resetDraft == Draft() then
                    self:Bulk("reset")
                else self:Finish(false, "changed") end
            end})
        dialog:SetPoint("CENTER")
        dialog:SetFrameLevel(self.frame:GetFrameLevel()+30)
        self.confirm = dialog
    end
    self.resetBoss, self.resetMode, self.resetDraft = self.boss, self.mode, Draft()
    dialog:SetMessage(T(self.mode == "settings" and self.resetDraft and "resetBoth" or "resetSound", self.boss.name))
    dialog:Open()
end

function Panel:Build()
    local f = GUI:CreatePanel(UIParent, {name="YUI_HaloRaidPanel", surface="color.surface.popup",
        border="color.popup.border", shadow=true})
    self.frame, self.pool, self.navPool = f, {}, {}
    f:Hide(); f:EnableMouse(true); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(980)
    f:SetPoint("CENTER"); f:SetClampedToScreen(true)
    local logo = YUI.Assets and YUI.Assets.Product and YUI.Assets:Product("yhud", "icons\\logo_32.png")
    self.logo = GUI:CreateIcon(f, {size=26, icon=logo or 134400, crop=false})
    self.logo:SetPoint("LEFT", f, "TOPLEFT", 15, -26)
    self.title = Label(f, "", "font.size.lg", "color.text.heading")
    self.title:SetPoint("LEFT", self.logo, "RIGHT", 8, 0)
    self.title:SetWordWrap(false)
    self.tabs = Form:CreateUnderlineTabs(f, {height=32, width=234, equalWidth=true, gap=4, labelOffsetY=0,
        items={Option("settings", T("settings")), Option("sound", T("soundTitle"))},
        value="settings", set=function(mode) self:ChangeMode(mode) end})
    self.tabs:SetPoint("RIGHT", f, "TOPRIGHT", -52, -26)
    self.moduleLabel = Label(f, T("module"), nil, "color.text.heading")
    self.moduleLabel:SetPoint("LEFT", self.title, "RIGHT", 22, 0)
    local function SetModule(enabled)
        if not f:IsVisible() then return end
        local rules = Rules()
        if not (rules and rules.SetEnabled) then return self:Finish(false, "noSound") end
        if not enabled then Stop() end
        self.writing = true
        local ok = HUD.RaidSettings:SetEnabled(enabled)
        self.writing = nil
        self:Finish(ok)
    end
    local function Enabled() return HUD.RaidSettings:IsEnabled() end
    self.gate = HUD.RaidSettings:CreateEnableGate(f, false, SetModule)
    self.module = Form:CreateSwitch(f, {width=50, height=22, tooltip=T("moduleTip"),
        get=Enabled, motion=false, set=SetModule})
    self.module:SetPoint("LEFT", self.moduleLabel, "RIGHT", 8, 0)
    local function CallerSwitch(rank, nextControl)
        local toggle = Switch(f, function(enabled)
            local sound = YUI.Sound
            if not (sound and sound.SetRaidCallerEnabled) then return self:Finish(false, "noSound") end
            self.writing = true
            local ok = sound:SetRaidCallerEnabled(rank, enabled)
            self.writing = nil
            self:Finish(ok)
        end, T(rank.."Tip"))
        toggle:SetPoint("RIGHT", nextControl, "LEFT", -20, 0)
        local label = Label(f, T(rank))
        label:SetPoint("RIGHT", toggle, "LEFT", -8, 0)
        return toggle, label
    end
    self.assistant, self.assistantLabel = CallerSwitch("assistant", self.tabs)
    self.leader, self.leaderLabel = CallerSwitch("leader", self.assistantLabel)
    self.closeButton = GUI:CreateCloseButton(f, function() self:Close() end)
    self.closeButton:SetPoint("LEFT", self.tabs, "RIGHT", 22, 0)
    GUI:EnableEscapeClose(f, function()
        self:HandleEscape()
        if f:IsShown() then f:EnableKeyboard(true) end
    end)
    self.rail, self.middle, self.right = Box(f), Box(f), Box(f)
    self.map = Drop(self.rail, function()
        local options = {}
        for _, raid in ipairs(HUD.RaidCatalog.raids) do options[#options+1] = Option(raid.map, raid.name) end
        return options
    end, function(map)
        local raid = HUD.RaidCatalog:GetRaid(map)
        if raid then self:SelectBoss(raid.bosses[1]); self.nav:SetVerticalScroll(0) end
    end)
    self.nav = Scroll(self.rail)
    self.raidInfo = Label(self.rail, "", "font.size.sm", "color.text.secondary")
    self.search = Form:CreateEditBox(self.middle, {height=30, placeholder=T("search"), searchPlaceholder=true,
        onChange=function(_, value)
            if value ~= self.query then self.query = value; self:ScopeChanged() end
        end})
    self.search:SetTextInsets(8, 32, 0, 0)
    self.clear = Form:CreateIconButton(self.middle, {size=23, icon=GUI:GetSettingsIcon("x"),
        tooltip=T("clear"), onClick=function()
            self.query = ""; self.search:SetValue("", true); self:ScopeChanged(); self.search:SetFocus()
        end})
    self.clear:SetPoint("CENTER", self.search, "RIGHT", -16, 0)
    self.summary = Label(self.middle, "", nil, "color.text.heading"); self.summary:SetWordWrap(false)
    local filters = {}
    for _, who in ipairs({"ALL","T","H","D"}) do filters[#filters+1] = Option(who, T("filter."..who)) end
    self.roles = Drop(self.middle, filters, function(who) self.role = who; self:ScopeChanged() end)
    self.summary:SetPoint("RIGHT", self.roles, "LEFT", -10, 0)
    self.columns = Box(self.middle, "color.control.bg")
    Label(self.columns, T("ability"), "font.size.sm"):SetPoint("LEFT", 8, 0)
    self.colA = Label(self.columns, "", "font.size.sm")
    self.colB = Label(self.columns, "", "font.size.sm")
    self.colA:SetPoint("CENTER", self.columns, "RIGHT", COLUMN_A, 0)
    self.colB:SetPoint("CENTER", self.columns, "RIGHT", COLUMN_B, 0)
    self.list = Scroll(self.middle)
    self.list:HookScript("OnVerticalScroll", function() self:PaintRows(true) end)
    self.empty = Label(self.list.child, T("empty"), nil, "color.text.secondary")
    self.empty:SetPoint("TOPLEFT", 6, -14)
    self.scope = Label(self.middle, "", "font.size.sm", "color.text.secondary")
    self.scope:SetPoint("BOTTOMLEFT", 10, 14)
    self.batch = {}
    local previous
    for _, action in ipairs({"reset","allOff","allOn"}) do
        local key = action
        local link = Form:CreateTextLink(self.middle, {text=T(key), height=26, width=74,
            onClick=function() if key == "reset" then self:ConfirmReset() else self:Bulk(key) end end})
        if previous then link:SetPoint("RIGHT", previous, "LEFT", -1, 0)
        else link:SetPoint("BOTTOMRIGHT", -8, 6) end
        self.batch[#self.batch+1], previous = link, link
    end
    self.detail = Scroll(self.right)
    self:CreateDetail()
    self.masterLabel = Label(f, T("master"), nil, "color.text.heading")
    self.masterLabel:SetPoint("BOTTOMLEFT", 15, 18)
    self.master = Switch(f, function(on)
        local sound = YUI.Sound
        local prefs = sound and sound.GetPreferences and sound:GetPreferences()
        if not (prefs and sound.SetPreferences) then return self:Finish(false, "noSound") end
        if not on then Stop() end
        prefs.enabled = on
        self.writing = true
        local ok = sound:SetPreferences(prefs)
        self.writing = nil
        self:Finish(ok)
    end, T("masterTip"))
    self.master:SetPoint("LEFT", self.masterLabel, "RIGHT", 9, 0)
    self.prepareMasterLabel = Label(f, T("prepareMaster"), nil, "color.text.heading")
    self.prepareMasterLabel:SetPoint("LEFT", self.master, "RIGHT", 24, 0)
    self.prepareMaster = Switch(f, function(on) self:SetPrepare("enabled", on) end, T("prepareMasterTip"))
    self.prepareMaster:SetPoint("LEFT", self.prepareMasterLabel, "RIGHT", 9, 0)
    self.prepareMaster:SetHitRectInsets(-self.prepareMasterLabel:GetStringWidth()-9, 0, -4, -4)
    self.status = Label(f, "", "font.size.sm", "color.text.secondary")
    self.status:SetPoint("LEFT", self.prepareMaster, "RIGHT", 16, 0)
    self.status:SetWordWrap(true)
    local done = Button(f, T("done"), 84, function() self:Close() end, "accent")
    self.controls = {self.moduleLabel, self.module, self.leader, self.leaderLabel, self.assistant,
        self.assistantLabel, self.tabs, self.rail, self.middle, self.right, self.masterLabel, self.master,
        self.prepareMasterLabel, self.prepareMaster, self.status, done}
    done:SetPoint("BOTTOMRIGHT", -14, 11)
    self.status:SetPoint("RIGHT", done, "LEFT", -12, 0)
    f:SetScript("OnHide", function() self:Release() end)
end

local function ClearPortraits(panel)
    for _, row in ipairs(panel.navPool) do
        if row.portrait and row.modelBoss then
            HUD.RaidPortrait:Clear(row.portrait)
            row.modelBoss, row.modelSurface, row.over = nil, nil, nil
        end
    end
end

function Panel:Refresh()
    if not (self.frame and self.frame:IsShown() and self.raid and self.boss) then return end
    local soundMode, rules = self.mode == "sound", Rules()
    local active = HUD.RaidSettings:IsEnabled()
    self.module:SetValue(active, true)
    local ui = HUD.DesignerUI
    if ui and ui.RefreshRaidModuleToggle then ui:RefreshRaidModuleToggle() end
    if self.locked ~= (not active) then
        self.locked = not active
        if self.locked then ClearPortraits(self) end
        for _, control in ipairs(self.controls) do control:SetShown(active) end
        self.gate:SetShown(not active)
        self:Layout()
    end
    if not active then
        self.title:SetText(T("title"))
        self.gate:Refresh()
        self.search:ClearFocus()
        CloseMenu()
        if self.confirm then self.confirm:Hide() end
        ClearSample(self)
        HideSpellTip(tipOwner)
        return
    end
    self.tabs:SetValue(self.mode, true)
    local label = soundMode and T("soundTitle").."   ›   "..T("category") or T("title")
    self.title:SetText(label)
    local space = self.frame:GetWidth() - 49 - 286 - 2*(20+32+8) - (22+50+8) - 24
        - self.assistantLabel:GetStringWidth() - self.leaderLabel:GetStringWidth() - self.moduleLabel:GetStringWidth()
    if self.title:GetStringWidth() > space then self.title:SetText(T("category")) end
    self.map:SetValue(self.raid.map, true); self.roles:SetValue(self.role, true)
    self.summary:SetText((self.searching and T("results") or self.boss.name).."   "..T("count", #self.rows))
    self.empty:SetShown(#self.rows == 0)
    self.clear:SetShown(self.query ~= "")
    self.colA:SetText(soundMode and HUD:T("designer.sound.preview") or T("audio"))
    self.colB:SetText(T(soundMode and "enabled" or "visual"))
    self.scope:SetText(self.role ~= "ALL" and T("roleScope", T("role."..self.role))
        or T(self.searching and "cross" or "scope"))
    for _, btn in ipairs(self.batch) do btn:SetShown(not self.searching) end
    self.raidInfo:SetText(T("summary", self.raid.players, #self.raid.bosses))
    self:PaintBosses()
    GUI:FitScrollContent(self.list, #self.rows*ROW_STEP)
    self:PaintRows(); self:PaintDetail()
    local sound = YUI.Sound
    self.module:SetDisabled(not (rules and rules.SetEnabled and sound.SetRaidMonitorEnabled))
    local canSet = sound and sound.IsRaidCallerEnabled and sound.SetRaidCallerEnabled
    self.leader:SetValue(canSet and sound:IsRaidCallerEnabled("leader") or false, true)
    self.assistant:SetValue(canSet and sound:IsRaidCallerEnabled("assistant") or false, true)
    self.leader:SetDisabled(not canSet)
    self.assistant:SetDisabled(not canSet)
    local prefs = sound and sound.GetPreferences and sound:GetPreferences()
    self.master:SetValue(prefs and prefs.enabled == true or false, true)
    self.master:SetDisabled(not (prefs and sound.SetPreferences))
    local settings, draft = HUD.RaidSettings, Draft()
    local options = settings:Read(draft ~= nil).prepare
    self.prepareMaster:SetValue(not options or options.enabled ~= false, true)
    self.prepareMaster:SetDisabled(not (draft and settings.PatchPrepare))
    local hint = self.notice and T(self.notice) or not rules and T("noSound")
        or T(prefs and prefs.enabled and "immediate" or "muted")
    if not self.notice then
        hint = hint.."\n"..T(draft and "draft" or "readonly")
    end
    self.status:SetText(hint)
end

function Panel:OnChanged(event)
    if self.writing then return end
    if event == "YUI_SOUND_BINDING_STATUS_CHANGED" then self:PaintDetail(); return end
    CloseMenu()
    if self.confirm and self.confirm:IsShown() then self.confirm:Hide(); self.notice = "changed" end
    if self.role ~= "ALL" then self:Filter() end
    self:Refresh()
end
function Panel:OnResize()
    self:Layout(); self:Refresh()
end
function Panel:OnVolumeChanged(_, name)
    if self.mode == "sound" and self.fields.volume:IsShown() and type(name) == "string"
        and name:lower():match("^sound_.+volume$") then
        self.fields.volume:SetText(VolumeText(self.fields.clip:GetValue()))
    end
end
function Panel:Release()
    self.scaleOwner = nil
    HideSpellTip(tipOwner)
    ClearSample(self)
    Stop()
    ClearPortraits(self)
    if YUI.Event then YUI.Event:OffOwner(self) end
    if self.db then self.db.UnregisterAllCallbacks(self); self.db = nil end
    if self.confirm then self.confirm:Hide() end
    self.resetBoss, self.resetMode, self.resetDraft = nil, nil, nil
    self.search:ClearFocus()
    CloseMenu()
    local settings = YUI.Settings
    if settings and settings.SyncOwnedWindowScale then settings:SyncOwnedWindowScale(self.frame, nil) end
end
function Panel:Close()
    if self.frame then self.frame:Hide() end
end
local function Reveal(scroll, index, step)
    local top, offset = (index-1)*step, scroll:GetVerticalScroll()
    if top < offset then scroll:SetVerticalScroll(top)
    elseif top+step > offset+scroll:GetHeight() then scroll:SetVerticalScroll(top+step-scroll:GetHeight()) end
end
local function RestoreScroll(scroll, offset)
    local limit = math.max(0, scroll.child:GetHeight() - scroll:GetHeight())
    scroll:SetVerticalScroll(math.max(0, math.min(offset, limit)))
end
function Panel:Open(mode, bossId, uid, owner, origin)
    if HUD.IsRaidFaulted and HUD:IsRaidFaulted() then return false end
    local catalog = HUD.RaidCatalog
    if not (catalog and catalog.Ensure and catalog.GetBoss and catalog.GetRaid and catalog.Get
        and GUI.Overlay and GUI.Overlay.CreateConfirmDialog and GUI.Overlay.ShowModalScrim
        and GUI.EnableEscapeClose and Form.CreateUnderlineTabs and Form.CreateTextLink) then return false end
    catalog:Ensure()
    local item = uid and catalog:Get(uid)
    if item and not origin then bossId = item.boss end
    local boss = catalog:GetBoss(bossId or (self.boss and self.boss.boss) or 3344)
    if not bossId and not item and not origin then boss = catalog:DefaultBoss(boss) end
    local first = catalog.raids and catalog.raids[1]
    boss = boss or (first and first.bosses[1])
    local raid = boss and catalog:GetRaid(boss.map)
    if not raid then return false end
    if self.frame and self.frame:IsShown() then self:Close() end
    local ui = HUD.DesignerUI
    if ui and ui.ClearRaidPanelReturn then ui:ClearRaidPanelReturn() end
    self.mode, self.boss, self.raid = mode == "sound" and "sound" or "settings", boss, raid
    self.uid, self.notice, self.scaleOwner = item and item.uid, nil, owner
    self.query, self.role = origin and origin.query or "", origin and origin.role or "ALL"
    if not self.frame then self:Build() end
    local settings = YUI.Settings
    if settings and settings.SyncOwnedWindowScale then settings:SyncOwnedWindowScale(self.frame, owner) end
    self.search:SetValue(self.query, true)
    self:Filter()
    self.locked = nil
    self.frame:Show()
    GUI.Overlay:ShowModalScrim(self.frame)
    self:Refresh()
    if self.locked then
        self.list:SetVerticalScroll(0); self.detail:SetVerticalScroll(0); self.nav:SetVerticalScroll(0)
    elseif origin then
        RestoreScroll(self.nav, origin.nav)
        RestoreScroll(self.list, origin.list)
        RestoreScroll(self.detail, self.item == item and origin.detail or 0)
    else
        self.list:SetVerticalScroll(0); self.detail:SetVerticalScroll(0); self.nav:SetVerticalScroll(0)
        for i, b in ipairs(raid.bosses) do if b == boss then Reveal(self.nav, i, self.bossStep); break end end
        for i, r in ipairs(self.rows) do if r == self.item then Reveal(self.list, i, ROW_STEP); break end end
    end
    if YUI.Event then
        for _, event in ipairs({"YUI_SOUND_RULES_CHANGED","YUI_SOUND_PREFERENCES_CHANGED","YUI_SOUND_PACKS_CHANGED",
            "YUI_SOUND_BINDING_STATUS_CHANGED","YUI_SOUND_ENTRIES_CHANGED"}) do
            YUI.Event:On(event, "OnChanged", self)
        end
        YUI.Event:On("DISPLAY_SIZE_CHANGED", "OnResize", self)
        YUI.Event:On("UI_SCALE_CHANGED", "OnResize", self)
        YUI.Event:On("CVAR_UPDATE", "OnVolumeChanged", self)
        YUI.Event:On("PLAYER_REGEN_DISABLED", "Close", self)
    end
    local product = YUI.Sound and YUI.Sound.storageProductId
    local db = product and YUI.DB and YUI.DB.GetAceDB and YUI.DB:GetAceDB(product)
    if db and db.RegisterCallback and db.UnregisterAllCallbacks then
        self.db = db
        for _, event in ipairs({"OnProfileChanged","OnProfileCopied","OnProfileReset"}) do
            db.RegisterCallback(self, event, "Close")
        end
    end
    return true
end
