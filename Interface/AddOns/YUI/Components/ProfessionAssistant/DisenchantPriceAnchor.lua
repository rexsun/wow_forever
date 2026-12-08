local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

local Security = YUI.API.Security
local Anchor = {}
local provider, methods, original, wrapper, callbacks
local hooked = setmetatable({}, { __mode = "k" })
local currentTip, currentRecord, currentLine, currentRevision, currentOwner
local pendingTip, pendingLink, pendingRecord, pendingRevision, pendingOwner
local completedTip, completedLink, completedRecord, completedRevision, completedOwner

local function ClearPending()
    pendingTip, pendingLink, pendingRecord, pendingRevision, pendingOwner = nil, nil, nil, nil, nil
end

local function ClearCompleted()
    completedTip, completedLink, completedRecord, completedRevision, completedOwner = nil, nil, nil, nil, nil
end

local function MatchesPriceLabel(localize, key, countText, text)
    local translated, label = pcall(localize, key)
    label = translated and Security.SafeString(label)
    return label and text == label .. countText
end

local function OnAuctionTip(tooltip, _, countText, cannotAuction)
    if not callbacks or tooltip ~= currentTip or not currentRecord or Security.IsSecretValue(cannotAuction)
        or not callbacks.current(tooltip, currentRecord, currentRevision, currentOwner) then return end

    local ok, lineIndex = pcall(tooltip.NumLines, tooltip)
    lineIndex = ok and Security.SafeNumber(lineIndex)
    if not lineIndex or lineIndex <= currentLine then return end
    local gotLine, line = pcall(tooltip.GetLeftLine, tooltip, lineIndex)
    if not gotLine or not line or Security.IsSecretValue(line) then return end
    local gotText, text = pcall(line.GetText, line)
    text = gotText and Security.SafeString(text)
    countText = Security.SafeString(countText)
    if not text or not countText then return end
    local localize = provider and provider.Locales and provider.Locales.Apply
    if type(localize) ~= "function" then return end
    -- Auctionator calls the auction step after the vendor step even when no auction row is added.
    if (not cannotAuction and MatchesPriceLabel(localize, "AUCTION", countText, text))
        or MatchesPriceLabel(localize, "VENDOR", countText, text) then
        callbacks.anchor(tooltip, currentRecord)
    end
end

local function OnPricingRequest(tooltip, link)
    if not callbacks or Security.IsSecretValue(tooltip) or not (provider and provider.Database) then return end
    link = Security.SafeString(link)
    local finished = completedTip == tooltip and completedLink == link
        and (not completedRecord or callbacks.current(tooltip, completedRecord, completedRevision, completedOwner))
    ClearCompleted()
    if finished or pendingTip or not link then return end
    local record, owner = callbacks.prepare(tooltip, link)
    pendingTip, pendingLink, pendingRecord, pendingRevision, pendingOwner =
        tooltip, link, record, record and record.revision, owner
end

local function RestoreScope(tooltip, record, revision, owner, tipBefore, recordBefore, lineBefore, revisionBefore,
    ownerBefore, ok, ...)
    currentTip, currentRecord, currentLine = tipBefore, recordBefore, lineBefore
    currentRevision, currentOwner = revisionBefore, ownerBefore
    if not ok then error((...), 0) end
    if record and callbacks and callbacks.current(tooltip, record, revision, owner) then
        callbacks.finished(tooltip, record)
    end
    return ...
end

function Anchor.Detach()
    if methods and wrapper and methods.ShowTipWithPricingDBKey == wrapper then
        methods.ShowTipWithPricingDBKey = original
    end
    provider, methods, original, wrapper, callbacks = nil, nil, nil, nil, nil
    ClearCompleted()
    ClearPending()
end

function Anchor.Attach(handlers)
    local addon = _G.Auctionator
    local tooltipAPI = type(addon) == "table" and addon.Tooltip
    if provider == addon and methods == tooltipAPI and wrapper and methods.ShowTipWithPricingDBKey == wrapper then return true end
    if provider then Anchor.Detach() end
    if type(tooltipAPI) ~= "table" or type(tooltipAPI.ShowTipWithPricingDBKey) ~= "function"
        or type(tooltipAPI.ShowTipWithPricing) ~= "function" or type(tooltipAPI.AddAuctionTip) ~= "function" then return false end

    local hooks = hooked[tooltipAPI] or {}
    hooked[tooltipAPI] = hooks
    if not hooks.price then
        hooks.price = Security.SafeHook("ProfessionAssistant:auction-price-row", tooltipAPI, "AddAuctionTip", OnAuctionTip)
    end
    if not hooks.request then
        hooks.request = Security.SafeHook("ProfessionAssistant:auction-price-request", tooltipAPI, "ShowTipWithPricing",
            OnPricingRequest)
    end
    if not hooks.price or not hooks.request then return false end

    local runPricing = tooltipAPI.ShowTipWithPricingDBKey
    local function Run(tooltip, keys, link, ...)
        if not callbacks or provider ~= addon or wrapper ~= Run or Security.IsSecretValue(tooltip) then
            return runPricing(tooltip, keys, link, ...)
        end
        local record, owner = callbacks.prepare(tooltip, link)
        local revision = record and record.revision
        local publicLink = Security.SafeString(link)
        if tooltip == pendingTip and publicLink == pendingLink then
            if record ~= pendingRecord or revision ~= pendingRevision or owner ~= pendingOwner
                or not callbacks.visible(tooltip) then record = nil end
            ClearPending()
        else
            completedTip, completedLink, completedRecord, completedRevision, completedOwner =
                tooltip, publicLink, record, revision, owner
            if record and record.nativeDone then record = nil end
        end
        if not record then return runPricing(tooltip, keys, link, ...) end
        local tipBefore, recordBefore, lineBefore = currentTip, currentRecord, currentLine
        local revisionBefore, ownerBefore = currentRevision, currentOwner
        currentTip, currentRecord, currentLine = tooltip, record, tooltip:NumLines()
        currentRevision, currentOwner = revision, owner
        return RestoreScope(tooltip, record, revision, owner, tipBefore, recordBefore, lineBefore, revisionBefore,
            ownerBefore, pcall(runPricing, tooltip, keys, link, ...))
    end
    provider, methods, original, wrapper, callbacks = addon, tooltipAPI, runPricing, Run, handlers
    tooltipAPI.ShowTipWithPricingDBKey = Run
    return true
end

function Anchor.IsAttached()
    return provider and provider == _G.Auctionator and provider.Tooltip == methods
        and methods.ShowTipWithPricingDBKey == wrapper
end

function Anchor.IsPending(tooltip, record)
    return pendingTip == tooltip and pendingRecord == record and pendingRevision == record.revision
end

YUI.ProfessionAssistantDisenchantPriceAnchor = Anchor
