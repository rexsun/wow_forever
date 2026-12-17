-- HOLD：BiS 页「属性对比」的设置项（12-16 共建看板 GI-478；和 GearInsight_Forever_Bis/BisStat.lua 一起解除 HOLD）
--   设置 → 推荐装备（「bis」组，排在「悬停显示详细说明」后面）→「BiS 页属性对比」，默认开。存 ns.db.ui.bisStatOff（nil = 开，true = 关；老存档没这个键 = 开）
--   放主插件：没打开过 60 级 BiS 页（_Bis 没加载）时设置项也要看得到；单独一个 HOLD 文件 = 发行包登录内存一点不涨
local _, ns = ...
local L = ns.L
if not ns.AddSettingItem then return end
ns.AddSettingItem("bis", { type = "check", id = "bis.statCmp", keys = "BiS 属性 对比 防御 当前 推荐 差值 stat compare",
    text = function() return L("BiS 页属性对比（当前 / 推荐 / 差值，面板在窗口右边）", "BiS page stat comparison (current / pick / difference, panel on the right)") end,
    get = function() return not (ns.db and ns.db.ui and ns.db.ui.bisStatOff) end,
    set = function(v)
        if not ns.db then return end
        ns.db.ui = ns.db.ui or {}
        if v then ns.db.ui.bisStatOff = nil else ns.db.ui.bisStatOff = true end
        if ns.RefreshGearPage then pcall(ns.RefreshGearPage) end
    end }, 3)
