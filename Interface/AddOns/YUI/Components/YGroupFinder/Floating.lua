local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local Finder, API, GUI = YUI.GroupFinder, YUI.API.GroupFinder, YUI.GUI2
local PRODUCT_ID = YUI:GetAddonProductId(ADDON_NAME, "suite")
local LAYOUT_ID = "groupfinder.listing"
local WIDTH, HEIGHT, ICON_SIZE = 104, 28, 20
local ICON_GAP, COUNT_GAP = 6, 4
local Event = YUI.Event
local panel, pending, listingDirty, capacity, activityNames
local hovering, dragging, layoutBound

local function Profile()
    local db = YUI.DB
    return db and db.GetProfile and db:GetProfile(PRODUCT_ID)
end

function Finder:IsFloatingEnabled()
    local profile = Profile()
    return profile and profile.groupFinderFloating == true or false
end

function Finder:SetFloatingEnabled(enabled)
    local profile = Profile()
    if not profile then return end
    profile.groupFinderFloating = enabled == true
    self:SyncFloating()
end

-- Client animation groups run without a Lua frame driver. Keep them on the
-- icon and count, never on the layout target or the clickable area.
local function Stop(group)
    if group and group:IsPlaying() then group:Stop() end
end

local function StopMotion()
    Stop(panel.breathe)
    Stop(panel.flash)
    Stop(panel.bump)
    if panel.glow then panel.glow:SetAlpha(0) end
    panel.strength = nil
end

local function GlowAnimation(loop)
    local group = panel.glow:CreateAnimationGroup()
    local peak = loop and .30 or .42
    if loop then group:SetLooping("REPEAT") end
    for order = 1, 2 do
        local fade = group:CreateAnimation("Alpha")
        fade:SetOrder(order)
        fade:SetDuration(loop and 1.4 or (order == 1 and .22 or .58))
        fade:SetFromAlpha(order == 1 and 0 or peak)
        fade:SetToAlpha(order == 1 and peak or 0)
        fade:SetSmoothing("IN_OUT")
    end
    return group
end

local function UpdateMotion(changed, reachedFull)
    if not panel or not panel:IsVisible() then return end
    if panel.mode == "idle" then
        if panel.strength then StopMotion() end
        return
    end
    local strength = GUI:ShouldAnimateControl(panel) and GUI:GetMotionStrength() or "off"
    local full = panel.mode == "full"
    if panel.strength ~= strength or panel.motionFull ~= full then
        StopMotion()
        panel.strength, panel.motionFull = strength, full
        if strength == "off" or (full and not reachedFull) then return end
        local intensity = strength == "low" and .50 or strength == "high" and 1 or .75
        if not panel.glow then
            -- Behind the opaque facets, with ordinary alpha blending.
            local glow = GUI:CreateTexture(panel, { width = 28, height = 26, layer = "ARTWORK", subLevel = -1 })
            glow:SetPoint("CENTER", panel.icon)
            glow:SetTexture(YUI.Assets:Component("YGroupFinder", "icons\\title-glow.png"))
            glow:SetAlpha(0)
            panel.glow = glow
        end
        panel.glow:SetVertexColor(.16, 1, full and .55 or .96, intensity)
        if not full then
            panel.breathe = panel.breathe or GlowAnimation(true)
            panel.breathe:Play()
        elseif reachedFull then
            panel.flash = panel.flash or GlowAnimation(false)
            panel.flash:Play()
        end
    end
    if strength == "off" or not changed or panel.mode == "solo" then return end
    if not panel.bump then
        panel.bump = panel.count:CreateAnimationGroup()
        for order = 1, 2 do
            local step = panel.bump:CreateAnimation("Scale")
            step:SetOrder(order)
            step:SetDuration(order == 1 and .14 or .25)
            step:SetSmoothing("IN_OUT")
            if order == 1 then panel.grow = step else panel.shrink = step end
        end
    end
    Stop(panel.bump)
    local scale = strength == "low" and 1.04 or strength == "high" and 1.14 or 1.09
    panel.grow:SetScale(scale, scale)
    panel.shrink:SetScale(1 / scale, 1 / scale)
    panel.bump:Play()
end

local function PositionIcon()
    local down = panel.feedback == "pressed" and GUI:ShouldAnimateControl(panel)
    local offset = down and GUI:GetPixelSize(panel, 1, 1) or 0
    -- Lift the base-heavy triangle slightly. Both text runs follow this anchor.
    panel.icon:SetPoint("LEFT", panel, "LEFT", panel.iconLeft, 1 - offset)
end

local function AlignContent(hasCount)
    local trailing = hasCount and COUNT_GAP + panel.count:GetStringWidth() or 0
    local width = ICON_SIZE + ICON_GAP + panel.label:GetStringWidth() + trailing
    if panel.mode == "idle" and width > WIDTH - 8 then
        -- Prefer the short product name when the localized title is too wide.
        panel.label:SetText(Finder.title)
        width = ICON_SIZE + ICON_GAP + panel.label:GetStringWidth()
    end
    panel.iconLeft = math.max(4, math.floor((WIDTH - width) / 2 + .5))
    PositionIcon()
end

local function Feedback(state)
    if state == panel.feedback then return end
    local pressed = state == "pressed"
    local reposition = pressed or panel.feedback == "pressed"
    panel.feedback = state
    panel.gui2Surface = pressed and "color.control.pressed" or state and "color.control.hover" or "color.surface.popup"
    panel:SetBackdropColor(GUI:GetColor(panel.gui2Surface))
    GUI:SetBorderColor(panel, state and "color.border.accent" or "color.border.strong")
    if reposition then PositionIcon() end
end

local function MotionChanged()
    if panel and panel.feedback == "pressed" then PositionIcon() end
    UpdateMotion(false, false)
end

local function HideDetails()
    if hovering and GUI.Tooltip then GUI.Tooltip:Hide(panel.button) end
    hovering = nil
end

local function Details(body)
    if panel.roles then body:AddLine(panel.roles, "secondary") end
end

local function ShowDetails()
    if dragging or not GUI.Tooltip or not activityNames or not panel:IsVisible() then return end
    if API.IsRestricted() then HideDetails(); return end
    local roles = API.GetListingRoles(panel.members)
    local parts = {}
    if roles then
        for _, key in ipairs({ "tank", "healer", "damage" }) do
            local value = roles[key]
            local name = Finder.L["view.role." .. key]
            if type(value) == "number" then
                parts[#parts + 1] = name .. " " .. value
            elseif value then
                parts[#parts + 1] = name
            end
        end
    end
    local text = table.concat(parts, "  ·  ")
    if hovering and panel.roles == text and panel.tipTitle == activityNames then return end
    hovering, panel.roles, panel.tipTitle = true, text, activityNames
    GUI.Tooltip:Show(panel.button, { title = activityNames, content = text ~= "" and Details or nil })
end

local function Enter()
    if dragging then return end
    Feedback("hover")
    ShowDetails()
end

local function Leave()
    Feedback(nil)
    HideDetails()
end

local function MouseDown(_, key)
    if key == "LeftButton" and not dragging then Feedback("pressed") end
end

local function MouseUp(button, key)
    if key ~= "LeftButton" or dragging then return end
    if button:IsMouseOver() then Feedback("hover") else Leave() end
end

local function CanDrag()
    local layout = YUI.Layout
    return layoutBound and layout.CommitFramePosition and not layout:IsEditing()
        and not YUI.API.Security.InCombatLockdown()
end

local function EndDrag(cancel)
    if not dragging then return end
    local owner = dragging
    dragging = nil
    panel:StopMovingOrSizing()
    panel:SetUserPlaced(false)
    if cancel or owner ~= Profile() or not CanDrag() then
        YUI.Layout:RefreshFrame(LAYOUT_ID)
    else
        YUI.Layout:CommitFramePosition(LAYOUT_ID, panel, "groupfinder-drag")
        if panel.button:IsMouseOver() then Feedback("hover") end
    end
end

local function StartDrag()
    if dragging or not CanDrag() then return end
    Leave()
    -- Drag the actual launcher. Layout's yellow mover belongs to edit mode.
    dragging = Profile()
    if dragging then panel:StartMoving() end
end

local function OnHide()
    EndDrag(true)
    Leave()
    StopMotion()
end

local function CreatePanel()
    local frame = GUI:CreatePanel(UIParent, {
        width = WIDTH, height = HEIGHT, radiusKey = "layout.radius.control",
        surface = "color.surface.popup", border = "color.border.strong",
    })
    frame:Hide()
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("MEDIUM")
    frame.icon = GUI:CreateIcon(frame, {
        icon = YUI.Assets:Component("YGroupFinder", "icons\\minimap.png"), size = ICON_SIZE, crop = false,
    })
    frame.label = GUI:CreateText(frame, "", 13, "color.text.primary", "CENTER")
    frame.count = GUI:CreateText(frame, "", 13, "color.text.rewardHeading", "CENTER")
    frame.label:SetWordWrap(false)
    frame.count:SetWordWrap(false)
    frame.label:SetPoint("LEFT", frame.icon, "RIGHT", ICON_GAP, -2)
    frame.count:SetPoint("LEFT", frame.label, "RIGHT", COUNT_GAP, 0)
    local button = GUI:CreateButtonFrame(frame, {
        allPoints = true, clicks = "LeftButtonUp", onClick = function() Finder:ToggleFromClick() end,
    })
    frame.button = button
    button:SetScript("OnEnter", Enter)
    button:SetScript("OnLeave", Leave)
    button:SetScript("OnMouseDown", MouseDown)
    button:SetScript("OnMouseUp", MouseUp)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", StartDrag)
    button:SetScript("OnDragStop", function() EndDrag(false) end)
    frame:HookScript("OnHide", OnHide)
    frame:HookScript("OnShow", MotionChanged)
    return frame
end

-- The first embedded Core may be owned by another standalone.
local function SavePlacement(_, _, placement)
    local profile = Profile()
    if not profile then return false end
    profile.groupFinderFloatingPlacement = placement
    return true
end

local function Place()
    local layout = YUI.Layout
    if not layout or not layout.RegisterFrame then
        panel:SetPoint("TOP", UIParent, "TOP", 0, -80)
    elseif layoutBound then
        layout:RefreshFrame(LAYOUT_ID)
    else
        layoutBound = layout:RegisterFrame(LAYOUT_ID, {
            frame = panel, title = Finder.title, category = "component", movable = true,
            anchorTargets = { "UIParent" }, snap = true,
            defaultPlacement = {
                version = 2, anchor = { point = "TOP", relative = "UIParent", relativePoint = "TOP" },
                offset = { x = 0, y = -80 },
            },
            placementStorage = {
                get = function() local p = Profile(); return p and p.groupFinderFloatingPlacement end,
                set = SavePlacement, clear = SavePlacement, identity = Profile,
            },
            isEnabled = function() return panel.mode ~= nil end,
            openPluginSettings = function() Finder:OpenSettings() end,
        })
    end
end

local function Hide()
    activityNames, capacity = nil, nil
    if not panel or not panel.mode then return end
    panel:Hide()
    panel.mode, panel.members, panel.limit = nil, nil, nil
    panel.tipTitle, panel.roles = nil, nil
    if layoutBound then YUI.Layout:SetAnchorTargetAvailable(LAYOUT_ID, false) end
end

function Finder:RenderFloating(members)
    if not members then
        activityNames, capacity = nil, nil
        HideDetails()
        if panel then panel.tipTitle, panel.roles = nil, nil end
    end
    local limit = capacity and capacity >= members and capacity or nil
    local mode = not members and "idle" or members == 1 and "solo" or members == limit and "full" or "team"
    if not panel then panel = CreatePanel() end
    local previous = panel.mode
    if previous ~= mode or panel.members ~= members or panel.limit ~= limit then
        local changed = panel.members and panel.members ~= members
        panel.mode, panel.members, panel.limit = mode, members, limit
        if previous ~= mode then
            panel.label:SetText(Finder.L[mode == "idle" and "view.title.function" or "floating." .. mode])
            GUI:SetTextColorKey(panel.count, mode == "full" and "color.state.success" or "color.text.rewardHeading")
        end
        local text = (mode == "idle" or mode == "solo") and "" or limit and (members .. "/" .. limit)
            or string.format(Finder.L["view.formation.short_member_count"], members)
        panel.count:SetText(text)
        AlignContent(text ~= "")
        if not previous then
            Place()
            panel:Show()
        else
            UpdateMotion(changed, mode == "full" and previous ~= mode and previous ~= "idle")
        end
    end
    if hovering or panel.feedback == "hover" then ShowDetails() end
end

-- While the finder is open, share its already-normalized listing and avoid a
-- second set of group listeners, listing reads and activity lookups.
function Finder:RenderFloatingListing(entry)
    if entry then
        capacity = entry.maxMembers
        activityNames = entry.activity ~= "" and entry.activity or self.title
    end
    self:RenderFloating(entry and entry.members)
end

-- Only a live listing (or a restriction hiding one) needs group and combat
-- events. The idle listener can still discover listings created outside YUI.
local Changed
local watching = false
local function WatchGroup(active)
    if watching == active then return end
    watching = active
    if not active then
        Event:OffOwner(WatchGroup)
        return
    end
    for _, event in ipairs({
        "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ROLES_ASSIGNED", "LFG_LIST_ROLE_UPDATE",
        "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "ENCOUNTER_START", "ENCOUNTER_END", "CHAT_MSG_RESTRICTED", "PVP_MATCH_ACTIVE", "PVP_MATCH_COMPLETE",
    }) do Event:On(event, Changed, WatchGroup) end
end

local function Refresh()
    pending = nil
    if not Finder.floatingActive then return end
    if API.IsRestricted() then WatchGroup(true); Finder:RenderFloating(); return end
    if listingDirty then
        listingDirty = nil
        local ids = API.GetOwnActivityIDs()
        WatchGroup(ids ~= nil)
        if not ids then Finder:RenderFloating(); return end
        local names, limit = {}, nil
        for index, id in ipairs(ids) do
            local activity = API.GetActivity(id)
            if activity then names[#names + 1] = activity.name end
            local size = activity and activity.members
            if index == 1 then limit = size elseif limit ~= size then limit = nil end
        end
        capacity = limit
        activityNames = #names > 0 and table.concat(names, ", ") or Finder.title
    end
    if not activityNames then return end
    Finder:RenderFloating(API.GetListingSize())
end

local function Cancel()
    if pending then pending:Cancel(); pending = nil end
    listingDirty = nil
end

Changed = function(event)
    if not Finder.floatingActive then return end
    if (event == "PLAYER_ENTERING_WORLD" or event == "LFG_LIST_AVAILABILITY_UPDATE") and Finder:GetOpenBlockReason() then
        Finder:SyncFloating()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then EndDrag(true) end
    if event == "GROUP_ROSTER_UPDATE" then
        if not activityNames then listingDirty = true end
    elseif event == "PLAYER_ROLES_ASSIGNED" or event == "LFG_LIST_ROLE_UPDATE" then
        if not hovering then return end
    else
        if API.IsRestricted() then Cancel(); WatchGroup(true); Finder:RenderFloating(); return end
        listingDirty = true
    end
    if not pending then pending = C_Timer.NewTimer(0, Refresh) end
end

function Finder:StopFloatingWatch()
    if not self.floatingActive then return end
    self.floatingActive = nil
    Event:OffOwner(Changed)
    WatchGroup(false)
    Cancel()
end

local function RetryFloating()
    Finder:SyncFloating()
end

function Finder:SyncFloating()
    local wanted = self.enabled and self:IsFloatingEnabled()
    local blocked = wanted and self:GetOpenBlockReason() ~= nil
    if self.floatingWaiting and not blocked then
        Event:OffOwner(RetryFloating)
        self.floatingWaiting = nil
    end
    if not wanted or blocked then
        if self.floatingWanted then
            self.floatingWanted = nil
            self:StopFloatingWatch()
            Event:OffOwner(MotionChanged)
            Hide()
            if layoutBound then
                YUI.Layout:UnregisterFrame(LAYOUT_ID)
                layoutBound = nil
            end
        end
        if blocked and not self.floatingWaiting then
            self.floatingWaiting = true
            Event:On("PLAYER_LEVEL_UP", RetryFloating, RetryFloating)
            Event:On("UNIT_LEVEL", RetryFloating, RetryFloating, { unit = "player" })
            Event:On("PLAYER_ENTERING_WORLD", RetryFloating, RetryFloating)
            Event:On("LFG_LIST_AVAILABILITY_UPDATE", RetryFloating, RetryFloating)
        end
        return
    end
    if not self.floatingWanted then
        self.floatingWanted = true
        Event:On("YUI_GUI2_MOTION_CHANGED", MotionChanged, MotionChanged)
    else
        EndDrag(true)
        if layoutBound then YUI.Layout:RefreshFrame(LAYOUT_ID) end
        MotionChanged()
    end
    if self.open then
        self:StopFloatingWatch()
        self:RenderFloatingListing(self:GetOpenListing())
        return
    end
    if not self.floatingActive then
        self.floatingActive = true
        for _, event in ipairs({
            "LFG_LIST_ACTIVE_ENTRY_UPDATE", "LFG_LIST_CENSORED_ACTIVE_ENTRY_UPDATE",
            "LFG_LIST_REVEALED_CENSORED_ACTIVE_ENTRY", "LFG_LIST_AVAILABILITY_UPDATE",
            "PLAYER_ENTERING_WORLD",
        }) do Event:On(event, Changed, Changed) end
    end
    Cancel()
    listingDirty = true
    Refresh()
end
