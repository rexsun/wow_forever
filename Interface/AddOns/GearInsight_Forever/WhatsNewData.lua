-- 自动生成：scripts/gi_forever_whatsnew.py（⛔ 别手改；发版前重跑）
local _, ns = ...
ns.WhatsNewData = { v = "1.15.7", date = "2026-12-26",
    zh = "- 修复「进主城自动隐藏友方玩家姓名板和头顶名字」在角色直接上线位于主城时不生效、必须出城再进城才生效的问题：不再将当次进城标记（keep/seen）存入跨角色/跨登录存档，登录 2 秒稳定期内忽略系统/其它插件同步的 CVAR_UPDATE 防误锁，并补充地图未就绪时的 3 秒补判兜底。",
    en = "- Fixed \"Auto-hide friendly player nameplates and names in capitals\" failing when logging in directly inside a capital city (previously required leaving and re-entering the city): moved per-visit keep/seen flags out of account-wide SavedVariables, ignored login-window CVAR_UPDATE bursts during the 2s settle period, and added a 3s retry when map/zone data is not ready yet." }
