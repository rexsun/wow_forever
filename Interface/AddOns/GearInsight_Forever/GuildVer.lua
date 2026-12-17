-- 11-19 公会内插件版本互报（GIVER1，HOLD）。用户「改造GI插件，增加工会内安装情况，以及版本号通信」「检查发生在GINS，通信从GI」
-- GI 端只做两件事：登录后随机 6-15 秒在公会插件频道报一次（hello）；收到 GuildInsight「检查」的查询 Q → 抖动 1-5 秒回一次，每 60 秒最多一次
-- 消息（⛔ 只有插件名 / 版本 / 客户端，不带任何别的）：H|GI|版本|f = hello · R|GI|版本|f = 应答 · Q = 查询（GINS 发）；f = 无限，r = 正式服
-- 展示 / 统计 / 存档全在 GuildInsight（VerCheck.lua）。⛔ 不发聊天文字；登录内存只剩几 KB，这里别加东西
local _, ns = ...
local P, last, CI = "GIVER1", -99, C_ChatInfo
local function send(k)
    last = GetTime()
    if IsInGuild and IsInGuild() then pcall(CI.SendAddonMessage, P, k .. "|GI|" .. ns.AddonVersion() .. "|f", "GUILD") end
end
if CI and CI.SendAddonMessage then
    pcall(CI.RegisterAddonMessagePrefix, P)
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN"); f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, e, p, m, d)
        if e == "PLAYER_LOGIN" then C_Timer.After(5 + math.random(10), function() send("H") end)
        elseif not (issecretvalue and (issecretvalue(p) or issecretvalue(m))) and p == P and m == "Q" and d == "GUILD" and GetTime() - last >= 60 then
            last = GetTime(); C_Timer.After(1 + math.random() * 4, function() send("R") end)
        end
    end)
end
