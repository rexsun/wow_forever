local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local L, Chat, Security = A.L, YUI.API.ChatInput, YUI.API.Security
local function Name(id)
    return A.byId[id] and A.byId[id].name or L.vacant
end

local function Blessings()
    local lines, plan = {}, A.draft
    for slot, id in ipairs(plan.knights) do
        local jobs = A:Jobs(plan, slot)
        local parts, classes = {}, {}
        for _, item in ipairs(jobs.groups) do
            local group = classes[item.key] or {}
            group[#group + 1] = A:ClassName(item.class)
            classes[item.key] = group
        end
        for _, key in ipairs(A.keys) do
            if classes[key] then
                parts[#parts + 1] = L.classBuff:format(A.buffs[key].name, table.concat(classes[key], L.sep))
            end
        end
        for _, item in ipairs(jobs.single) do
            parts[#parts + 1] = L.single:format(Name(item.id), A.buffs[item.key].name)
        end
        lines[#lines + 1] = L.knight:format(Name(id), #parts > 0 and table.concat(parts, L.pause) or L.flex)
    end
    return table.concat(lines, "\n")
end

local function Count(key, n)
    return A.buffs[key].name .. "×" .. n
end

-- 只在手动打开提醒预览时收集可单独密语的负责人。本人和空位不提供密语入口。
function A:ReminderOwners(kind, arg)
    local ids, seen = {}, {}
    for _, key in ipairs(self.visibleKeys) do
        if kind == "all" or key == arg then
            local s = self.state[key]
            for _, id in ipairs(kind == "renew" and s.soon or s.missing) do
                local owner = self:Owner(self.live, self.byId[id], key)
                if owner and owner ~= self.me and not seen[owner] then
                    seen[owner], ids[#ids + 1] = true, owner
                end
            end
        end
    end
    return ids
end

local function Recipients(key, ids, renew)
    local n, total = #ids, #A.members
    local buff = A.buffs[key].name
    local verb = renew and "renew" or "give"
    local names = {}
    if n <= 4 then
        for i, id in ipairs(ids) do names[i] = Name(id) end
        return L[verb]:format(table.concat(names, L.sep), buff)
    end
    -- 仅在同一负责人覆盖全团、所有人均可确认时反列例外。法系、职业祝福不能外推到全团。
    local s = A.state[key]
    if n == total then return L[verb .. "All"]:format(buff) end
    if total - n <= 3 and s.targets == total and #s.unknown == 0 and #s.owners <= 1 then
        local wanted = renew and "soon" or "missing"
        for _, m in ipairs(A.members) do
            if A:Condition(m, key) ~= wanted then names[#names + 1] = m.name end
        end
        return L[verb .. "Except"]:format(buff, table.concat(names, L.sep))
    end
    -- 中等规模的缺口按队号压缩，避免把已覆盖、临期和待确认的人算进去。
    local groups = {}
    for _, id in ipairs(ids) do
        local group = A.byId[id].group
        groups[group] = (groups[group] or 0) + 1
    end
    for i = 1, 8 do
        if groups[i] then names[#names + 1] = L.groupCount:format(i, groups[i]) end
    end
    return L[verb .. "Count"]:format(buff, n) .. " (" .. table.concat(names, L.sep) .. ")"
end

local function Remind(kind, arg, recipient)
    local renew = kind == "renew"
    local lines, totals, signature = {}, {}, {}
    local count = 0
    for _, key in ipairs(A.visibleKeys) do
        if kind == "all" or key == arg then
            local s = A.state[key]
            local ids = renew and s.soon or s.missing
            local byOwner, owners, n = {}, {}, 0
            for _, id in ipairs(ids) do
                local owner = A:Owner(A.live, A.byId[id], key) or ""
                if not recipient or owner == recipient then
                    if not byOwner[owner] then
                        byOwner[owner], owners[#owners + 1] = {}, owner
                        signature[#signature + 1] = key .. "=" .. owner
                    end
                    local list = byOwner[owner]
                    list[#list + 1], n = id, n + 1
                end
            end
            if n > 0 then
                count = count + n
                totals[#totals + 1] = Count(key, n)
                for _, owner in ipairs(owners) do
                    local list = byOwner[owner]
                    signature[#signature + 1] = table.concat(list, ";")
                    local prefix = (not recipient and owner ~= "") and Name(owner) .. " " or ""
                    lines[#lines + 1] = prefix .. Recipients(key, list, renew)
                end
            end
        end
    end
    if count == 0 then return "" end
    local prefix = kind == "all" and L.all .. " " or ""
    local text = prefix .. table.concat(lines, L.pause)
    if #text > 245 or (#totals > 1 and count > 4) then
        text = (renew and L.renewSummary or L.all) .. " " .. table.concat(totals, L.sep)
    end
    -- 压缩后的条数相同也可能已换人。确认时同步复核完整名单和负责人。
    return text, table.concat(signature, "|")
end

function A:Message(kind, arg, recipient)
    if kind == "one" or kind == "renew" or kind == "all" then
        return Remind(kind, arg, recipient)
    end
    if recipient then return "" end
    if kind == "bless" then return Blessings() end
    local items = {}
    if kind == "regular" then
        -- 同一人负责的项目放在一起，按常驻条顺序排列。
        local positions = {}
        for _, key in ipairs(self.visibleKeys) do
            local b = self.buffs[key]
            if not b.blessing then
                local id = self.draft.regular[key] or ""
                local i = positions[id]
                if i then
                    items[i] = items[i] .. L.sep .. b.name
                else
                    positions[id] = #items + 1
                    items[#items + 1] = Name(id) .. " " .. b.name
                end
            end
        end
        return #items > 0 and L[kind] .. " " .. table.concat(items, L.pause) or ""
    end
    if kind ~= "me" and kind ~= "renewMe" and kind ~= "who" then return "" end
    local m = self.byId[kind == "who" and arg or self.me]
    if not m then return "" end
    for _, key in ipairs(self.visibleKeys) do
        if self:Condition(m, key) == (kind == "renewMe" and "soon" or "missing") then
            items[#items + 1] = self.buffs[key].name
        end
    end
    if #items == 0 then return "" end
    local text = table.concat(items, L.sep)
    if kind == "who" then return L.who:format(m.name, text) end
    return L[kind]:format(text)
end

-- 保留预览中的所有人名。优先在条目、姓名边界换行，拒绝意外的超长刷屏。
local function Split(text)
    local lines = {}
    for line in text:gmatch("[^\r\n]+") do
        while #line > 245 do
            local prefix = line:sub(1, 245)
            local pos = prefix:match(".*" .. L.pause .. "()") or prefix:match(".*" .. L.sep .. "()")
            if not pos or pos < 100 then
                pos = 246
                while line:byte(pos) >= 128 and line:byte(pos) < 192 do pos = pos - 1 end
            end
            lines[#lines + 1], line = line:sub(1, pos - 1), line:sub(pos)
        end
        if #line > 0 then lines[#lines + 1] = line end
    end
    return lines
end

function A:ReviewChannel()
    if self.preview then return "RAID" end
    return Chat.ResolveGroupChatType()
end

local last = -10
local function Send(kind, arg, expected, signature, recipient, expectedChannel)
    if not A.showing or Security.SafeBoolean(Security.InCombatLockdown()) ~= false then return false end
    if not A.preview then A:Check(true) end
    local text, current
    if A.showing and not A.incomplete then text, current = A:Message(kind, arg, recipient) end
    if not expected or expected == "" or text ~= expected or (signature and current ~= signature)
        or (recipient and (recipient == A.me or not A.byId[recipient] or not A.byId[recipient].online))
        or (kind ~= "me" and kind ~= "renewMe" and not A:IsOfficer(A.byId[A.me]))
        or ((kind == "regular" or kind == "bless") and not A:ValidatePlan(A.draft)) then
        A:Notify(L.stale)
        return false
    end
    if A.preview then
        local prefix = recipient and L.simWhisper:format(Name(recipient)) or L.sim
        A:Notify(prefix .. " " .. expected)
        return true
    end
    local channel = Chat.ResolveGroupChatType()
    if not channel or not Chat.IsGroupChatTypeAvailable(channel) then A:Notify(L.noChannel); return false end
    if expectedChannel and expectedChannel ~= channel then A:Notify(L.stale); return false end
    if GetTime() - last < 4 then A:Notify(L.wait); return false end
    local lines = Split(expected)
    if #lines > 6 then A:Notify(L.tooLong); return false end
    last = GetTime()
    for _, line in ipairs(lines) do
        local ok = Security.SafeCall("RaidBuffAssistant.Chat", C_ChatInfo.SendChatMessage,
            line, recipient and "WHISPER" or channel, nil, recipient)
        if not ok then A:Notify(L.failed); return false end
    end
    return true
end

function A:Shout(kind, arg, expected, signature, recipient, channel)
    return Send(kind, arg, expected, signature, recipient, channel)
end

function A:Publish(kind, channel)
    if kind ~= "regular" and kind ~= "bless" or not self.edit or not self:ValidatePlan(self.draft) then
        self:Notify(L.stale)
        return false
    end
    -- Send 会先刷新名单和分工。另一页必须取复查后的现行方案，避免把刚离队的人写回。
    if not Send(kind, nil, self:Message(kind), nil, nil, channel) then return false end
    local plan = CopyTable(self.live)
    if kind == "regular" then
        plan.regular, plan.pins = CopyTable(self.draft.regular), CopyTable(self.draft.pins)
        self:RememberVacancies(plan)
    else
        plan.knights, plan.rows = CopyTable(self.draft.knights), CopyTable(self.draft.rows)
        plan.blessPublished = true
    end
    self.live, self.published = plan, true
    if not self.preview and self:SendPlan(plan, true) == false then self:Notify(L.noSync) end
    self:UpdateState()
    return true
end
