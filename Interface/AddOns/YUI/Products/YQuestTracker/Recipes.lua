local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local Security = YUI.API.Security
local Recipes = {}
P.Recipes = Recipes

local pendingItems = {}

local function Public(value)
    if not Security.IsSecretValue(value) then return value end
end

local function Read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok then return Public(value) end
end

local function IsTable(value)
    return not Security.IsSecretValue(value) and type(value) == "table" and Security.CanAccessTable(value) ~= false
end

local function Integer(value)
    value = Public(value)
    if type(value) == "number" and value >= 0 and value < math.huge and value % 1 == 0 then return value end
end

local function ID(value)
    value = Integer(value)
    if value and value > 0 then return value end
end

local function Text(value)
    value = Public(value)
    if type(value) == "string" and value ~= "" then return value end
end

local function Format(format, fallback, ...)
    return Read(string.format, Text(format) or fallback, ...)
end

local function ItemName(itemID, previousItems)
    local api = _G.C_Item
    local name = Text(Read(api and api.GetItemNameByID, itemID))
    if name then return name end

    if pendingItems[itemID] == nil then
        local previous = previousItems[itemID]
        if previous == nil then
            local request = api and api.RequestLoadItemDataByID
            pendingItems[itemID] = true
            if type(request) ~= "function" or not pcall(request, itemID) then pendingItems[itemID] = false end
        else
            pendingItems[itemID] = previous
        end
    end
    if pendingItems[itemID] then return Text(_G.RETRIEVING_ITEM_INFO) end
    return Text(_G.UNKNOWN)
end

local function CurrencyInfo(currencyID)
    local api = _G.C_CurrencyInfo
    local info = Read(api and api.GetCurrencyInfo, currencyID)
    if IsTable(info) then return info end
end

local function ReagentIDs(reagent)
    if IsTable(reagent) then return ID(reagent.itemID), ID(reagent.currencyID) end
end

local function CountReagents(reagents, firstCurrency)
    local total = 0
    local countItem = _G.ItemUtil and _G.ItemUtil.GetCraftingReagentCount
    for index, reagent in ipairs(reagents) do
        local itemID, currencyID = ReagentIDs(reagent)
        local quantity
        if itemID then
            quantity = Integer(Read(countItem, itemID))
        elseif currencyID then
            local info = index == 1 and firstCurrency or CurrencyInfo(currencyID)
            quantity = info and Integer(info.quantity)
        end
        if not quantity then return end
        total = total + quantity
    end
    return total
end

local function ReadObjective(slot, modifying, previousItems)
    local reagents = slot.reagents
    if not IsTable(reagents) or not IsTable(reagents[1]) then return end

    local name, firstCurrency
    if modifying then
        local info = slot.slotInfo
        if IsTable(info) then name = Text(info.slotText) end
    else
        local itemID, currencyID = ReagentIDs(reagents[1])
        if itemID then
            name = ItemName(itemID, previousItems)
        elseif currencyID then
            firstCurrency = CurrencyInfo(currencyID)
            name = firstCurrency and Text(firstCurrency.name)
        end
    end
    if not name then return end

    local count, finished
    local variable = slot.variableQuantities
    if Security.IsSecretValue(variable) or (variable ~= nil and not IsTable(variable)) then
        return { text = name, finished = false }
    end
    if variable and #variable > 0 then
        local minimum, maximum = math.huge, 0
        for _, entry in ipairs(variable) do
            local quantity = IsTable(entry) and Integer(entry.quantity)
            if not quantity then return { text = name, finished = false } end
            minimum, maximum = math.min(minimum, quantity), math.max(maximum, quantity)
        end
        count = Format(_G.PROFESSIONS_TRACKER_REAGENT_RANGE_FORMAT, "%d–%d", minimum, maximum)
    else
        local required = Integer(slot.quantityRequired)
        local have = required and CountReagents(reagents, firstCurrency)
        if have then
            count = Format(_G.PROFESSIONS_TRACKER_REAGENT_COUNT_FORMAT, "%d/%d", have, required)
            finished = have >= required
        end
    end
    local text = count and Format(_G.PROFESSIONS_TRACKER_REAGENT_FORMAT, "%s %s", count, name)
    return { text = text or name, finished = finished == true }
end

local function ReadRecipe(api, recipeID, isRecraft, previousItems)
    local schematic = Read(api.GetRecipeSchematic, recipeID, isRecraft)
    if not IsTable(schematic) then schematic = nil end
    local title = schematic and Text(schematic.name)
    if not title then
        local info = Read(api.GetRecipeInfo, recipeID)
        title = IsTable(info) and Text(info.name)
    end
    if not title then return nil, true end

    local objectives = {}
    local slots = schematic and schematic.reagentSlotSchematics
    local types = _G.Enum and _G.Enum.CraftingReagentType
    if types and IsTable(slots) then
        for _, slot in ipairs(slots) do
            if IsTable(slot) and Public(slot.required) == true then
                local slotType = Public(slot.reagentType)
                local modifying = slotType == types.Modifying
                if modifying or slotType == types.Basic then
                    local objective = ReadObjective(slot, modifying, previousItems)
                    if objective then
                        if modifying then
                            table.insert(objectives, 1, objective)
                        else
                            objectives[#objectives + 1] = objective
                        end
                    end
                end
            end
        end
    end

    if isRecraft then title = Format(_G.PROFESSIONS_CRAFTING_FORM_RECRAFTING_HEADER, "%s", title) or title end
    return { key = isRecraft and -recipeID or recipeID, recipeID = recipeID, isRecraft = isRecraft,
        title = title, objectives = objectives }, not IsTable(slots)
end

local function AddRecipes(rows, api, isRecraft, previousItems)
    local tracked = Read(api.GetRecipesTracked, isRecraft)
    if not IsTable(tracked) or next(tracked) == nil then return false end

    local indices = {}
    for index, recipeID in pairs(tracked) do
        if ID(index) and ID(recipeID) then indices[#indices + 1] = index end
    end
    table.sort(indices)
    local needsSchematic = false
    for _, index in ipairs(indices) do
        local row, missing = ReadRecipe(api, tracked[index], isRecraft, previousItems)
        if row then rows[#rows + 1] = row end
        needsSchematic = needsSchematic or missing
    end
    return #indices > 0, needsSchematic
end

function Recipes:Read()
    local previousItems = pendingItems
    pendingItems = {}
    local rows = {}
    local api = _G.C_TradeSkillUI
    self.hasTracked, self.needsSchematic = false, false
    if api then
        local recrafts, waitRecrafts = AddRecipes(rows, api, true, previousItems)
        local crafts, waitCrafts = AddRecipes(rows, api, false, previousItems)
        self.hasTracked = recrafts or crafts
        self.needsSchematic = waitRecrafts or waitCrafts
    end
    return rows
end

function Recipes:HasTrackedRecipes()
    return self.hasTracked == true
end

function Recipes:OnItemDataLoad(itemID, success)
    itemID = ID(itemID)
    local pending = itemID and pendingItems[itemID]
    if pending == nil or (not success and not pending) then return false end
    if not success then pendingItems[itemID] = false end
    return true
end

function Recipes:NeedsSchematic()
    return self.needsSchematic == true
end

function Recipes:Reset()
    pendingItems = {}
    self.hasTracked = false
    self.needsSchematic = false
end

local function GetTrackedRecipe(api, row)
    if Security.InCombatLockdown() or not api or not IsTable(row) then return end
    local recipeID, isRecraft = ID(row.recipeID), Public(row.isRecraft)
    if recipeID and type(isRecraft) == "boolean" and Read(api.IsRecipeTracked, recipeID, isRecraft) == true then
        return recipeID, isRecraft
    end
end

function Recipes:Open(row)
    local api = _G.C_TradeSkillUI
    local recipeID, isRecraft = GetTrackedRecipe(api, row)
    if not recipeID or isRecraft then return false end
    local learned = Read(api.IsRecipeProfessionLearned, recipeID)
    if type(learned) ~= "boolean" then return false end

    if not _G.ProfessionsFrame then
        if not Security.SafeCall("YQuestTracker.LoadProfessions", _G.ProfessionsFrame_LoadUI)
            or not GetTrackedRecipe(api, row) then return false end
    end
    if learned then return (Security.SafeCall("YQuestTracker.OpenRecipe", api.OpenRecipe, recipeID)) end
    local inspect = _G.Professions and _G.Professions.InspectRecipe
    return (Security.SafeCall("YQuestTracker.InspectRecipe", inspect, recipeID))
end

function Recipes:Untrack(row)
    local api = _G.C_TradeSkillUI
    local recipeID, isRecraft = GetTrackedRecipe(api, row)
    if not recipeID then return false end
    return (Security.SafeCall("YQuestTracker.UntrackRecipe", api.SetRecipeTracked, recipeID, false, isRecraft))
end

function Recipes:Click(row)
    local chat, api = _G.ChatFrameUtil, _G.C_TradeSkillUI
    if Read(_G.IsModifiedClick, "CHATLINK") == true and chat and Read(chat.GetActiveWindow) then
        local id = IsTable(row) and ID(row.recipeID)
        local link = id and Text(Read(api and api.GetRecipeLink, id))
        return link and (Security.SafeCall("YQuestTracker.InsertRecipeLink", chat.InsertLink, link)) or false
    end
    if Read(_G.IsModifiedClick, "RECIPEWATCHTOGGLE") == true then return self:Untrack(row) end
    return self:Open(row)
end
