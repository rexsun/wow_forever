local addon, ns = ...
local YUI = _G.YUI or ns
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addon]
if not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end
local API, Security = YUI.API.Invites, YUI.API.Security
local L = YUI.Locale:Get("SocialEnhancement")
local Guard = { product = bootstrap and bootstrap.productId or YUI.ProductId or "suite" }
ns.InviteGuard = Guard
Guard.MAX_LEVEL_LIMIT = 60
local modes = { off = true, smart = true, known = true, all = true }
local recent, applications, blocked, history = {}, {}, {}, {}
local allowed = {}
local linkSerial, linkSession = 0, nil
local roster, scratch = {}, {}
local RECENT, REPEAT, PAUSE = 1800, 300, 600

local function LevelLimit(value)
    if type(value) == "number" and value >= 1 and value <= Guard.MAX_LEVEL_LIMIT and value == math.floor(value) then
        return value
    end
    return API.DEFAULT_LEVEL_LIMIT
end

-- 只保存账号选项和其他角色的公会。不导出好友、密语对象和过滤记录。
function Guard:GetConfig()
    local global = YUI.DB:GetGlobal(self.product)
    if not global then return { guild = "off", party = "off", levelLimit = API.DEFAULT_LEVEL_LIMIT } end
    if type(global.InviteGuard) ~= "table" then global.InviteGuard = {} end
    local c = global.InviteGuard
    c.levelLimit = LevelLimit(c.levelLimit)
    if not modes[c.guild] then c.guild = "smart" end
    if not modes[c.party] then c.party = "smart" end
    if type(c.recent) ~= "boolean" then c.recent = true end
    if type(c.alts) ~= "boolean" then c.alts = true end
    if type(c.repeats) ~= "boolean" then c.repeats = true end
    if type(c.mute) ~= "boolean" then c.mute = true end
    return c
end

local function Remember(cache, key, expires)
    if not key then return end
    if not cache[key] then
        local count, first, oldest = 0
        for k, at in pairs(cache) do
            count = count + 1
            if not oldest or at < oldest then first, oldest = k, at end
        end
        if count >= 256 then cache[first] = nil end
    end
    cache[key] = expires
end

function Guard:History() return history end
function Guard:IsBlocked(name) return blocked[API.Key(name)] ~= nil end
function Guard:ToggleBlock(name)
    local key = API.Key(name)
    if not key then return end
    allowed[key] = nil
    if blocked[key] then blocked[key] = nil else Remember(blocked, key, GetTime()) end
end

local function ChatName(name)
    return (name:gsub("%c", " "):gsub("|", "||"))
end

-- 链接只携带本次会话的本地编号。只从近期记录解析身份，不读取链接中的姓名或命令。
local function FindAllowRecord(self, link)
    local now = GetTime()
    for _, record in ipairs(history) do
        if record.link == link and record.expires > now and self.config[record.kind] ~= "off" then
            return record
        end
    end
end

local function OnItemRef(self, link, _, button)
    link = API.Text(link)
    if not link or not link:match("^addon:yuiinvite:%d+:%d+$")
        or Security.IsSecretValue(button) or button ~= "LeftButton" or not self.enabled then return end
    local record = FindAllowRecord(self, link)
    if not record then YUI:Print(L["invite.expired"]); return end
    local settings = YUI.Settings
    if not settings or not settings.ShowConfirmPopup then return end
    if settings.ConfirmFrame and settings.ConfirmFrame:IsShown() then return end
    local name = ChatName(record.name)
    self.pendingAllow = record
    settings:ShowConfirmPopup(L["invite.confirm"]:format(name), function()
        if self.pendingAllow ~= record then return end
        self.pendingAllow = nil
        -- 确认期间记录可能已过期、被新邀请挤出或被停用。
        if not self.enabled or FindAllowRecord(self, link) ~= record then
            YUI:Print(L["invite.expired"])
            return
        end
        Remember(allowed, record.key, GetTime() + PAUSE)
        record.link = nil
        YUI:Print(L["invite.allowed"]:format(name))
    end, {
        owner = self, acceptText = L["invite.confirm.accept"], noteText = L["invite.confirm.note"],
        onCancel = function() self.pendingAllow = nil end,
    })
end

local function WatchLinks(self, active)
    local registry = EventRegistry
    if self.registry then
        self.registry:UnregisterCallback("SetItemRef", self)
        self.registry = nil
    end
    if active and YUI.Settings and YUI.Settings.ShowConfirmPopup
        and registry and registry.RegisterCallback and registry.UnregisterCallback
        and pcall(registry.RegisterCallback, registry, "SetItemRef", OnItemRef, self) then
        self.registry = registry
    end
end

function Guard:Log(request, reason)
    local now = GetTime()
    if self.config.repeats and reason ~= "failed" then
        for _, record in ipairs(history) do
            if record.repeatKey == request.repeatKey and record.reason == reason
                and record.at + REPEAT > now and (record.link or not self.registry) then
                record.audio = request.audio
                return
            end
        end
    end
    local record = {
        time = date("%H:%M"), kind = request.kind, name = request.name,
        guild = request.guild, reason = reason, key = request.key, audio = request.audio,
        repeatKey = request.repeatKey, at = now, expires = now + PAUSE,
    }
    table.insert(history, 1, record)
    history[11] = nil
    if reason == "failed" or not YUI.Print then return end
    local message = L["invite.notice." .. request.kind]:format(ChatName(request.name))
    if self.registry then
        linkSession = linkSession or (date("%Y%m%d%H%M%S") .. math.floor(now * 1000))
        linkSerial = linkSerial + 1
        record.link = "addon:yuiinvite:" .. linkSession .. ":" .. linkSerial
        message = message .. "  |cff55d8ff|H" .. record.link .. "|h[" .. L["invite.allow"] .. "]|h|r"
    end
    YUI:Print(message)
end

function Guard:IsPaused()
    return self.untilTime ~= nil and self.untilTime > GetTime()
end

function Guard:TogglePause()
    self.untilTime = not self:IsPaused() and GetTime() + PAUSE or nil
    self:CancelPopup("party")
    self:CancelPopup("guild")
    self:StopInviteSound()
    self:SyncInviteSound()
    if YUI.Print then YUI:Print(L[self.untilTime and "invite.paused" or "invite.resumed"]) end
end

function Guard:OnGuild()
    local guid, realm, guild = API.GuildIdentity()
    if not guid then return end
    local c = self.config
    if type(c.guilds) ~= "table" then c.guilds = {} end
    local previous = c.guilds[guid]
    if not guild then
        c.guilds[guid] = nil
    elseif type(previous) ~= "table" or previous.realm ~= realm or previous.name ~= guild then
        c.guilds[guid] = { realm = realm, name = guild }
    end
    self.character, self.realm = guid, realm
end

local function OtherGuild(self, name)
    if not self.realm or type(self.config.guilds) ~= "table" then return false end
    for guid, entry in pairs(self.config.guilds) do
        if guid ~= self.character and type(entry) == "table" and entry.realm == self.realm and entry.name == name then return true end
    end
    return false
end

local function UpdateRoster(self)
    self.rosterPending = nil
    wipe(scratch)
    self.rosterDeferred = not API.ReadRoster(scratch)
    if self.rosterDeferred then return end
    local expires = GetTime() + RECENT
    for id in pairs(roster) do
        if not scratch[id] then Remember(recent, id, expires) end
    end
    roster, scratch = scratch, roster
end

function Guard:OnRoster(event)
    if self.rosterPending or (event == "PLAYER_REGEN_ENABLED" and not self.rosterDeferred) then return end
    if Security.InCombatLockdown() then self.rosterDeferred = true; return end
    self.rosterPending = YUI.Monitor:ScheduleTask(self, "roster", GetTime() + .15, UpdateRoster)
end

function Guard:OnWhisper(_, _, player)
    Remember(recent, API.Key(player), GetTime() + RECENT)
end

function Guard:OnApplication(_, id, status)
    status = API.Text(status)
    if not status or Security.IsSecretValue(id) or type(id) ~= "number" then return end
    if status == "applied" or status == "invited" then
        local now = GetTime()
        for result, entry in pairs(applications) do
            if entry.expires <= now then applications[result] = nil end
        end
        applications[id] = { leader = API.ApplicationLeader(id), expires = now + RECENT }
    else
        applications[id] = nil
    end
end

local function Applied(key, now)
    for id, entry in pairs(applications) do
        if entry.expires <= now then
            applications[id] = nil
        else
            entry.leader = entry.leader or API.ApplicationLeader(id)
            if not entry.leader or entry.leader == key then return true end
        end
    end
    return false
end

function Guard:LooksLikeAd(name, guild)
    -- 两类招揽特征用于标记疑似广告。低等级静音只看关系，不依赖这个标签。
    local text = ((name or "") .. "/" .. (guild or "")):gsub("[%s%p%d]", ""):gsub("丶", "")
    local item = text:find("背包", 1, true) or text:find("金币", 1, true) or text:find("包包", 1, true)
    local offer = text:find("就领", 1, true) or text:find("可领", 1, true)
        or text:find("免费领", 1, true) or text:find("能领", 1, true) or text:find("送", 1, true)
    local sale = text:find("全网最低", 1, true) or text:find("全服最低", 1, true)
        or text:find("要的进组", 1, true)
    local contact = text:find("看主页", 1, true) or text:find("看公会主页", 1, true)
        or text:find("进主页", 1, true) or text:find("加微信", 1, true) or text:find("加群", 1, true)
    return (item and (offer or contact or sale)) or (contact and offer)
end

function Guard:CanFilter(kind)
    return self.enabled and self.config[kind] ~= "off"
        and not self:IsPaused() and not Security.InCombatLockdown() and API.IsLowLevel(self.config.levelLimit)
end

local function Decide(self, r)
    local c, now = self.config, GetTime()
    local mode = c[r.kind]
    if (allowed[r.key] or 0) > now then return end
    -- 强制拒绝只决定弹窗。即使全部拒绝，也要先核对关系再决定是否静音。
    local forced = mode == "all" and "all" or (blocked[r.key] and "blocked" or nil)
    if forced and not c.mute then return forced end
    if r.guild and c.alts and OtherGuild(self, r.guild) then return forced end
    if r.kind == "party" and Applied(r.key, now) then return forced end
    if c.recent and (roster[r.key] or roster[r.guid] or (recent[r.key] or 0) > now
        or (recent[r.guid] or 0) > now) then return forced end
    -- nil 表示关系未确认。只在完整查询明确返回 false 后才归为陌生人。
    local known = API.Known(self, r)
    if known ~= false then return forced, known == nil and r.kind == "guild" end
    r.silent = c.mute
    return forced or (mode == "smart" and self:LooksLikeAd(r.name, r.guild) and "ad" or "stranger")
end

function Guard:MutePartyVoice(name)
    return self.muted ~= nil and self.muted == API.Text(name)
end

local function ReviewGuild(self)
    local r = self.guildReview
    self.guildReview = nil
    if not r then return end
    local name, guild = self:VisibleGuildInvite()
    if name ~= r.name or guild ~= r.guild then return end
    if self:CanFilter("guild") then r.reason = Decide(self, r) end
    if r.waitingSound and not r.silent then self:PlayGuildSound() end
    if r.reason then self:QueuePopup(r) end
end

function Guard:SyncLevel(event, level)
    if event == "PLAYER_LEVEL_UP" then API.NoteLevelUp(level) end
    if not API.IsLowLevel(self.config.levelLimit) then
        local review = self.guildReview
        self:CancelPopup("party")
        self:CancelPopup("guild")
        -- 若真实邀请还在等好友资料，保留同一弹窗的提示音。
        if review and review.waitingSound then
            local name, guild = self:VisibleGuildInvite()
            if name == review.name and guild == review.guild then self:PlayGuildSound() end
        end
    end
    self:SyncInviteSound(event)
end

function Guard:SetLevelLimit(value)
    local c, limit = self:GetConfig(), LevelLimit(value)
    if c.levelLimit == limit then return end
    c.levelLimit = limit
    if YUI.InviteGuard == self then self:SyncLevel() end
end

function Guard:OnInvite(event, name, second, healer, damage, crossRealm, crossShard, _, guid, quest)
    local kind = event == "PARTY_INVITE_REQUEST" and "party" or "guild"
    self:CancelPopup(kind)
    if kind == "party" then self.muted = nil end
    if not self:CanFilter(kind) or not API.Text(name) then return end
    local r = { kind = kind, name = name, key = API.Key(name) }
    if kind == "guild" then
        r.guild = API.Text(second)
        if not r.guild then return end
    else
        if Security.IsSecretValue(second) or Security.IsSecretValue(healer)
            or Security.IsSecretValue(damage) or Security.IsSecretValue(quest)
            or Security.IsSecretValue(crossRealm) or Security.IsSecretValue(crossShard) then return end
        r.crossRealm, r.crossShard, r.quest = crossRealm, crossShard, quest
        r.roles = second or healer or damage
        if quest and not r.roles then return end -- 任务同步有独立的原生确认流程
        r.guid = API.Text(guid)
    end
    r.repeatKey = kind .. ":" .. (r.guid or r.key) .. ":" .. (r.guild or "")
    local review
    r.reason, review = Decide(self, r)
    if review and not r.reason then
        -- 战网或好友名单尚未就绪。只复查同一份公会邀请，不轮询或追拒后来的邀请。
        local at = math.max(self.readyAt, GetTime() + .5)
        if YUI.Monitor:ScheduleTask(self, "guild-review", at, ReviewGuild) then self.guildReview = r end
    end
    if not r.reason then return end
    if r.silent and kind == "party" then self.muted = name end
    self:QueuePopup(r)
    return r.silent
end

function Guard:OnCancel(event)
    self:CancelPopup(event == "PARTY_INVITE_CANCEL" and "party" or "guild")
end

function Guard:InvalidateFriends(event)
    self.friends = nil
    if event == "BN_CONNECTED" or event == "BN_DISCONNECTED" then self.readyAt = GetTime() + 5 end
end

local function Watch(event, method, priority)
    YUI.Event:On(event, method, Guard, { moduleId = "component:SocialEnhancement", priority = priority })
end

function Guard:Refresh()
    if self.pendingAllow then
        self.pendingAllow = nil
        YUI.Settings:HideConfirmPopup(self)
    end
    self:StopInviteSound()
    YUI.Event:OffOwner(self)
    YUI.Monitor:CancelTasks(self)
    self:CancelPopup("party")
    self:CancelPopup("guild")
    self.friends, self.muted, self.rosterPending, self.rosterDeferred = nil, nil, nil, nil
    self.realm, self.character = nil, nil
    self.config = self:GetConfig()
    local c = self.config
    WatchLinks(self, self.enabled and (c.guild ~= "off" or c.party ~= "off"))
    if not self.enabled or (c.guild == "off" and c.party == "off") then
        self.untilTime, self.readyAt = nil, nil
        wipe(recent); wipe(applications); wipe(roster); wipe(scratch)
        wipe(allowed)
        for _, record in ipairs(history) do record.link = nil end
        if YUI.InviteGuard == self then YUI.InviteGuard = nil end
        return
    end
    local starting = not self.readyAt
    self.readyAt = self.readyAt or GetTime() + 5
    -- 关闭静音时也必须接收升级事件，避免按升级前的读数拦截。
    Watch("PLAYER_LEVEL_UP", "SyncLevel")
    if c.mute then
        Watch("PLAYER_LOGOUT", "StopInviteSound")
        Watch("PLAYER_ENTERING_WORLD", "SyncInviteSound")
        Watch("PLAYER_REGEN_DISABLED", "SyncInviteSound")
        Watch("PLAYER_REGEN_ENABLED", "SyncInviteSound")
        if c.guild ~= "off" then Watch("PLAYER_GUILD_UPDATE", "SyncInviteSound") end
        self:SyncInviteSound()
    end
    YUI.InviteGuard = self
    if c.guild ~= "off" then
        Watch("GUILD_INVITE_REQUEST", "OnGuildInvite")
        Watch("GUILD_INVITE_CANCEL", "OnCancel")
        if c.alts then
            Watch("PLAYER_GUILD_UPDATE", "OnGuild")
            Watch("PLAYER_ENTERING_WORLD", "OnGuild")
            self:OnGuild()
        end
        for _, event in ipairs({ "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE",
            "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_LIST_SIZE_CHANGED", "FRIENDLIST_UPDATE" }) do
            Watch(event, "InvalidateFriends")
        end
    end
    Watch("BN_CONNECTED", "InvalidateFriends")
    Watch("BN_DISCONNECTED", "InvalidateFriends")
    if c.party ~= "off" then
        Watch("PARTY_INVITE_REQUEST", "OnInvite", 100)
        Watch("PARTY_INVITE_CANCEL", "OnCancel")
        Watch("LFG_LIST_APPLICATION_STATUS_UPDATED", "OnApplication")
    else
        wipe(applications)
    end
    if c.recent then
        Watch("CHAT_MSG_WHISPER_INFORM", "OnWhisper")
        Watch("GROUP_ROSTER_UPDATE", "OnRoster")
        Watch("PLAYER_REGEN_ENABLED", "OnRoster")
        UpdateRoster(self)
    else
        wipe(recent); wipe(roster); wipe(scratch)
    end
    -- 角色刚进世界时原生邀请可能比组件更早出现，启动时核对一次已有的公会弹窗。
    if starting and self:CanFilter("guild") then
        local name, guild = self:VisibleGuildInvite()
        if name and guild then
            self:OnInvite("GUILD_INVITE_REQUEST", name, guild)
        end
    end
end

function Guard:SetEnabled(enabled, product)
    self.enabled, self.product = enabled, product
    self:Refresh()
end
