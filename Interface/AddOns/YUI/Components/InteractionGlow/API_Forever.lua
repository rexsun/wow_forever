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
-- 仅收录可独立拾取或开锁的箱子。任务专用容器仍由任务进度决定是否显示。
-- 数字 ID 来源与筛选说明见 Docs/Components/InteractionGlow/quest-object-relations.md。
local chests = {
    -- 野外宝箱、铁箍箱、秘银箱及阵营宝箱
    [2039] = true, [2843] = true, [2844] = true, [2845] = true, [2846] = true, [2847] = true,
    [2849] = true, [2850] = true, [2851] = true, [2852] = true, [2853] = true, [2854] = true,
    [2855] = true, [2856] = true, [2857] = true, [3714] = true, [3715] = true, [4095] = true,
    [4096] = true, [4148] = true, [4149] = true, [74447] = true, [74448] = true, [75293] = true,
    [75295] = true, [75296] = true, [75297] = true, [75298] = true, [75299] = true, [75300] = true,
    [105570] = true, [105571] = true, [105577] = true, [105578] = true, [105579] = true, [105580] = true,
    [105581] = true, [106318] = true, [106319] = true, [111095] = true, [131978] = true, [131979] = true,
    [153451] = true, [153453] = true, [153454] = true, [153455] = true, [153457] = true, [153458] = true,
    [153461] = true, [153462] = true, [153463] = true, [153464] = true, [153465] = true, [153468] = true,
    [153469] = true, [626718] = true, [626752] = true, [673725] = true,
    -- 提箱、练习锁箱及各级上锁的储物箱
    [123330] = true, [123331] = true, [123332] = true, [123333] = true, [178244] = true, [178245] = true,
    [178246] = true, [179486] = true, [179487] = true, [179488] = true, [179489] = true, [179490] = true,
    [179491] = true, [179492] = true, [179493] = true, [179494] = true, [179495] = true, [179496] = true,
    [179497] = true, [179498] = true,
    -- 武器、护甲、食品、零件和补给箱（不含同名陷阱）
    [3660] = true, [3661] = true, [3662] = true, [3689] = true, [3690] = true, [3691] = true,
    [3692] = true, [3693] = true, [3694] = true, [3695] = true, [3696] = true, [3697] = true,
    [3698] = true, [3699] = true, [3701] = true, [3702] = true, [3703] = true, [3704] = true,
    [3707] = true, [3708] = true, [3709] = true, [3710] = true, [3712] = true, [3713] = true,
    [3719] = true, [19019] = true, [19020] = true, [142191] = true, [153470] = true, [153471] = true,
    [153472] = true, [153473] = true, [176224] = true, [181085] = true,
    -- 特殊宝藏、竞技场和副本战利品箱
    [3642] = true, [19021] = true, [103821] = true, [141596] = true, [141979] = true, [142184] = true,
    [152608] = true, [152618] = true, [160836] = true, [160845] = true, [161495] = true, [169243] = true,
    [176944] = true, [179501] = true, [179516] = true, [179564] = true, [179697] = true, [179703] = true,
    [180690] = true, [180691] = true, [181074] = true, [181083] = true, [181366] = true,
    [179545] = true, -- local patch of this pack: The Prince's Chest
}
-- Local patch of this pack: Forever adds chests no list has yet. Whole nouns only: a mailbox also
-- ends in the Chinese "box".
local chestNames = {
    "chest$", "footlocker$", "strongbox$", "lockbox$", "coffer$",
    "箱子$", "寶箱$", "宝箱$", "提箱$", "保險箱$", "保险箱$", "儲物箱$", "储物箱$",
}
local function HasChestName(name)
    if not name then return false end
    name = name:lower()
    for _, pattern in ipairs(chestNames) do
        if name:find(pattern) then return true end
    end
    return false
end
-- 物体缓存中与容器同名的任务入口、场景装饰和陷阱。仍保留原生分类。
local skipInference = {
    [35] = true, [261] = true, [288] = true, [1561] = true, [1627] = true, [2734] = true,
    [2908] = true, [3239] = true, [3643] = true, [19878] = true, [32569] = true, [35251] = true,
    [50961] = true, [105176] = true, [112948] = true, [122088] = true, [123329] = true, [124072] = true,
    [130126] = true, [141980] = true, [144111] = true, [166872] = true, [175534] = true, [175535] = true,
    [175536] = true, [175537] = true, [175587] = true, [176225] = true, [176231] = true, [176304] = true,
    [176307] = true, [176308] = true, [176309] = true, [176317] = true, [177490] = true, [177544] = true,
    [177786] = true, [177790] = true, [177792] = true, [177794] = true, [178442] = true, [178464] = true,
    [178504] = true, [178646] = true, [179345] = true, [180024] = true, [180642] = true, [181238] = true,
    [181239] = true, [182076] = true, [611086] = true, [617935] = true, [639767] = true, [642320] = true,
    [642451] = true, [650928] = true, [656157] = true, [656789] = true, [658115] = true, [658116] = true,
    [658117] = true, [694477] = true,
}
local learnedChests
-- 只在当前会话保留反例，不把一次任务掉落写成永久排除。
local gathered, questLootOnly = {}, {}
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
    return name ~= nil and activeObjectNames ~= nil and activeObjectNames[name] == true, name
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

function Adapter.SetLearnedChests(ids)
    learnedChests = ids
end

-- 只缓存上一个名称的判断，避免光标更新时反复拆词。名称本身不写入账号。
local lastName, lastHint
local endings = {
    ["宝箱"] = "chest", ["寶箱"] = "chest", ["宝藏箱"] = "chest", ["寶藏箱"] = "chest",
    ["箱子"] = "pickup", ["提箱"] = "pickup", ["储物箱"] = "pickup", ["儲物箱"] = "pickup",
    ["锁箱"] = "pickup", ["鎖箱"] = "pickup",
    ["物资箱"] = "loot", ["物資箱"] = "loot", ["补给箱"] = "loot", ["補給箱"] = "loot",
    ["食品箱"] = "loot", ["武器箱"] = "loot", ["护甲箱"] = "loot", ["護甲箱"] = "loot",
    ["宝藏"] = "loot", ["寶藏"] = "loot", ["财宝"] = "loot", ["財寶"] = "loot",
    chest = "chest", footlocker = "chest", strongbox = "chest", lockbox = "pickup",
    crate = "loot", coffer = "loot",
}
local function ContainerHint(name)
    if not name or name == "箱子" then return end
    if name == lastName then return lastHint end
    lastName = name
    if name:byte(-1) >= 128 then
        -- 中文后缀为两个或三个 UTF-8 汉字。
        lastHint = endings[name:sub(-6)] or endings[name:sub(-9)]
    else
        local word = name:match(" (%a+)$")
        lastHint = word and endings[word:lower()]
    end
    return lastHint
end

-- 仅对候选物体的拾取事件调用。来源必须唯一且指向刚才的同一个实例。
function Adapter.CheckChestLoot(guid, objectID)
    if not (GetNumLootItems and GetLootSourceInfo and GetLootSlotInfo and GetLootSlotType)
        or ReadBoolean(IsFishingLoot) ~= false or IsFishing() then return false end
    local ok, count = pcall(GetNumLootItems)
    count = ok and Security.SafeNumber(count)
    if not count or count < 0 or count > 32 then return false end
    if count == 0 then return nil end -- LOOT_READY 可能早于槽位就绪
    local itemType = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or LOOT_SLOT_ITEM
    if not itemType then return false end
    local ordinary, hasItem = false, false
    for slot = 1, count do
        local read, slotType = pcall(GetLootSlotType, slot)
        slotType = read and Security.SafeNumber(slotType)
        if not slotType or slotType == 0 then return false end
        if slotType == itemType then
            local found, source, quantity, extra = pcall(GetLootSourceInfo, slot)
            if not found or Security.SafeString(source) ~= guid or Security.IsSecretValue(extra)
                or extra ~= nil or (Security.SafeNumber(quantity) or 0) <= 0 then return false end
            local valid, _, _, _, _, _, _, quest, questID = pcall(GetLootSlotInfo, slot)
            if not valid or Security.IsSecretValue(questID) then return false end
            quest = Security.SafeBoolean(quest)
            if quest == nil then return false end
            hasItem = true
            if not quest and (questID == nil or questID == 0) then ordinary = true end
        end
    end
    if hasItem and objectID then questLootOnly[objectID] = not ordinary or nil end
    return ordinary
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
    -- 采集结束时光标可能切回拾取。后续同 ID 不再参与宝箱推断。
    if objectID and (gathering or cursor == "bobber") then gathered[objectID] = true end
    if gathering then
        if IsTrained(gathering) ~= false then return cursor, blocked end
        return
    end

    -- A fishing cursor alone can also represent another fishing interaction.
    if cursor == "bobber" then
        if IsFishing() and ReadPlayerOwnership(unit) == true then return "bobber", blocked end
        return
    end
    local relations = questObjectRelations and questObjectRelations[objectID]
    local knownChest = chests[objectID]
    local eligible = not knownChest and objectID and objectID > 0 and not relations
        and not skipInference[objectID] and not gathered[objectID]
    if eligible and learnedChests then knownChest = learnedChests[objectID] == true end
    if knownChest and showQuest == false then return "chest", blocked end
    local needed = QuestObjectNeeded(relations)
    if knownChest and needed == false then return "chest", blocked end
    if needed ~= nil then return "quest", blocked, not needed end
    if cursor == "quest" then return "quest", blocked end
    if ReadBoolean(C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest, unit) == true then
        return "quest", blocked
    end
    local related, name = HasQuestEvidence(guid, unit)
    if related then return "quest", blocked end
    if knownChest then return "chest", blocked end
    local hint = eligible and (cursor == "interact" or cursor == "pickup") and ContainerHint(name)
    -- 纯任务掉落后仍可复核下一次开箱，但不再仅凭名称或拾取光标点亮。
    if eligible and questLootOnly[objectID] then
        return nil, nil, nil, (cursor == "chest" or hint) and objectID
    end
    if cursor == "chest" then return "chest", blocked, nil, eligible and objectID end
    if gathered[objectID] then return end
    if eligible and (cursor == nil or cursor == "interact") and HasChestName(name) then
        return "chest", blocked, nil, objectID
    end
    if hint == "chest" or (hint == "pickup" and cursor == "pickup") then
        return "chest", blocked, nil, objectID
    end
    -- 原生拾取标记也可能来自采集点，单凭这个标记不能永久学习。
    if ReadBoolean(UnitHasLootInteraction, unit) == true then
        return "chest", blocked, nil, hint and objectID
    end
    if hint then return nil, nil, nil, objectID end
end
