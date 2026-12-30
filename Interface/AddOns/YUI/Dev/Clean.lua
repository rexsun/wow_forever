local YUI = _G.YUI
YUI.Dev = YUI.Dev or {}
local Dev = YUI.Dev

local function Print(...)
    if YUI.Print then YUI:Print(...) else print(...) end
end
local function NewWeakRuntimeCache()
    return setmetatable({}, { __mode = "k" })
end

local function GetGlobalDB()
    if YUI.DB and YUI.DB.GetGlobal then
        local global = YUI.DB:GetGlobal(YUI.ProductId or "suite")
        if type(global) == "table" then
            return global
        end
    end
    return type(YUI.global) == "table" and YUI.global or nil
end

local function ClearWhisperManagerRuntime()
    local manager = YUI.WhisperManager
    if type(manager) ~= "table" then
        return false
    end

    manager.headerCache = NewWeakRuntimeCache()
    manager.messageCache = NewWeakRuntimeCache()
    manager.playerInfoCache = {}
    manager.pendingWhoNames = {}
    manager.pendingWhoLookup = {}
    manager.pendingWhoQueryLookup = {}
    manager.whoQueue = {}
    manager.whoQueued = {}
    manager.whoCooldown = {}
    manager.whoQueueTimer = nil
    manager.nextWhoQueryAt = nil
    manager.unfavoritedVisibleKeys = {}
    manager.currentPage = 1

    if type(manager.ClearCurrentSelection) == "function" then
        manager:ClearCurrentSelection()
    else
        manager.selectedKey = nil
        manager.selectedStore = nil
        manager.selectedToken = nil
        manager.selectionLocked = false
        manager.pendingUnreadDividerKey = nil
        manager.pendingUnreadDividerToken = nil
        manager.pendingUnreadDividerIndex = nil
    end

    if type(manager.HideCopyEditBox) == "function" then
        manager:HideCopyEditBox(true)
    end
    if type(manager.RefreshFrame) == "function" then
        manager:RefreshFrame()
    end

    return true
end

local function ClearLegacyWhisperProfileHistory()
    local aceDB = YUI.DB and YUI.DB.GetAceDB and YUI.DB:GetAceDB("whisper_manager")
    local profiles = aceDB and aceDB.profiles
    local cleared = 0

    if type(profiles) ~= "table" then
        return cleared
    end

    for _, profile in pairs(profiles) do
        local components = type(profile) == "table" and profile.Components or nil
        local config = type(components) == "table" and components.WhisperManager_Config or nil
        if type(config) == "table" and config.history ~= nil then
            config.history = nil
            cleared = cleared + 1
        end
    end

    return cleared
end

local function ClearLocaleOverride(global)
    local cleared = type(global) == "table" and global.localeOverride ~= nil
    local locale = YUI.Locale

    if type(locale) == "table" then
        if type(locale.GetOverride) == "function" and locale:GetOverride() ~= nil then
            cleared = true
        end
        if type(locale.GetPersistedOverride) == "function" and locale:GetPersistedOverride() ~= nil then
            cleared = true
        end

        if type(locale.ClearOverride) == "function" then
            locale:ClearOverride()
        else
            locale.overrideLocale = nil
            locale.pendingPersistedOverride = false
        end
    end

    if type(global) == "table" then
        global.localeOverride = nil
    end

    return cleared
end

local function CleanSpellAlertPreviewMaterials()
    local spellAlert = YUI.SpellAlert
    if type(spellAlert) == "table" and type(spellAlert.CleanPreviewMaterials) == "function" then
        return spellAlert:CleanPreviewMaterials()
    end
    return nil
end

local function ClearLootRollHistory()
    local lootRoll = YUI.IsForever and YUI.LootRoll
    if type(lootRoll) ~= "table" or type(lootRoll.ClearHistory) ~= "function" then return nil end
    local ok, cleared = pcall(lootRoll.ClearHistory, lootRoll)
    return ok and cleared == true
end

local function ClearDungeonLockoutHistory()
    if not YUI.IsForever then return nil end
    local bar = YUI.YBar
    local module = bar and bar.GetModule and bar:GetModule("DungeonLockout")
    if module and type(module.ClearHistory) == "function" then
        local ok, cleared = pcall(module.ClearHistory, module)
        return ok and cleared == true
    end

    local db = YUI.DB
    if not db or not db.GetGlobal then return nil end
    local ok, global = pcall(db.GetGlobal, db, "ybar")
    if not ok then return false end
    if type(global) ~= "table" or global.dungeonLockout == nil then return nil end
    global.dungeonLockout = nil
    return true
end

local function ClearRaidFeedback(global)
    if not YUI.IsForever or (YUI.ProductId or "suite") ~= "suite" then return end
    local context = YUI.YHUD and YUI.YHUD.RaidContext
    if context then
        local ok, cleared = pcall(context.ClearFeedbackHistory, context, global)
        return ok and cleared == true
    end
    if rawget(global, "yhudRaidCapture") ~= nil then
        rawset(global, "yhudRaidCapture", nil)
        return true
    end
end

local function ClearYBagsPersonalData(global)
    local cache = YUI.YBags and YUI.YBags.Cache
    if cache and type(cache.ClearPersonalData) == "function" then
        local ok, cleared = pcall(cache.ClearPersonalData, cache)
        return ok and cleared == true
    end

    local bags = global.YBags
    if type(bags) ~= "table" then return nil end
    bags.characters, bags.shared, bags.guilds = nil, nil, nil
    return true
end

local function ClearMerchantRestockPersonalData()
    local restock = YUI.Components and YUI.Components.MerchantRestock
    if not restock or type(restock.ClearPersonalData) ~= "function" then return nil end
    local ok, cleared = pcall(restock.ClearPersonalData, restock)
    return ok and cleared == true
end

local function ClearGroupFinderPersonalData(global)
    if not YUI.IsForever then return end

    -- Closing drops in-flight browse submissions and the live reference to the hidden list.
    local finder = YUI.GroupFinder
    local closed = true
    if finder and type(finder.Close) == "function" then closed = pcall(finder.Close, finder, true) end

    global.groupFinderBetaNoticeSeen = nil
    global.groupFinderHiddenLeaders = nil
    global.groupFinderFavorites = nil
    local db = YUI.DB and YUI.DB.GetAceDB and YUI.DB:GetAceDB(YUI.ProductId or "suite")
    local character, profile = db and db.char, db and db.profile
    if character then
        character.groupFinderBrowse = nil
        character.groupFinderPublisher = nil
    end
    if profile then
        profile.groupFinderWhisperTemplate = nil
        profile.groupFinderWhisperMaxLevelTemplate = nil
    end
    return closed
end

local function ClearConsumableItemPriorities()
    local bars = YUI.YActionBar and YUI.YActionBar.ItemBars
    if not bars or type(bars.ClearItemPriorities) ~= "function" then return nil end
    local ok, cleared = pcall(bars.ClearItemPriorities, bars)
    return ok and cleared == true
end

local function ClearYChatHistory()
    if YUI.IsRetail ~= true and YUI.IsForever ~= true then return nil end
    local ychat = YUI.YChat
    if type(ychat) == "table" and type(ychat.ClearAllHistory) == "function" then
        local ok, cleared = pcall(ychat.ClearAllHistory, ychat, true)
        if ok and cleared == true then return true end
    end

    local db = YUI.DB
    if type(db) ~= "table" or type(db.GetGlobal) ~= "function" then
        return false
    end
    local ok, ychatGlobal = pcall(db.GetGlobal, db, "ychat")
    if not ok or type(ychatGlobal) ~= "table" then return false end
    ychatGlobal.historyByCharacter = {}
    return true
end

local function ClearMailAssistantPersonalData()
    local assistant = YUI.MailAssistant
    if type(assistant) ~= "table" or type(assistant.ClearPersonalData) ~= "function" then
        return nil
    end
    local ok, cleared = pcall(assistant.ClearPersonalData, assistant, true)
    return ok and cleared == true
end

local function ClearMailAssistantLog(global)
    local assistant = YUI.MailAssistant
    if type(assistant) == "table" and type(assistant.ClearMailLog) == "function" then
        local ok, cleared = pcall(assistant.ClearMailLog, assistant)
        return ok and cleared == true
    end
    -- The component may be disabled or absent from this client's current load.
    global.MailAssistantLog = nil
    return true
end

function Dev:CleanSavedCharacterData()
    local global = GetGlobalDB()
    if type(global) ~= "table" then
        Print("清理失败：全局 DB 尚未就绪。")
        return false
    end

    global.installedChars = {}
    global.installedCharsByClient = {}
    global.Gold = {}
    global.ignoreYUISwitchPrompt = false
    global.ignoredForeverAddonConflicts = nil
    global.layoutShowAllClicked = nil
    global.layoutShowAllHintSeen = nil
    global.lastChangelogVersion = nil
    global.devCpuProfile = nil

    if type(global.WhisperManager) == "table" then
        global.WhisperManager.history = {}
    end

    local legacyProfiles = ClearLegacyWhisperProfileHistory()
    ClearWhisperManagerRuntime()
    local localeOverrideCleared = ClearLocaleOverride(global)

    if YUI.SetPersistedDevMode then
        YUI:SetPersistedDevMode(false)
    else
        YUI.IsDev = false
        global.devMode = false
    end
    if self.CPUProfiler and type(self.CPUProfiler.CancelRun) == "function" then
        self.CPUProfiler.enabled = false
        self.CPUProfiler:CancelRun(true)
    end
    if self.HideButtons then self:HideButtons() end

    Print("开发者角色数据已清理，Profile 绑定已保留；正在清理 YChat 全角色聊天记录、邮箱联系人和邮件记录。")
    if legacyProfiles > 0 then
        Print("已从 Profile 清理旧 WhisperManager 历史：", legacyProfiles)
    end
    if localeOverrideCleared then
        Print("Locale 覆盖已清理。")
    end
    CleanSpellAlertPreviewMaterials()
    local lootRollCleared = ClearLootRollHistory()
    if lootRollCleared == true then Print("掉落历史已清理。")
    elseif lootRollCleared == false then Print("掉落历史清理失败。") end
    local dungeonLockoutCleared = ClearDungeonLockoutHistory()
    if dungeonLockoutCleared == true then Print("爆本记录已清理。")
    elseif dungeonLockoutCleared == false then Print("爆本记录清理失败。") end
    local raidFeedbackCleared = ClearRaidFeedback(global)
    if raidFeedbackCleared == true then Print("副本反馈已清理。")
    elseif raidFeedbackCleared == false then Print("副本反馈清理失败。") end
    local bagsCleared = ClearYBagsPersonalData(global)
    if bagsCleared == true then Print("背包个人数据和库存缓存已清理。")
    elseif bagsCleared == false then Print("背包个人数据清理失败。") end
    local merchantRestockCleared = ClearMerchantRestockPersonalData()
    if merchantRestockCleared == true then Print("当前角色的商人补货清单已清理。")
    elseif merchantRestockCleared == false then Print("当前角色的商人补货清单清理失败。") end
    local groupFinderCleared = ClearGroupFinderPersonalData(global)
    if groupFinderCleared == false then Print("信标集合石个人数据清理失败。") end
    local itemPrioritiesCleared = ClearConsumableItemPriorities()
    if itemPrioritiesCleared == true then Print("当前动作条方案的消耗品优先级已恢复默认。")
    elseif itemPrioritiesCleared == false then Print("消耗品优先级清理失败。") end
    local ychatHistoryCleared = ClearYChatHistory()
    if ychatHistoryCleared == false then
        Print("YChat 全部角色聊天记录清理失败。")
    end
    local mailAssistantCleared = ClearMailAssistantPersonalData()
    if mailAssistantCleared == false then
        Print("邮箱助手个人数据清理失败。")
    end
    local mailLogCleared = ClearMailAssistantLog(global)
    if not mailLogCleared then Print("邮件记录清理失败。") end
    return lootRollCleared ~= false and dungeonLockoutCleared ~= false and bagsCleared ~= false and merchantRestockCleared ~= false
        and groupFinderCleared ~= false and itemPrioritiesCleared ~= false and ychatHistoryCleared ~= false
        and mailAssistantCleared ~= false and mailLogCleared and raidFeedbackCleared ~= false
end
