local YUI = _G.YUI
local HUD, GUI = YUI and YUI.YHUD, YUI and YUI.GUI2
if not (HUD and YUI.IsForever and GUI and GUI.Form and HUD.RaidContext) or HUD.RaidFeedback then return end

local Feedback = {}
HUD.RaidFeedback = Feedback
local function T(key, ...)
    local s = HUD:T("raid.panel.feedback." .. key)
    if select("#", ...) > 0 then return string.format(s, ...) end
    return s
end

-- R1 is a single anonymous pull. Only these numeric fields and known labels
-- cross the export boundary, even if another version added free-form fields.
local fields = {"map","boss","difficulty","size","build","core","durationMs","recovered","sound",
    "overflow","limited","repeated","invalid","ignored","duplicates","emitted"}
local ruleFields = {"id","visual","eligible","group","audio","active","unavailable","requested",
    "registered","issue","readable","nativeReady"}
local outcomes = {kill=true, wipe=true, fault=true, open=true, left=true, unknown=true, test=true}
local tags = {}
for tag in ("begin dead start channel success stop cancel castRead castName castMiss castStale target unitMiss " ..
    "auraOn auraOff auraMiss fungusCast onyMsg onyMatch forecast timeAnchor timeHit timeWarn timeSkip timeNative " ..
    "timeStale trigger missContext missDead missDisabled missUnavailable submitUnknown submitted rejected " ..
    "throttled viewCall candidate testSample testEncounter testEnd testSpell testUnverified testBuff testWindow " ..
    "testTarget testInput testBinding castShape castPaint auraRoute tankRoute unmatched"):gmatch("%S+") do tags[tag] = true end

-- Fixed counters live outside the event sample budget. Preserve the R1 reader's
-- N record format and never serialize an arbitrary unit token or error text.
local routes = {
    "fieldAble", "fieldUnavailable", "fieldAuraRead", "fieldAuraUnknown",
    "inBoss", "inTarget", "inSoft", "inPlate", "inOther", "inSkip", "inHidden",
    "castStart", "castChannel", "castSuccess", "opaqueID", "publicID",
    "targetHidden", "targetMissing", "targetShown",
    "dropActor", "dropSpell", "dropStale", "dropUnknown", "readBack", "retryBar",
    "shapeHit", "paintOK", "paintFailed", "paintLimited", "dropRepeat",
    "sampleOther", "sampleSecondary", "sampleAux", "sampleAura", "sampleRate", "sampleFull", "faultSource",
    "faultFile", "faultLine", "tankMask",
}

local function Number(value)
    if issecretvalue and issecretvalue(value) then return end
    if type(value) == "number" and value >= -9007199254740991 and value <= 9007199254740991 then return value end
end
local MAX_INT, MAX_SAMPLES, MAX_COUNTS = 2147483647, 128, 96
local function Cell(v)
    if issecretvalue and issecretvalue(v) then return "" end
    if type(v) == "boolean" then return v and "1" or "0" end
    local n = Number(v)
    if n and n >= -MAX_INT and n <= MAX_INT then return tostring(n) end
    return ""
end
local function Version(v)
    if issecretvalue and issecretvalue(v) then return "" end
    if type(v) == "string" and #v <= 24 and v:match("^[vV]?%d[%d%.]*$") then return v end
    return ""
end
local function Columns(row, keys)
    local values = {}
    for i, key in ipairs(keys) do values[i] = Cell(row[key]) end
    return table.concat(values, ",")
end
local function Result(run)
    if issecretvalue and issecretvalue(run.result) then return "unknown" end
    return outcomes[run.result] and run.result or "unknown"
end

-- V/I 是单场可选明细，单独限额。只在导出时校验，不修改采集中的行和计数。
local unpack = unpack or table.unpack
local function Integer(value, low, high)
    local n = Number(value)
    if n and n >= low and n <= high and n % 1 == 0 then return n end
end
local function PlainTable(value)
    if issecretvalue and issecretvalue(value) then return false end
    if type(value) ~= "table" or getmetatable(value) ~= nil then return false end
    local security = YUI.API and YUI.API.Security
    return not (security and security.CanAccessTable) or security.CanAccessTable(value) ~= false
end
local sampleFormat = "I,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d"
local actorFormat = sampleFormat .. ",%d"
local function VisibilityLine(row, cells, previous, schemaBoss, field)
    if not PlainTable(row) then return end
    local width = #row
    if width ~= 15 and width ~= 16 then return end
    local ms, edge, unit = Integer(row[1], previous, 7200000), Integer(row[2], 1, 19), Integer(row[3], 1, 90)
    if not (ms and edge and unit) then return end
    if edge == 18 then
        if not (schemaBoss == 3486 or field and schemaBoss == 3487) or width ~= 16 or unit ~= 10 then return end
        for i=4,16 do if Integer(row[i],-2,-2) ~= -2 then return end end
    elseif edge == 19 then
        if schemaBoss ~= 3491 or width ~= 16 or unit > 50 or unit == 10 then return end
        for i=4,6 do if Integer(row[i],-2,-2) ~= -2 then return end end
    elseif edge >= 11 then
        if width ~= 16 or edge <= 13 and unit ~= edge-5 or (edge == 14 or edge == 17) and (unit<11 or unit>50)
            or (edge == 15 or edge == 16) and (unit>50 or unit==10 or Integer(row[14],0,1) ~= edge-15) then return end
        for i=4,12 do if Integer(row[i],-2,-2) ~= -2 then return end end
    end
    cells[1], cells[2], cells[3] = ms, edge, unit
    for i = 4, 15 do
        -- 光环快照把施法序号改为查询结果，把打断标志改为匿名实例序号。
        local flag = i >= 14 or (edge == 8 and i == 5) or (edge ~= 8 and i == 7)
        local upper = schemaBoss == 3339 and edge == 9 and i == 7 and 5 or flag and 1 or MAX_INT
        if field and i == 7 and (edge == 1 or edge == 2 or edge == 9 or edge == 10)
            and Integer(row[i], 8, field) then upper = field end
        local n = Integer(row[i], -3, upper)
        if not n then return end
        cells[i] = n
    end
    if width == 16 then
        cells[16] = Integer(row[16], -2, 128)
        if not cells[16] then return end
    end
    -- 同场允许混排。复用缓冲时按原行宽度输出，旧行不继承上一行的个体序号。
    return string.format(width == 16 and actorFormat or sampleFormat, unpack(cells, 1, width))
end
local function VisibilityBlock(v, schemaBoss, field)
    if not PlainTable(v) or Integer(v.version, 1, 1) ~= 1 then return end
    local skipped = Integer(v.skipped, 0, MAX_INT)
    local collapsed = Integer(v.collapsed, 0, MAX_INT)
    local failed = Integer(v.failed, 0, MAX_INT)
    if not (skipped and collapsed and failed) then failed = (failed or 0) + 1 end
    local rows, lines, cells = v.rows, {""}, {}
    if PlainTable(rows) then
        local count, previous = #rows, 0
        skipped = (skipped or 0) + math.max(0, count - MAX_SAMPLES)
        -- 存档中间有空洞时，#rows 可能停在空洞前。只在固定容量内找末行。
        for i = MAX_SAMPLES, count + 1, -1 do
            local row = rows[i]
            if (issecretvalue and issecretvalue(row)) or row ~= nil then count = i; break end
        end
        for i = 1, math.min(count, MAX_SAMPLES) do
            local ok, line = pcall(VisibilityLine, rows[i], cells, previous, schemaBoss, field)
            if ok and line then
                lines[#lines+1], previous = line, cells[1]
            else
                failed = failed + 1
            end
        end
    else
        failed = failed + 1
    end
    lines[1] = string.format("V,1,%d,%d,%d", math.min(skipped or 0, MAX_INT), collapsed or 0, math.min(failed, MAX_INT))
    return table.concat(lines, "\n")
end

local function Outputs(out)
    if not PlainTable(out) or not PlainTable(out.rows) then return end
    local rows, lines = out.rows, {""}
    local lost = (Integer(out.skipped,0,MAX_INT) or 1) + math.max(0,#rows-192)
    local previous = 0
    for i=1,math.min(#rows,192) do
        local row = rows[i]
        if PlainTable(row) and Integer(row[1],previous,7200000) and Integer(row[2],1,64)
            and Integer(row[3],1,13) and Integer(row[4],0,row[3]>=10 and MAX_INT or 21) and Integer(row[5],0,MAX_INT) then
            previous = row[1]
            lines[#lines+1] = string.format("O,%d,%d,%d,%d,%d",unpack(row,1,5))
        else lost = lost+1 end
    end
    lines[1] = "J,1," .. math.min(lost,MAX_INT) .. "," .. (#lines-1)
    return table.concat(lines,"\n")
end

-- 修订 7 的路由与声音记录独立计数。只导出合法数字列，旧存档不补标。
local function Changes(log, lines, config, sound)
    local limit = sound and 64 or 96
    local rows = PlainTable(log) and log.rows
    if not PlainTable(rows) then return 1,0 end
    local lost = (Integer(log.skipped,0,MAX_INT) or 1) + math.max(0,#rows-limit)
    local previous, count = 0, 0
    for i=1,math.min(limit,#rows) do
        local r = rows[i]
        if PlainTable(r) and Integer(r[1],previous,7200000) and Integer(r[2],1,64)
            and PlainTable(config[r[2]]) and Integer(r[3],0,sound and 3 or 2)
            and Integer(r[4],0,(r[3]==1 or r[3]==2) and 40 or 0)
            and (sound and Integer(r[5],1,18) and Integer(r[6],0,65535) and Integer(r[7],0,r[6])
                or not sound and Integer(r[5],0,7) and Integer(r[6],1,12)) then
            previous,count = r[1],count+1
            lines[#lines+1] = sound and string.format("A,%d,%d,%d,%d,%d,%d,%d",unpack(r,1,7))
                or string.format("R,%d,%d,%d,%d,%d,%d",unpack(r,1,6))
        else lost = lost+1 end
    end
    return math.min(lost,MAX_INT),count
end
local function ChangeBlock(run)
    if not PlainTable(run.config) then return end
    local lines = {""}
    local dropped, routes = Changes(run.slots, lines, run.config, false)
    local lost, bindings = Changes(run.bindings, lines, run.config, true)
    lines[1] = string.format("B,1,%d,%d,%d,%d",dropped,routes,lost,bindings)
    return table.concat(lines,"\n")
end

-- 匿名队伍槽和配置只在导出时打包。禁止保存单位名、GUID、音频路径。
local views = {alert=1,aura=2,ring=3,cast=4,timeline=5}
local roles = {T=1,H=2,D=3,TH=4,HT=4,TD=5,DT=5,HD=6,DH=6,ALL=7,THD=7}
local function option(dict,key)
    if issecretvalue and issecretvalue(key) then return 0 end
    return dict[key] or 0
end
local function lead(value)
    local n = Number(value)
    return n and n>=0 and n<=60 and math.floor(n*1000+.5) or -1
end
local function ReplaySettings(run, lines)
    if not PlainTable(run.peers) or not PlainTable(run.config) then return end
    local peers = {"P",1,option({leader=1,assistant=2},run.rank)}
    for i=1,40 do peers[#peers+1] = Integer(run.peers[i],1,2) or 0 end
    lines[#lines+1] = table.concat(peers,",")
    for i=1,64 do
        local row = run.config[i]
        if PlainTable(row) then
            lines[#lines+1] = table.concat({"K",i,option(views,row.view),option(roles,row.roles),
                lead(row.lead),option(roles,row.voiceRoles),lead(row.voiceLead)},",")
        end
    end
end

function Feedback:Encode(run)
    local zip = _G.LibStub and _G.LibStub:GetLibrary("LibDeflate", true)
    if not zip or not PlainTable(run) or not Integer(run.boss, -34, MAX_INT)
        or not PlainTable(run.events) or #run.events > 256 then return end
    local role = not (issecretvalue and issecretvalue(run.role))
        and (run.role == "T" or run.role == "D" or run.role == "H") and run.role or ""
    local lines = {table.concat({"H", Columns(run, fields), Result(run), role, Version(run.version), Version(run.addon)}, ",")}
    if PlainTable(run.config) then
        for i = 1, 64 do
            local row = run.config[i]
            if PlainTable(row) then lines[#lines+1] = "C," .. i .. "," .. Columns(row, ruleFields) end
        end
    end
    if Integer(run.raidRevision,6,MAX_INT) then ReplaySettings(run,lines) end
    local beforeCounts = #lines
    local revision = Integer(rawget(run, "raidRevision"), 1, MAX_INT)
    if revision then lines[#lines+1] = string.format("N,raidRevision,%d", revision) end
    local observed = run.boss == 0 and run.map == 3052 and Integer(run.observedBoss, 1, MAX_INT)
    if observed then lines[#lines+1] = "N,observedBoss," .. observed end
    if PlainTable(run.counts) then
        for tag in pairs(tags) do
            if #lines - beforeCounts >= MAX_COUNTS then break end
            local count = Integer(run.counts[tag], 0, MAX_INT)
            if count then lines[#lines+1] = "N," .. tag .. "," .. count end
        end
    end
    if PlainTable(run.routes) then
        for _, key in ipairs(routes) do
            if #lines - beforeCounts >= MAX_COUNTS then break end
            local count = Integer(run.routes[key], 0, MAX_INT)
            if count then lines[#lines+1] = "N," .. key .. "," .. count end
        end
    end
    if PlainTable(run.rules) then
        for i = 1, 64 do
            if #lines - beforeCounts >= MAX_COUNTS then break end
            local mask = Integer(run.rules[i], 0, 8191)
            if mask then lines[#lines+1] = "N,rule" .. i .. "," .. mask end
        end
    end
    if PlainTable(run.filters) then
        for i = 1, 64 do
            if #lines - beforeCounts >= MAX_COUNTS then break end
            local mask = Integer(run.filters[i], 1, 511)
            if mask then lines[#lines+1] = "N,filter" .. i .. "," .. mask end
        end
    end
    if PlainTable(run.diag) then
        for i = 1, 64 do
            if #lines - beforeCounts >= MAX_COUNTS then break end
            local mask = Integer(run.diag[i], 1, 255)
            if mask then lines[#lines+1] = "N,diag" .. i .. "," .. mask end
        end
    end
    if rawget(run,"outputs") ~= nil then
        local ok, block = pcall(Outputs,run.outputs)
        lines[#lines+1] = ok and block or "J,1,1,0"
    end
    if revision and revision >= 7 and (PlainTable(rawget(run,"slots")) or PlainTable(rawget(run,"bindings"))) then
        local ok, block = pcall(ChangeBlock,run)
        lines[#lines+1] = ok and block or "B,1,1,0,1,0"
    end
    local firstEvent = #lines+1
    for i = 1, #run.events do
        local e = run.events[i]
        if PlainTable(e) and not (issecretvalue and issecretvalue(e[2])) and tags[e[2]] and Integer(e[1], 0, MAX_INT) then
            lines[#lines+1] = table.concat({"E", e[1], e[2], Cell(e[3]), Cell(e[4]), Cell(e[5])}, ",")
        end
    end
    local lastEvent = #lines
    local visibility = rawget(run, "visibility")
    local input
    if (issecretvalue and issecretvalue(visibility)) or visibility ~= nil then
        local limit = revision and revision >= 77 and 34
        if revision and revision >= 78 then
            local id = run.boss
            if id == 3341 then limit = 250
            elseif id == 3342 or id == 3346 or id == 3347 or id == 3487 or id == 1084 then limit = 88 end
        end
        local ok, block = pcall(VisibilityBlock, visibility, revision and revision >= 8 and run.boss, limit)
        input = ok and block or "V,1,0,0,1"
    end
    if HUD.RaidContext.AppendSamples then
        HUD.RaidContext:AppendSamples(run, lines, input and #input+1 or 0, firstEvent)
    end
    if input then lines[#lines+1] = input end
    local raw = table.concat(lines, "\n")
    if #raw > 65536 and lastEvent >= firstEvent then
        -- 优先舍弃普通示例，保留现场回执、输入和聚合计数。头部 overflow 同步计数。
        local excess, n = #raw-65536+12, 0
        while excess > 0 and lastEvent >= firstEvent do
            excess = excess-#table.remove(lines,lastEvent)-1
            lastEvent,n = lastEvent-1,n+1
        end
        lines[1] = lines[1]:gsub("^(H,"..string.rep("[^,]*,",9)..")%d*",function(prefix)
            return prefix..math.min(MAX_INT,(Integer(run.overflow,0,MAX_INT) or 0)+n)
        end)
        raw = table.concat(lines,"\n")
    end
    if #raw > 65536 and input then
        lines[#lines] = "V,1,0,0,1"
        raw = table.concat(lines, "\n")
    end
    if #raw > 65536 then return end
    local packed = zip:CompressZlib(raw, {level=1})
    local code = "!YUI-R1!" .. zip:EncodeForPrint(packed)
    if #code <= 65536 then return code end
end

-- Keep the static form address and raid-feedback-form.png in sync. No pull data in the URL.
local FORM_URL = "https://docs.qq.com/form/page/DQWh5T0ZjWUJRRW9h?is_no_hook_redirect=1"
local function SelectText(edit)
    edit:SetFocus()
    edit:SetCursorPosition(0)
    edit:HighlightText(0, -1)
end
local function CopyField(dialog, width, getText)
    local edit = GUI.Form:CreateEditBox(dialog, {width=width, height=32, autoFocus=false})
    edit:SetMaxLetters(0)
    if edit.SetMaxBytes then edit:SetMaxBytes(0) end
    edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
    edit:SetScript("OnEnterPressed", function() dialog:Hide() end)
    edit:HookScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(getText() or "")
            SelectText(self)
        end
    end)
    edit:HookScript("OnMouseUp", SelectText)
    edit:HookScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    return edit
end
local function Clear(dialog)
    dialog.code = nil
    dialog.link:ClearFocus()
    dialog.edit:ClearFocus()
    dialog.edit:SetText("")
    dialog.edit:Hide()
    dialog.older:SetDisabled(true)
    dialog.newer:SetDisabled(true)
    dialog.detail:SetText("")
    dialog.tip:SetText("")
end
local function ShowPull(dialog, index)
    local list = HUD.RaidContext:FeedbackHistory()
    local n = list and math.min(48, #list) or 0
    local i = math.min(n, math.max(1, index or n))
    dialog.index = i
    if n == 0 then
        dialog.title:SetText(T("empty"))
        dialog.detail:SetText(T("emptyHint"))
        dialog.tip:SetText("")
        return
    end
    dialog.older:SetDisabled(i <= 1)
    dialog.newer:SetDisabled(i >= n)
    local run = list[i]
    if type(run) ~= "table" then return end
    local boss = run.boss ~= 0 and HUD.RaidCatalog:GetBoss(run.boss)
    local label = run.map == 34 and run.boss == -34 and T("stockade") or boss and boss.name
        or run.boss == 0 and T("unmatched") or Cell(run.boss)
    local observed = run.boss == 0 and run.map == 3052 and Integer(run.observedBoss, 1, MAX_INT)
    if observed then label = label .. " #" .. observed end
    local status = T(Result(run))
    local seconds = math.floor((Number(run.durationMs) or 0) / 1000)
    dialog.title:SetText(T("pull", label, status, i, n))
    local code = Feedback:Encode(run)
    if not code then return end
    local duration = run.durationMs and string.format("%02d:%02d", math.floor(seconds/60), seconds%60) or "—"
    local ctx = HUD.RaidContext
    if ctx.capture and ctx.capture.run == run and ctx.room and ctx.room.testDeadline then
        duration = T("testRemaining", math.max(0, math.ceil(ctx.room.testDeadline - HUD.RaidAPI.Now())))
    end
    dialog.detail:SetText(T("detail", duration, #run.events, #code))
    dialog.edit:SetText(code)
    if dialog.edit:GetText() ~= code then dialog.edit:SetText(""); return end
    dialog.code = code
    dialog.edit:Show()
    dialog.tip:SetText(T("copy"))
    SelectText(dialog.edit)
end
local function Refresh(dialog, index)
    Clear(dialog)
    local ctx = HUD.RaidContext
    local action = ctx:StockadeAction()
    if dialog.action ~= action then
        dialog.action = action
        if action then
            dialog.practice:SetText(T(action))
            dialog.practice:Show()
        else
            dialog.practice:Hide()
        end
        dialog.older:ClearAllPoints()
        dialog.newer:ClearAllPoints()
        dialog.older:SetPoint("TOP", dialog, "TOP", action and -161 or -70, -212)
        dialog.newer:SetPoint("TOP", dialog, "TOP", action and 161 or 70, -212)
    end
    dialog.title:SetText(T("title"))
    dialog.tip:SetText(T("failure"))
    local ok = pcall(ShowPull, dialog, index)
    if not ok then
        dialog.code = nil
        dialog.edit:ClearFocus()
        dialog.edit:SetText("")
        dialog.edit:Hide()
        dialog.tip:SetText(T("failure"))
    end
end
local function Label(parent, text, y, size, color, x, width)
    local label = GUI:CreateText(parent, text, size or "font.size.md", color or "color.text.primary", "CENTER")
    label:SetPoint("TOP", parent, "TOP", x or 0, -y)
    label:SetWidth(width or 486)
    return label
end
local function CreateDialog()
    local f = GUI:CreatePanel(_G.UIParent, {width=530, height=446, surface="color.surface.popup",
        border="color.popup.border", shadow=true})
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetFrameLevel(510)
    f:SetClampedToScreen(true)
    f:SetPoint("CENTER", _G.UIParent, "CENTER")
    f:EnableMouse(true)
    f:Hide()
    GUI:CreateCloseButton(f, function() f:Hide() end):SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    Label(f, T("title"), 16, "font.size.lg", "color.text.heading")
    f.title = Label(f, "", 53)
    f.detail = Label(f, "", 80, "font.size.sm", "color.text.secondary")
    f.edit = CopyField(f, 482, function() return f.code end)
    f.edit:SetPoint("TOP", f, "TOP", 0, -107)
    f.tip = Label(f, "", 151, "font.size.md", "color.text.heading")
    Label(f, T("privacy"), 181, "font.size.sm", "color.text.secondary")
    local qr = GUI:CreateIcon(f, {icon=YUI.Assets:Product("yhud", "gui\\raid-feedback-form.png"),
        size=168, crop=false})
    qr:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -258)
    local x, width = 94, 294
    Label(f, T("scan"), 276, "font.size.lg", "color.text.heading", x, width)
    Label(f, T("copyLink"), 311, "font.size.sm", "color.text.primary", x, width)
    f.link = CopyField(f, width, function() return FORM_URL end)
    f.link:SetPoint("TOP", f, "TOP", x, -337)
    f.link:SetText(FORM_URL)
    f.link:SetCursorPosition(0)
    Label(f, T("openLink"), 384, "font.size.sm", "color.text.secondary", x, width)
    local function Step(text, x, delta)
        local btn = GUI.Form:CreateButton(f,{width=128,height=28,text=T(text),onClick=function()
            Refresh(f, f.index + delta)
        end})
        btn:SetPoint("TOP", f, "TOP", x, -212)
        return btn
    end
    f.older = Step("older", -70, -1)
    f.newer = Step("newer", 70, 1)
    f.practice = GUI.Form:CreateButton(f, {width=176,height=28,text=T("testRun"),onClick=function()
        local ctx, action = HUD.RaidContext, f.action
        local ok, changed = HUD:GuardRaidCall(ctx.RunStockadeAction, ctx, action)
        if not ok then return end
        if changed and action == "testRun" then f:Hide()
        elseif not changed then Refresh(f) end
    end})
    f.practice:SetPoint("TOP", f, "TOP", 0, -212)
    f.practice:Hide()
    f:HookScript("OnHide", function() Clear(f); f.index = nil end)
    return f
end
function Feedback:RefreshTest()
    if self.dialog and self.dialog:IsShown() then Refresh(self.dialog) end
end
function Feedback:SetTestLabel(key)
    local button = self.button
    if not button or button.feedbackKey == key then return end
    button.feedbackKey = key
    button:SetText(T(key or "button"))
    button:RefreshTheme()
end
function Feedback:OpenHistory()
    if not Feedback.dialog then Feedback.dialog = CreateDialog() end
    Feedback.dialog:Show()
    Refresh(Feedback.dialog)
end
local function Open()
    if not Feedback.enabled or not HUD.RaidContext.monitoring then return end
    Feedback:OpenHistory()
end
local function PositionDB()
    return YUI.DB and YUI.DB.GetGlobal and YUI.DB:GetGlobal(HUD.PRODUCT_ID)
end
local function FinishDrag(btn)
    if not btn.dragging then return end
    btn.dragging = nil
    btn:StopMovingOrSizing()
    if btn.UpdateGUI2PixelLayout then btn:UpdateGUI2PixelLayout() end
    local db = PositionDB()
    local x, y = btn:GetCenter()
    local w, h = _G.UIParent:GetWidth(), _G.UIParent:GetHeight()
    if db and Number(x) and Number(y) and w > 0 and h > 0 then
        db.raidFeedbackPosition = {x=x/w, y=y/h}
    end
end
-- 复用 GUI2 的圆角填充和描边。鼠标状态只改变颜色。
local function StyleLauncher(btn)
    local grip = GUI:CreateIcon(btn, {icon=GUI:GetUIIcon("grip-vertical",16), size=14, crop=false})
    grip:SetPoint("RIGHT", btn, "RIGHT", -7, 0)
    local edge, fill
    if GUI.CreateRoundedButtonSurface then
        local root = GUI.GetCornerRoot and GUI:GetCornerRoot() or YUI.Assets:Product("yhud","gui\\bar-corners\\")
        edge, fill = GUI:CreateRoundedButtonSurface(btn, root, 8)
    end
    if edge and fill then
        local clear = {0,0,0,0}
        btn.gui2SurfaceToken, btn.gui2BorderToken = clear, clear
        btn.gui2HoverSurfaceToken, btn.gui2HoverBorderToken = clear, clear
        btn.gui2PressedSurfaceToken, btn.gui2PressedBorderToken = clear, clear
    end
    btn.gui2TextColorKey = "color.text.primary"
    btn.gui2HoverTextColorKey = "color.interaction.text"
    local function Paint(self)
        local down = self.gui2State == "pressed"
        local active = down or self.gui2State == "hover"
        if edge and fill then
            local r,g,b = GUI:GetColor(active and "color.interaction.border" or "color.border.strong")
            edge:SetVertexColor(r,g,b,1)
            fill:SetVertexColor(GUI:GetColor(down and "color.surface.sunken" or active and "color.surface.popup" or "color.surface.window"))
        end
        self.icon:SetVertexColor(GUI:GetColor(active and "color.interaction.text" or "color.state.info"))
        grip:SetVertexColor(GUI:GetColor(active and "color.text.primary" or "color.text.muted"))
    end
    local refresh = btn.RefreshTheme
    function btn:RefreshTheme()
        refresh(self)
        if self.text.GetUnboundedStringWidthForText then
            local width = math.max(114, 60 + math.ceil(self.text:GetUnboundedStringWidthForText(T(self.feedbackKey or "button"))))
            if self:GetWidth() ~= width then self:SetWidth(width) end
        end
        Paint(self)
    end
    btn:HookScript("OnEnter", Paint)
    btn:HookScript("OnLeave", Paint)
    btn:HookScript("OnMouseDown", Paint)
    btn:HookScript("OnMouseUp", Paint)
    btn:RefreshTheme()
end
local function CreateLauncher()
    local parent = _G.UIParent
    local btn = GUI.Form:CreateButton(parent,{text=T("button"),width=114,height=28,tone="default",radius=0,
        icon=YUI.Assets:Product("yhud","gui\\raid-feedback.png"), iconSize=17, iconLeftPadding=10,
        iconGap=6, textRightPadding=26, crop=false, preserveIconColor=true, tooltip=T("hint"),
        onClick=function()
            if not Feedback.button or Feedback.button.dragged then return end
            local ok = pcall(Open)
            if not ok and YUI.Print then YUI:Print(T("failure")) end
        end})
    btn:Hide()
    btn:SetPassThroughButtons("RightButton", "MiddleButton", "Button4", "Button5")
    btn:SetFrameStrata("MEDIUM")
    btn:SetMovable(true)
    btn:SetClampedToScreen(true)
    if btn.SetDontSavePosition then btn:SetDontSavePosition(true) end
    local db = PositionDB()
    local pos = db and db.raidFeedbackPosition
    if type(pos)=="table" and Number(pos.x) and Number(pos.y) and pos.x>=0 and pos.x<=1 and pos.y>=0 and pos.y<=1 then
        btn:SetPoint("CENTER", parent, "BOTTOMLEFT", pos.x*parent:GetWidth(), pos.y*parent:GetHeight())
    else
        btn:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -255, -95)
    end
    StyleLauncher(btn)
    btn:RegisterForDrag("LeftButton")
    btn:HookScript("OnMouseDown", function(self) self.dragged = nil end)
    btn:SetScript("OnDragStart", function(self)
        self.dragged = true
        if pcall(self.StartMoving, self) then self.dragging = true end
    end)
    btn:SetScript("OnDragStop", function(self) pcall(FinishDrag, self) end)
    btn:HookScript("OnHide", function(self) pcall(FinishDrag, self) end)
    return btn
end
local function ShowAfterCombat()
    Feedback.pendingLauncher = nil
    if Feedback.enabled then Feedback:SetEnabled(true) end
end
function Feedback:SetEnabled(enabled)
    self.enabled = enabled == true
    if not self.enabled then
        if self.pendingLauncher then
            YUI.Event:Off(self.pendingLauncher)
            self.pendingLauncher = nil
        end
        if self.button then self.button:Hide() end
        if self.dialog then self.dialog:Hide() end
        self:SetTestLabel(nil)
        return
    end
    if not self.button then
        if self.pendingLauncher then return end
        -- 战斗中首次入本只延后按钮初始化，避免写入受保护的鼠标穿透设置。
        local security = YUI.API and YUI.API.Security
        if security and security.InCombatLockdown and security.InCombatLockdown() then
            self.pendingLauncher = YUI.Event:Once("PLAYER_REGEN_ENABLED", ShowAfterCombat, self,
                { moduleId = HUD.PRODUCT_ID, traceName = "YHUD.RaidFeedback" })
            return
        end
        self.button = CreateLauncher()
    end
    self.button:Show()
end
