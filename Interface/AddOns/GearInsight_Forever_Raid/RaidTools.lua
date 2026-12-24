-- 无限「团本」页签：团队工具总控模块（R.Tools，12-22）
-- 用户 12-22：「这个进入海山后都放上」「这些都收到一个团队工具模块」「都收到GI插件 团队模块」
--   ① 统一收纳 GI 全部团本实战工具与浮条进「团本 → 工具」（/gi 工具 / /gi tools）：
--      · 团长实战浮条：术士诅咒监控（/gi 诅咒）· BOSS 一键切队浮条（/gi 切队）· 团长指挥 / 索尼娅攻略卡（/gi 索尼娅）
--      · 首领机制监控：海山老1 苍穹之怒 · 海山老2 真菌感染 · 深穴悲伤之井腐化之泪
--      · 全团状态浮条：全队灵魂石 · 团队缺 BUFF 条 · 坦克团队蓝量条（/gi 蓝量）
--   ② 进海加尔峰（instanceID 2981 / 副本名含海加尔/Hyjal）自动放上：
--      · 默认开启 ns.db.raidTools.hyjalAuto（可在面板一键开关）；
--      · 进海山自动弹出术士诅咒监控（R.CM.Show），以及已存有 BOSS 分组时的 BOSS 一键切队浮条（R.RB.UI.ToggleBossBar）；
--      · 离开团本后自动收起由本模块拉起的浮条（不打扰手动模拟状态）。
--   ⛔ 绝不建逐帧刷新、不注册战斗日志事件、绝不自动发聊天；UI 首次切到「工具」分段才构建；排在 CurseMon.lua 之后自己初始化。
local _, ns = ...; ns = _G.GearInsightForever or ns
local R = ns.Raid
if not (type(R) == "table" and R.API) then return end
if R.Tools then return end
local API = R.API
local L = function(a, b) return ns.L(a, b) end

local T = {}
R.Tools = T
T.HYJAL_ID = 2981

local fr, ui

function T.DB()
    local d = ns.db and ns.db.raidTools
    if type(d) ~= "table" then d = {}; if ns.db then ns.db.raidTools = d end end
    return d
end

function T.InHyjal()
    if not GetInstanceInfo then return false end
    local ok, nm, it, _, _, _, _, _, iid = pcall(GetInstanceInfo)
    if not ok then return false end
    if tonumber(iid) == T.HYJAL_ID then return true end
    if it == "raid" and type(nm) == "string" and (nm:find("海加尔", 1, true) or nm:find("海加爾", 1, true) or nm:lower():find("hyjal", 1, true)) then
        return true
    end
    return false
end

function T.InRaidInst()
    if not GetInstanceInfo then return false end
    local ok, _, it = pcall(GetInstanceInfo)
    return ok and it == "raid"
end

function T.HyjalAuto(which)
    local d = T.DB()
    if d.hyjalAuto == false then return false end
    if which == "cm" then return d.hyjalCM ~= false end
    if which == "bossbar" then return d.hyjalBossBar ~= false end
    return true
end

function T.SetHyjalAuto(which, v)
    local d = T.DB()
    local b = v and true or false
    if which == "cm" then d.hyjalCM = b
    elseif which == "bossbar" then d.hyjalBossBar = b
    else d.hyjalAuto = b end
    T.ApplyHyjal()
    T.RefreshUI()
end

local function hasSavedBossGroups()
    local bg = R.RB and R.RB.DB and R.RB.DB().bossGrps
    if type(bg) ~= "table" then return false end
    for _ in pairs(bg) do return true end
    return false
end

-- 进海山后统一自动放上勾选的工具；离本后自动收起本模块自动拉起的浮条
function T.ApplyHyjal()
    local hyjal = T.InHyjal()
    if hyjal and T.HyjalAuto() then
        if T.HyjalAuto("cm") and R.CM and R.CM.On and R.CM.On() and R.CM.Show then
            pcall(R.CM.Show)
        end
        if T.HyjalAuto("bossbar") and hasSavedBossGroups() and R.RB and R.RB.UI and R.RB.UI.ToggleBossBar then
            T._autoBossBar = true
            pcall(R.RB.UI.ToggleBossBar, true)
        end
        return true
    end
    if not hyjal and not T.InRaidInst() and T._autoBossBar then
        T._autoBossBar = nil
        local bar = R.RB and R.RB.UI and R.RB.UI.bossBar
        if bar and bar:IsShown() then pcall(bar.Hide, bar) end
    end
    return false
end

function T.ShowAllBars()
    if R.CM and R.CM.Show then pcall(R.CM.Show) end
    if R.RB and R.RB.UI and R.RB.UI.ToggleBossBar then pcall(R.RB.UI.ToggleBossBar, true) end
    local TM = ns.TankMana
    if TM and TM.DB and TM.Update then
        TM.DB().off = nil
        TM.manual = true
        pcall(TM.Update)
    end
    T.RefreshUI()
end

function T.HideAllBars()
    if R.CM and R.CM.Hide then pcall(R.CM.Hide) end
    local bar = R.RB and R.RB.UI and R.RB.UI.bossBar
    if bar and bar:IsShown() then pcall(bar.Hide, bar) end
    local TM = ns.TankMana
    if TM and TM.Update then
        TM.manual = false
        pcall(TM.Update)
    end
    T.RefreshUI()
end

-- ---------- 全部团队工具清单（3 组 × 9 项）----------
local function optDefTrue(tbl, key)
    if type(tbl) ~= "table" then return true end
    return tbl[key] ~= false
end

function T.Catalog()
    return {
        { kind = "head", text = L("团长实战浮条", "Raid Leader HUDs") },
        { id = "cm", name = L("术士诅咒监控", "Warlock Curse Monitor"), cmd = "/gi 诅咒",
          desc = L("元素 / 鲁莽 / 虚弱 / 语言 · 缺咒报警 + 一键指派与催补", "Elements / Reckless / Weakness / Tongues - alert & assign"),
          hyjalKey = "cm",
          avail = function() return R.CM ~= nil end,
          on = function() return R.CM ~= nil and R.CM.On() end,
          toggleOn = function()
              if not R.CM then return end
              local nv = not R.CM.On()
              R.CM.DB().on = nv
              if not nv then R.CM.Hide() else R.CM.Zone() end
          end,
          shown = function() local f = _G.GIFCurseMon; return f ~= nil and f:IsShown() and true or false end,
          toggleBar = function() if R.CM then R.CM.Toggle() end end,
          test = function() if R.CM then R.CM.Test() end end },

        { id = "bossbar", name = L("BOSS 一键切队浮条", "Boss Group Switch Bar"), cmd = "/gi 切队",
          desc = L("左键点 BOSS 名直接改 1~4 队 · 右键存当前分组", "L-click boss to swap G1-4 - R-click to save"),
          hyjalKey = "bossbar",
          avail = function() return R.RB ~= nil and R.RB.UI ~= nil end,
          on = function() return R.RB ~= nil and R.RB.On() end,
          shown = function() local f = R.RB and R.RB.UI and R.RB.UI.bossBar; return f ~= nil and f:IsShown() and true or false end,
          toggleBar = function() if R.RB and R.RB.UI and R.RB.UI.ToggleBossBar then R.RB.UI.ToggleBossBar() end end,
          extraLabel = L("编辑分组", "Edit"),
          extra = function() if R.Page and R.Page.Show then R.Page.Show("build") end end },

        { id = "cmd", name = L("团长指挥 / 索尼娅攻略卡", "Raid Command & Boss Cards"), cmd = "/gi 索尼娅",
          desc = L("首领战术卡 · 团长口令条 · 深穴尾王索尼娅机制速查", "Tactics cards - leader callouts - Sonya boss guide"),
          avail = function() return R.CMD ~= nil end,
          on = function() return R.CMD ~= nil and R.CMD.On() end,
          toggleOn = function()
              if not R.CMD then return end
              local d = R.CMD.DB(); d.on = not d.on
              pcall(R.CMD.Zone)
          end,
          extraLabel = L("索尼娅卡", "Sonya"),
          extra = function()
              local RC = R.CMD and R.CMD.Load and R.CMD.Load()
              if RC and RC.ShowBossTip then pcall(RC.ShowBossTip, "deeps_sonya", "deeps", true)
              elseif R.Page and R.Page.Show then R.Page.Show("cmd") end
          end,
          testLabel = L("指挥页", "Open"),
          test = function() if R.Page and R.Page.Show then R.Page.Show("cmd") end end },

        { kind = "head", text = L("海山与团本首领监控", "Hyjal & Raid Boss Monitors") },
        { id = "bw", name = L("海山老1 · 苍穹之怒监控", "Hyjal #1: Heaven's Wrath"),
          desc = L("点名大字倒计时 + 队友 10 码红框提醒（班达拉尔）", "Target countdown + 10yd raid frame warning"),
          avail = function() return R.BW ~= nil end,
          on = function() return R.BW ~= nil and optDefTrue(R.BW.DB(), "on") end,
          toggleOn = function()
              if not R.BW then return end
              local d = R.BW.DB(); d.on = not optDefTrue(d, "on")
              if R.OnSetting then pcall(R.OnSetting, "raid.bw") end
          end,
          test = function() if R.BW and R.BW.Test then pcall(R.BW.Test) end end },

        { id = "fm", name = L("海山老2 · 真菌感染标记", "Hyjal #2: Fungal Infection"),
          desc = L("中了自动标星星~月亮（不用红叉/方块）+ 音效提醒", "Auto-mark infected (no X/Square) + alert sound"),
          avail = function() return R.FM ~= nil end,
          on = function() return R.FM ~= nil and optDefTrue(R.FM.DB(), "on") end,
          toggleOn = function()
              if not R.FM then return end
              local d = R.FM.DB(); d.on = not optDefTrue(d, "on")
              if R.OnSetting then pcall(R.OnSetting, "raid.fm") end
          end,
          test = function() if R.FM and R.FM.Test then pcall(R.FM.Test) end end },

        { id = "wt", name = L("深穴 · 悲伤之井腐化之泪", "Well of Sorrow: Corrupted Tears"),
          desc = L("预测小怪刷新波次倒计时条，提前 5 秒醒目提醒", "Wave spawn countdown bar with 5s alert"),
          avail = function() return R.WT ~= nil end,
          on = function() return R.WT ~= nil and optDefTrue(R.WT.DB(), "on") end,
          toggleOn = function()
              if not R.WT then return end
              local d = R.WT.DB(); d.on = not optDefTrue(d, "on")
              if R.OnSetting then pcall(R.OnSetting, "raid.wt") end
          end,
          test = function() if R.WT and R.WT.Test then pcall(R.WT.Test) end end },

        { kind = "head", text = L("全团状态浮条（联动子模块）", "Raid Status HUDs (Linked Modules)") },
        { id = "ss", name = L("全队灵魂石监控", "Party/Raid Soulstones"),
          desc = L("盯全团灵魂石剩余时间，快到期 / 消耗立刻提醒", "Track soulstone timers and expiration alerts"),
          avail = function() return ns.SoulstoneParty ~= nil end,
          on = function() return ns.SoulstoneParty ~= nil and ns.SoulstoneParty.Mode() ~= "off" end,
          toggleOn = function()
              local P = ns.SoulstoneParty
              if not P then return end
              local d = P.DB()
              if d.mode == "off" then d.mode = nil else d.mode = "off" end
              if P.Update then pcall(P.Update, "set") end
          end },

        { id = "bc", name = L("团队缺 BUFF 提醒条", "Missing Raid Buffs Bar"),
          desc = L("进本自动扫描全团缺 BUFF，右键一键团队喊缺或密语", "Scan missing buffs in raids; right-click to remind"),
          avail = function() return ns.BuffCheck ~= nil end,
          on = function() return ns.BuffCheck ~= nil and ns.BuffCheck.On() end,
          toggleOn = function()
              local B = ns.BuffCheck
              if not B then return end
              local d = B.DB()
              d.off = (not d.off) or nil
              if B.Update then pcall(B.Update, "set") end
          end },

        { id = "tm", name = L("坦克团队蓝量条", "Tank Team Mana Bar"), cmd = "/gi 蓝量",
          desc = L("实时看有蓝职业总蓝量% / 治疗蓝量% / 喝水人数", "Live caster & healer mana% and drinkers count"),
          avail = function() return ns.TankMana ~= nil end,
          on = function() return ns.TankMana ~= nil and ns.TankMana.On() end,
          toggleOn = function()
              local TM = ns.TankMana
              if not TM then return end
              local d = TM.DB()
              d.off = (not d.off) or nil
              TM.manual = nil
              if TM.Update then pcall(TM.Update) end
          end,
          shown = function() local TM = ns.TankMana; return TM ~= nil and TM.win ~= nil and TM.win:IsShown() and true or false end,
          toggleBar = function() local TM = ns.TankMana; if TM and TM.Slash then pcall(TM.Slash, "") end end },
    }
end

-- ---------- 界面（「团本 → 工具」分段，650 × 432，首次点开才建）----------
local function mkBtn(parent, txt, w, h, fn)
    local b = ns.Button and ns.Button(parent, txt, w, h) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h)
    b:SetText(txt)
    if b.RegisterForClicks then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
    if fn then b:SetScript("OnClick", fn) end
    return b
end

local function buildUI(host)
    if ui then return ui end
    local f = CreateFrame("Frame", "GIFRaidToolsPage", host)
    f:SetSize(650, 432)
    f:SetPoint("TOPLEFT", 0, 0)

    -- 顶栏：进海山自动放上总开关 + 一键全开/全收浮条
    local top = CreateFrame("Frame", nil, f)
    top:SetPoint("TOPLEFT", 2, -2); top:SetSize(646, 32)
    top.bg = top:CreateTexture(nil, "BACKGROUND"); top.bg:SetAllPoints()
    if top.bg.SetColorTexture then top.bg:SetColorTexture(0.10, 0.13, 0.20, 0.78) end

    f.hyjalBtn = mkBtn(top, "", 288, 22, function() T.SetHyjalAuto(nil, not T.HyjalAuto()) end)
    f.hyjalBtn:SetPoint("LEFT", 6, 0)

    f.zoneTxt = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.zoneTxt:SetPoint("LEFT", f.hyjalBtn, "RIGHT", 10, 0)
    f.zoneTxt:SetWidth(150); f.zoneTxt:SetJustifyH("LEFT")

    f.hideAll = mkBtn(top, L("收起浮条", "Hide HUDs"), 76, 22, function() T.HideAllBars() end)
    f.hideAll:SetPoint("RIGHT", -6, 0)
    f.showAll = mkBtn(top, L("打开浮条", "Show HUDs"), 86, 22, function() T.ShowAllBars() end)
    f.showAll:SetPoint("RIGHT", f.hideAll, "LEFT", -6, 0)

    f.rows = {}
    local cat = T.Catalog()
    local y = -38
    for idx, item in ipairs(cat) do
        if item.kind == "head" then
            local hd = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            hd:SetPoint("TOPLEFT", 6, y - 3)
            hd:SetText("|cffffd200" .. item.text .. "|r")
            y = y - 20
        else
            local r = CreateFrame("Frame", nil, f)
            r:SetSize(646, 30)
            r:SetPoint("TOPLEFT", 2, y)
            r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
            if r.bg.SetColorTexture then r.bg:SetColorTexture(0.06, 0.07, 0.10, (idx % 2 == 0) and 0.62 or 0.44) end

            r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            r.name:SetPoint("TOPLEFT", 8, -3); r.name:SetWidth(290); r.name:SetJustifyH("LEFT")

            r.desc = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            r.desc:SetPoint("TOPLEFT", 8, -16); r.desc:SetWidth(355); r.desc:SetJustifyH("LEFT")
            if r.desc.SetWordWrap then r.desc:SetWordWrap(false) end

            local rx = -6
            if item.test then
                r.testBtn = mkBtn(r, item.testLabel or L("模拟", "Test"), 52, 20, function()
                    item.test()
                    T.RefreshUI()
                end)
                r.testBtn:SetPoint("RIGHT", rx, 0)
                rx = rx - 56
            end
            if item.extra then
                r.extBtn = mkBtn(r, item.extraLabel or L("打开", "Open"), 64, 20, function()
                    item.extra()
                    T.RefreshUI()
                end)
                r.extBtn:SetPoint("RIGHT", rx, 0)
                rx = rx - 68
            end
            if item.toggleBar then
                r.barBtn = mkBtn(r, L("显示", "Show"), 54, 20, function()
                    item.toggleBar()
                    T.RefreshUI()
                end)
                r.barBtn:SetPoint("RIGHT", rx, 0)
                rx = rx - 58
            end
            if item.hyjalKey then
                r.hjBtn = mkBtn(r, "", 74, 20, function()
                    T.SetHyjalAuto(item.hyjalKey, not T.HyjalAuto(item.hyjalKey))
                end)
                r.hjBtn:SetPoint("RIGHT", rx, 0)
                rx = rx - 78
            end
            if item.toggleOn then
                r.onBtn = mkBtn(r, "", 54, 20, function()
                    item.toggleOn()
                    T.RefreshUI()
                end)
                r.onBtn:SetPoint("RIGHT", rx, 0)
            end

            r.item = item
            f.rows[#f.rows + 1] = r
            y = y - 32
        end
    end

    f.foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.foot:SetPoint("BOTTOMLEFT", 6, 4)
    f.foot:SetWidth(638); f.foot:SetJustifyH("LEFT")
    f.foot:SetText(L("快捷命令：/gi 工具（本页）· /gi 诅咒（术士诅咒）· /gi 切队（BOSS分队）· /gi 蓝量（团队蓝量）· /gi 备战 · /gi 索尼娅",
        "Commands: /gi tools - /gi curse - /gi bossgrp - /gi mana - /gi prep - /gi sonya"))

    f:Hide()
    ui = f
    T.uiFrame = f
    return f
end

function T.RefreshUI()
    if not (ui and ui:IsShown()) then return end
    local ha = T.HyjalAuto()
    ui.hyjalBtn:SetText(ha and ("|cff33ff99" .. L("进海加尔峰自动放上工具：已开", "Auto-show in Hyjal: ON") .. "|r")
        or ("|cff999999" .. L("进海加尔峰自动放上工具：已关", "Auto-show in Hyjal: OFF") .. "|r"))
    ui.zoneTxt:SetText(T.InHyjal() and ("|cff33ff99" .. L("当前：海加尔峰", "Now: Hyjal Summit") .. "|r")
        or (T.InRaidInst() and ("|cff66ccff" .. L("当前：团本副本中", "Now: In Raid") .. "|r")
        or ("|cff888888" .. L("当前：非团本区域", "Now: Outside Raid") .. "|r")))

    for _, r in ipairs(ui.rows) do
        local it = r.item
        local av = it.avail()
        local cmdTag = it.cmd and ("  |cff66ccff" .. it.cmd .. "|r") or ""
        local stTag = not av and ("  |cff888888[" .. L("未加载子模块", "Module off") .. "]|r") or ""
        r.name:SetText("|cffffffff" .. it.name .. "|r" .. cmdTag .. stTag)
        r.desc:SetText(it.desc)
        if it.toggleOn and r.onBtn then
            if av then
                local on = it.on()
                r.onBtn:SetText(on and ("|cff33ff99" .. L("已开", "ON") .. "|r") or ("|cffff6060" .. L("已关", "OFF") .. "|r"))
                if r.onBtn.Enable then r.onBtn:Enable() end
            else
                r.onBtn:SetText("|cff888888--|r")
                if r.onBtn.Disable then r.onBtn:Disable() end
            end
        end
        if it.toggleBar and r.barBtn then
            local sh = av and it.shown and it.shown() or false
            r.barBtn:SetText(sh and ("|cffffd200" .. L("隐藏", "Hide") .. "|r") or L("显示", "Show"))
            if av then if r.barBtn.Enable then r.barBtn:Enable() end else if r.barBtn.Disable then r.barBtn:Disable() end end
        end
        if it.hyjalKey and r.hjBtn then
            local hOn = T.HyjalAuto(it.hyjalKey)
            r.hjBtn:SetText(hOn and ("|cff33ff99" .. L("海山自动", "Hyjal:ON") .. "|r") or ("|cff888888" .. L("海山手动", "Hyjal:OFF") .. "|r"))
        end
    end
end

T.UI = {}
function T.UI.Show(host)
    local f = buildUI(host)
    f:Show()
    T.RefreshUI()
end
function T.UI.Hide()
    if ui then ui:Hide() end
end

function T.Init()
    if T.inited then return end
    if not ns.db then
        if type(ns.modules) == "table" then table.insert(ns.modules, function() T.Init() end) end
        return
    end
    T.inited = true
    fr = CreateFrame("Frame")
    T.frame = fr
    API.regEvents(fr, { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" })
    fr:SetScript("OnEvent", function()
        pcall(T.ApplyHyjal)
        if ui and ui:IsShown() then pcall(T.RefreshUI) end
    end)
    pcall(T.ApplyHyjal)
end

T.Init()
