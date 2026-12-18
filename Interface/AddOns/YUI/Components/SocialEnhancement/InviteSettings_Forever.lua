local _, ns = ...
local YUI = _G.YUI or ns
if not YUI.IsForever then return end

local Guard = ns.InviteGuard
if not Guard then return end

local L = YUI.Locale:Get("SocialEnhancement")
local WIDTH, GAP = 520, 12
local HISTORY_LIMIT, BLOCK_WIDTH = 10, 150
local historyOpen = false
local search = YUI.Settings and YUI.Settings.Search
if search and search.RegisterCatalog then
    search:RegisterCatalog("component:SocialEnhancement", "SocialEnhancement", "",
        "invite.title invite.level_limit invite.guild invite.party invite.mute invite.recent invite.alts invite.repeats invite.pause invite.history.show")
end

local function PlainText(value)
    return (value:gsub("%c", " "):gsub("|", "||"))
end

local function FiltersOff(guard)
    local config = guard:GetConfig()
    return (config.guild or "off") == "off" and (config.party or "off") == "off"
end

local function HistoryRow(guard, record, refresh)
    -- 显示时转义，点击时仍使用这一行的原始完整姓名，不按可能变化的索引回查。
    local name = record.name
    local hasName = type(name) == "string" and name ~= ""
    local blocked = hasName and guard:IsBlocked(name)
    local player = hasName and PlainText(name) or L["invite.unknown"]
    if record.guild and record.guild ~= "" then
        player = player .. "  <" .. PlainText(record.guild) .. ">"
    end
    local summary = PlainText(record.time) .. "  ·  " .. L["invite." .. record.kind]
        .. "  ·  " .. L["invite.reason." .. record.reason]
    return {
        type = "row", gap = GAP, rowGap = 10,
        children = {
            {
                type = "text", width = WIDTH - GAP - BLOCK_WIDTH, justify = "LEFT",
                label = summary .. "\n" .. player,
            },
            {
                type = "button", width = BLOCK_WIDTH, disabled = not hasName,
                label = blocked and L["invite.unblock"] or L["invite.block"],
                tooltip = L["invite.block.tooltip"],
                onClick = function()
                    if not hasName then return end
                    guard:ToggleBlock(name)
                    refresh()
                end,
            },
        },
    }
end

function Guard:AddOptions(options, refresh)
    local filtersOff, paused = FiltersOff(self), self:IsPaused()
    local modes = {
        { value = "off", text = L["invite.mode.off"] },
        { value = "smart", text = L["invite.mode.smart"] },
        { value = "known", text = L["invite.mode.known"] },
        { value = "all", text = L["invite.mode.all"] },
    }
    local function Mode(key)
        local tooltip = L["invite.mode.tooltip"]
        if key == "guild" then tooltip = tooltip .. "\n" .. L["invite.guild.tooltip"] end
        return {
            type = "dropdown", label = L["invite." .. key], width = (WIDTH - GAP) / 2,
            options = modes, tooltip = tooltip,
            get = function() return self:GetConfig()[key] or "off" end,
            set = function(value)
                self:GetConfig()[key] = value
                self:Refresh()
                if filtersOff ~= FiltersOff(self) or paused ~= self:IsPaused() then refresh() end
            end,
        }
    end
    local function Toggle(key)
        return {
            type = "checkbox", text = L["invite." .. key], width = WIDTH, rowGap = 4,
            tooltip = L["invite." .. key .. ".tooltip"],
            get = function() return self:GetConfig()[key] ~= false end,
            set = function(value)
                self:GetConfig()[key] = value == true
                self:Refresh()
            end,
        }
    end

    options[#options + 1] = { type = "divider", label = L["invite.title"], width = WIDTH, alignLeft = true }
    options[#options + 1] = {
        type = "slider", label = L["invite.level_limit"], tooltip = L["invite.level_limit.tooltip"],
        width = WIDTH, inline = true, min = 1, max = self.MAX_LEVEL_LIMIT, step = 1,
        default = YUI.API.Invites.DEFAULT_LEVEL_LIMIT, instantUpdate = false,
        get = function() return self:GetConfig().levelLimit end,
        set = function(value) self:SetLevelLimit(value) end,
    }
    options[#options + 1] = {
        type = "row", gap = GAP, rowGap = 10, children = { Mode("guild"), Mode("party") },
    }
    options[#options + 1] = Toggle("mute")
    options[#options + 1] = Toggle("recent")
    options[#options + 1] = Toggle("alts")
    options[#options + 1] = Toggle("repeats")
    options[#options + 1] = {
        type = "row", gap = GAP,
        children = {
            {
                type = "button", width = 170, disabled = filtersOff,
                label = paused and L["invite.resume"] or L["invite.pause"],
                tooltip = L["invite.pause.tooltip"],
                onClick = function()
                    -- 页面停留超过十分钟时，旧的恢复按钮不能重新开启放行。
                    if not filtersOff and paused == self:IsPaused() then self:TogglePause() end
                    refresh()
                end,
            },
            {
                type = "button", width = 170,
                label = historyOpen and L["invite.history.hide"] or L["invite.history.show"],
                tooltip = L["invite.history.tooltip"],
                onClick = function()
                    historyOpen = not historyOpen
                    refresh()
                end,
            },
        },
    }

    if not historyOpen then return end
    local history = self:History()
    if #history == 0 then
        options[#options + 1] = {
            type = "text", label = L["invite.history.empty"], width = WIDTH,
            colorKey = "color.text.secondary", justify = "LEFT",
        }
    end
    for i = 1, math.min(#history, HISTORY_LIMIT) do
        options[#options + 1] = HistoryRow(self, history[i], refresh)
    end
end
