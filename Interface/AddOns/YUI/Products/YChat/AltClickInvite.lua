local YUI = _G.YUI
local YChat = YUI and YUI.YChat
if not YChat or not (YUI.IsRetail or YUI.IsForever) then return end

local Invite = { enabled = false }
YChat.AltClickInvite = Invite

local Adapter = YChat.Adapter
local Social = YUI.API and YUI.API.Social
local Event = YUI.Event
local CLICK = "OnHyperlinkClick"
local originals = setmetatable({}, { __mode = "k" })
local hoverFrame, hoverLink, armedFrame

local function AltOnly()
    local alt = IsAltKeyDown()
    if not Adapter:IsExplicitlySafeValue(alt) or alt ~= true then return false end
    local shift, ctrl = IsShiftKeyDown(), IsControlKeyDown()
    if not Adapter:IsExplicitlySafeValue(shift) or not Adapter:IsExplicitlySafeValue(ctrl)
        or shift ~= false or ctrl ~= false then return false end
    -- 保留玩家将原生聊天链接操作改绑到 Alt 的选择。
    local modified = IsModifiedClick("CHATLINK")
    return Adapter:IsExplicitlySafeValue(modified) and not modified
end

local function CanHandle(frame)
    return Invite.enabled and YChat.runtimeEnabled and not YChat.runtimeBlocked
        and not YChat.lifecycleDisablePending and Adapter.tooltipEnabled
        and Adapter:GetRestrictionState() == "OPEN"
        and Adapter:IsTrustedSupportedFrame(frame)
        and AltOnly()
end

local function ReadClick(frame)
    if Adapter:CanCallProtected(frame) ~= true then return nil end
    local ok, script = pcall(frame.GetScript, frame, CLICK)
    if ok and Adapter:IsExplicitlySafeValue(script) and type(script) == "function" then
        return script
    end
end

local OnClick, Disarm
local function TryInvite(frame, link, button)
    if frame ~= hoverFrame or frame ~= armedFrame
        or not Adapter:IsExplicitlySafeValue(button) or button ~= "LeftButton"
        or not Adapter:IsExplicitlySafeValue(link) or link ~= hoverLink
        or not CanHandle(frame) or ReadClick(frame) ~= OnClick
        or Adapter:RefreshRestrictionState() ~= "OPEN" then return false end

    -- 战网昵称可能是受保护的显示标记，身份只取链接里的账号 ID。
    local account = link:match("^BNplayer:[^:]+:([^:]+)") or link:match("^BNplayerCommunity:[^:]+:([^:]+)")
    if account then
        return account:match("^%d+$") and Social.InviteLinkedBNetFriend(tonumber(account))
    end

    -- 只读真实链接的首个字段，保留跨服后缀和无限服姓氏。显示名可能被缩写或染色。
    local name = link:match("^player:([^:]+)") or link:match("^playerCommunity:([^:]+)")
    if not name or name:find("[%c|%[%]]") or name:find("^%s") or name:find("%s$") then
        return false
    end
    local grouped = Social.IsSelfOrGroupMember(name)
    if grouped == nil then return false end
    if not grouped then Social.InviteUnit(name) end
    return true
end

OnClick = function(frame, link, text, button, ...)
    local original = originals[frame]
    if Invite.restorePending then Disarm() end
    local ok, handled = pcall(TryInvite, frame, link, button)
    if ok and handled then return end
    return original(frame, link, text, button, ...)
end

-- 仅还原仍归本模块所有的脚本。若其他控制器后来包装了它，保留原回调供其透传。
Disarm = function()
    local frame = armedFrame
    if not frame then return end
    Invite.restorePending = true
    local current = ReadClick(frame)
    if not current then return end
    if current == OnClick then
        if not pcall(frame.SetScript, frame, CLICK, originals[frame]) then return end
        originals[frame] = nil
    end
    Invite.restorePending = false
    armedFrame = nil
end

function Invite:RetryRestore()
    if self.restorePending then Disarm() end
end

function Invite:ClearHover(frame)
    if frame and frame ~= hoverFrame then return end
    hoverFrame, hoverLink = nil, nil
    Disarm()
end

function Invite:OnModifierChanged()
    local frame = hoverFrame
    if not frame then return end
    local safe, allowed = pcall(CanHandle, frame)
    if not safe or not allowed then
        Disarm()
        return
    end
    if armedFrame then return end
    local original = ReadClick(frame)
    if not original or original == OnClick
        or (originals[frame] and originals[frame] ~= original) then return end
    if pcall(frame.SetScript, frame, CLICK, OnClick) then
        originals[frame], armedFrame = original, frame
    end
end

function Invite:OnEnter(frame, link)
    self:ClearHover()
    if not self.enabled or not Adapter.tooltipEnabled or Adapter:GetRestrictionState() ~= "OPEN"
        or not Adapter:IsExplicitlySafeValue(link) or type(link) ~= "string"
        or not (link:find("^player:") or link:find("^playerCommunity:")
            or link:find("^BNplayer:") or link:find("^BNplayerCommunity:"))
        or not Adapter:IsExplicitlySafeValue(frame)
        or not Adapter:IsTrustedSupportedFrame(frame) then return end
    hoverFrame, hoverLink = frame, link
    self:OnModifierChanged()
end

function Invite:SetEnabled(enabled, source)
    if source == "profile-changed" or source == "entering-world" or not enabled then
        self:ClearHover()
    end
    if self.enabled == enabled then return true end
    if enabled then
        if not Event or not Social or not Social.IsSelfOrGroupMember or not Social.InviteUnit then
            return false, "alt-click-invite-unavailable"
        end
        Event:On("MODIFIER_STATE_CHANGED", "OnModifierChanged", self)
    else
        Event:OffOwner(self)
    end
    self.enabled = enabled
    return true
end
