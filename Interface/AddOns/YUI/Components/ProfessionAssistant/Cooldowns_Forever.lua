local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

local API, Event = YUI.API.ProfessionAssistant, YUI.Event
local Item, Spell, Security = YUI.API.Item, YUI.API.Spell, YUI.API.Security
local L = YUI.Locale:Get("ProfessionAssistant")
local PRODUCT = YUI:GetAddonProductId(ADDON_NAME, "suite") or "suite"
local Cooldowns = {}
YUI.ProfessionAssistantCooldowns = Cooldowns

local CHANGE_EVENT = "YUI_PROFESSION_COOLDOWNS_CHANGED"
local REST_INTERVAL = 3600
local MAX_WAKE_DELAY = 24 * 3600
local ALCHEMY, TAILORING, LEATHERWORKING = 171, 197, 165
local SALT_ITEM, SALT_SPELL, TRANSMUTE_CATEGORY = 15846, 19566, 310
-- These recipes had positive margins after the faction auction cut in the
-- 2026-12-28 CN PvE/PvP faction snapshot and the seven-day reference prices.
local DEFAULT_TRANSMUTES = {
    [17187] = true, [1317279] = true, [17561] = true, [17563] = true,
    [17566] = true, [11479] = true, [11480] = true,
}
-- Forever 1.60.1.71619: allow the full reset window for each group.
-- All category 310 recipes can report the longest shared cooldown.
local GROUPS = {
    {id = 18560, limit = 96 * 3600, skillLine = TAILORING, entries = {
        {id = 18560, nameKey = "cooldowns.mooncloth", reagents = {{14256, 2}}, requirement = "cooldowns.moonwell"},
    }},
    -- Keep the original Arcanite journal key for the shared category.
    {id = 17187, limit = 48 * 3600, skillLine = ALCHEMY, nameKey = "cooldowns.alchemyGroup", entries = {
        {id = 17187, nameKey = "cooldowns.arcanite", reagents = {{12359}, {12363}}},
        {id = 1317279, nameKey = "cooldowns.legionStone", reagents = {{251291}, {248819}}},
        {id = 17559, nameKey = "cooldowns.airToFire", reagents = {{7082}}},
        {id = 17560, nameKey = "cooldowns.fireToEarth", reagents = {{7078}}},
        {id = 17561, nameKey = "cooldowns.earthToWater", reagents = {{7076}}},
        {id = 17562, nameKey = "cooldowns.waterToAir", reagents = {{7080}}},
        {id = 17563, nameKey = "cooldowns.undeathToWater", reagents = {{12808}}},
        {id = 17564, nameKey = "cooldowns.waterToUndeath", reagents = {{7080}}},
        {id = 17565, nameKey = "cooldowns.lifeToEarth", reagents = {{12803}}},
        {id = 17566, nameKey = "cooldowns.earthToLife", reagents = {{7076}}},
        {id = 22430, nameKey = "cooldowns.onyxiaScale", reagents = {{15410}}},
    }},
    {id = 11479, limit = 3600 + 2, skillLine = ALCHEMY, entries = {
        {id = 11479, nameKey = "cooldowns.ironToGold", reagents = {{3575}}},
    }},
    {id = 11480, limit = 3600 + 2, skillLine = ALCHEMY, entries = {
        {id = 11480, nameKey = "cooldowns.mithrilToTruesilver", reagents = {{3860}}},
    }},
    {id = SALT_SPELL, limit = 72 * 3600, skillLine = LEATHERWORKING, itemID = SALT_ITEM, entries = {
        {id = SALT_SPELL, nameKey = "cooldowns.saltShaker", reagents = {{8150}}},
    }},
    {id = 1225469, limit = 24 * 3600, entries = {{id = 1225469, nameKey = "cooldowns.research"}}},
}
local owner, tracked, preferenceEntries = {}, {}, {}
local preferences
local saltEligible, saltOwned
local active, enteredWorld, handledWorldEvent, resting, restVisit, deferred
local refreshTimer, wakeTimer, wakeAt
local readyCount, refreshCount, noticeCount, listeners = 0, 0, 0, 0
local ledger

for _, group in ipairs(GROUPS) do
    group.enabledEntries = {}
    for _, entry in ipairs(group.entries) do
        tracked[entry.id] = true
        entry.preferenceKey = tostring(entry.id)
        entry.defaultSelected = group.skillLine ~= ALCHEMY or DEFAULT_TRANSMUTES[entry.id] == true
        preferenceEntries[#preferenceEntries + 1] = entry
    end
end
-- The ten-minute Elemental Fire conversion can also start the shared cooldown.
tracked[25146] = true

local function Cancel(timer)
    if timer then timer:Cancel() end
end

local function GetLedger(readOnly)
    if ledger then return ledger end
    local global = YUI.DB:GetGlobal(PRODUCT)
    local guid = Security.SafeString(YUI.API.Unit.UnitGUID("player"))
    if not global or not guid then return nil end
    if readOnly then
        local saved = global.ProfessionCooldowns
        if type(saved) == "table" and type(saved[guid]) == "table" then return saved[guid] end
        return nil
    end
    if type(global.ProfessionCooldowns) ~= "table" then global.ProfessionCooldowns = {} end
    local saved = global.ProfessionCooldowns
    if type(saved[guid]) ~= "table" then saved[guid] = {} end
    ledger = saved[guid]
    return ledger
end

local function Name(entry)
    return Spell.GetName(entry.id) or L[entry.nameKey]
end

local function GroupName(group)
    return group.nameKey and L[group.nameKey] or Name(group.entries[1])
end

local function RemainingText(seconds)
    local minutes = math.max(1, math.ceil(seconds / 60))
    if minutes >= 1440 then return L["cooldowns.days"]:format(math.floor(minutes / 1440), math.floor(minutes % 1440 / 60)) end
    if minutes >= 60 then return L["cooldowns.hours"]:format(math.floor(minutes / 60), minutes % 60) end
    return L["cooldowns.minutes"]:format(minutes)
end

local function Details(entry)
    local details, missingCount = {}, 0
    if entry.reagents then
        for _, reagent in ipairs(entry.reagents) do
            local id, required = reagent[1], reagent[2] or 1
            local count = Security.SafeNumber(Item.GetCount(id, false, false, false, false))
            if count and count < required then
                missingCount = missingCount + 1
                local name = Item.GetName(id)
                details[#details + 1] = name and L["cooldowns.missing"]:format(required - count, name)
                    or L["cooldowns.materialShort"]
            elseif count == nil then
                details[#details + 1] = L["cooldowns.materialUnknown"]
                break
            end
        end
    end
    if entry.requirement then details[#details + 1] = L[entry.requirement] end
    return details, missingCount
end

local function GroupDetails(group)
    if #group.enabledEntries ~= 1 then return {L["cooldowns.recipeCount"]:format(#group.enabledEntries)}, 0 end
    local entry = group.enabledEntries[1]
    local details, missingCount = Details(entry)
    table.insert(details, 1, Name(entry))
    return details, missingCount
end

local function Announce(groups)
    local messages = {}
    for _, group in ipairs(groups) do
        local details = group.nameKey and GroupDetails(group) or Details(group.enabledEntries[1])
        messages[#messages + 1] = (#details > 0 and L["cooldowns.noticeDetail"] or L["cooldowns.noticeReady"])
            :format(GroupName(group), table.concat(details, L["cooldowns.detailSeparator"]))
    end
    YUI:Print(L["cooldowns.notice"]:format(table.concat(messages, L["cooldowns.entrySeparator"])))
    if PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE or 878) end
    noticeCount = noticeCount + 1
end

local function ReadProfessionRanks()
    local profession = YUI.API.Profession
    local lines = {}
    for _, index in pairs({profession.GetProfessions()}) do
        local skillLine, _, rank = profession.GetProfessionInfo(index)
        skillLine = Security.SafeNumber(skillLine)
        if skillLine then lines[skillLine] = Security.SafeNumber(rank) or 0 end
    end
    return lines
end

local function ReadSaltShakerOwnership()
    local count = Security.SafeNumber(Item.GetCount(SALT_ITEM, false, false, false, false))
    if count ~= nil then return count > 0 end
end

local Refresh
local function SetWakeTime(nextAt)
    if wakeTimer and nextAt and math.abs(wakeAt - nextAt) < 1 then return end
    Cancel(wakeTimer)
    wakeTimer, wakeAt = nil, nextAt
    if nextAt then
        local delay = math.min(MAX_WAKE_DELAY, math.max(.25, nextAt - GetTime() + .15))
        wakeTimer = C_Timer.NewTimer(delay, function()
            wakeTimer, wakeAt = nil, nil
            Cancel(refreshTimer)
            refreshTimer = nil
            Refresh()
        end)
    end
end

local function ReadLearned(group, entry, ranks, ownRecipe, knownRecipes, hasShaker)
    if group.itemID then return hasShaker end
    if not group.skillLine then
        local learned = API.IsResearchLearned()
        if learned ~= nil then return learned end
        if Spell.IsKnownOrInSpellBook(entry.id) then return true end
        return nil
    end
    if ranks[group.skillLine] == nil then return false end
    local learned = API.IsCooldownRecipeLearned(entry.id, ownRecipe)
    if learned ~= nil then return learned end
    return knownRecipes and knownRecipes[entry.id]
end

local function PreferenceSelected(overrides, entry)
    if type(overrides) == "table" then
        local selected = overrides[entry.preferenceKey]
        if type(selected) == "boolean" then return selected end
    end
    return entry.defaultSelected
end

local function UpdateEnabledEntries(group, ranks, ownRecipe, knownRecipes)
    local enabled, count, changed, pendingKnowledge = group.enabledEntries, 0, false, false
    for _, entry in ipairs(group.entries) do
        entry.learned = ReadLearned(group, entry, ranks, ownRecipe, knownRecipes, saltOwned)
        if group.skillLine and not group.itemID and entry.learned ~= nil then
            local known = entry.learned or nil
            if knownRecipes[entry.id] ~= known then knownRecipes[entry.id] = known end
        end
        if PreferenceSelected(preferences, entry) then
            if entry.learned then
                count = count + 1
                if enabled[count] ~= entry then enabled[count], changed = entry, true end
            elseif entry.learned == nil then
                pendingKnowledge = true
            end
        end
    end
    for index = #enabled, count + 1, -1 do enabled[index], changed = nil, true end
    if count == 0 and not pendingKnowledge then group.login = nil end
    return changed
end

local function ReadGroupCooldown(group, ownRecipe, now)
    if group.itemID then return API.ReadSaltShakerCooldown(group.itemID, now, group.limit) end
    local longest, recipeOnly, recipeRead
    for _, entry in ipairs(group.entries) do
        if entry.learned then
            -- Muted recipes can still put their shared category on cooldown.
            local remaining, fromRecipeOnly, confirmedRecipe = API.ReadProfessionCooldown(entry.id, ownRecipe, now, group.limit)
            recipeRead = recipeRead or confirmedRecipe
            if remaining ~= nil then
                if longest == nil or remaining > longest then
                    longest, recipeOnly = remaining, fromRecipeOnly
                elseif remaining == longest and not fromRecipeOnly then
                    recipeOnly = false
                end
            end
        end
    end
    return longest, recipeOnly, recipeRead
end

local function RefreshGroup(group, saved, ownRecipe, now, serverNow)
    if #group.enabledEntries == 0 then
        saved.ends, saved.recipeOnly = nil, nil
        return nil, nil
    end

    local remaining, recipeOnly, recipeRead = ReadGroupCooldown(group, ownRecipe, now)
    local oldEnd = Security.SafeNumber(saved.ends)
    -- Repair legacy journal entries before either fallback can reuse them.
    if oldEnd and not (oldEnd > 0 and oldEnd <= serverNow + group.limit) then
        local corrected = API.RecoverWrappedRemaining(oldEnd - serverNow, group.limit)
        oldEnd = corrected and serverNow + corrected
        saved.ends = oldEnd
        if not oldEnd then saved.recipeOnly = nil end
    end
    if remaining == 0 and not recipeRead and saved.recipeOnly and oldEnd and oldEnd > serverNow then
        -- A context-only recipe reading previously confirmed this cooldown.
        remaining = oldEnd - serverNow
    elseif remaining and remaining > 0 then
        saved.recipeOnly = recipeOnly or nil
    end
    if remaining == nil then
        if oldEnd and oldEnd > serverNow then return "cooling", now + oldEnd - serverNow end
        return "unknown", nil
    end
    if remaining > 0 then
        saved.ends, group.login = serverNow + remaining, nil
        return "cooling", now + remaining
    end
    saved.recipeOnly = nil
    return "ready", nil
end

Refresh = function()
    if not active or not enteredWorld then return end
    local store = GetLedger()
    if not store then return end
    local now, serverNow = GetTime(), YUI.API.System.GetServerTime()
    if not serverNow then return end
    local combat = API.InCombat()
    local ranks, context = ReadProfessionRanks(), API.GetPlayerRecipeContext()
    if type(store.knownRecipes) ~= "table" then store.knownRecipes = {} end
    saltEligible = (ranks[LEATHERWORKING] or 0) >= 250
    local ownsShaker = saltEligible and ReadSaltShakerOwnership()
    if ownsShaker ~= nil then saltOwned = ownsShaker end
    local due, nextAt, count, changed = {}, nil, 0, false
    refreshCount = refreshCount + 1
    deferred = false

    for _, group in ipairs(GROUPS) do
        local saved = store[group.id]
        if type(saved) ~= "table" then saved = {}; store[group.id] = saved end
        local ownRecipe = not group.itemID and group.skillLine and context == group.skillLine
        if UpdateEnabledEntries(group, ranks, ownRecipe, store.knownRecipes) then changed = true end
        local status, deadline = RefreshGroup(group, saved, ownRecipe, now, serverNow)
        if group.status ~= status or (deadline and math.abs(deadline - (group.deadline or 0)) >= 1) then
            changed = true
        end
        group.status, group.deadline = status, deadline
        if deadline and (not nextAt or deadline < nextAt) then nextAt = deadline end
        if status == "ready" then
            count = count + 1
            local last = Security.SafeNumber(saved.last)
            local restDue = restVisit and (not last or serverNow - last >= REST_INTERVAL)
            if group.login or saved.ends or restDue then
                if combat then
                    deferred = deferred or group.login == true or saved.ends ~= nil
                else
                    saved.last, saved.ends, group.login = serverNow, nil, nil
                    due[#due + 1] = group
                end
            end
        elseif combat and status == "unknown" then
            deferred = true
        end
    end
    restVisit = nil
    readyCount = count
    SetWakeTime(nextAt)
    if changed then Event:Emit(CHANGE_EVENT) end
    if #due > 0 then Announce(due) end
end

local function Schedule(delay)
    if not active or not enteredWorld or refreshTimer then return end
    refreshTimer = C_Timer.NewTimer(delay or .2, function()
        refreshTimer = nil
        Refresh()
    end)
end

local function OnEvent(event, first, second, third, _, itemID)
    if event == "PLAYER_ENTERING_WORLD" then
        if not handledWorldEvent then
            resting = API.IsResting()
            if first == true and not second then
                for _, group in ipairs(GROUPS) do group.login = true end
            end
        else
            local here = API.IsResting()
            restVisit = here and (restVisit or not resting)
            resting = here
        end
        handledWorldEvent, enteredWorld = true, true
        Schedule(first == true and 1 or nil)
        return
    elseif not enteredWorld then
        return
    elseif event == "PLAYER_UPDATE_RESTING" then
        local here = API.IsResting()
        local enteredRest = here and not resting
        resting = here
        if not here then restVisit = nil end
        if not enteredRest then return end
        restVisit = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        if not deferred then return end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        if not (tracked[Security.SafeNumber(first)] or tracked[Security.SafeNumber(second)]
            or Security.SafeNumber(third) == TRANSMUTE_CATEGORY or Security.SafeNumber(itemID) == SALT_ITEM) then return end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not tracked[Security.SafeNumber(third)] then return end
    elseif event == "TRAIT_CONFIG_UPDATED" then
        local config = Security.SafeNumber(first)
        if config and config ~= API.GetResearchConfigID() then return end
    elseif event == "TRADE_SKILL_LIST_UPDATE" then
        if refreshTimer then return end
        local context = API.GetPlayerRecipeContext()
        if context ~= ALCHEMY and context ~= TAILORING then return end
    elseif event == "BAG_UPDATE_DELAYED" then
        if not saltEligible or refreshTimer then return end
        local ownsShaker = ReadSaltShakerOwnership()
        if ownsShaker == nil or ownsShaker == saltOwned then return end
    end
    Schedule()
end

function Cooldowns:SetEnabled(enabled)
    if active == enabled then return end
    active = enabled
    if enabled then
        for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING", "PLAYER_REGEN_ENABLED",
            "SKILL_LINES_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "TRAIT_CONFIG_UPDATED",
            "TRADE_SKILL_LIST_UPDATE", "SPELL_UPDATE_COOLDOWN", "UNIT_SPELLCAST_SUCCEEDED", "BAG_UPDATE_DELAYED"}) do
            Event:On(event, OnEvent, owner, event == "UNIT_SPELLCAST_SUCCEEDED" and {unit = "player"} or nil)
            listeners = listeners + 1
        end
        if YUI.Lifecycle:IsReady("YUI_WORLD_READY") then
            enteredWorld, resting = true, API.IsResting()
            Schedule()
        end
    else
        Event:OffOwner(owner)
        Cancel(refreshTimer)
        SetWakeTime(nil)
        refreshTimer, enteredWorld, resting, restVisit, deferred, ledger = nil, nil, nil, nil, nil, nil
        saltEligible, saltOwned = nil, nil
        for _, group in ipairs(GROUPS) do
            group.status, group.deadline, group.login = nil, nil, nil
            for index = #group.enabledEntries, 1, -1 do group.enabledEntries[index] = nil end
            for _, entry in ipairs(group.entries) do entry.learned = nil end
        end
        readyCount, listeners = 0, 0
        Event:Emit(CHANGE_EVENT)
    end
end

function Cooldowns:SetPreferences(value)
    preferences = type(value) == "table" and value or nil
    Schedule()
end

function Cooldowns:GetPreferenceGroups()
    local current, other = {}, {}
    local ranks, context = ReadProfessionRanks(), API.GetPlayerRecipeContext()
    local saved = GetLedger(true)
    local knownRecipes = saved and type(saved.knownRecipes) == "table" and saved.knownRecipes
    local hasShaker = false
    if (ranks[LEATHERWORKING] or 0) >= 250 then
        hasShaker = ReadSaltShakerOwnership()
        if hasShaker == nil then hasShaker = saltOwned end
    end
    for _, group in ipairs(GROUPS) do
        local ownRecipe = not group.itemID and group.skillLine and context == group.skillLine
        for _, entry in ipairs(group.entries) do
            local learned = ReadLearned(group, entry, ranks, ownRecipe, knownRecipes, hasShaker)
            local choices = learned and current or other
            choices[#choices + 1] = {
                key = entry.preferenceKey, name = Name(entry),
                icon = group.itemID and Item.GetIcon(group.itemID) or Spell.GetTexture(entry.id),
            }
        end
    end
    local groups = {}
    if #current > 0 then groups[#groups + 1] = {key = "current", label = L["cooldowns.currentChoices"], specs = current} end
    if #other > 0 then groups[#groups + 1] = {key = "other", label = L["cooldowns.otherChoices"], specs = other} end
    return groups
end

function Cooldowns:GetPreferenceSelection(overrides)
    local selected = {}
    for _, entry in ipairs(preferenceEntries) do
        if PreferenceSelected(overrides, entry) then selected[entry.preferenceKey] = true end
    end
    return selected
end

function Cooldowns:ApplyPreferenceSelection(overrides, selection)
    if type(overrides) ~= "table" then overrides = {} end
    if type(selection) ~= "table" then return overrides end
    for _, entry in ipairs(preferenceEntries) do
        local key = entry.preferenceKey
        local selected = selection[key] == true
        if selected ~= PreferenceSelected(overrides, entry) then overrides[key] = selected end
    end
    return overrides
end

function Cooldowns:GetCount()
    return readyCount
end

local function BuildRow(group, entry)
    local ready = group.status == "ready"
    local time = group.deadline and RemainingText(group.deadline - GetTime())
    local status = time and L["cooldowns.remaining"]:format(time)
        or L[ready and "cooldowns.ready" or "cooldowns.unknown"]
    local row = {kind = "cooldown", ready = ready, state = group.status, status = status, rText = time or status}
    if not entry then
        row.id, row.key, row.groupID = group.id, "cooldownGroup:" .. group.id, group.id
        row.text, row.icon = GroupName(group), Spell.GetTexture(group.enabledEntries[1].id)
        row.details, row.missingCount = GroupDetails(group)
        row.missingOffset, row.hint = 1, L["cooldowns.openChoices"]
        if ready and row.missingCount > 0 then row.condition = L["cooldowns.missingShort"] end
        return row
    end

    row.id, row.key = entry.id, "cooldown:" .. entry.id
    row.text, row.icon = Name(entry), group.itemID and Item.GetIcon(group.itemID) or Spell.GetTexture(entry.id)
    row.details, row.missingCount = Details(entry)
    if ready then
        row.condition = row.missingCount > 0 and L["cooldowns.missingShort"]
            or (entry.requirement and L[entry.requirement])
    end
    if group.itemID then
        if ready then row.action, row.hint = {kind = "item", item = "item:" .. group.itemID}, L["cooldowns.useSaltShaker"] end
    elseif group.skillLine then
        row.action = API.GetCooldownRecipeAction(entry.id, group.skillLine)
        if row.action then row.hint = L["cooldowns.openRecipe"] end
    elseif ready then
        row.action, row.hint = {kind = "spell", spellID = entry.id}, L["cooldowns.useResearch"]
    end
    row.disabled = not row.action
    return row
end

function Cooldowns:GetGroupRows(groupID)
    for _, group in ipairs(GROUPS) do
        if group.id == groupID and group.nameKey and group.status then
            local rows = {}
            for _, entry in ipairs(group.enabledEntries) do rows[#rows + 1] = BuildRow(group, entry) end
            return rows, GroupName(group)
        end
    end
end

function Cooldowns:GetRows()
    local rows = {}
    for _, group in ipairs(GROUPS) do
        if group.status then
            if group.nameKey then rows[#rows + 1] = BuildRow(group)
            else rows[#rows + 1] = BuildRow(group, group.enabledEntries[1]) end
        end
    end
    table.sort(rows, function(a, b)
        if a.ready ~= b.ready then return a.ready end
        return a.id < b.id
    end)
    return rows
end

function Cooldowns:GetStats()
    return {listeners = listeners, timers = (refreshTimer and 1 or 0) + (wakeTimer and 1 or 0),
        refreshes = refreshCount, notices = noticeCount, ready = readyCount}
end
