local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.rankUpgrade == true) then return end

local Upgrade = { active = false, pending = false, passes = 0, replacements = 0 }
YAB.RankUpgrade = Upgrade
local LEARN_BATCH_DELAY = 0.15
local TALENT_QUIET_PERIOD = 1
local MAX_CONFIRMATION_ROWS = 5

local function Enabled()
    local db = YAB:GetDB()
    return db and db.enabled == true and db.interaction.autoRankUpgrade ~= false
        and YAB.BarManager and YAB.BarManager.runtimeActive == true
end

local function BuildFamilies(entries)
    local lines, families, bySpell = {}, {}, {}
    for _, entry in ipairs(entries) do
        local line = lines[entry.skillLineIndex]
        if not line then line = {}; lines[entry.skillLineIndex] = line end
        local family = line[entry.name]
        if not family then
            family = { entries = {} }
            line[entry.name] = family
            families[#families + 1] = family
        end
        family.entries[#family.entries + 1] = entry
        if bySpell[entry.spellID] then
            family.invalid = true
            bySpell[entry.spellID].family.invalid = true
        end
        entry.family = family
        bySpell[entry.spellID] = entry
        if entry.lowRank then
            family.hasLowRank = true
        elseif entry.rank then
            if family.highest then family.invalid = true end
            family.highest = entry
        end
    end
    for _, family in ipairs(families) do
        local highest = family.highest
        if family.hasLowRank and not highest and not family.invalid then return nil, "not-ready" end
        for _, entry in ipairs(family.entries) do
            if not entry.rank or (entry ~= highest and (not entry.lowRank
                or not highest or entry.rank >= highest.rank)) then family.invalid = true end
        end
    end
    return families, bySpell
end

local function PrintReplacements(reports)
    if #reports == 0 then return end
    local locale = YUI.Locale:Get("YActionBar")
    local details = {}
    for _, report in ipairs(reports) do
        details[#details + 1] = string.format(locale["rank_upgrade.detail"],
            report.name, report.oldRank, report.newRank)
    end
    YUI:Print(string.format(locale["rank_upgrade.success"], table.concat(details, locale["rank_upgrade.separator"])))
end

local function ReadFamilies()
    local entries, reason = YUI.API.Spell.ReadRankedPlayerSpellBook()
    if not entries then return nil, reason end
    return BuildFamilies(entries)
end

local function CollectCandidates(families, bySpell, learnedFamilies)
    local slots, counts = YUI.API.ActionBar:ReadPlayerSpellSlots()
    if not slots then return nil, counts end
    -- Ascending slots break ties. Each family keeps only its highest placed rank.
    for _, record in ipairs(slots) do
        local entry = bySpell[record.spellID]
        local family = entry and entry.family
        if family and not family.invalid and family.highest and entry.lowRank
            and (not learnedFamilies or learnedFamilies[family])
            and not counts[family.highest.spellID] then
            if not family.candidate or entry.rank > family.candidate.entry.rank then
                family.candidate = { slot = record.slot, entry = entry, highest = family.highest }
            end
        end
    end
    local candidates = {}
    for _, family in ipairs(families) do
        if family.candidate then candidates[#candidates + 1] = family.candidate end
    end
    return candidates
end

function Upgrade:ApplyCandidates(candidates, approvedSlots)
    self.passes = self.passes + 1
    local action, reports = YUI.API.ActionBar, {}
    for _, candidate in ipairs(candidates) do
        local highest = candidate.highest
        local approved = approvedSlots and approvedSlots[candidate.slot]
        if not approvedSlots or (approved and approved.entry.spellID == candidate.entry.spellID
            and approved.highest.spellID == highest.spellID) then
            if not Enabled() or YAB.Adapter:InCombat() or not action:IsCursorEmpty() then break end
            local ok = action:ReplaceSpellSlot(candidate.slot, candidate.entry.spellID, highest.spellID)
            if ok then
                self.replacements = self.replacements + 1
                reports[#reports + 1] = { name = highest.name,
                    oldRank = candidate.entry.rank, newRank = highest.rank }
                local buttons = YAB.BarManager.slotButtons[candidate.slot]
                for _, button in ipairs(buttons or {}) do
                    YAB.Visuals:FlashRankUpgrade(button, highest.spellID)
                end
            end
        end
    end
    PrintReplacements(reports)
end

local function ReadTalentGroup()
    local talent = YUI.API.Talent
    return talent and talent.GetActiveTalentGroup and talent.GetActiveTalentGroup()
end

local function FindNewHigherRanks(bySpell, previous, learned)
    local results
    for spellID in pairs(learned) do
        local entry = bySpell[spellID]
        local family = entry and entry.family
        if family and not family.invalid and family.highest == entry and not previous[spellID] then
            for _, rank in ipairs(family.entries) do
                if rank.lowRank and previous[rank.spellID] then
                    results = results or {}
                    results[family] = true
                    break
                end
            end
        end
    end
    return results
end

function Upgrade:RunPass(learned)
    local families, bySpell = ReadFamilies()
    if not families then return false, bySpell end

    local previous = self.knownSpells
    local learnedFamilies = previous and learned and FindNewHigherRanks(bySpell, previous, learned)
    local candidates, reason
    if learnedFamilies then
        candidates, reason = CollectCandidates(families, bySpell, learnedFamilies)
        if not candidates then return false, reason end
    end

    local knownSpells = {}
    for spellID in pairs(bySpell) do knownSpells[spellID] = true end
    self.knownSpells = knownSpells
    self.talentGroup = ReadTalentGroup()
    if candidates then self:ApplyCandidates(candidates) end
    return true
end

function Upgrade:PrepareConfirmation()
    if not self.active or not Enabled() or YAB.Adapter:InCombat() then return end
    local families, bySpell = ReadFamilies()
    if not families then return end
    local candidates = CollectCandidates(families, bySpell)
    if not candidates or #candidates == 0 then return end
    local approvedSlots, preview = {}, {}
    for index, candidate in ipairs(candidates) do
        approvedSlots[candidate.slot] = candidate
        if index <= MAX_CONFIRMATION_ROWS then
            preview[index] = {
                name = candidate.highest.name,
                oldRank = candidate.entry.rank,
                newRank = candidate.highest.rank,
            }
        end
    end
    local generation = self.spellBookGeneration
    local talentGroup = ReadTalentGroup()
    local function Apply()
        if not approvedSlots or generation ~= self.spellBookGeneration or not self.active or not Enabled()
            or YAB.Adapter:InCombat() or not YUI.API.ActionBar:IsCursorEmpty()
            or talentGroup ~= ReadTalentGroup() then return end
        local approved = approvedSlots
        approvedSlots = nil
        local currentFamilies, currentBySpell = ReadFamilies()
        if not currentFamilies then return end
        local currentCandidates = CollectCandidates(currentFamilies, currentBySpell)
        if currentCandidates then self:ApplyCandidates(currentCandidates, approved) end
    end
    return #candidates, Apply, preview
end

local function ClearWaitEvents()
    if not Upgrade.frame then return end
    for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED", "SPELL_TEXT_UPDATE", "SPELLS_CHANGED" }) do
        Upgrade.frame:UnregisterEvent(event)
    end
end

local function RunPending()
    Upgrade.timer = nil
    if not Upgrade.pending or not Enabled() then Upgrade:CancelPending(); return end
    if Upgrade.knownSpells and Upgrade.talentGroup ~= ReadTalentGroup() then
        Upgrade:ResetSpellBook(true, true)
        return
    end
    if Upgrade.talentQuietUntil and GetTime() < Upgrade.talentQuietUntil then
        Upgrade:Schedule()
        return
    end
    if Upgrade:WaitForSafeActions() then return end
    Upgrade.talentQuietUntil = nil
    ClearWaitEvents()
    Upgrade.pending = false
    local learned = Upgrade.learnedSpells
    Upgrade.learnedSpells = nil
    Upgrade.running = true
    local runOK, ok, reason = pcall(Upgrade.RunPass, Upgrade, learned)
    Upgrade.running = false
    if not runOK then
        Upgrade:CancelPending()
        if YUI.Debug then YUI:Debug("YActionBar rank upgrade failed") end
        return
    end
    if not ok and reason == "not-ready" then
        Upgrade.attempts = (Upgrade.attempts or 0) + 1
        if Upgrade.attempts < 3 then
            Upgrade.pending = true
            Upgrade.learnedSpells = learned
            Upgrade.frame:RegisterEvent("SPELL_TEXT_UPDATE")
            Upgrade.frame:RegisterEvent("SPELLS_CHANGED")
        end
    else
        Upgrade.attempts = 0
    end
    if Upgrade.pending and ok then Upgrade:Schedule() end
end

function Upgrade:WaitForSafeActions()
    if not self.learnedSpells then return false end
    if YAB.Adapter:InCombat() then self.frame:RegisterEvent("PLAYER_REGEN_ENABLED"); return true end
    if not YUI.API.ActionBar:IsCursorEmpty() then self.frame:RegisterEvent("CURSOR_CHANGED"); return true end
    return false
end

function Upgrade:Schedule()
    if not self.pending or self.timer or self.running then return end
    if self:WaitForSafeActions() then return end
    local delay = self.talentQuietUntil and self.talentQuietUntil - GetTime() or LEARN_BATCH_DELAY
    self.timer = C_Timer.NewTimer(delay > 0 and delay or LEARN_BATCH_DELAY, RunPending)
end

function Upgrade:OnLearnedSpell(spellID, isGuildPerk)
    if not Enabled() or self.waitingForWorld or YUI.API.Security.SafeBoolean(isGuildPerk) ~= false then return end
    spellID = YUI.API.Security.SafeNumber(spellID)
    if not spellID or spellID <= 0 or spellID % 1 ~= 0 then return end
    if self.talentQuietUntil then self.talentQuietUntil = GetTime() + TALENT_QUIET_PERIOD end
    if self.knownSpells then
        if self.talentGroup ~= ReadTalentGroup() then self:ResetSpellBook(true, true); return end
        if self.knownSpells[spellID] then return end
        self.learnedSpells = self.learnedSpells or {}
        self.learnedSpells[spellID] = true
    end
    -- When the book has no baseline, absorb the burst into the first snapshot.
    self.pending = true
    self.attempts = 0
    self:Schedule()
end

local function OnEvent(_, event, spellID, _skillLineIndex, isGuildPerk)
    if event == "LEARNED_SPELL_IN_SKILL_LINE" then
        Upgrade:OnLearnedSpell(spellID, isGuildPerk)
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        -- Swapping talent groups can emit learned-spell events for ranks the character already owns.
        Upgrade:ResetSpellBook(not Upgrade.waitingForWorld, true)
    elseif event == "PLAYER_LEAVING_WORLD" then
        Upgrade.waitingForWorld = true
        Upgrade:ResetSpellBook(false)
    elseif event == "PLAYER_ENTERING_WORLD" then
        Upgrade.waitingForWorld = false
        Upgrade:ResetSpellBook(true)
    elseif Upgrade.pending then
        Upgrade:Schedule()
    end
end

function Upgrade:CancelPending()
    if self.timer then self.timer:Cancel(); self.timer = nil end
    self.pending = false
    self.learnedSpells = nil
    self.talentQuietUntil = nil
    self.attempts = 0
    ClearWaitEvents()
end

function Upgrade:ResetSpellBook(refresh, talentChanged)
    self:CancelPending()
    self.knownSpells = nil
    self.talentGroup = nil
    self.spellBookGeneration = (self.spellBookGeneration or 0) + 1
    if refresh then
        if talentChanged then self.talentQuietUntil = GetTime() + TALENT_QUIET_PERIOD end
        self.pending = true
        self:Schedule()
    end
end

function Upgrade:Stop()
    self:ResetSpellBook(false)
    self.active = false
    self.waitingForWorld = false
    if self.frame then self.frame:UnregisterAllEvents(); self.frame:SetScript("OnEvent", nil) end
    if YAB.Visuals then YAB.Visuals:StopAllRankUpgrades() end
end

function Upgrade:SyncEnabled()
    if not Enabled() then self:Stop(); return end
    if self.active then return end
    self.frame = self.frame or CreateFrame("Frame")
    self.frame:SetScript("OnEvent", OnEvent)
    self.frame:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE")
    self.frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    self.frame:RegisterEvent("PLAYER_LEAVING_WORLD")
    self.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    self.active = true
    self:ResetSpellBook(true)
end

function Upgrade:SetEnabled(value)
    local db = YAB:GetDB()
    local enabled, wasEnabled = value == true, db.interaction.autoRankUpgrade ~= false
    if enabled == wasEnabled then return end
    db.interaction.autoRankUpgrade = enabled
    self:SyncEnabled()
end
