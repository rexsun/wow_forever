local YUI = _G.YUI
local YHUD = YUI and YUI.YHUD
local Spell = YUI and YUI.API and YUI.API.Spell
local Unit = YUI and YUI.API and YUI.API.Unit
local ActionBar = YUI and YUI.API and YUI.API.ActionBar
local Security = YUI and YUI.API and YUI.API.Security
local Event = YUI and YUI.Event
if not (YHUD and Spell and Spell.GetUsableState and Spell.HasRange and Spell.IsInRange
    and Unit and Unit.Exists and Event) then return end

local Feedback = {}
YHUD.SpellIconFeedback = Feedback

local spells, rangedSpells, activeSlots = {}, {}, {}
local actionSlotClaims = {}
local rangeTicker, usableTimer, targetExists, actionSlotsDirty
local changedIdentitySlots = {}
local OnSpellIdentityChanged
local RANGE_INTERVAL = 0.2
local MANA = _G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Mana or 0
local OUT_OF_RANGE, INSUFFICIENT_POWER = 1, 2
local Stats = YHUD.Stats

local function Paint(slot, spell)
    local tint = spell and (spell.outOfRange and OUT_OF_RANGE or spell.insufficientPower and INSUFFICIENT_POWER)
    tint = tint or nil
    if slot._yhudSpellFeedbackTint == tint then return end
    local icon = slot.icon and (slot.icon.icon or slot.icon) or slot.Icon
    if not (icon and icon.SetVertexColor) then return end
    if tint == OUT_OF_RANGE then
        icon:SetVertexColor(0.64, 0.15, 0.15, 1)
    elseif tint == INSUFFICIENT_POWER then
        icon:SetVertexColor(0.5, 0.5, 1, 1)
    else
        icon:SetVertexColor(1, 1, 1, 1)
    end
    slot._yhudSpellFeedbackTint = tint
    if YHUD.performanceDiagnosticsEnabled and Stats then Stats:Add("spellFeedbackWrites") end
end

local function PaintSpell(spell)
    for slot in pairs(spell.slots) do Paint(slot, spell) end
end

local function ReadRange(spell)
    if not targetExists then return false end
    if YHUD.performanceDiagnosticsEnabled and Stats then Stats:Add("spellFeedbackRangeReads") end
    return Spell.IsInRange(spell.id, "target") == false
end

local function SetActionSlot(spell, slot)
    local previous = spell.actionSlot
    if previous == slot then return end
    if previous then
        local claims = actionSlotClaims[previous] - 1
        actionSlotClaims[previous] = claims > 0 and claims or nil
    end
    if slot then actionSlotClaims[slot] = (actionSlotClaims[slot] or 0) + 1 end
    spell.actionSlot = slot
end

local function RefreshUsabilitySlots(spell)
    SetActionSlot(spell, ActionBar and ActionBar.FindSpellUsabilitySlot and ActionBar:FindSpellUsabilitySlot(spell.id))
    spell.spellBookSlot = Spell.FindPlayerSpellUsabilitySlot and Spell.FindPlayerSpellUsabilitySlot(spell.id)
end

local function ReadInsufficientPower(spell, mana)
    if YHUD.performanceDiagnosticsEnabled and Stats then Stats:Add("spellFeedbackUsabilityReads") end
    if spell.actionSlot and ActionBar.ReadInsufficientResources then
        local insufficient = ActionBar:ReadInsufficientResources(spell.actionSlot)
        if insufficient ~= nil then return insufficient end
    end
    local bookUsable
    if spell.spellBookSlot and Spell.GetPlayerSpellBookUsableState then
        local bookInsufficient
        bookUsable, bookInsufficient = Spell.GetPlayerSpellBookUsableState(spell.spellBookSlot)
        if bookInsufficient == true then return true end
        if bookUsable == true then return false end
    end
    local usable, insufficient = Spell.GetUsableState(spell.id)
    if insufficient == true then return true end
    if (bookUsable == nil and usable == true) or mana == nil or not Spell.GetPublicMinimumManaCost then return false end
    local cost = Spell.GetPublicMinimumManaCost(spell.id)
    return cost ~= nil and mana < cost
end

local function RefreshRanges()
    for _, spell in pairs(rangedSpells) do
        local outOfRange = ReadRange(spell)
        if spell.outOfRange ~= outOfRange then
            spell.outOfRange = outOfRange
            PaintSpell(spell)
        end
    end
end

local function SyncRangeTicker()
    local needed = targetExists and next(rangedSpells) ~= nil
    if needed and not rangeTicker then
        local timer = _G.C_Timer
        if timer and timer.NewTicker then rangeTicker = timer.NewTicker(RANGE_INTERVAL, RefreshRanges) end
    elseif not needed and rangeTicker then
        rangeTicker:Cancel()
        rangeTicker = nil
    end
end

local function FlushUsability()
    usableTimer = nil
    local refreshActionSlots = actionSlotsDirty
    actionSlotsDirty = nil
    local mana = Unit.GetPublicPower and Unit.GetPublicPower("player", MANA)
    for _, spell in pairs(spells) do
        if refreshActionSlots then RefreshUsabilitySlots(spell) end
        local insufficient = ReadInsufficientPower(spell, mana)
        if spell.insufficientPower ~= insufficient then
            spell.insufficientPower = insufficient
            PaintSpell(spell)
        end
    end
end

local function RequestUsability()
    if usableTimer then return end
    local timer = _G.C_Timer
    if timer and timer.NewTimer then
        usableTimer = timer.NewTimer(0, FlushUsability)
    else
        FlushUsability()
    end
end

local function OnActionSlotsChanged()
    actionSlotsDirty = true
    RequestUsability()
end

local function OnActionUsableChanged(_, changes)
    if usableTimer then return end
    if not (Security and Security.CanAccessTable and Security.CanAccessTable(changes)) then
        RequestUsability()
        return
    end
    if not next(actionSlotClaims) then return end
    for index = 1, #changes do
        local change = changes[index]
        local slot = Security.CanAccessTable(change) and change.slot
        if type(slot) ~= "number" or (issecretvalue and issecretvalue(slot)) or actionSlotClaims[slot] then
            RequestUsability()
            return
        end
    end
end

local function OnTargetChanged()
    targetExists = Unit.Exists("target") == true
    RefreshRanges()
    SyncRangeTicker()
    RequestUsability()
end

local function SuspendSlot(slot)
    local spell = activeSlots[slot]
    if not spell then return end
    activeSlots[slot], spell.slots[slot] = nil, nil
    if not next(spell.slots) then
        SetActionSlot(spell, nil)
        spells[spell.id], rangedSpells[spell.id] = nil, nil
        SyncRangeTicker()
    end
    if not next(spells) then
        Event:OffOwner(Feedback)
        if usableTimer then usableTimer:Cancel() end
        usableTimer, targetExists, actionSlotsDirty = nil, nil, nil
    end
end

local function EffectiveSpellID(spellID)
    return Spell.GetEffectiveSpellID and Spell.GetEffectiveSpellID(spellID) or spellID
end

local function ResumeSlot(slot)
    local spellID = slot._yhudSpellFeedbackID
    if not spellID or activeSlots[slot] then return end
    spellID = EffectiveSpellID(spellID)
    if not next(spells) then
        targetExists = Unit.Exists("target") == true
        Event:On("PLAYER_TARGET_CHANGED", OnTargetChanged, Feedback)
        Event:On("PLAYER_ENTERING_WORLD", OnTargetChanged, Feedback)
        Event:On("SPELL_UPDATE_USABLE", RequestUsability, Feedback)
        Event:On("ACTION_USABLE_CHANGED", OnActionUsableChanged, Feedback)
        Event:On("UNIT_POWER_UPDATE", RequestUsability, Feedback, { unit = "player" })
        Event:On("ACTIONBAR_SLOT_CHANGED", OnActionSlotsChanged, Feedback)
        Event:On("ACTIONBAR_PAGE_CHANGED", OnActionSlotsChanged, Feedback)
        Event:On("UPDATE_BONUS_ACTIONBAR", OnActionSlotsChanged, Feedback)
        Event:On("PLAYER_REGEN_ENABLED", OnActionSlotsChanged, Feedback)
        Event:On("SPELLS_CHANGED", OnSpellIdentityChanged, Feedback)
        Event:On("UPDATE_SHAPESHIFT_FORM", OnSpellIdentityChanged, Feedback)
    end
    local spell = spells[spellID]
    if not spell then
        spell = { id = spellID, slots = {} }
        spells[spellID] = spell
        RefreshUsabilitySlots(spell)
        local mana = Unit.GetPublicPower and Unit.GetPublicPower("player", MANA)
        spell.insufficientPower = ReadInsufficientPower(spell, mana)
        if Spell.HasRange(spellID) == true then
            spell.outOfRange = ReadRange(spell)
            rangedSpells[spellID] = spell
            SyncRangeTicker()
        end
    end
    activeSlots[slot], spell.slots[slot] = spell, true
    Paint(slot, spell)
end

OnSpellIdentityChanged = function()
    local count = 0
    for slot, spell in pairs(activeSlots) do
        if EffectiveSpellID(slot._yhudSpellFeedbackID) ~= spell.id then
            count = count + 1
            changedIdentitySlots[count] = slot
        end
    end
    for index = 1, count do
        local slot = changedIdentitySlots[index]
        changedIdentitySlots[index] = nil
        SuspendSlot(slot)
        ResumeSlot(slot)
    end
    OnActionSlotsChanged()
end

function Feedback:Bind(slot, spellID)
    if slot._yhudSpellFeedbackID == spellID then return end
    SuspendSlot(slot)
    Paint(slot)
    slot._yhudSpellFeedbackID = spellID
    if not spellID then return end
    if not slot._yhudSpellFeedbackHooked then
        slot._yhudSpellFeedbackHooked = true
        slot:HookScript("OnShow", ResumeSlot)
        slot:HookScript("OnHide", SuspendSlot)
    end
    if slot:IsVisible() then ResumeSlot(slot) end
end
