-- 12-15 用户截图小队里别人插件发的「爆本监控信息：1: [14:30] 2: 可用」→「这个功能也整合到我的插件」：_Lockout 子插件的开关 + 登录触发
--   （HOLD，和 _Lockout 一起解除；HOLD = 这个文件不进包 = 什么都不做）
--   ⛔ 内核卡上限 → 照 DispelHook.lua 挂在登录就加载的组队信标里；开关默认开（要一直记进本时间才有意义）：开着 = 登录 LoadAddOn，关掉 = 不加载（登录 0 增量）
--   开关登记在这里（设置 → 通用「界面」组，可搜「爆本」），子插件没加载也能打开；其余子项由 _Lockout 加载后追加
--   /gi 爆本 | /gi lockout：包一层 Core.lua 的 /gi 处理函数（同 AutoBuffSet.lua，不碰 ns.ExtraSlash 表），只截这两个词，其余原样交回
--   网易DD 包并进主文件夹时这里先跑、_Lockout 的文件后跑：ns.db 还没有 → 等 PLAYER_LOGIN 再加载（那时代码已经在了）
--   ⛔ 排在 DispelHook.lua 后面（信标最后一个文件）
local _, ns = ...; ns = _G.GearInsightForever or ns
local function L(cn, en) return ns.L and ns.L(cn, en) or cn end
local function on() local d = ns.db and ns.db.lockout; return d == nil or d.on ~= false end
local function load()
    if not ns.Lockout then
        ns.Lockout = false
        pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_Lockout")
    end
    return ns.Lockout
end
if ns.AddSettingItem then
    for _, it in ipairs({
        { type = "head", id = "lockout.head", text = function() return L("爆本监控", "Instance cap tracker") end },
        { type = "check", id = "lockout.on", keys = "爆本 爆本监控 副本次数 进本次数 每小时 副本上限 名额 重置副本 lockout instance cap limit reset",
          text = function() return L("启用爆本监控：记录本账号每次进新副本的时间（账号内角色共用），面板里看每个名额什么时候恢复",
              "Instance cap tracker: logs when this account enters a new instance (shared by your characters) and shows when each slot frees up") end,
          get = on,
          set = function(v)
              if not ns.db then return end
              ns.db.lockout = ns.db.lockout or {}
              if v then
                  ns.db.lockout.on = nil
                  local Lk = load()
                  if Lk then Lk.Enable() else ns.Print(L("没找到爆本监控子插件 GearInsight_Forever_Lockout（插件列表里要勾上，新装的要完全重启游戏）", "GearInsight_Forever_Lockout is missing or disabled")) end
              else
                  ns.db.lockout.on = false
                  if ns.Lockout then ns.Lockout.Disable() end
              end
          end },
    }) do ns.AddSettingItem("ui", it) end
end
local orig = SlashCmdList and SlashCmdList.GEARINSIGHTFOREVER
if orig then
    SlashCmdList.GEARINSIGHTFOREVER = function(msg, ...)
        local m = (msg or ""):gsub("[A-Z]", function(ch) return string.char(ch:byte() + 32) end)
        local w, rest = m:match("^%s*(%S+)%s*(.-)%s*$")
        if w == "爆本" or w == "lockout" then
            local Lk = load()
            if Lk then return Lk.Slash(rest or "") end
            ns.Print(L("没找到爆本监控子插件 GearInsight_Forever_Lockout", "GearInsight_Forever_Lockout is missing"))
            return
        end
        return orig(msg, ...)
    end
end
if ns.db then
    if on() then load() end
else
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); if on() then load() end end)
end
