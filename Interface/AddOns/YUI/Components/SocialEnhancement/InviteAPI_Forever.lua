local addon, ns = ...
local YUI = _G.YUI or ns
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addon]
if not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

local API = {}
YUI.API.Invites = API
local Security = YUI.API.Security
local Secret = Security.IsSecretValue

-- 缺失、受限、读取失败和否定结果分开处理。邀请信息不用于发送消息。
local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and not Secret(value) then return value end
end

API.DEFAULT_LEVEL_LIMIT = 10
local pendingLevel

-- 升级事件可能早于 UnitLevel 刷新。保留新等级，以便期间调整上限也能正确判断。
function API.NoteLevelUp(level)
    if not Secret(level) and type(level) == "number" and level >= 1 and level == math.floor(level) then
        pendingLevel = level
    end
end

function API.IsLowLevel(limit)
    local level = Read(YUI.API.Unit and YUI.API.Unit.GetPlayerLevel)
    if type(level) ~= "number" or level < 1 or level ~= math.floor(level) then return false end
    if pendingLevel then
        if level < pendingLevel then level = pendingLevel else pendingLevel = nil end
    end
    return level <= (limit or API.DEFAULT_LEVEL_LIMIT)
end

function API.CanReceiveGuildInvite()
    return Read(IsInGuild) == false
end

function API.Text(value)
    if not Secret(value) and type(value) == "string" and value ~= "" then return value end
end

local function Realm(value)
    value = API.Text(value)
    return value and value:gsub("%s+", ""):lower()
end

local function LocalRealm()
    return Realm(Read(GetNormalizedRealmName)) or Realm(Read(GetRealmName))
end

-- 保留无限服姓氏和空格。只有确定本服时才合并带服名和不带服名的写法。
function API.Key(name, realm)
    name = API.Text(name)
    if not name then return nil end
    local character, suffix = name:match("^(.+)%-(.+)$")
    return (character or name):lower() .. "-" .. (Realm(suffix or realm) or LocalRealm() or "")
end

function API.GuildIdentity()
    local guid = API.Text(Read(UnitGUID, "player"))
    local member = Read(IsInGuild)
    if not guid or type(member) ~= "boolean" then return end
    local realm = LocalRealm() or guid:match("^Player%-(%d+)%-")
    if not realm then return end
    if not member then return guid, realm, false end
    local guild = API.Text(Read(GetGuildInfo, "player"))
    if guild then return guid, realm, guild end
end

function API.ReadRoster(target)
    if Security.InCombatLockdown() then return false end
    local raid = Read(IsInRaid)
    local count = Read(GetNumGroupMembers)
    if type(raid) ~= "boolean" or type(count) ~= "number" then return false end
    for index = 1, math.min(raid and 40 or 4, raid and count or count - 1) do
        local unit = (raid and "raid" or "party") .. index
        local guid = API.Text(Read(UnitGUID, unit))
        local name = API.Text(Read(YUI.API.Unit.GetCharacterName, unit))
        if guid then target[guid] = true end
        if name then target[API.Key(name)] = true end
    end
    return true
end

function API.ApplicationLeader(id)
    if Secret(id) or type(id) ~= "number" then return end
    local info = Read(C_LFGList and C_LFGList.GetSearchResultInfo, id)
    local key = type(info) == "table" and API.Key(info.leaderName)
    if key then return key end
    local leader = Read(C_LFGList and C_LFGList.GetSearchResultLeaderInfo, id)
    if type(leader) == "table" then return API.Key(leader.name) end
end

-- 其他版本、地区和停在选角界面的账号不能发出本服邀请。
local function CanInvite(game)
    if Secret(game.clientProgram) or Secret(game.isOnline) then return end
    if game.isOnline == false or (game.clientProgram ~= "WoW" and game.clientProgram ~= BNET_CLIENT_WOW) then return false end
    if Secret(game.wowProjectID) or Secret(game.isInCurrentRegion) then return end
    if game.isInCurrentRegion == false or (WOW_PROJECT_ID and game.wowProjectID and game.wowProjectID ~= WOW_PROJECT_ID) then return false end
    if Secret(game.characterName) or Secret(game.realmName) then return end
    if not API.Text(game.characterName) then
        if not Secret(game.hasRealmInfo) and game.hasRealmInfo == false
            and not Secret(game.playerGuid) and not game.playerGuid then return false end
        return
    end
    return true
end

-- 公会请求没有 GUID。按需获取在线角色，好友事件只使快照失效。
-- 避免用仅比较短名的结果决定是否拒绝，也不把查询失败缓存为空名单。
local function GuildFriends(bn, legacy)
    local names = {}
    if legacy then
        local count = Read(C_FriendList.GetNumFriends)
        if type(count) ~= "number" then return end
        for i = 1, count do
            local info = Read(C_FriendList.GetFriendInfoByIndex, i)
            local key = type(info) == "table" and API.Key(info.name)
            if not key then return end
            names[key] = true
        end
    end
    local count = Read(BNGetNumFriends)
    if type(count) ~= "number" then return end
    for i = 1, count do
        local n = Read(bn.GetFriendNumGameAccounts, i)
        if type(n) ~= "number" then return end
        for j = 1, n do
            local game = Read(bn.GetFriendGameAccountInfo, i, j)
            if type(game) ~= "table" then return end
            local eligible = CanInvite(game)
            if eligible == nil then return end
            if eligible then names[API.Key(game.characterName, game.realmName)] = true end
        end
    end
    return names
end

local function PartyFriend(bn, legacy, guid)
    if not guid or not bn.GetAccountInfoByGUID then return end
    local ok, account = pcall(bn.GetAccountInfoByGUID, guid)
    if not ok or Secret(account) then return end
    if account then
        if type(account) ~= "table" or Secret(account.isFriend) then return end
        if account.isFriend ~= false then return true end
    end
    if legacy then
        local known = Read(C_FriendList.IsFriend, guid)
        if known ~= false then return known end
    end
    local member = Read(IsInGuild)
    if member == false then return false end
    if member == true then return Read(IsGuildMember, guid) end
end

function API.Known(guard, request)
    -- 登录时立即核对关系，名单稳定后再按需更新一次。
    local early = GetTime() < guard.readyAt
    if Read(BNConnected) ~= true then return end
    local legacy = Read(C_FriendList and C_FriendList.IsLegacyFriendSystemEnabled)
    if type(legacy) ~= "boolean" or not C_BattleNet then return end
    if request.kind == "party" then
        return PartyFriend(C_BattleNet, legacy, request.guid)
    end
    if not guard.friends or (guard.earlyFriends and not early) then
        guard.friends = GuildFriends(C_BattleNet, legacy)
        guard.earlyFriends = early
    end
    if guard.friends then return guard.friends[request.key] == true end
end
