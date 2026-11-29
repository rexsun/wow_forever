local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local Security = YUI.API and YUI.API.Security
local Native = { hooked = setmetatable({}, { __mode = "k" }) }
P.NativeTracker = Native

local function InCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function Call(label, fn, ...)
    if Security then return Security.SafeCall("YQuestTracker.Native." .. label, fn, ...) end
    return pcall(fn, ...)
end

local function SetParent(self, root, parent)
    self.changingParent = true
    Call("SetParent", root.SetParent, root, parent)
    self.changingParent = nil
    return root:GetParent() == parent
end

local function OnNativeParentChanged(root)
    if Native.changingParent or Native.root ~= root or root:GetParent() == Native.hiddenParent then return end
    Native.originalParent = nil
    Native.root = nil
    if P.active then P:OnNativeTrackerReleased() end
end

function Native:Release()
    local root = self.root
    if not root then return true end
    if root:GetParent() == self.hiddenParent then
        if InCombat() or not SetParent(self, root, self.originalParent) then return false end
    end
    self.root, self.originalParent = nil, nil
    return true
end

function Native:Acquire()
    local root = _G.ObjectiveTrackerFrame
    if root and self.root == root and root:GetParent() == self.hiddenParent then
        return not root:IsVisible()
    end
    if InCombat() or not self:Release() then return false end
    if not root or not root.GetParent or not root.SetParent or not root.IsVisible
        or (root.IsForbidden and root:IsForbidden()) then return false end

    if not self.hooked[root] then
        if not hooksecurefunc or not Call("ObserveParent", hooksecurefunc, root, "SetParent", OnNativeParentChanged) then
            return false
        end
        self.hooked[root] = true
    end
    if not self.hiddenParent then
        -- A hidden ancestor suppresses both drawing and input, even when a
        -- protected child or the tracker itself is shown again during combat.
        self.hiddenParent = CreateFrame("Frame", nil, UIParent)
        self.hiddenParent:Hide()
    end

    local parent = root:GetParent()
    if not SetParent(self, root, self.hiddenParent) then return false end
    self.root, self.originalParent = root, parent
    return not root:IsVisible()
end
