local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local Security = YUI.API and YUI.API.Security
local function WeakKeys()
    return setmetatable({}, { __mode = "k" })
end

local Native = {
    hooked = WeakKeys(),
    mouse = WeakKeys(),
    pendingModules = {},
    bonusBlocks = {},
}
P.NativeTracker = Native

local function InCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function Call(label, fn, ...)
    if Security then return Security.SafeCall("YQuestTracker.Native." .. label, fn, ...) end
    return pcall(fn, ...)
end

local function IsSecret(value)
    return Security and Security.IsSecretValue and Security.IsSecretValue(value)
end

local function IsForbidden(frame)
    return frame.IsForbidden and frame:IsForbidden()
end

local function ReadAlpha(root)
    local ok, alpha = Call("GetAlpha", root.GetAlpha, root)
    if ok and type(alpha) == "number" and not IsSecret(alpha) then return alpha end
end

local function SetAlpha(root, alpha)
    Native.settingAlpha = true
    local ok = Call("SetAlpha", root.SetAlpha, root, alpha)
    Native.settingAlpha = nil
    return ok and ReadAlpha(root) == alpha
end

local function ReadMouse(frame)
    local click, motion = frame:IsMouseClickEnabled(), frame:IsMouseMotionEnabled()
    if IsSecret(click) or IsSecret(motion) then return end
    return (click and 1 or 0) + (motion and 2 or 0)
end

local function CanWriteMouse(frame)
    return not InCombat() or not (frame.IsProtected and frame:IsProtected())
end

local function MuteMouse(frame, recheck)
    if not frame then return true end
    local previous = Native.mouse[frame]
    if previous and not recheck then return true end
    if IsForbidden(frame) then return false end
    if not frame.EnableMouse then return true end
    if not (frame.IsMouseClickEnabled and frame.IsMouseMotionEnabled) then return false end
    local mode = ReadMouse(frame)
    if mode == 0 then return true end
    if not mode or not CanWriteMouse(frame) then return false end
    Call("EnableMouse", frame.EnableMouse, frame, false)
    -- Keep the exact inputs we changed, including a partially applied write.
    local applied = ReadMouse(frame)
    if applied ~= mode then
        local click = (previous or 0) % 2 == 1 or (mode % 2 == 1 and (not applied or applied % 2 == 0))
        local motion = (previous or 0) >= 2 or (mode >= 2 and (not applied or applied < 2))
        Native.mouse[frame] = (click and 1 or 0) + (motion and 2 or 0)
    end
    return applied == 0
end

local function RestoreMouse(frame, mode)
    if IsForbidden(frame) then return false end
    local live = ReadMouse(frame)
    if not live then return false end
    local click = mode % 2 == 1 and live % 2 == 0
    local motion = mode >= 2 and live < 2
    if not (click or motion) then return true end
    if not CanWriteMouse(frame) then return false end
    if click then Call("RestoreClick", frame.SetMouseClickEnabled, frame, true) end
    if motion then Call("RestoreMotion", frame.SetMouseMotionEnabled, frame, true) end
    return ReadMouse(frame) == live + (click and 1 or 0) + (motion and 2 or 0)
end

local function Hook(object, method, callback)
    local hooks = Native.hooked[object]
    if not hooks then
        hooks = {}
        Native.hooked[object] = hooks
    end
    if hooks[method] then return true end
    local ok, result = Call(method, hooksecurefunc, object, method, callback)
    if not ok or result == false then return false end
    hooks[method] = true
    return true
end

local function MuteBlock(block, privateScenarioBlock, deferBlock)
    if not ((deferBlock or MuteMouse(block)) and MuteMouse(block.HeaderButton)
        and MuteMouse(block.ItemButton) and MuteMouse(block.FindGroupButton)
        and MuteMouse(block.poiButton)) then return false end
    if block.usedLines then
        for _, line in pairs(block.usedLines) do
            if not MuteMouse(line) then return false end
        end
    end
    if not privateScenarioBlock and block.addedRegions then
        for region in pairs(block.addedRegions) do
            if not (MuteMouse(region) and MuteMouse(region.Bar)) then return false end
        end
    end
    return true
end

local function OnQuestTimerButtonAcquired(pool)
    local timer = _G.QuestTimerFrame
    if Native.muting and not Native.pendingQuestTimer and timer and timer.pools == pool
        and timer:GetParent() == Native.root then
        Native.pendingQuestTimer = true
        P:RequestNativeTrackerCheck()
    end
end

local function MuteQuestTimer(root)
    local timer = _G.QuestTimerFrame
    if not timer or timer:GetParent() ~= root then return true end
    if timer.pools and not Hook(timer.pools, "Acquire", OnQuestTimerButtonAcquired) then return false end
    if not MuteMouse(timer) then return false end
    if timer.activeElements then
        for _, button in pairs(timer.activeElements) do
            if not MuteMouse(button) then return false end
        end
    end
    return true
end

local function MuteScenarioSpells(scenario)
    local pool = scenario.spellFramePool
    if pool then
        for spell in pool:EnumerateActive() do
            if not MuteMouse(spell.SpellButton) then return false end
        end
    end
    return true
end

local function MuteAffixes(challenge)
    local pool = challenge.affixPool
    if pool then
        for affix in pool:EnumerateActive() do
            if not MuteMouse(affix) then return false end
        end
    end
    return true
end

local function ScenarioList(block)
    return block and block.Container and block.Container.List
end

local function MuteScenarioList(list)
    if not list then return true end
    if not (MuteMouse(list) and MuteMouse(list.ButtonsParent)) then return false end
    local pool = list.buffPool or list.framePool
    if pool then
        for button in pool:EnumerateActive() do
            if not MuteMouse(button) then return false end
        end
    end
    if list.EnumerateAllTalentButtons then
        for button in list:EnumerateAllTalentButtons() do
            if not MuteMouse(button) then return false end
        end
    end
    return true
end

local function MuteScenario(scenario)
    local objectives, stage = scenario.ObjectivesBlock, scenario.StageBlock
    local challenge = scenario.ChallengeModeBlock
    local mawBuffs, traits = scenario.MawBuffsBlock, scenario.TieredEntranceTraitsBlock
    -- Only these private frames belong to the scenario tracker. Widget containers
    -- also serve map pins and tooltips and are deliberately left alone.
    return (not objectives or MuteBlock(objectives, true))
        and (not stage or (MuteMouse(stage) and MuteMouse(stage.findGroupButton)))
        and (not challenge or (MuteMouse(challenge) and MuteMouse(challenge.StartedDepleted)
            and MuteMouse(challenge.TimesUpLootStatus) and MuteMouse(challenge.DeathCount) and MuteAffixes(challenge)))
        and MuteMouse(scenario.ProvingGroundsBlock)
        and MuteMouse(mawBuffs and mawBuffs.Container)
        and MuteMouse(traits and traits.Container)
        and MuteScenarioList(ScenarioList(mawBuffs))
        and MuteScenarioList(ScenarioList(traits))
        and MuteScenarioSpells(scenario)
end

local function OwnsModule(module)
    return Native.muting and module.parentContainer == Native.root
end

local function FailMute()
    Native.failedRoot = Native.root
    P:OnNativeTrackerMuteFailed()
    Native:Release()
    return false
end

local function OnAlpha(root, alpha)
    if not Native.muting or Native.root ~= root or Native.settingAlpha then return end
    if type(alpha) ~= "number" or IsSecret(alpha) then
        FailMute()
        return
    end
    local live = ReadAlpha(root)
    if live == nil then
        FailMute()
        return
    end
    -- Record the value accepted by the engine, including any float rounding.
    if alpha == 0 or live ~= 0 then Native.restoreAlpha = live end
    if live ~= 0 and not SetAlpha(root, 0) then FailMute() end
end

local function OnBlockLayout(module, block)
    if not OwnsModule(module) or not block.used then return end
    local scenario = module == _G.ScenarioObjectiveTracker
    if scenario and block ~= module.ObjectivesBlock then return end
    local scenarioBonus = module == _G.BonusObjectiveTracker
        and type(block.id) == "number" and not IsSecret(block.id) and block.id < 0
    if not MuteBlock(block, scenario, scenarioBonus) then
        FailMute()
    elseif scenarioBonus then
        Native.bonusBlocks[block] = true
    end
end

local function OnScenarioBonusLayout(module)
    if not OwnsModule(module) then return end
    for block in pairs(Native.bonusBlocks) do
        Native.bonusBlocks[block] = nil
        -- Scenario bonus blocks enable rewards hover after LayoutBlock returns.
        if not MuteMouse(block, true) then
            FailMute()
            return
        end
    end
end

local function OnNativeBlockMouseReset(module, block)
    if not OwnsModule(module) then return end
    -- Native quest setup and freeing both set a new mouse state on the block itself.
    Native.mouse[block], Native.bonusBlocks[block] = nil, nil
end

local function OnScenarioSpells(scenario)
    if not OwnsModule(scenario) or Native.pendingSpells == scenario then return end
    local pool = scenario.spellFramePool
    if not pool then return end
    -- The private pool only hides and reanchors recycled frames. Their mouse
    -- suppression survives the native spell update.
    for spell in pool:EnumerateActive() do
        local button = spell.SpellButton
        if button and not Native.mouse[button] then
            Native.pendingSpells = scenario
            P:RequestNativeTrackerCheck()
            return
        end
    end
end

local function OnAffixes(challenge)
    local scenario = _G.ScenarioObjectiveTracker
    if scenario and challenge == scenario.ChallengeModeBlock and OwnsModule(scenario) then
        Native.pendingAffixes = challenge
        P:RequestNativeTrackerCheck()
    end
end

local function OnStageGroupUpdated(stage)
    local scenario = _G.ScenarioObjectiveTracker
    if scenario and scenario.StageBlock == stage and OwnsModule(scenario)
        and not MuteMouse(stage.findGroupButton) then FailMute() end
end

local function OnScenarioListUpdated(list)
    local scenario = _G.ScenarioObjectiveTracker
    if not scenario or not OwnsModule(scenario) then return end
    if (list == ScenarioList(scenario.MawBuffsBlock) or list == ScenarioList(scenario.TieredEntranceTraitsBlock))
        and not MuteScenarioList(list) then FailMute() end
end

local function MuteModule(module)
    if not MuteMouse(module.Header and module.Header.MinimizeButton) then return false end
    if module == _G.UIWidgetObjectiveTracker then return true end
    if module.LayoutBlock and not Hook(module, "LayoutBlock", OnBlockLayout) then return false end
    if module == _G.ScenarioObjectiveTracker then
        local stage, challenge = module.StageBlock, module.ChallengeModeBlock
        local mawList, traitList = ScenarioList(module.MawBuffsBlock), ScenarioList(module.TieredEntranceTraitsBlock)
        return (not module.AddSpells or Hook(module, "AddSpells", OnScenarioSpells))
            and (not challenge or not challenge.SetUpAffixes or Hook(challenge, "SetUpAffixes", OnAffixes))
            and (not stage or Hook(stage, "UpdateFindGroupButton", OnStageGroupUpdated))
            and (not mawList or Hook(mawList, "Update", OnScenarioListUpdated))
            and (not traitList or (Hook(traitList, "SetSpells", OnScenarioListUpdated)
                and Hook(traitList, "LoadTalentTreeInternal", OnScenarioListUpdated)))
            and MuteScenario(module)
    end
    local bonus = module == _G.BonusObjectiveTracker
    if bonus or module == _G.WorldQuestObjectiveTracker then
        if not (Hook(module, "SetUpQuestBlock", OnNativeBlockMouseReset)
            and Hook(module, "OnFreeBlock", OnNativeBlockMouseReset)) then return false end
    end
    if bonus and not Hook(module, "ProcessScenarioBonusObjectives", OnScenarioBonusLayout) then return false end
    if module.usedBlocks then
        for _, blocks in pairs(module.usedBlocks) do
            for _, block in pairs(blocks) do
                if not MuteBlock(block) then return false end
            end
        end
    end
    return true
end

local function OnModuleAdded(root, module)
    if Native.muting and Native.root == root and module then
        Native.pendingModules[module] = true
        P:RequestNativeTrackerCheck()
    end
end

function Native:Release()
    self.muting = nil
    self.pendingQuestTimer = nil
    self.pendingSpells, self.pendingAffixes = nil, nil
    wipe(self.pendingModules)
    wipe(self.bonusBlocks)
    local root = self.root
    if not root then return true end
    local restore = self.restoreAlpha
    if restore ~= nil and not IsForbidden(root) then
        local live = ReadAlpha(root)
        if live ~= nil and (live ~= 0 or restore == 0 or SetAlpha(root, restore)) then
            self.restoreAlpha = nil
        end
    end
    for frame, mode in pairs(self.mouse) do
        if RestoreMouse(frame, mode) then self.mouse[frame] = nil end
    end
    if self.restoreAlpha ~= nil or next(self.mouse) then return false end
    self.root = nil
    return true
end

function Native:IsRetryBlocked()
    return self.failedRoot ~= nil and self.failedRoot == _G.ObjectiveTrackerFrame
end

function Native:AllowRetry()
    self.failedRoot = nil
end

function Native:Acquire(checkQuestTimer)
    local root = _G.ObjectiveTrackerFrame
    if self:IsRetryBlocked() then return false end
    if root and self.root == root and self.muting then
        if IsForbidden(root) then return FailMute() end
        if checkQuestTimer or self.pendingQuestTimer then
            self.pendingQuestTimer = nil
            if not MuteQuestTimer(root) then return FailMute() end
        end
        for module in pairs(self.pendingModules) do
            self.pendingModules[module] = nil
            if module.parentContainer == root then
                if not MuteModule(module) then return FailMute() end
            end
        end
        -- Run after the native layout has finished using its widget pools.
        local spells, affixes = self.pendingSpells, self.pendingAffixes
        self.pendingSpells, self.pendingAffixes = nil, nil
        local scenario = _G.ScenarioObjectiveTracker
        if scenario and OwnsModule(scenario)
            and ((spells == scenario and not MuteScenarioSpells(spells))
                or (affixes and affixes == scenario.ChallengeModeBlock and not MuteAffixes(affixes))) then
            return FailMute()
        end
        return true
    end
    if not self:Release() or not root or InCombat() then return false end
    if IsForbidden(root) then
        self.root = root
        return FailMute()
    end
    local modules = root.modules
    if type(modules) ~= "table" then return false end

    self.root = root
    self:AllowRetry()
    local alpha = ReadAlpha(root)
    if alpha == nil or not (Hook(root, "SetAlpha", OnAlpha)
        and Hook(root, "AddModule", OnModuleAdded)) then return FailMute() end
    for _, module in ipairs(modules) do
        if not MuteModule(module) then return FailMute() end
    end
    local header = root.HeaderMenu or root.Header
    if not (MuteQuestTimer(root) and MuteMouse(root) and MuteMouse(header and header.MinimizeButton)
        and MuteMouse(header and header.FilterButton)) then
        return FailMute()
    end
    self.restoreAlpha = alpha
    if alpha ~= 0 and not SetAlpha(root, 0) then return FailMute() end
    self.muting = true
    return true
end
