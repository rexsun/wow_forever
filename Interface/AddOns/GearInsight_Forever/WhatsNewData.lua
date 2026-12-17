-- 自动生成：scripts/gi_forever_whatsnew.py（⛔ 别手改；发版前重跑）
local _, ns = ...
ns.WhatsNewData = { v = "1.14.18", date = "2026-12-17",
    zh = "- 修复上马换装下马偶发未换回装备（防过图/进出战场首帧误清记录，并增加原装自动兜底换回）\n- 修复团本里猎人「强化追踪」提醒不生效（跨重载保留天赋与追踪状态，小地图单条保密自动跳过并降级识别）",
    en = "- Fixed mount gear swap occasionally failing to restore original gear on dismount (zoning cache guard + fallback restore)\n- Fixed Hunter Improved Tracking reminder not triggering in raids (persists talent/tracking across /reload + secret-safe fallback)" }
