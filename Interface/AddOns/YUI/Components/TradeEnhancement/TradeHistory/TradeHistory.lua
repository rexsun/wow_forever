local ADDON_NAME, YUI = ...
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if bootstrap and not bootstrap.productEnabled then return end
YUI = _G.YUI or YUI
if not (YUI and YUI.IsForever and YUI.Components and YUI.Event and YUI.DB
    and YUI.API and YUI.API.Security and YUI.API.Unit and YUI.Locale) or YUI.TradeHistory then return end

local PRODUCT = YUI:GetAddonProductId(ADDON_NAME, "suite")
if PRODUCT ~= "suite" and PRODUCT ~= "toolbox" then return end

local Event, Unit, Security = YUI.Event, YUI.API.Unit, YUI.API.Security
local L = YUI.Locale:Get("TradeHistory")
local KEY = "TradeHistory"
local RETENTION, TRADE_SLOTS, RECEIPT_WAIT, CHAT_BYTES = 90 * 86400, 6, 2, 255
local trackingOwner = { traceName = "TradeEnhancement.TradeHistory" }
local offerOwner = { traceName = "TradeHistory.Offer" }
local receiptOwner = { traceName = "TradeHistory.Receipt" }
local History = { L = L, icon = "Interface\\Icons\\INV_Misc_Coin_01" }
YUI.TradeHistory = History

local session, receiptTimer, demoRecords
local stats = { snapshotReads = 0, confirmed = 0, unverified = 0, whispered = 0, whisperFailed = 0 }
local emptyRecords = {}

local function Text(value)
    if not Security.IsSecretValue(value) and type(value) == "string" and value ~= "" then return value end
end

local function Amount(value)
    if not Security.IsSecretValue(value) and type(value) == "number" and value >= 0
        and value < math.huge and value == math.floor(value) then return value end
end

function History:GetTitle()
    return L.title
end

function History:GetCurrentCharacter()
    local name = Unit.GetCharacterName("player")
    if not name then return end
    return Text(Unit.UnitGUID("player")) or name, name, Text(Unit.UnitClassBase("player"))
end

local function GetStore()
    local global = YUI.DB:GetGlobal(PRODUCT)
    if type(global) ~= "table" then return end
    if global.TradeHistory == nil then global.TradeHistory = { schemaVersion = 1, records = {} } end
    local store = global.TradeHistory
    if type(store) == "table" and store.schemaVersion == 1 and type(store.records) == "table" then
        return store.records
    end
end

local function Prune(records, now)
    local oldest = records[1]
    if not oldest then return end
    local cutoff = now - RETENTION
    if type(oldest) == "table" and type(oldest.at) == "number" and oldest.at >= cutoff then return end
    local kept = 0
    for index = 1, #records do
        local entry = records[index]
        if type(entry) == "table" and type(entry.at) == "number" and entry.at >= cutoff then
            kept = kept + 1
            records[kept] = entry
        end
    end
    for index = #records, kept + 1, -1 do records[index] = nil end
end

function History:GetRecords()
    local records = GetStore() or emptyRecords
    Prune(records, _G.time())
    if not demoRecords then return records end
    local visible = {}
    for _, record in ipairs(records) do visible[#visible + 1] = record end
    for _, record in ipairs(demoRecords) do visible[#visible + 1] = record end
    table.sort(visible, function(a, b) return a.at < b.at end)
    return visible
end

function History:AddDemoRecords(records)
    if type(records) ~= "table" or #records == 0 then return end
    demoRecords = demoRecords or {}
    for _, record in ipairs(records) do
        record.demo = true
        demoRecords[#demoRecords + 1] = record
    end
    if self.View then self.View:RefreshIfShown() end
    return #demoRecords
end

local function ReadItems(readItem, readLink, received)
    local result = {}
    for slot = 1, TRADE_SLOTS do
        local name, texture, count, quality, _, _, seventh, eighth = readItem(slot)
        local id = eighth
        if received then id = seventh end
        if Security.IsSecretValue(name) or Security.IsSecretValue(texture) or Security.IsSecretValue(count) then return end
        id = Amount(id)
        if id == 0 then id = nil end
        if Text(name) or texture or id or (Amount(count) or 0) > 0 then
            local link = readLink(slot)
            if Security.IsSecretValue(link) then return end
            name, link, count = Text(name), Text(link), Amount(count)
            if not (count and count > 0 and (name or link)) then return end
            result[#result + 1] = {
                id = id,
                link = link,
                name = name or link:match("|h%[([^%]]+)%]|h"),
                texture = Text(texture) or Amount(texture),
                count = count,
                quality = Amount(quality),
            }
        end
    end
    return result
end

local function ReadPartner()
    local party = Unit.GetCharacterName("NPC")
    local key, character, characterClass = History:GetCurrentCharacter()
    if not (party and key) then return end
    return {
        characterKey = key, character = character, characterClass = characterClass, party = party,
        partyClass = Text(Unit.UnitClassBase("NPC")), partyLevel = Unit.GetLevel("NPC"),
    }
end

local function ReadOffer(active)
    local identity = active.identity or ReadPartner()
    if not identity then return end
    active.identity = identity
    local sentMoney = Amount(_G.GetPlayerTradeMoney())
    local receivedMoney = Amount(_G.GetTargetTradeMoney())
    if not (sentMoney and receivedMoney) then return end
    local sent = ReadItems(_G.GetTradePlayerItemInfo, _G.GetTradePlayerItemLink, false)
    local received = sent and ReadItems(_G.GetTradeTargetItemInfo, _G.GetTradeTargetItemLink, true)
    if not (sent and received) or (#sent == 0 and #received == 0 and sentMoney == 0 and receivedMoney == 0) then return end
    return {
        characterKey = identity.characterKey, character = identity.character, characterClass = identity.characterClass,
        party = identity.party,
        partyClass = identity.partyClass, partyLevel = identity.partyLevel,
        sent = sent, received = received, sentMoney = sentMoney, receivedMoney = receivedMoney,
    }
end

local function ReadCurrentOffer(active)
    stats.snapshotReads = stats.snapshotReads + 1
    return ReadOffer(active)
end

local function CancelTimer()
    if receiptTimer then
        receiptTimer:Cancel()
        receiptTimer = nil
    end
end

local function ResetSession()
    session = nil
    CancelTimer()
    Event:OffOwner(offerOwner)
    Event:OffOwner(receiptOwner)
end

function History:ClearRecords(keepCurrentTrade)
    if not keepCurrentTrade then ResetSession() end
    demoRecords = nil
    local records = GetStore()
    if not records then return false end
    for index = #records, 1, -1 do records[index] = nil end
    if self.View then self.View:RefreshIfShown() end
    return true
end

local function MergeWhisperItems(items)
    if #items < 2 then return items end

    local merged, positions = {}, {}
    for _, item in ipairs(items) do
        local link = item.link
        local position = link and positions[link]
        if position then
            local previous = merged[position]
            merged[position] = { link = link, name = previous.name, count = previous.count + item.count }
        else
            merged[#merged + 1] = item
            if link then positions[link] = #merged end
        end
    end
    return merged
end

local function FormatSide(title, items, money, budget)
    local text = title .. (money > 0 and (" " .. money / 10000 .. "G") or "")
    for index, item in ipairs(items) do
        local name = item.name and item.name:gsub("|", "||") or L["item.unknown"]
        if not budget then name = item.link or name end
        local nextText = text .. " " .. name .. (item.count > 1 and ("×" .. item.count) or "")
        local remaining = #items - index
        local reserve = remaining > 0 and #L["whisper.more"]:format(remaining) + 1 or 0
        if budget and #nextText + reserve > budget then
            return text .. " " .. L["whisper.more"]:format(remaining + 1)
        end
        text = nextText
    end
    return text
end

local function SendWhisper(offer)
    local prefix = ("[YUI] %s<%s> "):format(L["whisper.trade"], offer.party)
    local sentItems = MergeWhisperItems(offer.sent)
    local receivedItems = MergeWhisperItems(offer.received)
    local hasSent = offer.sentMoney > 0 or #sentItems > 0
    local hasReceived = offer.receivedMoney > 0 or #receivedItems > 0
    local separator = hasSent and hasReceived and ", " or ""
    local function FormatReport(budget)
        local sent = hasSent and FormatSide(L["whisper.sent"], sentItems, offer.sentMoney, budget) or ""
        local received = hasReceived and FormatSide(L["whisper.received"], receivedItems, offer.receivedMoney, budget) or ""
        return prefix .. sent .. separator .. received
    end
    local message = FormatReport()
    if #message > CHAT_BYTES then
        local budget = CHAT_BYTES - #prefix - #separator
        message = FormatReport(separator ~= "" and math.floor(budget / 2) or budget)
    end
    if #message > CHAT_BYTES then return false end
    local sender = _G.C_ChatInfo and _G.C_ChatInfo.SendChatMessage or _G.SendChatMessage
    if type(sender) ~= "function" then return false end
    local lockdown = _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown
    local locked = type(lockdown) == "function" and lockdown()
    if Security.IsSecretValue(locked) or locked then return false end
    local ok, result = pcall(sender, message, "WHISPER", nil, offer.party)
    return ok and not Security.IsSecretValue(result) and result ~= false
end

local function OnReceipt(event, code, message)
    if event == "CHAT_MSG_SYSTEM" then message = code end
    if not session or not Text(message) then return end
    local cancelled = message == _G.ERR_TRADE_CANCELLED or message == _G.ERR_TRADE_CANCELED
    if not cancelled and message ~= _G.ERR_TRADE_COMPLETE then return end
    local now = _G.GetTime()
    -- These receipts have no transaction ID. A receipt inside the old
    -- window's deadline cannot safely be attributed to the replacement.
    if session.ambiguousUntil and now <= session.ambiguousUntil then return end
    if cancelled then
        ResetSession()
        return
    end
    local offer = session.acceptedOffer
    if not offer then
        offer = session.offer
        if session.open and (session.dirty or not offer) and (not _G.TradeFrame or _G.TradeFrame:IsShown()) then
            local current = ReadCurrentOffer(session)
            if current then offer = current end
        end
    end
    if not offer then
        stats.unverified = stats.unverified + 1
        return
    end
    local inTime = not session.deadline or now <= session.deadline
    ResetSession()
    if not inTime then
        stats.unverified = stats.unverified + 1
        return
    end
    stats.confirmed = stats.confirmed + 1
    if History.whisper then
        local stat = SendWhisper(offer) and "whispered" or "whisperFailed"
        stats[stat] = stats[stat] + 1
    end
    if History.enabled then
        local records = GetStore()
        if records then
            offer.at = _G.time()
            records[#records + 1] = offer
            Prune(records, offer.at)
            if History.View then History.View:RefreshIfShown() end
        end
    end
end

local function CaptureOffer()
    if not (session and session.open) then return end
    session.offer = ReadCurrentOffer(session)
    session.dirty = false
end

local function ReadPendingOffer()
    receiptTimer = nil
    if not _G.TradeFrame or _G.TradeFrame:IsShown() then CaptureOffer() end
end

local function ScheduleOfferRead()
    if not receiptTimer then receiptTimer = _G.C_Timer.NewTimer(0, ReadPendingOffer) end
end

local function OnAccept(_, playerAccepted)
    if not (session and session.open) or Security.IsSecretValue(playerAccepted) then return end
    local accepted = playerAccepted == 1
    if accepted and (not session.accepted or session.dirty or not session.offer) then
        CancelTimer()
        CaptureOffer()
        -- Refresh the accepted snapshot on local reacceptance. A subsequent
        -- target update can arrive while the client is clearing the slots.
        if not session.accepted or not session.acceptedOffer then
            session.acceptedOffer = session.offer
        end
    end
    session.accepted = accepted
end

local function OnOfferChanged(_, slot)
    if not (session and session.open) or Security.IsSecretValue(slot) then return end
    if slot == nil or (Amount(slot) or math.huge) <= TRADE_SLOTS then
        session.dirty = true
        ScheduleOfferRead()
    end
end

local function OnTradeClosed()
    if not (session and session.open) then return end
    if session.offer and session.dirty and not session.acceptedOffer then
        -- Refresh an existing offer without widening the overlap check to previously unseen offers.
        local current = ReadCurrentOffer(session)
        if current then session.offer = current end
    end
    if not (session.acceptedOffer or session.offer) then
        ResetSession()
        return
    end
    -- Confirmation can arrive after the native window has already cleared its contents.
    session.open = false
    session.deadline = _G.GetTime() + RECEIPT_WAIT
    Event:OffOwner(offerOwner)
    CancelTimer()
    receiptTimer = _G.C_Timer.NewTimer(RECEIPT_WAIT, function()
        receiptTimer = nil
        ResetSession()
    end)
end

local function OnTradeShow()
    if session and session.open then return end
    -- The overlap check uses the live offer that survived the preceding close.
    local ambiguousUntil = session and session.offer and session.deadline
    ResetSession()
    session = { open = true, dirty = true, ambiguousUntil = ambiguousUntil, identity = ReadPartner() }
    Event:On("TRADE_ACCEPT_UPDATE", OnAccept, offerOwner)
    Event:On("TRADE_CLOSED", OnTradeClosed, offerOwner)
    Event:On("TRADE_PLAYER_ITEM_CHANGED", OnOfferChanged, offerOwner)
    Event:On("TRADE_TARGET_ITEM_CHANGED", OnOfferChanged, offerOwner)
    Event:On("TRADE_UPDATE", OnOfferChanged, offerOwner)
    Event:On("TRADE_MONEY_CHANGED", OnOfferChanged, offerOwner)
    Event:On("PLAYER_TRADE_MONEY", OnOfferChanged, offerOwner)
    Event:On("UI_INFO_MESSAGE", OnReceipt, receiptOwner)
    Event:On("UI_ERROR_MESSAGE", OnReceipt, receiptOwner)
    Event:On("CHAT_MSG_SYSTEM", OnReceipt, receiptOwner)
    ScheduleOfferRead()
end

function History:IsAvailable()
    return self.enabled == true
end

function History:GetSkin()
    return self.skin or "native"
end

function History:SetSkin(value)
    local skin = value == "dark" and "dark" or "native"
    if self:GetSkin() == skin then return end
    self.skin = skin
    if self.View then self.View:RefreshAppearance() end
end

function History:Toggle()
    if not self:IsAvailable() or not self.View then return false end
    self.View:Toggle()
    return true
end

function History:Open()
    if not self:IsAvailable() or not self.View then return false end
    if self.View.window and self.View.window:IsShown() then return true end
    return self.View:Toggle()
end

function History:GetStats()
    return {
        enabled = self:IsAvailable(),
        tradeOpen = session and session.open == true or false,
        pendingTimers = receiptTimer and 1 or 0,
        snapshotReads = stats.snapshotReads, confirmed = stats.confirmed, unverified = stats.unverified,
        whispered = stats.whispered, whisperFailed = stats.whisperFailed,
    }
end

local minimap = YUI.MinimapIcon
local hasLauncher = minimap and minimap.RegisterLauncher and minimap:RegisterLauncher({
    id = KEY, productId = PRODUCT, title = L.title, logo = History.icon,
    clickHint = L["minimap.hint"],
    rightClickHint = L["minimap.settings_hint"],
    isEnabled = function() return History:IsAvailable() end,
    onClick = function() History:Toggle() end,
    onRightClick = function() YUI.Components:OpenFeatureSettings("TradeEnhancement") end,
})

function History:ResetTransient()
    ResetSession()
    if self.View then self.View:Hide() end
end

function History:Configure(recordEnabled, whisperEnabled)
    local changed = self.enabled ~= recordEnabled
    local track = recordEnabled or whisperEnabled
    self.enabled, self.whisper = recordEnabled, whisperEnabled
    if track ~= self.tracking then
        self.tracking = track
        if track then
            Event:On("TRADE_SHOW", OnTradeShow, trackingOwner)
        else
            ResetSession()
            Event:OffOwner(trackingOwner)
        end
    end
    if changed then
        if recordEnabled then self:GetRecords()
        elseif self.View then self.View:Hide() end
        if hasLauncher then minimap:Refresh(KEY) end
        Event:Emit("YUI_TRADE_HISTORY_AVAILABILITY_CHANGED", recordEnabled)
    end
end

function History:GetMinimapOption()
    if not hasLauncher then return end
    return {
        type = "checkbox", label = L["minimap.button"],
        get = function() return minimap:IsShown(KEY) end,
        set = function(value) minimap:SetShown(KEY, value) end,
    }
end
