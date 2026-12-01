local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local Extras = {}
P.ScenarioExtras = Extras

local Security = YUI.API and YUI.API.Security
local isSecret = Security and Security.IsSecretValue or _G.issecretvalue
local canAccessTable = Security and Security.CanAccessTable or _G.canaccesstable

local function Public(value)
    if not isSecret or not isSecret(value) then return value end
end

local function Table(value)
    if type(Public(value)) == "table" and (not canAccessTable or canAccessTable(value) ~= false) then return value end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return Public(a), Public(b), Public(c), Public(d) end
end

local function Text(value)
    value = Public(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function Number(value)
    value = Public(value)
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

local function Integer(value)
    value = Number(value)
    if value and value == math.floor(value) then return value end
end

local function ID(value)
    value = Integer(value)
    if value and value > 0 then return value end
end

local function Boolean(value)
    value = Public(value)
    if type(value) == "boolean" then return value end
end

local function FindWorldTimer(timerType, ok, ...)
    if not ok then return end
    for index = 1, select("#", ...) do
        local id = Integer((select(index, ...)))
        if id then
            local _, elapsed, kind = Read(_G.GetWorldElapsedTime, id)
            if kind == timerType then return id, Number(elapsed) end
        end
    end
end

local function ReadAffixes(challenge, ids)
    if not Table(ids) then return end
    local affixes = {}
    for _, rawID in ipairs(ids) do
        local id = ID(rawID)
        if id then
            local name, description, icon = Read(challenge.GetAffixInfo, id)
            name, icon = Text(name), ID(icon)
            if name or icon then
                affixes[#affixes + 1] = { id = id, name = name, description = Text(description), icon = icon }
            end
        end
    end
    if #affixes > 0 then return affixes end
end

local function ReadTimer(scenarioAPI, scenarioType, now, score)
    local types = _G.Enum and _G.Enum.WorldElapsedTimerTypes
    local listTimers = _G.GetWorldElapsedTimers
    if not types or type(listTimers) ~= "function" then return end
    local kind, timerType
    if scenarioType and scenarioType == _G.LE_SCENARIO_TYPE_CHALLENGE_MODE then
        kind, timerType = "challenge", types.ChallengeMode
    elseif scenarioType and scenarioType == _G.LE_SCENARIO_TYPE_PROVING_GROUNDS then
        kind, timerType = "proving", types.ProvingGround
    end
    if not timerType then return end
    local id, elapsed = FindWorldTimer(timerType, pcall(listTimers))
    if not id then return end

    local timer = { id = id, kind = kind }
    if kind == "challenge" then
        local challenge = _G.C_ChallengeMode
        if not challenge then return end
        local mapID = ID(Read(challenge.GetActiveChallengeMapID))
        if not mapID then return end
        local _, _, duration = Read(challenge.GetMapUIInfo, mapID)
        local level, affixIDs, charged = Read(challenge.GetActiveKeystoneInfo)
        local deaths, timeLost = Read(challenge.GetDeathCount)
        timer.mapID, timer.duration, timer.level = mapID, Number(duration), Integer(level)
        timer.affixes = ReadAffixes(challenge, affixIDs)
        timer.deathCount, timer.timeLost = Integer(deaths), Number(timeLost)
        if type(charged) == "boolean" then timer.depleted = not charged end
    else
        local difficulty, wave, totalWaves, duration = Read(scenarioAPI.GetProvingGroundsInfo)
        timer.difficulty, timer.wave, timer.totalWaves = ID(difficulty), Integer(wave), ID(totalWaves)
        timer.duration, timer.score = Number(duration), Integer(score)
        if not timer.duration or timer.duration == 0 then return end
    end
    if now and elapsed and timer.duration and timer.duration > 0 then
        -- The world timer already accounts for the challenge's own clock rules.
        timer.expiresAt = now + (timer.duration - elapsed)
    end
    return timer
end

local function ReadBonusCriterion(api, stepID, index, now)
    local info = Table(Read(api.GetCriteriaInfoByStep, stepID, index))
    if not info then return end
    local finished = Boolean(info.completed)
    local text = Text(info.description)
    if not text then return nil, finished end

    local failed = Boolean(info.failed)
    local objective = { text = text, finished = finished, failed = failed }
    local weighted, formatted = Boolean(info.isWeightedProgress), Boolean(info.isFormatted)
    if weighted == true then
        local quantity = Number(info.quantity)
        if finished then
            objective.percent = 100
        elseif quantity and quantity <= 100 then
            objective.percent = quantity
        end
    elseif weighted == false and formatted == false then
        objective.quantity, objective.total = Integer(info.quantity), Integer(info.totalQuantity)
    end
    if now and finished == false and failed == false then
        local duration, elapsed = Number(info.duration), Number(info.elapsed)
        if duration and duration > 0 and elapsed then objective.expiresAt = now + (duration - elapsed) end
    end
    return objective, finished
end

local function ReadBonusSteps(scenarioAPI, api, now)
    local ids = Table(Read(scenarioAPI.GetBonusSteps))
    if not ids or #ids == 0 then return end
    local steps, byID = {}, {}
    for _, rawID in ipairs(ids) do
        local id = ID(rawID)
        if id and not byID[id] then
            local info = Table(Read(api.GetScenarioStepInfo, id))
            if info then
                local count = Integer(info.numCriteria)
                local title = Text(info.title) or Text(info.description)
                local visible = Boolean(info.shouldShowBonusObjective) == true
                local step = { id = id, title = title, failed = Boolean(info.stepFailed), objectives = {} }
                byID[id] = step
                if count then
                    step.complete = count > 0
                    for index = 1, count do
                        local objective, finished = ReadBonusCriterion(api, id, index, now)
                        if finished ~= true then step.complete = false end
                        if objective then step.objectives[#step.objectives + 1] = objective end
                    end
                end
                step.visible = visible and (title ~= nil or #step.objectives > 0)
                if step.visible then steps[#steps + 1] = step end
            end
        end
    end

    -- The first ID supersedes the second after the second is completed.
    if #steps == 0 then return end
    local superseded = Table(Read(scenarioAPI.GetSupersededObjectives))
    if superseded then
        local hidden
        for _, rawPair in ipairs(superseded) do
            local pair = Table(rawPair)
            if pair then
                local replacement, previous = ID(pair[1]), ID(pair[2])
                if replacement and previous and byID[previous] and not byID[previous].complete then
                    hidden = hidden or {}
                    hidden[replacement] = true
                elseif replacement and previous and byID[previous] and byID[replacement] and byID[replacement].visible then
                    hidden = hidden or {}
                    hidden[previous] = true
                end
            end
        end
        if hidden then
            for index = #steps, 1, -1 do
                if hidden[steps[index].id] then table.remove(steps, index) end
            end
        end
    end
    if #steps > 0 then return steps end
end

local function ReadStepSpells(info)
    if not Table(info) then return end
    local spells = {}
    for _, rawSpell in ipairs(info) do
        local spell = Table(rawSpell)
        if spell then
            local id, name, icon = ID(spell.spellID), Text(spell.name), ID(spell.icon)
            if name or icon then spells[#spells + 1] = { id = id, name = name, icon = icon } end
        end
    end
    if #spells > 0 then return spells end
end

local function ReadTraits(api)
    if Read(api.IsTieredEntranceScenario) ~= true then return end
    local ids = Table(Read(api.GetTieredEntranceActiveSpells))
    if not ids then return end
    local spell = YUI.API and YUI.API.Spell
    if not spell then return end
    local traits = {}
    for _, rawID in ipairs(ids) do
        local id = ID(rawID)
        if id then
            local name, icon = Text(Read(spell.GetName, id)), ID(Read(spell.GetTexture, id))
            if name or icon then traits[#traits + 1] = { id = id, name = name, icon = icon } end
        end
    end
    if #traits > 0 then return traits end
end

function Extras:Read(scenario, now)
    -- Consume the current step data already read by Data before it rechecks the stage.
    local stepSpells, score = scenario.stepSpells, scenario.provingScore
    scenario.stepSpells, scenario.provingScore = nil, nil
    local scenarioAPI, api = _G.C_Scenario, _G.C_ScenarioInfo
    if not scenarioAPI or not api then return scenario end
    now = Number(now)
    scenario.type = Integer(scenario.type)
    scenario.timer = not scenario.complete and ReadTimer(scenarioAPI, scenario.type, now, score) or nil
    scenario.bonusSteps = ReadBonusSteps(scenarioAPI, api, now)
    scenario.spells = not scenario.complete and ReadStepSpells(stepSpells) or nil
    scenario.traits = ReadTraits(api)
    return scenario
end
