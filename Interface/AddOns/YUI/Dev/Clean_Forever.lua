local ADDON_NAME = ...
local YUI = _G.YUI
if not (YUI and YUI.IsForever and YUI.Dev) then return end
local previousSlashHandler = YUI.HandleSlashCommand
local cleanSavedCharacterData = YUI.Dev.CleanSavedCharacterData

local function Print(message)
    if YUI.Print then YUI:Print(message) else print(message) end
end

local function ClearTradeHistory()
    local history = YUI.TradeHistory
    if history then
        if type(history.ClearRecords) ~= "function" then return false end
        local ok, cleared = pcall(history.ClearRecords, history)
        return ok and cleared == true
    end

    -- Only clear saved data directly when the owning runtime is absent.
    local product = YUI.ProductId or "suite"
    if YUI.GetAddonProductId then product = YUI:GetAddonProductId(ADDON_NAME, product) end
    if product ~= "suite" and product ~= "toolbox" then return end
    local db = YUI.DB
    if not (db and db.GetGlobal) then return end
    local ok, global = pcall(db.GetGlobal, db, product)
    if not ok then return false end
    if type(global) == "table" and global.TradeHistory ~= nil then
        global.TradeHistory = nil
        return true
    end
end

if cleanSavedCharacterData then
    function YUI.Dev:CleanSavedCharacterData()
        local cleaned = cleanSavedCharacterData(self)
        local tradeHistoryCleared = ClearTradeHistory()
        if tradeHistoryCleared == true then
            Print("交易记录已清理。")
        elseif tradeHistoryCleared == false then
            Print("交易记录清理失败。")
        end
        return cleaned and tradeHistoryCleared ~= false
    end
end

function YUI:HandleSlashCommand(message)
    local text = tostring(message or ""):match("^%s*(.-)%s*$")
    local command, args = text:match("^(%S+)%s*(.*)$")
    if command and command:lower() == "dev" then
        if self.Dev.HandleBagSortSlash and self.Dev:HandleBagSortSlash(args) then return true end
        args = args:lower()
        if args == "" or args == "help" then
            Print("/yui dev bagsort | changelog | addons | effects | skins | skins56 | tradehistory | clean")
            local preview = self.Dev.RoundedPreview
            if preview and preview.usage then Print(preview.usage) end
            return true
        end
        if self.Dev.HandleNoticePreview and self.Dev:HandleNoticePreview(args) then return true end
        if self.Dev.HandleEffectPreview and self.Dev:HandleEffectPreview(args) then return true end
        if self.Dev.HandleSkinPreview and self.Dev:HandleSkinPreview(args) then return true end
        if self.Dev.HandleRoundedPreview and self.Dev:HandleRoundedPreview(args) then return true end
        if args == "tradehistory" then
            local history = YUI.TradeHistory
            if history and history.FillDemoRecords then history:FillDemoRecords()
            else Print("交易记录测试数据不可用。") end
            return true
        end
        if args == "clean" then
            self.Dev:CleanSavedCharacterData()
            return true
        end
    end
    if previousSlashHandler then return previousSlashHandler(self, message) end
    return false
end
