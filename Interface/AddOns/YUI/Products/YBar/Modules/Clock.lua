local lockoutPanels = setmetatable({}, { __mode = "k" })
local lockoutDifficulties = {
    [1] = "normal", [3] = "normal", [4] = "normal", [14] = "normal",
    [2] = "heroic", [5] = "heroic", [6] = "heroic", [15] = "heroic",
    [7] = "lfr", [17] = "lfr",
    [16] = "mythic", [23] = "mythic",
}
local lockoutDifficultyColors = {
    normal = "1eff00", heroic = "a335ee", lfr = "ffffff", mythic = "ff8000",
}
local lockoutRaidSizes = { [9] = 40, [242] = 20, [243] = 10 }
local lockoutSizeColors = { [40] = "ffc85a", [20] = "ff7eb6", [10] = "56dcc8" }
local lockoutProgressColors = {
    zero = { text = "f2e9df", r = 73/255, g = 65/255, b = 61/255 },
    partial = { text = "ffe0a0", r = 100/255, g = 68/255, b = 20/255 },
    full = { text = "baf7cb", r = 35/255, g = 73/255, b = 54/255 },
}
local LOCKOUT_TIME_COLOR = "c9bdb2"
local LOCKOUT_EXTENDED_COLOR = "a9d8ff"
local LOCKOUT_TIMEWALKING_COLOR = "68b6ff"
local LOCKOUT_COLUMN_GAP = 7
local LOCKOUT_MIN_PROGRESS_WIDTH = 42

local function LockoutColorText(text, color)
    return "|cff" .. color .. text .. "|r"
end

local function EnsureLockoutRow(gui, tooltip, index)
    -- All clock instances share the native tooltip and its single pool of rows.
    local panel = lockoutPanels[tooltip]
    if not panel then
        panel = gui:CreateFrame(tooltip, { mouse = false, hidden = true })
        panel.rows = {}
        panel.activeRows = 0
        lockoutPanels[tooltip] = panel
    elseif index == 1 then
        -- Native cleanup only hides the panel. Detach the old tooltip line before measuring.
        panel:ClearAllPoints()
    end

    local row = panel.rows[index]
    if not row then
        row = gui:CreateFrame(panel, { mouse = false })
        row.label = gui:CreateText(row, nil, nil, nil, "LEFT")
        row.label:SetWordWrap(false)
        row.label:SetPoint("LEFT")
        row.progress = gui:CreateText(row, nil, nil, nil, "CENTER")
        row.fill = gui:CreateTexture(row, { layer = "BACKGROUND" })
        row.progress:SetPoint("CENTER", row.fill)
        row.reset = gui:CreateText(row, nil, nil, nil, "RIGHT")
        row.reset:SetPoint("RIGHT")
        panel.rows[index] = row
    end
    return row
end

local function SetLockoutRow(row, label, progressText, palette, reset, font, size, flags)
    if font and (row.font ~= font or row.fontSize ~= size or row.fontFlags ~= flags) then
        row.label:SetFont(font, size, flags)
        row.progress:SetFont(font, size, flags)
        row.reset:SetFont(font, size, flags)
        row.font, row.fontSize, row.fontFlags = font, size, flags
    end
    row.label:SetText(label)
    row.progress:SetText(progressText)
    row.reset:SetText(reset)
    if palette then
        row.fill:SetColorTexture(palette.r, palette.g, palette.b, 1)
    end
    row.fill:SetShown(palette ~= nil)
end

local function CreateInstance(context)
local YUI = _G.YUI
local Events = context and context.events or YUI.Event
local function GetYBarDB()
    if context then return context:GetRoot() end
    if YUI.YBar and YUI.YBar.GetModuleRoot then return YUI.YBar:GetModuleRoot("Clock") end
    if YUI.YBar and YUI.YBar.EnsureDB then
        return YUI.YBar:EnsureDB()
    end
    local profile = YUI.DB and YUI.DB.GetProfile and YUI.DB:GetProfile("ybar")
    if type(profile) ~= "table" then
        return nil
    end
    if type(profile.YBar) ~= "table" then
        profile.YBar = {}
    end
    return profile.YBar
end
local YBar = YUI.YBar
local GUI2 = YUI.GUI2
local Rest = YBar.ClockRest
local Module = YBar.Module:New(context and context.id or "Clock")
local LegacyAPI = YUI.WOW_API
local CombatAPI = (YUI.API and YUI.API.Combat) or LegacyAPI
local SecurityAPI = (YUI.API and YUI.API.Security) or LegacyAPI
local UnitAPI = (YUI.API and YUI.API.Unit) or LegacyAPI
local L = YUI.Locale:Get("YBar")
local LC = YUI.Locale:Get("Core")
local LSM = LibStub("LibSharedMedia-3.0")

local FLASH_SPEED = 1 -- 冒号闪烁速度
local FLASH_MIN_ALPHA = 0.2 -- 冒号闪烁透明度下限 (0-1)
local CLOCK_TICK_INTERVAL = 1
local CLOCK_FLASH_FALLBACK_INTERVAL = 1 / 30
local CLOCK_FLASH_ANIMATION_DURATION = 1 / FLASH_SPEED

-- 默认字体设置
local DEFAULT_SIZE = 21
local DEFAULT_FONT = STANDARD_TEXT_FONT
local DEFAULT_COMBAT_TIME_COLOR = {1, 1, 1, 1}
local DEFAULT_COMBAT_TIME_SCENE = "all"
local CLOCK_DEFAULT_TEXT_COLOR = { 1, 1, 1, 1 }
local EnsureClockDB

local function GetPlayerClassColor()
    local _, classFile = UnitAPI.UnitClass("player")
    local color = UnitAPI.GetClassColor(classFile)
    if color then
        return color.r or 1, color.g or 1, color.b or 1, color.a or 1
    end
    return 1, 0.82, 0, 1
end

local function ResolveFont(font)
    -- Explicit paths must not be looked up as media names or globally overridden.
    if type(font) == "string" and (font:find("\\", 1, true) or font:find("/", 1, true)) then
        return YBar:ResolveFontPath(font, DEFAULT_FONT)
    end
    if font and font ~= "" then
        local fontPath = LSM:Fetch("font", font, true)
        if fontPath then
            return YBar:ResolveFontPath(fontPath, DEFAULT_FONT)
        end
    end

    return DEFAULT_FONT
end

local function GetDefaultFontKey()
    return (LSM.GetDefault and LSM:GetDefault("font")) or DEFAULT_FONT
end

local function NormalizeFontKey(font)
    if not font or font == "" then
        return GetDefaultFontKey()
    end

    if LSM:IsValid("font", font) then
        return font
    end

    if type(font) == "string" then
        local fontList = LSM:HashTable("font") or {}
        for name, path in pairs(fontList) do
            if path == font then
                return name
            end
        end
    end

    return font
end

local function BuildFontOptions()
    local fontList = LSM:HashTable("font") or {}
    local fontOptions = {}
    for name, path in pairs(fontList) do
        table.insert(fontOptions, {
            text = YUI.Locale and YUI.Locale.GetFontDisplayName
                and YUI.Locale:GetFontDisplayName(name)
                or name,
            value = name,
            render = function(btn)
                if btn and btn.text and path then
                    btn.text:SetFont(path, GUI2.Fonts.size_normal)
                end
            end,
        })
    end
    table.sort(fontOptions, function(a, b) return a.text < b.text end)

    if #fontOptions == 0 then
        fontOptions[1] = { text = LC["common.default"] or "Default", value = DEFAULT_FONT }
    end

    return fontOptions
end

local function GetClockFont(db)
    db = db or EnsureClockDB()
    -- Rendering may fall back, but must never overwrite the user's selection.
    return db.font or GetDefaultFontKey()
end

local function ApplyFont(fontString, font, size, flag)
    if not fontString then return end

    local fontPath = ResolveFont(font)
    local fontFlag = flag ~= "" and flag or nil
    local ok
    if GUI2.FontStyle and GUI2.FontStyle.TryFont then
        ok = GUI2.FontStyle.TryFont(fontString, fontPath, size, fontFlag)
    else
        local called, applied = pcall(fontString.SetFont, fontString, fontPath, size, fontFlag)
        ok = called and applied ~= false
    end
    if not ok and fontPath ~= DEFAULT_FONT then
        pcall(fontString.SetFont, fontString, DEFAULT_FONT, size, fontFlag)
    end
end

local function ApplyTextStyle(fontString, font, size, globalDB)
    if not fontString then return end

    local fontFlag = globalDB and (globalDB.fontFlags or (globalDB.fontOutline and "OUTLINE" or "")) or nil
    ApplyFont(fontString, font, size, fontFlag)

    if globalDB and globalDB.fontShadow then
        fontString:SetShadowColor(0, 0, 0, 1)
        fontString:SetShadowOffset(1, -1)
    else
        fontString:SetShadowColor(0, 0, 0, 0)
        fontString:SetShadowOffset(0, 0)
    end
end

local function MeasureText(module, content, font, size, globalDB)
    local measure = module.dummyText
    if not measure then
        measure = GUI2:CreateText(content, "", "font.size.sm", "color.ybar.text")
        module.dummyText = measure
    end
    ApplyTextStyle(measure, font, size, globalDB)
    local path, actualSize, flags = measure:GetFont()
    local shadow = not not globalDB.fontShadow
    local pixel = GUI2.mult or 1
    local cached = module.textMeasure
    if cached and cached.font == path and cached.size == actualSize and cached.flags == flags
        and cached.shadow == shadow and cached.pixel == pixel then return cached end

    -- Measure all digit pairs: the widest pair is not always 88. Keep this on
    -- the style/layout path, never on the one-second clock update.
    local pairWidth, textHeight = 0, size
    for value = 0, 99 do
        measure:SetText(string.format("%02d", value))
        pairWidth = math.max(pairWidth, measure:GetStringWidth() or 0)
        textHeight = math.max(textHeight, measure:GetStringHeight() or 0)
    end
    measure:SetText(":")
    local separatorWidth = measure:GetStringWidth() or 0
    textHeight = math.max(textHeight, measure:GetStringHeight() or 0)
    -- Leave rasterization space on both edges, plus thick-outline and shadow
    -- overhang. FontString metrics alone are not an ink bounding box.
    local inset = (2 + (flags and flags:find("THICKOUTLINE", 1, true) and 4 or 0) + (shadow and 1 or 0)) * pixel
    cached = cached or {}
    cached.font, cached.size, cached.flags = path, actualSize, flags
    cached.shadow, cached.pixel = shadow, pixel
    cached.hours = math.ceil(pairWidth * 2 + separatorWidth + inset)
    cached.minutes = math.ceil(pairWidth + inset)
    cached.separator = math.ceil(separatorWidth + inset)
    cached.height = math.ceil(textHeight + inset)
    module.textMeasure = cached
    measure:Hide()
    return cached
end

function EnsureClockDB()
    local ybarDB = GetYBarDB()
    if type(ybarDB) ~= "table" then
        return {}
    end
    ybarDB.Clock = ybarDB.Clock or {}
    return ybarDB.Clock
end

local function GetColorValue(color, fallback)
    color = type(color) == "table" and color or fallback
    return color[1] or color.r or fallback[1],
           color[2] or color.g or fallback[2],
           color[3] or color.b or fallback[3],
           color[4] or color.a or fallback[4] or 1
end

local function RefreshClockLayout()
    if Module.frame then
        Module:UpdateBarItem(Module.frame, Module.parent)
    end

    if not YUI.YBar then return end
    if SecurityAPI.InCombatLockdown and SecurityAPI.InCombatLockdown() then
        if YUI.YBar.UpdateLayout then YUI.YBar:UpdateLayout() end
        return
    end

    if YUI.YBar.UpdateLayoutImmediate then
        YUI.YBar:UpdateLayoutImmediate()
    elseif YUI.YBar.UpdateLayout then
        YUI.YBar:UpdateLayout()
    end
end

local function IsClockFlashEnabled()
    local db = GetYBarDB()
    return db and db.Clock and db.Clock.flash and true or false
end

local function StopClockTicker()
    if Module.clockTicker and Module.clockTicker.Cancel then
        Module.clockTicker:Cancel()
    end
    Module.clockTicker = nil
end

local function ClockTickerCallback()
    local cpuWatchdog = YUI.CPUWatchdog
    local cpuStartedAt = cpuWatchdog and cpuWatchdog.timingActive and cpuWatchdog:BeginProbeTiming()
    if Module.content then
        Module:UpdateTimeText(Module.content)
    end
    if cpuStartedAt then cpuWatchdog:EndProbeTiming("product.ybar-clock", cpuStartedAt) end
end

local cpuWatchdog = YUI.CPUWatchdog
if not context and cpuWatchdog and cpuWatchdog.RegisterProbe then
    cpuWatchdog:RegisterProbe("product.ybar-clock", {
        localeKey = "cpu_watch.probe.ybar_clock",
        kind = "function",
        target = ClockTickerCallback,
        snapshot = function() return { running = Module.clockTicker ~= nil } end,
    })
end

local function StartClockTicker()
    if Module.clockTicker or not Module.content or not (C_Timer and C_Timer.NewTicker) then
        return
    end

    if context and context.events then
        Module.clockTicker = context.events:EverySecond(ClockTickerCallback, Module)
    else
        Module.clockTicker = C_Timer.NewTicker(CLOCK_TICK_INTERVAL, ClockTickerCallback)
    end
end

local function ClockFlashFallbackOnUpdate(content, elapsed)
    if not content.clockFlashEnabled then
        content:SetScript("OnUpdate", nil)
        if content.textSep then content.textSep:SetAlpha(1) end
        return
    end

    content.flashTimer = (content.flashTimer or 0) + elapsed
    if content.flashTimer < CLOCK_FLASH_FALLBACK_INTERVAL then
        return
    end

    content.flashTimer = 0
    if content.textSep then
        local sinVal = (math.sin(CombatAPI.GetTime() * FLASH_SPEED) + 1) / 2
        local alpha = sinVal * (1 - FLASH_MIN_ALPHA) + FLASH_MIN_ALPHA
        content.textSep:SetAlpha(alpha)
    end
end

local function StopClockFlashDriver(content)
    if not content then return end

    content.clockFlashEnabled = false
    content.flashTimer = nil
    content:SetScript("OnUpdate", nil)

    if content.clockFlashGroup and content.clockFlashGroup.Stop then
        content.clockFlashGroup:Stop()
    end

    if content.textSep then
        content.textSep:SetAlpha(1)
    end
end

local function StartNativeClockFlash(content)
    local textSep = content and content.textSep
    if not textSep or type(textSep.CreateAnimationGroup) ~= "function" then
        return false
    end

    local group = content.clockFlashGroup
    if not group then
        local ok, createdGroup = pcall(textSep.CreateAnimationGroup, textSep)
        if not ok or not createdGroup or type(createdGroup.CreateAnimation) ~= "function" then
            return false
        end

        group = createdGroup
        if group.SetLooping then
            group:SetLooping("REPEAT")
        end

        local okFadeOut, fadeOut = pcall(group.CreateAnimation, group, "Alpha")
        local okFadeIn, fadeIn = pcall(group.CreateAnimation, group, "Alpha")
        if not okFadeOut or not fadeOut or not okFadeIn or not fadeIn then
            if group.Stop then group:Stop() end
            return false
        end

        fadeOut:SetOrder(1)
        fadeOut:SetFromAlpha(1)
        fadeOut:SetToAlpha(FLASH_MIN_ALPHA)
        fadeOut:SetDuration(CLOCK_FLASH_ANIMATION_DURATION)

        fadeIn:SetOrder(2)
        fadeIn:SetFromAlpha(FLASH_MIN_ALPHA)
        fadeIn:SetToAlpha(1)
        fadeIn:SetDuration(CLOCK_FLASH_ANIMATION_DURATION)

        content.clockFlashGroup = group
    end

    textSep:SetAlpha(1)
    if group.Stop then group:Stop() end
    if group.Play then group:Play() end
    return true
end

local function StartClockFlashDriver(content)
    StopClockFlashDriver(content)
    if not content or not IsClockFlashEnabled() then
        return
    end

    content.clockFlashEnabled = true
    if StartNativeClockFlash(content) then
        return
    end

    content:SetScript("OnUpdate", ClockFlashFallbackOnUpdate)
end

function Module:OnInitialize()
    self.frame = nil
    self.content = nil
    self.parent = nil
    self.clockTicker = nil
    self.combatStartTime = nil
    self.inCombatTimeMode = false
    self.combatTimeSceneMatched = false
end

function Module:OnLifecycleInitialize()
    if not self._ybarInitialized then
        self:OnInitialize()
        self._ybarInitialized = true
    end
end

function Module:IsCombatTimeEnabled(db)
    return not db or db.autoCombatTime ~= false
end

function Module:ShouldShowCombatTime(db)
    return self:IsCombatTimeEnabled(db) and self.inCombatTimeMode and self.combatStartTime and self.combatTimeSceneMatched
end

function Module:UpdateCombatTimeScene(db)
    db = db or (GetYBarDB() and GetYBarDB().Clock) or {}
    local scene = db.combatTimeScene or DEFAULT_COMBAT_TIME_SCENE

    if scene == "group" then
        self.combatTimeSceneMatched = IsInGroup and IsInGroup() or false
    elseif scene == "instance" then
        local inInstance = IsInInstance and IsInInstance()
        self.combatTimeSceneMatched = inInstance and true or false
    else
        self.combatTimeSceneMatched = true
    end
end

function Module:ApplyTextColors(content, db)
    if not content then return end
    db = db or (GetYBarDB() and GetYBarDB().Clock) or {}

    if self:ShouldShowCombatTime(db) then
        local r, g, b, a = GetColorValue(db.combatTimeColor, DEFAULT_COMBAT_TIME_COLOR)
        YBar:SetThemedTextRawColor(content.textH, r, g, b, a)
        YBar:SetThemedTextRawColor(content.textSep, r, g, b, a)
        YBar:SetThemedTextRawColor(content.textM, r, g, b, a)
        return
    end

    YBar:SetThemedTextRawColor(content.textH, 1, 1, 1, 1)
    YBar:SetThemedTextRawColor(content.textM, 1, 1, 1, 1)

    if db.colonClassColor then
        YBar:SetThemedTextRawColor(content.textSep, GetPlayerClassColor())
    else
        YBar:SetThemedTextColor(content.textSep, "color.ybar.text", CLOCK_DEFAULT_TEXT_COLOR)
    end
end

function Module:StartCombatTimer()
    self:UpdateCombatTimeScene()
    self.combatStartTime = CombatAPI.GetTime()
    self.inCombatTimeMode = true
    self:UpdateTimeText()
end

function Module:StopCombatTimer()
    self.combatStartTime = nil
    self.inCombatTimeMode = false
    self.combatTimeSceneMatched = false
    self:UpdateTimeText()
end

function Module:SyncCombatState()
    if SecurityAPI.InCombatLockdown() then
        if not self.inCombatTimeMode or not self.combatStartTime then
            self:StartCombatTimer()
        end
    elseif self.inCombatTimeMode or self.combatStartTime then
        self:StopCombatTimer()
    else
        self:UpdateTimeText()
    end
end

function Module:OnClockEvent(event, ...)
    local content = self.content
    if event == "UPDATE_INSTANCE_INFO" and content and GameTooltip:GetOwner() == content then
        local onEnter = content:GetScript("OnEnter")
        if onEnter then onEnter(content) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        self:StartCombatTimer()
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:StopCombatTimer()
    elseif event == "YUI_WORLD_READY" then
        self.pendingRestLevel = nil
        self:SyncCombatState()
        self:RefreshRestState()
    elseif event == "PLAYER_UPDATE_RESTING" then
        self:RefreshRestState()
    elseif event == "PLAYER_LEVEL_UP" then
        self:RefreshRestState((...))
    elseif event == "PLAYER_MAX_LEVEL_UPDATE" then
        self:RefreshRestState()
    end
end

function Module:RefreshRestState(newLevel)
    if not Rest then return end
    local eventLevel = Rest.ValidateLevel(newLevel)
    if eventLevel then
        self.pendingRestLevel = math.max(eventLevel, self.pendingRestLevel or 0)
    end
    if not self.clockRest then return end
    local db = GetYBarDB() and GetYBarDB().Clock or {}
    if not self._runtimeAttached or db.restEnabled == false
        or (self.content and self.content.IsVisible and not self.content:IsVisible()) then
        self.clockRest:SetActive(false)
        return
    end
    if db.restHideAtMaxLevel == true then
        local level = eventLevel
        if not level then
            if context and Events.ReadData then level = Events:ReadData("clock-player-level", Rest.ReadPlayerLevel)
            else level = Rest.ReadPlayerLevel() end
        end
        -- Keep the upgrade payload until the public provider catches up.
        if self.pendingRestLevel then
            if not eventLevel and level and level >= self.pendingRestLevel then
                self.pendingRestLevel = nil
            else
                level = self.pendingRestLevel
            end
        end
        local maximum
        if context and Events.ReadData then maximum = Events:ReadData("clock-max-level", Rest.ReadMaxPlayerLevel)
        else maximum = Rest.ReadMaxPlayerLevel() end
        if level and maximum and level >= maximum then self.clockRest:SetActive(false); return end
    end
    self.clockRest:UpdateDirection(self.parent)
    local resting
    if context and Events.ReadData then resting = Events:ReadData("clock-resting", Rest.ReadResting)
    else resting = Rest.ReadResting() end
    self.clockRest:SetActive(resting)
end

function Module:AttachRuntime()
    self._runtimeAttached = true

    if Events and not self.eventsAttached then
        Events:OffOwner(self)
        Events:On("UPDATE_INSTANCE_INFO", "OnClockEvent", self)
        Events:On("YUI_WORLD_READY", "OnClockEvent", self)
        Events:On("PLAYER_REGEN_DISABLED", "OnClockEvent", self)
        Events:On("PLAYER_REGEN_ENABLED", "OnClockEvent", self)
        Events:On("PLAYER_UPDATE_RESTING", "OnClockEvent", self)
        Events:On("PLAYER_LEVEL_UP", "OnClockEvent", self)
        Events:On("PLAYER_MAX_LEVEL_UPDATE", "OnClockEvent", self)
        self.eventsAttached = true
    end

    if self.content then
        self.updateAttached = false
        self:RefreshRuntime(true)
    end

    self:SyncCombatState()
end

function Module:DetachRuntime()
    self._runtimeAttached = false
    self.pendingRestLevel = nil
    StopClockTicker()

    if Events then
        Events:OffOwner(self)
    end

    self.eventsAttached = false
    self.updateAttached = false
    self.combatStartTime = nil
    self.inCombatTimeMode = false
    self.combatTimeSceneMatched = false
    if self.clockRest then self.clockRest:SetActive(false) end

    if self.content then
        if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == self.content then
            YUI.HideGameTooltip()
        end
        StopClockFlashDriver(self.content)
        self.content.timer = nil
        self.content.isHovering = false
    end

    if self.frame then
        self.frame:Hide()
    end
end

function Module:OnLifecycleEnable()
    self:AttachRuntime()
    if self.frame then
        self.frame:Show()
        self:UpdateBarItem(self.frame, self.parent)
    end
end

function Module:OnLifecycleDisable()
    self:DetachRuntime()
end

function Module:OnLifecycleProfileChanged()
    if YUI.YBar and YUI.YBar:IsSubModuleEnabled(self.name) then
        self:AttachRuntime()
        self:UpdateBarItem(self.frame, self.parent)
    else
        self:DetachRuntime()
    end
end

function Module:OnLifecycleConfigChanged()
    self:UpdateBarItem(self.frame, self.parent)
end

function Module:OnLifecycleLayoutChanged()
    if YUI.YBar and YUI.YBar:IsSubModuleEnabled(self.name) then
        self:AttachRuntime()
    else
        self:DetachRuntime()
    end
end

local function FormatLockoutName(name, difficulty, difficultyName, isRaid, maxPlayers, modern)
    local kind = lockoutDifficulties[difficulty]
    if modern then
        name = LockoutColorText(name, "f3eee6")
        if (difficulty == 24 or difficulty == 33) and difficultyName and difficultyName ~= "" then
            return LockoutColorText(format("(%s) ", difficultyName), LOCKOUT_TIMEWALKING_COLOR) .. name
        end
        local size = isRaid and lockoutRaidSizes[difficulty]
        if not size and isRaid and not kind and lockoutSizeColors[maxPlayers]
            and difficultyName == format(L["clock.difficulty.players"], maxPlayers) then
            size = maxPlayers
        end
        if size then
            local tag = format("(%s) ", format(L["clock.difficulty.players"], size))
            return LockoutColorText(tag, lockoutSizeColors[size]) .. name
        end
    end
    if not difficultyName or (modern and difficultyName == "") then
        return modern and name or " " .. name
    end
    if kind then
        return LockoutColorText(format("(%s)", L["clock.difficulty." .. kind]), lockoutDifficultyColors[kind]) .. " " .. name
    end
    local tag = format("(%s)", difficultyName)
    if modern then
        tag = LockoutColorText(tag, "ffffff")
    end
    return tag .. " " .. name
end

local function DeepsHiddenProgress(mapID, difficulty)
    if SecurityAPI.InCombatLockdown() then return end
    local system = YUI.API and YUI.API.System
    local complete = system and system.IsRaidEncounterComplete
    -- 用已击杀的索尼娅确认进度已加载，避免把尚未同步的 false 当作隐藏未击杀。
    if not complete or complete(mapID, 3490, difficulty) ~= true then return end
    local hidden = complete(mapID, 3488, difficulty) -- 翁布里诺斯
    if hidden == nil then return end
    local palette = hidden and lockoutProgressColors.full or lockoutProgressColors.partial
    return LockoutColorText(format(L["clock.tooltip.hidden_progress"], hidden and 1 or 0), palette.text)
end

local function FormatLockoutReset(reset)
    if not reset or reset <= 0 then return "" end
    local days = math.floor(reset / 86400)
    local hours = math.floor((reset % 86400) / 3600)
    if days > 0 then
        return format(L["clock.reset.days_hours"], days, hours)
    end
    return format(L["clock.reset.hours"], hours)
end

local function LockoutDimension(value)
    if type(value) == "number" and not SecurityAPI.IsSecretValue(value) then
        return value
    end
end

local function MeasureLockoutRow(row, total, extended)
    local lineHeight = LockoutDimension(row.progress:GetLineHeight())
    if not lineHeight or lineHeight <= 0 then return end
    -- 上次受限时给长名称留了固定宽度。重新测量前解除，避免影响恢复后的自适应布局。
    if row.lockoutLabelLimited then
        row.label:SetWidth(0)
        row.lockoutLabelLimited = nil
    end
    local labelWidth = LockoutDimension(row.label:GetStringWidth())
    local numberWidth = LockoutDimension(row.progress:GetStringWidth())
    local timeWidth = LockoutDimension(row.reset:GetStringWidth())
    local labelHeight = LockoutDimension(row.label:GetStringHeight())
    local resetHeight = LockoutDimension(row.reset:GetStringHeight())
    if not (labelWidth and numberWidth and timeWidth and labelHeight and resetHeight) then
        if not YUI.IsForever then return end
        -- 无限服在主城也可能只限制文字宽高。缺失的尺寸按公开行高和字号预留。
        local unit = math.max(lineHeight, row.fontSize or 0)
        local locale = YUI.Locale.Current and YUI.Locale:Current()
        local chinese = locale == "zhCN" or locale == "zhTW"
        if not labelWidth then
            labelWidth = math.ceil(unit * (chinese and 13 or 22))
            row.lockoutLabelLimited = true
        end
        numberWidth = numberWidth or unit * (total and total >= 10 and 3.5 or 2)
        timeWidth = timeWidth or unit * (chinese and 6 or 9)
        labelHeight = labelHeight or lineHeight
        resetHeight = resetHeight or (extended and 2 * lineHeight + 2 or lineHeight)
    end
    row.lockoutFillHeight = math.ceil(lineHeight) + 4
    row.lockoutHeight = math.max(row.lockoutFillHeight, math.ceil(labelHeight), math.ceil(resetHeight)) + 2
    return labelWidth, numberWidth, timeWidth
end

local function LayoutLockoutRows(panel, count, nameWidth, progressWidth, resetWidth)
    local progressLeft = math.ceil(nameWidth) + LOCKOUT_COLUMN_GAP
    local width = progressLeft + progressWidth + LOCKOUT_COLUMN_GAP + math.ceil(resetWidth)
    local offset = 0
    for index = 1, count do
        local row = panel.rows[index]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -offset)
        row:SetSize(width, row.lockoutHeight)
        if row.lockoutLabelLimited then row.label:SetWidth(progressLeft - LOCKOUT_COLUMN_GAP) end
        row.fill:ClearAllPoints()
        row.fill:SetPoint("LEFT", row, "LEFT", progressLeft, 0)
        row.fill:SetSize(progressWidth, row.lockoutFillHeight)
        row:Show()
        offset = offset + row.lockoutHeight
    end
    for index = count + 1, panel.activeRows do
        panel.rows[index]:Hide()
    end
    panel.activeRows = count
    panel:SetSize(width, offset)
    if not LockoutDimension(panel:GetWidth()) or not LockoutDimension(panel:GetHeight()) then return end
    return width, offset
end

local function AddLockoutHeading(tooltip)
    tooltip:AddLine(" ")
    tooltip:AddLine(L["clock.tooltip.saved_instances"])
end

local function InsertLockoutPanel(tooltip, panel, width, height, lineHeight)
    -- 挂到提示行后 GetWidth() 可能受限。先用公开尺寸完成计算，再一次性写入。
    local minimum = LockoutDimension(tooltip:GetMinimumWidth())
    local currentLine = LockoutDimension(tooltip:NumLines())
    local spacing = tooltip:GetCustomLineSpacing()
    if not minimum or not currentLine or SecurityAPI.IsSecretValue(spacing) then return false end
    local step = math.floor(lineHeight + 0.5) + (spacing or 2)
    if step <= 0 then return false end

    AddLockoutHeading(tooltip)
    GameTooltip_AddBlankLinesToTooltip(tooltip, math.ceil(height / step))
    if minimum < width then tooltip:SetMinimumWidth(width) end
    -- 标题占两行，面板已由当前提示框创建，沿用原生 insertedFrames 清理。
    panel:SetPoint("TOPLEFT", tooltip:GetLeftLine(currentLine + 3), "TOPLEFT", 0, 0)
    tooltip.insertedFrames = tooltip.insertedFrames or {}
    table.insert(tooltip.insertedFrames, panel)
    panel:Show()
    return true
end

local function AddSavedInstanceRows(tooltip, numSaved, modern, useColumns, deepsProgress)
    local count, nameWidth, progressWidth, resetWidth = 0, 0, LOCKOUT_MIN_PROGRESS_WIDTH, 0
    local font, size, flags, textHeight
    if useColumns then
        if tooltip.IsAnchoringSecret and SecurityAPI.SafeBoolean(tooltip:IsAnchoringSecret()) ~= false then
            return false
        end
        local fontLine = tooltip:GetLeftLine(2)
        textHeight = fontLine and LockoutDimension(fontLine:GetLineHeight())
        if not textHeight or textHeight <= 0 then return false end
        font, size, flags = fontLine:GetFont()
        if SecurityAPI.IsSecretValue(font) or SecurityAPI.IsSecretValue(size) or SecurityAPI.IsSecretValue(flags) then
            return false
        end
    elseif not modern then
        AddLockoutHeading(tooltip)
    end
    for index = 1, numSaved do
        local name, _, reset, difficulty, locked, extended, _, isRaid, maxPlayers, difficultyName, total, cleared, _, mapID =
            GetSavedInstanceInfo(index)
        if YUI.IsForever then
            local secret = SecurityAPI.IsSecretValue
            if secret(name) or secret(isRaid) or secret(locked) or secret(extended) then name = nil end
            if secret(difficulty) then difficulty = nil end
            if secret(difficultyName) then difficultyName = nil end
            if secret(maxPlayers) then maxPlayers = nil end
            if secret(reset) then reset = nil end
            if secret(total) or secret(cleared) then total, cleared = nil, nil end
        end
        if name and (isRaid or difficulty == 23 or difficulty == 24 or difficulty == 2) and (locked or extended) then
            local label = FormatLockoutName(name, difficulty, difficultyName, isRaid, maxPlayers, modern)
            if YUI.IsForever and isRaid and difficulty == 243 and total == 8 and cleared == 8
                and not SecurityAPI.IsSecretValue(mapID) and mapID == 3052 then
                -- 仅本次提示内复用，false 表示查过但不可读。双列回退不重复查询。
                if deepsProgress == nil then deepsProgress = DeepsHiddenProgress(mapID, difficulty) or false end
                if deepsProgress then label = label .. deepsProgress end
            end
            local progress = cleared and total and total > 0 and format("%d/%d", cleared, total)
            local resetText = FormatLockoutReset(reset)
            if modern then
                count = count + 1
                local palette = progress and lockoutProgressColors[cleared == 0 and "zero" or cleared == total and "full" or "partial"]
                local progressText = LockoutColorText(progress or "—", palette and palette.text or LOCKOUT_TIME_COLOR)
                if resetText ~= "" then
                    resetText = LockoutColorText(resetText, LOCKOUT_TIME_COLOR)
                end
                if extended then
                    local marker = LockoutColorText(L["clock.reset.extended"], LOCKOUT_EXTENDED_COLOR)
                    local separator = useColumns and "\n" or " "
                    resetText = resetText == "" and marker or marker .. separator .. resetText
                end
                if useColumns then
                    local row = EnsureLockoutRow(GUI2, tooltip, count)
                    SetLockoutRow(row, label, progressText, palette, resetText, font, size, flags)
                    local labelWidth, numberWidth, timeWidth = MeasureLockoutRow(row, total, extended)
                    if not labelWidth then return false, deepsProgress end
                    nameWidth = math.max(nameWidth, labelWidth)
                    progressWidth = math.max(progressWidth, math.ceil(numberWidth) + 8)
                    resetWidth = math.max(resetWidth, timeWidth)
                else
                    if count == 1 then AddLockoutHeading(tooltip) end
                    tooltip:AddDoubleLine(label .. " " .. progressText, resetText, 1, 1, 1, 1, 1, 1)
                end
            else
                local r, g, b = 1, 0.3, 0.3
                if extended then r, g, b = 0.3, 1, 0.3 end
                tooltip:AddDoubleLine(label .. (progress and " " .. progress or ""), resetText, r, g, b, 1, 1, 1)
            end
        end
    end
    if useColumns and count > 0 then
        local panel = lockoutPanels[tooltip]
        local width, height = LayoutLockoutRows(panel, count, nameWidth, progressWidth, resetWidth)
        if not width then return false, deepsProgress end
        return InsertLockoutPanel(tooltip, panel, width, height, textHeight), deepsProgress
    end
    return true
end

local function AddSavedInstances(tooltip)
    local numSaved = GetNumSavedInstances()
    if SecurityAPI.IsSecretValue(numSaved) or not numSaved or numSaved == 0 then return end

    local modern = YUI.IsRetail or YUI.IsForever
    local inserted, deepsProgress
    if modern and type(GameTooltip_AddBlankLinesToTooltip) == "function" then
        inserted, deepsProgress = AddSavedInstanceRows(tooltip, numSaved, modern, true)
        if inserted then return end
    end
    -- The column pass adds nothing to the tooltip until all dimensions are usable.
    AddSavedInstanceRows(tooltip, numSaved, modern, false, deepsProgress)
end

function Module:CreateBarItem(parent)
    -- YUI:Debug("Clock:CreateBarItem")

    -- 主框架：仅用于布局占位，不接收鼠标事件
    local frame = YBar:CreateBarItem(parent, {
        variant = "bare",
        width = 50,
        height = 20,
        showIcon = false,
        text = false,
        value = false,
    })
    
    -- 内容框架：承载文本和交互
    local content = GUI2:CreateButtonFrame(frame)
    content:SetSize(50, 20)
    
    content:SetScript("OnEnter", function(self)
        self.isHovering = true

        -- 请求最新的副本进度信息 (防抖：10秒内只请求一次)
        local now = CombatAPI.GetTime()
        if not self.lastRaidInfoRequest or (now - self.lastRaidInfoRequest) > 10 then
            self.lastRaidInfoRequest = now
            RequestRaidInfo()
        end

        local tooltipAnchor = "ANCHOR_TOP"
        -- 使用 content 的屏幕位置判断
        if self:GetBottom() > GetScreenHeight() / 2 then
            tooltipAnchor = "ANCHOR_BOTTOM"
        end
        
        GameTooltip:SetOwner(self, tooltipAnchor)
        GameTooltip:AddLine(L["clock.tooltip.title"])
        GameTooltip:AddLine(" ")
        
        local localHour, localMinute = GetGameTime()
        GameTooltip:AddDoubleLine(L["clock.tooltip.server_time"], format("%02d:%02d", localHour, localMinute), 1, 1, 1, 1, 0.82, 0)
        GameTooltip:AddDoubleLine(L["clock.tooltip.local_time"], date("%H:%M"), 1, 1, 1, 1, 0.82, 0)
        
        AddSavedInstances(GameTooltip)

        local headerColor = CreateColor(1, 0.82, 0)
        local headerHex = headerColor:GenerateHexColor()
        local white = "|cffffffff"
        local gold = "|c" .. headerHex
        
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(format("%s%s: |r%s%s|r", white, LC["common.left_click"], gold, L["clock.tooltip.open_calendar"]))
        GameTooltip:AddLine(format("%s%s: |r%s%s|r", white, LC["common.right_click"], gold, L["clock.tooltip.open_clock"]))
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff808080" .. LC["common.alt_left_click"] .. ": " .. LC["common.open_settings"] .. "|r")
        
        GameTooltip:Show()
    end)
    
    content:SetScript("OnLeave", function(self)
        self.isHovering = false
        if GameTooltip:GetOwner() == self then
            YUI.HideGameTooltip()
        end
        Module:UpdateTimeText(self)
    end)
    
    -- 点击与鼠标事件由 ActionHost 覆盖，content 只承载文本和 OnUpdate。
    local actionHost = YBar:CreateActionHost(content, {
        onEnter = function(_, owner)
            if YBar.OnModuleEnter then YBar:OnModuleEnter(frame) end
            local script = owner:GetScript("OnEnter")
            if script then script(owner) end
        end,
        onLeave = function(_, owner)
            if YBar.OnModuleLeave then YBar:OnModuleLeave(frame) end
            local script = owner:GetScript("OnLeave")
            if script then script(owner) end
        end,
    })
    if actionHost then
        actionHost:SetActions({
            left = {
                kind = "custom",
                onClick = function()
                    if SecurityAPI.InCombatLockdown() then return end
                    if ToggleCalendar then
                        pcall(ToggleCalendar)
                    end
                end,
            },
            right = {
                kind = "custom",
                onClick = function()
                    if ToggleTimeManager then
                        ToggleTimeManager()
                    elseif TimeManager_Toggle then
                        TimeManager_Toggle()
                    end
                end,
            },
            altLeft = {
                kind = "custom",
                onClick = function()
                    YUI:OpenYBarModuleSettings(Module.name)
                end,
            },
        })
    end

    content.statusSep, content.textSep = YBar:CreateStatusText(content, {
        variant = "single",
        value = ":",
        width = 8,
        height = 20,
        justifyH = "CENTER",
        colorKey = "color.ybar.text",
    })
    local textSep = content.textSep
    textSep:ClearAllPoints()
    textSep:SetPoint("CENTER", 0, 0)
    textSep:SetText(":")

    content.statusH, content.textH = YBar:CreateStatusText(content, {
        variant = "single",
        value = "",
        width = 24,
        height = 20,
        justifyH = "RIGHT",
        colorKey = "color.ybar.text",
    })
    local textH = content.textH
    textH:ClearAllPoints()
    textH:SetPoint("RIGHT", textSep, "LEFT", 0, 0)

    content.statusM, content.textM = YBar:CreateStatusText(content, {
        variant = "single",
        value = "",
        width = 24,
        height = 20,
        justifyH = "LEFT",
        colorKey = "color.ybar.text",
    })
    local textM = content.textM
    textM:ClearAllPoints()
    textM:SetPoint("LEFT", textSep, "RIGHT", 0, 0)
    
    -- 方便内部访问
    content.textH = textH
    content.textSep = textSep
    content.textM = textM
    YBar:RegisterBarItemHoverText(frame, textH, textSep, textM)
    
    -- 兼容旧引用 (外部可能通过 Module.frame 访问)
    frame.content = content
    frame.textH = textH
    frame.textSep = textSep
    frame.textM = textM
    frame.text = textH 
    
    self.frame = frame -- 保存引用
    self.content = content
    self.parent = parent
    if Rest then
        self.clockRest = Rest.New(content)
        content:HookScript("OnHide", function() Module.clockRest:SetActive(false) end)
        content:HookScript("OnShow", function() Module:RefreshRestState() end)
    end
    
    if not YUI.YBar or YUI.YBar:IsSubModuleEnabled(self.name) then
        self:AttachRuntime()
    end
    
    -- 初始更新
    self:UpdateBarItem(frame, parent)
    
    return frame
end

function Module:UpdateTimeText(frameOrContent)
    -- 兼容传入 frame 或 content
    local content = frameOrContent
    if content and content.content then content = content.content end -- 如果传入的是 frame
    if not content then 
        if self.content then content = self.content
        elseif self.frame and self.frame.content then content = self.frame.content 
        else return end
    end
    
    local db = GetYBarDB() and GetYBarDB().Clock or {}
    if self:ShouldShowCombatTime(db) then
        local elapsed = math.floor(CombatAPI.GetTime() - self.combatStartTime)
        if elapsed < 0 then elapsed = 0 end

        local hours = math.floor(elapsed / 3600)
        local minutes = math.floor((elapsed % 3600) / 60)
        local seconds = elapsed % 60

        if hours > 0 then
            if content.textH then content.textH:SetText(format("%d:%02d", hours, minutes)) end
        else
            if content.textH then content.textH:SetText(format("%02d", minutes)) end
        end

        if content.textM then content.textM:SetText(format("%02d", seconds)) end
        if not content.isHovering then self:ApplyTextColors(content, db) end
        return
    end

    local useLocal = db.useLocalTime -- 默认 false (服务器时间)
    local use24 = db.use24Hour ~= false -- 默认 true
    
    local hour, minute
    
    if useLocal then
        local t
        if context and Events.ReadData then t=Events:ReadData("clock-local",date,"*t") else t=date("*t") end
        hour = t.hour
        minute = t.min
    else
        if context and Events.ReadData then hour,minute=Events:ReadData("clock-server",GetGameTime)
        else hour,minute=GetGameTime() end
    end
    
    local textH = hour
    local textM = minute
    
    if not use24 then
        if hour >= 12 then
            if hour > 12 then hour = hour - 12 end
        else
            if hour == 0 then hour = 12 end
        end
        textH = hour
    end
    
    if content.textH then content.textH:SetText(format("%02d", textH)) end
    if content.textM then content.textM:SetText(format("%02d", textM)) end
    if not content.isHovering then self:ApplyTextColors(content, db) end
end

function Module:UpdateBarItem(frame, parent)
    if parent then self.parent = parent end

    if not frame then frame = self.frame end
    if not frame then return end
    
    local content = frame.content
    if not content then return end
    
    -- 获取配置
    local db = GetYBarDB() and GetYBarDB().Clock or {}
    local font = GetClockFont(db)
    local size = db.fontSize or DEFAULT_SIZE
    
    local globalDB = (GetYBarDB()) or {}
    local vPadding = db.vPadding or 0
    
    ApplyTextStyle(content.textH, font, size, globalDB)
    ApplyTextStyle(content.textSep, font, size, globalDB)
    ApplyTextStyle(content.textM, font, size, globalDB)
    local measured = MeasureText(self, content, font, size, globalDB)

    -- 旧版时钟自行限制屏幕边缘；实例布局已负责定位，不能再次按条高补偿。
    if not context and YUI.YBar and parent then
        local barHeight = parent:GetHeight()
        local textHeight = measured.height
        
        if parent == YUI.YBar.topFrame then
            -- 顶部条：限制向上偏移 (Screen Top)
            local maxPadding = (barHeight / 2) - (textHeight / 2)
            if vPadding > maxPadding then vPadding = maxPadding end
        elseif parent == YUI.YBar.bottomFrame then
            -- 底部条：限制向下偏移 (Screen Bottom)
            local minPadding = (textHeight / 2) - (barHeight / 2)
            if vPadding < minPadding then vPadding = minPadding end
        end
    end

    -- 应用 vPadding 到 content (相对于 frame)
    content:ClearAllPoints()
    content:SetPoint("CENTER", frame, "CENTER", 0, vPadding)
    
    -- textSep 在 content 中居中
    content.textSep:ClearAllPoints()
    content.textSep:SetPoint("CENTER", 0, 0)
    
    self:ApplyTextColors(content, db)
    
    -- 立即更新时间
    -- 预计算固定宽度
    local widthH, widthM, widthSep = measured.hours, measured.minutes, measured.separator
    self.fixedWidth = widthH + widthSep + widthM + 2

    content.textH:SetWidth(widthH)
    content.textH:SetHeight(measured.height)
    content.textH:SetJustifyH("RIGHT")
    content.textSep:SetWidth(widthSep)
    content.textSep:SetHeight(measured.height)
    content.textSep:SetJustifyH("CENTER")
    content.textM:SetWidth(widthM)
    content.textM:SetHeight(measured.height)
    content.textM:SetJustifyH("LEFT")
    
    self.dummyText:Hide()
    
    -- 更新 content 尺寸以匹配内容 (宽度)
    content:SetWidth(self.fixedWidth)
    if self.clockRest then
        self.clockRest:Configure(db, widthM * 2 + widthSep, font, size, globalDB, ApplyTextStyle, self.parent)
    end
    self:UpdateTimeText(content)
    if self._runtimeAttached then
        self:RefreshRuntime(true)
    end
    self.contentHeight = measured.height
    content:SetHeight(measured.height)
end

function Module:GetWidth()
    local db = GetYBarDB() and GetYBarDB().Clock or {}
    local padding = db.padding or 0
    local restPadding = self.clockRest and self.clockRest.sideReserve or 0
    -- Existing margins already provide space for the indicator on both sides.
    if restPadding > 0 then padding = math.max(padding, restPadding) end
    
    if self.fixedWidth then
        return self.fixedWidth + (padding * 2)
    end
    
    if self.content and self.content.textH and self.content.textSep and self.content.textM then
        return self.content.textH:GetStringWidth() + self.content.textSep:GetStringWidth() + self.content.textM:GetStringWidth() + (padding * 2)
    end
    return 50 -- 默认宽度
end

function Module:Update()
    self:UpdateBarItem()
end

function Module:RefreshRuntime(skipTimeUpdate)
    if not self._runtimeAttached then
        StopClockTicker()
        StopClockFlashDriver(self.content)
        if self.clockRest then self.clockRest:SetActive(false) end
        return
    end

    StartClockTicker()
    StartClockFlashDriver(self.content)
    self:RefreshRestState()

    if not skipTimeUpdate then
        self:UpdateTimeText()
    end
end

if not context then
YBar:RegisterModule(Module, {
    id = "ybar.clock",
    parent = "ybar",
    product = "ybar",
    scope = "ybar",
    dependencies = {"ybar", "core.event", "core.api", "core.locale"},
    defaultEnabled = true,
})
end

function Module:GetOptions()
    local S = YUI.Settings

    local fontOptions = BuildFontOptions()
    local defaultFont = NormalizeFontKey(GetDefaultFontKey())

    local function BinaryChoice(label, leftText, rightText, defaultValue, getValue, setValue)
        return {
            type = "binarychoice",
            label = label,
            inlineLabel = true,
            width = 220,
            labelWidth = 90,
            controlWidth = 120,
            values = {
                { text = leftText, value = false },
                { text = rightText, value = true },
            },
            default = defaultValue,
            get = getValue,
            set = setValue,
        }
    end

    local function InlineSwitch(label, defaultValue, getValue, setValue)
        return {
            type = "switch",
            label = label,
            inlineLabel = true,
            width = 220,
            labelWidth = 90,
            controlWidth = 60,
            leftText = LC["common.off"],
            rightText = LC["common.on"],
            default = defaultValue,
            get = getValue,
            set = setValue,
        }
    end
    
    local restFields = {
        InlineSwitch(L["clock.rest.enabled"], true,
            function() return EnsureClockDB().restEnabled ~= false end,
            function(value) EnsureClockDB().restEnabled = value; RefreshClockLayout() end),
        InlineSwitch(L["clock.rest.hide_max_level"], false,
            function() return EnsureClockDB().restHideAtMaxLevel == true end,
            function(value) EnsureClockDB().restHideAtMaxLevel = value; Module:RefreshRestState() end),
        {
            type = "dropdown", label = L["clock.rest.style"], inlineLabel = true,
            width = 220, labelWidth = 90, default = "zzz",
            options = {
                {text = "zZZ", value = "zzz"},
                {text = L["clock.rest.moon"], value = "moon"},
                {text = L["clock.rest.dots"], value = "dots"},
                {text = L["clock.rest.cup"], value = "cup"},
            },
            get = function()
                if Rest then local style = Rest.Resolve(EnsureClockDB()); return style end
                return EnsureClockDB().restStyle or "zzz"
            end,
            set = function(value)
                local db = EnsureClockDB()
                db.restStyle = value
                if value ~= "dots" and db.restPosition == "symmetric" then db.restPosition = "right" end
                RefreshClockLayout()
            end,
        },
        {
            type = "dropdown", label = L["clock.rest.size"], inlineLabel = true,
            width = 220, labelWidth = 90, default = "small",
            options = {
                {text = L["clock.rest.small"], value = "small"},
                {text = L["clock.rest.medium"], value = "medium"},
                {text = L["clock.rest.large"], value = "large"},
            },
            get = function()
                if Rest then local _, _, size = Rest.Resolve(EnsureClockDB()); return size end
                return EnsureClockDB().restSize or "small"
            end,
            set = function(value) EnsureClockDB().restSize = value; RefreshClockLayout() end,
        },
        {
            type = "dropdown", label = L["clock.rest.position"], tooltip = L["clock.rest.position_help"],
            inlineLabel = true, width = 400, labelWidth = 90, default = "corner",
            options = function()
                local values = {
                    {text = L["clock.rest.corner"], value = "corner"},
                    {text = L["clock.rest.right"], value = "right"},
                    {text = L["clock.rest.corner_top"], value = "corner_top"},
                    {text = L["clock.rest.corner_bottom"], value = "corner_bottom"},
                    {text = L["clock.rest.top"], value = "top"},
                    {text = L["clock.rest.bottom"], value = "bottom"},
                    {text = L["clock.rest.auto"], value = "auto"},
                }
                if EnsureClockDB().restStyle == "dots" then
                    values[#values+1] = {text = L["clock.rest.symmetric"], value = "symmetric"}
                end
                return values
            end,
            get = function()
                if Rest then local _, position = Rest.Resolve(EnsureClockDB()); return position end
                return EnsureClockDB().restPosition or "corner"
            end,
            set = function(value) EnsureClockDB().restPosition = value; RefreshClockLayout() end,
        },
        {
            type = "color", label = L["clock.rest.color"], field = false, controlWidth = 32, hasAlpha = true,
            get = function()
                local color = EnsureClockDB().restColor
                if color then return color end
                return {GUI2:GetColor("color.text.accent")}
            end,
            set = function(value)
                EnsureClockDB().restColor = value
                if Module.clockRest then Module.clockRest:ApplyColor(value) end
            end,
        },
    }
    -- Custom fields retain their bindings and use the designer transaction when present.
    for _, field in ipairs(restFields) do
        local set = field.set
        field.set = function(value)
            if self.RunConfigEdit then return self:RunConfigEdit(function() return set(value) end) end
            return set(value)
        end
    end

    local options = {
        {
            type = "row",
            children = {
                {
                    type = "dropdown",
                    label = LC["common.font"],
                    inlineLabel = true,
                    width = 220,
                    labelWidth = 90,
                    controlWidth = 120,
                    default = defaultFont,
                    options = fontOptions,
                    get = function()
                        return NormalizeFontKey(GetClockFont(EnsureClockDB()))
                    end,
                    set = function(val)
                        EnsureClockDB().font = NormalizeFontKey(val)
                        RefreshClockLayout()
                    end
                },
                {
                    type = "slider",
                    label = LC["common.font_size"],
                    inline = true,
                    inputWidth = 56,
                    labelWidth = 90,
                    width = 220,
                    min = 8, max = 64, step = 1,
                    get = function() return EnsureClockDB().fontSize or DEFAULT_SIZE end,
                    set = function(val)
                        EnsureClockDB().fontSize = val
                        RefreshClockLayout()
                    end
                },
            }
        },
        {
            type = "row",
            children = {
                {
                    type = "slider",
                    label = LC["common.horizontal_padding"],
                    inline = true,
                    inputWidth = 56,
                    labelWidth = 90,
                    width = 220,
                    min = 0, max = 500, step = 1,
                    get = function() return GetYBarDB().Clock and GetYBarDB().Clock.padding or 0 end,
                    set = function(val)
                        if not GetYBarDB().Clock then GetYBarDB().Clock = {} end
                        GetYBarDB().Clock.padding = val
                        if YUI.YBar then YUI.YBar:UpdateLayout() end
                    end
                },
                {
                    type = "slider",
                    label = L["clock.option.text_vertical_offset"],
                    tooltip = L["clock.option.text_vertical_offset_help"],
                    inline = true,
                    inputWidth = 56,
                    labelWidth = 90,
                    width = 220,
                    min = -200, max = 200, step = 1,
                    get = function() return GetYBarDB().Clock and GetYBarDB().Clock.vPadding or 0 end,
                    set = function(val)
                        if not GetYBarDB().Clock then GetYBarDB().Clock = {} end
                        GetYBarDB().Clock.vPadding = val
                        if YUI.YBar then YUI.YBar:UpdateLayout() end
                    end
                }
            }
        },
        { type = "space", height = 20 },
        {type = "row", children = {
            InlineSwitch(
                L["clock.option.colon_flash"],
                false,
                function()
                    if GetYBarDB().Clock and GetYBarDB().Clock.flash ~= nil then
                        return GetYBarDB().Clock.flash
                    end
                    return false 
                end,
                function(val)
                    if not GetYBarDB().Clock then GetYBarDB().Clock = {} end
                    GetYBarDB().Clock.flash = val
                    Module:RefreshRuntime()
                end
            ),
            InlineSwitch(
                L["clock.option.colon_class_color"],
                false,
                function()
                    if GetYBarDB().Clock and GetYBarDB().Clock.colonClassColor ~= nil then
                        return GetYBarDB().Clock.colonClassColor
                    end
                    return false 
                end,
                function(val)
                    if not GetYBarDB().Clock then GetYBarDB().Clock = {} end
                    GetYBarDB().Clock.colonClassColor = val
                    if YUI.YBar then YUI.YBar:UpdateLayout() end
                end
            ),
        }},
        {type = "row", children = {
            BinaryChoice(
                L["clock.option.time_format"],
                "12H",
                "24H",
                true,
                function()
                    if GetYBarDB().Clock and GetYBarDB().Clock.use24Hour ~= nil then
                        return GetYBarDB().Clock.use24Hour
                    end
                    return true
                end,
                function(val)
                    if not GetYBarDB().Clock then GetYBarDB().Clock = {} end
                    GetYBarDB().Clock.use24Hour = val
                    if YUI.YBar then YUI.YBar:UpdateLayout() end
                end
            ),
            BinaryChoice(
                L["clock.option.time_source"],
                L["clock.option.server"],
                L["clock.option.local"],
                false,
                function()
                    if GetYBarDB().Clock and GetYBarDB().Clock.useLocalTime ~= nil then
                        return GetYBarDB().Clock.useLocalTime
                    end
                    return false
                end,
                function(val)
                    if not GetYBarDB().Clock then GetYBarDB().Clock = {} end
                    GetYBarDB().Clock.useLocalTime = val
                    if YUI.YBar then YUI.YBar:UpdateLayout() end
                end
            ),
        }},
        {type = "divider", label = L["clock.rest.title"], width = 400, alignLeft = true},
        {
            type = "custom", retainedFields = restFields,
            render = function(parent, x, y, width)
                local labelWidth, bodyWidth, gap = 90, 120, 10
                local measure = GUI2:CreateText(parent, "", "font.size.md", "color.text.primary")
                measure:Hide()
                for _, field in ipairs(restFields) do
                    measure:SetText(field.label)
                    labelWidth = math.max(labelWidth, math.ceil(measure:GetStringWidth())+8)
                    local choices = type(field.options) == "function" and field.options() or field.options
                    if type(choices) == "table" then
                        for _, choice in ipairs(choices) do
                            measure:SetText(choice.text)
                            bodyWidth = math.max(bodyWidth, math.ceil(measure:GetStringWidth())+24)
                        end
                    end
                end
                local _, gridWidth, gridHeight = S:RenderAlignedFields(parent, {
                    x=x, y=y, width=width, columns=2, labelWidth=labelWidth, labelGap=gap,
                    bodyWidth=bodyWidth, columnGap=20, rowGap=10, fields=restFields,
                })
                return gridWidth, gridHeight
            end,
        },
        {
            type = "divider",
            label = L["clock.option.combat_time"],
            width = 400,
            alignLeft = true,
        },
        {type = "row", children = {
            InlineSwitch(
                L["clock.option.combat_time"],
                true,
                function()
                    if GetYBarDB().Clock and GetYBarDB().Clock.autoCombatTime ~= nil then
                        return GetYBarDB().Clock.autoCombatTime
                    end
                    return true
                end,
                function(val)
                    EnsureClockDB().autoCombatTime = val
                    Module:UpdateTimeText()
                end
            ),
            {
                type = "color",
                label = L["clock.option.combat_time_color"],
                width = 180,
                hasAlpha = true,
                default = DEFAULT_COMBAT_TIME_COLOR,
                get = function()
                    return GetYBarDB().Clock and GetYBarDB().Clock.combatTimeColor or DEFAULT_COMBAT_TIME_COLOR
                end,
                set = function(val)
                    EnsureClockDB().combatTimeColor = val
                    Module:UpdateTimeText()
                end
            },
        }},
        {
            type = "dropdown",
            label = L["clock.option.combat_time_scene"],
            inlineLabel = true,
            width = 220,
            labelWidth = 90,
            controlWidth = 120,
            default = DEFAULT_COMBAT_TIME_SCENE,
            options = {
                { text = L["clock.option.scene_all"], value = "all" },
                { text = L["clock.option.scene_group"], value = "group" },
                { text = L["clock.option.scene_instance"], value = "instance" },
            },
            get = function()
                return GetYBarDB().Clock and GetYBarDB().Clock.combatTimeScene or DEFAULT_COMBAT_TIME_SCENE
            end,
            set = function(val)
                local db = EnsureClockDB()
                db.combatTimeScene = val or DEFAULT_COMBAT_TIME_SCENE
                if Module.inCombatTimeMode then
                    Module:UpdateCombatTimeScene(db)
                end
                Module:UpdateTimeText()
            end
        }
    }
    return options
end

Module.moduleType = "Clock"
Module.instanceContext = context
return Module
end

local YBar = _G.YUI.YBar
YBar.ModuleFactories = YBar.ModuleFactories or {}
YBar.ModuleFactories.Clock = CreateInstance
CreateInstance()
