local _, ns = ...
ns = _G.YUI or ns

local GUI2 = ns.GUI2
local Search = {}
Search.__index = Search
ns.AuctionHelperSearch = Search

local WAIT_SECONDS = 5
local BROWSE_SECONDS, CHECK_DELAY = 15, .2

local function IsSecret(value)
    local security = ns.API.Security
    return security and security.IsSecretValue and security.IsSecretValue(value)
end

function Search:RefreshTooltip(button)
    if button and button:IsVisible() and GameTooltip and GameTooltip:IsOwned(button) then
        local onEnter = button:GetScript("OnEnter")
        if onEnter then onEnter(button) end
    end
end

function Search:StopWaiting()
    self.pending, self.fill = nil, nil
    if self.categoryEvent then
        self.auctionHouse:UnregisterCallback(self.categoryEvent, self)
        self.categoryEvent = nil
    end
    if self.timer then self.timer:Cancel(); self.timer = nil end
    if self.fillTimer then self.fillTimer:Cancel(); self.fillTimer = nil end
    ns.Event:OffOwner(self)
    if self.spinner then self.spinner:Hide() end
end

function Search:Cancel(reason)
    local trace = self.fill and self.fill.trace or self.pending and self.pending.trace
    if trace then trace.status = reason or "cancelled" end
    self.submission = nil
    if self.trade then self.trade:Interrupt() end
    local button = self.button
    self:StopWaiting()
    self.button, self.status = nil, nil
    if self.overlay then self.overlay:Hide() end
    self:RefreshTooltip(button)
end

function Search:SetStatus(status)
    self.status = status
    if not self.overlay then
        self.overlay = GUI2:CreateFrame(self.helper, { mouse = false })
        -- 原生模板自行播放/停止动画，避免每个物品常驻 OnUpdate。
        self.spinner = GUI2:CreateFrame(self.overlay, { template = "SpinnerTemplate", mouse = false })
        self.spinner:SetSize(24, 24)
        self.spinner:SetPoint("CENTER")
        self.warning = GUI2:CreateTexture(self.overlay, { layer = "OVERLAY" })
        self.warning:SetAtlas("Professions_Icon_Warning")
        self.warning:SetSize(14, 12)
        self.warning:SetPoint("TOPRIGHT", 1, -1)
    end
    self.overlay:SetParent(self.button)
    self.overlay:ClearAllPoints()
    self.overlay:SetAllPoints(self.button)
    self.overlay:SetFrameLevel(self.button:GetFrameLevel() + 1)
    self.spinner:SetShown(status == "loading")
    self.warning:SetShown(status ~= "loading")
    self.overlay:Show()
    self:RefreshTooltip(self.button)
end

function Search:AddTooltip(button, tooltip)
    if self.button == button and self.status then
        local L = ns.Locale:Get("AuctionHelper")
        tooltip:AddLine(L["search." .. self.status], 1, 0.82, 0, true)
    end
end

function Search:IsAvailable(button)
    local bar = self.auctionHouse.SearchBar
    return self.isEnabled() and self.helper:IsVisible() and self.auctionHouse:IsVisible()
        and button:IsVisible() and bar and bar.SearchBox and bar.SearchButton
end

-- 选中商品前后分别计时。浏览列表时的停留不占用购买页加载时间。
function Search:ArmFillTimeout(fill, seconds)
    if self.timer then self.timer:Cancel() end
    fill.deadline = GetTime() + seconds
    local selected = fill.selected
    self.timer = C_Timer.NewTimer(seconds, function()
        if self.fill == fill and fill.selected == selected then
            self:Cancel(selected and "load-timeout" or "selection-timeout")
        end
    end)
end

local function AvailableQuantity(display, fill)
    local ah, id = C_AuctionHouse, fill.itemID
    if not display.resultsLoaded then return end
    local key = ah.MakeItemKey(id)
    local security = ns.API.Security
    if IsSecret(key) or type(key) ~= "table" or (security and security.CanAccessTable and security.CanAccessTable(key) == false)
        or IsSecret(key.itemID) or key.itemID ~= id then return end
    local ready = ah.HasSearchResults(key)
    if IsSecret(ready) or ready ~= true then return end
    local available = ah.GetCommoditySearchResultsQuantity(id)
    if IsSecret(available) or type(available) ~= "number" or available <= 0 or available % 1 ~= 0 then return end
    if available >= fill.quantity then return available end
    local full = ah.HasFullCommoditySearchResults(id)
    if IsSecret(full) then return end
    if full == true then return available end
    -- 大单可能要先选中已有档位，原生列表才会加载下一页。
    if full == false and fill.rechecked and available > 1 then return available, true end
end

local function RecordQuantity(fill, display)
    local trace = fill.trace
    if not trace then return end
    local actual = display:GetQuantitySelected()
    if not IsSecret(actual) and type(actual) == "number" then trace.actual = actual end
    trace.status = trace.actual == fill.quantity and "filled" or "checked"
end

function Search:CheckFill(fill)
    local house = self.auctionHouse
    local display = house.CommoditiesBuyFrame.BuyDisplay
    local id = display:GetItemID()
    if GetTime() >= fill.deadline or not self:IsAvailable(self.button)
        or self.button.primaryID ~= fill.itemID or not display:IsVisible()
        or IsSecret(id) or (id ~= nil and id ~= fill.itemID) or (house.BuyDialog and house.BuyDialog:IsShown()) then
        self:Cancel("selection-changed")
        return
    end
    local trace = fill.trace
    -- 71619 首次选中时已收到 SetItemIDAndPrice，但原生 GetItemID 依赖尚未到达的物品链接。
    -- 只等当前物品，下一帧重新核对购买页。沿用原截止时间，不重新搜索。
    if id == nil then
        if fill.sent then self:Cancel("link-lost"); return end
        fill.waitingLink = true
        if not fill.linkListener then
            fill.linkListener = true
            if trace then trace.waitedForLink = true end
            ns.Event:On("GET_ITEM_INFO_RECEIVED", function(_, itemID, success)
                if self.fill ~= fill or not fill.waitingLink or IsSecret(itemID) or itemID ~= fill.itemID then return end
                if IsSecret(success) or not success then self:Cancel("item-info-failed"); return end
                self:ScheduleFill()
            end, self)
        end
        return
    end
    if fill.waitingLink then
        fill.waitingLink = false
        if trace then trace.linkReady = true end
    end
    local event = AuctionHouseFrameMixin.Event.CommoditiesQuantitySelectionChanged
    if fill.sent then
        -- 原生列表之前被压到 0 时，RefreshScrollFrame 会再广播一次 1。
        -- 只恢复仍为 1 且库存充足的情况，手动改量或选档已在入口取消。
        local quantity = display:GetQuantitySelected()
        local available = not IsSecret(quantity) and quantity == 1 and AvailableQuantity(display, fill)
        self:StopWaiting()
        self.button = nil
        if available and available > 1 then
            house:TriggerEvent(event, fill.quantity)
            if trace then trace.restored = true end
        end
        RecordQuantity(fill, display)
        return
    end
    local available, partial = AvailableQuantity(display, fill)
    if not available then
        if trace then trace.waitedFor = display.resultsLoaded and "supply" or "results" end
        -- RECEIVED 可能比可读挂单早一帧。只补查一次缓存，之后等带 ID 的增量事件。
        if display.resultsLoaded and not fill.rechecked then
            self:ScheduleFill(CHECK_DELAY)
        end
        return
    end

    if fill.preview then
        if partial then return end
        local current = display:GetQuantitySelected()
        if IsSecret(current) or (current ~= fill.preview and current ~= 1) then
            self:Cancel()
            return
        end
    end
    -- 71619 按传入数量去重。首批只能买 2 件就先选 2，传入 330 会使原生控件忽略后续的 330。
    fill.sent = true
    if trace then
        trace.status = partial and "preview" or "submitted"
        trace.available = available
    end
    house:TriggerEvent(event, partial and available or fill.quantity)
    if self.fill ~= fill then return end
    if partial then
        -- 仅一次临时选档。保留原截止时间，后续只响应当前商品的结果事件。
        local current = display:GetQuantitySelected()
        if IsSecret(current) or type(current) ~= "number" then self:Cancel(); return end
        fill.preview, fill.sent = current, nil
    elseif fill.quantity > 1 and available > 1 then
        self:ScheduleFill(CHECK_DELAY)
    else
        RecordQuantity(fill, display)
        self:StopWaiting()
        self.button = nil
    end
end

-- 结果合并到下一帧。补读期间的增量不能提前消耗补读机会，也不能延长等待。
function Search:ScheduleFill(delay)
    local fill = self.fill
    if not fill or not fill.selected or self.fillTimer or (fill.sent and not delay) then return end
    local timer
    timer = C_Timer.NewTimer(delay or 0, function()
        if self.fill ~= fill or self.fillTimer ~= timer then return end
        self.fillTimer = nil
        if delay then fill.rechecked = true end
        self:CheckFill(fill)
    end)
    self.fillTimer = timer
end

function Search:InstallFillHooks()
    if self.fillHooksInstalled then return true end
    local house = self.auctionHouse
    local frame = house.CommoditiesBuyFrame
    local display = frame and frame.BuyDisplay
    local input = display and display.QuantityInput and display.QuantityInput.InputBox
    local list = frame and frame.ItemList
    local events = AuctionHouseFrameMixin and AuctionHouseFrameMixin.Event
    if not (input and input.HookScript and list and list.SetSelectedEntry and list.GetSelectedEntry and display.GetItemID
        and display.GetQuantitySelected and frame.SetItemIDAndPrice and events and events.CommoditiesQuantitySelectionChanged
        and house.TriggerEvent and AuctionHouseFrameDisplayMode.CommoditiesBuy
        and C_AuctionHouse and C_AuctionHouse.GetCommoditySearchResultsQuantity and C_AuctionHouse.HasFullCommoditySearchResults
        and C_AuctionHouse.MakeItemKey and C_AuctionHouse.HasSearchResults) then return false end

    self.fillHooksInstalled = true
    local function CancelFill(reason)
        if self.fill or (self.pending and self.pending.quantity) then self:Cancel(reason) end
    end
    self.fillSources = setmetatable({}, { __mode = "k" })
    self.onSourceHidden = function(source)
        if self.button == source then CancelFill("source-hidden") end
    end
    input:HookScript("OnTextChanged", function(_, userInput)
        if userInput then CancelFill("manual") end
    end)
    hooksecurefunc(list, "SetSelectedEntry", function(_, rowData)
        if rowData and (self.fill or (self.pending and self.pending.quantity))
            and list:GetSelectedEntry() == rowData then self:Cancel("price-selected") end
    end)
    display:HookScript("OnHide", function() CancelFill("display-hidden") end)
    if house.BuyDialog then house.BuyDialog:HookScript("OnShow", function() CancelFill("confirmation") end) end
    hooksecurefunc(frame, "SetItemIDAndPrice", function(_, itemID)
        local fill = self.fill
        if not fill then return end
        if IsSecret(itemID) or fill.itemID ~= itemID or GetTime() >= fill.deadline then self:Cancel("different-item"); return end
        if fill.selected then return end
        fill.selected = true
        if fill.trace then fill.trace.status = "selected" end
        self:ArmFillTimeout(fill, WAIT_SECONDS)
        self:ScheduleFill()
    end)
    return true
end

function Search:WatchCategory()
    local house, category = self.auctionHouse, AuctionHouseFrameMixin.Event.CategorySelected
    if category and house.RegisterCallback and house.UnregisterCallback then
        self.categoryEvent = category
        house:RegisterCallback(category, function()
            if not self.searching then self:Cancel("category") end
        end, self)
    end
end

function Search:WaitForCommodity(button, name, quantity, trace)
    local fill = { itemID = button.primaryID, searchText = name, quantity = quantity, trace = trace }
    if trace then trace.status = "browsing" end
    -- 保留来源按钮，让贸易局翻页、重排行之前能取消旧请求。
    self.button, self.fill = button, fill
    local function Results(event, itemID)
        if self.fill ~= fill then return end
        if event ~= "COMMODITY_SEARCH_RESULTS_RECEIVED" then
            if IsSecret(itemID) or itemID ~= fill.itemID then return end
        end
        self:ScheduleFill()
    end
    local function Cancel(event) if self.fill == fill then self:Cancel(event) end end
    self:WatchCategory()
    ns.Event:On("COMMODITY_SEARCH_RESULTS_RECEIVED", Results, self)
    ns.Event:On("COMMODITY_SEARCH_RESULTS_UPDATED", Results, self)
    ns.Event:On("COMMODITY_SEARCH_RESULTS_ADDED", Results, self)
    ns.Event:On("COMMODITY_PURCHASE_SUCCEEDED", Cancel, self)
    ns.Event:On("AUCTION_HOUSE_BROWSE_FAILURE", function(event) if not fill.selected then Cancel(event) end end, self)
    ns.Event:On("AUCTION_HOUSE_DISABLED", Cancel, self)
    ns.Event:On("AUCTION_HOUSE_CLOSED", Cancel, self)
    self:ArmFillTimeout(fill, BROWSE_SECONDS)
end

function Search:Submit(button, name, quantity, trace)
    if not self:IsAvailable(button) then self:Cancel(); return end
    self:Cancel()
    local outer = self.searching
    self.searching = true
    -- 原生切页、写搜索框都可能同步触发隐藏或另一项搜索。后来的操作优先。
    if quantity then self.submission = button end
    if self.auctionHouse.SetDisplayMode then
        self.auctionHouse:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    end
    local bar = self.auctionHouse.SearchBar
    if not quantity or self.submission == button then bar.SearchBox:SetText(name) end
    if not quantity or (self.submission == button and self:IsAvailable(button)) then
        if quantity then self:WaitForCommodity(button, name, quantity, trace) end
        bar.SearchButton:Click()
    end
    self.submission, self.searching = nil, outer
end

function Search:Resolve(request, failed)
    if self.pending ~= request then return end
    if not self:IsAvailable(request.button) or (request.quantity and request.button.primaryID ~= request.itemID) then
        self:Cancel()
        return
    end
    local now = GetTime()
    if now > request.deadline or (request.quantity and now == request.deadline) then
        if request.trace then request.trace.status = "name-timeout" end
        self:StopWaiting()
        self:SetStatus("timeout")
        return
    end
    local name = ns.API.Item.GetNameByID(request.itemID)
    if type(name) == "string" and name ~= "" then
        self:Submit(request.button, name, request.quantity, request.trace)
    elseif failed then
        if request.trace then request.trace.status = "name-failed" end
        self:StopWaiting()
        self:SetStatus("failed")
    end
end

function Search:Start(button, quantity, trace)
    self:Cancel()
    if not self:IsAvailable(button) then return end
    if not ns.IsForever or type(quantity) ~= "number"
        or IsSecret(quantity)
        or quantity <= 0 or quantity % 1 ~= 0 or not self:InstallFillHooks() then
        if trace and trace.requested then trace.status = "unavailable" end
        quantity = nil
    elseif not self.fillSources[button] then
        button:HookScript("OnHide", self.onSourceHidden)
        self.fillSources[button] = true
    end
    local name = ns.API.Item.GetNameByID(button.primaryID)
    if type(name) == "string" and name ~= "" then
        self:Submit(button, name, quantity, trace)
        return
    end

    self.button = button
    local request = { button = button, itemID = button.primaryID, quantity = quantity, trace = trace, deadline = GetTime() + WAIT_SECONDS }
    if trace and quantity then trace.status = "waiting-name" end
    self.pending = request
    self:SetStatus("loading")
    if quantity then
        if self.pending ~= request then return end
        self:WatchCategory()
        ns.Event:On("AUCTION_HOUSE_DISABLED", function() self:Cancel() end, self)
    end
    ns.Event:On("ITEM_DATA_LOAD_RESULT", function(_, itemID, success)
        if itemID == request.itemID then self:Resolve(request, success == false) end
    end, self)
    ns.Event:On("AUCTION_HOUSE_CLOSED", function() self:Cancel() end, self)
    self.timer = C_Timer.NewTimer(WAIT_SECONDS, function()
        -- 超时即终止，避免 timer 延后到下一帧时重新发起过期搜索。
        if self.pending == request then
            if trace then trace.status = "name-timeout" end
            self:StopWaiting()
            self:SetStatus("timeout")
        end
    end)
    -- 先建立状态与监听；已缓存的数据可能同步派发加载结果。
    C_Item.RequestLoadItemDataByID(request.itemID)
end

function Search:Create(helper, auctionHouse, isEnabled)
    local controller = setmetatable({ helper = helper, auctionHouse = auctionHouse, isEnabled = isEnabled }, self)
    local function CancelExternalSearch(reason)
        if controller.searching then return end
        local request = controller.fill or controller.pending
        if request and request.trace then request.trace.cancelStage = request.trace.status end
        controller:Cancel(reason)
    end
    local bar = auctionHouse.SearchBar
    bar.SearchBox:HookScript("OnTextChanged", function(box, userInput)
        if controller.searching then return end
        local fill = controller.fill
        if not fill and not controller.pending then return CancelExternalSearch("search-text") end
        if IsSecret(userInput) or type(userInput) ~= "boolean" then return CancelExternalSearch("search-unknown") end
        if userInput then return CancelExternalSearch("search-manual") end
        if not fill then return CancelExternalSearch("search-text") end
        -- SetText 的通知可能晚于搜索按钮返回。只忽略当前预填自己写入的同名文字。
        local text = box:GetText()
        if IsSecret(text) or type(text) ~= "string" or IsSecret(fill.searchText) then
            return CancelExternalSearch("search-unreadable")
        end
        if text ~= fill.searchText then return CancelExternalSearch("search-text") end
        if fill.trace then fill.trace.ignoredSearchText = true end
    end)
    bar.SearchBox:HookScript("OnEnterPressed", function() CancelExternalSearch("search-enter") end)
    bar.SearchButton:HookScript("OnClick", function() CancelExternalSearch("search-button") end)
    -- 分类、收藏及其他入口也可能直接发送搜索，而不点击搜索按钮。
    hooksecurefunc(auctionHouse, "SendBrowseQuery", function() CancelExternalSearch("browse-query") end)
    hooksecurefunc(auctionHouse, "SetDisplayMode", function(_, mode)
        -- 71619 的 SelectBrowseResult 先设置商品 ID，再进入购买页。
        if controller.fill and controller.fill.selected and mode == AuctionHouseFrameDisplayMode.CommoditiesBuy then return end
        CancelExternalSearch("display-mode")
    end)
    helper:HookScript("OnHide", function() controller:Cancel() end)
    return controller
end
