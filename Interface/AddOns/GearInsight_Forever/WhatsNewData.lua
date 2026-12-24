-- 自动生成：scripts/gi_forever_whatsnew.py（⛔ 别手改；发版前重跑）
local _, ns = ...
ns.WhatsNewData = { v = "1.15.5", date = "2026-12-25",
    zh = "- 紧急修复 1.15.2~1.15.4 手柄模式检测过宽导致键鼠玩家右键人物菜单中「找他要水」「找他要BUFF」「邀请入会」同时消失的问题（不再将 GamePadEnable / C_GamePad.IsEnabled() 误判为手柄模式，仅在真正安装 ConsolePort 或激活手柄光标/视角操控时避让）。\n- /gi 右键buff 诊断补充输出右键钩子与手柄状态，便于快速排查。",
    en = "- Hotfix: narrowed GamePad detection so keyboard/mouse players with GamePadEnable / controllers / Hall-effect keyboards attached no longer lose right-click unit menu entries (Ask for Water, Ask for Buffs, Invite to Guild). Only skips menu hooks when ConsolePort is loaded or GamePad cursor/freelook control is actively enabled.\n- Added hook and GamePad status to /gi buffmenu diagnostics." }
