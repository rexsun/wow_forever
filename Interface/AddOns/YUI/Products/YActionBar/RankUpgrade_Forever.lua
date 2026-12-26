local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not (YAB and YAB.Client and YAB.Client.rankUpgrade == true) then return end

local Upgrade = { active = false, pending = false, passes = 0, replacements = 0 }
YAB.RankUpgrade = Upgrade
local LEARN_BATCH_DELAY = 0.15
local TALENT_QUIET_PERIOD = 1
local FORM_QUIET_PERIOD = 0.5
local MAX_CONFIRMATION_ROWS = 5

local function Enabled(setting)
    local db = YAB:GetDB()
    if not (db and db.enabled == true and YAB.BarManager and YAB.BarManager.runtimeActive == true) then return false end
    if setting then return db.interaction[setting] ~= false end
    return db.interaction.autoRankUpgrade ~= false or db.interaction.autoAddSpells ~= false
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
            if not entry.rank then
                if #family.entries > 1 or entry.lowRank then family.invalid = true end
            elseif entry ~= highest and (not entry.lowRank or not highest or entry.rank >= highest.rank) then
                family.invalid = true
            end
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

local function CollectCandidates(families, bySpell, learnedFamilies, slots, counts)
    if not slots then slots, counts = YUI.API.ActionBar:ReadPlayerSpellSlots() end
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

local function FlashSlot(slot, spellID)
    local buttons = YAB.BarManager.slotButtons[slot]
    if not buttons then return end
    for _, button in ipairs(buttons) do
        YAB.Visuals:FlashRankUpgrade(button, spellID)
    end
end

function Upgrade:ApplyCandidates(candidates, approvedSlots)
    self.passes = self.passes + 1
    local action, reports = YUI.API.ActionBar, {}
    for _, candidate in ipairs(candidates) do
        local highest = candidate.highest
        local approved = approvedSlots and approvedSlots[candidate.slot]
        if not approvedSlots or (approved and approved.entry.spellID == candidate.entry.spellID
            and approved.highest.spellID == highest.spellID) then
            if not Enabled("autoRankUpgrade") or YAB.Adapter:InCombat() or not action:IsCursorEmpty() then break end
            local ok = action:ReplaceSpellSlot(candidate.slot, candidate.entry.spellID, highest.spellID)
            if ok then
                self.replacements = self.replacements + 1
                reports[#reports + 1] = { name = highest.name,
                    oldRank = candidate.entry.rank, newRank = highest.rank }
                FlashSlot(candidate.slot, highest.spellID)
            end
        end
    end
    PrintReplacements(reports)
end

local function ReadTalentGroup()
    local talent = YUI.API.Talent
    return talent and talent.GetActiveTalentGroup and talent.GetActiveTalentGroup()
end

local function ReadForm()
    local unit = YUI.API.Unit
    return unit and unit.GetPlayerShapeshiftFormID and unit.GetPlayerShapeshiftFormID()
end

local function ButtonSlot(button)
    if not button then return end
    local ok, value = pcall(button.GetAttribute, button, "action")
    if ok then return YUI.API.Security.SafeNumber(value) end
end

local function MainSlot()
    local main = YAB.BarManager.bars.main
    return main and ButtonSlot(main.buttons[1])
end

local function IsNewAbility(learned, spellID)
    return learned.add and not (YAB.ClassBars and YAB.ClassBars:ProvidesSpell(spellID))
end

local function FindLearnedSpells(bySpell, previous, learned)
    local upgrades, additions
    for _, spellID in ipairs(learned.ids) do
        local entry = bySpell[spellID]
        local family = entry and entry.family
        if family and not family.invalid and not previous[spellID] and not entry.lowRank then
            -- A single unranked ability is valid for placement, never for replacement.
            local single = #family.entries == 1 and (not entry.rank or entry.rank == 1)
            if single and IsNewAbility(learned, spellID) then
                additions = additions or {}
                additions[#additions + 1] = entry
            elseif not single and family.highest == entry then
                local known, firstLearned
                for _, rank in ipairs(family.entries) do
                    if previous[rank.spellID] then known = true end
                    if rank.rank == 1 and learned.seen[rank.spellID] then firstLearned = true end
                end
                if known and learned.upgrade then
                    upgrades = upgrades or {}
                    upgrades[family] = true
                elseif not known and firstLearned and IsNewAbility(learned, spellID) then
                    additions = additions or {}
                    additions[#additions + 1] = entry
                end
            end
        end
    end
    return upgrades, additions
end

local function PlacementBars(bars)
    local adapter, records = YAB.Adapter, YAB.BarManager.bars
    local ordered, hover = {}, nil
    for _, barID in ipairs(YAB.BAR_ORDER) do
        local bar, record = bars[barID], records[barID]
        local holder = record and record.holder
        if bar and bar.enabled and holder and YUI.API.Security.SafeBoolean(holder:IsVisible())
            and (barID ~= "main" or not (adapter:HasVehicleActionBar() or adapter:HasOverrideActionBar()
                or adapter:IsPossessBarVisible() or adapter:HasTempShapeshiftActionBar())) then
            if record.yabMouseoverAlpha == 0 then
                hover = hover or {}
                hover[#hover + 1] = record
            elseif (YUI.API.Security.SafeNumber(holder:GetEffectiveAlpha()) or 0) > 0 then
                ordered[#ordered + 1] = record
            end
        end
    end
    if hover then
        for _, record in ipairs(hover) do ordered[#ordered + 1] = record end
    end
    return ordered
end

local function ApplyAdditions(additions, empty, counts, group, learned)
    local bars, action = YAB:GetDB().bars, YUI.API.ActionBar
    local ordered = PlacementBars(bars)
    local added, full = {}, {}
    local barIndex, buttonIndex = 1, 1
    local function NextEmpty()
        -- Empty buttons may themselves be hidden. Use their live secure slots, not the base page.
        while barIndex <= #ordered do
            local record = ordered[barIndex]
            if buttonIndex <= math.min(12, bars[record.id].buttons, #record.buttons) then
                local button = record.buttons[buttonIndex]
                local slot = ButtonSlot(button)
                buttonIndex = buttonIndex + 1
                if empty[slot] and (record.id ~= "main" or slot <= 120)
                    and not (YAB.Sequences and YAB.Sequences:IsShowing(button)) then
                    empty[slot] = nil
                    return slot
                end
            else
                barIndex, buttonIndex = barIndex + 1, 1
            end
        end
    end
    for _, entry in ipairs(additions) do
        if not Enabled("autoAddSpells") or group ~= ReadTalentGroup() or learned.mainSlot ~= MainSlot()
            or learned.form ~= ReadForm() or learned.generation ~= Upgrade.spellBookGeneration
            or YAB.Adapter:InCombat() or not action:IsCursorEmpty() then break end
        local present = false
        for _, rank in ipairs(entry.family.entries) do
            if counts[rank.spellID] then present = true; break end
        end
        if not present then
            local slot = NextEmpty()
            if not slot then
                full[#full + 1] = entry.name
            elseif action:AddSpellToEmptySlot(slot, entry.spellID) then
                added[#added + 1] = entry.name
                FlashSlot(slot, entry.spellID)
            end
        end
    end
    local locale = YUI.Locale:Get("YActionBar")
    if #added > 0 then YUI:Print(string.format(locale["auto_add.success"], table.concat(added, locale["rank_upgrade.separator"]))) end
    if #full > 0 then YUI:Print(string.format(locale["auto_add.full"], table.concat(full, locale["rank_upgrade.separator"]))) end
end

function Upgrade:RunPass(learned)
    local families, bySpell = ReadFamilies()
    if not families then return false, bySpell end

    local previous = self.knownSpells
    local group = ReadTalentGroup()
    if previous and self.talentGroup ~= group then
        self:ResetSpellBook(true, true)
        return true
    end
    local learnedFamilies, additions, candidates, empty, counts
    -- An unreadable group on a dual-spec character is not proof of a stable spec.
    local talent = YUI.API.Talent
    if learned and not group and talent and talent.GetNumTalentGroups and talent.GetNumTalentGroups() > 1 then
        learned = nil
    end
    if previous and learned then
        if learned.add and (learned.mainSlot ~= MainSlot() or learned.form ~= ReadForm()) then learned.add = false end
        learnedFamilies, additions = FindLearnedSpells(bySpell, previous, learned)
    end
    if learnedFamilies or additions then
        empty = additions and {}
        local slots
        slots, counts = YUI.API.ActionBar:ReadSpellSlotIndex(empty)
        if not slots then return false, counts end
        if learnedFamilies then candidates = CollectCandidates(families, bySpell, learnedFamilies, slots, counts) end
    end

    local knownSpells = {}
    for spellID in pairs(bySpell) do knownSpells[spellID] = true end
    self.knownSpells = knownSpells
    self.talentGroup = group
    if candidates then self:ApplyCandidates(candidates) end
    if additions then ApplyAdditions(additions, empty, counts, group, learned) end
    return true
end

function Upgrade:PrepareConfirmation()
    if not self.active or not Enabled("autoRankUpgrade") or YAB.Adapter:InCombat() then return end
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
        if not approvedSlots or generation ~= self.spellBookGeneration or not self.active or not Enabled("autoRankUpgrade")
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
    local learned = Upgrade.learnedSpells
    if learned and learned.add and YAB.ClassBars and YAB.ClassBars:IsSpellRefreshPending() then
        -- Give the existing class-bar refresh one more batch interval. Never build it here.
        if not learned.waitedForClass then
            learned.waitedForClass = true
            Upgrade:Schedule()
            return
        end
        learned.add = false
    end
    Upgrade.talentQuietUntil = nil
    ClearWaitEvents()
    Upgrade.pending = false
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
        local learned = self.learnedSpells
        if not learned then
            local add = self.addEnabled and (not self.formQuietUntil or GetTime() >= self.formQuietUntil)
            learned = { ids = {}, seen = {}, add = add, upgrade = self.rankEnabled,
                generation = self.spellBookGeneration }
            if add then learned.mainSlot, learned.form = MainSlot(), ReadForm() end
            self.learnedSpells = learned
        end
        if learned.seen[spellID] then return end
        learned.seen[spellID] = true
        learned.ids[#learned.ids + 1] = spellID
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
    elseif event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_STEALTH" then
        -- A stance change alone must never start a timer or rescan the book.
        local form = ReadForm()
        if event == "UPDATE_STEALTH" or form ~= Upgrade.form then
            Upgrade.form = form
            Upgrade.formQuietUntil = GetTime() + FORM_QUIET_PERIOD
            if Upgrade.learnedSpells then Upgrade.learnedSpells.add = false end
        end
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
    self.formQuietUntil = nil
    self.form = refresh and ReadForm() or nil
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
    local add, rank = Enabled("autoAddSpells"), Enabled("autoRankUpgrade")
    if self.rankEnabled ~= rank then
        self.spellBookGeneration = (self.spellBookGeneration or 0) + 1
    end
    self.frame = self.frame or CreateFrame("Frame")
    if not self.active or self.addEnabled ~= add then
        if add then
            self.form = ReadForm()
            self.frame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
            self.frame:RegisterEvent("UPDATE_STEALTH")
        else
            self.frame:UnregisterEvent("UPDATE_SHAPESHIFT_FORM")
            self.frame:UnregisterEvent("UPDATE_STEALTH")
        end
    end
    self.addEnabled, self.rankEnabled = add, rank
    if self.learnedSpells then
        if not add then self.learnedSpells.add = false end
        if not rank then self.learnedSpells.upgrade = false end
    end
    if self.active then return end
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

function Upgrade:SetAddEnabled(value)
    local db = YAB:GetDB()
    db.interaction.autoAddSpells = value == true
    self:SyncEnabled()
end
