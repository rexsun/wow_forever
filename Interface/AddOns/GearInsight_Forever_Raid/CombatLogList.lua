-- 团本页签 →「战斗日志」段下半：本机可上传的团本战斗日志（12-10，HOLD）
--   游戏里读不到硬盘：GearInsight 更新器扫日志、按副本时段切场，写 CombatLogIndex.lua（GI_CombatLogIndex，v = 1）；/reload 后这里才看得到新的
--   只读、只显示：⛔ 不上传、不联网、不发言（上传在更新器「战斗日志」页勾选）；设置「团本页签显示战斗日志列表」（raidCLog.list，默认开）关掉 = 整块不出
local _, ns = ...; ns = _G.GearInsightForever or ns
local L = function(a, b) return ns.L(a, b) end
local R = ns.Raid
local X = {}
R.CLI = X
local N = 8

function X.On() local d = ns.db and ns.db.raidCLog; return not (type(d) == "table" and d.list == false) end
-- 读索引：不是表 / v ~= 1 → nil；场次只留是表的，按开始时间新→旧
function X.Get()
    local g = rawget(_G, "GI_CombatLogIndex")
    if type(g) ~= "table" or g.v ~= 1 then return nil end
    local out = {}
    if type(g.sessions) == "table" then for _, s in ipairs(g.sessions) do if type(s) == "table" then out[#out + 1] = s end end end
    table.sort(out, function(a, b) return (tonumber(a.t0) or 0) > (tonumber(b.t0) or 0) end)
    local pend = 0
    for _, s in ipairs(out) do if tonumber(s.uploaded) ~= 1 then pend = pend + 1 end end
    return out, tonumber(g.total) or #out, tonumber(g.pending) or pend, tonumber(g.scanned)
end
local function bosses(s) return type(s.bosses) == "table" and s.bosses or {} end
local function str(v) return (type(v) == "string" or type(v) == "number") and tostring(v) or "" end
-- 一行：bj · zn · BOSS 进度 · 分钟 · MB + 角标
function X.Line(s)
    local p, bs = {}, bosses(s)
    for i, b in ipairs(bs) do
        if i > 3 then p[#p + 1] = string.format(L("等%d个", "+%d"), #bs - 3); break end
        if type(b) == "table" then p[#p + 1] = str(b.n ~= nil and b.n or b.id) .. " " .. (tonumber(b.kills) or 0) .. "/" .. (tonumber(b.pulls) or 0) end
    end
    local t = { str(s.bj), str(s.zn ~= nil and s.zn or s.zone), #p > 0 and table.concat(p, "、") or L("没打首领", "no bosses") }
    if tonumber(s.min) then t[#t + 1] = tonumber(s.min) .. L("分钟", " min") end
    if tonumber(s.mb) then t[#t + 1] = string.format("%.1f MB", tonumber(s.mb)) end
    local line = table.concat(t, " · ")
    if s.src == "import" then line = line .. L(" |cff66ccff[导入]|r", " |cff66ccff[imported]|r") end
    if (tonumber(s.nsrc) or 1) > 1 then line = line .. string.format(L(" |cff66ccff[%d份]|r", " |cff66ccff[%d files]|r"), tonumber(s.nsrc)) end
    if tonumber(s.uploaded) == 1 then line = line .. L(" |cff33ff99已传|r", " |cff33ff99uploaded|r") end
    if tonumber(s.adv) == 0 then line = "|cff808080" .. line:gsub("|r", "|r|cff808080") .. L("  当时没开高级战斗日志，分析受限|r", "  (no Advanced Combat Logging: limited analysis)|r") end
    return line
end

local function tip(self)
    local s = rawget(self, "s")
    if type(s) ~= "table" or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(str(s.bj) .. "  " .. str(s.zn ~= nil and s.zn or s.zone), 1, 0.82, 0)
    for _, b in ipairs(bosses(s)) do
        if type(b) == "table" then GameTooltip:AddDoubleLine(str(b.n ~= nil and b.n or b.id), string.format(L("%d 把 · 击杀 %d", "%d pulls · %d kills"), tonumber(b.pulls) or 0, tonumber(b.kills) or 0), 1, 1, 1, 1, 1, 1) end
    end
    if s.file ~= nil then GameTooltip:AddLine(L("文件：", "File: ") .. str(s.file), 0.7, 0.7, 0.7, true) end
    if s.src == "import" then GameTooltip:AddLine(L("别人发给你的日志", "Log someone sent you"), 0.4, 0.8, 1) end
    if (tonumber(s.nsrc) or 1) > 1 then GameTooltip:AddLine(string.format(L("已合并 %d 份来源", "Merged from %d sources"), tonumber(s.nsrc)), 0.4, 0.8, 1) end
    if tonumber(s.adv) == 0 then GameTooltip:AddLine(L("当时没开高级战斗日志，分析受限", "Advanced Combat Logging was off: limited analysis"), 1, 0.4, 0.4, true) end
    GameTooltip:Show()
end
local function untip() if GameTooltip then GameTooltip:Hide() end end

-- 画在战斗日志段 f 里、f.note 下面（第一次画才建框）
function X.Draw(f)
    local b = rawget(f, "cli")
    if not X.On() then if b then b:Hide() end return end
    if not b then
        b = CreateFrame("Frame", nil, f)
        b:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", 0, -12); b:SetSize(640, 200)
        local function fs(tmpl, y)
            local s = b:CreateFontString(nil, "OVERLAY", tmpl)
            s:SetPoint("TOPLEFT", 0, y); s:SetWidth(640); s:SetJustifyH("LEFT")
            return s
        end
        b.hd = fs("GameFontNormal", 0)
        b.ft = fs("GameFontHighlightSmall", -22)
        b.rows = {}
        f.cli = b
    end
    b:Show()
    local list, total, pend, scanned = X.Get()
    local n = list and math.min(#list, N) or 0
    for i = 1, math.max(n, #b.rows) do
        local r = b.rows[i]
        if i <= n then
            if not r then
                r = CreateFrame("Button", nil, b)
                r:SetSize(640, 16); r:SetPoint("TOPLEFT", 0, -6 - 17 * i)
                r.t = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.t:SetAllPoints(); r.t:SetJustifyH("LEFT")
                r:SetScript("OnEnter", tip); r:SetScript("OnLeave", untip)
                b.rows[i] = r
            end
            r.s = list[i]
            r.t:SetText(X.Line(list[i]))
            r:Show()
        elseif r then r:Hide(); r.s = nil end
    end
    if not list then
        b.hd:SetText(L("|cff999999安装/打开 GearInsight 更新器后，这里会列出你电脑上（以及别人发给你的）战斗日志，按团本场次显示|r",
            "|cff999999Install / open the GearInsight updater to list combat logs on your PC (and ones others sent you), one row per raid.|r"))
        b.ft:Hide()
        return
    end
    local hd = string.format(L("本机 %d 场团本日志可上传（%d 场未传）", "%d raid logs on this PC (%d not uploaded)"), total, pend)
    if scanned and date then hd = hd .. "  |cff999999" .. L("更新器扫描于 ", "scanned ") .. date("%m-%d %H:%M", scanned) .. "|r" end
    b.hd:SetText(hd)
    b.ft:ClearAllPoints(); b.ft:SetPoint("TOPLEFT", 0, -10 - 17 * (n + 1)); b.ft:Show()
    b.ft:SetText((n == 0 and L("|cff999999还没有团本场次（要先 /combatlog 录制）。|r\n", "|cff999999No raid sessions yet (record with /combatlog).|r\n") or "")
        .. L("|cff999999在 GearInsight 更新器 →「战斗日志」勾选上传，上传后在网站扫码确认（新扫到的要 /reload 才显示）|r", "|cff999999Tick logs to upload in GearInsight updater → \"Combat logs\", then confirm on the website by QR scan (/reload to see new scans)|r"))
end
