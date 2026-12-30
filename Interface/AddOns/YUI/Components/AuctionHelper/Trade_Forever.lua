-- 无限服贸易局。仅在拍卖行助手中由玩家打开，报价不写入个人配置。
local addonName, addonNs = ...
local ns = _G.YUI or addonNs
if not ns.IsForever then return end

local Trade = {}
Trade.__index = Trade
ns.AuctionHelperTrade = Trade
local GUI, Item, Security = ns.GUI2, ns.API.Item, ns.API.Security
local Rank, Scan = ns.AuctionHelperTradeRank, ns.AuctionHelperTradeScan
local Progress = ns.AuctionHelperTradeProgress
local product = ns.GetAddonProductId and ns:GetAddonProductId(addonName, "auction_helper")
    or ns.ProductId or "auction_helper"
local MIN_HEIGHT, WIDTH, TOP, FOOTER = 62, 330, 131, 54
local CRATE_PRICE_WIDTH = 104

local function BagCount(id)
    return Security.SafeNumber(Item.GetCount(id, false))
end
local function BuyAll() return 0 end

local function Positive(n)
    n = Security.SafeNumber(n)
    return n and n > 0 and n <= 9007199254740991 and n % 1 == 0 and n or nil
end

-- 只读已加载的本服快照。绝不触发全服扫描，也不从存档读取其他区服价格。
local function ReadSnapshot(supply, id, now)
    local q = supply(id)
    if type(q) ~= "table" or Security.IsSecretValue(q) or Security.CanAccessTable(q) == false
        or Security.SafeBoolean(q.complete) ~= true or Security.IsSecretValue(q.forced) or q.forced then return end
    local stamp, expires = Positive(q.observedAt), Positive(q.expiresAt)
    if not stamp or not expires or stamp > now or now - stamp > 86400 or expires <= now then return end
    local quantity, price = Positive(q.quantity), Positive(q.lowest) or Positive(q.market)
    if quantity and price then return { quantity = quantity, price = price, reference = date("%m/%d %H:%M", stamp) } end
end

local function ReadDaily(api, id, today)
    if Security.SafeNumber(api.GetAuctionAgeByItemID("YUI", id)) ~= 0 then return end
    local price = Positive(api.GetAuctionPriceByItemID("YUI", id))
    if price then return { price = price, reference = today } end
end

local function FillReferences(prices, ids, first, last, L)
    if first > last then return end
    local bridge = type(_G.DF_NS) == "table" and _G.DF_NS.AuctionBridge
    local supply = type(bridge) == "table" and bridge.GetAuctionSupply
    local versions = type(_G.Auctionator) == "table" and _G.Auctionator.API
    local api = type(versions) == "table" and versions.v1
    local daily = type(api) == "table" and type(api.GetAuctionAgeByItemID) == "function"
        and type(api.GetAuctionPriceByItemID) == "function"
    local now = type(supply) == "function" and type(GetServerTime) == "function" and Positive(GetServerTime())
    if not now and not daily then return end
    for i = first, last do
        local id = ids[i]
        if not prices[id] then
            local ok, quote
            if now then ok, quote = pcall(ReadSnapshot, supply, id, now) end
            if (not ok or not quote) and daily then ok, quote = pcall(ReadDaily, api, id, L.today) end
            if ok and quote then prices[id] = quote end
        end
    end
end

local function QuestState(id)
    local log = C_QuestLog
    if not log then return end
    local completed = log.IsQuestFlaggedCompleted and Security.SafeBoolean(log.IsQuestFlaggedCompleted(id))
    local active = not completed and log.IsOnQuest and Security.SafeBoolean(log.IsOnQuest(id))
    return completed, active
end

local function Money(amount, L)
    if amount == nil then return L.absent end
    local copper = math.floor(amount + 0.5)
    if amount > 0 and copper < 1 then return "<" .. L.copper:format(1) end
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString
    return coins and coins(copper, 12) or L.copper:format(copper)
end

-- 同一采购数量下比较新旧费用，避免库存或目标变化本身触发预警。
local function PriceChange(row, id, quote)
    if not quote or quote.reference then return end
    local part = row.choices[1]
    local need, before = part.need, part.cost
    if id == row.entry.id then need, before = row.need, row.base
    elseif id ~= part.id then return end
    if not need or need <= 0 then return end
    local after = Rank:Cost(quote, need)
    local over = after and row.cost and after > row.cost
    if not after then
        if not before then return end
        return { entry = row.entry.id, id = id, need = need, before = before, partial = quote.partial, severity = 3 }
    end
    if not before or before == 0 then return end
    local delta = after - before
    local rate = delta * 100 / before
    if not over and (math.abs(delta) < 100 or (row.entry.quest and rate >= 0 and rate < 10)) then return end
    return { entry = row.entry.id, id = id, need = need, before = before, after = after,
        over = over, rate = rate, delta = delta,
        inlineOnly = not over and rate > 0 and rate < 10,
        severity = (over or rate >= 30) and 3 or (rate > 0 and 2 or 1) }
end

local function Worse(old, change)
    if change and not change.inlineOnly and (not old or change.severity > old.severity or
        (change.severity == old.severity and math.abs(change.delta or 0) > math.abs(old.delta or 0))) then return change end
    return old
end

local function ChangeColor(change)
    return change.severity == 3 and "|cffff5b52" or change.severity == 2 and "|cffffa136" or "|cff61e882"
end

-- 对照同批报价下继续买原方案的花费。单箱模式只比较每点花费，不能直接相减箱价。
local function NewBest(best, original, repriced, prices)
    if not best or not best.cost or not original or not repriced then return end
    local sameCrate = best.entry.id == original.entry.id
    local material = original.choices[1].id
    if sameCrate and best.choices[1].id == material then return end
    local offer = { id = sameCrate and best.choices[1].id or best.entry.id, material = sameCrate }
    local old = repriced
    if old.choices[1].id ~= material then
        for _, choice in ipairs(old.choices) do
            if choice.id == material then
                old = Rank:WithChoice(repriced, choice, prices)
                break
            end
        end
    end
    if old.cost and not old.reference and not best.reference then
        local saving = best.target and old.cost - best.cost or old.unit - best.unit
        if saving <= 0 then return end
        offer.saving, offer.perPoint = saving, not best.target
    end
    return offer
end

local function Tip(button, message)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(message, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function Leave()
    ns.HideGameTooltip()
end

function Trade:Name(id, cachedOnly)
    local name = Item.GetNameByID(id)
    if name and name ~= "" then return name end
    if not cachedOnly and not self.requested[id] then
        self.requested[id] = true
        C_Item.RequestLoadItemDataByID(id)
    end
    return "#" .. id
end

function Trade:Quote(id, need, cost)
    local L = self.L
    if need == 0 then return L.owned end
    local price = self.state.prices[id]
    if self.inventory[id] == false and not self.full then return L.bagUnknown end
    if cost then
        local amount = Money(cost, L)
        if price and price.reference then return L.snapshot:format(amount, price.reference) end
        return amount
    end
    if price and price.quantity and price.quantity < need then return price.partial and L.moreDepth or L.short end
    return self.state.checked and self.state.checked[id] and L.absent or L.unpriced
end

local function DrawTooltip(self, line)
    local row, L = line.row, self.L
    local entry = row.entry
    local tip = GameTooltip
    tip:SetOwner(line, "ANCHOR_RIGHT")
    tip:SetItemByID(line.primaryID)
    tip:AddLine((entry.quest and L.rep or L.favor):format(entry.reward * row.copies), 0.4, 1, 0.65)
    if entry.place then
        local location = self.locale["forever.place." .. entry.place]
        if entry.contact then location = location .. " · " .. self.locale["forever.contact." .. entry.contact] end
        local point = self.data.points and self.data.points[entry.contact]
        if point then location = location .. ("  %.1f, %.1f"):format(point.x, point.y)
        elseif entry.contact then location = location .. " · " .. L.roaming end
        tip:AddLine(L.deliver:format(location), 1, 0.82, 0, true)
        if entry.checkMap then tip:AddLine(L.checkMap, 1, 0.65, 0.3, true) end
        local same = self.stops[entry.contact] or 0
        if same > 1 then tip:AddLine(L.same:format(same), 0.4, 1, 0.65, true) end
    end
    if self.mode == "writs" and self.progress.remaining and not self.progress.capped then
        tip:AddLine(L.afterWrit:format(math.max(0, self.progress.remaining - entry.reward)), 1, 1, 1)
    end
    local price = row.active and L.active or self:Quote(entry.id, row.need, row.base)
    if row.need > 0 and row.need < row.copies then price = L.missing:format(row.need) .. " · " .. price end
    tip:AddLine(L.detail:format(self:Name(entry.id), row.copies, price), 1, 1, 1, true)
    if not entry.quest then tip:AddLine(L.alternatives, 1, 0.82, 0, true) end
    for i, option in ipairs(row.choices) do
        local cost = self:Quote(option.id, option.need, option.cost)
        -- 板条箱列表只列装填总数。提示里即使一件也没有，仍明确区分缺口和全量采购。
        if option.need > 0 and (not entry.quest or option.need < option.qty)
            and (self.full or self.inventory[option.id] ~= false) then
            cost = (self.full and L.needed or L.missing):format(option.need) .. " · " .. cost
        end
        local text = L.detail:format(self:Name(option.id), option.qty, cost)
        if i == 1 then tip:AddLine(text, 0.4, 1, 0.65, true)
        else tip:AddLine(text, 0.85, 0.85, 0.85, true) end
    end
    if entry.quest then tip:AddLine(L.writInfo:format(self.completed), 1, 0.82, 0, true) end
    if row.target then tip:AddLine(L.goalHelp, 1, 0.82, 0, true) end
    if line.buy and line.buy > 0 then tip:AddLine(L.quick:format(line.buy), 0.4, 1, 0.65, true) end
    local change = self.change
    if not entry.quest then
        change = row.boxChange
        if line.primaryID ~= entry.id then change = row.materialChange end
    end
    if change and change.entry == entry.id and change.before and change.after then
        tip:AddLine(L.compare:format(self:Name(change.id), change.need, Money(change.before, L),
            Money(change.after, L)), 1, .82, .45, true)
    end
    tip:AddLine(L.estimate, 0.75, 0.75, 0.75, true)
    if self.state.references and self.state.references > 0 then
        tip:AddLine(L.referenceHelp, 0.95, 0.83, 0.57, true)
    end
    self.search:AddTooltip(line, tip)
    tip:Show()
end

function Trade:Tooltip(line)
    if self.drawingTip or not line.row or not self.state then return end
    self.drawingTip = true
    local ok, err = pcall(DrawTooltip, self, line)
    self.drawingTip = nil
    if not ok then error(err, 0) end
end

function Trade:Label(parent, x, y, width, color, align, size)
    local text = self.text(parent, "", size or 12, color or "color.text.primary", align or "LEFT")
    text:SetPoint("TOPLEFT", x, y)
    text:SetWidth(width)
    text:SetWordWrap(false)
    return text
end

-- 只在换页或数据变化时测量。为描边和取整留出余量，返回缩放后的占宽。
local function Fit(text, room, minimum)
    local width = text:GetUnboundedStringWidth() / (text.tradeScale or 1)
    local scale = width + 2 > room and math.max(minimum or .8, (room - 2) / math.max(1, width)) or 1
    if scale ~= (text.tradeScale or 1) then
        text:SetTextScale(scale)
        text.tradeScale = scale
    end
    return math.min(room, math.ceil(width * scale) + 2)
end

local function RoundedIcon(parent, size)
    local slot = GUI:CreateFrame(parent)
    slot.icon = GUI:CreateIcon(slot, { fillParent = true, crop = false })
    GUI:ApplyIconAppearance(slot, { size = size, shape = "roundedSquare", border = "none", zoom = .05 })
    return slot
end

-- 主行是箱子或文书，下行是推荐材料或交付物。两块命中范围相接，纹理不接收鼠标。
function Trade:Line(material)
    local canvas = self.header.canvas
    local line = GUI:CreateButtonFrame(self.panel)
    line:SetWidth(WIDTH)
    local background = canvas:Slice(line, "hover", "BORDER")
    background:SetAllPoints()
    background:Hide()
    local slot = RoundedIcon(line, material and 21 or 25)
    slot:SetPoint("LEFT", material and 27 or 7, 0)
    line.icon = slot.icon
    if material then
        local stem = canvas:Slice(line, "divider", "BACKGROUND")
        stem:SetPoint("TOPLEFT", 15, 1)
        stem:SetPoint("BOTTOMLEFT", line, "LEFT", 15, 0)
        stem:SetWidth(2)
        local elbow = canvas:Slice(line, "rule", "BACKGROUND")
        elbow:SetSize(10, 6)
        elbow:SetPoint("LEFT", 14, 0)
    else
        canvas:Slice(line, "stripe", "BACKGROUND"):SetAllPoints()
        local check = GUI:CreateTexture(slot, { layer = "OVERLAY", subLevel = 3 })
        check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        check:SetPoint("BOTTOMRIGHT", 5, -3)
        check:SetSize(16, 16)
        line.check = check
    end
    local function Column(size, align, role, color)
        local text = self.text(line, "", size, color, align)
        text:SetWordWrap(false)
        return canvas:Label(text, role)
    end
    line.start = material and 53 or 38
    line.name = Column(material and 13 or 15, "LEFT", material and "cream" or "gold", "color.text.primary")
    -- 数量不受名称的省略号裁切。箱数放在名称前，装填总数紧跟材料名。
    line.quantity = Column(material and 13 or 14, "LEFT", material and "cream" or "gold", "color.text.primary")
    if material then
        line.name:SetPoint("LEFT", line.start, 0)
        line.quantity:SetPoint("LEFT", line.name, "RIGHT", 4, 0)
    else
        line.quantity:SetPoint("LEFT", line.start, 0)
    end
    line.count = Column(14, "RIGHT", material and "copper" or "gain",
        material and "color.text.secondary" or "color.state.success")
    line.value = Column(material and 13 or 14, "RIGHT", material and "muted" or "white",
        material and "color.text.secondary" or "color.text.accent")
    line.value:SetPoint("RIGHT", -6, 0)
    line.movement = Column(11, "RIGHT", "white", "color.text.primary")
    line.movement:SetWidth(CRATE_PRICE_WIDTH)
    line.movement:SetPoint("RIGHT", -6, -8)
    line.movement:Hide()
    line.divider = canvas:Slice(line, "divider", "BACKGROUND", 1)
    line.divider:SetSize(2, 21)
    line:SetScript("OnEnter", function(button)
        background:Show()
        self:Tooltip(button)
    end)
    line:SetScript("OnLeave", function()
        background:Hide()
        Leave()
    end)
    line:SetScript("OnMouseDown", function(button)
        button.pressedID, button.pressedQty = button.primaryID, button.buy
    end)
    line:SetScript("OnHide", function(button)
        button.pressedID, button.pressedQty = nil, nil
        background:Hide()
    end)
    line:SetScript("OnClick", function(button)
        -- 查价结束或背包更新可能恰好在按下与松开之间重排行。
        local pressed, amount = button.pressedID, button.pressedQty
        button.pressedID, button.pressedQty = nil, nil
        if pressed and (pressed ~= button.primaryID or amount ~= button.buy) then return end
        if self.helper.recipeTracker then self.helper.recipeTracker:ClearSearch() end
        self:StopDetail()
        self.focusID = button.primaryID
        local trace = self:NewDiagnostic("AuctionHelperFillDiagnostics")
        trace.id, trace.requested = button.primaryID, button.buy
        trace.status = button.buy and "clicked" or "no-gap"
        self.search:Start(button, button.buy, trace)
    end)
    return line
end

local function ShowMovement(line, change, material, L)
    local shown = change ~= nil and change.rate ~= nil
    if shown ~= line.movement:IsShown() then
        line.movement:SetShown(shown)
        line.value:ClearAllPoints()
        line.value:SetPoint("RIGHT", -6, shown and 6 or 0)
    end
    if shown then
        local rate = L.moved:format(change.rate)
        local label = (material and L.materialRate or L.crateRate):format(rate)
        line.movement:SetText(ChangeColor(change) .. label .. "|r")
        Fit(line.movement, CRATE_PRICE_WIDTH, .8)
    end
end

function Trade:Bind(line, row, material, nameOnly)
    if not row then
        if self.search.button == line then self.search:Cancel("row-hidden") end
        line:Hide()
        return
    end
    local L, entry, choice = self.L, row.entry, row.choices[1]
    local id = material and choice.id or entry.id
    local missing = material and choice.need or row.need
    local buy = missing > 0 and (self.full or self.inventory[id] ~= false) and missing or nil
    -- 其他库存变化也会重绘整页。只有同一委托、同一物品且缺口未变才保留搜索。
    if self.search.button == line then
        if line.row.entry.id ~= entry.id or line.primaryID ~= id then
            self.search:Cancel("row-changed")
        elseif line.buy ~= buy then
            self.search:Cancel("gap-changed")
        else
            self.focusID = id
        end
    end
    line.row, line.primaryID, line.buy = row, id, buy
    line.icon:SetTexture(Item.GetIcon(id) or 134400)
    local name = self:Name(id, nameOnly)
    if not material then
        name = name:match("：(.+)") or name:match(":%s*(.+)") or name
        if entry.place then name = self.locale["forever.place." .. entry.place] end
    end
    line.name:SetText(name)
    if nameOnly then return end
    local change = row.boxChange
    if material then change = row.materialChange end
    ShowMovement(line, change, material, L)
    local quantity = material and choice.qty or row.copies
    local showQuantity = quantity > 1 or (material and not entry.quest)
    line.quantity:SetText(showQuantity and "×" .. quantity or "")
    line.quantity:SetShown(showQuantity)
    if material then
        line.count:SetShown(entry.quest ~= nil)
        if entry.quest then
            local need = choice.need == 0 and L.owned or (self.full and L.needed or L.missing):format(choice.need)
            if row.cost == 0 and not self.state.time then need = L.ready end
            line.count:SetText(self.inventory[id] == false and "?" or need)
            self.header.canvas:Label(line.count, choice.need == 0 and "gain" or "copper")
        else
            line.count:SetText("")
        end
        local value
        if row.cost then
            if row.cost == 0 then value = L.ready
            else
                local amount = (row.reference and "~" or "") .. Money(row.target and row.unit or row.cost, L)
                value = (row.target and L.perPoint or L.sum):format(amount)
            end
        elseif not self.state.time then
            value = ""
        elseif choice.cost and choice.cost > 0 then
            value = L.materialOnly:format((choice.reference and "~" or "") .. Money(choice.cost, L))
        else
            local quote = self.state.prices[entry.id]
            if row.need > 0 and row.base then
                value = L.baseOnly:format((quote.reference and "~" or "") .. Money(row.base, L))
            else
                value = ""
            end
        end
        line.value:SetText(value)
    else
        line.check:SetShown(row.need == 0)
        line.count:SetText("+" .. entry.reward * row.copies)
        local value = ""
        if row.unit then
            value = (row.reference and "~" or "") .. Money(row.target and row.cost or row.unit, L)
        elseif self.state.time then
            local baseMissing = row.need > 0 and not row.base
            value = baseMissing and self:Quote(entry.id, row.need) or self:Quote(choice.id, choice.need)
            if value == L.absent and self.state.live == 0 and self.state.references == 0 then value = "—" end
        end
        line.value:SetText(value)
    end
    line:Show()
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(line) then self:Tooltip(line) end
end

local function PlaceColumns(line, material, amountWidth)
    local right = amountWidth > 0 and amountWidth + 16 or 7
    if amountWidth ~= line.amountWidth then
        line.amountWidth = amountWidth
        line.divider:SetShown(amountWidth > 0)
        line.divider:ClearAllPoints()
        line.divider:SetPoint("RIGHT", -amountWidth - 9, 0)
        line.value:SetShown(amountWidth > 0)
        line.value:SetWidth(math.max(1, amountWidth))
        line.count:ClearAllPoints()
        line.count:SetPoint("RIGHT", -right, 0)
    end
    if amountWidth > 0 then Fit(line.value, amountWidth, 0) end
    local room = WIDTH - line.start - right
    if line.count:IsShown() then room = room - Fit(line.count, 72, 0) - 5 end
    local offset = 0
    if line.quantity:IsShown() then
        offset = Fit(line.quantity, math.floor(room * .6), 0) + 4
        room = room - offset
    end
    if not material and line.nameOffset ~= offset then
        line.nameOffset = offset
        line.name:ClearAllPoints()
        line.name:SetPoint("LEFT", line.start + offset, 0)
    end
    if not material and not line.row.entry.quest then
        -- 同一控件也会显示文书，复用时清掉文书的缩放。长箱名由单行文本自动省略。
        if line.name.tradeScale and line.name.tradeScale ~= 1 then
            line.name:SetTextScale(1)
            line.name.tradeScale = 1
        end
    else
        local used = Fit(line.name, room, material and .8 or .74)
        if material and offset > 0 then room = used end
    end
    if room ~= line.room then
        line.room = room
        line.name:SetWidth(room)
    end
end

local function PlaceLine(line, material, y, height, amountWidth)
    if line.top ~= y or line.tradeHeight ~= height then
        line.top, line.tradeHeight = y, height
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 0, -y)
        line:SetHeight(height)
    end
    PlaceColumns(line, material, amountWidth)
end

function Trade:PlaceRows()
    local amountWidth = 0
    if self.state.time and self.mode == "crates" then
        amountWidth = CRATE_PRICE_WIDTH
    elseif self.state.time then
        amountWidth = 96
        for i = 1, self.pageSize do
            local slot = self.slots[i]
            if slot.main:IsShown() then
                for j = 1, 2 do
                    local text = (j == 1 and slot.main or slot.material).value
                    local width = text:GetUnboundedStringWidth() / (text.tradeScale or 1)
                    amountWidth = math.max(amountWidth, math.min(138, math.ceil(width) + 2))
                end
            end
        end
    end
    local height = self.rowHeight
    local mainHeight = math.floor(height / 2) + 1
    for i = 1, self.pageSize do
        local slot = self.slots[i]
        if slot.main:IsShown() then
            local y = TOP + (i - 1) * height
            PlaceLine(slot.main, false, y, mainHeight, amountWidth)
            PlaceLine(slot.material, true, y + mainHeight, height - mainHeight - 2, amountWidth)
        end
    end
end

function Trade:Page(page)
    local size = self.pageSize
    local pages = math.max(1, math.ceil(#self.rows / size))
    page = math.max(1, math.min(page, pages))
    if page ~= self.page and self.search.button then self.search:Cancel() end
    if self.reorder and page ~= self.page then
        self.page = page
        return self:Refresh(false, self.rows)
    end
    self.page = page
    self.prev:SetDisabled(self.page == 1)
    self.next:SetDisabled(self.page == pages)
    self.position:SetText(self.page .. " / " .. pages)
    for i = 1, size do
        local slot = self.slots[i]
        if not slot then
            slot = { main = self:Line(false), material = self:Line(true) }
            self.slots[i] = slot
        end
        local row = self.rows[(self.page - 1) * size + i]
        self:Bind(slot.main, row, false)
        self:Bind(slot.material, row, true)
    end
    for i = size + 1, #self.slots do
        self.slots[i].main:Hide()
        self.slots[i].material:Hide()
    end
    self:PlaceRows()
    self.empty:SetShown(#self.rows == 0)
    local message = self.L.empty
    if (self.header.context.level or 0) < 10 then message = self.L.noLevel
    elseif self.planning and self.mode == "writs" and #self.candidates > 0 then message = self.L.planEmpty
    elseif self.state.filter and self.state.filter ~= "any" then message = self.L.noMatch end
    self.empty:SetText(message)
end

function Trade:Status()
    local state, L = self.state, self.L
    self.action:SetText(self.scan.running and L.stop or L.scan)
    self.action:SetDisabled(not self.scan.running and #self.candidates == 0)
    self.sortButton:SetShown(self.reorder == true)
    if self.status.tradeScale and self.status.tradeScale ~= 1 then
        self.status:SetTextScale(1)
        self.status.tradeScale = 1
    end
    self.heading:SetText(self.orderTitle)
    local change, offer = self.change, self.bestOffer
    if offer and not self.scan.running then
        local name = self:Name(offer.id)
        if not offer.material then name = name:match("：(.+)") or name:match(":%s*(.+)") or name end
        local label = (offer.material and L.bestMaterial or L.bestCrate):format(name)
        self.status:SetText("|cff61e882" .. label .. "|r")
        Fit(self.status, 211, .8)
        local detail = L.bestChanged
        if offer.saving then
            detail = (offer.perPoint and L.savePerPoint or L.saveAgainst):format(Money(offer.saving, L))
        end
        self.hint:SetText(detail .. (self.reorder and L.sortAgain or ""))
        return
    elseif change and not self.scan.running then
        local color = ChangeColor(change)
        local message = change.rate and L.moved:format(change.rate)
            or (change.partial and L.moreDepth or L.short)
        if change.over then self.heading:SetText(color .. L.exceeded .. "|r") end
        self.status:SetText(color .. self:Name(change.id) .. "  " .. message .. "|r")
        Fit(self.status, 211, .8)
        local cost = change.delta and Money(math.abs(change.delta), L)
        local detail = cost and (change.delta > 0 and L.rise or L.drop):format(cost) or L.review
        self.hint:SetText(color .. detail .. "|r" .. (self.reorder and (self.better and L.better or L.sortAgain) or ""))
        return
    elseif self.reorder and not self.scan.running then
        self.status:SetText(L.corrected)
        self.hint:SetText((self.better and L.better or L.sortAgain))
        return
    end
    local help = self.mode == "crates" and L.help or L.writHelp
    self.hint:SetText(state.references and state.references > 0 and L.references:format(state.time, state.references) or help)
    if state.notice and (not self.plan or self.scan.running) then self.status:SetText(state.notice)
    elseif self.plan then
        local plan = self.plan
        self.status:SetText(L.planned:format(#plan.rows, plan.reward))
        local amount = (plan.reference and "~" or "") .. Money(plan.cost, L)
        self.hint:SetText(plan.short > 0 and L.budget:format(amount, plan.short) or L.enough:format(amount, plan.stops))
    elseif self.planning and self.mode == "writs" then
        self.status:SetText(L.planNeedPrices)
    elseif state.time then
        local priced, base, missing, fill = 0, 0, 0, 0
        for _, row in ipairs(self.rows) do
            if row.cost then priced = priced + 1 end
            if row.need > 0 then
                missing = missing + 1
                if state.prices[row.entry.id] then base = base + 1 end
            end
            if row.choices[1].cost then fill = fill + 1 end
        end
        self.status:SetText(L.coverage:format(state.live, state.total, priced, #self.rows))
        if self.unknownCount and priced == 0 then
            self.hint:SetText(L.checkBags)
        elseif state.references > 0 then
            return
        elseif state.live == 0 and priced == 0 then
            self.hint:SetText(L.noPrices)
        elseif priced == 0 then
            self.hint:SetText(L.partial:format(base, missing, fill, #self.rows))
        else
            self.hint:SetText(state.time .. "  ·  " .. help)
        end
    else
        self.status:SetText(L.initial:format(#self.rows))
    end
end

function Trade:ShowProgress()
    local p, L = self.progress, self.L
    local crates = self.mode == "crates"
    local current, maximum = p.current, p.max
    self.balanceArt:SetShown(crates)
    self.standingArt:SetShown(not crates)
    self.coinSlot:SetShown(crates and p.icon ~= nil)
    self.wallet:ClearAllPoints()
    self.wallet:SetPoint("TOPLEFT", crates and 38 or 10, -37)
    self.wallet:SetWidth(crates and 171 or 199)
    local delta, status
    if crates then
        if p.icon then self.currency:SetTexture(p.icon) end
        maximum = self.target or maximum
        self.wallet:SetText(L.balance:format(current or "—"))
        if self.target and current then
            delta = math.max(0, self.target - current)
            status = delta > 0 and L.toGoal:format(delta) or L.reached
        else
            status = current and L.single or L.unknown
        end
    else
        local rank = p.rank or L.reputation
        self.wallet:SetText(current and maximum and L.standing:format(rank, current, maximum) or rank)
        status = p.capped and L.capped or (p.remaining and L.toLevel:format(p.remaining) or L.unknown)
        if not p.remaining or p.capped then self.planning = false end
        self.planButton:SetDisabled(not p.remaining or p.capped)
        self.planButton:SetText(self.planning and L.exitPlan or L.plan)
    end
    self.remaining:SetText(status)
    Fit(self.wallet, self.wallet:GetWidth(), 0)
    Fit(self.remaining, self.remaining:GetWidth(), 0)

    -- 轨道避开图集的透明边和描边，填充始终与轨道共用左上角和高度。
    local art = crates and self.balanceArt or self.standingArt
    local track, meter = self.track, self.meter
    if self.trackArt ~= art then
        self.trackArt = art
        track:ClearAllPoints()
        track:SetPoint("BOTTOMLEFT", art, "BOTTOMLEFT", 9, 5)
        track:SetSize(art:GetWidth() - 18, 3)
        meter:SetHeight(track:GetHeight())
        if crates then self.meter:SetColorTexture(1, .76, .24, 1)
        else self.meter:SetColorTexture(.24, .78, .5, 1) end
    end
    local ratio
    if current and maximum and maximum > 0 then
        ratio = math.max(0, math.min(current / maximum, 1))
    elseif p.capped then
        ratio = 1
    end
    track:SetShown(ratio ~= nil)
    meter:SetShown(ratio ~= nil and ratio > 0)
    if ratio and ratio > 0 then
        local width = track:GetWidth()
        meter:SetWidth(math.min(width, math.max(GUI.mult or 1, width * ratio)))
    end
    self.orderTitle = not self.state.time and (crates and L.favorNeed or L.repNeed)
        or crates and (delta and delta > 0 and L.goalOrder or L.headerCrate)
        or (self.planning and L.byPlace or L.headerWrit)
    if not self.change or not self.change.over then self.heading:SetText(self.orderTitle) end
    return delta
end

-- 涨跌跟随箱子和材料身份。补查及手动重排保留同一轮未更新的项，换目标、换缺口则丢弃。
local function CrateChanges(self, previous, updates, retain)
    local byEntry, original = {}, previous[1]
    for _, row in ipairs(previous) do byEntry[row.entry.id] = row end
    local repriced
    for _, current in ipairs(self.rows) do
        local id, part = current.entry.id, current.choices[1]
        local row = byEntry[id]
        if row and row.target == current.target and row.need == current.need then
            if row == original then repriced = current end
            if updates and updates[id] then
                current.boxChange = PriceChange(row, id, updates[id])
            elseif not updates or retain then
                current.boxChange = row.boxChange
            end
            if row.choices[1].id == part.id and row.choices[1].need == part.need then
                if updates and updates[part.id] then
                    current.materialChange = PriceChange(row, part.id, updates[part.id])
                elseif not updates or retain then
                    current.materialChange = row.materialChange
                end
            end
        end
    end
    local best = self.rows[1]
    if not updates or not best or not original or not original.cost then return end
    self.bestOffer = NewBest(best, original, repriced, self.state.prices)
    if best.cost or best.entry.id == original.entry.id then
        self.change = Worse(Worse(nil, best.boxChange), best.materialChange)
    end
end

local function DeliveryOrder(a, b)
    local placeA, placeB = a.entry.place or "", b.entry.place or ""
    if placeA ~= placeB then return placeA < placeB end
    local contactA, contactB = a.entry.contact or "", b.entry.contact or ""
    if contactA ~= contactB then return contactA < contactB end
    return a.entry.id < b.entry.id
end

function Trade:Refresh(first, previous, updates, retain)
    if not self.panel:IsVisible() then return end
    self.change, self.reorder, self.better, self.focusID, self.nextPlan = nil, nil, nil, nil, nil
    self.bestOffer = nil
    self:StopDetail()
    local entries = self.data[self.mode]
    wipe(self.inventory)
    self.unknownCount = false
    local target = self:ShowProgress()
    local rows, completed = Rank:Build(entries, self.header.context.level, self.state.prices,
        self.full and BuyAll or self.count, QuestState, target)
    self.completed = completed
    local filter = self.state.filter
    if filter and filter ~= "any" then
        local filtered = {}
        for _, row in ipairs(rows) do
            if (filter == "owned" and (row.active or row.need < row.copies))
                or (filter == "ready" and row.cost == 0) or filter == row.entry.place then
                filtered[#filtered + 1] = row
            end
        end
        rows = filtered
    end
    self.candidates, self.rows, self.plan = rows, rows, nil
    if self.mode == "crates" and previous then CrateChanges(self, previous, updates, retain) end
    if self.mode == "writs" and self.planning then
        self.plan = Rank:PlanWrits(rows, self.progress.remaining)
        if self.plan then
            self.rows = self.plan.rows
            table.sort(self.rows, DeliveryOrder)
        else
            self.rows = {}
        end
    end
    if self.mode == "writs" then
        wipe(self.stops)
        local count = 0
        for _, row in ipairs(self.rows) do
            local key = row.entry.contact
            if key then
                if not self.stops[key] then count = count + 1 end
                self.stops[key] = (self.stops[key] or 0) + 1
            end
        end
        if self.plan then self.plan.stops = count end
    end
    self:Page(first and 1 or self.page)
    self:Status()
end

function Trade:BagsChanged()
    if self.full or not self.panel:IsVisible() then return end
    -- 普通背包变化只比较数量，不重复查文书完成状态、排序或重绑按钮。
    for id, old in pairs(self.inventory) do
        if (BagCount(id) or false) ~= old then
            self:Refresh()
            return
        end
    end
end

local function SameDepth(a, b)
    if not a or a.reference or not a.tiers or a.quantity ~= b.quantity or a.partial ~= b.partial or #a.tiers ~= #b.tiers then return false end
    for i, tier in ipairs(a.tiers) do
        if tier.price ~= b.tiers[i].price or tier.quantity ~= b.tiers[i].quantity then return false end
    end
    return true
end

function Trade:StopDetail()
    if self.detailTimer then self.detailTimer:Cancel(); self.detailTimer = nil end
    self.detailID, self.detailKey = nil, nil
end

local function SetDepth(state, id, quote)
    local old = state.prices[id]
    local live = state.live or 0
    local references = state.references or 0
    if old and old.reference then references = references - 1
    elseif old and old.price then live = live - 1 end
    state.live = math.max(0, live) + (quote.price and 1 or 0)
    state.references = math.max(0, references)
    state.prices[id] = quote
    state.checked = state.checked or {}
    state.checked[id] = true
end

-- 购买中固定原方案、材料与行位置。仅重算命中的一行和组合预算，不重扫库存或驱动原生输入框。
function Trade:Calibrate(slot, id, quote)
    local state, row = self.state, slot.main.row
    local old = state.prices[id]
    if SameDepth(old, quote) then return end
    local change = PriceChange(row, id, quote)
    SetDepth(state, id, quote)
    state.time, state.notice = state.time or date("%H:%M"), nil
    state.total = state.total or #Rank:CollectIDs(self.candidates)
    self:ShowProgress()
    local part = row.choices[1]
    if not self.full and self.inventory[id] == false then
        -- 可以记下挂单，但库存未知时不能把总需求当作采购缺口。
        change = nil
    elseif id == row.entry.id then
        row.base = Rank:Cost(quote, row.need)
    else
        part.cost, part.reference = Rank:Cost(quote, part.need), nil
    end
    Rank:Total(row, state.prices)
    local better = false
    if self.mode == "crates" then
        if id == row.entry.id then row.boxChange = change else row.materialChange = change end
        local first = self.rows[1]
        local best = Rank:BestCrate(self.rows, state.prices)
        self.bestOffer = NewBest(best, first, first, state.prices)
        better = self.bestOffer ~= nil
        if row == first then
            change = Worse(nil, change)
        else
            -- 复核其他行不抢占首选提醒，也不把已有的更便宜首选误报为新方案。
            change = self.change
        end
    elseif self.plan then
        self.nextPlan = Rank:PlanWrits(self.candidates, self.progress.remaining)
        local total = 0
        for _, item in ipairs(self.rows) do
            if not item.cost then total = nil; break end
            total = total + item.cost
        end
        local nextPlan = self.nextPlan
        better = nextPlan and (nextPlan.short < self.plan.short or
            (nextPlan.short == self.plan.short and (not total or nextPlan.cost < total)))
    else
        for _, other in ipairs(self.candidates) do
            if other.cost and (not row.cost or row.reference and not other.reference or
                ((row.reference or not other.reference) and
                (row.target and other.cost < row.cost or not row.target and other.unit < row.unit))) then
                better = true
                break
            end
        end
        for index = 2, #row.choices do
            local alt = row.choices[index]
            if row.base and alt.cost and (not part.cost or alt.cost < part.cost and (part.reference or not alt.reference)) then better = true end
        end
    end
    self.reorder, self.change, self.better = true, change, better
    self:Bind(slot.main, row, false)
    self:Bind(slot.material, row, true)
    self:PlaceRows()
    self:Status()
end

function Trade:QueueDetail(id, key, commodity)
    if not self.state or self.scan.running or not self.panel:IsVisible() then return end
    if self.focusID and self.focusID ~= id then return end
    -- 同帧的 RECEIVED、UPDATED、ADDED 读取同一份商品缓存，不反复创建计时器。
    if commodity then key = nil end
    if self.detailID == id and self.detailKey == key then return end
    for i = 1, self.pageSize do
        local slot = self.slots[i]
        if slot.main:IsShown() and (slot.main.primaryID == id or slot.material.primaryID == id) then
            local row = slot.main.row
            if (row.entry.id == id and row.need or row.choices[1].need) == 0 then return end
            self:StopDetail()
            local timer, rechecked
            local function read()
                if self.detailTimer ~= timer then return end
                self.detailTimer, self.detailID, self.detailKey = nil, nil, nil
                if not self.state or self.scan.running or not self.panel:IsVisible() or slot.main.row ~= row then return end
                local quote = Scan:Depth(id, key, commodity, self.data.levels[id])
                if not rechecked and (not quote or quote.quantity == 0) then
                    rechecked = true
                    timer = C_Timer.NewTimer(.4, read)
                    self.detailTimer = timer
                    return
                end
                if quote then
                    self:Calibrate(slot, id, quote)
                    -- 明细的缓存复核可能晚于预填首次补读，只唤醒仍等待同一商品的请求。
                    local fill = self.search.fill
                    if rechecked and fill and fill.itemID == id and fill.rechecked and not fill.sent then
                        self.search:ScheduleFill()
                    end
                end
            end
            timer = C_Timer.NewTimer(0, read)
            self.detailTimer, self.detailID, self.detailKey = timer, id, key
            return
        end
    end
end

-- 重排可能换掉材料或整份文书。只展示当前方案中仍能按相同缺口比较的预警。
local function Changes(previous, rows, prices, retained)
    local byEntry = {}
    for _, row in ipairs(previous) do byEntry[row.entry.id] = row end
    local change
    for _, current in ipairs(rows) do
        local id, part = current.entry.id, current.choices[1]
        local row = byEntry[id]
        if row and row.need == current.need and row.choices[1].id == part.id and row.choices[1].need == part.need then
            if retained and retained.entry == id and not prices[retained.id] then change = Worse(change, retained) end
            change = Worse(change, PriceChange(row, id, prices[id]))
            change = Worse(change, PriceChange(row, part.id, prices[part.id]))
        end
    end
    return change
end

function Trade:SaveQuotes(status, prices, done, ids, filled, checked, processed)
    local state = self.state
    local failed = status == "unsupported" or status == "timeout" or status == "browseFailed" or status == "busy"
    state.reason, state.done, state.verified = status, done, 0
    FillReferences(prices, ids, (filled or 0) + 1, failed and #ids or processed or done, self.L)
    -- 跳过的物品仍可沿用参考价，但不能当成已向拍卖行确认过的空结果。
    state.checked = checked or {}
    if not checked then
        for i = 1, done do state.checked[ids[i]] = true end
    end
    local live, references = 0, 0
    for _, quote in pairs(prices) do
        if quote.reference then references = references + 1 else live = live + 1 end
    end
    if live == 0 and state.time and next(state.prices) and (references == 0 or (state.live > 0 and self.rows[1] and self.rows[1].cost)) then
        -- 保留上轮有用的阶梯，但绝不能在本轮失败后仍以实时价参与排名。
        state.live, state.references = 0, 0
        state.total = #ids
        for _, previous in pairs(state.prices) do
            if previous.price then
                previous.reference = previous.reference or state.time
                state.references = state.references + 1
            end
        end
        state.notice = self.L.retained:format(state.time)
        self:Refresh(true)
        return true
    end
    local previous = self.rows
    state.live, state.total = live, #ids
    state.references = references
    state.prices, state.time = prices, date("%H:%M")
    state.notice = status ~= "complete" and self.L[status] or nil
    if status == "complete" and live == 0 then state.notice = references > 0 and self.L.fallback or nil end
    self:Refresh(true, previous, prices)
    if self.mode == "crates" then return end
    local change = Changes(previous, self.rows, prices)
    if change then self.change = change; self:Status() end
end

-- 手动查价与点击预填分开保留最近三轮，报价与控件仍只在面板内使用。
function Trade:NewDiagnostic(key)
    local run = { mode = self.mode, time = date("%Y-%m-%d %H:%M:%S") }
    if GetBuildInfo then
        local version, build = GetBuildInfo()
        if version and build then run.build = version .. "." .. build end
    end
    local global = ns.DB and ns.DB.GetGlobal and ns.DB:GetGlobal(product)
    if global then
        local recent = global[key]
        if type(recent) ~= "table" then recent = {} end
        global[key] = { run, recent[1], recent[2] }
    end
    return run
end

local function FailureLine(log, label)
    local issues = log and log.issues
    local issue = issues and issues[#issues]
    if not issue then return "" end
    local step = issue.id and (issue.api .. "  #" .. issue.id) or issue.api
    return "\n" .. label:format(step)
end

-- 批查失败或只有参考方案时，先补排名靠前的完整搭配。不会逐一查询整个目录。
function Trade:Verify(status, force)
    local state, L = self.state, self.L
    local ids, seen = {}, {}
    local function add(id, need)
        local price = state.prices[id]
        if not seen[id] and need > 0 and (force or not price or price.reference) then
            ids[#ids + 1], seen[id] = id, true
        end
    end
    for _, row in ipairs(self.candidates) do
        if not force and status == "complete" and row.cost and row.cost > 0 and not row.reference then return end
        add(row.entry.id, row.need)
        add(row.choices[1].id, row.choices[1].need)
        if #ids >= 8 then break end
    end
    if #ids == 0 then return end
    local updates = {}
    local verify = {}
    state.diagnostic.verify = verify
    local function Report(step, index, limit, id, quote)
        if self.state ~= state or not self.panel:IsVisible() then return end
        if step == "checking" then
            if quote then updates[id] = quote end
            self.finishVerify = Report
            state.notice = L.checking:format(index, limit)
            self:Status()
            return
        end
        self.finishVerify = nil
        local previous, change = self.rows, self.change
        local checked = 0
        for item, fresh in pairs(updates) do
            SetDepth(state, item, fresh)
            if fresh.price then checked = checked + 1 end
        end
        state.verified = checked
        verify.hits = checked
        state.notice = step ~= "complete" and L[step] or (checked == 0 and L.noLive or nil)
        if next(updates) then
            self:Refresh(true, previous, updates, true)
            if self.mode == "crates" then return end
            change = Changes(previous, self.rows, updates, change)
        end
        self.change = change
        self:Status()
    end
    self.scan:Verify(ids, self.data.levels, Report, verify)
end

function Trade:Interrupt(keep)
    if not self.scan.running then return end
    self.scan:Cancel()
    local finish = self.finishVerify
    self.finishVerify = nil
    if keep and finish then return finish("interrupted") end
    local pending = self.pending
    self.pending = nil
    -- 按停止时保留完整批次。点击具体物品打断查价时不能重排正在点击的行。
    if keep and pending and pending.done > 0 then
        self:SaveQuotes("interrupted", pending.prices, pending.done, pending.ids, pending.filled, pending.checked)
        return
    end
    self.state.notice = self.L.interrupted
    self:Status()
end

function Trade:Scan()
    if self.scan.running then self:Interrupt(true); return end
    self.search:Cancel()
    self:StopDetail()
    self.reorder, self.change, self.focusID, self.bestOffer = nil, nil, nil, nil
    if self.helper.recipeTracker then self.helper.recipeTracker:ClearSearch() end
    local ids = Rank:CollectIDs(self.candidates)
    local state, L = self.state, self.L
    if #ids == 0 then self:Refresh(true); return end
    local run = self:NewDiagnostic("AuctionHelperTradeDiagnostics")
    run.batch = {}
    state.diagnostic, state.reason = run, nil
    local filled = 0
    self.scan:Start(ids, self.data.levels, function(status, prices, done, total, checked, processed)
        if self.state ~= state or not self.panel:IsVisible() then return end
        if status == "progress" then
            -- 跟随已完成批次补缺价，避免在文书列表最后一帧集中读取数百条快照。
            FillReferences(prices, ids, filled + 1, processed or done, L)
            filled = processed or done
            self.pending = { prices = prices, done = done, ids = ids, filled = filled, checked = checked }
            state.notice = L.progress:format(done, total)
            self:Status()
            return
        end
        self.pending = nil
        if status ~= "interrupted" or done > 0 then
            local retained = self:SaveQuotes(status, prices, done, ids, filled, checked, processed)
            run.live, run.references = state.live, state.references
            if status ~= "interrupted" then self:Verify(status, retained) end
        else
            state.notice = L[status]
            self:Status()
        end
    end, run.batch)
end

function Trade:Switch(mode)
    self.search:Cancel()
    self.mode = mode
    self.state = self.states[mode]
    if mode ~= "crates" then self.input:SetValue(self.target or "", true) end
    if self.full and (self.state.filter == "owned" or self.state.filter == "ready") then self.state.filter = "any" end
    self.progress = Progress:Read(mode)
    self.filter:RefreshOptions()
    self.filter:SetValue(self.state.filter or "any", true)
    self.targetLabel:SetShown(mode == "crates")
    self.input:SetShown(mode == "crates")
    self.planButton:SetShown(mode == "writs")
    self.tabs:SetValue(mode, true)
    self:Refresh(true)
end

function Trade:Show()
    if not self.panel:IsShown() then
        self.panel:Show()
        Scan:OnDetails(self, function(id, key, commodity) self:QueueDetail(id, key, commodity) end)
        ns.Event:On("COMMODITY_SEARCH_RESULTS_RECEIVED", function()
            local house = self.search.auctionHouse
            local display = house and house.CommoditiesBuyFrame and house.CommoditiesBuyFrame.BuyDisplay
            if display and display:IsVisible() and display.GetItemID then
                local id = Positive(display:GetItemID())
                if id and self.focusID == id then self:QueueDetail(id, nil, true) end
            end
        end, self)
        ns.Event:On("ITEM_DATA_LOAD_RESULT", function(_, id, ok)
            if Security.IsSecretValue(id) or not self.requested[id] then return end
            self.requested[id] = nil
            if Security.SafeBoolean(ok) ~= true then return end
            for _, slot in ipairs(self.slots) do
                for index = 1, 2 do
                    local line = index == 1 and slot.main or slot.material
                    if line.primaryID == id and line:IsVisible() then
                        self:Bind(line, line.row, index == 2, true)
                        PlaceColumns(line, index == 2, line.amountWidth)
                    end
                end
            end
        end, self)
        local function QuestChanged(_, questID)
            if self.mode == "writs" and self.quests[questID] then self:Refresh() end
        end
        for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
            ns.Event:On(event, QuestChanged, self)
        end
        local function Changed(event, id)
            if not self.panel:IsVisible() then return end
            if self.mode == "crates" then
                if event ~= "CURRENCY_DISPLAY_UPDATE" or Security.IsSecretValue(id) or (id and id ~= Progress.currencyID) then return end
            elseif event ~= "UPDATE_FACTION" then return end
            local before, nextValue = self.progress, Progress:Read(self.mode)
            if before.current == nextValue.current and before.max == nextValue.max and before.rank == nextValue.rank
                and before.capped == nextValue.capped and before.icon == nextValue.icon then return end
            self.progress = nextValue
            if (self.mode == "crates" and self.target) or (self.mode == "writs" and self.planning) then
                self:Refresh(true)
            else
                self:ShowProgress()
            end
        end
        for _, event in ipairs(Progress.events) do ns.Event:On(event, Changed, self) end
    end
    local available = self.helper:GetHeight() - 70 - TOP - FOOTER
    self.pageSize = math.max(1, math.min(10, math.floor(available / MIN_HEIGHT)))
    self.rowHeight = math.max(MIN_HEIGHT, math.min(80, math.floor(available / self.pageSize)))
    self:Switch(self.mode)
end

function Trade:Hide(reset)
    self.scan:Cancel()
    self:StopDetail()
    self.focusID, self.change, self.reorder, self.nextPlan, self.bestOffer = nil, nil, nil, nil, nil
    self.pending, self.finishVerify = nil, nil
    ns.Event:OffOwner(self)
    self.panel:Hide()
    wipe(self.inventory)
    if reset then
        self.states = { crates = { prices = {} }, writs = { prices = {} } }
        self.state, self.rows, self.candidates, self.plan = nil, nil, nil, nil
        self.planning, self.target = false, nil
        self.input:SetValue("", true)
        wipe(self.requested)
    end
end

function Trade:Create(helper, search, header, text, locale)
    local L = setmetatable({}, { __index = function(t, key)
        local value = locale["forever.trade." .. key]
        t[key] = value
        return value
    end })
    local panel = GUI:CreateFrame(helper)
    panel:Hide()
    panel:SetPoint("TOPLEFT", 15, -60)
    panel:SetPoint("BOTTOMRIGHT", -15, 10)
    local self = setmetatable({
        helper = helper, header = header, search = search, text = text, L = L, locale = locale, panel = panel,
        data = ns.AuctionHelperTradeData:Load(), slots = {}, requested = {}, quests = {}, inventory = {}, stops = {},
        mode = "crates", states = { crates = { prices = {} }, writs = { prices = {} } },
    }, Trade)
    self.count = function(id)
        local count = BagCount(id)
        if not count then self.unknownCount = true end
        self.inventory[id] = count or false
        return count
    end
    local places, used, contacts = {}, {}, {}
    for _, writ in ipairs(self.data.writs) do
        self.quests[writ.quest] = true
        if writ.place and not used[writ.place] then
            local place = { text = locale["forever.place." .. writ.place], value = writ.place, searchKeywords = "" }
            used[writ.place], places[#places + 1] = place, place
        end
        if writ.place and writ.contact and not contacts[writ.contact] then
            contacts[writ.contact] = true
            local place = used[writ.place]
            place.searchKeywords = place.searchKeywords .. " " .. locale["forever.contact." .. writ.contact]
        end
    end
    table.sort(places, function(a, b) return a.text < b.text end)
    local filters = {}
    for _, mode in ipairs({ "crates", "writs" }) do
        filters[mode] = {
            { text = mode == "crates" and L.anyCrate or L.anyPlace, value = "any" },
            { text = mode == "crates" and L.myCrates or L.myWrits, value = "owned" },
            { text = L.readyOnly, value = "ready" },
        }
    end
    for _, option in ipairs(places) do table.insert(filters.writs, option) end
    self.scan = Scan:New(function() return panel:IsVisible() and search.isEnabled() end)
    local function Button(label, width, x, bottom, click)
        local button = header:Button(panel, {
            text = label, width = width, height = 26, fontSizeKey = "font.size.md", onClick = click,
            tone = bottom and "default" or "accent",
        })
        button:SetPoint(bottom and "BOTTOMLEFT" or "TOPLEFT", x, 0)
        return button
    end
    self.tabs = header:CreateTabs(panel, 216, {
        { text = L.crates, value = "crates" }, { text = L.writs, value = "writs" },
    }, self.mode, function(_, mode) self:Switch(mode) end, true)
    self.tabs:SetPoint("TOPLEFT", 0, 0)
    self.action = Button(L.scan, 104, 226, false, function() self:Scan() end)
    self.action:HookScript("OnEnter", function(button)
        local state, message = self.state, L.scanHelp
        if state and state.reason and not self.scan.running then
            local result = state.reason == "complete" and L.scanned or L[state.reason]
            message = message .. "\n" .. result .. "\n" .. L.diagnostic:format(state.done, state.total,
                state.live, state.references, state.verified)
            local run = state.diagnostic
            if run then
                local skipped = run.verify and run.verify.skipped
                if run.batch.skipped or skipped then
                    message = message .. "\n" .. L.skipped:format(run.batch.skipped or 0, skipped or 0)
                end
                message = message .. FailureLine(run.batch, L.batchIssue) .. FailureLine(run.verify, L.verifyIssue)
            end
        end
        Tip(button, message)
    end)
    self.action:HookScript("OnLeave", Leave)
    local canvas = header.canvas
    local function Banner(key)
        local tex = canvas:Slice(panel, key, "BACKGROUND")
        tex:SetPoint("TOPLEFT", -2, -29)
        tex:SetSize(WIDTH + 4, 36)
        return tex
    end
    self.balanceArt, self.standingArt = Banner("amber"), Banner("blue")
    self.coinSlot = RoundedIcon(panel, 21)
    self.coinSlot:SetPoint("TOPLEFT", 8, -34)
    self.currency = self.coinSlot.icon
    self.wallet = canvas:Label(self:Label(panel, 38, -37, 171, "color.text.primary", "LEFT", 15), "white")
    self.remaining = canvas:Label(self:Label(panel, 213, -37, 108, "color.text.accent", "RIGHT", 14), "gold")
    self.track = GUI:CreateTexture(panel, { layer = "BORDER" })
    self.track:SetColorTexture(0, 0, 0, .6)
    self.meter = GUI:CreateTexture(panel, { layer = "BORDER", subLevel = 1 })
    self.meter:SetPoint("TOPLEFT", self.track, "TOPLEFT", 0, 0)

    self.filter = header:Field(GUI.Form:CreateDropdown(panel, {
        width = 161, height = 26, options = function() return filters[self.mode] end,
        menuWidth = 220, searchable = function() return self.mode == "writs" end,
        searchPlaceholder = L.searchPlace, searchEmptyText = L.noMatch,
        onChange = function(_, value)
            if not self.state or self.state.filter == value then return end
            self.search:Cancel()
            if self.full and (value == "owned" or value == "ready") then
                self.full = false
                self.basis:SetText(L.bags)
            end
            self.state.filter = value
            self:Refresh(true)
        end,
    }))
    self.filter:SetPoint("TOPLEFT", 0, -73)
    self.targetLabel = canvas:Label(self:Label(panel, 165, -79, 71, "color.text.primary", "CENTER", 13), "cream")
    self.targetLabel:SetText(L.target)
    local function ApplyTarget(input)
        if self.mode ~= "crates" or not self.state or not panel:IsVisible() then return end
        local value = tonumber(input:GetText())
        if not value or value <= 0 then value = nil end
        input:SetValue(value or "", true)
        if value ~= self.target then
            self.search:Cancel()
            self.target = value
            self:Refresh(true)
        end
    end
    self.input = header:Field(GUI.Form:CreateEditBox(panel, {
        width = 90, height = 26, placeholder = L.unset, onFocusLost = ApplyTarget,
    }))
    self.input:SetPoint("TOPLEFT", 240, -73)
    self.input:SetMaxLetters(7)
    self.input:SetNumeric(true)
    self.input:SetScript("OnEnterPressed", function(input) input:ClearFocus() end)
    self.input:SetScript("OnEscapePressed", function(input)
        input:SetValue(self.target or "", true)
        input:ClearFocus()
    end)
    self.input:HookScript("OnEnter", function(input) Tip(input, L.goalHelp) end)
    self.input:HookScript("OnLeave", Leave)
    self.planButton = header:Button(panel, {
        width = 161, height = 26, text = L.plan, fontSizeKey = "font.size.md", tone = "default",
        onClick = function()
            if not self.progress.remaining or self.progress.capped then return end
            self.search:Cancel()
            self.planning = not self.planning
            self:Refresh(true)
        end,
    })
    self.planButton:SetPoint("TOPLEFT", 169, -73)
    self.planButton:HookScript("OnEnter", function(button) Tip(button, L.planHelp) end)
    self.planButton:HookScript("OnLeave", Leave)
    self.status = canvas:Label(self:Label(panel, 4, -107, 211, "color.text.secondary", "LEFT", 12), "muted")
    self.heading = canvas:Label(self:Label(panel, 218, -107, 106, "color.text.secondary", "RIGHT", 12), "gold")
    self.statusRule = GUI:CreateTexture(panel, { paint = "color.border.subtle", layer = "BACKGROUND" })
    self.statusRule:SetSize(WIDTH - 10, GUI.mult or 1)
    self.statusRule:SetPoint("TOP", 0, -126)
    self.empty = self:Label(panel, 0, -TOP - 30, WIDTH, "color.text.secondary", "CENTER", 13)
    self.empty:SetWordWrap(true)
    self.hint = canvas:Label(text(panel, L.help, 12, "color.text.secondary", "CENTER"), "muted")
    self.hint:SetPoint("BOTTOM", 0, 33)
    self.hint:SetWidth(WIDTH)
    self.hint:SetWordWrap(false)
    self.sortButton = GUI:CreateButtonFrame(panel)
    self.sortButton:SetSize(WIDTH, 20)
    self.sortButton:SetPoint("BOTTOM", 0, 30)
    self.sortButton:Hide()
    self.sortButton:SetScript("OnClick", function()
        self.search:Cancel()
        self:Refresh(true, self.rows)
        Leave()
    end)
    self.sortButton:SetScript("OnEnter", function(button)
        local change = self.change
        local message = L.review
        if change and change.before and change.after then
            message = L.compare:format(self:Name(change.id), change.need, Money(change.before, L), Money(change.after, L))
        end
        if self.nextPlan then
            local amount = (self.nextPlan.reference and "~" or "") .. Money(self.nextPlan.cost, L)
            local detail = self.nextPlan.short > 0 and L.budget:format(amount, self.nextPlan.short) or amount
            message = message .. "\n" .. L.newPlan:format(detail)
        end
        Tip(button, message)
    end)
    self.sortButton:SetScript("OnLeave", Leave)
    self.basis = Button(L.bags, 100, 0, true, function()
        self.search:Cancel()
        self.full = not self.full
        if self.full and (self.state.filter == "owned" or self.state.filter == "ready") then
            self.state.filter = "any"
            self.filter:SetValue("any", true)
        end
        self.basis:SetText(self.full and L.all or L.bags)
        self:Refresh(true)
        Leave()
    end)
    self.basis:HookScript("OnEnter", function(button)
        Tip(button, self.full and L.fullHelp or L.bagHelp)
    end)
    self.basis:HookScript("OnLeave", Leave)
    self.prev = Button(L.prev, 66, 122, true, function() self:Page(self.page - 1) end)
    self.next = Button(L.next, 66, 264, true, function() self:Page(self.page + 1) end)
    self.position = canvas:Label(text(panel, "", 14, "color.text.secondary", "CENTER"), "cream")
    self.position:SetPoint("BOTTOMLEFT", 190, 6)
    self.position:SetWidth(72)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta) self:Page(self.page + (delta > 0 and -1 or 1)) end)
    return self
end
