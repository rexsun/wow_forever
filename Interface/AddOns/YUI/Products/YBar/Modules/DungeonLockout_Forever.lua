local YUI = _G.YUI
if not YUI.IsForever then return end

local YBar, Security = YUI.YBar, YUI.API.Security
local System, Unit, Visibility = YUI.API.System, YUI.API.Unit, YUI.API.Visibility
local Info, Model = YBar.InfoModule, YBar.DungeonLockoutModel
local L = YUI.Locale:Get("YBar")
local Module = YBar.Module:New("DungeonLockout")
Module.defaultIcon = "atlas:dungeon"
Module.preserveValueColor = true
Module.CreateBarItem = Info.Create

local colors = {
    full = "color.badge.orange",
    denied = "color.state.error",
    unknown = "color.state.error",
}
local SAFE_RED, SAFE_GREEN, SAFE_BLUE = 0x42 / 255, 1, 0x41 / 255

local function Now()
    return System.GetServerTime() or time()
end

local function CountdownParts(seconds)
    seconds = math.max(0, math.ceil(seconds))
    return math.floor(seconds / 60), seconds % 60
end

function Module.FormatCountdown(seconds)
    return ("%02d:%02d"):format(CountdownParts(seconds))
end

local function IsPublicString(value)
    return not Security.IsSecretValue(value) and type(value) == "string" and value ~= ""
end

local function ResetName(text)
    local template = _G.INSTANCE_RESET_SUCCESS
    if IsPublicString(template) then
        local first, last = template:find("%%s")
        if not first then first, last = template:find("%%1%$s") end
        if first then
            local prefix, suffix = template:sub(1, first - 1), template:sub(last + 1)
            if text:sub(1, #prefix) == prefix and (#suffix == 0 or text:sub(-#suffix) == suffix) then
                return text:sub(#prefix + 1, #text - #suffix):match("^%s*(.-)%s*$")
            end
        end
    end
    text = text:gsub("。$", ""):gsub("%.$", "")
    local name = text:match("^(.+)已被重置$") or text:match("^(.+)已经重置$") or text:match("^(.+)已經重置$")
    return name and name:match("^%s*(.-)%s*$")
end

local function IsDenial(errorType, text)
    if not Security.IsSecretValue(errorType) and type(errorType) == "number" and _G.GetGameMessageInfo then
        local ok, messageKey = pcall(_G.GetGameMessageInfo, errorType)
        if ok and IsPublicString(messageKey) and messageKey == "ERR_TOO_MANY_INSTANCES" then return true end
    end
    if not IsPublicString(text) then return false end
    local native = _G.ERR_TOO_MANY_INSTANCES
    return (IsPublicString(native) and text == native)
        or text:find("进入副本次数过多", 1, true) ~= nil
        or text:find("进入副本的次数过多", 1, true) ~= nil
        or text:find("進入副本次數過多", 1, true) ~= nil
        or text:find("進入副本的次數過多", 1, true) ~= nil
end

local excludedMaps = {
    [30] = true, [489] = true, [529] = true, [566] = true, [607] = true,
    [628] = true, [726] = true, [727] = true, [761] = true, [968] = true,
    [998] = true, [1105] = true,
}
local excludedNames = { "法师塔", "法師塔", "Mage Tower" }

local function IsDungeon(kind, map, name)
    if kind ~= "party" or excludedMaps[map] then return false end
    for _, excluded in ipairs(excludedNames) do
        if name:find(excluded, 1, true) then return false end
    end
    return true
end

function Module:GetDisplayDB()
    local db = Info.DB(self)
    if not db.display then db.display = "text" end
    return db
end

function Module:GetSettingsIcon() return self.defaultIcon end
function Module:GetWidth() return self.width or 60 end

function Module:GetStatusText(now)
    if self.deadline then return L["lockout.bar.full"], Module.FormatCountdown(self.deadline - now) end
    if self.state == "unknown" then
        return L["lockout.bar.full"], L["lockout.bar.unknown"]
    end
    if self.singleExpiry then
        return L["lockout.bar.normal"], ("%d/%d (%02d:%02d)"):format(self.used, Model.Limit, CountdownParts(self.singleExpiry - now))
    end
    return L["lockout.bar.normal"], ("%d/%d"):format(math.min(self.used or 0, Model.Limit), Model.Limit)
end

local function FormatSummary(now, state, used, deadline, recounting)
    if deadline then
        local seconds = math.max(0, math.ceil(deadline - now))
        local status = state == "denied" and L["lockout.summary.denied"] or L["lockout.summary.full"]
        return L["lockout.summary.estimate"]:format(status, date("%H:%M", deadline),
            math.floor(seconds / 60), seconds % 60)
    end
    if state == "unknown" or state == "full" then return L["lockout.summary." .. state] end
    if recounting then return L["lockout.summary.recount"] end
    local text = state == "retry" and L["lockout.summary.retry"] or L["lockout.summary.normal"]
    return text:format(Model.Limit - math.min(used or 0, Model.Limit))
end

function Module:GetSummary(now, recovered)
    return FormatSummary(now, recovered and "retry" or self.state, self.used, self.deadline, self.recounting)
end

function Module:GetReservedTextWidth(font, size, flags)
    if not self.deadline and not self.singleExpiry then return 0 end
    local label = self.singleExpiry and L["lockout.bar.normal"] or L["lockout.bar.full"]
    local cache = self.countdownWidth
    if cache and cache.font == font and cache.size == size and cache.flags == flags and cache.label == label then
        return cache.width
    end
    if not self.measurement then
        self.measurement = YBar:CreateThemedText(self.frame, { wordWrap = false })
        self.measurement:Hide()
    end
    local measure = self.measurement
    if measure:SetFont(font, size, flags) == false then return 0 end
    measure:SetText(self.singleExpiry and ("%s%d/%d (:)"):format(label, self.used, Model.Limit) or label .. ":")
    local width = measure:GetStringWidth()
    if width <= 0 then return 0 end
    local digitWidth = 0
    for digit = 0, 9 do
        measure:SetText(tostring(digit))
        digitWidth = math.max(digitWidth, measure:GetStringWidth())
    end
    width = math.ceil(width + 4 * digitWidth + 4)
    self.countdownWidth = { font = font, size = size, flags = flags, label = label, width = width }
    return width
end

function Module:RenderBar(now)
    if not self.frame then return end
    local label, value = self:GetStatusText(now)
    Info.Display(self, value, self.defaultIcon, label, 4)
    local status = self.frame.statusText
    local color = colors[self.state] or (self.recounting and "color.text.secondary")
        or (self.used == 1 and "color.state.warning" or nil)
    if color then
        if status.gui2ValueColorKey ~= color then YBar:SetStatusTextColor(status, color) end
    else
        local raw = status.gui2ValueRawColor
        if not raw or raw[1] ~= SAFE_RED or raw[2] ~= SAFE_GREEN or raw[3] ~= SAFE_BLUE or raw[4] ~= 1 then
            YBar:SetStatusTextRawColor(status, SAFE_RED, SAFE_GREEN, SAFE_BLUE, 1)
        end
    end
end

function Module:UpdateBarItem()
    local now = Now()
    self:RenderBar(now)
    if self.details and self.details:IsShown() then self:ApplyDetailsAppearance() end
    if (self.suspendedConfirmation or (self.confirmation and self.confirmation.visit))
        and Info.DB(self).confirmVisits == false then
        self:CloseVisitConfirmation()
    end
    if self.active then self:Schedule(now) end
end

function Module:CancelTimer(key)
    local timer = self[key]
    if timer then
        timer:Cancel()
        self[key] = nil
    end
end

function Module:Schedule(now, showing)
    local visible = self.frame and self.frame:IsVisible() and (showing or self.frame:GetAlpha() > 0)
    local wake = self.nextChange
    local countdown = self.deadline or self.singleExpiry
    if visible and ((countdown and self.display ~= "icon") or (self.hovered and next(self.tooltipDeadlines))) then
        wake = math.min(countdown or math.huge, wake or math.huge, now + 1)
    end
    if not wake or not self.active then
        self:CancelTimer("timer")
        self.wake = nil
        return
    end
    if self.timer and self.wake == wake then return end
    self:CancelTimer("timer")
    self.wake = wake
    self.timer = C_Timer.NewTimer(math.max(0.05, wake - now), self.tick)
end

function Module:OnBarDisplayChanged(showing)
    if not self.active then return end
    local now = Now()
    if showing then
        self:RenderBar(now)
    else
        self:OnLeave()
        self:CloseVisitConfirmation()
    end
    self:Schedule(now, showing)
end

function Module:CreateTick()
    local tick
    tick = function()
        if self.tick ~= tick then return end
        self.timer, self.wake = nil, nil
        if not self.active then return end
        local timeNow = Now()
        if self.nextChange and timeNow >= self.nextChange then
            self:Refresh(timeNow, "clock")
        else
            self:Draw(timeNow)
            self:Schedule(timeNow)
        end
    end
    return tick
end

function Module:Draw(now, changed)
    local barCountdown = (self.deadline or self.singleExpiry) and self.display ~= "icon"
    if self.frame and self.frame:IsVisible() and (changed or (barCountdown and self.frame:GetAlpha() > 0)) then
        if not changed and (self.measuredReservedWidth or 0) > 0
            and self.measuredReservedWidth + 1 <= self.maxWidth and not self.reservedWidthPending then
            -- The reserved width already accommodates every countdown value.
            local _, value = self:GetStatusText(now)
            if self.text ~= value then
                self.text = value
                YBar:SetBarItemText(self.frame.text, value)
            end
        else
            self:RenderBar(now)
        end
    end
    if self.hovered then self:UpdateTicketTooltip(now, changed) end
    if changed and self.details and self.details:IsShown() then self:RefreshDetails(now) end
end

function Module:Refresh(now, cause)
    local previous = self.state
    local confirmed = cause == "confirmed_entry"
    self.state, self.used, self.deadline, self.nextChange, self.singleExpiry =
        Model.Snapshot(self.store, now, confirmed or cause == "correction")
    local recountUntil = Model.GetRecountDeadline(self.store, now)
    self.recounting = recountUntil ~= nil
    if self.recounting then
        self.nextChange = math.min(self.nextChange or recountUntil, recountUntil)
    elseif self.store.recountUntil ~= nil then
        self.store.recountUntil = nil
    end
    self:Draw(now, true)
    self:Schedule(now)
    if cause == "denial" then
        self:Notify("denial", now)
        self:Announce("limit")
    elseif cause == "exit" and self.state == "full" then
        self:Announce("limit")
    elseif (cause == "entry" or confirmed) and previous ~= "full" and self.state == "full" then
        self:Notify("full", now)
    elseif cause == "clock" and (previous == "denied" or previous == "full")
        and (self.state == "normal" or self.state == "retry") then
        self:Notify("recovered", now)
        self:Announce("recovered")
    end
    if self.state == "normal" or self.state == "retry" then
        self.announcedParties, self.store.warnedCharacter = nil, nil
    end
end

function Module:SyncZone()
    if not self.active or not self.store then return end
    local character = Unit.UnitGUID("player")
    if not IsPublicString(character) then return end
    self.character = character
    local kind, difficulty, map, name = System.GetCombatLogContext()
    if not kind then return end
    if kind == "party" and (type(map) ~= "number" or map <= 0 or not IsPublicString(name)) then return end
    local inInstance
    if kind == "none" then
        inInstance = Visibility.Read("instance")
        if inInstance ~= false then return end
    end
    local ghost = Unit.IsDead("player")
    if not ghost and _G.UnitIsDeadOrGhost then
        local ok, dead = pcall(_G.UnitIsDeadOrGhost, "player")
        if not ok then return end
        ghost = Security.SafeBoolean(dead)
        if ghost == nil then return end
    end
    local fromOutside = self.outside
    self.outside = kind == "none" and inInstance == false
    if difficulty == 0 then difficulty = nil end
    local counted = IsDungeon(kind, map, name)
    local baseline = self.zoneBaseline
    self.zoneBaseline = nil
    if baseline == "clear" then
        self.dungeon = counted and { map = map, name = name, difficulty = difficulty } or nil
        self.skipTrackedExit = counted
        return
    end
    local dungeon, now = self.dungeon, Now()
    local left, finishedRun
    -- Release at the graveyard is not a completed run. Keep its open record
    -- across the loading screen (and reloads), even when it lasts over an hour.
    if not counted and ghost then
        self.corpseRun = true
    elseif not ghost then
        if not counted and not dungeon and (baseline == "restore" or self.corpseRun) then
            left = Model.FinishVisit(self.store, character, now)
        end
        self.corpseRun = nil
    end
    if dungeon and (not counted or dungeon.name ~= name) then
        if self.outside then self:SuspendVisitConfirmation() else self:CloseVisitConfirmation() end
        if not self.skipTrackedExit and not ghost then
            finishedRun = self.outside and not baseline and self.visit and self.visit.inside and Model.IsActive(self.visit, now)
            Model.Leave(self.store, character, dungeon, now)
            left = true
        end
        self.dungeon, dungeon, self.visit, self.enteredAsGhost = nil, nil, nil, nil
        self.skipTrackedExit = nil
    end
    if dungeon then
        -- Loading can publish different IDs for the same uninterrupted visit.
        difficulty = difficulty or dungeon.difficulty
        if dungeon.map ~= map or dungeon.difficulty ~= difficulty then
            dungeon.map, dungeon.difficulty = map, difficulty
            if self.visit then Model.UpdateVisitIdentity(self.visit, dungeon) end
        end
    end
    if counted and (not dungeon or (self.enteredAsGhost and not ghost)) then
        local reviving = self.enteredAsGhost and not ghost
        self.dungeon = dungeon or { map = map, name = name, difficulty = difficulty }
        self.enteredAsGhost = ghost
        local restoring = baseline == "restore"
        local visitParties = fromOutside and not dungeon and not restoring and not ghost and self.visitParties or nil
        local visit, previousVisit, change = Model.Enter(self.store, character, self.dungeon, now,
            restoring, ghost, visitParties, self.party, reviving)
        local suspended = self.suspendedConfirmation
        if not ghost then self.suspendedConfirmation = nil end
        self.visit = visit
        if visit then
            self.visitParties[visit] = self.party or false
            self:Refresh(now, change)
            if suspended and (suspended.visit == visit or previousVisit and suspended.previousVisit == previousVisit)
                and Model.CanConfirm(suspended.visit, now) then
                self:ShowVisitConfirmation(suspended.visit, suspended.deadline)
            elseif visitParties and change == "review" then
                self:ShowVisitConfirmation(visit)
            end
            return
        end
        self.skipTrackedExit, self.enteredAsGhost = true, nil
    end
    if left then self:Refresh(now, finishedRun and "exit" or nil) end
end

-- A roster can be published before GROUP_JOINED supplies the home party ID.
-- Count the first five-person roster once, even if a member is later replaced.
function Module:CheckPartyFilled(baseline)
    if self.partyFilled or self.party == false or not GetNumGroupMembers then return end
    if Security.SafeNumber(GetNumGroupMembers(LE_PARTY_CATEGORY_HOME)) ~= 5 or not self:CanAnnounce() then return end
    self.partyFilled = true
    if not baseline and (self.state == "full" or self.state == "denied") then
        -- The roster can arrive before PLAYER_ENTERING_WORLD restores the warning.
        if self.store.warnedCharacter and self.store.warnedCharacter == self.character then return end
        self:Announce("limit")
    end
end

function Module:OnEvent(event, first, second)
    if event == "GROUP_ROSTER_UPDATE" then
        self:CheckPartyFilled()
        return
    end
    if event == "GROUP_JOINED" or event == "GROUP_FORMED" or event == "GROUP_LEFT" then
        local category = Security.SafeNumber(first)
        if category and category == _G.LE_PARTY_CATEGORY_HOME and IsPublicString(second) then
            local sent = self.announcedParties
            if not self.party and sent and sent[true] then
                sent[second], sent[true] = true, nil
            end
            if event == "GROUP_LEFT" then
                if not self.party or self.party == second then
                    -- Wait for the new ID before trusting a late five-person roster.
                    self.party, self.partyFilled, self.store.warnedCharacter = false, nil, nil
                end
            else
                if self.party ~= nil and self.party ~= second then
                    self.partyFilled = nil
                    self.store.warnedCharacter = sent and sent[second] and self.character or nil
                end
                self.party = second
                self:CheckPartyFilled()
            end
        end
        return
    end
    if event == "CHAT_MSG_SYSTEM" or event == "UI_ERROR_MESSAGE" then
        if not self.character then return end
        local errorType, message
        if event == "UI_ERROR_MESSAGE" then errorType, message = first, second else message = first end
        if IsDenial(errorType, message) then
            local now = Now()
            if Model.Deny(self.store, self.character, now) then self:Refresh(now, "denial") end
        elseif event == "CHAT_MSG_SYSTEM" and IsPublicString(message) then
            local name = ResetName(message)
            if name and name ~= "" then
                local now = Now()
                local record, ended = Model.Reset(self.store, self.character, name, now)
                if ended then
                    self:Refresh(now)
                elseif record and self.details and self.details:IsShown() and self.details.history then
                    self:RefreshDetails(now)
                end
            end
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        self:CancelTimer("zoneTimer")
        local login, reload = Security.SafeBoolean(first), Security.SafeBoolean(second)
        if login or reload then
            self:CloseVisitConfirmation()
            self:CheckPartyFilled(true)
            self.zoneBaseline = self.zoneBaseline or "restore"
        elseif login == false and reload == false then
            self.zoneBaseline = nil
        end
        self:SyncZone()
        -- Only a UI reload can resume a warning. Never save a party GUID or
        -- inherit another character's warning on a fresh login.
        -- The roster may still be loading. Check chat eligibility only at send time.
        if reload and self.character and self.store.warnedCharacter == self.character then
            self.announcedParties = self.announcedParties or {}
            self.announcedParties[self.party or true] = true
        elseif login then
            self.store.warnedCharacter = nil
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if self.reservedWidthPending then self:UpdateBarItem() end
    elseif not self.zoneTimer then
        self.zoneTimer = C_Timer.NewTimer(0, function()
            self.zoneTimer = nil
            self:SyncZone()
        end)
    end
end

function Module:AttachRuntime()
    if self.active or not self.frame then return end
    local global = YUI.DB:GetGlobal("ybar")
    if type(global) ~= "table" then return end
    if type(global.dungeonLockout) ~= "table" then global.dungeonLockout = {} end
    self.store = Model.Bind(global.dungeonLockout)
    self.visitParties = setmetatable({}, { __mode = "k" })
    self.active = true
    self.tick = self:CreateTick()
    local now = Now()
    Model.Prune(self.store, now)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_ALIVE", "PLAYER_UNGHOST",
        "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "PLAYER_REGEN_ENABLED", "GROUP_JOINED", "GROUP_FORMED", "GROUP_LEFT",
        "GROUP_ROSTER_UPDATE" }) do
        YUI.Event:On(event, "OnEvent", self)
    end
    if not self.visibilityHooked then
        self.visibilityHooked = true
        self.frame:HookScript("OnShow", function()
            if self.active then self:Refresh(Now()) end
        end)
        self.frame:HookScript("OnHide", function()
            self:OnLeave()
            self:ClearNotices()
            self:CloseVisitConfirmation()
            if self.active then self:Schedule(Now()) end
        end)
    end
    self.zoneBaseline = "restore"
    self:CheckPartyFilled(true)
    self:SyncZone()
    self:Refresh(now)
end

function Module:DetachRuntime()
    self.active, self.dungeon, self.enteredAsGhost, self.character = nil, nil, nil, nil
    self.store, self.visit, self.skipTrackedExit, self.corpseRun = nil, nil, nil, nil
    self.visitParties, self.party, self.outside = nil, nil, nil
    self.partyFilled, self.announcedParties = nil, nil
    self.zoneBaseline = nil
    self.state, self.used, self.deadline, self.nextChange, self.singleExpiry = nil, nil, nil, nil, nil
    self.recounting = nil
    self:CancelTimer("timer")
    self:ClearNotices()
    self:CancelTimer("zoneTimer")
    self.wake, self.tick = nil, nil
    YUI.Event:OffOwner(self)
    self:CloseClearHistoryConfirmation()
    self:CloseVisitConfirmation()
    self:CloseDetails()
    self:OnLeave()
end

function Module:ClearHistory(recount)
    local global = YUI.DB:GetGlobal("ybar")
    if type(global) ~= "table" then return false end
    if not recount then self:CloseClearHistoryConfirmation() end
    if not self.active and not recount then
        global.dungeonLockout, self.store = nil, nil
        return true
    end

    local now = Now()
    local store = Model.Bind({})
    if recount then store.recountUntil = now + Model.Window end
    global.dungeonLockout = store
    if not self.active then return true end

    self.store = store
    self.announcedParties = nil
    self:CancelTimer("zoneTimer")
    self:ClearNotices()
    self:CloseVisitConfirmation()
    self.visit, self.enteredAsGhost, self.corpseRun = nil, nil, nil
    wipe(self.visitParties)
    self.skipTrackedExit = self.dungeon ~= nil
    -- Treat the already occupied instance as a baseline, including when a zone event was queued.
    self.zoneBaseline = "clear"
    self:SyncZone()
    self:Refresh(now)
    return true
end

function Module:ManualAdd()
    if not self.active or not self.character then return end
    local now = Now()
    local _, used = Model.Snapshot(self.store, now)
    if used >= Model.Limit then return end
    Model.Manual(self.store, self.character, self.dungeon, now)
    self:Refresh(now, "correction")
end

function Module:Undo()
    if not self.active then return end
    local now = Now()
    if Model.Undo(self.store, now) then self:Refresh(now, "correction") end
end

-- A restored confirmation card still points to the first, now closed leg.
local function ConfirmationReturn(self, row)
    local visit = self.visit
    if self.confirmation and self.confirmation.visit == row and visit and visit.inside
        and visit.reason == "reentry" and not visit.reused then return visit end
end

function Module:Confirm(row)
    if not self.active then return end
    local now = Now()
    if Model.Confirm(self.store, row, now, ConfirmationReturn(self, row)) then
        self:CloseVisitConfirmation(row)
        self:Refresh(now, "confirmed_entry")
    end
end

function Module:KeepPreviousVisit(row)
    if not self.active then return end
    local now = Now()
    if Model.KeepPreviousVisit(self.store, row, now, ConfirmationReturn(self, row)) then self:Refresh(now) end
end

function Module:CanAnnounce()
    return self.active and IsInGroup and IsInRaid and Security.SafeBoolean(IsInGroup(LE_PARTY_CATEGORY_HOME)) == true
        and Security.SafeBoolean(IsInRaid()) == false and Security.SafeBoolean(IsInRaid(LE_PARTY_CATEGORY_HOME)) == false
end

local function AnnouncementPrefix(db)
    return db.announcePrefix == false and "" or "[YUI] "
end

function Module:PreviewAnnouncements()
    local now = Now()
    local deadline = now + 28 * 60 + 30
    local prefix = AnnouncementPrefix(Info.DB(self))
    local chat = _G.DEFAULT_CHAT_FRAME
    local color = _G.ChatTypeInfo and _G.ChatTypeInfo.PARTY
    -- Only render sample text locally. Never touch the live ledger or delivery state.
    local function Show(state, used, ready)
        local message = L["lockout.preview.line"]:format(prefix .. FormatSummary(now, state, used, ready))
        if chat and chat.AddMessage then
            chat:AddMessage(message, color and color.r, color and color.g, color and color.b)
        else
            print(message)
        end
    end
    Show("full", Model.Limit, deadline)
    Show("denied", Model.Limit, deadline)
    Show("unknown")
    Show("retry", Model.Limit - 1)
end

function Module:Announce(reason)
    if not self:CanAnnounce() then return end
    local db = Info.DB(self)
    local party = self.party or true
    local warned = self.announcedParties and self.announcedParties[party]
    local recovered = reason == "recovered"
    local now = Now()
    if reason then
        if db.autoAnnounce == false or self.party == false then return end
        if (recovered and not warned) or (not recovered and warned) then return end
        if self.deadline and self.deadline <= now then return end
    end
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not send then return end
    local ok, result = pcall(send, AnnouncementPrefix(db) .. self:GetSummary(now, recovered), "PARTY")
    if ok and Security.SafeBoolean(result) ~= false
        and (self.state == "full" or self.state == "denied" or self.state == "unknown") then
        -- A manual warning also covers the next automatic trigger for this party.
        self.announcedParties = self.announcedParties or {}
        self.announcedParties[party] = true
        self.store.warnedCharacter = self.character
    end
end

function Module:GetOptions()
    local options = Info.Options(self)
    options[#options + 1] = {
        type = "checkbox", label = L["lockout.option.confirm_visits"],
        get = function() return Info.DB(self).confirmVisits ~= false end,
        set = function(value)
            Info.DB(self).confirmVisits = value
            if not value then self:CloseVisitConfirmation() end
        end,
    }
    options[#options + 1] = {
        type = "checkbox", label = L["lockout.option.transparent_details"],
        get = function() return Info.DB(self).transparentDetails == true end,
        set = function(value) self:SetDetailsTransparent(value) end,
    }
    for _, key in ipairs({ "full", "recovered", "sound", "autoAnnounce", "announcePrefix" }) do
        options[#options + 1] = {
            type = "checkbox", label = L["lockout.option." .. key],
            get = function() return Info.DB(self)[key] ~= false end,
            set = function(value) Info.DB(self)[key] = value end,
        }
    end
    options[#options + 1] = {
        type = "button", label = L["lockout.preview.action"], width = 180, transient = true,
        onClick = function() self:PreviewAnnouncements() end,
    }
    options[#options + 1] = {
        type = "button", label = L["lockout.clear.action"], width = 144, tone = "danger", transient = true,
        onClick = function(button) self:ConfirmClearHistory(button) end,
    }
    return options
end

YBar:RegisterModule(Module, { id = "ybar.dungeonlockout", parent = "ybar", product = "ybar",
    scope = "ybar", dependencies = {"ybar", "core.event"}, defaultEnabled = false })
