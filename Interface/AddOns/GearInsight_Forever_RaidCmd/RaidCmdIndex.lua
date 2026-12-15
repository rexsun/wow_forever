-- 自动生成：scripts/gi_forever_raid_deeps.py（⛔ 别手改）。指挥引擎的副本模块目录：只有「哪个副本在哪个按需子插件里」，
--   引擎不带任何副本数据；进了这个副本（按副本 ID / 副本名认）或在「指挥」里选了它的首领才 LoadAddOn 那个子插件。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.RaidCmdIndex = {
  { key = "deeps", addon = "GearInsight_Forever_RaidDeeps", zh = "深穴", en = "Barrow Deeps", ids = {}, names = { "深穴", "Barrow Deeps" }, bosses = { { "deeps_chill", "寒嚎", "Chillhowl" }, { "deeps_claw", "长者纠爪", "Elder Tangleclaw" }, { "deeps_ameth", "阿梅斯拉克斯", "Amethrax" }, { "deeps_well", "悲伤之井", "Well of Sorrow" }, { "deeps_spider", "恐网者卡利斯", "Khalith the Dreadspinner" } } },
}
