local ADDON_NAME, addon = ...
local YUI = _G.YUI or addon
local Glow = YUI and YUI.InteractionGlow
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not Glow or (bootstrap and bootstrap.productEnabled == false) then return end

local Security = YUI.API.Security
local Frames = YUI.API.Frame
local Profession = YUI.API.Profession
local Item = YUI.API.Item
local foreverData = YUI.Data and YUI.Data.Forever
local libraryBooks = foreverData and foreverData.LibraryBooks
local questObjectRelations = foreverData and foreverData.QuestObjectRelations
local Adapter = {}
Glow.Adapter = Adapter

local UNIT = "softinteract"
local cursorStyles = {
    Mine = "ore", UnableMine = "ore",
    GatherHerbs = "herb", UnableGatherHerbs = "herb",
    Fishing = "bobber", FishingCursor = "bobber", UnableFishing = "bobber",
    Quest = "quest", QuestInteract = "quest", UnableQuestInteract = "quest",
    LootAll = "chest", UnableLootAll = "chest", PickLock = "chest", UnablePickLock = "chest",
    Pickup = "pickup", UnablePickup = "pickup", Interact = "interact", UnableInteract = "interact",
}
-- The native probe can return either the mouse cursor or the crosshair texture as a file ID.
local cursorByFileID = {
    [131025] = "ore", [131052] = "ore", [4675640] = "ore", [4675692] = "ore",
    [131018] = "herb", [131045] = "herb", [4675631] = "herb", [4675683] = "herb",
    [303902] = "bobber", [303903] = "bobber", [4675629] = "bobber", [4675682] = "bobber",
    [1006596] = "quest", [1006597] = "quest", [4675650] = "quest", [4675702] = "quest",
    [131023] = "chest", [131050] = "chest", [4675637] = "chest", [4675689] = "chest",
    [131026] = "chest", [131053] = "chest", [4675644] = "chest", [4675696] = "chest",
    [131027] = "pickup", [131054] = "pickup", [4675645] = "pickup", [4675697] = "pickup",
    [131021] = "interact", [131048] = "interact", [4675635] = "interact", [4675687] = "interact",
}
local blockedByFileID = {
    [131052] = true, [4675692] = true,
    [131045] = true, [4675683] = true,
    [303903] = true, [4675682] = true,
    [1006597] = true, [4675702] = true,
    [131050] = true, [4675689] = true, [131053] = true, [4675696] = true,
    [131054] = true, [4675697] = true, [131048] = true, [4675687] = true,
}
local cursorByName, blockedByName = {}, {}
-- Known containers can have a generic cursor and no loot evidence until opened.
-- Local patch of this pack: world, dungeon and locked chests, not quest-only containers.
local chests = {}
for _, id in ipairs({
    2039, 2843, 2849, 2850, 2852, 2855, 2857, 3714, 4149, 19021, 74448, 75293, 75298, 75299, 75300,
    103821, 105570, 105578, 105579, 106318, 106319, 123329, 123330, 123331, 123332, 123333,
    131978, 131979, 141596, 153451, 153453, 153454, 153461, 153462, 153463, 153464, 153468, 153469,
    160836, 160845, 161495, 169243, 176944, 177790, 177792, 177794, 177844, 178244, 178245, 178246,
    179486, 179487, 179488, 179489, 179490, 179491, 179492, 179493, 179494, 179496, 179497, 179498,
    179501, 179516, 179545, 179564, 179697, 179703, 180690, 180691, 181366, 626718, 626752,
}) do chests[id] = true end
-- Forever adds chests no list has yet. Whole nouns only: a mailbox also ends in the Chinese "box".
local chestNames = {
    "chest$", "footlocker$", "strongbox$", "lockbox$", "coffer$",
    "箱子$", "寶箱$", "宝箱$", "提箱$", "保險箱$", "保险箱$", "儲物箱$", "储物箱$",
}
local function HasChestName(unit)
    local name = Adapter.ReadName(unit)
    if not name then return false end
    name = name:lower()
    for _, pattern in ipairs(chestNames) do
        if name:find(pattern) then return true end
    end
    return false
end
local FISHING_BOBBER, FISHING_ICON = 35591, 136245
local gatheringSkills = { ore = 186, herb = 182 }
local cursorProbe
local activeQuestTitles, activeObjectNames, tooltipQuestGUID
local linkedQuestObjectives, linkedQuestCompletion

local function ReadBoolean(func, ...)
    if not func then return end
    local ok, value = pcall(func, ...)
    if ok then return Security.SafeBoolean(value) end
end

function Adapter.InCombat()
    return Security.SafeBoolean(Security.InCombatLockdown()) ~= false
end

function Adapter.IsUnitToken(value)
    return Security.SafeString(value) ~= nil
end

local function ReadIdentity(unit)
    if not UnitGUID then return end
    local ok, guid = pcall(UnitGUID, unit)
    if ok then return Security.SafeString(guid) end
end

local function IsObjectGUID(guid)
    return guid and guid:sub(1, 11) == "GameObject-"
end

function Adapter.ReadTarget(unit)
    unit = unit or UNIT
    local isObject = ReadBoolean(UnitIsGameObject, unit)
    if isObject == false then return false end
    local guid = ReadIdentity(unit)
    if isObject or IsObjectGUID(guid) then return true, guid end
    return nil, guid
end

local function IsUsablePlate(plate)
    return not Security.IsSecretValue(plate) and type(plate) == "table" and Security.CanAccessTable(plate) ~= false
        and ReadBoolean(plate.IsForbidden, plate) == false and ReadBoolean(plate.IsVisible, plate) ~= false
end

function Adapter.ReadNameplateGUID(unit)
    unit = Security.SafeString(unit)
    if not unit or not unit:match("^nameplate%d+$") then return end
    local guid = ReadIdentity(unit)
    if IsObjectGUID(guid) then return guid end
end

local function ReadPlateUnit(plate)
    local unit
    if plate.GetUnit then
        local ok, value = pcall(plate.GetUnit, plate)
        if ok then unit = Security.SafeString(value) end
    end
    return unit or Security.SafeString(plate.unitToken) or Security.SafeString(plate.namePlateUnitToken)
end

function Adapter.ReadPlate(guid, candidate)
    local plate = Frames.GetNamePlateForUnit(UNIT, false)
    if IsUsablePlate(plate) then return plate, ReadPlateUnit(plate) end
    if guid and candidate and ReadIdentity(candidate) == guid then
        plate = Frames.GetNamePlateForUnit(candidate, false)
        if IsUsablePlate(plate) then return plate, candidate end
    end
end

function Adapter.FindExistingPlate(guid)
    local getPlates = C_NamePlate and C_NamePlate.GetNamePlates
    if not (IsObjectGUID(guid) and getPlates) then return end
    local ok, plates = pcall(getPlates)
    if not ok or Security.IsSecretValue(plates) or type(plates) ~= "table"
        or Security.CanAccessTable(plates) == false then return end
    for _, plate in ipairs(plates) do
        if IsUsablePlate(plate) then
            local unit = ReadPlateUnit(plate)
            if Adapter.ReadNameplateGUID(unit) == guid then return plate, unit end
        end
    end
end

function Adapter.ReadRange(unit)
    return ReadBoolean(UnitIsInInteractRange, unit or UNIT)
end

function Adapter.ReadName(unit)
    if not UnitName then return end
    local ok, name = pcall(UnitName, unit or UNIT)
    if ok then
        name = Security.SafeString(name)
        if name and name ~= "" then return name end
    end
end

local function TextureFileID(texture)
    if not texture.GetTextureFileID then return end
    local id = texture:GetTextureFileID()
    if not Security.IsSecretValue(id) and type(id) == "number" and id > 0 then return id end
end

local function CursorName(path)
    local name = path:match("([^\\/]+)$")
    if not name then return end
    name = name:lower():gsub("%.blp$", "")
    return name:match("^cursor[%s_]+crosshair_(.+)_%d+$") or name:match("^crosshair_(.+)_%d+$")
        or name:match("^cursor[%s_]+(.+)_%d+$") or name
end

local function ReadCursorValue(value)
    if Security.IsSecretValue(value) then return end
    if type(value) == "number" then return cursorByFileID[value], blockedByFileID[value] end
    if type(value) == "string" then
        local name = CursorName(value)
        return cursorByName[name], blockedByName[name]
    end
end

local function EnsureCursorProbe()
    if cursorProbe then return cursorProbe end
    cursorProbe = UIParent:CreateTexture(nil, "BACKGROUND")
    cursorProbe:Hide()
    for name, kind in pairs(cursorStyles) do
        cursorByName[name:lower()] = kind
        local blocked = name:match("^Unable") ~= nil
        if blocked then blockedByName[name:lower()] = true end
        cursorProbe:SetTexture(nil)
        if cursorProbe:SetTexture("Interface\\Cursor\\" .. name) ~= false then
            local fileID = TextureFileID(cursorProbe)
            if fileID then
                cursorByFileID[fileID] = kind
                if blocked then blockedByFileID[fileID] = true end
            end
        end
    end
    cursorProbe:SetTexture(nil)
    return cursorProbe
end

local function ReadCursor(unit)
    if not (SetUnitCursorTexture and UIParent) then return end
    local texture = EnsureCursorProbe()
    texture:SetTexture(nil)
    if ReadBoolean(SetUnitCursorTexture, texture, unit, nil, true, false) ~= true then return end
    if texture.GetAtlas then
        local kind, blocked = ReadCursorValue(texture:GetAtlas())
        if kind then return kind, blocked end
    end
    local kind, blocked = ReadCursorValue(texture:GetTexture())
    if kind then return kind, blocked end
    if texture.GetTextureFilePath then
        kind, blocked = ReadCursorValue(texture:GetTextureFilePath())
        if kind then return kind, blocked end
    end
    return ReadCursorValue(TextureFileID(texture))
end

local function ReadProfession(index)
    if Security.IsSecretValue(index) then return nil end
    if index == nil then return false end
    if type(index) ~= "number" then return nil end
    local ok, lineID = pcall(Profession.GetProfessionInfo, index)
    if ok then return Security.SafeNumber(lineID) end
end

local function IsTrained(skillLine)
    if not (Profession and GetProfessions and GetProfessionInfo) then return nil end
    local ok, first, second = pcall(Profession.GetProfessions)
    if not ok then return nil end
    first, second = ReadProfession(first), ReadProfession(second)
    if first == skillLine or second == skillLine then return true end
    if first ~= nil and second ~= nil then return false end
end

local function IsFishing()
    if not UnitChannelInfo then return false end
    local ok, channel, _, icon, _, _, _, _, spellID = pcall(UnitChannelInfo, "player")
    if not ok then return false end
    if Security.SafeNumber(spellID) == 7620 or Security.SafeNumber(icon) == FISHING_ICON then return true end
    channel = Security.SafeString(channel)
    if not channel then return false end
    local spell = C_Spell and C_Spell.GetSpellName
    if not spell then return false end
    local read, known = pcall(spell, 7620)
    return read and Security.SafeString(known) == channel
end

local function ReadPlayerOwnership(unit)
    if ReadBoolean(UnitIsOwnerOrControllerOfUnit, "player", unit) then return true end
    -- A negative unit ownership result may leave a game object's owner unknown.
    if not UnitOwnerGUID then return end
    local ok, owner = pcall(UnitOwnerGUID, unit)
    if not ok then return end
    owner = Security.SafeString(owner)
    if not owner or owner == "" then return end
    local player = ReadIdentity("player")
    if player then return owner == player end
end

local function ReadableTable(value)
    return type(value) == "table" and not Security.IsSecretValue(value) and Security.CanAccessTable(value) ~= false
end

local function RecordLabelIcon(icons, icon)
    if ReadableTable(icon) and icons[icon] == nil then icons[icon] = false end
end

local function ReadChildLabelIcons(icons, ok, ...)
    if not ok then return end
    for index = 1, math.min(select("#", ...), 32) do
        local child = select(index, ...)
        if ReadableTable(child) and ReadBoolean(child.IsForbidden, child) == false then
            RecordLabelIcon(icons, child.SoftTargetIcon)
        end
    end
end

local function IsCursorArtwork(read, region)
    if not read then return false end
    local ok, value = pcall(read, region)
    local path = ok and Security.SafeString(value)
    if not path then return false end
    path = path:lower()
    return path:match("^cursor[%s_]+crosshair_") ~= nil or path:match("^crosshair_.+_%d+$") ~= nil
        or path:match("^interface[/\\]cursor[/\\]") ~= nil
end

local function ReadDirectCursorTextures(icons, ok, ...)
    if not ok then return end
    for index = 1, math.min(select("#", ...), 24) do
        local region = select(index, ...)
        if ReadableTable(region) and ReadBoolean(region.IsForbidden, region) == false
            and (IsCursorArtwork(region.GetTexture, region) or IsCursorArtwork(region.GetAtlas, region)) then
            RecordLabelIcon(icons, region)
        end
    end
end

function Adapter.ReadNativeLabel(plate, icons)
    RecordLabelIcon(icons, plate.SoftTargetIcon)
    if plate.GetChildren then ReadChildLabelIcons(icons, pcall(plate.GetChildren, plate)) end
    if plate.GetRegions then ReadDirectCursorTextures(icons, pcall(plate.GetRegions, plate)) end
    local frame = plate.UnitFrame
    if not ReadableTable(frame) or ReadBoolean(frame.IsForbidden, frame) ~= false then return end
    local softTarget = frame.SoftTargetFrame
    if ReadableTable(softTarget) then RecordLabelIcon(icons, softTarget.Icon) end
    if ReadableTable(frame.name) then return frame.name end
end

local function ReadLabelAlpha(region)
    if not ReadableTable(region) or ReadBoolean(region.IsForbidden, region) ~= false then return end
    local ok, alpha = pcall(region.GetAlpha, region)
    if ok then return Security.SafeNumber(alpha) end
end

function Adapter.HideLabelRegion(region)
    local alpha = ReadLabelAlpha(region)
    if alpha == 0 then return alpha end
    if alpha and pcall(region.SetAlpha, region, 0) and ReadLabelAlpha(region) == 0 then return alpha end
end

function Adapter.RestoreLabelRegion(region, previousAlpha)
    if previousAlpha and previousAlpha > 0 and ReadLabelAlpha(region) == 0 then
        pcall(region.SetAlpha, region, previousAlpha)
    end
end

local function ReadTable(func, ...)
    if not func then return end
    local ok, result = pcall(func, ...)
    if ok and ReadableTable(result) then return result end
end

local function ObjectiveName(text)
    if not text then return end
    return (text:match("^%s*(.-)%s*:%s*%d+%s*/%s*%d+%s*$")
        or text:match("^%s*(.-)%s*：%s*%d+%s*/%s*%d+%s*$")
        or text:match("^%s*%d+%s*/%s*%d+%s+(.+)$")
        or text):match("^%s*(.-)%s*$")
end

local function ReadLinkedQuestObjectives(log, questID)
    if not linkedQuestObjectives then linkedQuestObjectives = {} end
    local objectives = linkedQuestObjectives[questID]
    if objectives ~= nil then return objectives end

    local active = ReadBoolean(log.IsOnQuest, questID)
    if active == false then
        objectives = false
    elseif active == true then
        objectives = ReadTable(log.GetQuestObjectives, questID)
    end
    linkedQuestObjectives[questID] = objectives
    return objectives
end

local function ReadLinkedQuestCompletion(log, questID)
    if not linkedQuestCompletion then linkedQuestCompletion = {} end
    local state = linkedQuestCompletion[questID]
    if state == nil then
        local active = ReadBoolean(log.IsOnQuest, questID)
        if active == false then
            state = false
        elseif active == true then
            local ready = ReadBoolean(log.ReadyForTurnIn, questID)
            -- Numeric states keep an active quest distinct from the false sentinel for an inactive quest.
            if ready ~= nil then state = ready and 1 or 0 end
        end
        linkedQuestCompletion[questID] = state
    end
    return state
end

local function ObjectiveNeeded(objective, amount)
    local finished = Security.SafeBoolean(objective.finished)
    if finished == true then return false end
    local fulfilled = Security.SafeNumber(objective.numFulfilled)
    if amount and amount > 0 and fulfilled then return fulfilled < amount end
    if finished == false then return true end
end

local function ReadItemObjectiveState(objectives, itemID, uniqueAmount)
    local ok, value = pcall(Item.GetNameByID, itemID)
    local itemName = ok and Security.SafeString(value)
    local matched, uncertain = false, false
    local amountMatches, verifiedAmounts, amountState = 0, true, nil
    for _, objective in ipairs(objectives) do
        local kind = ReadableTable(objective) and Security.SafeString(objective.type)
        if kind == "item" then
            local amount = Security.SafeNumber(objective.numRequired)
            local name = ObjectiveName(Security.SafeString(objective.text))
            if itemName and itemName == name then
                local needed = ObjectiveNeeded(objective, amount)
                if needed then return true end
                matched, uncertain = true, uncertain or needed == nil
            end
            if uniqueAmount > 0 and amount == uniqueAmount then
                amountMatches = amountMatches + 1
                if not itemName or not name or name == "" then amountState = ObjectiveNeeded(objective, amount) end
            elseif amount == nil then
                verifiedAmounts = false
            end
        elseif not kind then
            verifiedAmounts = false
        end
    end
    if matched then
        if not uncertain then return false end
    elseif verifiedAmounts and amountMatches == 1 then
        return amountState
    end
end

local function ReadDirectObjectiveState(objectives, index, required)
    local objective = objectives[index]
    if not ReadableTable(objective) then return end
    local amount = Security.SafeNumber(objective.numRequired)
    local objectKind = Enum and Enum.QuestObjectiveType and Enum.QuestObjectiveType.GameObject
    local isObject = Security.SafeString(objective.type) == "object"
        or (objectKind and Security.SafeNumber(objective.objectiveType) == objectKind)
    if isObject and amount == required then return ObjectiveNeeded(objective, amount) end
end

local function QuestObjectNeeded(relations)
    local log = C_QuestLog
    if not (log and relations) then return end
    local completed, uncertain = false, false
    for i = 1, #relations, 3 do
        local questID, target, required = relations[i], relations[i + 1], relations[i + 2]
        local needed, state
        if target == 0 then
            state = ReadLinkedQuestCompletion(log, questID)
        else
            state = ReadLinkedQuestObjectives(log, questID)
        end
        if state then
            if target > 0 then
                needed = ReadItemObjectiveState(state, target, required)
            elseif target < 0 then
                needed = ReadDirectObjectiveState(state, -target, required)
            else
                needed = state == 0
            end
            if needed then return true end
            completed = completed or needed == false
            uncertain = uncertain or needed == nil
        elseif state == nil then
            uncertain = true
        end
    end
    if completed and not uncertain then return false end
end

local function IndexActiveQuests()
    if activeQuestTitles then return end
    local log = C_QuestLog
    if not (log and log.GetNumQuestLogEntries and log.GetInfo) then return end
    local ok, count = pcall(log.GetNumQuestLogEntries)
    count = ok and Security.SafeNumber(count)
    if not count then return end
    activeQuestTitles, activeObjectNames = {}, {}
    for index = 1, math.min(count, 128) do
        local info = ReadTable(log.GetInfo, index)
        local questID = info and Security.SafeNumber(info.questID)
        if questID and questID > 0 and Security.SafeBoolean(info.isHeader) ~= true
            and Security.SafeBoolean(info.isComplete) ~= true
            and ReadBoolean(log.IsComplete, questID) ~= true then
            local title = Security.SafeString(info.title)
            local titleObjectives
            if title then
                titleObjectives = activeQuestTitles[title] or {}
                activeQuestTitles[title] = titleObjectives
            end
            local objectives = ReadTable(log.GetQuestObjectives, questID)
            for i = 1, objectives and math.min(#objectives, 16) or 0 do
                local objective = objectives[i]
                if ReadableTable(objective) then
                    local kind = Security.SafeString(objective.type)
                    local finished = Security.SafeBoolean(objective.finished)
                    if (kind == "object" or kind == "item") and finished ~= nil then
                        local name = ObjectiveName(Security.SafeString(objective.text))
                        if name and name ~= "" then
                            activeObjectNames[name] = not finished or activeObjectNames[name] == true
                            if titleObjectives then titleObjectives[name] = not finished or titleObjectives[name] == true end
                        end
                    end
                end
            end
        end
    end
end

local function TooltipShowsQuest(tooltip)
    local types = Enum and Enum.TooltipDataLineType
    if not (types and types.QuestTitle and types.QuestObjective and tooltip and ReadableTable(tooltip.lines)) then return false end
    IndexActiveQuests()
    if not activeQuestTitles then return false end
    local ownQuest, titleWithoutObjectives
    for index = 1, math.min(#tooltip.lines, 24) do
        local line = tooltip.lines[index]
        if ReadableTable(line) then
            local kind = Security.SafeNumber(line.type)
            local text = Security.SafeString(line.leftText)
            if kind == types.QuestTitle then
                if titleWithoutObjectives then return true end
                ownQuest = text and (activeQuestTitles[text] or false)
                titleWithoutObjectives = ownQuest and true
            elseif kind == types.QuestObjective then
                titleWithoutObjectives = false
                local name = ObjectiveName(text)
                if (ownQuest and ownQuest[name] ~= false)
                    or (ownQuest == nil and activeObjectNames[name] == true) then return true end
            elseif index > 1 and ownQuest == nil and text and activeQuestTitles[text] then
                -- Some object tooltips supply their quest title as a plain line.
                ownQuest = activeQuestTitles[text]
            end
        end
    end
    return titleWithoutObjectives == true
end

local function HasQuestEvidence(guid, unit)
    if guid and guid == tooltipQuestGUID then return true end
    local name = Adapter.ReadName(unit)
    if name then
        IndexActiveQuests()
        if activeObjectNames and activeObjectNames[name] == false then return false end
    end
    local api = C_TooltipInfo
    if api then
        local tooltip = ReadTable(api.GetUnit, unit)
        local unitGUID = tooltip and Security.SafeString(tooltip.guid)
        -- The unit query is bound to this token even when its identity is hidden.
        if tooltip and (not guid or not unitGUID or unitGUID == guid) and TooltipShowsQuest(tooltip) then
            tooltipQuestGUID = guid
            return true
        end
        -- World-cursor tooltips can describe a different object than the soft target.
        if guid then
            tooltip = ReadTable(api.GetWorldCursor)
            local hoverGUID = tooltip and (Security.SafeString(tooltip.guid) or ReadIdentity("mouseover"))
            if hoverGUID == guid and not Security.IsSecretValue(tooltip.guid) and TooltipShowsQuest(tooltip) then
                tooltipQuestGUID = guid
                return true
            end
        end
    end
    -- A quest object can use the generic interact cursor without a loot flag.
    -- Require an exact name from an unfinished collection objective.
    return name ~= nil and activeObjectNames ~= nil and activeObjectNames[name] == true
end

function Adapter.ResetQuestEvidence()
    activeQuestTitles, activeObjectNames, tooltipQuestGUID = nil, nil, nil
    linkedQuestObjectives = nil
    linkedQuestCompletion = nil
end

local function HasCollectedBook(book)
    if ReadBoolean(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, book.questID) == true then return true end
    local ok, count = pcall(Item.GetCount, book.itemID, true)
    count = ok and Security.SafeNumber(count)
    return count and count > 0
end

function Adapter.Classify(guid, unit, showQuest)
    unit = unit or UNIT
    local objectID = guid and tonumber(guid:match("^GameObject%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-"))
    local book = libraryBooks and libraryBooks[objectID]
    if book then return "book", nil, HasCollectedBook(book) end

    local cursor, blocked = ReadCursor(unit)
    if objectID == FISHING_BOBBER then
        -- The native soft target can expose the bobber with a generic or missing cursor.
        if IsFishing() and ReadPlayerOwnership(unit) ~= false then return "bobber", blocked end
        return
    end
    local gathering = gatheringSkills[cursor]
    if gathering then
        if IsTrained(gathering) ~= false then return cursor, blocked end
        return
    end

    -- A fishing cursor alone can also represent another fishing interaction.
    if cursor == "bobber" then
        if IsFishing() and ReadPlayerOwnership(unit) == true then return "bobber", blocked end
        return
    end
    local knownChest = chests[objectID]
    local needed = QuestObjectNeeded(questObjectRelations and questObjectRelations[objectID])
    if knownChest and (needed == false or showQuest == false) then return "chest", blocked end
    if needed ~= nil then return "quest", blocked, not needed end
    if cursor == "quest" then return "quest", blocked end
    if ReadBoolean(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest, unit) == true
        or HasQuestEvidence(guid, unit) then
        return "quest", blocked
    end
    if knownChest or cursor == "chest" or ReadBoolean(UnitHasLootInteraction, unit) == true
        or ((cursor == nil or cursor == "interact")
            and not (questObjectRelations and questObjectRelations[objectID]) and HasChestName(unit)) then
        return "chest", blocked
    end
end
