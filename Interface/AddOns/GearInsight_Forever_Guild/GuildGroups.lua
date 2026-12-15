-- HOLD：12-14 组团（网页）临时团 / 固定团入口（设计：docs/forever/group-recruit-web-addon-1214.md 第 3 节）
--   「公会 → 找团报名」面板右上角两个按钮「临时团」「固定团」→ 弹二维码 + 可复制网址
--   https://gearinsight.cn/wow/forever/groups?d=<D>&t=temp | &t=fixed
--   D = base64url(JSON{n, rg, gh, cls, lvl, fac?, t?, gn?})：和 GuildQRSync.lua / GuildMemReg.lua 的身份段同一个格式（只要身份段，不带装备 S 段）
--   超长逐步降级：全带 → 去 t → 去公会名（同 GuildMemReg）。
--   网页上开团 / 报名 / 审批；网页点「导入插件」复制 GIRP2 名单 → 「团本」页签粘贴导入（RaidAutoInv 自动邀请，已有，不改）。
-- 不在公会也能用（临时团全服可报）：D 段没有公会名照样给网址。
-- ⛔ 只带玩家自己；不联网、不自动发言、不上传别人的数据；设置 → 公会 里能关掉按钮（存 ns.db.ui.groupsOff）。
-- 12-15 用户「预计这里点了，是进入到一个页面，插件内，展示」：GuildRaidPages.lua（HOLD）在时按钮先开插件内页面（本会临时团 / 固定团），
--   二维码 + 网址降级成页面里的「去网页开团 / 报名 / 审批」按钮（仍调 GG.Show）；页面模块不在 / 设置里关了 = 原样直接弹码。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = ns.L

local GG = {}
ns.GuildGroups = GG

GG.BASE = "https://gearinsight.cn/wow/forever/groups?d="
GG.MODES = { temp = "&t=temp", fixed = "&t=fixed" }

local function try(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if r[1] then return unpack(r, 2) end
end
local function secret(v) return ns.Secret and ns.Secret(v) or false end

local function jstr(s)
    s = tostring(s or "")
    -- ⛔ 别用 %c（随 C 库 locale 变，会把汉字续字节当控制字符）—— 同 BindQR.lua / GuildQRSync.lua
    s = s:gsub('[%z\1-\31"\\]', function(ch)
        if ch == '"' then return '\\"' end
        if ch == "\\" then return "\\\\" end
        return string.format("\\u%04x", ch:byte())
    end)
    return '"' .. s .. '"'
end

-- ---------- 开关（设置 → 公会；默认开）----------
function GG.Enabled()
    local ui = ns.db and ns.db.ui
    return not (ui and ui.groupsOff)
end

function GG.SetEnabled(v)
    if not ns.db then return end
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.groupsOff = (not v) or nil
    GG.Sync()
end

-- ---------- 身份段（优先用 GuildQRSync / GuildMemReg 现成的；都不在时用本地同格式的一份）----------
local function guildName()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return nil end
    local ok, name = pcall(GetGuildInfo, "player")
    if not ok or type(name) ~= "string" or name == "" or secret(name) then return nil end
    return name
end

local function localIdentity(rec, withT, withGn)
    local _, cls = try(UnitClass, "player")
    if type(cls) ~= "string" or secret(cls) then cls = rec.cls or "" end
    local lvl = try(UnitLevel, "player")
    if not lvl or secret(lvl) then lvl = rec.lvl end
    local fac = tostring(rec.fac or ""):sub(1, 1):upper()
    local parts = {
        '"n":' .. jstr(rec.n), '"rg":' .. jstr(rec.rg or "cn"), '"gh":' .. jstr(rec.gh or ""), '"cls":' .. jstr(cls),
        '"lvl":' .. string.format("%d", tonumber(lvl) or 0),
    }
    if fac == "A" or fac == "H" then parts[#parts + 1] = '"fac":' .. jstr(fac) end
    if withT and time then parts[#parts + 1] = '"t":' .. string.format("%d", time()) end
    local gn = withGn and guildName() or nil
    if gn then parts[#parts + 1] = '"gn":' .. jstr(gn) end
    return "{" .. table.concat(parts, ",") .. "}"
end

function GG.Identity(rec, withT, withGn)
    local QS, MR = ns.GuildQRSync, ns.GuildMemReg
    local f = (QS and QS.Identity) or (MR and MR.Identity) or localIdentity
    local s = try(f, rec, withT, withGn)
    if type(s) ~= "string" then s = localIdentity(rec, withT, withGn) end
    return s
end

function GG.Record()
    local QS = ns.GuildQRSync
    local rec = QS and try(QS.Record)
    if not rec and ns.BindRecord then rec = try(ns.BindRecord) end
    if not rec or type(rec.n) ~= "string" or rec.n == "" or secret(rec.n) then return nil end
    return rec
end

GG.STEPS = {
    { t = true, gn = true },
    { t = false, gn = true },
    { t = false, gn = false },
}

function GG.Build(rec, mode, cap)
    local tail = GG.MODES[mode] or GG.MODES.temp
    for i, st in ipairs(GG.STEPS) do
        local url = GG.BASE .. ns.B64url(GG.Identity(rec, st.t, st.gn)) .. tail
        if #url <= cap then return url, i end
    end
    return nil
end

-- 返回 网址, 纠错级别；出错返回 nil, 原因
function GG.URL(mode)
    local rec = GG.Record()
    if not rec then return nil, "noname" end
    local QR = ns.QR
    if not (QR and QR.ByteCapacity and ns.B64url) then return nil, "noqr" end
    local url = GG.Build(rec, mode, QR.ByteCapacity(QR.MAX_VERSION, "L"))
    if not url then return nil, "toolong" end
    return url, (#url <= QR.ByteCapacity(QR.MAX_VERSION, "M")) and "M" or "L"
end

local function modeName(mode)
    if mode == "fixed" then return L("固定团", "Static team") end
    return L("临时团", "Pickup group")
end

GG.LINE1 = function() return L("手机微信扫码或复制网址到浏览器，在网页上开团/报名/审批",
    "Scan with your phone (WeChat) or open the link in a browser to create / join / approve groups on the website") end
GG.LINE2 = function() return L("网页上点『导入插件』复制名单 → 团本 页签粘贴导入 → 开打前后自动邀请",
    "On the website click \"Import to addon\" to copy the roster -> paste it on the Raid tab -> auto-invites before and during the raid") end

-- 复制框挪到二维码窗口下面（两个窗口都在屏幕中间会叠住）；复制框关掉时放回原位，不影响别的模块用它
local function placeBoxUnderQR()
    local qf = _G.GearInsightForeverQR
    local box = _G.GearInsightForeverCopy
    if not (qf and box and qf.IsShown and qf:IsShown() and box.ClearAllPoints) then return end
    box:ClearAllPoints()
    box:SetPoint("TOP", qf, "BOTTOM", 0, -6)
    if not GG.boxHooked and box.HookScript then
        GG.boxHooked = true
        box:HookScript("OnHide", function(self)
            if not GG.boxMoved then return end
            GG.boxMoved = nil
            self:ClearAllPoints(); self:SetPoint("CENTER", 0, 80)
        end)
    end
    GG.boxMoved = true
end

function GG.Show(mode)
    mode = (mode == "fixed") and "fixed" or "temp"
    local url, ecl = GG.URL(mode)
    if not url then
        if ecl == "noname" then
            ns.Print(L("读不到角色名，进游戏后再试", "Can't read your character name yet, try again in game"))
        else
            ns.Print(L("生成组团二维码出错：", "Couldn't build the group QR code: ") .. tostring(ecl))
        end
        return nil
    end
    local name = modeName(mode)
    if ns.ShowQR then
        ns.ShowQR(name .. L("（网页组团）", " (on the website)"), GG.LINE1(), url, ecl)
    end
    if ns.ShowBox then
        ns.ShowBox(name .. L(" · 网址", " - link"),
            GG.LINE1() .. "\n" .. GG.LINE2() .. "\n" .. L("网址已选中，Ctrl+C 复制", "The link is selected - press Ctrl+C to copy"), url)
        placeBoxUnderQR()
    elseif not ns.ShowQR then
        ns.Print(url)
    end
    return url
end

-- ---------- 按钮：挂在「找团报名」面板右上角、「会员登记」左边（GuildRaid.lua build 里调 GG.Attach）----------
local BW, GAP = 56, 4

function GG.Layout()
    local d, bt, bf = GG.host, GG.btnTemp, GG.btnFixed
    if not (d and bt and bf) then return end
    local mr = ns.GuildMemReg and ns.GuildMemReg.btn
    local right = -40   -- 关闭按钮左边
    if mr and mr.IsShown and mr:IsShown() then right = right - ((ns.GuildMemReg.BW) or 84) - GAP end
    bf:ClearAllPoints(); bf:SetPoint("TOPRIGHT", right, -11)
    bt:ClearAllPoints(); bt:SetPoint("TOPRIGHT", right - BW - GAP, -11)
    -- 标题别压到按钮下面：按钮显示时标题右边界收到「临时团」左边（英文标题长，放不下就截断）
    local t = rawget(d, "title")
    if t and t.ClearAllPoints then
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", 14, -14)
        if bt:IsShown() then t:SetPoint("RIGHT", bt, "LEFT", -4, 0) else t:SetPoint("RIGHT", -40, 0) end
        if t.SetWordWrap then t:SetWordWrap(false) end
    end
end

function GG.Sync()
    local bt, bf = GG.btnTemp, GG.btnFixed
    if not (bt and bf) then return end
    if GG.Enabled() then bt:Show(); bf:Show() else bt:Hide(); bf:Hide() end
    GG.Layout()
end

local function tip(b, mode)
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local pg = ns.GuildRaidPages and ns.GuildRaidPages.Enabled()
        GameTooltip:SetText(modeName(mode) .. (pg and "" or L("（在网页上组团）", " (on the website)")))
        if pg then
            GameTooltip:AddLine(mode == "fixed" and L("点开在插件里看本会的固定团：团名、团长、开组时间、成员、挂靠本会 / 要求入会。", "Opens a page with your guild's static teams: name, leader, schedule, members, mode.")
                or L("点开在插件里看本会和全服的临时团：开团时间、副本、团长、人数空位、你报没报。", "Opens a page with pickup groups: time, instance, leader, open spots and whether you signed up."), 0.4, 1, 0.4, true)
            GameTooltip:AddLine(L("页面里「去网页」按钮 = 原来的二维码 + 网址", "The \"Open website\" button on that page shows the QR code + link as before"), 0.8, 0.8, 0.8, true)
        end
        if mode == "fixed" then
            GameTooltip:AddLine(L("每周固定 CD 的长期队伍：在网页上看本会的固定团、申请入团；团长 / 会长在网页上审批、填人、改格子。",
                "Weekly static teams: browse your guild's teams and apply on the website; leaders approve, fill and edit slots there."), 1, 1, 1, true)
        else
            GameTooltip:AddLine(L("打一次的临时团（团本、五人本、精英、世界首领、PVP）：公会内和全服都能报，不在公会也能用。",
                "One-off groups (raids, dungeons, elites, world bosses, PvP): open to your guild and the whole realm, no guild needed."), 1, 1, 1, true)
        end
        GameTooltip:AddLine(GG.LINE1(), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(GG.LINE2(), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(L("网址只带你自己的角色（名字 / 职业 / 等级 / 公会名），插件不联网、不替你说话",
            "The link only carries your own character (name / class / level / guild); the addon doesn't go online or talk for you"), 0.6, 0.6, 0.6, true)
        GameTooltip:AddLine(L("可在 设置 → 公会 里关掉这两个按钮", "You can hide these buttons in Settings > Guild"), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function GG.Attach(d)
    if not d or GG.btnTemp or not ns.Button then return end
    GG.host = d
    -- 12-15 先开插件内页面（GuildRaidPages），没有页面模块 / 设置关了才直接弹码
    local function go(mode)
        local RP = ns.GuildRaidPages
        if RP and RP.Click then return RP.Click(mode) end
        return GG.Show(mode)
    end
    GG.btnTemp = ns.Button(d, L("临时团", "Pickup"), BW, 22, function() go("temp") end)
    GG.btnFixed = ns.Button(d, L("固定团", "Static"), BW, 22, function() go("fixed") end)
    tip(GG.btnTemp, "temp"); tip(GG.btnFixed, "fixed")
    -- 「会员登记」按钮显隐（开关 / 进出公会）会让位置变，跟着重排
    local mr = ns.GuildMemReg and ns.GuildMemReg.btn
    if mr and mr.HookScript then
        mr:HookScript("OnShow", GG.Layout)
        mr:HookScript("OnHide", GG.Layout)
    end
    d:HookScript("OnShow", GG.Sync)
    GG.Sync()
end

-- ---------- 设置 → 公会：加一项开关（同 GuildMemReg.lua 的插项写法）----------
local g = ns.SettingsGroup and ns.SettingsGroup("guild")
if g and g.items and not GG.itemsAdded then
    GG.itemsAdded = true
    local it = { type = "check", id = "guild.groups", keys = "临时团 固定团 组团 网页 group static pickup",
        text = function() return L("找团报名页显示「临时团 / 固定团」按钮（在网页上组团）",
            "Show the \"Pickup / Static\" buttons on the raid signup page (form groups on the website)") end,
        get = function() return GG.Enabled() end, set = function(v) GG.SetEnabled(v) end }
    it.group = g
    g.items[#g.items + 1] = it
    if ns._SettingsItems then ns._SettingsItems[it.id] = it end
end
