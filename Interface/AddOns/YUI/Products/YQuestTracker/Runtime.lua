local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local Event = YUI.Event
local Security = YUI.API and YUI.API.Security
local combatCleanup = {}
local layoutID = "YQuestTracker"
local StartView
local completionOutput = { color = P.TurnInTextColor }
local EMPTY = {}
local dataEvents = {
    "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
    "QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE", "QUEST_POI_UPDATE",
    "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_MAP_CHANGED",
    "BAG_UPDATE_DELAYED", "ITEM_DATA_LOAD_RESULT", "QUEST_AUTOCOMPLETE", "QUEST_LOG_CRITERIA_UPDATE",
    "QUEST_DATA_LOAD_RESULT", "WAYPOINT_UPDATE",
}
local dialogEvents = { "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED" }
local scenarioEvents = {
    "SCENARIO_UPDATE", "SCENARIO_CRITERIA_UPDATE", "SCENARIO_CRITERIA_SHOW_STATE_UPDATE", "SCENARIO_COMPLETED",
    "SCENARIO_BONUS_VISIBILITY_UPDATE", "SCENARIO_BONUS_OBJECTIVE_COMPLETE", "SCENARIO_SPELL_UPDATE",
    "WORLD_STATE_TIMER_START", "WORLD_STATE_TIMER_STOP", "PROVING_GROUNDS_SCORE_UPDATE",
    "CHALLENGE_MODE_START", "CHALLENGE_MODE_RESET", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_DEATH_COUNT_UPDATED",
}

local function UpdateBattlegroundCollapse()
    local ok, _, instanceType = Security.SafeCall("YQuestTracker.IsInInstance", _G.IsInInstance)
    local kind = ok and Security.SafeString(instanceType)
    if not kind then return end
    if kind ~= "pvp" then
        P.battlegroundCollapsed = nil
    elseif P.battlegroundCollapsed == nil then
        P.battlegroundCollapsed = true
    end
end

local function Cancel(owner, key)
    local timer = owner[key]
    if timer then owner[key] = nil; timer:Cancel() end
end

local function StopView(self)
    if not self.viewStarted then return end
    self.viewStarted, self.viewSuspended = nil, nil
    Cancel(self, "clock")
    self.Items:Stop()
    self.View:Stop()
    if YUI.Layout then YUI.Layout:UnregisterFrame(layoutID) end
end

local function SuspendView(self)
    if not self.viewStarted or self.viewSuspended then return end
    self.viewSuspended = true
    Cancel(self, "clock")
    self.View:SetShown(false)
end

local function Clock()
    P.clock = nil
    if not P.active or P.viewSuspended then return end
    local stats = P.stats
    if stats then stats.clocks = stats.clocks + 1 end
    if P.View:RefreshClock(GetTime()) then P.clock = C_Timer.NewTimer(1, Clock) end
end

function P:ResumeClock()
    if self.active and not self.clock then Clock() end
end

local function MarkQuestReady(quest, awardedXP)
    local observed = P.questReadiness[quest.id]
    P.questReadiness[quest.id] = true
    if observed ~= false or not P:GetConfig().showQuestCompletionOutput then return end
    local output = YUI.InfoOutput
    if output and type(output.Push) == "function" then
        local _, percent = P.Data:ReadQuestRewardXP(quest.id, awardedXP)
        local message = P:T("output.questCompleted"):format(P.Model.QuestTitle(quest))
            .. P.Data:FormatRewardXPPercent(percent)
        Security.SafeCall("YQuestTracker.QuestCompletionOutput", output.Push, output, P, message, completionOutput)
    end
end

local function ClearQuestCompletionOutput()
    local output = YUI.InfoOutput
    if output and type(output.ClearOwner) == "function" then
        Security.SafeCall("YQuestTracker.ClearCompletionOutput", output.ClearOwner, output, P)
    end
end

function P:SetQuestCompletionOutput(enabled)
    local config = self:GetConfig()
    enabled = enabled == true
    if config == self.Defaults or config.showQuestCompletionOutput == enabled then return end
    config.showQuestCompletionOutput = enabled
    if not enabled then ClearQuestCompletionOutput() end
end

local function ObserveQuestReadiness(snapshot)
    local readiness = P.questReadiness
    for id in pairs(readiness) do
        if not snapshot.byID[id] then readiness[id] = nil end
    end
    for _, quest in ipairs(snapshot.entries) do
        local observed = readiness[quest.id]
        if observed ~= true and quest.ready then
            MarkQuestReady(quest)
        elseif observed == nil and not quest.failed then
            readiness[quest.id] = false
        end
    end
end

-- Recipe reads still update pending item loads and reagent counts. Keep the
-- bound rows when a bag update changed neither their actions nor their text.
local function SameRecipeRows(previous, rows)
    if #previous ~= #rows then return false end
    for i, row in ipairs(rows) do
        local old = previous[i]
        if row.key ~= old.key or row.recipeID ~= old.recipeID or row.isRecraft ~= old.isRecraft
            or row.title ~= old.title or #row.objectives ~= #old.objectives then return false end
        for j, objective in ipairs(row.objectives) do
            local line = old.objectives[j]
            if objective.text ~= line.text or objective.finished ~= line.finished then return false end
        end
    end
    return true
end

local function Flush()
    P.refresh = nil
    if not P.active then return end
    local checkBags = P.checkBags
    if checkBags then
        P.checkBags = nil
        if not P.readData and (not P.snapshotReadable or P.Data:BagStateChanged(P.snapshot)) then
            P.readData = true
        end
    end
    if not P.NativeTracker:Acquire(P.readData) then
        SuspendView(P)
        return
    end
    local resume = P.viewSuspended
    if resume then
        P.viewSuspended = nil
        P.View:SetShown(true)
    end
    if not P.viewStarted then
        StartView(P)
    end
    local readData, readScenario, redraw = P.readData, P.readScenario, P.redraw
    local readRecipes, readExtraObjectives = P.readRecipes, P.readExtraObjectives
    local stats = P.stats
    P.readRecipes, P.readExtraObjectives = nil, nil
    P.readData, P.readScenario, P.redraw = false, nil, nil
    if readRecipes == "bags" and checkBags and not readData and not redraw and not readScenario
        and P.Recipes:BagCountsUnchanged(P.recipeRows) then
        readRecipes = nil
    end
    if readRecipes then
        if stats then stats.recipeReads = stats.recipeReads + 1 end
        local previous = P.recipeRows or EMPTY
        local rows = P.Recipes:Read() or EMPTY
        if not checkBags or readData or redraw or readScenario or not SameRecipeRows(previous, rows) then
            P.recipeRows = rows
            redraw = redraw or #previous > 0 or #rows > 0
        end
    end
    if readExtraObjectives then
        if stats then stats.extraObjectiveReads = stats.extraObjectiveReads + 1 end
        local previous = P.extraSections or EMPTY
        P.extraSections = P.ExtraObjectives:Read() or EMPTY
        redraw = redraw or #previous > 0 or #P.extraSections > 0
    end
    if not (redraw or readData or readScenario) then
        if resume then
            P.View:SyncItems()
            P:ResumeClock()
        end
        return
    end
    local freshSnapshot
    if readData then
        P.Actions:ConfirmQuestPopup()
        if stats then stats.reads = stats.reads + 1 end
        freshSnapshot = P.Data:Read(P.snapshot, P.provingScore)
        P.snapshotReadable = freshSnapshot ~= nil
        if freshSnapshot then
            local previousDungeon = P.snapshot and P.snapshot.currentDungeon
            if not freshSnapshot.inDungeon
                or (previousDungeon and freshSnapshot.currentDungeon and previousDungeon ~= freshSnapshot.currentDungeon) then
                P.dungeonLocalOnly = nil
            end
            P.snapshot = freshSnapshot
            ObserveQuestReadiness(freshSnapshot)
        end
    end
    local snapshot = P.snapshot
    if not snapshot then return end
    if readScenario and not freshSnapshot then snapshot.scenario = P.Data:ReadScenario(P.provingScore) end
    if not snapshot.scenario or snapshot.scenario.type ~= _G.LE_SCENARIO_TYPE_PROVING_GROUNDS then P.provingScore = nil end
    local config, state = P:GetConfig(), P:GetState()
    local fresh = readData and P.snapshotReadable
    local navigation = P.Actions:ResolveNavigation(snapshot, config.linkNavigation, fresh)
    P.displayedNavigation = navigation
    local plan = P.Model:Build(snapshot, config, state, P.dungeonLocalOnly, navigation, P.battlegroundCollapsed)
    P.View:Render(plan, snapshot, config, state, fresh)
    if stats then stats.renders = stats.renders + 1 end
    Cancel(P, "clock")
    Clock()
end

local function RequestNativeCheck()
    if P.active and not P.refresh and not P.NativeTracker:IsRetryBlocked() then
        P.refresh = C_Timer.NewTimer(0, Flush)
    end
end

function P:RequestRefresh(viewOnly)
    if not self.active then return end
    self.redraw = true
    if viewOnly ~= true then self.readData = true end
    RequestNativeCheck()
end

function P:GetQuest(id)
    return self.snapshot and self.snapshot.byID[id]
end

function P:ToggleGroup(key)
    if type(key) ~= "string" or key == "" then return end
    local closed = self:GetState().closed
    closed[key] = not closed[key] or nil
    self:RequestRefresh(true)
end

function P:ToggleCollapsed()
    if self.battlegroundCollapsed ~= nil then
        self.battlegroundCollapsed = not self.battlegroundCollapsed
    else
        local state = self:GetState()
        state.collapsed = not state.collapsed or nil
    end
    self:RequestRefresh(true)
end

function P:ToggleFilter(key)
    if key ~= "localOnly" and key ~= "watchedOnly" then return end
    if key == "localOnly" and self.snapshot and self.snapshot.inDungeon then
        self.dungeonLocalOnly = self.dungeonLocalOnly == false
    else
        local state = self:GetState()
        state[key] = not state[key] or nil
    end
    self:RequestRefresh(true)
end

function P:TogglePin(id)
    if not self:GetQuest(id) then return end
    local pinned = self:GetState().pinned
    pinned[id] = not pinned[id] or nil
    self:RequestRefresh(true)
end

local function Feature()
    local features = YUI.Components and YUI.Components.features
    return features and features.AutoGossip
end

function P:GetAutomation()
    local feature = Feature()
    if not feature or not feature.GetQuestAutomationState then return false, false end
    local _, accept, turnIn = feature:GetQuestAutomationState()
    return accept == true, turnIn == true
end

local function SetAutomation(accept, turnIn)
    if not P.active then return end
    local feature = Feature()
    if not feature or not feature.SetQuestAutomationState or not feature:SetQuestAutomationState(accept, turnIn) then
        P:Notify(P:T("automation.unavailable", "Quest automation is unavailable."))
    end
end

function P:AutomationClick(owner, button)
    local accept, turnIn = self:GetAutomation()
    if button == "RightButton" and MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateCheckbox(P:T("menu.accept", "Auto-accept quests"), function()
                return P:GetAutomation()
            end, function()
                local currentAccept, currentTurnIn = P:GetAutomation()
                SetAutomation(not currentAccept, currentTurnIn)
            end)
            root:CreateCheckbox(P:T("menu.turnIn", "Auto-turn in quests"), function()
                local _, currentTurnIn = P:GetAutomation()
                return currentTurnIn
            end, function()
                local currentAccept, currentTurnIn = P:GetAutomation()
                SetAutomation(currentAccept, not currentTurnIn)
            end)
        end)
    elseif button == "LeftButton" then
        local enable = not (accept or turnIn)
        SetAutomation(enable, enable)
    end
end

function P:ConfigChanged()
    self:RequestRefresh(true)
end

function P:OnProfileChanged()
    self.config = nil
    if self.InvalidateFontBindings then self:InvalidateFontBindings() end
    if not self.active then return end
    self.View:FinishPanelDrag(false)
    self.Actions:Stop()
    self:RequestRefresh()
end

local function OnDataChanged(event, arg1, arg2)
    if event == "BAG_UPDATE_DELAYED" then
        -- A queued quest scan covers quest items, but not recipe progress.
        if not P.readData then P.checkBags = true end
        if P.Recipes and P.Recipes:HasTrackedRecipes() then
            P.readRecipes = P.readRecipes or "bags"
        end
        if P.checkBags or P.readRecipes then RequestNativeCheck() end
        return
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        local success = arg2
        if Security and (Security.IsSecretValue(arg1) or Security.IsSecretValue(success)) then return end
        if type(success) ~= "boolean" then return end
        -- Native recipe layout reports even cached materials. Only forward
        -- names we still need, including a late success after failure (false).
        local pending = P.Recipes and P.Recipes.pendingItems
        if pending and pending[arg1] ~= nil and P.Recipes:OnItemDataLoad(arg1, success) then
            P.readRecipes = true
            RequestNativeCheck()
        end
        if not success then return end
        if P.snapshotReadable then
            local items = P.snapshot.questItemIDs
            if not (items and (items[arg1] or items[0])) then return end
        end
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        if Security and Security.IsSecretValue(arg2) then return end
        if arg2 ~= true then return end
    elseif event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
        if type(arg1) == "number" and not Security.IsSecretValue(arg1) then
            if event == "QUEST_ACCEPTED" then
                P.questReadiness[arg1] = nil
            elseif P.questReadiness[arg1] == false then
                -- A quest can turn in before the coalesced log read sees it ready.
                local quest = P:GetQuest(arg1)
                if quest then MarkQuestReady(quest, arg2) end
            end
        end
    elseif event == "QUEST_REMOVED" and type(arg1) == "number" and not (Security and Security.IsSecretValue(arg1)) then
        P:GetState().pinned[arg1] = nil
    elseif event == "PLAYER_ENTERING_WORLD" then
        UpdateBattlegroundCollapse()
        P.NativeTracker:AllowRetry()
        P.Actions:ObserveQuestPopupDialog(event)
        P.readScenario = true
        P.provingScore = nil
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        UpdateBattlegroundCollapse()
    end
    P:RequestRefresh()
end

local function OnQuestDialog(event)
    P.Actions:ObserveQuestPopupDialog(event)
    P:RequestRefresh()
end

local function OnScenarioChanged(event, score)
    if event == "PROVING_GROUNDS_SCORE_UPDATE" and (not Security or not Security.IsSecretValue(score))
        and type(score) == "number" then P.provingScore = score end
    P.readScenario = true
    P:RequestRefresh(true)
end

local function OnRecipeChanged(event)
    if event ~= "TRACKED_RECIPE_UPDATE" and event ~= "PLAYER_ENTERING_WORLD" then
        if event == "TRADE_SKILL_LIST_UPDATE" then
            P.Recipes.bagCounts = nil
            if not P.Recipes:NeedsSchematic() then return end
        elseif not P.Recipes:HasTrackedRecipes() then
            return
        end
    end
    P.readRecipes = true
    RequestNativeCheck()
end

local function OnExtraObjectivesChanged(event, ...)
    P.ExtraObjectives:ObserveEvent(event, ...)
    P.readExtraObjectives = true
    RequestNativeCheck()
end

-- Map pins can change on every frame without changing either quest selection.
-- Check both sources before scheduling a quest scan or an extra-objective read.
local function OnSuperTrackingChanged()
    if P.readData and P.readExtraObjectives then return end
    local id, readable = P.Data:ReadNavigation()
    if not readable then return end
    -- An unrelated pin is not a reason to retry a restricted quest log each
    -- frame. Compare against the last good selection until a data event/regen.
    if P.snapshot and id == P.snapshot.navigation then
        local displayed = id or P.Actions:GetLinkedNavigationID()
        if displayed == P.displayedNavigation then return end
    end
    if P.ExtraObjectives then P.readExtraObjectives = true end
    P:RequestRefresh()
end

local function OnSuperTrackingPathUpdated()
    if not P.readData and not (InCombatLockdown and InCombatLockdown()) and P.Actions:HasLinkedNavigation() then
        P:RequestRefresh()
    end
end

local function OnPlayerLevelChanged()
    P.View:InvalidateProgressXP()
end

local function OnCombatEnded()
    P.Items:OnCombatEnded()
    if P.active then
        P.NativeTracker:AllowRetry()
        P.readRecipes, P.readExtraObjectives = P.Recipes ~= nil, P.ExtraObjectives ~= nil
        P.View:UpdateMoveHighlight()
        P:RequestRefresh()
    end
end

local function OnCombatStarted()
    P.View:FinishPanelDrag(false)
    P.Items:OnCombatStarted()
    P.View:FreezeItemRail()
    P.View:InvalidateProgressXP()
end

local function OnModifierChanged(_, key)
    P.View:UpdateMoveHighlight()
    if key == "LSHIFT" or key == "RSHIFT" then P.View:UpdateQuestTooltipModifier() end
end

local function OnAutomationChanged()
    if P.active then P.View:RefreshAutomation() end
end

local function OnItemCooldownChanged()
    P.Items:RefreshCooldowns()
end

local function OnLayoutEditOpened()
    P.View:FinishPanelDrag(false)
    P.Items:Stop()
end

local function RefreshPlacement()
    if InCombatLockdown() then P.Items:Stop() end
    P:RequestRefresh(true)
end

local function GetMoverBounds()
    return P.View:GetMoverBounds()
end

local function GetClampBounds(anchor)
    return anchor:GetWidth(), anchor:GetHeight()
end

local function OnNativeTrackerLoaded(_, addon)
    if addon == "Blizzard_ObjectiveTracker" or addon == "Blizzard_QuestTimer" then
        P.NativeTracker:AllowRetry()
        P:RequestRefresh()
    end
end

local function OnNativeContextChanged()
    local tracker = P.NativeTracker
    if not tracker.muting or tracker.root ~= _G.ObjectiveTrackerFrame then RequestNativeCheck() end
end

function P:OpenSettings()
    return YUI:OpenSettings(self.SETTINGS_ENTRY, self.PRODUCT_ID)
end

function StartView(self)
    self.viewStarted = true
    self.View:Start(layoutID)
    local frame = self.View:GetFrame()
    if YUI.Layout and frame then
        YUI.Layout:RegisterFrame(layoutID, {
            frame = frame, title = self:T("product.nav", "Quest Tracker"), category = "product",
            defaultPlacement = P.DefaultPlacement,
            movable = true, snap = true, anchorTargets = { "UIParent" }, strictAnchorTargets = true,
            combatProtected = false, openPluginSettings = function() P:OpenSettings() end,
            getMoverBounds = GetMoverBounds, getClampBounds = GetClampBounds, exactMoverBounds = true,
            onApply = RefreshPlacement,
        })
    end
end

function P:OnNativeTrackerMuteFailed()
    SuspendView(self)
end

function P:RequestNativeTrackerCheck()
    RequestNativeCheck()
end

function P:OnLifecycleEnable()
    Event:OffOwner(combatCleanup)
    self.NativeTracker:AllowRetry()
    self.active = true
    UpdateBattlegroundCollapse()
    self.questReadiness = {}
    for _, event in ipairs(dataEvents) do
        Event:On(event, OnDataChanged, self, { moduleId = self.PRODUCT_ID })
    end
    for _, event in ipairs(dialogEvents) do
        Event:On(event, OnQuestDialog, self, { moduleId = self.PRODUCT_ID })
    end
    for _, event in ipairs(scenarioEvents) do
        Event:On(event, OnScenarioChanged, self, { moduleId = self.PRODUCT_ID })
    end
    if self.Recipes then
        for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "TRACKED_RECIPE_UPDATE",
            "CURRENCY_DISPLAY_UPDATE", "TRADE_SKILL_LIST_UPDATE" }) do
            Event:On(event, OnRecipeChanged, self, { moduleId = self.PRODUCT_ID })
        end
        self.readRecipes = true
    end
    if self.ExtraObjectives then
        for _, event in ipairs(self.ExtraObjectives.Events) do
            Event:On(event, OnExtraObjectivesChanged, self, { moduleId = self.PRODUCT_ID })
        end
        self.readExtraObjectives = true
    end
    Event:On("UNIT_QUEST_LOG_CHANGED", OnDataChanged, self, { moduleId = self.PRODUCT_ID, unit = "player" })
    Event:On("SUPER_TRACKING_CHANGED", OnSuperTrackingChanged, self, { moduleId = self.PRODUCT_ID })
    Event:On("SUPER_TRACKING_PATH_UPDATED", OnSuperTrackingPathUpdated, self, { moduleId = self.PRODUCT_ID })
    Event:On("PLAYER_LEVEL_UP", OnPlayerLevelChanged, self, { moduleId = self.PRODUCT_ID })
    Event:On("PLAYER_REGEN_ENABLED", OnCombatEnded, self, { moduleId = self.PRODUCT_ID })
    Event:On("PLAYER_REGEN_DISABLED", OnCombatStarted, self, { moduleId = self.PRODUCT_ID })
    Event:On("MODIFIER_STATE_CHANGED", OnModifierChanged, self, { moduleId = self.PRODUCT_ID })
    Event:On("ADDON_LOADED", OnNativeTrackerLoaded, self, { moduleId = self.PRODUCT_ID })
    Event:On("GROUP_ROSTER_UPDATE", OnNativeContextChanged, self, { moduleId = self.PRODUCT_ID })
    Event:On("PARTY_LEADER_CHANGED", OnNativeContextChanged, self, { moduleId = self.PRODUCT_ID })
    Event:On("EDIT_MODE_LAYOUTS_UPDATED", OnNativeContextChanged, self, { moduleId = self.PRODUCT_ID })
    Event:On("INPUT_DEVICE_INTERFACE_TRANSITION", RefreshPlacement, self, { moduleId = self.PRODUCT_ID })
    Event:On("YUI_LAYOUT_EDIT_MODE_OPENED", OnLayoutEditOpened, self, { moduleId = self.PRODUCT_ID })
    Event:On("YUI_LAYOUT_EDIT_MODE_CLOSED", RefreshPlacement, self, { moduleId = self.PRODUCT_ID })
    Event:On("UI_SCALE_CHANGED", RefreshPlacement, self, { moduleId = self.PRODUCT_ID })
    Event:On("DISPLAY_SIZE_CHANGED", RefreshPlacement, self, { moduleId = self.PRODUCT_ID })
    Event:On("BAG_UPDATE_COOLDOWN", OnItemCooldownChanged, self, { moduleId = self.PRODUCT_ID })
    Event:On("YUI_QUEST_AUTOMATION_CHANGED", OnAutomationChanged, self, { moduleId = self.PRODUCT_ID })
    self:RequestRefresh()
end

local function FinishCombatCleanup()
    if InCombatLockdown and InCombatLockdown() then return end
    P.Actions:ClearLinkedNavigation()
    P.Items:OnCombatEnded()
    if P.NativeTracker:Release() then Event:OffOwner(combatCleanup) end
end

function P:OnLifecycleDisable()
    self.active, self.snapshot, self.readData = false, nil, false
    self.checkBags = nil
    self.displayedNavigation = nil
    self.readScenario, self.redraw = nil, nil
    self.readRecipes, self.readExtraObjectives = nil, nil
    self.recipeRows, self.extraSections = nil, nil
    self.provingScore = nil
    if self.Recipes then self.Recipes:Reset() end
    if self.ExtraObjectives then self.ExtraObjectives:Reset() end
    self.snapshotReadable, self.dungeonLocalOnly, self.battlegroundCollapsed = nil, nil, nil
    self.questReadiness = nil
    Event:OffOwner(self)
    Event:OffOwner(combatCleanup)
    Cancel(self, "refresh")
    Cancel(self, "clock")
    self.Actions:Stop()
    StopView(self)
    local restored = self.NativeTracker:Release()
    ClearQuestCompletionOutput()
    if not restored or (InCombatLockdown and InCombatLockdown()) then
        Event:On("PLAYER_REGEN_ENABLED", FinishCombatCleanup, combatCleanup, { moduleId = self.PRODUCT_ID })
    end
    if not restored then
        Event:On("PLAYER_ENTERING_WORLD", FinishCombatCleanup, combatCleanup, { moduleId = self.PRODUCT_ID })
    end
end

YUI:RegisterProduct({
    id = P.PRODUCT_ID, title = "Quest Tracker", titleKey = "product.title", titleNamespace = P.STORAGE_KEY,
    addonName = P.ADDON_NAME, settingsScope = P.PRODUCT_ID, author = "Ayan",
    settings = { enabled = true, entry = P.SETTINGS_ENTRY, commonPages = {"core.profiles", "core.about"}, minimapIcon = false },
    db = { enabled = false, savedVariable = "YUI_DB", storageKey = P.STORAGE_KEY }, commands = {},
})
YUI.Module:Register({
    id = P.PRODUCT_ID, name = "Quest Tracker", product = P.HOST_ID, scope = P.PRODUCT_ID, owner = P, defaultEnabled = false,
    dependencies = {"core.db", "core.event", "core.locale", "core.api", "gui", "settings"},
    getEnabled = function(owner) return owner:IsEnabled() end,
    setEnabled = function(owner, value) return owner:SetEnabled(value, true) end,
    OnEnable = "OnLifecycleEnable", OnDisable = "OnLifecycleDisable",
    OnConfigChanged = "ConfigChanged", OnProfileChanged = "OnProfileChanged",
})
