local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local floor, min, max = math.floor, math.min, math.max
local format = string.format
local types = { "kings", "might", "wisdom" }
local colors = {
    WARRIOR = "f0bb89", ROGUE = "ffe890", HUNTER = "b5e588", MAGE = "6edcff",
    WARLOCK = "b2a0ff", PRIEST = "f7f8ff", PALADIN = "ffaad6", SHAMAN = "63aaff", DRUID = "ff9e46",
}
local muted, gold, mint
local lockIcon, unlockIcon, rosterIcon
local function colorToken(key, fallback)
    local gui = YUI.GUI
    if not (gui and gui.GetColor) then return fallback end
    local r, g, b = gui:GetColor(key)
    return format("%02x%02x%02x", floor(r * 255 + .5), floor(g * 255 + .5), floor(b * 255 + .5))
end

local function tint(color, text)
    return "|cff" .. color .. text .. "|r"
end

local function name(id)
    local m = A.byId[id]
    return m and m.name or id
end

local function className(class)
    return class == "SHAMAN" and A.L["bless.shaman"] or A:ClassName(class)
end

local function spec(m, withClass)
    local label = A:SpecName(m)
    if not label or label == "" then return className(m.class) end
    return withClass and (label .. " " .. className(m.class)) or label
end

local function details(m, withClass)
    return format(A.L["bless.group"], m.group) .. " · " .. spec(m, withClass)
end

local function title(key)
    return key and key ~= "" and A.buffs[key].name or A.L["bless.standby"]
end

local function greater(key)
    return format(A.L["bless.greater"], title(key))
end

local function find(list, id)
    for i = 1, #list do
        if list[i] == id then return i end
    end
end

local function clear(list)
    for i = #list, 1, -1 do list[i] = nil end
end

local function current()
    if A.edit then return A.draft end
    return A.live
end

local page, me, editing, preview
local controls = {}
local people, groups, singles, candidates = {}, {}, {}, {}
local counts, parts = {}, {}
local tank, heal, damage

-- 只绑定可见格位，复用回调。成员 ID 不参与控件命名。
local function leave()
    A:Hover(nil)
end

local function button(ui, id, x, y, w, h, label, action, style, tip, ids, a, b)
    local link = controls[id]
    if not link then
        link = {}
        controls[id] = link
        link.click = function()
            if page and link.page == page and link.action then
                link.action(link.a, link.b, link.widget, link.ui)
            end
        end
        link.enter = function()
            if page and link.page == page and link.ids then A:Hover(link.ids) end
        end
    end
    if type(ids) == "string" then
        link.one = link.one or {}
        link.one[1] = ids
        ids = link.one
    end
    link.page, link.ui, link.action, link.ids, link.a, link.b = page, ui, action, ids, a, b
    link.widget = ui:Button(id, x, y, w, h, label, action and link.click or nil, style or "flat", tip,
        ids and link.enter or nil, ids and leave or nil)
    return link.widget
end

local function refresh(message)
    leave()
    A:Refresh()
    if message then A:Notify(message) end
end

local function visit(kind, slot)
    page = { kind = kind, parent = page, slot = slot, index = 1 }
    if kind == "jobs" then page.knight = current().knights[slot] end
    refresh()
end

local function openClass(class, id)
    page = { kind = "class", parent = page, class = class, focus = id, index = 1 }
    refresh()
end

function A:BViewBack()
    if not (page and page.parent) then return false end
    page = page.parent
    refresh()
    return true
end

local function back()
    A:BViewBack()
end

function A:BViewReset()
    if not page then return end
    page, me, editing, preview = nil, nil, nil, nil
    leave()
    for _, link in pairs(controls) do
        link.page, link.ui, link.widget, link.action, link.ids, link.a, link.b = nil, nil, nil, nil, nil, nil, nil
        if link.one then link.one[1] = nil end
    end
    for _, ids in pairs(people) do clear(ids) end
    for _, ids in pairs(groups) do clear(ids) end
    clear(candidates)
    clear(singles)
    clear(parts)
end

local function eligible(m)
    return m.class == "PALADIN" and m.online ~= false
        and (A:CanCast(m, "kings") or A:CanCast(m, "might") or A:CanCast(m, "wisdom"))
end

local function collect(plan)
    for _, class in ipairs(A.classes) do
        people[class] = people[class] or {}
        clear(people[class])
        counts[class] = 0
    end
    for i = 1, 8 do
        groups[i] = groups[i] or {}
        clear(groups[i])
    end
    clear(singles)
    clear(candidates)
    tank, heal, damage = 0, 0, 0
    for _, m in ipairs(A.members) do
        local ids = people[m.class]
        if ids then ids[#ids + 1] = m.id end
        local group = groups[m.group]
        if group then group[#group + 1] = m.id end
        if m.role == "TANK" then tank = tank + 1
        elseif m.role == "HEALER" then heal = heal + 1
        elseif m.role == "DAMAGER" then damage = damage + 1 end
        if A.edit and eligible(m) then candidates[#candidates + 1] = m.id end
        local row = plan.rows[m.class]
        if row and row.single[m.id] then
            singles[#singles + 1] = m.id
            counts[m.class] = counts[m.class] + 1
        end
    end
end

local function fill(ui, x, y, w, h, paint)
    if ui.Fill then ui:Fill(x, y, w, h, paint or "color.border.subtle") end
end

local function heading(ui, text, color, reserve)
    fill(ui, 8, 36, ui.w - 16, 1)
    button(ui, "palBack", 6, 6, 93, 26, "< " .. A.L["bless." .. page.parent.kind], back)
    ui:Text("palTitle", 104, 4, ui.w - 112 - (reserve or 0), 30, text, color, 13, "LEFT")
end

local function section(ui, y, left, right)
    fill(ui, 8, y, ui.w - 16, 24, "color.surface.raised")
    ui:Text("palSection" .. left, 12, y, 152, 24, A.L["bless." .. left], nil, 12, "LEFT")
    ui:Text("palNote" .. left, 166, y, ui.w - 178, 24, right, muted, 11, "RIGHT")
end

local function changePage(step)
    page.index = page.index + step
    refresh()
end

-- 列表占用固定数量的可见行。由成员入口进职业页时直接定位到该人。
local function range(ui, total, y, height, footer)
    local room = ui.h - y - (footer or 0)
    local size = max(1, floor(room / height))
    if total > size then size = max(1, floor((room - 30) / height)) end
    if page.focus then
        local pos = find(people[page.class], page.focus) or 1
        page.index, page.focus = floor((pos - 1) / size) + 1, nil
    end
    local pages = max(1, math.ceil(total / size))
    page.index = min(pages, max(1, page.index))
    if pages > 1 then
        local mid, bottom = floor(ui.w / 2), ui.h - 28
        if page.index > 1 then
            button(ui, "palPrev", mid - 106, bottom, 66, 24, A.L["bless.previous"], changePage, "secondary", nil, nil, -1)
        end
        ui:Text("palPage", mid - 38, bottom, 76, 24, page.index .. " / " .. pages, muted, 11, "CENTER")
        if page.index < pages then
            button(ui, "palNext", mid + 40, bottom, 66, 24, A.L["bless.next"], changePage, "secondary", nil, nil, 1)
        end
    end
    local first = (page.index - 1) * size + 1
    return first, min(total, first + size - 1)
end

local function hint(ui, y, text)
    ui:Text("palHint", 10, y, ui.w - 20, 26, text, muted, 11, "CENTER")
end

-- 人数切换时各留一份祝福草案。BuildPlan 也会计算普通增益，不能整体替换 draft。
local function rebuild(ids, previous, auto)
    local draft = A.draft
    local nextPlan = A:BuildPlan(previous, auto, ids)
    if not nextPlan or #nextPlan.knights ~= #ids then
        refresh(A.L["bless.invalid"])
        return false
    end
    local n = #draft.knights
    local saved = A.knightDrafts or {}
    A.knightDrafts = saved
    if n > 0 and n ~= #ids then
        saved[n] = { knights = draft.knights, rows = draft.rows, regular = {}, pins = {} }
    end
    saved[#ids] = nil
    draft.knights, draft.rows = nextPlan.knights, nextPlan.rows
    return true
end

local function resize(n)
    if not A.edit or #A.draft.knights == n then return end
    if n > #candidates then return A:Notify(A.L["bless.notEnough"]) end
    local stored = A.knightDrafts and A.knightDrafts[n]
    local previous = stored or A.draft
    local ids = {}
    local function include(list)
        for _, id in ipairs(list) do
            if #ids == n then break end
            if find(candidates, id) and not find(ids, id) then ids[#ids + 1] = id end
        end
    end
    include(previous.knights)
    include(A.draft.knights)
    include(candidates)
    if rebuild(ids, previous, not stored) then refresh() end
end

local function assign()
    if not A.edit then return end
    if rebuild(A.draft.knights, A.draft, true) then refresh(A.L["bless.assigned"]) end
end

local function review()
    if not A.edit then return end
    leave()
    A:OpenReview("bless")
end

local function lockClass(class)
    if not A.edit then return end
    local row = A.draft.rows[class]
    if not row then return end
    row.lock = not row.lock
    refresh(format(A.L[row.lock and "bless.kept" or "bless.released"], className(class)))
end

local function groupMenu(class, slot, anchor, ui)
    if not A.edit then return openClass(class) end
    local draft, source = A.draft, page
    local row = draft.rows[class]
    local old = row.a[slot]
    local items, other = {}, false
    for k, key in ipairs(row.a) do
        if k ~= slot and key ~= "" then other = true break end
    end
    for _, key in ipairs(A:Options(draft, class, slot)) do
        local swap = key ~= "" and key ~= old and find(row.a, key)
        local caption = key == "" and title(key) or greater(key)
        if swap and old ~= "" and not find(A:Options(draft, class, swap), old) then
            -- 对方没学原强效时，计划引擎会把对方调为机动。
            caption = caption .. " · " .. name(draft.knights[swap]) .. " > " .. title("")
            swap = nil
        end
        items[#items + 1] = {
            text = swap and format(A.L["bless.swap"], caption) or caption,
            checked = old == key, disabled = key == "" and not other,
            action = function()
                if not A.edit or source ~= page or draft ~= A.draft or old == key then return end
                if draft.rows[class] ~= row or row.a[slot] ~= old or not A:SetGroup(draft, class, slot, key) then
                    return refresh(A.L["bless.invalid"])
                end
                refresh(format(A.L[swap and "bless.swapped" or "bless.kept"], className(class)))
            end,
        }
    end
    ui:Menu(anchor, items)
end

local function classTip(class)
    clear(parts)
    local ids = people[class]
    if #ids == 0 then return A.L["bless.nobody"] end
    parts[1] = A.L[A.edit and "bless.editClass" or "bless.seeClass"]
    for i = 1, min(#ids, 5) do
        local id = ids[i]
        local m = A.byId[id]
        parts[#parts + 1] = format(A.L["bless.group"], m.group) .. "  " .. tint(colors[class], m.name) .. "  " .. spec(m)
    end
    if #ids > 5 then parts[#parts + 1] = "+" .. (#ids - 5) end
    return table.concat(parts, "\n")
end

local function tools(ui, n, changed)
    if A.edit then
        for i = 1, 3 do
            local enabled = i <= #candidates
            local label = format(A.L["bless.size"], i)
            button(ui, "palSize" .. i, 8 + (i - 1) * 41, 6, 39, 25,
                label, enabled and resize or nil, n == i and "active" or "flat",
                enabled and format(A.L["bless.sizeHint"], i) or A.L["bless.notEnough"], nil, i)
        end
        if n > 0 then
            button(ui, "palChoose", 132, 6, 65, 25, A.L["bless.choose"], visit, "secondary", nil, nil, "choose", 1)
        end
    elseif n > 0 then
        local status = A.L[changed and "bless.draft" or "bless.published"]
        ui:Text("palPublished", 12, 6, 174, 25, status .. " · " .. format(A.L["bless.size"], n), changed and gold or mint, 12, "LEFT")
    end
    if #singles > 0 then
        button(ui, "palSingles", ui.w - 178, 6, 85, 25, tint(gold, format(A.L["bless.singleCount"], #singles)),
            visit, "flat", nil, singles, "singles")
    end
    button(ui, "palRoster", ui.w - 92, 6, 84, 25, A.L["bless.roster"], visit, "flat", nil, nil, "roster")
    if rosterIcon then ui:Icon("palRosterIcon", ui.w - 90, 11, 14, rosterIcon, true) end
end

-- 三骑时给中列多留一点名字宽度，表头和格子共用分界。
local function column(left, right, n, k)
    local width = right - left
    if n == 3 then
        local side = floor(width / 3.3)
        if k == 1 then return left, side end
        if k == 3 then return right - side, side end
        return left + side, width - 2 * side
    end
    local size = floor(width / n)
    return left + (k - 1) * size, size
end

local function drawTable(ui, plan)
    local n = #plan.knights
    local changed = not A.live.blessPublished or (A.edit and not A:EqualPlan(plan, A.live, "bless"))
    tools(ui, n, changed)
    if n == 0 then
        hint(ui, floor(ui.h / 2) - 13, A.edit and #candidates == 0 and A.L["bless.empty"] or A.L["bless.noPlan"])
        return
    end
    local left, right = 100, ui.w - (A.edit and 34 or 8)
    local total, locks = 0, 0
    fill(ui, 8, 36, ui.w - 16, 25, "color.surface.raised")
    ui:Text("palClasses", 12, 36, left - 12, 25, A.L["bless.classes"], muted, 11, "LEFT")
    for k, id in ipairs(plan.knights) do
        local groupCount, singleCount = 0, 0
        for _, class in ipairs(A.classes) do
            local row = plan.rows[class]
            if #people[class] > 0 and row and row.a[k] and row.a[k] ~= "" then groupCount = groupCount + 1 end
        end
        for _, target in ipairs(singles) do
            if plan.rows[A.byId[target].class].single[target].slot == k then singleCount = singleCount + 1 end
        end
        total = total + groupCount
        local x, width = column(left, right, n, k)
        button(ui, "palCaster" .. k, x, 36, width - 1, 25, tint(colors.PALADIN, name(id)),
            visit, "axis", format(A.L["bless.casterTip"], id, groupCount, singleCount), id, "jobs", k)
    end
    if A.edit then
        if lockIcon then
            ui:Icon("palLockTitle", right + 7, 42, 12, lockIcon, true)
        else
            ui:Text("palLockTitle", right, 36, 26, 25, A.L["bless.locked"], muted, 11, "CENTER")
        end
    end
    local delta = (ui.h - 108) / #A.classes
    for i, class in ipairs(A.classes) do
        local row = plan.rows[class]
        local y = 62 + floor((i - 1) * delta)
        local height = 61 + floor(i * delta) - y
        fill(ui, 8, y - 1, ui.w - 16, 1)
        local label = tint(#people[class] > 0 and colors[class] or muted, className(class)) .. " " .. #people[class]
        if counts[class] > 0 then label = label .. " " .. tint(gold, format(A.L["bless.singleMark"], counts[class])) end
        local classButton = button(ui, "palClass" .. i, 7, y, left - 8, height, label, #people[class] > 0 and openClass or nil, "axis",
            classTip(class), people[class], class)
        if row then
            for k = 1, n do
                local key = row.a[k]
                local x, width = column(left, right, n, k)
                local suffix = i .. "_" .. k
                local filled = key and key ~= ""
                local cell = button(ui, "palCell" .. suffix, x, y, width - 1, height, "", groupMenu, "flat", nil,
                    people[class], class, k)
                cell.rbRow, cell.rbColumn = classButton, controls["palCaster" .. k].widget
                local label = title(key)
                if filled then
                    local compact = not label:find("%a")
                    local block = min(compact and 51 or 74, width - 3)
                    local start = x + floor((width - block) / 2)
                    ui:Icon("palIcon" .. suffix, start, y + floor((height - 18) / 2), 18, A.buffs[key].icon)
                    ui:Text("palBuff" .. suffix, start + 21, y, block - 21, height, label, nil, compact and 12 or 11, "LEFT")
                else
                    ui:Text("palBuff" .. suffix, x, y, width, height, label, muted, 11, "CENTER")
                end
            end
            if row.lock then locks = locks + 1 end
            if A.edit then
                local icon = row.lock and lockIcon or unlockIcon
                local text = icon and "" or A.L[row.lock and "bless.locked" or "bless.unlocked"]
                button(ui, "palLock" .. i, right, y, 26, height, text, lockClass, row.lock and "active" or "flat",
                    format(A.L[row.lock and "bless.unlock" or "bless.lock"], className(class)), nil, class)
                if icon then ui:Icon("palLockIcon" .. i, right + 6, y + floor((height - 14) / 2), 14, icon, true) end
            end
        end
    end

    local y = ui.h - 43
    fill(ui, 8, y - 3, ui.w - 16, 1)
    ui:Text("palStatus", 12, y, 150, 17, A.L[changed and "bless.draft" or "bless.published"], changed and gold or mint, 12, "LEFT")
    ui:Text("palTotal", 12, y + 17, 158, 17, format(A.L["bless.summary"], total, locks), muted, 11, "LEFT")
    if A.edit then
        button(ui, "palAuto", ui.w - 201, y + 3, 94, 30, A.L["bless.auto"], assign, "secondary", A.L["bless.lockHint"])
        button(ui, "palPublish", ui.w - 101, y + 3, 93, 30, A.L["bless.publish"], review, "primary")
    elseif A.byId[A.me] then
        button(ui, "palMine", ui.w - 122, y + 3, 114, 30, A.L["bless.mine"], openClass, "secondary", nil, A.me, A.byId[A.me].class, A.me)
    end
end

local function selectSlot(slot)
    page.slot = slot
    refresh()
end

local function selectKnight(id)
    if not A.edit then return end
    local m, draft = A.byId[id], A.draft
    if not m or not eligible(m) then return refresh(A.L["bless.invalid"]) end
    local slot = page.slot
    local other = find(draft.knights, id)
    if other == slot then return end
    local ids = {}
    for i, caster in ipairs(draft.knights) do ids[i] = caster end
    if other then ids[other] = ids[slot] end
    ids[slot] = id
    if rebuild(ids, draft, false) then refresh() end
end

local function drawPicker(ui, plan)
    heading(ui, A.L["bless.choose"])
    ui.contentHeight = min(ui.h, 106 + #candidates * 35)
    local width = floor((ui.w - 16) / #plan.knights)
    for k, id in ipairs(plan.knights) do
        button(ui, "palSlot" .. k, 8 + (k - 1) * width, 39, width - 3, 27, k .. ". " .. name(id),
            selectSlot, page.slot == k and "active" or "secondary", id, id, k)
    end
    hint(ui, 69, A.L["bless.selectHint"])
    local first, last = range(ui, #candidates, 98, 35, 4)
    for i = first, last do
        local id = candidates[i]
        local slot, m = find(plan.knights, id), A.byId[id]
        local index, y = i - first + 1, 98 + (i - first) * 35
        local selected = slot == page.slot
        local action = selected and A.L["bless.selected"] or slot and format(A.L["bless.exchange"], slot)
            or A.L["bless.replace"]
        button(ui, "palPick" .. index, 8, y, ui.w - 16, 33, "", selectKnight, selected and "active" or "flat",
            id, id, id)
        ui:Text("palPickName" .. index, 14, y, 122, 33, name(id), colors.PALADIN, 12, "LEFT")
        ui:Text("palPickSpec" .. index, 138, y, ui.w - 261, 33, details(m), muted, 11, "LEFT")
        ui:Text("palPickState" .. index, ui.w - 120, y, 104, 33, action, selected and mint or muted, 11, "RIGHT")
    end
end

local function effective(row, id, k)
    local single = row.single[id]
    if single and single.slot == k then return single.key end
    return row.a[k]
end

local function result(row, id)
    clear(parts)
    if row then
        for k = 1, #row.a do
            local key = effective(row, id, k)
            if key and key ~= "" then parts[#parts + 1] = title(key) end
        end
    end
    if #parts == 0 then return A.L["bless.unassigned"] end
    return table.concat(parts, A.L["bless.separator"])
end

local function resetClass(class)
    if not A.edit then return end
    A:ResetClass(A.draft, class)
    refresh(format(A.L["bless.restored"], className(class)))
end

local function singleMenu(id, _, anchor, ui)
    if not A.edit then return end
    local m, draft, source = A.byId[id], A.draft, page
    if not m then return end
    local row = draft.rows[m.class]
    local old = row.single[id]
    local items = {}
    local function add(choice, caption)
        local checked = not choice and not old or choice and old and choice.slot == old.slot and choice.key == old.key
        items[#items + 1] = {
            text = caption, checked = checked or false,
            action = function()
                if checked or not A.edit or page ~= source or A.draft ~= draft then return end
                local target = A.byId[id]
                if not target or draft.rows[target.class] ~= row or not A:SetSingle(draft, target, choice) then
                    return refresh(A.L["bless.invalid"])
                end
                refresh(format(A.L["bless.singleChanged"], name(id)))
            end,
        }
    end
    add(nil, A.L["bless.same"])
    for _, choice in ipairs(A:SingleOptions(draft, m)) do
        local key = row.a[choice.slot]
        local label = key == "" and format(A.L["bless.single"], title(choice.key))
            or format(A.L["bless.change"], title(key), title(choice.key))
        add(choice, label .. " · " .. name(draft.knights[choice.slot]))
    end
    ui:Menu(anchor, items)
end

local function drawClass(ui, plan)
    local class = page.class
    local row, ids = plan.rows[class], people[class]
    local edit = A.edit and row and #plan.knights > 0
    heading(ui, className(class) .. " · " .. #ids, colors[class], edit and 90 or 0)
    if edit then
        button(ui, "palDefault", ui.w - 98, 6, 90, 26, A.L["bless.reset"], resetClass, "flat", nil, nil, class)
    end
    local y, strong = 38, 0
    for k, id in ipairs(plan.knights) do
        local key = row and row.a[k]
        if key and key ~= "" then
            button(ui, "palOwner" .. k, 8, y, ui.w - 16, 27, "", nil, "flat", id, id)
            ui:Icon("palOwnerIcon" .. k, 14, y + 4, 18, A.buffs[key].icon)
            ui:Text("palGreater" .. k, 39, y, 151, 27, greater(key), nil, 12, "LEFT")
            ui:Text("palKnight" .. k, 192, y, ui.w - 206, 27, name(id), colors.PALADIN, 12, "RIGHT")
            y, strong = y + 28, strong + 1
        end
    end
    section(ui, y, "personal", strong == 3 and A.L["bless.noSingles"] or A.L["bless.orderHint"])
    y = y + 25
    if #ids == 0 then return hint(ui, y, A.L["bless.nobody"]) end
    local hasSingles = counts[class] > 0
    local first, last = range(ui, #ids, y, 43, hasSingles and 27 or 0)
    for i = first, last do
        local id, index = ids[i], i - first + 1
        local m = A.byId[id]
        local choice = row and row.single[id]
        local label = choice and format(A.L["bless.single"], title(choice.key)) or A.L["bless.same"]
        local canChoose = edit and (choice or (strong < 3 and #A:SingleOptions(plan, m) > 0))
        local info = details(m)
        if m.role and m.role ~= "NONE" then info = info .. " · " .. A.L["bless." .. m.role] end
        local lastColumn = ui.w - 115
        button(ui, "palPerson" .. index, 8, y, lastColumn - 8, 42, "", nil, "flat", id .. " · " .. info, id)
        ui:Text("palPersonName" .. index, 12, y + 1, 108, 21, m.name, colors[class], 12, "LEFT")
        ui:Text("palPersonInfo" .. index, 122, y + 1, lastColumn - 124, 21, info, muted, 11, "LEFT")
        ui:Text("palResult" .. index, 12, y + 21, 165, 19, result(row, id), nil, 11, "LEFT")
        if canChoose then
            button(ui, "palPersonal" .. index, lastColumn, y + 1, 106, 21, choice and tint(gold, label) or label,
                singleMenu, "select", id, id, id)
        else
            ui:Text("palFollow" .. index, lastColumn, y + 1, 102, 21, label, choice and gold or muted, 11, "RIGHT")
        end
        if choice then
            ui:Text("palAssigned" .. index, 179, y + 21, ui.w - 191, 19,
                format(A.L["bless.by"], name(plan.knights[choice.slot]), title(choice.key)), gold, 11, "RIGHT")
        end
        fill(ui, 10, y + 42, ui.w - 20, 1)
        y = y + 43
    end
    if hasSingles then hint(ui, y, A.L["bless.repeatHint"]) end
end

local function singleList(ui, plan, list, y, all)
    if #list == 0 then return hint(ui, y, A.L["bless.noSingles"]) end
    local first, last = range(ui, #list, y, 34, 28)
    for i = first, last do
        local index = i - first + 1
        local id = all and list[i] or list[i].id
        local m = A.byId[id]
        local choice = plan.rows[m.class].single[id]
        local key = choice.key
        local right = all and name(plan.knights[choice.slot]) or details(m, true)
        button(ui, "palSingle" .. index, 8, y, ui.w - 16, 33, "", openClass, "flat", id .. " · " .. right, id, m.class, id)
        ui:Icon("palSingleIcon" .. index, 13, y + 7, 18, A.buffs[key].icon)
        ui:Text("palSingleBuff" .. index, 36, y, 57, 33, title(key), nil, 12, "LEFT")
        ui:Text("palSingleName" .. index, 96, y, 116, 33, m.name, colors[m.class], 12, "LEFT")
        ui:Text("palSingleRight" .. index, 214, y, ui.w - 228, 33, right .. "  >", all and colors.PALADIN or muted, 11, "RIGHT")
        fill(ui, 10, y + 33, ui.w - 20, 1)
        y = y + 34
    end
    hint(ui, y, all and A.edit and A.L["bless.selectMember"] or A.L["bless.repeatHint"])
end

local function drawSingles(ui, plan)
    heading(ui, A.L["bless.singles"], nil, 90)
    ui:Text("palCount", ui.w - 93, 5, 80, 28, format(A.L["bless.people"], #singles), gold, 12, "RIGHT")
    section(ui, 38, "target", A.L["bless.owner"])
    singleList(ui, plan, singles, 64, true)
end

local function taskMenu(_, _, anchor, ui)
    local plan, source, items = current(), page, {}
    for k, id in ipairs(plan.knights) do
        items[k] = {
            text = id, checked = page.slot == k,
            action = function()
                if page ~= source then return end
                local slot = find(current().knights, id)
                if slot then
                    page.slot, page.index, page.knight = slot, 1, id
                    refresh()
                end
            end,
        }
    end
    ui:Menu(anchor, items)
end

local function drawJobs(ui, plan)
    local id = plan.knights[page.slot]
    local job = A:Jobs(plan, page.slot)
    heading(ui, A.L["bless.jobs"], nil, 150)
    button(ui, "palJobKnight", ui.w - 154, 6, 146, 26, tint(colors.PALADIN, name(id)), taskMenu, "select", id, id)
    section(ui, 38, "greaterFirst", format(A.L["bless.groupCount"], #job.groups))
    local y = 64
    if #job.groups == 0 then
        ui:Text("palNoGroups", 12, y, ui.w - 24, 28, A.L["bless.noGroups"], muted, 11, "LEFT")
        y = y + 30
    end
    local width = floor((ui.w - 100) / 3)
    for j, key in ipairs(types) do
        local n = 0
        for i, group in ipairs(job.groups) do
            if group.key == key then
                local class = group.class
                if n == 0 then
                    ui:Icon("palTaskIcon" .. j, 12, y + 3, 18, A.buffs[key].icon)
                    ui:Text("palTaskName" .. j, 35, y, 56, 24, title(key), nil, 12, "LEFT")
                end
                button(ui, "palJobClass" .. i, 92 + (n % 3) * width, y + floor(n / 3) * 27, width - 4, 24,
                    tint(colors[class], className(class)), openClass, "secondary", classTip(class), people[class], class)
                n = n + 1
            end
        end
        y = y + math.ceil(n / 3) * 27
    end
    section(ui, y, "singlesNext", format(A.L["bless.people"], #job.single))
    singleList(ui, plan, job.single, y + 26, false)
end

local function rosterMember(ui, plan, id, index, x, y, width)
    local m = A.byId[id]
    local row = plan.rows[m.class]
    local label = spec(m, true)
    local tip = id .. " · " .. label .. " · " .. result(row, id)
    button(ui, "palMember" .. index, x, y, width, 27, "", openClass, "flat", tip, id, m.class, id)
    local right = x + width - 2
    if row then
        for k = #plan.knights, 1, -1 do
            local key = effective(row, id, k)
            if key and key ~= "" then
                right = right - 18
                ui:Icon("palMemberIcon" .. index .. "_" .. k, right, y + 6, 15, A.buffs[key].icon)
            end
        end
    end
    ui:Text("palMemberName" .. index, x + 4, y, right - x - 6, 14, m.name, colors[m.class], 11, "LEFT")
    ui:Text("palMemberSpec" .. index, x + 4, y + 14, right - x - 6, 13, label, muted, 10, "LEFT")
end

local function drawRoster(ui, plan)
    heading(ui, A.L["bless.roster"], nil, 170)
    ui:Text("palRoles", ui.w - 178, 6, 167, 26, format(A.L["bless.roles"], tank, heal, damage), muted, 11, "RIGHT")
    local total = 0
    for i = 1, 8 do total = total + math.ceil(#groups[i] / 5) end
    local first, last = range(ui, total, 38, 78, 0)
    local width = floor((ui.w - 26) / 2)
    local pos = 0
    for g = 1, 8 do
        local ids = groups[g]
        for offset = 1, #ids, 5 do
            pos = pos + 1
            if pos >= first and pos <= last then
                local cell = pos - first
                local x = 9 + (cell % 2) * (width + 8)
                local y = 38 + floor(cell / 2) * 156
                fill(ui, x, y, width, 19, "color.surface.raised")
                ui:Text("palTeam" .. cell, x + 4, y, width - 8, 19, format(A.L["bless.group"], g), muted, 11, "LEFT")
                for i = offset, min(offset + 4, #ids) do
                    local index = cell * 5 + (i - offset) + 1
                    rosterMember(ui, plan, ids[i], index, x, y + 19 + (i - offset) * 27, width)
                end
            end
        end
    end
end

local views = {
    table = drawTable, class = drawClass, choose = drawPicker, jobs = drawJobs,
    roster = drawRoster, singles = drawSingles,
}

function A:DrawBlessings(ui)
    local plan = current()
    if not plan then return self:BViewReset() end
    if page and (me ~= self.me or editing ~= self.edit or preview ~= self.preview) then self:BViewReset() end
    if not page then
        me, editing, preview = self.me, self.edit, self.preview
        local gui = YUI.GUI
        if gui and gui.GetSettingsIcon then
            lockIcon, unlockIcon = gui:GetSettingsIcon("lock"), gui:GetSettingsIcon("unlock")
        end
        rosterIcon = gui and gui.GetUIIcon and gui:GetUIIcon("users")
        page = { kind = "table", index = 1 }
        local mine = find(plan.knights, me)
        if mine then page = { kind = "jobs", parent = page, slot = mine, knight = me, index = 1 } end
    end
    if page.kind == "jobs" then
        -- 发布后可能换列或换人，任务跟随骑士本人。
        page.slot = find(plan.knights, page.knight)
        if not page.slot then page = page.parent end
    elseif page.slot then
        if #plan.knights == 0 then
            page = page.parent
        else
            page.slot = min(page.slot, #plan.knights)
        end
    end
    muted = colorToken("color.text.secondary", "96a1b2")
    gold = colorToken("color.text.rewardHeading", "ffd178")
    mint = colorToken("color.text.accent", "64e0ca")
    collect(plan)
    views[page.kind](ui, plan)
end
