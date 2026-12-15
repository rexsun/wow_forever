-- 桩（12-10）：GearInsight 更新器扫完战斗日志会整份覆盖这个文件，写入 GI_CombatLogIndex = { v = 1, sessions = {...} }；没装更新器 = nil（CombatLogList.lua 全部防 nil）
GI_CombatLogIndex = GI_CombatLogIndex
