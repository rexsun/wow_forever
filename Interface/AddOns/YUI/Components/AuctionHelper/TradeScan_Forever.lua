-- 浏览结果由整个拍卖行共享。只有用户点击后才逐批查当前板块，不接管搜索框。
local _, addonNs = ...
local ns = _G.YUI or addonNs
if not (ns and ns.IsForever) then return end

local Security = ns.API.Security
local Scan = {}
Scan.__index = Scan
ns.AuctionHelperTradeScan = Scan

local BATCH, TIMEOUT = 20, 5
local activeHandler, cancelledRequest
local events = {
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_NEW_RESULTS_RECEIVED", "AUCTION_HOUSE_BROWSE_FAILURE",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_DISABLED",
}

local function Readable(t)
    return type(t) == "table" and not Security.IsSecretValue(t) and Security.CanAccessTable(t) ~= false
end

local function Integer(n)
    return type(n) == "number" and not Security.IsSecretValue(n)
        and n >= 0 and n <= 9007199254740991 and n % 1 == 0 and n or nil
end

local function KeyNumber(value)
    if Security.IsSecretValue(value) then return end
    if value == nil then return 0 end
    return Integer(value)
end

local function MatchesLevel(key, level)
    local actual = KeyNumber(key.itemLevel)
    return actual and KeyNumber(key.itemSuffix) == 0 and KeyNumber(key.battlePetSpeciesID) == 0
        and (not level or level == 0 or actual == 0 or actual == level)
end

-- 只在失败时摘取公开的错误文本。原始返回表、受限值和挂单不进入诊断。
local function CallError(ok, value)
    if Security.IsSecretValue(value) then return "restricted" end
    if ok then return value == false and "false" or "invalid " .. type(value) end
    if type(value) ~= "string" then return "error " .. type(value) end
    local text = value:gsub("[%c|]", " ")
    if #text > 240 then text = text:sub(1, 240):gsub("[\192-\255][\128-\191]*$", "") .. "..." end
    return text
end

local function Issue(log, api, detail, id, level)
    log.issues = log.issues or {}
    -- 大面积异常也只保留前七条和最后一条。
    log.issues[math.min(8, #log.issues + 1)] = { api = api, detail = detail, id = Integer(id), level = Integer(level) }
end

local function MissingAPI(ah, verify)
    if not ah then return "C_AuctionHouse" end
    if type(ah.MakeItemKey) ~= "function" then return "MakeItemKey" end
    if type(ah.IsThrottledMessageSystemReady) ~= "function" then return "IsThrottledMessageSystemReady" end
    if not C_Timer or type(C_Timer.NewTimer) ~= "function" then return "C_Timer.NewTimer" end
    if verify then
        if type(ah.SendSearchQuery) ~= "function" then return "SendSearchQuery" end
        if not GetTime then return "GetTime" end
    elseif type(ah.SearchForItemKeys) ~= "function" then return "SearchForItemKeys"
    elseif type(ah.GetBrowseResults) ~= "function" then return "GetBrowseResults" end
end

local function ItemLevel(levels, id)
    local level = levels and levels[id]
    if Security.IsSecretValue(level) then return nil, "restricted" end
    if level == nil then return 0 end
    if not Integer(level) then return nil, "invalid" end
    return level
end

local function MakeKey(ah, id, level, required)
    local ok, key
    if level == 0 and (not required or required == 0) then ok, key = pcall(ah.MakeItemKey, id) end
    if not ok or not Readable(key) then
        ok, key = pcall(ah.MakeItemKey, id, level, 0, 0)
    end
    if not ok or not Readable(key) then return nil, CallError(ok, key) end
    local actual, ilvl = Integer(key.itemID), KeyNumber(key.itemLevel)
    local suffix, pet = KeyNumber(key.itemSuffix), KeyNumber(key.battlePetSpeciesID)
    -- 普通材料的默认键可带真实装等（如梦叶草 54）。指定装等的物品只兼容本级和零键。
    if actual == id and ilvl and suffix == 0 and pet == 0 and
        (ilvl == level or level == 0 and (not required or required == 0 or ilvl == required)) then
        return key, nil, ilvl
    end
    return nil, ("itemID=%s itemLevel=%s itemSuffix=%s battlePetSpeciesID=%s"):format(
        actual or "?", ilvl or "?", suffix or "?", pet or "?")
end

local function ItemKeys(ah, ids, index, levels, log)
    local id = Integer(ids[index])
    if not id or id == 0 then
        Issue(log, "itemID", "index=" .. index)
        return
    end
    local level, reason = ItemLevel(levels, id)
    if not level then
        Issue(log, "itemLevel", reason, id)
        return
    end
    local key, problem, resolved = MakeKey(ah, id, level)
    if not key then Issue(log, "MakeItemKey", problem, id, level) end
    if level == 0 then
        if resolved and resolved > 0 and not log.nativeID then
            log.nativeID, log.nativeLevel = id, resolved
        end
        return id, level, key
    end
    local other, why, actual = MakeKey(ah, id, 0, level)
    if not other and key then Issue(log, "MakeItemKey", why, id, 0) end
    if not key then return id, level, other end
    if actual == level then other = nil end
    return id, level, key, other
end

-- 浏览页没有各档库存。只从带有物品身份的搜索结果构建深度，排除自己的挂单与仅竞拍项。
local function ReadDepth(ah, id, key, commodity)
    if ah.HasSearchResults then
        local check = commodity and MakeKey(ah, id, 0) or key
        if not check or Security.SafeBoolean(ah.HasSearchResults(check)) ~= true then return end
    end
    local query = commodity and id or key
    local size, get, full
    if commodity then
        size, get, full = ah.GetNumCommoditySearchResults, ah.GetCommoditySearchResultInfo, ah.HasFullCommoditySearchResults
    else
        size, get, full = ah.GetNumItemSearchResults, ah.GetItemSearchResultInfo, ah.HasFullItemSearchResults
    end
    if not size or not get then return end
    local n = Integer(size(query))
    if not n or n > 1000 then return end
    local complete = full and Security.SafeBoolean(full(query)) == true
    if not complete and (not commodity or n == 0) then return end
    local tiers, total, previous = {}, 0, 0
    for i = 1, n do
        local row = get(query, i)
        if not Readable(row) then return end
        local qty, price = Integer(row.quantity)
        if not qty then return end
        if commodity then
            if Integer(row.itemID) ~= id then return end
            local own = Integer(row.numOwnerItems)
            if not own and Security.SafeBoolean(row.containsOwnerItem) == false then own = 0 end
            price = Integer(row.unitPrice)
            if not own or own > qty or not price or price == 0 then return end
            -- 原生商品页按价格升序分页，尚未加载的部分不能拿最低价外推。
            if not complete and price < previous then return end
            previous = price
            qty = qty - own
        else
            if not Readable(row.itemKey) or Integer(row.itemKey.itemID) ~= id or qty ~= 1
                or KeyNumber(row.itemKey.itemLevel) ~= KeyNumber(key.itemLevel)
                or KeyNumber(row.itemKey.itemSuffix) ~= KeyNumber(key.itemSuffix) then return end
            if Security.SafeBoolean(row.containsOwnerItem) == false
                and not Security.IsSecretValue(row.containsAccountItem) and not row.containsAccountItem then
                price = Integer(row.buyoutAmount)
            end
        end
        if price and price > 0 and qty > 0 then
            local last = tiers[#tiers]
            if last and last.price == price then last.quantity = last.quantity + qty
            else tiers[#tiers + 1] = { price = price, quantity = qty } end
            total = total + qty
        end
    end
    if not complete and total == 0 then return end
    table.sort(tiers, function(a, b) return a.price < b.price end)
    return { tiers = tiers, price = tiers[1] and tiers[1].price, quantity = total, partial = not complete }
end

function Scan:Depth(id, key, commodity, level)
    if not commodity and (not Readable(key) or Integer(key.itemID) ~= id or not MatchesLevel(key, level)) then return end
    local ok, quote = pcall(ReadDepth, C_AuctionHouse, id, key, commodity)
    if ok then return quote end
    return nil, CallError(false, quote)
end

local detailEvents = {
    "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED",
    "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "AUCTION_HOUSE_NEW_RESULTS_RECEIVED",
}

-- RECEIVED 没有 ID，不能拿它单独确认任何一个商品。
function Scan:OnDetails(owner, callback)
    local function OnEvent(event, value)
        if Security.IsSecretValue(value) then return end
        if type(value) == "number" then
            if Integer(value) then callback(value, nil, true) end
        elseif Readable(value) then
            local id = Integer(value.itemID)
            if not id then return end
            local commodity = false
            if event == "AUCTION_HOUSE_NEW_RESULTS_RECEIVED" then
                local ah = C_AuctionHouse
                local ok, info = pcall(ah.GetItemKeyInfo, value)
                if not ok or not Readable(info) then return end
                commodity = Security.SafeBoolean(info.isCommodity)
                if commodity == nil then return end
            end
            callback(id, value, commodity)
        end
    end
    for _, event in ipairs(detailEvents) do ns.Event:On(event, OnEvent, owner) end
end

function Scan:New(isVisible)
    return setmetatable({ isVisible = isVisible, running = false }, self)
end

function Scan:Cancel()
    if not self.running then return end
    if self.log then
        self.log.status = self.log.status or "interrupted"
        self.log = nil
    end
    if self.inFlight then cancelledRequest = true; self.inFlight = nil end
    self.running, activeHandler = false, nil
    if self.timer then self.timer:Cancel(); self.timer = nil end
    ns.Event:OffOwner(self)
end

-- 批查没有拿到完整方案时，只复核少量候选。与浏览共用互斥、可取消的单计时器。
local nextQuery = 0
function Scan:Verify(ids, levels, callback, log)
    local ah = C_AuctionHouse
    log = log or {}
    if activeHandler or #ids == 0 or not self.isVisible() then log.status = "skipped"; return false end
    local missing = MissingAPI(ah, true)
    if missing then
        log.status = "unsupported"
        Issue(log, missing, "missing")
        return false
    end
    local index, limit, misses = 0, math.min(#ids, 8), 0
    log.limit, log.attempts = limit, 0
    local pending, send, receive, finish, cold, warmed
    local lastKey, lastCommodity, confirming, previous
    local function delay(seconds, fn)
        if self.timer then self.timer:Cancel() end
        local handle
        handle = C_Timer.NewTimer(seconds, function()
            if self.timer ~= handle or activeHandler ~= receive then return end
            self.timer = nil
            if not self.isVisible() then finish("interrupted") else fn() end
        end)
        self.timer = handle
    end
    function finish(reason)
        log.status = reason
        self.inFlight = nil
        self:Cancel()
        callback(reason, index, limit)
    end
    local function advance(quote, failure)
        local id = pending
        previous, lastKey, lastCommodity, confirming = id, nil, nil, nil
        pending, self.inFlight = nil, nil
        misses = quote and 0 or misses + 1
        callback("checking", index, limit, id, quote)
        if activeHandler ~= receive then return end
        if misses >= 2 then return finish(failure or "timeout") end
        if index == limit then return finish(failure or "complete") end
        delay(math.max(.1, nextQuery - GetTime()), send)
    end
    local function timeout()
        -- 必须先收到与本次请求匹配的带 ID 通知，才能在计时器里复核缓存。
        local quote, problem
        if lastCommodity ~= nil then
            quote, problem = self:Depth(pending, lastKey, lastCommodity, levels and levels[pending])
            if not quote then Issue(log, "ReadDepth", problem or "no depth", pending) end
        else
            Issue(log, "SendSearchQuery", "no event", pending)
        end
        advance(quote)
    end
    function receive(id, key, commodity)
        if activeHandler ~= receive or not pending then return end
        if id == previous and id ~= pending then return end
        if id ~= pending then return finish("interrupted") end
        if not commodity and not MatchesLevel(key, levels and levels[id]) then return end
        if confirming == "partial" then return end
        lastKey, lastCommodity = key, commodity
        local quote = self:Depth(id, key, commodity)
        if not quote then return end
        if not quote.partial and quote.quantity > 0 then return advance(quote) end
        -- 首档或空页都可能早于完整挂单。同一请求只安排一次补读，不被重复事件无限推迟。
        if not confirming then delay(.4, timeout) end
        confirming = quote.partial and "partial" or "empty"
    end
    local waiting
    function send()
        local ok, ready = pcall(ah.IsThrottledMessageSystemReady)
        if not ok or Security.SafeBoolean(ready) ~= true then
            if waiting then
                Issue(log, "IsThrottledMessageSystemReady", CallError(ok, ready), ids[index + 1])
                return finish("busy")
            end
            waiting = true
            return delay(2, send)
        end
        waiting = nil
        -- 键无效时没有发送请求，不计入连续请求失败，也不覆盖上一个回包的物品身份。
        local id, _, primary, alternate
        repeat
            id, _, primary, alternate = ItemKeys(ah, ids, index + 1, levels, log)
            if not primary then
                index, warmed = index + 1, nil
                log.skipped = (log.skipped or 0) + 1
                if index == limit then return finish(log.attempts == 0 and "unsupported" or "complete") end
            end
        until primary
        local key = alternate or primary
        if ah.GetItemKeyInfo then
            local known, info = pcall(ah.GetItemKeyInfo, key)
            if not known then Issue(log, "GetItemKeyInfo", CallError(false, info), id, key.itemLevel) end
            if known and not Readable(info) and not warmed then
                cold, warmed = id, true
                return delay(.6, function() cold = nil; send() end)
            end
            if alternate and known and Readable(info) and Security.SafeBoolean(info.isCommodity) == false then
                key = primary
            end
        end
        pending, index, warmed = id, index + 1, nil
        self.inFlight, nextQuery = true, GetTime() + 1
        delay(3, timeout)
        log.attempts = log.attempts + 1
        local sent, result = pcall(ah.SendSearchQuery, key, {}, false)
        if activeHandler == receive and pending and (not sent or Security.IsSecretValue(result) or result == false) then
            -- 个别物品无法查询时仍可校准同方案的另一项，沿用两次连续失败即停的上限。
            Issue(log, "SendSearchQuery", CallError(sent, result), id, key.itemLevel)
            advance(nil, "unsupported")
        end
    end
    self.running, activeHandler, self.log = true, receive, log
    self:OnDetails(self, receive)
    ns.Event:On("ITEM_KEY_ITEM_INFO_RECEIVED", function(_, id)
        if cold and Integer(id) == cold then cold = nil; delay(0, send) end
    end, self)
    ns.Event:On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
        if waiting then delay(0, send) end
    end, self)
    local function abort(event)
        if activeHandler == receive then log.event = event; finish("interrupted") end
    end
    ns.Event:On("AUCTION_HOUSE_CLOSED", abort, self)
    ns.Event:On("AUCTION_HOUSE_DISABLED", abort, self)
    ns.Event:On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", abort, self)
    delay(math.max(.15, nextQuery - GetTime()), send)
    callback("checking", 0, limit)
    return true
end

function Scan:Start(ids, levels, callback, log)
    local ah, prices, done, total = C_AuctionHouse, {}, 0, #ids
    log = log or {}
    log.total, log.done, log.attempts = total, 0, 0
    local function StopBeforeSend(status)
        log.status = status
        return callback(status, prices, 0, total)
    end
    if activeHandler then return StopBeforeSend("busy") end
    if total == 0 then return StopBeforeSend("complete") end
    if not self.isVisible() then return StopBeforeSend("interrupted") end
    local missing = MissingAPI(ah, false)
    if missing then
        Issue(log, missing, "missing")
        return StopBeforeSend("unsupported")
    end

    local batch, last, waiting, OnEvent, Browse, Send
    -- done 是原清单的处理位置。只有收到完整回包的 ID 才进入 checked 和批查计数。
    local checkedIDs = {}
    local restarting = cancelledRequest or self.completing
    local started = false
    local function Finish(status, api, detail, id, level)
        log.status = status
        if api then Issue(log, api, detail, id, level) end
        -- 批量接口只返回整批的错误，保留已验证的请求清单，不把首项当成坏物品。
        if status ~= "complete" and batch and last > done then
            local requested = {}
            for i = done + 1, last do
                local item = Integer(ids[i])
                if item and batch[item] then requested[#requested + 1] = item end
            end
            log.ids = table.concat(requested, ",")
            log.sent, log.responded, log.notified = batch.sent, batch.responded, batch.notified
        end
        self.inFlight = nil
        self:Cancel()
        self.completing = true
        callback(status, prices, log.done, total, checkedIDs, done)
        self.completing = nil
    end

    local function Delay(seconds, action)
        if self.timer then self.timer:Cancel() end
        local timer
        timer = C_Timer.NewTimer(seconds, function()
            if activeHandler ~= OnEvent or self.timer ~= timer then return end
            self.timer = nil
            if not self.isVisible() then return Finish("interrupted") end
            action()
        end)
        self.timer = timer
    end

    local function Timeout()
        if batch and batch.empty then return Browse(true) end
        if batch and batch.responded and batch.notified and not batch.partial then
            -- 有些响应只更新浏览缓存。仅补收当前批次的非空结果，不靠通用回执判定无货。
            local ok, rows = pcall(ah.GetBrowseResults)
            if ok and Readable(rows) and #rows > 0 then return Browse(true, rows) end
        end
        Finish("timeout")
    end

    local function Started()
        if not started then
            started = true
            callback("progress", prices, 0, total)
        end
    end

    local function Advance()
        for id in pairs(batch) do
            if type(id) == "number" then
                checkedIDs[id] = true
                log.done = log.done + 1
            end
        end
        done, batch, self.inFlight = last, nil, nil
        if done == total then return Finish(log.done > 0 and "complete" or "unsupported") end
        -- 同一响应可能连续触发多个浏览事件，下一批不能接收上一批的尾事件。
        started = true
        Delay(0.1, Send)
        callback("progress", prices, log.done, total, checkedIDs, done)
    end

    local warmed
    function Send()
        local ok, ready = pcall(ah.IsThrottledMessageSystemReady)
        if not ok or Security.SafeBoolean(ready) == nil then
            return Finish("unsupported", "IsThrottledMessageSystemReady", CallError(ok, ready))
        end
        if not ready then
            if not waiting then
                waiting = true
                Delay(TIMEOUT, function()
                    if done == 0 then Finish("busy", "IsThrottledMessageSystemReady", "false") else Timeout() end
                end)
                Started()
            end
            return
        end

        local keys, cold, skipped = {}, false, 0
        batch, last, waiting, cancelledRequest = {}, done, false, nil
        for i = done + 1, math.min(done + BATCH, total) do
            if #keys == BATCH then break end
            local id, level, key, alternate = ItemKeys(ah, ids, i, levels, log)
            if key then
                if alternate and #keys + 2 > BATCH then break end
                keys[#keys + 1] = key
                if alternate then keys[#keys + 1] = alternate end
                batch[id] = level
                if not warmed and ah.GetItemKeyInfo then
                    local known, info = pcall(ah.GetItemKeyInfo, alternate or key)
                    if not known and not log.issues then Issue(log, "GetItemKeyInfo", CallError(false, info), id, level) end
                    if known and not Readable(info) then cold = true end
                end
            else
                skipped = skipped + 1
            end
            last = i
        end
        if cold then
            -- 仅等一次，避免一个未缓存的物品长期阻塞整批。
            batch, warmed = nil, true
            Delay(.35, Send)
            Started()
            return
        end
        warmed = nil
        if skipped > 0 then log.skipped = (log.skipped or 0) + skipped end
        if #keys == 0 then return Advance() end
        Delay(TIMEOUT, Timeout)
        self.inFlight = true
        log.attempts, log.keyCount, log.event = log.attempts + 1, #keys, nil
        local success, result = pcall(ah.SearchForItemKeys, keys, {})
        if activeHandler ~= OnEvent or not batch then return end
        if not success or Security.IsSecretValue(result) or result == false then
            return Finish("unsupported", "SearchForItemKeys", CallError(success, result))
        end
        Started()
    end

    local function More()
        -- 先让原生面板续查。每次收到新的一页后再核对是否仍有缺页。
        Delay(TIMEOUT, Timeout)
        if batch.sent or batch.queued or not ah.RequestMoreBrowseResults then return end
        local ok, ready = pcall(ah.IsThrottledMessageSystemReady)
        if not ok or Security.SafeBoolean(ready) == nil then
            return Finish("unsupported", "IsThrottledMessageSystemReady", CallError(ok, ready))
        end
        if not ready then batch.wantMore = true; return end
        batch.wantMore = nil
        local sent, err = pcall(ah.RequestMoreBrowseResults)
        if not sent then Finish("interrupted", "RequestMoreBrowseResults", CallError(false, err)) end
    end

    local function ConfirmBrowse()
        -- 清空旧列表也可能触发 UPDATED。仅在本次发送收到回执后缩短复核等待。
        if batch.responded and (batch.empty or batch.notified) and not batch.confirming and not batch.partial then
            local ok, ready = pcall(ah.IsThrottledMessageSystemReady)
            if not ok or Security.SafeBoolean(ready) ~= true then return end
            batch.confirming = true
            Delay(0.5, Timeout)
        end
    end

    function Browse(recheck, added)
        local ok, rows = true, added
        if Security.IsSecretValue(rows) then return Finish("interrupted") end
        if rows == nil then ok, rows = pcall(ah.GetBrowseResults) end
        if not ok or not Readable(rows) then return Finish("interrupted", "GetBrowseResults", CallError(ok, rows)) end
        local found = added and batch.found or {}
        for _, row in ipairs(rows) do
            local key = Readable(row) and row.itemKey
            local id = Readable(key) and Integer(key.itemID)
            -- 没有请求号，混入其他搜索时整批弃用，保留之前已完成的批次。
            if not id or not batch[id] then return Finish("interrupted") end
            if MatchesLevel(key, batch[id]) then
                local price, quantity = Integer(row.minPrice), Integer(row.totalQuantity)
                if price and price > 0 and quantity and quantity > 0 and (not found[id] or price < found[id].price) then
                    found[id] = { price = price, quantity = quantity }
                end
            end
        end
        if #rows == 0 and not (added and batch.partial) and not recheck then
            batch.empty = true
            ConfirmBrowse()
            return
        end
        batch.empty = nil
        if ah.HasFullBrowseResults then
            local checked, full = pcall(ah.HasFullBrowseResults)
            if not checked or Security.SafeBoolean(full) == nil then
                return Finish("interrupted", "HasFullBrowseResults", CallError(checked, full))
            end
            if not full then
                if recheck and #rows == 0 then return Finish("timeout") end
                batch.found = found
                if not batch.partial or added then
                    batch.pages = (batch.pages or 0) + 1
                    if batch.pages > BATCH then return Finish("timeout") end
                    batch.partial, batch.sent, batch.queued, batch.responded = true, false, false, false
                    batch.wantMore = nil
                    Delay(0.25, More)
                end
                return
            end
        end
        if #rows == 0 and recheck then
            local checked, ready = pcall(ah.IsThrottledMessageSystemReady)
            if not checked or Security.SafeBoolean(ready) ~= true then return Finish("timeout") end
        end
        for id, quote in pairs(found) do prices[id] = quote end
        Advance()
    end

    function OnEvent(event, key)
        if activeHandler ~= OnEvent then return end
        log.event = event
        if not self.isVisible() then return Finish("interrupted") end
        if event == "AUCTION_HOUSE_CLOSED" or event == "AUCTION_HOUSE_DISABLED" then
            return Finish("interrupted")
        end
        -- 上一次取消不等于服务器撤回请求，等节流解除前不接收它的尾事件。
        if not batch and (waiting or warmed or restarting and done == 0)
            and event ~= "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then return end
        if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
            if waiting then Send()
            elseif batch and batch.wantMore then More()
            elseif batch then ConfirmBrowse() end
        elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT" then
            if not batch or batch.sent then return Finish("interrupted") end
            batch.sent = true
        elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED" then
            if batch and batch.sent then
                batch.responded = true
                ConfirmBrowse()
            end
        elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED" then
            if not batch or batch.sent or batch.queued then return Finish("busy") end
            batch.queued = true
        elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
            Finish("busy")
        elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
            Finish("browseFailed")
        elseif event == "AUCTION_HOUSE_NEW_RESULTS_RECEIVED" then
            -- nil 只说明是浏览请求，不能证明共享结果已更新或属于本批。
            if Security.IsSecretValue(key) or key ~= nil then return Finish("interrupted") end
            if batch then
                batch.notified = true
                ConfirmBrowse()
            end
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            if batch then Browse() end
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            -- 首次增量可早于节流回执。Browse 会逐项核对本批 ID、装等与完整性。
            if Security.IsSecretValue(key) then return Finish("interrupted") end
            if batch and (key ~= nil or batch.partial or batch.empty or batch.responded) then Browse(false, key) end
        else
            Finish("interrupted")
        end
    end

    self.running, activeHandler, self.log = true, OnEvent, log
    for _, event in ipairs(events) do ns.Event:On(event, OnEvent, self) end
    if self.completing then
        Delay(0.1, Send)
        Started()
    else
        Send()
    end
end
