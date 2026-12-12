local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.itemBars == true) then return end

local Factory = assert(YAB.SecureFactory)
local Secure = {}
YAB.ItemBarSecure = Secure

local primaries = {}
local controls = setmetatable({}, { __mode = "k" })
local controller
local driverRegistered
local menuUsers = 0
local dragSource, dragChoice
local dragReleaseListener
local suppressSettingsRelease
local hoverPanel, hoverTimer, hoverDeadline
local HOVER_DELAY = 0.45
local HOVER_INTERVAL = 0.05
local COMBAT_CHOICES = 3
local POTION_SLOT = 6
local DRINK_SLOT = 9
local STATE = "yab-item-combat"
local STATE_ATTRIBUTE = "state-" .. STATE
local CONDITIONS = "[combat] combat; peace"

local CLOSE_ON_TRANSITION = [[
    if openPanel then openPanel:Hide(true) end
    openPanel = nil
    dragPanel = nil
    pressedChoice, pressedRevision = nil, nil
]]

local OPEN_PANEL = [[
    if not panel or dragPanel or not self:IsVisible() or self:GetAttribute("item-bar-suspend-menu") or not panel:GetAttribute("has-choices") then return end
    if openPanel == panel and panel:IsShown() then
        if toggle then panel:Hide(true) end
        return
    end
    if openPanel then openPanel:Hide(true) end
    openPanel = panel
    panel:Show(true)
]]

local OPEN_ON_HOVER = [[
    if SecureCmdOptionParse("[combat] combat; peace") ~= "peace" then return end
    local panel = control:GetFrameRef(self:GetName() .. "-menu")
]] .. OPEN_PANEL

local PRIMARY_CLICK = [[
    local mode = SecureCmdOptionParse("[combat] combat; peace")
    if button ~= "RightButton" or down then return end
    if mode ~= "combat" or mode ~= control:GetAttribute("state-yab-item-combat")
        or not self:GetAttribute("item-bar-combat-menu") then return end
    local panel = control:GetFrameRef(self:GetName() .. "-combat-menu")
    local toggle = true
]] .. OPEN_PANEL .. [[
    panel:RegisterAutoHide(0.45)
    panel:AddToAutoHide(panel:GetFrameRef("opener"))
    panel:AddToAutoHide(panel:GetFrameRef("hoverBridge"))
]]

local PANEL_HIDE = [[
    if self:GetAttribute("item-menu-mode") == "combat" then self:UnregisterAutoHide() end
    if openPanel == self then openPanel = nil end
    if dragPanel == self then dragPanel = nil end
    if pressedChoice and pressedChoice:GetParent() == self then pressedChoice, pressedRevision = nil, nil end
    -- An ancestor hiding the panel must also clear its own shown flag.
    self:Hide(true)
]]

local CHOICE_CLICK = [[
    local panel = self:GetParent()
    if button ~= "LeftButton" or not panel:IsVisible() or dragPanel then return false end
    if IsAltKeyDown() then
        pressedChoice, pressedRevision = nil, nil
        return false
    end
    local mode = SecureCmdOptionParse("[combat] combat; peace")
    if mode ~= panel:GetAttribute("item-menu-mode") then return false end
    if down then
        pressedChoice = self
        pressedRevision = self:GetAttribute("item-bar-choice-revision")
        return false
    end
    local matches = pressedChoice == self and pressedRevision == self:GetAttribute("item-bar-choice-revision")
    pressedChoice, pressedRevision = nil, nil
    if not matches then return false end
    if self:GetAttribute("item1") then return nil, true end
]]

local CHOICE_USED = [[
    self:GetParent():Hide(true)
]]

local CHOICE_DRAG = [[
    pressedChoice, pressedRevision = nil, nil
    if kind then return false end
]]

local PIN_DRAG = [[
    local panel = self:GetFrameRef("drag-panel")
    if openPanel == panel and panel:IsVisible() then
        dragPanel = panel
    end
]]

local function InCombat()
    return Factory:InCombat() or (_G.InCombatLockdown and _G.InCombatLockdown())
end

local function IsSecret(value)
    local security = YUI.API and YUI.API.Security
    if security and security.IsSecretValue then return security.IsSecretValue(value) end
    return _G.issecretvalue and _G.issecretvalue(value)
end

local function IsMouseOver(frame)
    local over = frame:IsMouseOver()
    return not IsSecret(over) and over == true
end

local function StopHover(panel)
    if hoverPanel ~= panel then return end
    hoverTimer:Cancel()
    hoverPanel, hoverTimer, hoverDeadline = nil, nil, nil
end

local function CheckHover(timer)
    if timer:IsCancelled() then return end
    local panel = hoverPanel
    if InCombat() or not panel:IsVisible() then
        StopHover(panel)
        return
    end
    if IsMouseOver(panel) or IsMouseOver(panel:GetParent()) or IsMouseOver(panel.itemBarHoverBridge) then
        hoverDeadline = nil
        return
    end
    local now = GetTime()
    hoverDeadline = hoverDeadline or now + HOVER_DELAY
    if now >= hoverDeadline then panel:Hide() end
end

local function StartHover(panel)
    if hoverPanel == panel or InCombat() or not panel:IsVisible() then return end
    if hoverPanel then StopHover(hoverPanel) end
    -- The native driver waits for an inside sample and snapshots the rectangles at open time.
    hoverPanel = panel
    hoverTimer = C_Timer.NewTicker(HOVER_INTERVAL, CheckHover)
end

local function IsInteger(value, min)
    return not IsSecret(value) and type(value) == "number" and value >= min
        and value < math.huge and value % 1 == 0
end

local function SetAttribute(frame, attribute, value)
    if frame:GetAttribute(attribute) ~= value then
        frame:SetAttribute(attribute, value)
    end
end

local function SetShown(frame, shown)
    if frame:IsShown() ~= shown then frame:SetShown(shown) end
end

local function Call(button, callbackName)
    local data = controls[button]
    local owner = data.owner
    local callback = owner.active and owner.callbacks[callbackName]
    if callback then
        return callback(button, owner.record, owner.slotID, data.choice, data.index)
    end
end

local function Enter(button)
    local data = controls[button]
    if not data.hovered and data.owner.active then
        data.hovered = true
        Call(button, "onEnter")
    end
end

local function Leave(button)
    local data = controls[button]
    data.pressedMouse = nil
    if data.hovered then
        data.hovered = nil
        Call(button, "onLeave")
    end
end

local function FinishDrag(target, rejected, before)
    local source, choice = dragSource, dragChoice
    if not source then return end
    dragSource, dragChoice = nil, nil
    local listener = dragReleaseListener
    dragReleaseListener = nil
    if listener then YUI.Event:Off(listener) end
    local data = controls[source]
    local owner = data.owner
    local panel = owner.panel
    if not InCombat() and panel:IsVisible() then
        controller:Execute("dragPanel = nil")
        StartHover(panel)
    end
    local callback = not rejected and owner.active and owner.callbacks.onDragStop
    if callback then callback(source, owner.record, owner.slotID, choice, data.index, target, before) end
end

local function VisibleChoice(button)
    if not button:IsVisible() then return false end
    local alpha = button:GetEffectiveAlpha()
    return not IsSecret(alpha) and alpha > 0
end

local function DropTarget(source)
    local data = controls[source]
    if InCombat() or not VisibleChoice(source) or (_G.GetCursorInfo and _G.GetCursorInfo()) then return end
    local candidate, before = Call(source, "onDragTarget")
    local target = candidate and controls[candidate]
    if candidate ~= source and target and target.owner == data.owner and target.choice
        and dragChoice and target.choice.id ~= dragChoice.id and VisibleChoice(candidate) then
        return target.choice, before
    end
end

local function ReleaseDrag(_, mouseButton)
    if dragSource and mouseButton == "LeftButton" then
        local target, before = DropTarget(dragSource)
        FinishDrag(target, nil, before)
    end
end

function Secure:CancelDrag(button)
    if dragSource and dragSource == button then FinishDrag() end
end

local function StartDrag(button)
    if InCombat() or dragSource then return end
    local data = controls[button]
    local owner = data.owner
    if not owner.active or not owner.callbacks.onDragStart or not data.choice or data.equip or not VisibleChoice(button) then return end
    suppressSettingsRelease = true
    dragSource, dragChoice = button, data.choice
    controller:SetFrameRef("drag-panel", owner.panel)
    controller:Execute(PIN_DRAG)
    StopHover(owner.panel)
    if Call(button, "onDragStart") == false and dragSource == button then
        FinishDrag(nil, true)
    elseif dragSource == button then
        -- This is an internal reorder with no cursor payload, so OnReceiveDrag is not a drop signal.
        dragReleaseListener = YUI.Event:On("GLOBAL_MOUSE_UP", ReleaseDrag, Secure)
    end
end

local function MouseWheel(frame, delta)
    if dragSource or InCombat() then return end
    local button = controls[frame] and frame or frame:GetParent()
    local data = controls[button]
    local owner = data and data.owner
    local callback = owner and owner.active and owner.callbacks.onWheel
    if callback and owner.panel and owner.panel:IsVisible() then
        callback(owner.button, owner.record, owner.slotID, delta)
    end
end

local function Hidden(button)
    Leave(button)
    if dragSource == button then FinishDrag() end
end

local function SettingsClick(button, mouseButton, down)
    if mouseButton ~= "LeftButton" then return end
    if down then
        if not dragSource then suppressSettingsRelease = nil end
        return
    end
    if not _G.IsAltKeyDown() then return end
    -- GLOBAL_MOUSE_UP can finish a reorder before the same release reaches PostClick.
    if not suppressSettingsRelease and not dragSource and not InCombat() and button:IsVisible() then
        Call(button, "onSettings")
    end
    return true
end

local function PrimaryClicked(button, mouseButton, down)
    if SettingsClick(button, mouseButton, down) then return end
    local data = controls[button]
    if not data.gear or dragSource or InCombat() or not button:IsVisible() then return end
    if mouseButton == "LeftButton" then
        if not down and not _G.IsAltKeyDown() then Call(button, "onEquip") end
    elseif mouseButton == "Keybind" then
        local shouldUseOnKeyDown = _G.SecureActionButton_ShouldUseOnKeyDown
        local useOnKeyDown = shouldUseOnKeyDown and shouldUseOnKeyDown(button) == true
        if (down == true) == (useOnKeyDown == true) then Call(button, "onEquip") end
    end
end

local function ChoiceClicked(button, mouseButton, down)
    local data = controls[button]
    if not data.choice or not button:IsVisible() then return end
    if SettingsClick(button, mouseButton, down) or dragSource or InCombat() then return end
    local owner = data.owner
    local callback = mouseButton == "RightButton" and data.choice.kind == "item" and "onDefaultItem"
        or mouseButton == "LeftButton" and data.equip and "onEquip"
    if down then
        data.pressedMouse = callback and mouseButton or nil
        return
    end
    if data.pressedMouse ~= mouseButton then return end
    data.pressedMouse = nil
    if callback and owner.callbacks[callback] then
        local result = Call(button, callback)
        if result == false then return end
        if not InCombat() and owner.panel:IsShown() then owner.panel:Hide() end
    end
end

local function InstallRegularScripts(button, allowDrag)
    button:SetScript("OnEnter", Enter)
    button:SetScript("OnLeave", Leave)
    button:HookScript("OnHide", Hidden)
    if allowDrag then
        button:EnableMouseWheel(true)
        button:SetScript("OnMouseWheel", MouseWheel)
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnDragStart", StartDrag)
        controller:WrapScript(button, "OnDragStart", CHOICE_DRAG)
    end
end

local function EnsureController()
    if not controller then
        local root = Factory:CreateRoot()
        if not root then return nil end
        local ok, frame = pcall(CreateFrame, "Frame", nil, root, "SecureHandlerStateTemplate")
        if not ok or not frame or not (frame.WrapScript and frame.Execute and frame.SetFrameRef) then return nil end
        frame:SetAttribute("_onstate-" .. STATE, CLOSE_ON_TRANSITION)
        frame:HookScript("OnAttributeChanged", function(_, name, value)
            if name == STATE_ATTRIBUTE and value == "combat" then FinishDrag() end
        end)
        controller = frame
    end
    if not driverRegistered then
        if type(_G.RegisterStateDriver) ~= "function" then return nil end
        local ok = pcall(_G.RegisterStateDriver, controller, STATE, CONDITIONS)
        if not ok then return nil end
        driverRegistered = true
    end
    return controller
end

local function WrapPrimaryClick(owner)
    if not owner.clickWrapped then
        controller:WrapScript(owner.button, "OnClick", PRIMARY_CLICK)
        owner.clickWrapped = true
    end
end

local function RegisterMenu(owner)
    if not owner.menuRegistered then
        owner.menuRegistered = true
        menuUsers = menuUsers + 1
    end
end

local function UnregisterMenu(owner)
    if not owner.menuRegistered then return end
    owner.menuRegistered = nil
    menuUsers = menuUsers - 1
    if menuUsers == 0 and driverRegistered and _G.UnregisterStateDriver then
        _G.UnregisterStateDriver(controller, STATE)
        driverRegistered = nil
    end
end

local function CreatePanel(opener, mode)
    local panel = CreateFrame("Frame", nil, opener, "SecureHandlerBaseTemplate")
    panel:Hide()
    panel:EnableMouse(true)
    -- Keep menu choices clickable when they overlap the HUD.
    panel:SetFrameStrata("HIGH")
    panel:SetFrameLevel(opener:GetFrameLevel() + 10)
    panel:SetClampedToScreen(true)
    panel:SetAttribute("item-menu-mode", mode)
    panel:SetFrameRef("opener", opener)
    local bridge = CreateFrame("Frame", nil, panel, "SecureFrameTemplate")
    bridge:EnableMouse(false)
    panel.itemBarHoverBridge = bridge
    panel:SetFrameRef("hoverBridge", bridge)
    controller:WrapScript(panel, "OnHide", PANEL_HIDE)
    if mode == "peace" then panel:HookScript("OnHide", StopHover) end
    panel:HookScript("OnShow", function(shownPanel)
        local owner = controls[opener].owner
        if mode == "peace" and owner.active then StartHover(shownPanel) end
        local callback = owner.active and owner.callbacks.onShowMenu
        if callback then callback(opener, owner.record, owner.slotID, mode == "combat") end
    end)
    local gui = YUI.GUI2
    if gui and gui.CreatePanel then
        local tray = gui:CreatePanel(panel, {
            surface = "color.surface.popup", border = "color.popup.border", radiusKey = "layout.radius.badge",
        })
        tray:SetFrameLevel(panel:GetFrameLevel())
        tray:EnableMouse(false)
        tray:SetAlpha(.76)
        panel.itemBarBackdrop = tray
        local tag = gui:CreateSolidRoundedSurface(panel, {
            surface = "color.surface.popup", radiusKey = "layout.radius.badge", mouse = false,
            frameLevel = panel:GetFrameLevel() + 1,
        })
        tag:SetAlpha(.76)
        panel.itemBarTag = tag
    end
    if mode == "peace" then
        panel:EnableMouseWheel(true)
        panel:SetScript("OnMouseWheel", MouseWheel)
    end
    return panel
end

local function FillButtons(owner, panel, buttons, capacity, combat)
    for index = #buttons + 1, capacity do
        local button = CreateFrame("CheckButton", nil, panel, "SecureActionButtonTemplate")
        button:RegisterForClicks("AnyUp", "AnyDown")
        button:SetAttribute("useOnKeyDown", false)
        button:Hide()
        buttons[index] = button
        controls[button] = { owner = owner, index = index }
        local primaryMeta = Factory:GetButtonMeta(owner.button)
        Factory:SetButtonMeta(button, {
            barId = primaryMeta.barId, index = primaryMeta.index, slotID = owner.slotID,
            choiceIndex = index, itemBarChoice = true, itemBarCombatChoice = combat,
        })
        InstallRegularScripts(button, not combat)
        if not combat then button:SetScript("PostClick", ChoiceClicked) end
        controller:WrapScript(button, "OnClick", CHOICE_CLICK, CHOICE_USED)
    end
end

-- The runtime owns holder layout and registration in BarManager.buttonsByKey.
function Secure:CreatePrimary(record, slotID, callbacks)
    if InCombat() then return nil, "combat" end
    local barId = record.kind or record.barId or record.id
    if not (record.holder and barId and slotID) then return nil, "invalid slot" end
    callbacks = callbacks or {}
    local name = Factory:FrameName("ItemBar", barId, slotID)
    local owner = primaries[name]
    if not owner then
        local ok, button = pcall(CreateFrame, "CheckButton", name, record.holder,
            "SecureActionButtonTemplate")
        if not ok or not button then return nil, "action template unavailable" end
        owner = { button = button, slotID = slotID, buttons = {}, combatButtons = {} }
        primaries[name] = owner
        controls[button] = { owner = owner }
        button:RegisterForClicks("AnyUp", "AnyDown")
        -- Reserve the mouse suffix while *type-Keybind still resolves normally with Alt held.
        for _, attribute in ipairs({ "alt-type1", "alt-ctrl-type1", "alt-shift-type1", "alt-ctrl-shift-type1" }) do
            button:SetAttribute(attribute, "none")
        end
        button:HookScript("PostClick", PrimaryClicked)
        InstallRegularScripts(button, false)
        local bindings = YAB.Keybinds
        local index = callbacks.index or slotID
        local key = bindings and bindings:GetButtonKey(barId, index) or barId .. "." .. tostring(index)
        Factory:SetButtonMeta(button, {
            barId = barId, index = index, slotID = slotID, itemBarPrimary = true, buttonKey = key,
            commandName = "CLICK " .. name .. ":Keybind", keybindClickButton = "Keybind",
        })
        if bindings and bindings.HookButton then bindings:HookButton(button, key) end
    end
    local resume = owner.active == nil
    if owner.button:GetParent() ~= record.holder then
        self:CloseMenu(owner.button)
        owner.button:SetParent(record.holder)
    end
    owner.record = record
    owner.callbacks = callbacks
    owner.active = true
    if resume then SetShown(owner.button, true) end
    return owner.button
end

function Secure:CreateMenu(record, button, capacity, allowCombat)
    if InCombat() then return nil, "combat" end
    local owner = controls[button] and controls[button].owner
    if not (owner and owner.active and owner.button == button and owner.record == record
        and IsInteger(capacity, 0)) then return nil, "invalid menu" end
    if capacity == 0 and not owner.panel then return nil end
    if not EnsureController() then return nil, "secure menu unavailable" end
    local isConsumableBar = Factory:GetButtonMeta(button).barId == "consumables"
    if not owner.panel then
        owner.panel = CreatePanel(button, "peace")
        controller:SetFrameRef(button:GetName() .. "-menu", owner.panel)
        -- The action host keeps the template's native click entry point.
        WrapPrimaryClick(owner)
        controller:WrapScript(button, "OnEnter", OPEN_ON_HOVER)
    end
    RegisterMenu(owner)
    local combatAllowed = isConsumableBar and allowCombat == true
        and (owner.slotID == POTION_SLOT or owner.slotID == "potion")
    if combatAllowed and not owner.combatPanel then
        owner.combatPanel = CreatePanel(button, "combat")
        controller:SetFrameRef(button:GetName() .. "-combat-menu", owner.combatPanel)
        FillButtons(owner, owner.combatPanel, owner.combatButtons, COMBAT_CHOICES, true)
    end
    owner.combatAllowed = combatAllowed
    SetAttribute(button, "item-bar-combat-menu", combatAllowed or nil)
    FillButtons(owner, owner.panel, owner.buttons, capacity, false)
    return owner.panel, owner.buttons, owner.combatPanel, owner.combatButtons
end

local function ItemAction(id)
    if IsInteger(id, 1) then return "item:" .. string.format("%d", id) end
end

function Secure:BindPrimary(button, action)
    if InCombat() then return false, "combat" end
    local data = controls[button]
    if not data or not data.owner.active or data.owner.button ~= button then return false, "invalid primary" end
    local item, gear, meal
    local drinkSlot = data.owner.slotID == DRINK_SLOT
    if action then
        if action.kind == "item" or action.kind == "drink" and drinkSlot then
            item = ItemAction(action.id or action.itemID)
            if item and action.kind == "drink" then
                local food = ItemAction(action.foodID)
                meal = "/use [nocombat] " .. item
                if food and food ~= item then meal = meal .. "\n/use [nocombat] " .. food end
            end
        elseif action.kind == "trinket" then
            local slot = action.id or action.inventorySlot
            if not IsSecret(slot) and (slot == 13 or slot == 14) then item = tostring(slot) end
        elseif action.kind == "gear" then
            gear = IsInteger(action.id or action.setID, 0)
        end
    end
    data.gear = gear
    local actionType = item and "item" or nil
    SetAttribute(button, "item1", item)
    SetAttribute(button, "*item-Keybind", item)
    SetAttribute(button, "type1", actionType)
    SetAttribute(button, "*type-Keybind", actionType)
    if drinkSlot then
        SetAttribute(button, "macrotext2", meal)
        SetAttribute(button, "type2", meal and "macro" or nil)
    end
    return action == nil or actionType ~= nil or gear == true
end

local function BindChoice(button, choice, item, equip)
    local data = controls[button]
    local before = data.choice
    if before ~= choice then
        local oldEntry, newEntry = before and before.entry, choice and choice.entry
        if not (before and choice and (before.id or before.itemID) == (choice.id or choice.itemID)
            and before.kind == choice.kind and data.equip == equip)
            or (oldEntry and oldEntry.guid) ~= (newEntry and newEntry.guid)
            or (oldEntry and oldEntry.slot) ~= (newEntry and newEntry.slot)
            or (oldEntry and oldEntry.bag) ~= (newEntry and newEntry.bag) then
            data.pressedMouse = nil
            data.revision = (data.revision or 0) + 1
            SetAttribute(button, "item-bar-choice-revision", data.revision)
        end
    end
    data.choice = choice
    data.equip = equip
    SetAttribute(button, "item1", item)
    SetAttribute(button, "type1", item and "item" or nil)
    SetShown(button, choice ~= nil)
end

function Secure:BindChoices(button, choices, combatLimit, prepared)
    if InCombat() then return false, "combat" end
    local owner = controls[button] and controls[button].owner
    if not (owner and owner.active and owner.button == button and owner.panel) then
        return false, "menu unavailable"
    end
    choices = choices or {}
    if #choices > #owner.buttons then return false, "menu capacity exceeded" end
    combatLimit = owner.combatAllowed and IsInteger(combatLimit, 0) and math.min(combatLimit, COMBAT_CHOICES) or 0
    local count, combatCount = 0, 0
    for index, child in ipairs(owner.buttons) do
        local choice = choices[index]
        local equip = choice and (choice.kind == "trinket" or choice.kind == "gear" or choice.action == "equip")
        local item = choice and not equip and ItemAction(choice.id or choice.itemID) or nil
        if item or equip then count = count + 1 else choice = nil end
        if dragSource and controls[dragSource].owner == owner then
            local previous = controls[child].choice
            if previous ~= choice and (not previous or not choice or previous.id ~= choice.id or previous.kind ~= choice.kind) then
                FinishDrag()
            end
        end
        BindChoice(child, choice, item, equip)
        if not prepared and item and index <= combatLimit then
            combatCount = combatCount + 1
            BindChoice(owner.combatButtons[combatCount], choice, item)
        end
    end
    if owner.combatAllowed and prepared then
        for index = 1, math.min(#prepared, COMBAT_CHOICES) do
            local choice = prepared[index]
            local item = ItemAction(choice.id or choice.itemID)
            if item then
                combatCount = combatCount + 1
                BindChoice(owner.combatButtons[combatCount], choice, item)
            end
        end
    end
    for index = combatCount + 1, #owner.combatButtons do
        BindChoice(owner.combatButtons[index])
    end
    SetAttribute(owner.panel, "has-choices", count > 0 or nil)
    if count == 0 then SetShown(owner.panel, false) end
    if owner.combatPanel then
        SetAttribute(owner.combatPanel, "has-choices", combatCount > 0 or nil)
        if combatCount == 0 then SetShown(owner.combatPanel, false) end
    end
    return true, count, combatCount
end

function Secure:GetChoice(button)
    local data = controls[button]
    return data and data.choice
end

function Secure:CloseMenu(button)
    if InCombat() then return false, "combat" end
    local data = controls[button]
    if not data then return false, "invalid control" end
    local owner = data.owner
    if owner.panel then SetShown(owner.panel, false) end
    if owner.combatPanel then SetShown(owner.combatPanel, false) end
    return true
end

function Secure:SuspendMenu(button, suspend)
    if InCombat() then return false end
    SetAttribute(button, "item-bar-suspend-menu", suspend and true or nil)
    if suspend then self:CloseMenu(button) end
    return true
end

function Secure:ReleasePrimary(button)
    if InCombat() then return false, "combat" end
    local owner = controls[button] and controls[button].owner
    if not owner or owner.button ~= button then return false, "invalid primary" end
    if not owner.active then return true end
    self:CloseMenu(button)
    if owner.panel then self:BindChoices(button) end
    self:BindPrimary(button)
    SetShown(button, false)
    UnregisterMenu(owner)
    owner.active, owner.record, owner.callbacks = nil, nil, nil
    return true
end
