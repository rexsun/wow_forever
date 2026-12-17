local _, YUI = ...
local Security = YUI.API.Security
local API = {}
YUI.API.KeyBindings = API

-- Only used by the editor. Never enumerate the entire binding table.
local ignored = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true, ESCAPE = true, BUTTON1 = true, BUTTON2 = true,
}

function API.Chord(input)
    if Security.IsSecretValue(input) or type(input) ~= "string" then return end
    local key = input:upper()
    if key == "LEFTBUTTON" or key == "RIGHTBUTTON" then return end
    if key == "MIDDLEBUTTON" then key = "BUTTON3" end
    if ignored[key] or key == "" then return end
    if GetConvertedKeyOrButton then key = GetConvertedKeyOrButton(key) end
    if not key or ignored[key] or (IsKeyPressIgnoredForBinding and IsKeyPressIgnoredForBinding(key)) then return end
    if CreateKeyChordStringUsingMetaKeyState then return CreateKeyChordStringUsingMetaKeyState(key) end
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

function API.Format(key, compact)
    if not key or key == "" then return "" end
    if compact and YUI.API.ActionBar and YUI.API.ActionBar.FormatBindingKey then
        local text = YUI.API.ActionBar:FormatBindingKey(key)
        if text and text ~= "" then return text end
    end
    local text = GetBindingText and GetBindingText(key, false) or key
    local _, count = key:gsub("%u+%-", "")
    return (text:gsub("%-", " + ", count))
end

function API.Blocked()
    if Security.InCombatLockdown() then return "combat" end
    if not (GetCurrentBindingSet and GetBindingKey and GetBindingAction and SetBinding and SaveBindings) then
        return "unavailable"
    end
    local bars = YUI.YActionBar and YUI.YActionBar.Keybinds
    if (bars and bars.GetSessionState and bars:GetSessionState())
        or (QuickKeybindFrame and QuickKeybindFrame:IsShown())
        or (SettingsPanel and SettingsPanel:IsShown()) then return "busy" end
end

local function Context(command)
    if C_KeyBindings and C_KeyBindings.GetBindingContextForAction then
        return C_KeyBindings.GetBindingContextForAction(command)
    end
end

local function Keys(command, context)
    if context ~= nil then return GetBindingKey(command, nil, context) end
    return GetBindingKey(command)
end

function API.Keys(command)
    if GetBindingKey then return Keys(command, Context(command)) end
end

local function Read(key, overrides, context)
    local action
    if context ~= nil then action = GetBindingAction(key, overrides, context)
    else action = GetBindingAction(key, overrides) end
    if Security.IsSecretValue(action) or type(action) ~= "string" then error("unreadable binding") end
    return action
end

local function RoutedCommand(action)
    local name = action:match("^CLICK ([^:]+)")
    local factory = YUI.YActionBar and YUI.YActionBar.SecureFactory
    local button = name and _G[name]
    if button and factory and factory.GetButtonMeta and factory:GetButtonMeta(button) then
        return factory:GetButtonCommand(button)
    end
end

function API.ActionName(command)
    local name = _G["BINDING_NAME_" .. command]
    if name and name ~= "" then return name end
    return (command:gsub("|", "||"))
end

local function Snapshot(command, slot, key)
    local context = Context(command)
    local set = GetCurrentBindingSet()
    if set ~= 1 and set ~= 2 then return nil, "unavailable" end
    local first, second, extra = Keys(command, context)
    -- Never discard a hidden third slot or silently promote a requested secondary key.
    if extra then return nil, "unavailable" end
    if slot ~= 1 and slot ~= 2 or (slot == 2 and not first) then return nil, "changed" end
    local old = slot == 1 and first or second
    local plan = { command = command, context = context, set = set, slot = slot, key = key,
        first = first, second = second, old = old, character = set == 2 }
    if key then
        local action = Read(key, false, context)
        local effective = Read(key, true, context)
        if action == command or key == first or key == second then plan.duplicate = true end
        if action ~= "" and action ~= command then
            plan.conflict = action
            local keys = { Keys(action, context) }
            plan.otherKeys = keys
            local found = false
            for _, other in ipairs(keys) do
                if other == key then found = true
                elseif not plan.alternate then plan.alternate = other end
            end
            if not found then return nil, "unavailable" end
        end
        if effective ~= "" and effective ~= action and effective ~= command and RoutedCommand(effective) ~= action then
            plan.override = effective
        end
    end
    return plan
end

function API.Preview(command, slot, key)
    local reason = API.Blocked()
    if reason then return nil, reason end
    local ok, plan, err = pcall(Snapshot, command, slot, key)
    if not ok then return nil, "unavailable" end
    return plan, err
end

local function Same(a, b)
    return a.context == b.context and a.set == b.set and a.first == b.first and a.second == b.second
        and a.conflict == b.conflict and a.override == b.override and a.duplicate == b.duplicate
        and a.alternate == b.alternate
end

local function Bind(key, command, context)
    local result
    if context ~= nil then result = SetBinding(key, command, context)
    else result = SetBinding(key, command) end
    if result == false or Read(key, false, context) ~= (command or "") then error("binding rejected") end
end

local function Write(plan, rollback)
    local command, context = plan.command, plan.context
    -- Rebuild this command in slot order. Do not reload the player's whole binding set.
    local first, second = Keys(command, context)
    if first then Bind(first, nil, context) end
    if second then Bind(second, nil, context) end
    first, second = plan.first, plan.second
    if rollback then
        if plan.conflict then
            for _, key in ipairs(plan.otherKeys) do
                if Read(key, false, context) == plan.conflict then Bind(key, nil, context) end
            end
            for _, key in ipairs(plan.otherKeys) do Bind(key, plan.conflict, context) end
        end
    else
        if plan.conflict then Bind(plan.key, nil, context) end
        if plan.slot == 1 then first = plan.key else second = plan.key end
    end
    if first then Bind(first, command, context) end
    if second then Bind(second, command, context) end
    local a, b = Keys(command, context)
    if a ~= (first or second) or b ~= (first and second or nil) then error("binding order changed") end
    if SaveBindings(plan.set) == false then error("save failed") end
end

function API.Commit(plan)
    local fresh, err = API.Preview(plan.command, plan.slot, plan.key)
    if not fresh then return false, err end
    if not Same(fresh, plan) then return false, "changed" end
    if fresh.duplicate or not (fresh.key or fresh.old) then return false, "duplicate" end
    if pcall(Write, fresh, false) then return true end
    if not pcall(Write, fresh, true) then return false, "restore_failed" end
    return false, "failed"
end
