-- 12-02 用户「整套发到聊天」的接收方（常驻，尽量小：只做匹配 + 替换 + 点击转发；解码和界面都在按需加载的 _BisSend / _Bis）
--   聊天里的纯文本「GIB1:<编码>」→ 本地可点链接 |cff33ff99|Haddon:GIB1:<编码>:<发送人>|h[查看整套配装]|h|r（前面的中文说明原样保留）；
--   编码坏的（格数不对 / 有怪字符）/ 版本不认识（不是 GIB1）→ 不替换、原样显示
--   点击：同 TrainNow.lua —— 新客户端走 EventRegistry「SetItemRef」，老的走 SetItemRef 后钩（同一下两边都到 → 0.3 秒内只认一次）
--     → 加载 _Plan + _Bis + _BisSend（ns.PlanLoad / ns.BisLoad / ns.BisSendLoad）→ ns.BisOpenShared（推荐装备页进查看模式，显示发送人那一套）
-- ⛔ 只用 ChatFrame_AddMessageEventFilter，绝不替换聊天框方法；消息 / 说话人是保密值就原样放行；全部 pcall
local _, ns = ...; ns = _G.GearInsightForever or ns

local function ok(code)   -- GIB1: + 职业 1-9 + 专精 1-4 + 17 格（16 个「.」）
    if not code:find("^GIB1:[1-9][1-4]") then return false end
    local _, n = code:gsub("%.", "")
    return n == 16
end
local function filter(_, _, msg, author, ...)
    if type(msg) ~= "string" or ns.Secret(msg) or not msg:find("GIB1:", 1, true) then return false end
    local code = msg:match("GIB1:[%w%._]+")
    if not (code and ok(code)) then return false end
    local who = (type(author) == "string" and not ns.Secret(author)) and (author:match("^([^%-]+)") or author) or ""
    local a, b = msg:find(code, 1, true)
    return false, msg:sub(1, a - 1) .. "|cff33ff99|Haddon:" .. code .. ":" .. who .. "|h[" .. ns.L("查看整套配装", "View the full set") .. "]|h|r" .. msg:sub(b + 1), author, ...
end
local last = 0
local function click(l)
    if type(l) ~= "string" then return false end
    local code, who = l:match("^addon:(GIB1:[%w%._]+):?(.*)$")
    if not code then return false end
    local now = GetTime and GetTime() or 0
    if now - last < 0.3 and now > 0 then return false end
    last = now
    if not ns.BisOpenShared then
        if ns.PlanLoad then ns.PlanLoad() end
        if ns.BisLoad then ns.BisLoad() end
        if ns.BisSendLoad then ns.BisSendLoad() end
    end
    if ns.BisOpenShared then ns.BisOpenShared(code, who) else ns.Print(ns.L("60 级 BiS 页没装上，看不了这套配装", "Lv60 BiS page not installed")) end
    return true
end
ns._BisLinkFilter, ns._BisLinkClick = filter, click   -- 离线测试用
if ChatFrame_AddMessageEventFilter then
    for _, e in ipairs({ "SAY", "YELL", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "GUILD", "OFFICER", "WHISPER", "WHISPER_INFORM", "CHANNEL" }) do
        pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_" .. e, filter)
    end
end
if EventRegistry and EventRegistry.RegisterCallback then
    pcall(EventRegistry.RegisterCallback, EventRegistry, "SetItemRef", function(_, l) pcall(click, l) end, filter)
end
if hooksecurefunc and SetItemRef then pcall(hooksecurefunc, "SetItemRef", function(l) pcall(click, l) end) end
