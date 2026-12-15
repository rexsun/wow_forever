-- HOLD：副本组队显示团本的设置项（12-12 用户「插件增加几个团本组人功能」；和 GearInsight_Forever_GroupUI/LfgRaids.lua 一起解除 HOLD）
--   组队抽屉齿轮「组队设置」/ 设置页「全部设置」→「副本组队显示团本」，默认开。存 ns.db.lfgRaids（nil = 开，false = 关）
--   放主插件：没打开过副本组队（_GroupUI 没加载）时设置项也要看得到；单独一个 HOLD 文件 = 发行包登录内存一点不涨（内核预算已满）
local _, ns = ...
local L = ns.L
if not ns.RegisterSettings then return end
ns.RegisterSettings({ key = "lfgraid", order = 95.5, drawer = "group",
    title = function() return L("副本组队 · 团本", "Group finder - raids") end, short = function() return L("团本", "Raids") end,
    items = {
        { type = "check", id = "lfgraid.on",
          text = function() return L("副本组队显示团本（海加尔峰 / 深穴 / 奥妮克希亚的巢穴：求组能按团本筛选，组队能选团本喊人）",
              "Show raids in the group finder (Mount Hyjal / Barrow Deeps / Onyxia: filter LFG posts and recruit for raids)") end,
          get = function() return not (ns.db and ns.db.lfgRaids == false) end,
          set = function(v)
              if not ns.db then return end
              if v then ns.db.lfgRaids = nil else ns.db.lfgRaids = false end
              if ns.LfgRaidsChanged then pcall(ns.LfgRaidsChanged) end
          end },
    } })
