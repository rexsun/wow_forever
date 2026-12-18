local _, ns = ...
local YUI = _G.YUI or ns
local Guard = ns.InviteGuard
if not YUI.IsForever or not Guard then return end

local API, Security = YUI.API.Invites, YUI.API.Security
local Secret = Security.IsSecretValue
local pending = {}
local function Unprotected(frame)
    if Secret(frame) or not frame then return false end
    local forbidden = frame.IsForbidden and frame:IsForbidden()
    if Secret(forbidden) or forbidden then return false end
    local protected = frame:IsProtected()
    return not Secret(protected) and protected == false
end

local function Editable(frame)
    if Security.InCombatLockdown() or not Unprotected(frame) then return false end
    local shown = frame:IsShown()
    return not Secret(shown) and shown == true
end

-- 原生组队框由多个对话框复用。按实际模板校验整行，防止相同前缀串人。
local function MatchesParty(r, label)
    local text = label and API.Text(label:GetText())
    if not text then return false end
    local template = r.roles and INVITATION or GetPartyInviteString(r.crossRealm, r.crossShard)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
    if r.quest then text = text:gsub("^|A.-|a", "") end
    local expected = string.format(template, r.name)
    return text == expected or text:sub(1, #expected + 1) == expected .. "\n"
end

function Guard:VisibleGuildInvite()
    local frame = GuildInviteFrame
    if Editable(frame) and GuildInviteFrameGuildName then
        return API.Text(frame.inviter), API.Text(GuildInviteFrameGuildName:GetText())
    end
end

local function FindPopup(r)
    if r.guild then
        local name, guild = Guard:VisibleGuildInvite()
        if name == r.name and guild == r.guild then return GuildInviteFrame end
    elseif r.roles then
        if Editable(LFGInvitePopup) and MatchesParty(r, LFGInvitePopupText) then
            return LFGInvitePopup
        end
    else
        local frame = StaticPopup_FindVisible("PARTY_INVITE")
        if Editable(frame) and MatchesParty(r, frame:GetTextFontString()) then
            return frame
        end
    end
end

-- 1.60.1.71427。组队框用 880。客户端另有 PlayerInviteA，公会提示可能复用升级音。
local INVITE_KIT, ACCEPT_KIT, INVITE_FILE = 880, 881, 567451
local PARTY_FILE, GUILD_KIT, GUILD_FILE = 567448, 888, 567431
local DECLINE_FILE, CLOSE_FILE = 567490, 567464
local hooked, mutedDialog, deferredParty = {}, nil, nil
local held, replaying, temporary = {}, false, false

-- 仅按需查看当前声音状态和最近三次拦截路径，不输出角色或公会名。
function Guard:SoundStatus()
    local state = {
        mute = self.config.mute, lowLevel = API.IsLowLevel(self.config.levelLimit), paused = self:IsPaused(),
        guild = held[GUILD_FILE] == true, party = held[INVITE_FILE] == true, partyAlt = held[PARTY_FILE] == true,
    }
    for i, r in ipairs(self:History()) do
        if i > 3 then break end
        state[i] = r.kind .. "/" .. r.reason .. "/" .. (r.audio or "unknown")
    end
    return state
end

local function Mute(file)
    if held[file] then return true end
    if type(MuteSoundFile) ~= "function" or type(UnmuteSoundFile) ~= "function" then return false end
    local ok, result = pcall(MuteSoundFile, file)
    if ok and not Secret(result) and result ~= false then
        held[file] = true
        return true
    end
    return false
end

local function Release(file)
    if not held[file] then return end
    local ok, result = pcall(UnmuteSoundFile, file)
    if ok and not Secret(result) and result ~= false then held[file] = nil end
end

local function RestoreFile()
    mutedDialog = nil
    if temporary then
        temporary = false
        Release(INVITE_FILE)
    end
end

local function PlayOriginal(kit, channel)
    local file = kit == GUILD_KIT and GUILD_FILE or INVITE_FILE
    if not held[file] then return YUI.API.Sound.PlayKit(kit, channel) end
    replaying = true
    Release(file)
    YUI.API.Sound.PlayKit(kit, channel)
    Mute(file)
    replaying = false
end

-- 频道、任务同步等共享音效按原通道放回。
-- 此钩子无法解绑，非目标声音直接返回，避免每次 PlaySound 都分配回调结果表。
local function OnPlaySound(kit, channel)
    if replaying or not (held[INVITE_FILE] or held[GUILD_FILE]) or Secret(kit) then return end
    if kit == GUILD_KIT and held[GUILD_FILE] and not Secret(channel) then
        PlayOriginal(kit, channel)
    elseif held[INVITE_FILE] and not mutedDialog and (kit == INVITE_KIT or kit == ACCEPT_KIT) and not Secret(channel) then
        PlayOriginal(kit, channel)
    end
end

function Guard:PlayGuildSound()
    PlayOriginal(GUILD_KIT)
end

function Guard:OnGuildInvite(...)
    local silent = self:OnInvite(...)
    if not held[GUILD_FILE] or silent then return end
    -- 登录时名单可能尚未就绪。只给真实事件保留一次补播，启动扫描不补播。
    if self.guildReview then
        self.guildReview.waitingSound = true
    else
        self:PlayGuildSound()
    end
end

function Guard:ReleaseInviteSound(discard)
    if not mutedDialog and not deferredParty then return end
    RestoreFile()
    YUI.Monitor:CancelTask(self, "invite-sound")
    if deferredParty then
        -- 事件先到时，下一份邀请可能在关闭任务运行前到达。先核对上一份，避免补播已静音的邀请。
        local previous = pending.party
        if previous and previous.silent then
            local ok, frame = pcall(FindPopup, previous)
            if ok and frame == deferredParty then discard = true end
        end
        deferredParty = nil
        if discard ~= true then PlayOriginal(INVITE_KIT) end
    end
end

local function ReleaseDeclineSound()
    Release(DECLINE_FILE)
    Release(CLOSE_FILE)
end

function Guard:StopInviteSound()
    self:ReleaseInviteSound()
    -- 停止静音后，下一帧的关闭任务不得再静音。
    self.muted = nil
    if pending.party then pending.party.silent = false end
    if pending.guild then pending.guild.silent = false end
    YUI.Monitor:CancelTask(self, "invite-resume")
    YUI.Monitor:CancelTask(self, "invite-decline")
    ReleaseDeclineSound()
    Release(INVITE_FILE)
    Release(PARTY_FILE)
    Release(GUILD_FILE)
end

function Guard:SyncInviteSound(event)
    local levelUpSound = event == "PLAYER_LEVEL_UP" and held[GUILD_FILE]
    if not self.enabled or not self.config.mute
        or event == "PLAYER_REGEN_DISABLED" or Security.InCombatLockdown() or not API.IsLowLevel(self.config.levelLimit) then
        self:StopInviteSound()
        if levelUpSound then self:PlayGuildSound() end
        return
    end
    if levelUpSound then self:PlayGuildSound() end
    if self:IsPaused() then
        YUI.Monitor:ScheduleTask(self, "invite-resume", self.untilTime, self.SyncInviteSound)
        return
    end
    if not (YUI.API.Sound and YUI.API.Sound.PlayKit) or type(PlaySound) ~= "function"
        or type(MuteSoundFile) ~= "function" or type(UnmuteSoundFile) ~= "function" then return end
    if self.config.party ~= "off" and not (hooked.StaticPopup_SetUpPosition
        and hooked.StaticPopup_Show and hooked.StaticPopupSpecial_Show) then self:InstallInviteSoundHooks() end
    if not hooked.PlaySound then
        hooked.PlaySound = pcall(hooksecurefunc, _G, "PlaySound", OnPlaySound)
    end
    if not hooked.PlaySound then return end
    if self.config.guild ~= "off" and API.CanReceiveGuildInvite() then
        Mute(GUILD_FILE)
    else
        Release(GUILD_FILE)
    end
    if self.config.party ~= "off" and not mutedDialog and hooked.StaticPopup_SetUpPosition
        and hooked.StaticPopup_Show and hooked.StaticPopupSpecial_Show and Mute(INVITE_FILE) then
        Mute(PARTY_FILE)
    end
end

local function BeforeShow(dialog)
    if YUI.InviteGuard ~= Guard or not Guard.config.mute or mutedDialog or Secret(dialog) or not dialog then return end
    if dialog ~= LFGInvitePopup and API.Text(dialog.which) ~= "PARTY_INVITE" then return end
    local after = dialog == LFGInvitePopup and "StaticPopupSpecial_Show" or "StaticPopup_Show"
    if not hooked[after] or not Guard:CanFilter("party") or type(PlaySound) ~= "function"
        or not (YUI.API.Sound and YUI.API.Sound.PlayKit) then return end
    -- 标题可能尚未写完或带有颜色标记。统一等邀请事件核对身份，避免先从标题误判再补播。
    if deferredParty then Guard:ReleaseInviteSound() end
    -- 原生流程意外中止时，也在下一次唤醒恢复。
    if not YUI.Monitor:ScheduleTask(Guard, "invite-sound", GetTime() + .01, Guard.ReleaseInviteSound) then return end
    temporary = not held[INVITE_FILE]
    if Mute(INVITE_FILE) then
        mutedDialog = dialog
    else
        temporary = false
        YUI.Monitor:CancelTask(Guard, "invite-sound")
    end
end

local function AfterShow(which)
    if not mutedDialog or Secret(which) then return end
    if (mutedDialog == LFGInvitePopup and which == mutedDialog)
        or (mutedDialog ~= LFGInvitePopup and which == "PARTY_INVITE") then
        -- 结束本次显示阶段，确认是同一份被拦截的陌生人邀请才取消补播。
        deferredParty = mutedDialog
        RestoreFile()
    end
end

function Guard:InstallInviteSoundHooks()
    if not MuteSoundFile or not UnmuteSoundFile then return end
    for _, method in ipairs({ "StaticPopup_Show", "StaticPopupSpecial_Show", "StaticPopup_SetUpPosition" }) do
        if not hooked[method] then
            local callback = method == "StaticPopup_SetUpPosition" and BeforeShow or AfterShow
            hooked[method] = Security.SafeHook("SocialEnhancement:" .. method, _G, method, callback)
        end
    end
end

function Guard:CancelPopup(kind)
    if kind == "guild" and self.guildReview then
        self.guildReview = nil
        YUI.Monitor:CancelTask(self, "guild-review")
    end
    if pending[kind] then
        if kind == "party" and deferredParty then self:ReleaseInviteSound() end
        pending[kind] = nil
        YUI.Monitor:CancelTask(self, kind)
    end
end

local function Decline(r, frame)
    if r.roles then
        if not DeclineGroup or not StaticPopupSpecial_Hide then return false end
        DeclineGroup()
        StaticPopupSpecial_Hide(frame)
    else
        -- 普通组队框和公会框均由原生 OnHide 拒绝。不点击按钮，不接管鼠标。
        Security.SecureCallFunction(frame.Hide, frame)
    end
    local shown = frame:IsShown()
    return not Secret(shown) and shown == false
end

local function TryClose(r)
    local ok, frame = pcall(FindPopup, r)
    if not ok or not frame then return false end
    -- 只记录本次实际走过的分支，不记录音频内容，也不把 API 成功当成实机无声。
    if not r.silent then
        r.audio = "pass"
        if held[DECLINE_FILE] or held[CLOSE_FILE] then
            YUI.Monitor:CancelTask(Guard, "invite-decline")
            ReleaseDeclineSound()
        end
    elseif r.guild then
        r.audio = held[GUILD_FILE] and (r.waitingSound and "guild-review" or "guild") or "guild-unarmed"
    else
        r.audio = deferredParty == frame and "party" or "party-unmatched"
    end
    if r.silent and deferredParty == frame then Guard:ReleaseInviteSound(true) end
    -- 原生拒绝声可能在 Hide 返回后才提交。连续拒绝复用一次恢复任务。
    local declineMuted = r.silent and Mute(DECLINE_FILE)
    local closeMuted = r.silent and (r.guild or r.roles) and Mute(CLOSE_FILE)
    local closed, hidden = pcall(Decline, r, frame)
    if declineMuted or closeMuted then
        if not closed or not hidden
            or not YUI.Monitor:ScheduleTask(Guard, "invite-decline", GetTime() + .03, ReleaseDeclineSound) then
            ReleaseDeclineSound()
        end
    end
    if closed and hidden then
        Guard:Log(r, r.reason)
    else
        Guard:Log(r, "failed")
    end
    return true
end

local function Resolve(self, kind)
    local r = pending[kind]
    pending[kind] = nil
    if r and self:CanFilter(kind) and not TryClose(r) then self:Log(r, "failed") end
end

function Guard:QueuePopup(r)
    if TryClose(r) then return true end
    -- 部分加载顺序下，原生弹窗会晚于 YUI 的事件监听器创建。下一帧只核对一次。
    pending[r.kind] = r
    if YUI.Monitor:ScheduleTask(self, r.kind, GetTime() + .01, Resolve) then return true end
    pending[r.kind] = nil
    return false
end
