-- 12-04 天赋页同款（设计稿 docs/forever/gear-plan-design.md §10，用户「天赋页做，不过挂到天赋页，做法和装备一样」）：HOLD
--   入口：_Class 的 Talents.lua hookOne（天赋面板 TF_NAMES / EllesmereUI 晚建的窗，开面板本来就经 ClassStub 加载 _Class）显示 + 10 级
--     → 内核桩 GearPlanStub.lua 的 GP.Load()（LoadAddOn 这里）→ TB.Attach(面板)；⛔ 内核不加一行（6,115 / 6,120 卡上限）
--   ⛔ 这里的文件都晚于主插件加载：文件头一律 ns = _G.GearInsightForever or ns
--
-- 底条（贴天赋面板下沿外侧；父框 = 面板的「天赋」页签 TalentsFrame（没有就面板本身）→ 切到法术书 / 关面板跟着藏）：
--   「GI 天赋参考 · <参考名>」
--   「离参考配点差 N 点（多点了 M 点）」  + [参考：… ▾] [复制链接] [导入配点码]（扫码 b 期）
--   差 N 点 = 参考里有、你还没点的点数；多点了 M 点 = 你点了、参考里没有的（同一天赋按点数算）；⛔ 不出评分 / 排名
-- 参考 = ns.TalentRef()（_Class 的 Talents.lua；存取 ns.TalentPlanGet / Set 在内核 TraitTalents.lua）：我的计划（按角色存，导入 = 现有 GIF2 配点码导入 + 计划小窗）| 默认推荐（DefaultBuilds）
--   下拉切到「默认推荐」= plan.off（计划不删）；「清除我的计划」才删
-- 复制链接：https://gearinsight.cn/fv/t?c=<当前配点码>&r=<参考配点码>&rs=p|d   —— 现有配点码 GIF2.<职业>.<树1>-<树2>-<树3>，不新造格式
--   网站 forever_link.page_talent 落地页的「和推荐比」视图：r 有效就当「游戏里的参考」那一项（rs=p 我的计划 / d 默认推荐）
local _, ns = ...; ns = _G.GearInsightForever or ns
local GP = ns.GearPlan
if not GP then return end
local L = ns.L
local TB = {}
TB.BASE = "https://gearinsight.cn/fv/t?c="
-- 12-05 用户「第三个叫导入方案，然后有一个是查看他人分享配点，发布自己配点」：两个网站页（插件不联网，同「复制链接」给链接）
--   用户「落地页就是以前做的天赋广场，同时和小程序的天赋分享广场也关联」→ 网站天赋广场 /wow/forever/talent/square（数据 = 小程序天赋广场同一套 workbench 接口）
--   看他人：?cls=<职业>&me=<我的配点码> —— 复制配点码回来「导入方案」；「和我比」跳 /fv/t
--   发布：?c=<我的配点码>&lv=<等级> —— 网站扫码登录后选用途、发布（走现有 save + publish，小程序里同时出现；网站不收文字）
TB.SITE = "https://gearinsight.cn/wow/forever/talent/"

-- ---------- 算 ----------
local function myCls() local _, t = UnitClass("player"); t = t or ""; return t:sub(1, 1) .. t:sub(2):lower() end
-- 天赋参考 = _Class 的 ns.TalentRef()（底条只在 Talents.lua 认出面板后出，那时 _Class 一定加载了；没有 = 没参考）
function TB.Ref() local f = rawget(ns, "TalentRef"); if f then return f() end end
function TB.Code(cls, pts)
    local trees = ns.TalentTrees(cls)
    if not trees then return nil end
    local parts = {}
    for ti, tr in ipairs(trees) do
        local s = {}
        for i = 1, #tr.t do s[i] = tostring((pts[ti] or {})[i] or 0) end
        parts[ti] = table.concat(s)
    end
    return "GIF2." .. cls .. "." .. table.concat(parts, "-")
end
-- 差几点 / 多点了几点（逐个天赋按点数）
function TB.Diff(cur, ref)
    local need, extra = 0, 0
    for ti, row in ipairs(ref.pts) do
        for i, v in ipairs(row) do
            local c = cur and cur.pts[ti] and cur.pts[ti][i] or 0
            if v > c then need = need + v - c elseif c > v then extra = extra + c - v end
        end
    end
    return need, extra
end
function TB.Cur()
    local code = ns.CurrentTalentCode and ns.CurrentTalentCode()
    return code and ns.ParseTalentCode(code), code
end
local function split(p)
    local t = {}
    for ti, row in ipairs(p.pts) do local s = 0; for _, v in ipairs(row) do s = s + v end; t[ti] = s end
    return table.concat(t, "/")
end
function TB.RefName(ref, src)
    if not ref then return L("没有参考配点", "No reference") end
    if src == "plan" then return L("我的计划", "My plan") .. "（" .. split(ref) .. "）" end
    local sp = (ref.specCn or ref.spec) and L(ref.specCn or ref.spec, ref.spec or ref.specCn) or nil
    return L("默认推荐", "Default") .. (sp and (" · " .. sp) or "")
end

function TB.URL()
    local cur, code = TB.Cur()
    if not cur or (cur.total or 0) == 0 then return nil end
    local ref, src = TB.Ref()
    local r = ref and TB.Code(ref.cls, ref.pts)
    return TB.BASE .. code .. (r and ("&r=" .. r .. "&rs=" .. (src == "plan" and "p" or "d")) or "")
end
function TB.Copy()
    local url = TB.URL()
    if not url then ns.Print(L("还没点天赋，点了再复制", "No talent points spent yet")); return end
    ns.ShowBox(L("天赋参考 · 复制链接", "Talent reference · copy link"),
        L("Ctrl+C 复制，到浏览器打开：逐个天赋看已点 / 推荐 / 差几点，可以改成你要的再「复制配点码」，回来点「导入方案」粘贴。",
            "Ctrl+C, then open it in a browser: per-talent spent / recommended / missing. Edit it there, copy the build code and use \"Import\" here."), url)
    return url
end
function TB.Shared()
    local _, code = TB.Cur()
    local url = TB.SITE .. "square?cls=" .. myCls() .. (code and ("&me=" .. code) or "")
    ns.ShowBox(L("看他人分享配点", "Shared builds"), L("Ctrl+C 复制，到浏览器打开天赋广场（和小程序天赋广场同一份）：挑一套「复制配点码」，回来点「导入方案」粘贴。",
        "Ctrl+C, open it in a browser: builds other players shared for your class. Copy a build code and use \"Import\" here."), url)
    return url
end
function TB.Publish()
    local cur, code = TB.Cur()
    if not cur or (cur.total or 0) == 0 then ns.Print(L("还没点天赋，点了再发布", "No talent points spent yet")); return end
    local url = TB.SITE .. "square?c=" .. code .. "&lv=" .. (UnitLevel("player") or 60)
    ns.ShowBox(L("发布我的配点", "Share my build"), L("Ctrl+C 复制，到浏览器打开，扫码登录、选用途后「发布到天赋广场」：网站和小程序天赋广场都能看到这套。",
        "Ctrl+C, open it in a browser and press \"Share\": others will see this build (build only, no name)."), url)
    return url
end
function TB.Import()
    if ns.ImportTalentDialog then ns.ImportTalentDialog() end   -- 内核占位：第一次点加载 _Class（计划小窗在那），战斗中排到脱战后
end

-- ---------- 底条 ----------
local bars = setmetatable({}, { __mode = "k" })
local function on() return GP.On("talentBar") end   -- 12-06 开关 GP.On / GP.Set 在 GearPlan.lua（设置 → 通用 / 底条 × / /gi tbar 共用；内核桩只判关着不加载）
function TB.Changed()
    if GP.tf and not bars[GP.tf] and on() then TB.Attach(GP.tf) end   -- 12-06 关着时开过面板（没挂）→ 设置里再打开：当场挂上
    for tf in pairs(bars) do pcall(TB.Refresh, tf) end
    if rawget(ns, "HighlightTalentStep") then pcall(ns.HighlightTalentStep) end
end
function TB.Menu(b)
    local raw = ns.TalentPlanGet()
    local mine = raw and raw.cls == myCls() and raw or nil
    local _, src = TB.Ref()
    local mk = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "
    local items = { { text = (src == "plan" and "" or mk) .. L("默认推荐", "Default build"), fn = function() if mine then mine.off = true end; TB.Changed() end } }
    if mine then
        items[#items + 1] = { text = (src == "plan" and mk or "") .. L("我的计划：", "My plan: ") .. split(mine) .. L(" 点", ""), fn = function() mine.off = nil; TB.Changed() end }
        items[#items + 1] = { text = "|cffff7070" .. L("清除我的计划", "Delete my plan") .. "|r", fn = function()
            ns.TalentPlanSet(nil)
            local pn = _G.GearInsightForeverTalentPlan
            if pn then pn:Hide() end
            TB.Changed()
            ns.Print(L("已清除这个角色的配点计划，天赋参考回到默认推荐", "Talent plan deleted, back to the default build"))
        end }
    end
    items[#items + 1] = { text = L("导入方案…", "Import build..."), fn = TB.Import }
    return GP.Pop(b, L("天赋参考", "Talent reference"), items)   -- 12-06 再点下拉 = 收起
end
function TB.Build(tf)
    local host = rawget(tf, "TalentsFrame")
    host = type(host) == "table" and host.HookScript and host or tf
    -- 12-05 用户截图「这里也要好好设计」：和装备底条同一张卡片（GP.Card）：字不再被按钮压住，四个按钮一排等宽
    local b = ns.GearPlan.Card(host, 520, function(s) TB.Menu(s) end, {
        { "copy", L("导出配点", "Export"), function() TB.Copy() end, L("把现在的配点导出成链接：网站上和参考配点逐点对比。", "Export your current build as a link.") },
        { "imp", L("导入方案", "Import build"), function() TB.Import() end, L("粘贴配点码。导入后作为这个角色的天赋参考，一点一点照着点。", "Paste a build code; it becomes your talent reference.") },
        { "shared", L("看他人分享配点", "Shared builds"), function() TB.Shared() end, L("到天赋广场看本职业大家分享的配点，挑一套复制配点码回来导入。", "Browse builds shared by other players.") },
        { "pub", L("发布我的配点", "Share my build"), function() TB.Publish() end, L("把现在这套配点发到天赋广场（只发配点，不带名字）。", "Share your current build.") },
    }, "talentBar")
    b:SetPoint("TOPLEFT", tf, "BOTTOMLEFT", 0, -2)
    if host ~= tf and host.HookScript then host:HookScript("OnShow", function() pcall(TB.Refresh, tf) end) end
    bars[tf] = b
    return b
end
function TB.Refresh(tf)
    local b = bars[tf]
    if not (on() and (UnitLevel("player") or 0) >= 10) then if b then b:Hide() end; return end
    b = b or TB.Build(tf)
    local ref, src = TB.Ref()
    local cur = TB.Cur()
    local line
    if not ref then
        line = L("这个职业还没有推荐配点", "No reference build for this class yet")
    else
        local need, extra = TB.Diff(cur, ref)
        line = (need == 0 and extra == 0) and L("和参考配点一样", "Matches the reference build")
            or (string.format(L("离参考配点差 |cffffffff%d|r 点", "|cffffffff%d|r points to the reference"), need)
                .. (extra > 0 and string.format(L("（多点了 |cffffffff%d|r 点）", " (|cffffffff%d|r extra)"), extra) or ""))
    end
    b.t:SetText(ns.EnSafe("|cff33ff99GI|r " .. L("天赋参考 · ", "Talent reference · ") .. TB.RefName(ref, src)))
    b.s:SetText("|cffa8a8a8" .. line .. "|r")   -- 12-06 标题 / 状态分两行（卡片第三版，见 GearPlan.lua GP.Card）
    GP.SetRef(b, src == "plan" and L("参考：我的计划", "Ref: my plan") or L("参考：默认推荐", "Ref: default"))
    b:Show()
end
-- 第一次挂上时：底条跟着导入（包 ns.ApplyTalentCode）/ 计划小窗「放弃计划」「×」（小窗 OnHide）刷新、听天赋 / 升级事件
--   （这时 _Class 一定已加载：入口就在它的 Talents.lua；刷新代码不放进 _Class：全加载内存 FULL_SAVE_MIN_KB 卡线）
local function hookPanel()   -- 计划小窗是第一次导入时才建的
    local pn = _G.GearInsightForeverTalentPlan
    if pn and pn.HookScript and not TB.pn then TB.pn = true; pn:HookScript("OnHide", function() TB.Changed() end) end
end
local function once()
    TB.once = true
    local apply = rawget(ns, "ApplyTalentCode")
    if apply then ns.ApplyTalentCode = function(...) local r = apply(...); pcall(hookPanel); TB.Changed(); return r end end
    hookPanel()
    local ev = CreateFrame("Frame")
    for _, e in ipairs(ns.TALENT_EVENTS) do pcall(ev.RegisterEvent, ev, e) end
    ev:RegisterEvent("PLAYER_LEVEL_UP")
    ev:SetScript("OnEvent", function() C_Timer.After(0.2, TB.Changed) end)
end
function TB.Attach(tf)
    if type(tf) ~= "table" then return end
    if not TB.once then pcall(once) end
    pcall(TB.Refresh, tf)
end
function TB.Bar(tf) return bars[tf] end   -- 测试用

-- 12-06 /gi tbar 挪到 GearPlan.lua 卡片段（和 /gi gp 一起走 GP.Set）

GP.TB = TB
if GP.tf then TB.Attach(GP.tf) end   -- 内核桩是在面板打开时加载的：当场出
