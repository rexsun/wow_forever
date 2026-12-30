local Y = _G.YUI
local B = Y and Y.YBags
if not B or not Y.IsForever then return end

local A, S, E = Y.API.Bags, Y.API.Security, Y.Event
local M, V = B.CrateModel, B.CrateView
local C = {}
B.Crates = C

local function Context(merging)
    local r = B.Runtime
    if not B.active or not B:GetConfig().crates.enabled or A.InCombat()
        or B.bankOpen or B.guildOpen or r.tradeOpen or r.merchantOpen or r.socketOpen or r.mailOpen or r.auctionOpen
        or A.Context() ~= "travel" or B.Actions.nativeSort or not merging and B.Actions.queue
        or B.QuestCleanup and B.QuestCleanup.request or not merging and A.CursorBusy() or A.ItemUseIsTargeting()
        or A.ItemUseCanTargetItem() or S.IsSecretValue(SpellCanTargetItem()) or S.IsSecretValue(SpellCanTargetItemID())
        or Y.API.Unit.GetCastInfo("player") then return false end
    return true
end

local function Cancel(key)
    if C[key] then
        C[key]:Cancel()
        C[key] = nil
        B.Stats.timers = math.max(0, B.Stats.timers - 1)
    end
end

local function Later(key, delay, callback)
    Cancel(key)
    C[key] = C_Timer.NewTimer(delay, function()
        C[key] = nil
        B.Stats.timers = math.max(0, B.Stats.timers - 1)
        if C.open then callback() end
    end)
    B.Stats.timers = B.Stats.timers + 1
end

local function Render()
    if C.open and not A.InCombat() then V:Render(C) end
end

local function Reset()
    C.queue, C.done, C.favor, C.started, C.elapsed, C.notice = {}, 0, 0, nil, nil, nil
    C.results = {}
    C.head, C.ready, C.fullPage = 1, false, nil
end

local function IndexRows()
    local boxes, materials = {}, {}
    for i = C.head, #C.queue do
        local e = C.queue[i]
        boxes[e.box] = (boxes[e.box] or 0) + 1
        materials[e.mat] = (materials[e.mat] or 0) + 1
    end
    C.available, C.cost, C.estimate = 0, 0, 0
    C.rows = M.Options(C.items, C.config.policy, C.prefs)
    C.options = {}
    for _, row in ipairs(C.rows) do
        row.queued = boxes[row.box] or 0
        for _, e in ipairs(row.choices) do
            -- 用能实际合出的箱数扣预留，不把不可混合的零头重新计入库存。
            e.available = math.max(0, math.min(e.count - (materials[e.mat] or 0), row.total - row.queued))
            C.options[e.mat] = e
        end
        local selected = row.selected
        if selected and selected.available > 0 then
            C.available = C.available + selected.available
            C.estimate = C.estimate + selected.reward * selected.available
            if C.cost then C.cost = selected.price and C.cost + selected.price * selected.available end
        end
    end
end

local function Available(entry)
    local e = C.options[entry.mat]
    if not e or e.box ~= entry.box or e.need ~= entry.need or not C.items[e.box] then return "changed" end
    if e.count < 1 then return e.reason or "missing" end
    if C.items[e.mat].best.count < e.need then return "split" end
end

local function Effects(entry)
    return { animation = C.config.animation, sound = C.config.sound, matIcon = entry.matIcon, icon = entry.icon }
end

-- 合堆只为队首进行。刷新库存、观察施法和更新按钮都不能代替玩家点击。
local function Prepare(allowMerge)
    local e = C.queue[C.head]
    C.ready, C.problem = false, nil
    if not C.items or C.items.locked then C.problem = "waiting"
    elseif e then
        C.problem = Available(e)
        if C.problem == "split" and allowMerge and Context() then
            local request = {}
            C.merge = request
            Render()
            local function valid()
                return C.open and C.merge == request and C.queue[C.head] == e and Context(true)
            end
            local function complete(ok)
                if C.merge ~= request or not C.open then return end
                C.merge = nil
                C.items = M.Scan()
                IndexRows()
                C.notice = not ok and "mergeFailed" or nil
                Prepare(false)
            end
            if not B.CrateMerge:Start(C.items[e.mat].slots, e.need, valid, complete) then
                if C.merge == request then complete(false) end
            end
            return
        end
        C.ready = C.problem == nil
    end
    Render()
end

function C:Refresh(allowMerge)
    if not self.open or self.attempt or self.merge or A.InCombat() then return end
    Cancel("pending")
    self.items = M.Scan()
    IndexRows()
    if allowMerge then self.notice = nil end
    Prepare(allowMerge)
end

function C:Choose(row)
    if not self.open or self.attempt or self.merge then return end
    local options = row.choices
    local id = self.prefs[row.box] or row.selected.mat
    for i, entry in ipairs(options) do
        if entry.mat == id then
            self.prefs[row.box] = options[i % #options + 1].mat
            break
        end
    end
    IndexRows()
    Render()
end

function C:Policy()
    if self.attempt or self.merge then return end
    self.config.policy = self.config.policy == "stock" and "price" or "stock"
    self.prefs = {}
    IndexRows()
    Render()
end

function C:Add(row, single)
    if not self.open or self.attempt or self.merge or not self.items or self.items.locked then return end
    if not Context() then self.notice = "busy"; Render(); return end
    local fresh = M.Scan()
    local entries = {}
    for _, choice in ipairs(self.rows) do
        local e = choice.selected
        if (not row or choice == row) and e and e.available > 0 then
            if not fresh or fresh.locked or not M.Unchanged(self.items, fresh, e) then
                self.notice = "changed"; self:Refresh(false); return
            end
            for _ = 1, single and 1 or e.available do entries[#entries+1] = e end
        end
    end
    if #entries == 0 then return end
    if self.head > #self.queue then Reset(); V.fx:Stop() end
    self.notice = nil
    for _, e in ipairs(entries) do self.queue[#self.queue+1] = e end
    self.items = fresh
    IndexRows()
    Prepare(true)
end

function C:Remove(index)
    if not self.open or self.attempt or self.merge or index < self.head or index > #self.queue then return end
    table.remove(self.queue, index)
    self.notice = nil
    if self.head > #self.queue then Reset(); V.fx:Stop() end
    IndexRows()
    Prepare(index == self.head)
end

function C:Clear()
    if not self.open or self.attempt then return end
    if self.merge then self.merge = nil; B.CrateMerge:Cancel() end
    Reset()
    V.fx:Stop()
    self:Refresh(false)
end

local function TurnPage()
    if not C.fullPage then return end
    C.fullPage = nil
    if C.open and not A.InCombat() then V:RenderQueue(C) end
end

local function Observe(final)
    local r = C.attempt
    if not r or A.InCombat() then return end
    local after = M.Scan()
    local confirmed = M.Receipt(r.before, after, r.entry)
    if not confirmed and not final and not r.failed then return end
    Cancel("deadline")
    Cancel("pending")
    C.attempt, C.items = nil, after
    if confirmed then
        local now = GetTime()
        C.started = C.started or r.started
        C.done, C.favor = C.done + 1, C.favor + r.entry.reward
        for id, count in pairs(after.seals or {}) do
            if count == ((r.before.seals or {})[id] or 0) + 1 then
                C.results[C.done] = {id=id, icon=Y.API.Item.GetIcon(id)}
                break
            end
        end
        C.elapsed = math.floor(now - C.started + .5)
        C.head = C.head + 1
        C.notice = nil
        IndexRows()
        local last = C.head > #C.queue
        -- 只让九宫格等封箱效果，下一箱的预览、合堆及安全按钮照常准备。
        C.fullPage = not last and C.done % #V.slots == 0
        Prepare(not last)
        if C.open then
            V.fx:Seal(V:ResultSlot(C), C.done, last, Effects(r.entry), C.fullPage and TurnPage or nil)
        end
    else
        V.fx:Stop()
        C.notice = r.failed or (A.ItemUseCanTargetItem() and "target" or "unconfirmed")
        IndexRows()
        Prepare(false)
    end
end

local function CheckSoon()
    if C.pending or C.merge then return end
    Later("pending", .10, function()
        if C.attempt then Observe(false) else C:Refresh(false) end
    end)
end

local function Disarm(host)
    host:SetAttribute("crate-ready", nil)
    host:SetAttribute("type1", nil)
    host:SetAttribute("item1", nil)
    host:SetAttribute("target-bag1", nil)
    host:SetAttribute("target-slot1", nil)
end

-- 使用实测过的原生物品按钮和实体格位。没有 type 时模板仍能执行 target-slot。
function C.PreClick(host, mouse)
    if A.InCombat() then return end
    Disarm(host)
    if mouse ~= "LeftButton" or not C.open or not C.ready or C.attempt or C.merge
        or IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown() then return end
    if not V.root:IsVisible() or not Context() then C.notice = "busy"; Render(); return end
    local e = C.queue[C.head]
    local fresh = M.Scan()
    if not e or not fresh or fresh.locked or not M.Unchanged(C.items, fresh, e) or fresh[e.box].blocked
        or fresh[e.mat].blocked or fresh[e.mat].best.count < e.need then
        C.notice = "changed"; C:Refresh(false); return
    end
    local box, mat = fresh[e.box].best, fresh[e.mat].best
    local start, duration, enabled = C_Container.GetContainerItemCooldown(box.bag, box.slot)
    start, duration, enabled = S.SafeNumber(start), S.SafeNumber(duration), S.SafeNumber(enabled)
    if not start or not duration or not enabled or enabled == 0 or start + duration > GetTime() then
        C.notice = "cooldown"; Render(); return
    end
    Cancel("pending")
    C.notice, C.ready = nil, false
    C.attempt = { before = fresh, entry = e, started = GetTime() }
    Later("deadline", 7, function() Observe(true) end)
    host:SetAttribute("item1", box.bag .. " " .. box.slot)
    host:SetAttribute("target-bag1", mat.bag)
    host:SetAttribute("target-slot1", mat.slot)
    host:SetAttribute("type1", "item")
    host:SetAttribute("crate-ready", true)
end

function C.PostClick(host)
    if A.InCombat() then return end
    local armed = host:GetAttribute("crate-ready")
    Disarm(host)
    if armed and C.attempt then
        local e = C.attempt.entry
        Render()
        V.fx:Begin(V.box, V.material, Effects(e))
        if A.ItemUseCanTargetItem() then C.attempt.failed = "target"; CheckSoon() end
    end
end

local function OnEvent(event, a, b, spell)
    if not C.open then return end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_LEAVING_WORLD" or event == "TRADE_SHOW"
        or event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        C:Close()
    elseif event == "BAG_UPDATE_DELAYED" or event == "ITEM_UNLOCKED" then
        CheckSoon()
    elseif C.attempt then
        local r = C.attempt
        if event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
            if S.SafeString(a) == B.ADDON_NAME and (S.SafeString(b) or ""):find("UseContainerItem", 1, true) then
                r.failed = "blocked"
            end
        elseif event == "UNIT_SPELLCAST_START" then
            r.cast = S.SafeString(b)
        elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
            if r.cast and r.cast == S.SafeString(b) then r.failed = "interrupted" end
        end
        if r.failed or event == "UNIT_SPELLCAST_SUCCEEDED" then CheckSoon() end
    end
end

local events = { "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD", "TRADE_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
    "BAG_UPDATE_DELAYED", "ITEM_UNLOCKED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }
local casts = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_SUCCEEDED" }

function C:Open()
    if not B.active or not B:GetConfig().crates.enabled then B:Notify("crate.disabled"); return end
    if A.InCombat() then B:Notify("crate.busy"); return end
    if not Y.AuctionHelperTradeData then B:Notify("crate.noData"); return end
    if self.open then V:Raise(); return end
    if not V.root then V:Create(self) end
    self.open, self.config, self.prefs = true, B:GetConfig().crates, {}
    Reset()
    for _, event in ipairs(events) do E:On(event, OnEvent, self) end
    for _, event in ipairs(casts) do E:On(event, OnEvent, self, {unit="player"}) end
    B.Stats.listeners = B.Stats.listeners + #events + #casts
    V:Show(self)
    self:Refresh(false)
end

function C:Close()
    if not self.open then return end
    self.open, self.attempt, self.merge = nil, nil, nil
    Cancel("pending")
    Cancel("deadline")
    E:OffOwner(self)
    B.Stats.listeners = math.max(0, B.Stats.listeners - #events - #casts)
    B.CrateMerge:Cancel()
    V.fx:Stop()
    V:Hide()
    self.items, self.rows, self.options, self.prefs, self.config = nil, nil, nil, nil, nil
    Reset()
end

local function Open() C:Open() end
function C:Toolbar()
    if B.active and B:GetConfig().crates.enabled then
        B:RegisterToolbarAction("crates", { order = 1, title = B:T("crate.title"),
            icon = Y.API.Item.GetIcon(248697) or 132762, onClick = Open })
    elseif B.toolbarActions.crates then B:UnregisterToolbarAction("crates") end
end

function C:Disable()
    self:Close()
    if B.toolbarActions.crates then B:UnregisterToolbarAction("crates") end
end

function C:SettingsChanged(key)
    if key == "enabled" then
        if not B:GetConfig().crates.enabled then self:Close() end
        self:Toolbar()
    elseif self.open then
        if key == "shortcut" then V:Bind(self.config) else V.fx:Stop() end
        Render()
    end
end

if Y.Commands then
    Y.Commands:Register({id="ybags-crates", productId=B.HOST_ID, aliases={"/ybox", "/ycrate"}, handler=function(msg)
        if msg == "log" and C.probeLog then C.probeLog(); return end
        if msg == "stop" then C:Close(); return end
        Open()
    end})
end
