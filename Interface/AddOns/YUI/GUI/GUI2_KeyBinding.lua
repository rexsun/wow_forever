local YUI = _G.YUI
local GUI = YUI.GUI2
local unpack = unpack or table.unpack
local strings = YUI.Locale:Get("Core")
local dialog
local function L(key)
    return strings["keybind." .. key]
end

-- A stable native CLICK command works even before the product window has been built.
function GUI:RegisterBindingClick(name, title, callback)
    local button = self:CreateButtonFrame(UIParent, { name = name, clicks = "LeftButtonUp", onClick = callback })
    button:SetSize(1, 1)
    button:SetPoint("CENTER")
    button:EnableMouse(false)
    local command = "CLICK " .. name .. ":LeftButton"
    _G["BINDING_NAME_" .. command] = title
    return command
end

local function KeyText(key)
    return key and YUI.API.KeyBindings.Format(key) or L("empty")
end

-- A missed Core script must not prevent the host window from opening.
local function BindingBlocked()
    local api = YUI.API.KeyBindings
    if not api then return "unavailable" end
    return api.Blocked()
end

local function Paint(region, color)
    if type(color) == "table" then
        region.gui2PaintKey = nil
        region:SetColorTexture(unpack(color))
    else
        GUI:SetTexturePaintKey(region, color)
    end
end

local function Fill(parent)
    local fill = GUI:CreateTexture(parent, { layer = "BACKGROUND" })
    fill:SetAllPoints(parent)
    return fill
end

-- A shared dialog may alternate between native and themed launchers.
local function BindingCorners(frame, native, kind, opts)
    if native then
        if frame.SetCornerRadius then frame:SetCornerRadius(0) end
    elseif GUI.InitTextureCorners then
        GUI:InitTextureCorners(frame, frame.fill, opts, kind)
    end
end

local function Label(parent, size, color)
    local label = GUI:CreateText(parent, "", size, color, "CENTER")
    label:SetWordWrap(false)
    return label
end

local function TextWidth(label)
    return label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
end

local function RefreshEntry(button)
    local api = YUI.API.KeyBindings
    local key, secondary
    if api then key, secondary = api.Keys(button.command) end
    local text = api and KeyText(key) or "—"
    button.key, button.secondary = key, secondary
    local cap = button.cap
    if not cap then return end
    local native = button.native
    cap.label:SetText(text)
    if TextWidth(cap.label) > button.maxKeyWidth and key then
        cap.label:SetText(api.Format(key, true))
    end
    cap:SetSize(math.min(button.maxKeyWidth, math.max(46, math.ceil(TextWidth(cap.label)))) + 14, 19)
    if native then
        cap.label.gui2ColorKey = nil
        if key then cap.label:SetTextColor(1, .86, .55)
        else cap.label:SetTextColor(.84, .79, .70) end
    else
        GUI:SetTextColorKey(cap.label, key and "color.text.accent" or "color.text.secondary")
    end
    button:SetWidth(button.prefixWidth + cap:GetWidth() + 4)
end

local function StopListening(button)
    YUI.Event:OffOwner(button)
end

local function Listen(button)
    YUI.Event:OffOwner(button)
    YUI.Event:On("UPDATE_BINDINGS", function() RefreshEntry(button) end, button)
    RefreshEntry(button)
end

local function Describe(plan)
    local API = YUI.API.KeyBindings
    local lines = {}
    if plan.conflict then
        lines[#lines + 1] = L("used"):format(API.ActionName(plan.conflict))
        lines[#lines + 1] = plan.alternate and L("alternate"):format(KeyText(plan.alternate)) or L("only")
    end
    if plan.override then lines[#lines + 1] = L("override"):format(API.ActionName(plan.override)) end
    if not plan.key then
        lines[#lines + 1] = L("remove"):format(KeyText(plan.old))
    elseif plan.old then
        lines[#lines + 1] = L("replace"):format(KeyText(plan.old), KeyText(plan.key))
    end
    return table.concat(lines, "\n")
end

local function Present(plan, reason)
    local d = dialog
    d.plan = plan
    local warning = plan and (plan.conflict or plan.override)
    local status = reason or (plan and (plan.duplicate and "duplicate" or not plan.key and "clear"
        or warning and "warning" or "free")) or "listen"
    d.status:SetText(L(status))
    GUI:SetTextColorKey(d.status, (warning or reason) and "color.text.accent" or "color.text.primary")
    d.detail:SetText(plan and not plan.duplicate and Describe(plan) or "")
    d.scope:SetText(plan and L(plan.character and "character" or "account") or "")
    d.nextKey:SetText(plan and KeyText(plan.key) or L("press"))
    if plan and plan.key and TextWidth(d.nextKey) > 128 then d.nextKey:SetText(YUI.API.KeyBindings.Format(plan.key, true)) end
    d.confirm.label:SetText(L(plan and (not plan.key and "confirm_clear" or plan.conflict and "confirm_replace"
        or plan.override and "confirm_override") or "confirm"))
    local enabled = plan and not plan.duplicate and not reason
    d.confirm:SetEnabled(not not enabled)
    d.confirm:SetAlpha(enabled and 1 or .42)
    d.panel:SetHeight(math.max(234, 167 + d.detail:GetStringHeight()))
end

local function SelectSlot(slot, reason)
    local d = dialog
    local API = YUI.API.KeyBindings
    local first, second = API.Keys(d.command)
    d.slot = first and slot or 1
    for i, button in ipairs(d.slots) do
        local key = i == 1 and first or second
        button.label:SetText(i .. "   " .. KeyText(key))
        if key and TextWidth(button.label) > 125 then button.label:SetText(i .. "   " .. API.Format(key, true)) end
        button:SetEnabled(i == 1 or first ~= nil)
        button:SetAlpha(d.slot == i and 1 or .6)
        GUI:SetBorderColor(button, d.slot == i and "color.border.accent" or "color.border.default")
    end
    d.clear:SetEnabled(d.slot == 1 and first ~= nil or d.slot == 2 and second ~= nil)
    d.clear:SetAlpha(d.clear:IsEnabled() and 1 or .4)
    Present(nil, reason)
end

local function Preview(key)
    Present(YUI.API.KeyBindings.Preview(dialog.command, dialog.slot, key))
end

local function Capture(_, input)
    if input == "ESCAPE" then dialog:Hide(); return end
    local key = YUI.API.KeyBindings.Chord(input)
    if key then Preview(key) end
end

local function Commit()
    local d = dialog
    if not d.plan or d.saving then return end
    d.saving = true
    local ok, reason = YUI.API.KeyBindings.Commit(d.plan)
    d.saving = nil
    if ok then d:Hide()
    else SelectSlot(1, reason) end
end

local function Button(parent, x, y, width, text, onClick)
    local b = GUI:CreateButtonFrame(parent, { clicks = "LeftButtonUp", onClick = onClick })
    b:SetSize(width, 26)
    b:SetPoint(y < 0 and "TOPLEFT" or "BOTTOMLEFT", parent, x, y)
    b.fill = Fill(b)
    GUI:CreateBorder(b, "color.border.default")
    b.label = Label(b, 13, "color.text.primary")
    b.label:SetPoint("LEFT", 4, 0)
    b.label:SetPoint("RIGHT", -4, 0)
    b.label:SetText(text)
    b:SetScript("OnEnter", function()
        b.label.gui2ColorKey = nil
        b.label:SetTextColor(1, .85, .45)
    end)
    b:SetScript("OnLeave", function() GUI:SetTextColorKey(b.label, "color.text.primary") end)
    return b
end

local function Build()
    local d = GUI:CreateFrame(UIParent, { allPoints = true, mouse = true, mouseWheel = true, strata = "FULLSCREEN_DIALOG" })
    d:Hide()
    Fill(d):SetColorTexture(0, 0, 0, .48)
    local panel = GUI:CreateFrame(d, { width = 448, height = 234 })
    d.panel = panel
    panel:SetPoint("CENTER")
    panel.fill = Fill(panel)
    GUI:CreateBorder(panel, "color.border.accent")
    d.title = Label(panel, 16, "color.text.accent")
    d.title:SetPoint("TOP", 0, -13)
    d.slots = {}
    for i = 1, 2 do
        d.slots[i] = Button(panel, 16 + (i - 1) * 142, -44, 136, "", function() SelectSlot(i) end)
    end
    d.nextKey = Label(panel, 13, "color.text.accent")
    d.nextKey:SetPoint("TOPRIGHT", -12, -49)
    d.nextKey:SetSize(132, 18)
    d.status = Label(panel, 14, "color.text.primary")
    d.status:SetPoint("TOPLEFT", 16, -84)
    d.scope = Label(panel, 12, "color.text.secondary")
    d.scope:SetPoint("TOPRIGHT", -16, -85)
    d.detail = GUI:CreateText(panel, "", 13, "color.text.primary", "LEFT")
    d.detail:SetPoint("TOPLEFT", 16, -108)
    d.detail:SetWidth(416)
    d.detail:SetWordWrap(true)
    d.detail:SetSpacing(3)
    d.clear = Button(panel, 16, 15, 114, L("clear"), function() Preview(nil) end)
    d.cancel = Button(panel, 194, 15, 96, L("cancel"), function() d:Hide() end)
    d.confirm = Button(panel, 298, 15, 134, "", Commit)
    d:SetScript("OnKeyDown", Capture)
    d:SetScript("OnMouseDown", Capture)
    d:SetScript("OnMouseWheel", function(_, delta) Capture(nil, delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
    d:SetScript("OnHide", function()
        d:EnableKeyboard(false)
        YUI.Event:OffOwner(d)
        d.owner, d.command, d.plan = nil, nil, nil
    end)
    return d
end

local function CloseDialog()
    dialog:Hide()
end

local function Changed()
    if not dialog.saving then SelectSlot(1, "changed") end
end

function GUI:OpenKeyBinding(owner, command, title, native)
    local reason = BindingBlocked()
    if reason then
        self.Tooltip:Show(owner, { title = L(reason), singleLine = true })
        return false
    end
    self.Tooltip:Hide(owner)
    dialog = dialog or Build()
    local d = dialog
    if d:IsShown() then d:Hide() end
    if not owner.gui2BindingOwner then
        owner.gui2BindingOwner = true
        owner:HookScript("OnHide", function(frame)
            if d.owner == frame then d:Hide() end
        end)
    end
    d.owner, d.command = owner, command
    d.title:SetText(title)
    native = not not native
    local changeStyle = d.native ~= native
    if changeStyle then BindingCorners(d.panel, native, "panel") end
    Paint(d.panel.fill, native and { .15, .12, .09, 1 } or "color.surface.panel")
    for _, btn in ipairs({ d.slots[1], d.slots[2], d.clear, d.cancel, d.confirm }) do
        if changeStyle then BindingCorners(btn, native, "control") end
        Paint(btn.fill, native and (btn == d.confirm and { .46, .05, .035, 1 } or { .23, .18, .12, 1 })
            or (btn == d.confirm and "color.accent.fill" or "color.surface.raised"))
    end
    d.native = native
    SelectSlot(1)
    YUI.Event:On("PLAYER_REGEN_DISABLED", CloseDialog, d)
    YUI.Event:On("UPDATE_BINDINGS", Changed, d)
    d:EnableKeyboard(true)
    d:SetPropagateKeyboardInput(false)
    d:Show()
    return true
end

-- Custom launchers can call OpenKeyBinding directly. Standard entries follow native binding changes.
function GUI:CreateKeyBinding(parent, options)
    local b = self:CreateButtonFrame(parent, { clicks = "LeftButtonUp" })
    b.command, b.title, b.maxKeyWidth = options.command, options.title, options.maxKeyWidth or 100
    b.prefixWidth = 2
    local style = options.style or "full"
    if style ~= "key" and style ~= "setting" then
        b.icon = self:CreateTexture(b, { layer = "ARTWORK" })
        b.icon:SetTexture(self:GetSettingsIcon("keyboard"))
        b.icon:SetSize(19, 19)
        b.icon:SetPoint("LEFT", 2, 0)
        b.prefixWidth = 25
    end
    if style == "full" or style == "setting" then
        b.label = Label(b, 13, "color.text.secondary")
        b.label:SetText(style == "setting" and b.title or L("label"))
        b.label:SetPoint("LEFT", b.prefixWidth, 0)
        b.prefixWidth = b.prefixWidth + math.ceil(b.label:GetStringWidth()) + 7
    end
    b:SetSize(b.prefixWidth, 22)
    if style ~= "icon" then
        local cap = self:CreateFrame(b)
        b.cap = cap
        cap:SetPoint("LEFT", b.prefixWidth, 0)
        cap.fill = Fill(cap)
        self:CreateBorder(cap, "color.border.default")
        cap.label = Label(cap, 13, "color.text.accent")
        cap.label:SetPoint("LEFT", 3, 0)
        cap.label:SetPoint("RIGHT", -3, 0)
    end
    function b:SetNative(native)
        if self.native == native then return end
        self.native = native
        if self.cap then
            local cap = self.cap
            Paint(cap.fill, native and { .17, .13, .085, 1 } or "color.surface.raised")
            if native then
                GUI:SetBorderColor(cap, .55, .42, .25, 1)
                if not cap.bevel and cap.fill.SetGradient and CreateColor then
                    cap.bevel = GUI:CreateTexture(cap, { layer = "BACKGROUND", subLevel = 1 })
                    cap.bevel:SetPoint("TOPLEFT", 1, -1)
                    cap.bevel:SetPoint("BOTTOMRIGHT", -1, 1)
                    cap.bevel:SetColorTexture(1, 1, 1, 1)
                    cap.bevel:SetGradient("VERTICAL", CreateColor(0, 0, 0, .35), CreateColor(1, .78, .44, .16))
                end
                if cap.bevel then cap.bevel:Show() end
            else
                GUI:SetBorderColor(cap, "color.border.default")
                if cap.bevel then cap.bevel:Hide() end
            end
        end
        if self.icon then
            if native then self.icon:SetVertexColor(.88, .76, .55)
            else self.icon:SetVertexColor(GUI:GetColor("color.text.secondary")) end
        end
        if self.label then
            if native then
                self.label.gui2ColorKey = nil
                self.label:SetTextColor(.89, .82, .70)
            else
                GUI:SetTextColorKey(self.label, "color.text.secondary")
            end
        end
        RefreshEntry(self)
        if self.cap then BindingCorners(self.cap, native, "control", options) end
    end
    b:SetNative(options.native == true)
    b:SetScript("OnClick", function()
        if options.beforeOpen then options.beforeOpen() end
        GUI:OpenKeyBinding(b, b.command, b.title, b.native)
    end)
    b:SetScript("OnEnter", function()
        local reason = BindingBlocked()
        if reason == "unavailable" then
            GUI.Tooltip:Show(b, { title = L(reason), singleLine = true })
            return
        end
        local text = KeyText(b.key) .. (b.secondary and " / " .. KeyText(b.secondary) or "")
        GUI.Tooltip:Show(b, { title = b.title, content = function(body)
            body:AddLine(text)
            body:AddLine(L(reason or "change"))
        end })
    end)
    b:SetScript("OnLeave", function() GUI.Tooltip:Hide(b) end)
    b:SetScript("OnShow", Listen)
    b:SetScript("OnHide", StopListening)
    if b:IsVisible() then Listen(b) end
    return b
end
