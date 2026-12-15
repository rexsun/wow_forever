-- HOLD：12-14 公会「会员登记」（用户拍板：只放按钮，不在入会时自动弹；微信号必填；不审批；插件永不自动发言）
--   「公会 → 找团报名」面板右上角「会员登记」按钮 → 弹二维码，微信扫一扫 → 网页落地页 → GearInsight 小程序登记页（pkgRoster/memreg）
--   角色 / 职业 / 公会自动带出，玩家只填微信号（必填）+ 手机号（选填），一键提交 → 会长 / 官员在花名册里看得到他的微信号。
-- 码的内容（网站 services/dashboard/wow_guild_memreg.py 文件头有完整说明）：
--   https://gearinsight.cn/wow/fv/bind?d=<D>&m=1
--   D = base64url(JSON{n, rg, gh, cls, lvl, fac?, t?, gn?})  —— 和 GuildQRSync.lua 的身份段同一个格式（gn = 游戏内公会名明文）
--   m=1 = 会员登记标记（不进 D）；超长逐步降级：全带 → 去 t → 去公会名（服务端再按游戏名单认公会）
-- 「已登记 ✓」不做：插件拿不到网站数据（更新器不下发个人登记状态），显示了也是猜的。
-- ⛔ 只带玩家自己；不联网、不自动发言；设置 → 公会 里能关掉按钮（存 ns.db.ui.memregOff）。
-- 12-15 用户：按钮改名「团长招人登记」（功能不变：登记微信号让团长 / 会长 / 官员招人时联系到你）；GuildRaidPages.lua（HOLD）在时
--   点按钮先开插件内页面（说明 + 我登没登记 + 官员看登记率，数据 GuildInsightSync.fvgroups.memreg），页面里「扫码登记」= 原来的弹码 MR.Show。
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = ns.L

local MR = {}
ns.GuildMemReg = MR

MR.BASE = "https://gearinsight.cn/wow/fv/bind?d="
MR.BW = 96   -- 按钮宽（12-15「团长招人登记」6 个字；GuildGroups.Layout 按它让位）
MR.FLAG = "&m=1"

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
function MR.Enabled()
    local ui = ns.db and ns.db.ui
    return not (ui and ui.memregOff)
end

function MR.SetEnabled(v)
    if not ns.db then return end
    ns.db.ui = ns.db.ui or {}
    ns.db.ui.memregOff = (not v) or nil
    MR.Sync()
end

-- ---------- 码 ----------
local function guildName()
    if not (IsInGuild and IsInGuild()) or not GetGuildInfo then return nil end
    local ok, name = pcall(GetGuildInfo, "player")
    if not ok or type(name) ~= "string" or name == "" or secret(name) then return nil end
    return name
end
MR.GuildName = guildName

function MR.Record()
    local QS = ns.GuildQRSync
    local rec = QS and try(QS.Record)
    if not rec and ns.BindRecord then rec = try(ns.BindRecord) end
    return rec
end

function MR.Identity(rec, withT, withGn)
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

MR.STEPS = {
    { t = true, gn = true },
    { t = false, gn = true },
    { t = false, gn = false },
}

function MR.Build(rec, cap)
    for i, st in ipairs(MR.STEPS) do
        local url = MR.BASE .. ns.B64url(MR.Identity(rec, st.t, st.gn)) .. MR.FLAG
        if #url <= cap then return url, i end
    end
    return nil
end

-- 返回 网址, 纠错级别；出错返回 nil, 原因
function MR.URL()
    if not (IsInGuild and IsInGuild()) then return nil, "noguild" end
    local rec = MR.Record()
    if not rec or type(rec.n) ~= "string" or rec.n == "" or secret(rec.n) then return nil, "noname" end
    local QR = ns.QR
    if not (QR and QR.ByteCapacity and ns.B64url) then return nil, "noqr" end
    local url = MR.Build(rec, QR.ByteCapacity(QR.MAX_VERSION, "L"))
    if not url then return nil, "toolong" end
    return url, (#url <= QR.ByteCapacity(QR.MAX_VERSION, "M")) and "M" or "L"
end

function MR.Show()
    local url, ecl = MR.URL()
    if not url then
        if ecl == "noguild" then
            ns.Print(L("你还没加入公会：进了公会再点「团长招人登记」。", "You're not in a guild yet - join one, then click \"Recruit sign-up\"."))
        elseif ecl == "noname" then
            ns.Print(L("读不到角色名，进游戏后再试", "Can't read your character name yet, try again in game"))
        else
            ns.Print(L("生成登记二维码出错：", "Couldn't build the registration QR code: ") .. tostring(ecl))
        end
        return nil
    end
    if ns.ShowQR then
        ns.ShowQR(L("团长招人登记", "Raid-leader recruiting sign-up"),
            L("微信扫一扫，打开 GearInsight 小程序\n角色和公会自动带出，填上微信号一键提交，会长和官员就能联系到你",
                "Scan with WeChat to open the GearInsight mini program\nyour character and guild are filled in - enter your WeChat ID and submit so officers can reach you"),
            url, ecl)
    end
    return url
end

-- ---------- 按钮：挂在「找团报名」面板右上角（GuildRaid.lua build 里调 MR.Attach）----------
function MR.Sync()
    local b = MR.btn
    if not b then return end
    if MR.Enabled() and IsInGuild and IsInGuild() then b:Show() else b:Hide() end
end

function MR.Attach(d)
    if not d or MR.btn or not ns.Button then return end
    local b = ns.Button(d, L("团长招人登记", "Recruit sign-up"), MR.BW, 22, function()
        local RP = ns.GuildRaidPages
        if RP and RP.Click then return RP.Click("memreg") end
        return MR.Show()
    end)
    b:SetPoint("TOPRIGHT", -40, -11)
    b:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("团长招人登记", "Raid-leader recruiting sign-up"))
        GameTooltip:AddLine(L("弹出二维码，微信扫一扫打开 GearInsight 小程序：角色、公会自动带出，填上微信号一键提交，会长和官员就能在花名册里联系到你。不用审核；微信号只有会长和官员能看，随时可以改或隐藏。",
            "Shows a QR code. Scan it with WeChat to open the GearInsight mini program - your character and guild are filled in; enter your WeChat ID and submit so the guild leader and officers can reach you. No approval; only officers see it and you can change or hide it any time."),
            1, 1, 1, true)
        GameTooltip:AddLine(L("可在 设置 → 公会 里关掉这个按钮", "You can hide this button in Settings > Guild"), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    MR.btn = b
    d:HookScript("OnShow", MR.Sync)
    MR.Sync()
end

-- ---------- 设置 → 公会：加一项开关（同 EpicBrag.lua 往 guild 组里插项的做法）----------
local g = ns.SettingsGroup and ns.SettingsGroup("guild")
if g and g.items and not MR.itemsAdded then
    MR.itemsAdded = true
    local it = { type = "check", id = "guild.memreg", keys = "团长招人登记 会员登记 微信号 招人 member registration recruit",
        text = function() return L("「找团报名」页右上角显示「团长招人登记」按钮（扫码登记微信号，团长招人时能联系到你）",
            "Show the \"Recruit sign-up\" button on the raid signup page (scan to leave your WeChat ID for raid leaders)") end,
        get = function() return MR.Enabled() end, set = function(v) MR.SetEnabled(v) end }
    it.group = g
    g.items[#g.items + 1] = it
    if ns._SettingsItems then ns._SettingsItems[it.id] = it end
end
