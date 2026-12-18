local YUI = _G.YUI
local YChat = YUI and YUI.YChat
if not YChat or (YUI.IsForever or YUI.IsRetail) ~= true then return end

local Adapter = YChat.Adapter
local TradeAds = YChat.TradeAds
local Security = YUI.API and YUI.API.Security
local SafeMessage = {}
YChat.SafeMessage = SafeMessage

local ChatFrameUtil = _G.ChatFrameUtil
local pcall = pcall
local type = type
local concat = table.concat
local select = select
local find = string.find
local lower = string.lower

local QUEUE_CAPACITY = 64
local DRAIN_PER_FRAME = 16
local DEDUPE_CAPACITY = 128

local PREFIX_EVENTS = {
    CHAT_MSG_SAY = true, CHAT_MSG_YELL = true,
    CHAT_MSG_EMOTE = true, CHAT_MSG_TEXT_EMOTE = true,
    CHAT_MSG_GUILD = true, CHAT_MSG_OFFICER = true,
    CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_RAID = true, CHAT_MSG_RAID_LEADER = true, CHAT_MSG_RAID_WARNING = true,
    CHAT_MSG_INSTANCE_CHAT = true, CHAT_MSG_INSTANCE_CHAT_LEADER = true,
    CHAT_MSG_CHANNEL = true, CHAT_MSG_COMMUNITIES_CHANNEL = true,
    CHAT_MSG_WHISPER = true, CHAT_MSG_WHISPER_INFORM = true,
    CHAT_MSG_BN_WHISPER = true, CHAT_MSG_BN_WHISPER_INFORM = true,
}
local EMPTY_PREFIXES = {}
local prefixes = EMPTY_PREFIXES
local prefixInterest = false

local HISTORY_EVENTS = {
    CHAT_MSG_SAY = true,
    CHAT_MSG_YELL = true,
    CHAT_MSG_EMOTE = true,
    CHAT_MSG_TEXT_EMOTE = true,
    CHAT_MSG_PARTY = true,
    CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_RAID = true,
    CHAT_MSG_RAID_LEADER = true,
    CHAT_MSG_RAID_WARNING = true,
    CHAT_MSG_INSTANCE_CHAT = true,
    CHAT_MSG_INSTANCE_CHAT_LEADER = true,
    CHAT_MSG_GUILD = true,
    CHAT_MSG_OFFICER = true,
    CHAT_MSG_CHANNEL = true,
    CHAT_MSG_COMMUNITIES_CHANNEL = true,
    CHAT_MSG_WHISPER = true,
    CHAT_MSG_WHISPER_INFORM = true,
    CHAT_MSG_BN_WHISPER = true,
    CHAT_MSG_BN_WHISPER_INFORM = true,
    CHAT_MSG_SYSTEM = true,
    CHAT_MSG_LOOT = true,
    CHAT_MSG_CURRENCY = true,
    CHAT_MSG_MONEY = true,
    CHAT_MSG_ACHIEVEMENT = true,
    CHAT_MSG_GUILD_ACHIEVEMENT = true,
}

local FILTER_EVENTS = {
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER",
    "CHAT_MSG_BN_WHISPER_INFORM",
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_EMOTE",
    "CHAT_MSG_TEXT_EMOTE",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER",
    "CHAT_MSG_CHANNEL",
    "CHAT_MSG_COMMUNITIES_CHANNEL",
    "CHAT_MSG_SYSTEM",
    "CHAT_MSG_LOOT",
    "CHAT_MSG_CURRENCY",
    "CHAT_MSG_MONEY",
    "CHAT_MSG_ACHIEVEMENT",
    "CHAT_MSG_GUILD_ACHIEVEMENT",
}

local queue = {}
for index = 1, QUEUE_CAPACITY do queue[index] = {} end
local queueHead = 1
local queueTail = 1
local queueCount = 0

local dedupeIDs = {}
local dedupeMap = {}
local dedupeCursor = 1
local installedEvents = {}
local autoInterest = false
local historyInterest = false
local yuiPrintCaptureInstalled = false
local printParts = {}

SafeMessage.enabled = false
SafeMessage.lastReason = "not-started"
SafeMessage.filterCalls = 0
SafeMessage.filterBypasses = 0
SafeMessage.queueDrops = 0
SafeMessage.drainedMessages = 0

local function MatchMessageKeywords(event, text)
    local restriction = Adapter:GetRestrictionState()
    if restriction ~= "OPEN" and restriction ~= "PAUSED" then return false end
    if not Security or type(Security.IsSecretValue) ~= "function"
        or Security.IsSecretValue(event) ~= false
        or Security.IsSecretValue(text) ~= false
        or type(event) ~= "string" or not PREFIX_EVENTS[event]
        or type(text) ~= "string" then return false end
    text = lower(text)
    for index = 1, #prefixes do
        if find(text, prefixes[index], 1, true) then return true end
    end
    return false
end

function SafeMessage:ShouldFilter(event, text)
    if not self.enabled or not prefixInterest then return false end
    -- Filtering is optional: inaccessible payloads and matching failures pass through.
    local ok, blocked = pcall(MatchMessageKeywords, event, text)
    return ok and blocked == true
end

local function StatIncrement(field)
    local stats = YChat.Stats
    if stats and stats.Increment then stats:Increment(field) end
end

local function IsSecret(value)
    if not Security or type(Security.IsSecretValue) ~= "function" then return true end
    return Security.IsSecretValue(value) == true
end

local function IsSafeOptionalScalar(value)
    if IsSecret(value) then return false end
    if value == nil then return true end
    local valueType = type(value)
    return valueType == "string" or valueType == "number" or valueType == "boolean"
end

local function RememberLineID(lineID)
    if dedupeMap[lineID] then return false end
    local previous = dedupeIDs[dedupeCursor]
    if previous ~= nil then dedupeMap[previous] = nil end
    dedupeIDs[dedupeCursor] = lineID
    dedupeMap[lineID] = true
    dedupeCursor = dedupeCursor < DEDUPE_CAPACITY and dedupeCursor + 1 or 1
    return true
end

local function QueueMessage(
    event,
    text,
    sender,
    languageName,
    channelName,
    playerName2,
    specialFlags,
    zoneChannelID,
    channelIndex,
    channelBaseName,
    lineID,
    guid,
    bnSenderID,
    bnDisplayName,
    allowAutomation
)
    if queueCount >= QUEUE_CAPACITY then
        SafeMessage.queueDrops = SafeMessage.queueDrops + 1
        StatIncrement("safeMessageQueueDrops")
        return false
    end
    local slot = queue[queueTail]
    slot.event = event
    slot.text = text
    slot.sender = sender
    slot.languageName = languageName
    slot.channelName = channelName
    slot.playerName2 = playerName2
    slot.specialFlags = specialFlags
    slot.zoneChannelID = zoneChannelID
    slot.channelIndex = channelIndex
    slot.channelBaseName = channelBaseName
    slot.lineID = lineID
    slot.guid = guid
    slot.bnSenderID = bnSenderID
    slot.bnDisplayName = bnDisplayName
    slot.allowAutomation = allowAutomation == true
    queueTail = queueTail < QUEUE_CAPACITY and queueTail + 1 or 1
    queueCount = queueCount + 1
    local scheduled = Adapter:SetMessageDeferredDriverEnabled(true)
    if not scheduled then
        queueTail = queueTail > 1 and queueTail - 1 or QUEUE_CAPACITY
        queueCount = queueCount - 1
        slot.event = nil
        slot.text = nil
        slot.sender = nil
        slot.languageName = nil
        slot.channelName = nil
        slot.playerName2 = nil
        slot.specialFlags = nil
        slot.zoneChannelID = nil
        slot.channelIndex = nil
        slot.channelBaseName = nil
        slot.lineID = nil
        slot.guid = nil
        slot.bnSenderID = nil
        slot.bnDisplayName = nil
        slot.allowAutomation = nil
        SafeMessage.queueDrops = SafeMessage.queueDrops + 1
        StatIncrement("safeMessageQueueDrops")
        return false
    end
    return true
end

local function WantsPublicFilter(event)
    return TradeAds and TradeAds.active
        and (event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" or event == "CHAT_MSG_CHANNEL")
end

local function SafeMessageFilter(
    chatFrame,
    event,
    arg1,
    arg2,
    arg3,
    arg4,
    arg5,
    arg6,
    arg7,
    arg8,
    arg9,
    arg10,
    arg11,
    arg12,
    arg13,
    arg14
)
    SafeMessage.filterCalls = SafeMessage.filterCalls + 1
    StatIncrement("safeMessageFilterCalls")
    local history = YChat.HistoryRuntime
    local historyWanted = historyInterest and HISTORY_EVENTS[event] == true
        and history and history.WantsEvent
        and history:WantsEvent(event)
    local automationWanted = autoInterest
        and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER")
    local restriction = Adapter:GetRestrictionState()
    local allowHistory = historyWanted
        and (restriction == "OPEN" or restriction == "PAUSED")
    local allowAutomation = automationWanted and restriction == "OPEN"
    local allowFiltering = prefixInterest and PREFIX_EVENTS[event]
        and (restriction == "OPEN" or restriction == "PAUSED")
    local checkPublic = restriction == "OPEN" and WantsPublicFilter(event)
        and (TradeAds.enabled or TradeAds.mergeRepeats or TradeAds.inCity)
    if not SafeMessage.enabled or (not allowHistory and not allowAutomation and not allowFiltering and not checkPublic)
        or IsSecret(arg1)
        or IsSecret(arg2)
        or IsSecret(arg6)
        or IsSecret(arg11)
        or IsSecret(arg12)
        or IsSecret(arg13)
        or not IsSafeOptionalScalar(arg3)
        or not IsSafeOptionalScalar(arg4)
        or not IsSafeOptionalScalar(arg5)
        or not IsSafeOptionalScalar(arg7)
        or not IsSafeOptionalScalar(arg8)
        or not IsSafeOptionalScalar(arg9)
        or not IsSafeOptionalScalar(arg14)
        or type(arg1) ~= "string"
        or type(arg2) ~= "string"
        or type(arg11) ~= "number"
        or arg11 <= 0
    then
        SafeMessage.filterBypasses = SafeMessage.filterBypasses + 1
        StatIncrement("safeMessageFilterBypasses")
        return false
    end
    -- Every chat window needs the discard result, before capture and lineID dedupe.
    if allowFiltering and SafeMessage:ShouldFilter(event, arg1) then
        StatIncrement("safeMessagePrefixBlocked")
        return true
    end
    local compact
    if checkPublic and (event ~= "CHAT_MSG_CHANNEL" or TradeAds:IncludesChannel(arg7, arg9)) then
        local ok, blocked, skipHistory, replacement = pcall(TradeAds.Filter, TradeAds, arg1, arg2, arg11, arg12,
            chatFrame, event, arg7, arg9)
        if ok then
            if blocked then return true end
            if skipHistory then allowHistory = false end
            if replacement and IsSafeOptionalScalar(arg10) then compact = replacement end
        end
    end
    -- 入队按 lineID 去重，显示替换仍须逐窗返回；频道、玩家、语言等字段全部透传。
    if allowHistory or allowAutomation then
        if RememberLineID(arg11) then
            QueueMessage(
                event,
                compact or arg1,
                arg2,
                arg3,
                arg4,
                arg5,
                arg6,
                arg7,
                arg8,
                arg9,
                arg11,
                arg12,
                arg13,
                (event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM")
                    and arg2 or nil,
                allowAutomation
            )
        else
            SafeMessage.filterBypasses = SafeMessage.filterBypasses + 1
            StatIncrement("safeMessageDuplicateBypasses")
        end
    end
    if compact then
        return false, compact, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9, arg10, arg11, arg12, arg13, arg14
    end
    return false
end

local function ClearQueue()
    for index = 1, QUEUE_CAPACITY do
        local slot = queue[index]
        slot.event = nil
        slot.text = nil
        slot.sender = nil
        slot.languageName = nil
        slot.channelName = nil
        slot.playerName2 = nil
        slot.specialFlags = nil
        slot.zoneChannelID = nil
        slot.channelIndex = nil
        slot.channelBaseName = nil
        slot.lineID = nil
        slot.guid = nil
        slot.bnSenderID = nil
        slot.bnDisplayName = nil
        slot.allowAutomation = nil
    end
    queueHead = 1
    queueTail = 1
    queueCount = 0
end

local function ClearDedupe()
    for index = 1, DEDUPE_CAPACITY do
        local lineID = dedupeIDs[index]
        if lineID ~= nil then dedupeMap[lineID] = nil end
        dedupeIDs[index] = nil
    end
    dedupeCursor = 1
end

local function DeferredStep()
    local processed = 0
    while queueCount > 0 and processed < DRAIN_PER_FRAME do
        local slot = queue[queueHead]
        local event = slot.event
        local text = slot.text
        local sender = slot.sender
        local languageName = slot.languageName
        local channelName = slot.channelName
        local playerName2 = slot.playerName2
        local specialFlags = slot.specialFlags
        local zoneChannelID = slot.zoneChannelID
        local channelIndex = slot.channelIndex
        local channelBaseName = slot.channelBaseName
        local guid = slot.guid
        local bnSenderID = slot.bnSenderID
        local bnDisplayName = slot.bnDisplayName
        local allowAutomation = slot.allowAutomation

        slot.event = nil
        slot.text = nil
        slot.sender = nil
        slot.languageName = nil
        slot.channelName = nil
        slot.playerName2 = nil
        slot.specialFlags = nil
        slot.zoneChannelID = nil
        slot.channelIndex = nil
        slot.channelBaseName = nil
        slot.lineID = nil
        slot.guid = nil
        slot.bnSenderID = nil
        slot.bnDisplayName = nil
        slot.allowAutomation = nil
        queueHead = queueHead < QUEUE_CAPACITY and queueHead + 1 or 1
        queueCount = queueCount - 1
        processed = processed + 1

        if historyInterest and HISTORY_EVENTS[event] == true then
            local history = YChat.HistoryRuntime
            if history and type(history.ProcessMessage) == "function"
                and history:WantsEvent(event)
            then
                pcall(
                    history.ProcessMessage,
                    history,
                    event,
                    text,
                    sender,
                    languageName,
                    channelName,
                    playerName2,
                    specialFlags,
                    zoneChannelID,
                    channelIndex,
                    channelBaseName,
                    guid,
                    bnSenderID,
                    bnDisplayName
                )
            end
        end
        if allowAutomation
            and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER")
        then
            local autoInvite = YChat.AutoInvite
            if autoInvite and type(autoInvite.ProcessMessage) == "function" then
                pcall(
                    autoInvite.ProcessMessage,
                    autoInvite,
                    event,
                    text,
                    sender,
                    specialFlags,
                    guid,
                    bnSenderID
                )
            end
        end
    end
    SafeMessage.drainedMessages = SafeMessage.drainedMessages + processed
    if processed > 0 then StatIncrement("safeMessageDrainFrames") end
    if TradeAds and TradeAds.locationRetries then TradeAds:RetryLocation() end
    if queueCount == 0 and not (TradeAds and TradeAds.locationRetries) then
        Adapter:SetMessageDeferredDriverEnabled(false)
    end
    if TradeAds and TradeAds.pendingRecent then
        local notify = TradeAds.pendingRecent
        TradeAds.pendingRecent = nil
        if Adapter:GetRestrictionState() == "OPEN" then notify() end
    end
end

local function WantsEvent(event)
    local history = YChat.HistoryRuntime
    return prefixInterest and PREFIX_EVENTS[event] == true
        or WantsPublicFilter(event)
        or autoInterest
        and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER")
        or historyInterest and HISTORY_EVENTS[event] == true
            and history and type(history.WantsEvent) == "function"
            and history:WantsEvent(event)
end

local function ReconcileFilters()
    ChatFrameUtil = _G.ChatFrameUtil
    local anyWanted = false
    for index = 1, #FILTER_EVENTS do
        if WantsEvent(FILTER_EVENTS[index]) then
            anyWanted = true
            break
        end
    end
    if not anyWanted then
        local anyInstalled = false
        for index = 1, #FILTER_EVENTS do
            if installedEvents[FILTER_EVENTS[index]] then
                anyInstalled = true
                break
            end
        end
        if not anyInstalled then return true end
    end
    if type(ChatFrameUtil) ~= "table"
        or type(ChatFrameUtil.AddMessageEventFilter) ~= "function"
        or type(ChatFrameUtil.RemoveMessageEventFilter) ~= "function"
    then
        return false, "safe-message-filter-api-unavailable"
    end
    for index = 1, #FILTER_EVENTS do
        local event = FILTER_EVENTS[index]
        local wanted = WantsEvent(event)
        if wanted and not installedEvents[event] then
            local ok = pcall(
                ChatFrameUtil.AddMessageEventFilter,
                event,
                SafeMessageFilter
            )
            if not ok then return false, "safe-message-filter-install-failed" end
            installedEvents[event] = true
        elseif not wanted and installedEvents[event] then
            local ok = pcall(
                ChatFrameUtil.RemoveMessageEventFilter,
                event,
                SafeMessageFilter
            )
            if not ok then return false, "safe-message-filter-remove-failed" end
            installedEvents[event] = nil
        end
    end
    return true
end

local function RemoveFilters()
    local anyInstalled = false
    for index = 1, #FILTER_EVENTS do
        if installedEvents[FILTER_EVENTS[index]] then
            anyInstalled = true
            break
        end
    end
    if not anyInstalled then return true end
    if type(ChatFrameUtil) ~= "table"
        or type(ChatFrameUtil.RemoveMessageEventFilter) ~= "function"
    then
        return false, "safe-message-filter-remove-api-unavailable"
    end
    local removed = true
    for index = 1, #FILTER_EVENTS do
        local event = FILTER_EVENTS[index]
        if installedEvents[event] then
            if pcall(
                ChatFrameUtil.RemoveMessageEventFilter,
                event,
                SafeMessageFilter
            ) then
                installedEvents[event] = nil
            else
                removed = false
            end
        end
    end
    return removed, removed and nil or "safe-message-filter-remove-failed"
end

local function ClearPrintParts(count)
    for index = 1, count do printParts[index] = nil end
end

local function CaptureYUIPrint(...)
    local history = YChat.HistoryRuntime
    if not SafeMessage.enabled or not historyInterest
        or not history or type(history.ProcessMessage) ~= "function"
        or not history:WantsEvent("YCHAT_PRINT")
        or Adapter:GetRestrictionState() ~= "OPEN"
    then
        return
    end
    local count = select("#", ...)
    if count < 1 then return end
    for index = 1, count do
        local value = select(index, ...)
        if IsSecret(value) then
            ClearPrintParts(index - 1)
            return
        end
        local ok, rendered = pcall(tostring, value)
        if not ok or type(rendered) ~= "string"
            or Adapter:IsExplicitlySafeValue(rendered) ~= true
        then
            ClearPrintParts(index - 1)
            return
        end
        printParts[index] = rendered
    end
    local text = concat(printParts, " ", 1, count)
    ClearPrintParts(count)
    if text ~= "" then history:ProcessMessage("YCHAT_PRINT", text, "") end
end

local function ResolvePrintTimestamp()
    local shadow = YChat.Shadow
    if not shadow or type(shadow.GetNativePrintTimestamp) ~= "function" then return nil end
    return shadow:GetNativePrintTimestamp()
end

local function ReconcileYUIPrintCapture()
    local history = YChat.HistoryRuntime
    local captureWanted = SafeMessage.enabled and historyInterest
        and history and type(history.WantsEvent) == "function"
        and history:WantsEvent("YCHAT_PRINT")
    local shadow = YChat.Shadow
    local prefixWanted = SafeMessage.enabled
        and shadow and type(shadow.IsNativePrintTimestampActive) == "function"
        and shadow:IsNativePrintTimestampActive()
    if captureWanted or prefixWanted then
        local installed, reason = Adapter:InstallYUIPrintWrapper(
            captureWanted and CaptureYUIPrint or nil,
            prefixWanted and ResolvePrintTimestamp or nil
        )
        if not installed then return false, reason end
        yuiPrintCaptureInstalled = true
        return true
    end
    if not yuiPrintCaptureInstalled then return true end
    local removed, reason = Adapter:RemoveYUIPrintWrapper()
    if removed then yuiPrintCaptureInstalled = false end
    return removed, reason
end

function SafeMessage:RefreshInterests(reason)
    local filterConfig = YChat.GetMessageFilter and YChat:GetMessageFilter()
    if TradeAds then
        TradeAds:Configure(self.enabled and filterConfig, reason)
    end
    local configuredPrefixes = filterConfig and filterConfig.prefixes or EMPTY_PREFIXES
    prefixInterest = filterConfig and filterConfig.enabled == true and #configuredPrefixes > 0 or false
    prefixes = EMPTY_PREFIXES
    if prefixInterest then
        prefixes = {}
        for index = 1, #configuredPrefixes do
            prefixes[index] = lower(configuredPrefixes[index])
        end
    end
    autoInterest = YChat:GetAutoInviteValue("enabled") == true
    historyInterest = YChat:GetHistoryValue("enabled") == true
    if YChat.AutoInvite and type(YChat.AutoInvite.OnConfigChanged) == "function" then
        YChat.AutoInvite:OnConfigChanged()
    end
    if YChat.HistoryRuntime and type(YChat.HistoryRuntime.OnConfigChanged) == "function" then
        YChat.HistoryRuntime:OnConfigChanged()
    end
    if self.enabled then
        local filtersOK, filterReason = ReconcileFilters()
        if not filtersOK then return false, filterReason end
        return ReconcileYUIPrintCapture()
    end
    return true
end

function SafeMessage:SetEnabled(enabled, reason)
    enabled = enabled == true
    if enabled then
        local callbackOK, callbackReason =
            Adapter:SetMessageDeferredCallback(DeferredStep)
        if not callbackOK then return false, callbackReason end
        self.enabled = true
        local refreshed, refreshReason = self:RefreshInterests(reason)
        if not refreshed then
            self.enabled = false
            if TradeAds then TradeAds:Configure(nil) end
            RemoveFilters()
            Adapter:SetMessageDeferredCallback(nil)
            return false, refreshReason
        end
    else
        self.enabled = false
        if TradeAds then TradeAds:Configure(nil) end
        autoInterest = false
        historyInterest = false
        prefixInterest = false
        prefixes = EMPTY_PREFIXES
        local driverStopped, driverReason =
            Adapter:SetMessageDeferredDriverEnabled(false)
        if not driverStopped then return false, driverReason end
        ClearQueue()
        ClearDedupe()
        local removed, removeReason = RemoveFilters()
        local printRemoved, printReason = ReconcileYUIPrintCapture()
        local callbackCleared, callbackReason =
            Adapter:SetMessageDeferredCallback(nil)
        if not removed then return false, removeReason end
        if not printRemoved then return false, printReason end
        if not callbackCleared then return false, callbackReason end
    end
    self.lastReason = reason
        or (enabled and "safe-message-enabled" or "safe-message-disabled")
    return true
end

function SafeMessage:GetRuntimeGauges(target)
    target = target or {}
    local installed = 0
    for index = 1, #FILTER_EVENTS do
        if installedEvents[FILTER_EVENTS[index]] then installed = installed + 1 end
    end
    target.safeMessageEnabled = self.enabled == true
    target.safeMessageFilters = installed
    target.safeMessagePrefixCount = prefixInterest and #prefixes or 0
    target.safeMessageQueueDepth = queueCount
    target.safeMessageQueueDrops = self.queueDrops
    target.safeMessageFilterCalls = self.filterCalls
    target.safeMessageFilterBypasses = self.filterBypasses
    target.safeMessageDrained = self.drainedMessages
    return target
end
