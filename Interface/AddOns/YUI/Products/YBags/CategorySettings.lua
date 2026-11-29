local YUI = _G.YUI
local B = YUI and YUI.YBags
if not B then return end

local C, G, A = B.Classification, YUI.GUI2, YUI.API.Bags
local Rules = {}
B.CategorySettings = Rules
local Draft = {}
Draft.__index = Draft
local limits = C.ruleLimits
local function T(key) return B:T(key) end
local function Trim(text) return text:match("^%s*(.-)%s*$") end
local function PublicText(text) return (text:gsub("|", "||")) end
local function RuleName(rule) return type(rule.name) == "string" and rule.name ~= "" and rule.name or rule.id end
local function Equal(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key, value in pairs(a) do if not Equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

function Rules:NewDraft(config)
    local base = B:Copy(config.rules)
    local original, originalByID = C:OrderRules(base, true), {}
    for _, rule in ipairs(original) do originalByID[rule.id] = rule end
    return setmetatable({
        config = config, base = base, original = original, originalByID = originalByID,
        rules = C:OrderRules(B:Copy(config.rules), true),
        baseline = C:Compile(config.rules), pendingItems = {}, currentItems = {}, deleted = {},
    }, Draft)
end

function Draft:Find(id)
    for index, rule in ipairs(self.rules) do if rule.id == id then return rule, index end end
end

function Draft:Add(item)
    if #self.rules >= limits.rules then return nil end
    local id
    repeat
        Rules.serial = (Rules.serial or 0) + 1
        id = "rule-" .. time() .. "-" .. Rules.serial
    until not self:Find(id) and not self.deleted[id]
    local last = self.rules[#self.rules]
    local lowest = last and tonumber(last.priority) or 0
    if lowest ~= lowest then lowest = 0 end
    local priority = last and math.min(0, lowest - 1) or 0
    if last and priority >= lowest then
        for index, entry in ipairs(self.rules) do entry.priority = #self.rules - index + 1 end
        priority = 0
    end
    local rule = {
        id = id, name = item and item.name or T("rules.new"),
        section = "other", enabled = true, priority = priority, order = 0,
    }
    if item then
        local section = C:Classify(item, self.config, self.baseline, true)
        if not C:IsFixedItemCategory(item) and section ~= "junk" and section ~= "recent" then rule.section = section end
        local key = tostring(item.itemID)
        self.pendingItems[key] = id
        self.currentItems[key] = self.config.manual[key]
    end
    self.rules[#self.rules + 1] = rule
    return rule
end

function Draft:Move(id, delta)
    local rule, index = self:Find(id)
    local nextIndex = index and index + delta
    local other = nextIndex and self.rules[nextIndex]
    if not other then return false end
    self.rules[index], self.rules[nextIndex] = other, rule
    -- Explicit ordering is independent of the group's display order.
    for rank, entry in ipairs(self.rules) do entry.priority = #self.rules - rank end
    return true
end

function Draft:Remove(id)
    local _, index = self:Find(id)
    if not index then return end
    table.remove(self.rules, index)
    self.deleted[id] = true
    for key, target in pairs(self.pendingItems) do
        if target == id then self.pendingItems[key], self.currentItems[key] = nil, nil end
    end
    return self.rules[index] or self.rules[index - 1]
end

function Draft:IsDirty()
    return next(self.pendingItems) ~= nil or not Equal(self.rules, self.original)
end

local function DisplayGroup(rule)
    return rule.name or rule.id
end

function Draft:ValidateGroups()
    local groups = {}
    for _, rule in ipairs(self.rules) do
        local group = DisplayGroup(rule)
        local old = self.originalByID[rule.id]
        local unchanged = old and old.section == rule.section and DisplayGroup(old) == group
        if not unchanged and rule.section == "equipment" and C:IsFixedGearGroup(group) then
            return false, "rules.ui.reserved_name"
        end
        local names = groups[rule.section] or {}
        groups[rule.section] = names
        local previous = names[group]
        if previous ~= nil and (not previous or not unchanged) then return false, "rules.ui.duplicate_name" end
        names[group] = unchanged == true
    end
    return true
end

function Draft:CanSave()
    if A.InCombat() then return false, "rules.ui.combat" end
    if B:GetConfig() ~= self.config or not Equal(self.base, self.config.rules) then return false, "rules.ui.stale" end
    for key in pairs(self.base) do
        if type(key) ~= "number" or key < 1 or key > #self.original or key % 1 ~= 0 then return false, "rules.ui.invalid" end
    end
    if #self.original ~= #self.base then return false, "rules.ui.invalid" end
    for _, rule in ipairs(self.rules) do
        if not C:ValidateRuleFields(rule) then return false, "rules.ui.invalid" end
    end
    for key in pairs(self.pendingItems) do
        if self.config.manual[key] ~= self.currentItems[key] then return false, "rules.ui.stale" end
    end
    if not self:IsDirty() then return false end
    return self:ValidateGroups()
end

function Draft:Save()
    local ready, errorKey = self:CanSave()
    if not ready then return false, errorKey end
    local config = self.config
    config.rules = B:Copy(self.rules)
    if next(self.deleted) then
        for key, id in pairs(config.manual) do if self.deleted[id] then config.manual[key] = nil end end
    end
    for key, id in pairs(self.pendingItems) do config.manual[key] = id end
    B:ConfigChanged()
    return true
end

function Rules:Assign(config, itemID, target)
    if A.InCombat() or B:GetConfig() ~= config then return false end
    local key = tostring(itemID)
    if config.manual[key] == target then return false end
    if target then
        local valid
        for _, rule in ipairs(config.rules) do
            if rule.id == target and rule.enabled ~= false and C:ValidateRuleFields(rule) then valid = true; break end
        end
        if not valid then return false end
    end
    config.manual[key] = target
    B:ConfigChanged()
    return true
end

local function CarriedItems()
    local items = {}
    if not B.active or A.InCombat() then return items end
    for _, bag in pairs(B.Model.bags) do
        if bag.kind == "bags" and bag.space ~= "keyring" then
            for _, item in pairs(bag.slots) do items[#items + 1] = item end
        end
    end
    return items
end

function Draft:Preview(rule, items, baselineRoutes)
    local rows, matched, conflicts, moved = {}, 0, 0, 0
    if not rule then return rows, matched, conflicts, moved end
    local selected, previous = C:PrepareRule(rule), self.baseline.byID[rule.id]
    local compiled = C:Compile(self.rules)
    local committedManual = self.config.manual
    local previewConfig = {
        favorites = self.config.favorites,
        manual = setmetatable({}, {__index = function(_, key)
            local current = committedManual[key]
            return self.pendingItems[key] or (not self.deleted[current] and current or nil)
        end}),
    }
    for _, item in ipairs(items or CarriedItems()) do
        local key = tostring(item.itemID)
        local manual = previewConfig.manual[key]
        local hit = selected and C:CompiledRuleMatches(selected, item)
        if hit or manual == rule.id or committedManual[key] == rule.id
            or previous and C:CompiledRuleMatches(previous, item) then
            local section, group, order, winner, reason = C:Classify(item, previewConfig, compiled, true)
            local previousRoute = baselineRoutes and baselineRoutes[item]
            local beforeSection, beforeGroup, beforeOrder
            if previousRoute then
                beforeSection, beforeGroup, beforeOrder = previousRoute[1], previousRoute[2], previousRoute[3]
            else
                beforeSection, beforeGroup, beforeOrder = C:Classify(item, self.config, self.baseline, true)
                if baselineRoutes then baselineRoutes[item] = {beforeSection, beforeGroup, beforeOrder} end
            end
            local conflict = (hit or manual == rule.id) and winner ~= rule.id
            local recent = self.config.showRecentItems~=false and item.new and not C:IsFixedItemCategory(item)
            local changed = section ~= beforeSection or group ~= beforeGroup or order ~= beforeOrder
            rows[#rows + 1] = {
                item = item, section = section, group = group, winner = winner, recent = recent,
                reason = reason or (manual and "stale_manual" or "default"),
                hit = hit, conflict = conflict, changed = changed,
            }
            if hit or manual == rule.id then matched = matched + 1 end
            if conflict then conflicts = conflicts + 1 end
            if changed then moved = moved + 1 end
        end
    end
    table.sort(rows, function(a, b)
        if a.conflict ~= b.conflict then return a.conflict == true end
        local x, y = a.item, b.item
        if x.name ~= y.name then return (x.name or "") < (y.name or "") end
        if x.bag ~= y.bag then return (x.bag or 0) < (y.bag or 0) end
        return (x.slot or 0) < (y.slot or 0)
    end)
    return rows, matched, conflicts, moved
end

local function FindOption(options, value)
    for _, entry in ipairs(options) do if entry.value == value then return entry.text end end
end
local subclassOptions = {}
local function Subclasses(classID)
    if subclassOptions[classID] then return subclassOptions[classID] end
    local list = {{value = -1, text = T("rules.ui.whole_class")}}
    local getter = C_Item and C_Item.GetItemSubClassInfo
    if getter then
        for id = 0, 63 do
            local ok, name = pcall(getter, classID, id)
            name = ok and YUI.API.Security.SafeString(name)
            if name and name ~= "" then list[#list + 1] = {value = id, text = name} end
        end
    end
    subclassOptions[classID] = list
    return list
end

local function CurrentTypes(rule)
    if type(rule.types) == "table" and #rule.types > 0 then return rule.types end
    local classID = tonumber(rule.classID)
    if classID then return {{classID = classID}} end
    return {}
end

local function TypeName(classes, entry)
    if type(entry) ~= "table" or type(entry.classID) ~= "number" then return T("rules.ui.invalid") end
    local class = FindOption(classes, entry.classID) or ("#" .. entry.classID)
    if entry.subClassID == nil then return class end
    local sub = FindOption(Subclasses(entry.classID), entry.subClassID) or ("#" .. entry.subClassID)
    return class .. " / " .. sub
end

local function Quality(id)
    return _G["ITEM_QUALITY" .. id .. "_DESC"] or tostring(id)
end
local function Summary(rule, classes)
    local parts = {}
    local types = CurrentTypes(rule)
    if types[1] then parts[#parts + 1] = TypeName(classes, types[1]) .. (#types > 1 and " +" .. (#types - 1) or "") end
    if type(rule.contains) == "string" and rule.contains ~= "" then parts[#parts + 1] = T("rules.contains") .. " " .. PublicText(rule.contains) end
    if type(rule.exclude) == "string" and rule.exclude ~= "" then parts[#parts + 1] = T("rules.exclude") .. " " .. PublicText(rule.exclude) end
    local level = tonumber(rule.minLevel)
    if level and level > 0 then parts[#parts + 1] = T("rules.ui.level_summary"):format(level) end
    if rule.quality ~= nil then parts[#parts + 1] = Quality(rule.quality) end
    if type(rule.equipLoc) == "string" and rule.equipLoc ~= "" then parts[#parts + 1] = _G[rule.equipLoc] or PublicText(rule.equipLoc) end
    if rule.binding == "unboundBoe" then parts[#parts + 1] = T("rules.ui.unbound_boe") end
    if type(rule.itemIDs) == "table" and #rule.itemIDs > 0 then
        parts[#parts + 1] = T("rules.ui.item_count"):format(#rule.itemIDs)
    end
    return #parts > 0 and table.concat(parts, " · ") or T("rules.ui.manual_only")
end

local equipSlots = {
    "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND", "INVTYPE_SHIELD",
    "INVTYPE_HOLDABLE", "INVTYPE_HEAD", "INVTYPE_NECK", "INVTYPE_SHOULDER", "INVTYPE_CLOAK", "INVTYPE_CHEST",
    "INVTYPE_ROBE", "INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET", "INVTYPE_FINGER",
    "INVTYPE_TRINKET", "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC", "INVTYPE_BODY", "INVTYPE_TABARD",
}
local function NumberField(text, min, max, integer)
    text = Trim(text)
    if text == "" then return nil, true end
    local number = tonumber(text)
    return number, number ~= nil and number >= min and number <= max and (not integer or number == math.floor(number))
end
local function ParseIDs(text)
    local list, seen = {}, {}
    for token in text:gsub("，", ","):gmatch("[^,%s]+") do
        if not token:match("^%d+$") then return nil, false end
        local id, valid = NumberField(token, 1, limits.itemID, true)
        if not valid or id == nil then return nil, false end
        if not seen[id] then
            seen[id] = true
            list[#list + 1] = id
            if #list > limits.itemIDs then return nil, false end
        end
    end
    return #list > 0 and list or nil, true
end

local function Label(parent, text, secondary)
    local label = G:CreateText(parent, text, secondary and 12 or 13,
        secondary and "color.text.secondary" or "color.text.primary")
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end
local function Place(frame, parent, x, y, width)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    if width then frame:SetWidth(width) end
end
local function Button(parent, key, callback, tone)
    return G.Form:CreateButton(parent, {text = T(key), height = 26, tone = tone or "default", onClick = callback})
end
local function Tooltip(widget, text)
    if not text or text == "" then return end
    GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
    GameTooltip:SetText(text, nil, nil, nil, nil, true)
    GameTooltip:Show()
end

local rulePageSize, previewPageSize = 4, 9
local function BuildPanel(parent)
    local panel = G:CreateFrame(parent, {hidden = true})
    panel.left, panel.right = G:CreateFrame(panel), G:CreateFrame(panel)
    local left, right = panel.left, panel.right
    local editor = G:CreateFrame(left)
    panel.advanced = G:CreateScrollFrame(editor, {height = 132})
    panel.editor, panel.fields, panel.classes = editor, {}, A.ClassOptions()
    local classes, fields = panel.classes, panel.fields
    local sections, qualities, slots = {}, {{value = -1, text = T("rules.all")}}, {{value = "", text = T("rules.all")}}
    for _, id in ipairs(C.ruleSections) do sections[#sections + 1] = {value = id, text = T("section." .. id)} end
    for id = 0, 7 do qualities[#qualities + 1] = {value = id, text = Quality(id)} end
    for _, id in ipairs(equipSlots) do slots[#slots + 1] = {value = id, text = _G[id] or id} end
    local function Current() return panel.draft and panel.draft:Find(panel.selected) end
    local function Set(key, value)
        local rule = Current()
        if not rule or rule[key] == value then return end
        rule[key] = value
        panel:Refresh()
    end
    local function Field(key, title, widget)
        fields[key] = {label = Label(editor, T(title), true), widget = widget}
        return widget
    end
    local function Edit(key, title, parser, placeholder, max)
        local widget = G.Form:CreateEditBox(editor, {
            height = 26, placeholder = placeholder,
            onChange = function(_, text)
                local rule = Current()
                if not rule then return end
                local value, valid = parser(text)
                panel.invalid[key] = not valid or nil
                if valid and not Equal(value, rule[key]) then
                    Set(key, value)
                else
                    panel:UpdateActions()
                end
            end,
        })
        widget:SetMaxLetters(max or 160)
        widget:SetScript("OnEnterPressed", function(control) control:ClearFocus() end)
        widget:SetScript("OnEscapePressed", function(control) panel:LoadEditor(); control:ClearFocus() end)
        return Field(key, title, widget)
    end
    local function Dropdown(key, title, options, setter, placeholder)
        return Field(key, title, G.Form:CreateDropdown(editor, {
            height = 26, options = options, set = setter, placeholder = placeholder, autoWidth = false,
        }))
    end
    local function TextField(text) return text, true end
    Edit("name", "rules.name", function(text)
        text = Trim(text)
        return text, text ~= ""
    end)
    Dropdown("section", "rules.section", sections, function(value) Set("section", value) end)
    Dropdown("any", "rules.ui.match", {
        {value = "all", text = T("rules.ui.match_all")}, {value = "any", text = T("rules.any")},
    }, function(value) Set("any", value == "any") end)
    Edit("order", "rules.order", function(text)
        local value, valid = NumberField(text, -1000000, 1000000)
        return value or 0, valid
    end)
    Edit("contains", "rules.contains", TextField)
    Edit("exclude", "rules.exclude", TextField)
    Dropdown("quality", "rules.quality", qualities, function(value) Set("quality", value ~= -1 and value or nil) end)
    Edit("minLevel", "rules.level", function(text) return NumberField(text, 0, 1000000) end)
    Dropdown("equipLoc", "rules.equip", slots, function(value) Set("equipLoc", value) end)
    Dropdown("binding", "rules.ui.binding", {
        {value = "", text = T("rules.all")}, {value = "unboundBoe", text = T("rules.ui.unbound_boe")},
    }, function(value) Set("binding", value ~= "" and value or nil) end)
    Dropdown("typeClass", "rules.ui.class", classes, function(value)
        panel.typeClass = value
        panel.typeSub = -1
        fields.typeSub.widget:SetValue(-1, true)
        fields.typeSub.widget:SetDisabled(false)
        panel.typeAdd:SetEnabled(Current() ~= nil)
    end, T("rules.ui.pick_class"))
    Dropdown("typeSub", "rules.ui.subclass", function()
        return panel.typeClass and Subclasses(panel.typeClass) or {}
    end, function(value) panel.typeSub = value end, T("rules.ui.whole_class"))
    Dropdown("types", "rules.ui.selected_types", function()
        local options, rule = {}, Current()
        if rule then
            for index, entry in ipairs(CurrentTypes(rule)) do options[#options + 1] = {value = index, text = TypeName(classes, entry)} end
        end
        return options
    end, function(index)
        local rule = Current()
        if not rule then return end
        local types = B:Copy(CurrentTypes(rule))
        if not types[index] then return end
        table.remove(types, index)
        rule.classID, rule.types = nil, #types > 0 and types or nil
        fields.types.widget:SetValue(nil, true)
        panel:Refresh()
    end, T("rules.ui.remove_type"))
    Edit("itemIDs", "rules.ui.item_ids", ParseIDs, T("rules.ui.item_ids_hint"), 768)

    panel.typeAdd = Button(editor, "rules.ui.add_type", function()
        local rule = Current()
        if not rule or not panel.typeClass then return end
        local types = B:Copy(CurrentTypes(rule))
        local subClass = panel.typeSub ~= -1 and panel.typeSub or nil
        for index = #types, 1, -1 do
            local entry = types[index]
            if entry.classID == panel.typeClass then
                if entry.subClassID == nil or entry.subClassID == subClass then return end
                if subClass == nil then table.remove(types, index) end
            end
        end
        if #types >= limits.types then B:Notify("rules.ui.type_limit", limits.types); return end
        types[#types + 1] = {classID = panel.typeClass, subClassID = subClass}
        rule.types, rule.classID = types, nil
        panel:Refresh()
    end)
    panel.more = Button(editor, "rules.ui.more", function()
        panel.showAdvanced = not panel.showAdvanced
        panel:LayoutFooter()
    end)

    panel.title = Label(left, T("rules.custom"))
    panel.hint = Label(left, T("rules.ui.priority_hint"), true)
    panel.hint:SetWordWrap(true)
    panel.add = Button(left, "rules.add", function()
        if not panel.draft or next(panel.invalid) then return end
        local rule = panel.draft:Add()
        if rule then panel:Select(rule.id) end
    end)
    panel.up = Button(left, "rules.ui.up", function()
        if panel.draft:Move(panel.selected, -1) then panel:Select(panel.selected) end
    end)
    panel.down = Button(left, "rules.ui.down", function()
        if panel.draft:Move(panel.selected, 1) then panel:Select(panel.selected) end
    end)
    panel.rulePageText = Label(left, "", true)
    panel.previousRules = Button(left, "rules.ui.previous", function() panel.rulePage = panel.rulePage - 1; panel:DrawRules() end)
    panel.nextRules = Button(left, "rules.ui.next", function() panel.rulePage = panel.rulePage + 1; panel:DrawRules() end)
    panel.ruleRows = {}
    for index = 1, rulePageSize do
        local row = G:CreateFrame(left)
        row.enabled = G.Form:CreateCheckbox(row, {width = 22, height = 24, set = function(value)
            if not row.rule or not panel.draft then return end
            row.rule.enabled = value == true
            panel:Refresh()
        end})
        row.enabled:SetPoint("LEFT", 1, 0)
        row.button = G.Form:CreateButton(row, {tone = "default", height = 37, onClick = function()
            if row.rule and not next(panel.invalid) then panel:Select(row.rule.id) end
        end})
        row.button:SetPoint("LEFT", 26, 0)
        row.button.text:Hide()
        row.title = Label(row.button, "")
        row.summary = Label(row.button, "", true)
        row.button:HookScript("OnEnter", function() Tooltip(row.button, row.full) end)
        row.button:HookScript("OnLeave", function() if GameTooltip:IsOwned(row.button) then GameTooltip:Hide() end end)
        panel.ruleRows[index] = row
    end
    panel.emptyRules = Label(left, T("rules.empty"), true)
    panel.delete = Button(editor, "rules.delete", function()
        local draft, rule = panel.draft, Current()
        if not rule then return end
        YUI.Settings:ShowConfirmPopup(T("rules.delete_confirm"):format(PublicText(RuleName(rule))), function()
            if panel.draft ~= draft or B:GetConfig() ~= draft.config then return end
            local nextRule = draft:Remove(rule.id)
            panel:Select(nextRule and nextRule.id)
        end, {titleText = T("action.confirm"), acceptTone = "danger"})
    end, "danger")
    panel.save = Button(left, "rules.ui.save", function()
        if not panel.draft or next(panel.invalid) then return end
        local ok, reason = panel.draft:Save()
        if ok then panel:Reset(panel.selected)
        elseif reason then panel.status:SetText(T(reason)) end
    end, "accent")
    panel.cancel = Button(left, "action.cancel", function() panel:Reset(panel.selected) end)
    panel.status = Label(left, "", true)
    panel.status:SetWordWrap(true)

    panel.previewTitle = Label(right, T("rules.ui.inventory_preview"))
    panel.previewSummary = Label(right, "", true)
    panel.previewSummary:SetWordWrap(true)
    panel.refresh = Button(right, "rules.ui.refresh", function() panel.inventory = nil; panel:Refresh() end)
    panel.previousPreview = Button(right, "rules.ui.previous", function() panel.previewPage = panel.previewPage - 1; panel:DrawPreview() end)
    panel.nextPreview = Button(right, "rules.ui.next", function() panel.previewPage = panel.previewPage + 1; panel:DrawPreview() end)
    panel.previewPageText = Label(right, "", true)
    panel.previewRows = {}
    for index = 1, previewPageSize do
        local row = G:CreateFrame(right, {mouse = true})
        row.icon = G:CreateTexture(row, nil, "ARTWORK")
        row.icon:SetSize(25, 25); row.icon:SetPoint("LEFT", 4, 0)
        row.title = Label(row, "")
        row.route = Label(row, "", true)
        row:SetScript("OnEnter", function()
            if not row.entry then return end
            if row.entry.item.link then
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(row.entry.item.link)
                GameTooltip:AddLine(row.full, 1, 1, 1, true)
                GameTooltip:Show()
            else
                Tooltip(row, row.full)
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip:IsOwned(row) then GameTooltip:Hide() end end)
        panel.previewRows[index] = row
    end

    function panel:LoadEditor()
        self.invalid = {}
        local rule = Current()
        self.editor:SetShown(rule ~= nil)
        if not rule then return end
        local values = {
            name = rule.name or rule.id, section = rule.section, any = rule.any and "any" or "all",
            order = rule.order or 0, contains = rule.contains, exclude = rule.exclude, quality = rule.quality or -1,
            minLevel = rule.minLevel, equipLoc = rule.equipLoc or "", binding = rule.binding or "",
            itemIDs = C:ValidateRuleFields(rule) and rule.itemIDs and table.concat(rule.itemIDs, ", "),
            typeClass = self.typeClass, typeSub = self.typeSub,
        }
        for key, entry in pairs(fields) do entry.widget:SetValue(values[key], true) end
        fields.typeSub.widget:SetDisabled(self.typeClass == nil)
        self.typeAdd:SetEnabled(self.typeClass ~= nil)
    end
    function panel:Select(id)
        local rule, index = self.draft:Find(id)
        self.selected = rule and rule.id
        self.rulePage = index and math.ceil(index / rulePageSize) or 1
        self.previewPage = 1
        self.typeClass, self.typeSub = nil, -1
        self:LoadEditor()
        if self.LayoutFooter then self:LayoutFooter() end
        self:Refresh()
    end
    function panel:DrawRules()
        local rules = self.draft.rules
        local pages = math.max(1, math.ceil(#rules / rulePageSize))
        self.rulePage = math.min(pages, self.rulePage)
        self.rulePageText:SetText(T("rules.ui.page"):format(self.rulePage, pages))
        self.previousRules:SetEnabled(self.rulePage > 1); self.nextRules:SetEnabled(self.rulePage < pages)
        self.emptyRules:SetShown(#rules == 0)
        for index, row in ipairs(self.ruleRows) do
            local rank = (self.rulePage - 1) * rulePageSize + index
            local rule = rules[rank]
            row.rule = rule
            row:SetShown(rule ~= nil)
            if rule then
                local name = ("%d. %s"):format(rank, PublicText(RuleName(rule)))
                local summary = T("section." .. rule.section) .. " · " .. Summary(rule, classes)
                row.title:SetText(name); row.summary:SetText(summary)
                row.full = name .. "\n" .. summary
                row.button:SetSelected(rule.id == self.selected)
                row.enabled:SetValue(rule.enabled ~= false, true)
            end
        end
    end
    function panel:DrawPreview()
        local rows = self.preview
        local pages = math.max(1, math.ceil(#rows / previewPageSize))
        self.previewPage = math.min(pages, self.previewPage)
        self.previewPageText:SetText(T("rules.ui.page"):format(self.previewPage, pages))
        self.previousPreview:SetEnabled(self.previewPage > 1); self.nextPreview:SetEnabled(self.previewPage < pages)
        for index, row in ipairs(self.previewRows) do
            local entry = rows[(self.previewPage - 1) * previewPageSize + index]
            row.entry = entry
            row:SetShown(entry ~= nil)
            if entry then
                local icon = entry.item.icon or 134400
                row.icon:SetTexture(icon)
                local section = T("section." .. entry.section)
                local group = B.Appearance:GroupText(entry.group)
                if entry.winner and group == entry.group then group = PublicText(group) end
                local route = group == "" and section or section .. " / " .. group
                local reason = T("rules.ui.reason_" .. entry.reason)
                if entry.recent then route = T("rules.ui.recent_then"):format(route) end
                if entry.conflict then reason = T("rules.ui.conflict"):format(reason) end
                row.title:SetText(PublicText(entry.item.name or tostring(entry.item.itemID)))
                row.full = route .. " · " .. reason
                row.route:SetText(row.full)
                local color = entry.conflict and "color.text.accent" or "color.text.secondary"
                G:SetTextColorKey(row.route, color)
            end
        end
    end
    function panel:UpdateActions()
        local rule, index = self.draft:Find(self.selected)
        local valid = not next(self.invalid)
        local ready, reasonKey = self.draft:CanSave()
        self.save:SetEnabled(valid and ready == true)
        self.cancel:SetEnabled(not valid or self.draft:IsDirty() or reasonKey == "rules.ui.stale")
        self.add:SetEnabled(valid and #self.draft.rules < limits.rules)
        self.up:SetEnabled(valid and rule ~= nil and index > 1)
        self.down:SetEnabled(valid and rule ~= nil and index < #self.draft.rules)
        self.delete:SetEnabled(rule ~= nil)
        local typeCount = rule and #CurrentTypes(rule) or 0
        fields.types.widget:SetDisabled(typeCount == 0)
        fields.types.label:SetText(T("rules.ui.selected_types_count"):format(typeCount))
        local message = not valid and T("rules.ui.invalid") or reasonKey and T(reasonKey)
            or self.draft:IsDirty() and T("rules.ui.unsaved") or ""
        self.status:SetText(message)
    end
    function panel:Refresh()
        if not self.draft then return end
        self:DrawRules()
        local model, readable = B.Model, B.active and not A.InCombat()
        if not self.inventory or self.modelRevision ~= model.revision or self.modelBags ~= model.bags or self.readable ~= readable then
            self.inventory = CarriedItems()
            self.baselineRoutes = nil
            self.modelRevision, self.modelBags, self.readable = model.revision, model.bags, readable
        end
        local classified = B.Stats.classified
        if not self.baselineRoutes or self.classified ~= classified then
            self.baselineRoutes, self.classified = {}, classified
        end
        local rule = Current()
        local preview, matched, conflicts, moved = self.draft:Preview(rule, self.inventory, self.baselineRoutes)
        self.preview = preview
        local summary = T("rules.ui.preview_counts"):format(matched, moved, conflicts)
        if not rule then summary = T("rules.empty")
        elseif not readable then summary = T(A.InCombat() and "rules.ui.combat" or "rules.ui.no_inventory")
        elseif #self.inventory == 0 then summary = T("rules.ui.no_inventory")
        end
        self.previewSummary:SetText(summary)
        self:DrawPreview()
        self:UpdateActions()
    end
    function panel:Reset(selected, config)
        config = config or B:GetConfig()
        self.draft = Rules:NewDraft(config)
        self.inventory = nil
        local first = self.draft.rules[1]
        self:Select(self.draft:Find(selected) and selected or first and first.id)
    end
    function panel:Discard()
        self.selected, self.draft, self.inventory, self.modelBags, self.baselineRoutes = nil, nil, nil, nil, nil
        self.preview = {}
        for _, entry in pairs(fields) do
            if GameTooltip:IsOwned(entry.widget) then GameTooltip:Hide() end
            if entry.widget.ClearFocus then entry.widget:ClearFocus() end
        end
        local anchor = G.DropdownFrame and G.DropdownFrame.anchor
        if anchor then
            for _, entry in pairs(fields) do
                if anchor == entry.widget then G:CloseDropdown(false); break end
            end
        end
        for _, row in ipairs(self.ruleRows) do
            if GameTooltip:IsOwned(row.button) then GameTooltip:Hide() end
            row.rule = nil
        end
        for _, row in ipairs(self.previewRows) do
            if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
            row.entry = nil
        end
    end
    local function RefreshCombatState() panel:Refresh() end
    panel:SetScript("OnHide", function(self)
        YUI.Event:OffOwner(self)
        self:Discard()
    end)
    panel:SetScript("OnShow", function(self)
        YUI.Event:On("PLAYER_REGEN_DISABLED", RefreshCombatState, self)
        YUI.Event:On("PLAYER_REGEN_ENABLED", RefreshCombatState, self)
        Rules:Activate(self)
    end)
    return panel
end

local function LayoutPanel(panel, width)
    local left, right, editor = panel.left, panel.right, panel.editor
    local stacked = width < 640
    local leftWidth = stacked and width or math.floor(width * .57)
    local rightWidth = stacked and width or width - leftWidth - 22
    local buttonWidth = math.floor((leftWidth - 16) / 3)
    Place(left, panel, 0, 0, leftWidth)
    Place(panel.title, left, 0, 3, leftWidth - buttonWidth - 12)
    Place(panel.add, left, leftWidth - buttonWidth, 0, buttonWidth)
    Place(panel.hint, left, 0, 34, leftWidth)
    local listY = 39 + math.max(18, panel.hint:GetStringHeight())
    for index, row in ipairs(panel.ruleRows) do
        Place(row, left, 0, listY + (index - 1) * 41, leftWidth)
        row:SetHeight(37)
        row.button:SetWidth(leftWidth - 26)
        Place(row.title, row.button, 8, 3, leftWidth - 42)
        Place(row.summary, row.button, 8, 19, leftWidth - 42)
    end
    Place(panel.emptyRules, left, 4, listY + 4, leftWidth - 8)
    local listBottom = listY + #panel.ruleRows * 41
    local separatePriority = leftWidth < 320
    local navWidth = math.min(76, math.floor(leftWidth / 5))
    Place(panel.previousRules, left, 0, listBottom, navWidth)
    Place(panel.rulePageText, left, navWidth + 6, listBottom + 4, 45)
    Place(panel.nextRules, left, navWidth + 50, listBottom, navWidth)
    local priorityY = listBottom + (separatePriority and 30 or 0)
    Place(panel.up, left, leftWidth - navWidth * 2 - 6, priorityY, navWidth)
    Place(panel.down, left, leftWidth - navWidth, priorityY, navWidth)

    local editorY = priorityY + 38
    Place(editor, left, 0, editorY, leftWidth)
    local pairWidth = math.floor((leftWidth - 12) / 2)
    local basic = {{"name", "section"}, {"typeClass", "typeSub"}, {"types", "typeAdd"}}
    local advanced = {{"any", "order"}, {"contains", "exclude"}, {"quality", "minLevel"}, {"equipLoc", "binding"}, {"itemIDs"}}
    local function PlaceFields(container, rows, available)
        local half = math.floor((available - 12) / 2)
        for index, row in ipairs(rows) do
            local y = (index - 1) * 46
            for column, key in ipairs(row) do
                local x = (column - 1) * (half + 12)
                local fieldWidth = #row == 1 and available or half
                local field = panel.fields[key]
                if field then
                    field.label:SetParent(container)
                    field.widget:SetParent(container)
                    Place(field.label, container, x, y, fieldWidth)
                    Place(field.widget, container, x, y + 17, fieldWidth)
                else
                    Place(panel.typeAdd, editor, x, y + 17, fieldWidth)
                end
            end
        end
    end
    PlaceFields(editor, basic, leftWidth)
    local advancedWidth = leftWidth - 20
    panel.advanced.child:SetSize(advancedWidth, #advanced * 46)
    PlaceFields(panel.advanced.child, advanced, advancedWidth)
    local moreY = #basic * 46 + 2
    Place(panel.more, editor, 0, moreY, math.max(pairWidth, buttonWidth))
    Place(panel.advanced, editor, 0, moreY + 35, advancedWidth)
    local closedFooter = moreY + 35
    local openFooter = closedFooter + panel.advanced:GetHeight() + 8
    function panel:LayoutFooter()
        self.advanced:SetShown(self.showAdvanced == true)
        self.more:SetText(T(self.showAdvanced and "rules.ui.less" or "rules.ui.more"))
        local footerY = self.showAdvanced and openFooter or closedFooter
        local saveY = editorY + (self.selected and footerY or 0)
        editor:SetHeight(openFooter + 28)
        Place(self.delete, editor, 0, footerY, buttonWidth)
        Place(self.save, left, leftWidth - buttonWidth, saveY, buttonWidth)
        Place(self.cancel, left, leftWidth - 2 * buttonWidth - 8, saveY, buttonWidth)
        Place(self.status, left, 0, saveY + 31, leftWidth)
    end
    panel:LayoutFooter()
    local leftHeight = editorY + openFooter + 65
    left:SetHeight(leftHeight)

    local refreshWidth = math.min(120, rightWidth * .42)
    Place(right, panel, stacked and 0 or leftWidth + 22, stacked and leftHeight + 10 or 0, rightWidth)
    Place(panel.previewTitle, right, 0, 3, rightWidth - refreshWidth - 8)
    Place(panel.refresh, right, rightWidth - refreshWidth, 0, refreshWidth)
    Place(panel.previewSummary, right, 0, 34, rightWidth)
    local previewY = 79
    for index, row in ipairs(panel.previewRows) do
        Place(row, right, 0, previewY + (index - 1) * 39, rightWidth)
        row:SetHeight(38)
        Place(row.title, row, 37, 2, rightWidth - 41)
        Place(row.route, row, 37, 19, rightWidth - 41)
    end
    local previewBottom = previewY + #panel.previewRows * 39
    Place(panel.previousPreview, right, 0, previewBottom, navWidth)
    Place(panel.previewPageText, right, navWidth + 6, previewBottom + 4, 45)
    Place(panel.nextPreview, right, navWidth + 50, previewBottom, navWidth)
    local rightHeight = previewBottom + 32
    right:SetHeight(rightHeight)
    panel:SetSize(width, stacked and leftHeight + rightHeight + 10 or math.max(leftHeight, rightHeight))
end

function Rules:Activate(panel)
    local config = B:GetConfig()
    if not config then return end
    if not panel.draft or panel.draft.config ~= config then panel:Reset(nil, config) end
    local pending = self.pending
    if pending then
        self.pending = nil
        if pending.config == config and not A.InCombat() then
            local rule = panel.draft:Add(pending.item)
            if rule then panel:Select(rule.id) else B:Notify("rules.ui.rule_limit", limits.rules) end
        end
    end
end

function Rules:OpenFromItem(config, item)
    if A.InCombat() or config ~= B:GetConfig() or C:IsFixedItemCategory(item) then return false end
    if #config.rules >= limits.rules then B:Notify("rules.ui.rule_limit", limits.rules); return false end
    local panel = self.panel
    if panel and panel:IsVisible() and B.SettingsTab == "rules" and panel.invalid and next(panel.invalid) then
        B:Notify("rules.ui.invalid")
        return false
    end
    self.pending = {config = config, item = B:Copy(item)}
    local opened = B:OpenSettings("rules")
    if opened == false then self.pending = nil; return false end
    if self.panel and self.panel:IsVisible() then self:Activate(self.panel) end
    return true
end

-- Settings custom row: place the returned frame at (x, y) and return width, height.
function B:RenderCategoryRules(parent, options)
    options = options or {}
    local panel = Rules.panel
    if not panel then
        panel = BuildPanel(parent)
        Rules.panel = panel
    elseif panel:GetParent() ~= parent then
        panel:Hide()
        panel:SetParent(parent)
        panel:ClearAllPoints()
    end
    local width = math.max(240, math.min(740, options.width or parent:GetWidth()))
    if width ~= panel.categoryWidth then
        LayoutPanel(panel, width)
        panel.categoryWidth = width
    end
    Rules:Activate(panel)
    panel:Show()
    return panel, width, panel:GetHeight()
end
