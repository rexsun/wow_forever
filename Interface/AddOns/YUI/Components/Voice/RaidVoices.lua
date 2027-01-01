local _, YUI = ...
YUI = _G.YUI or YUI
local client = YUI and (YUI.IsForever and 'forever' or YUI.IsRetail and 'mainline')
local S = client and YUI.Sound
local pack = S and S.voicePacks['yui.default']
if not pack or S.raidVoiceGroups then return end

-- 两端共用选音目录，不注册副本监控或自动播报规则。
-- 通用和本客户端已有的职业语音沿用原 ID，其余 ID 不随首领、分组或文件名变化。
local groups, membership, entries, recordings = {}, {}, {}, {}
local group, icon, order = nil, nil, 110000
local function Group(key, texture)
    group, icon = key, texture
    groups[#groups+1] = key
end
local function Shared(id)
    membership[id] = group
end
local function Voice(id, file, duration, zhCN, zhTW, enUS)
    order = order + 1
    membership[id] = group
    entries[id] = { class='raid', clients={[client]=true}, icon=icon, listOrder=order,
        names={zhCN=zhCN, zhTW=zhTW, enUS=enUS} }
    recordings[id] = { file=YUI.Assets:Bundle('voice-default', file), duration=duration }
end

Group('movement', 132307)
Voice('VC-6f9cbbec', 'raid_prepare_move.ogg', 0.765, '准备走位', '準備走位', 'Prepare to reposition')
Voice('VC-d929ed1b', 'raid_3052_3484_expulsion.ogg', 0.73, '准备移动', '準備移動', 'Prepare to move')
Voice('VC-8e6b2d1b', 'raid_2981_3344_putrefaction.ogg', 0.805, '保持移动', '保持移動', 'Keep moving')
Voice('VC-81926410', 'raid_move_all.ogg', 0.795, '全团移动', '全團移動', 'Everyone, move')
Shared('VC-0ec430f5') -- 快跑开
Voice('VC-bedc38d8', 'raid_dodge_now.ogg', 0.607, '快躲开', '快躲開', 'Dodge now')
Voice('VC-0e1a5c1b', 'raid_prepare_frontal.ogg', 0.83, '准备头前', '準備頭前', 'Prepare for frontal')
Voice('VC-fda8ff0d', 'raid_dodge_frontal.ogg', 0.753, '躲开正面', '躲開正面', 'Dodge the frontal')
Voice('VC-c74efc9e', 'raid_2981_3339_avalanche.ogg', 0.805, '准备击飞', '準備擊飛', 'Prepare for knockup')
Shared('VC-e49941ad') -- 击飞
Voice('VC-84499441', 'raid_3052_3490_wave.ogg', 0.705, '注意击退', '注意擊退', 'Watch for knockback')
Voice('VC-6349106a', 'raid_2981_3339_boulder.ogg', 0.895, '躲开巨石', '躲開巨石', 'Dodge the boulder')
Voice('VC-bbdf98a0', 'raid_2981_3347_wind_prep.ogg', 0.735, '准备躲风', '準備躲風', 'Prepare to dodge wind')
Voice('VC-8ee2a8c3', 'raid_2981_3343_wind_prep.ogg', 0.94, '提前靠内站', '提前靠內站', 'Move in early')
Voice('VC-9f7c7080', 'raid_2981_3339_brand.ogg', 0.822, '靠边放火', '靠邊放火', 'Drop fire at the edge')
Voice('VC-db0443e0', 'raid_drop_soul.ogg', 1.025, '跑位放魂', '跑位放魂', 'Move out to drop the soul')
Voice('VC-6ea0e767', 'raid_3052_3491_squall.ogg', 0.832, '远离首领', '遠離首領', 'Move away from the boss')
Shared('VC-b9d78dc8') -- 远离 boss
Shared('VC-ceee2b0c') -- 远离小怪
Voice('VC-f7ad001e', 'raid_away_from_big_add.ogg', 0.835, '远离大怪', '遠離大怪', 'Move away from the big add')
Shared('VC-22f7fd38') -- 远离人群
Voice('VC-a8d35175', 'raid_enter_water.ogg', 0.82, '注意下水', '注意下水', 'Get ready to dive')
Voice('VC-921369f9', 'raid_get_ashore.ogg', 0.602, '快上岸', '快上岸', 'Get out of the water')

Group('stack', 135994)
Voice('VC-23f2a664', 'raid_gather_now.ogg', 0.66, '快集合', '快集合', 'Stack now')
Voice('VC-a7d860b7', 'raid_prepare_soak.ogg', 0.797, '准备分摊', '準備分攤', 'Prepare to soak')
Voice('VC-9bb4b188', 'raid_soak_now.ogg', 0.665, '快分摊', '快分攤', 'Soak now')
Voice('VC-028e000f', 'raid_soak_one.ogg', 0.850, '一组分摊', '一組分攤', 'Group one, soak')
Voice('VC-fcdbe287', 'raid_soak_two.ogg', 0.852, '二组分摊', '二組分攤', 'Group two, soak')
Shared('VC-e5c5028b') -- 分散

Group('interrupt', 135430)
Shared('VC-fcf275ef') -- 快打断
Voice('VC-be993bf9', 'raid_interrupt_adds.ogg', 0.775, '打断小怪', '打斷小怪', 'Interrupt adds')
Voice('VC-a29ca63d', 'raid_prepare_switch.ogg', 0.782, '准备转火', '準備轉火', 'Prepare to switch targets')
Voice('VC-9da32bd7', 'raid_switch_now.ogg', 0.745, '快转火', '快轉火', 'Switch targets now')
Voice('VC-75940f11', 'raid_3052_3486_totems.ogg', 0.945, '转火图腾', '轉火圖騰', 'Switch to totems')
Voice('VC-b223db91', 'raid_prepare_adds.ogg', 0.76, '准备小怪', '準備小怪', 'Get ready for adds')
Voice('VC-e13541b4', 'raid_adds_spawned.ogg', 0.905, '小怪刷新', '小怪刷新', 'Adds spawning')
Shared('VC-95ae29fc') -- 小怪快打

Group('tank', 132362)
Voice('VC-9e156e36', 'raid_prepare_tank_swap.ogg', 0.85, '准备换坦', '準備換坦', 'Prepare to swap tanks')
Voice('VC-97846895', 'raid_3052_3484_wounds.ogg', 1.335, '易伤，交接', '易傷，交接', 'Vulnerable, swap tanks')
Voice('VC-e904ddb9', 'raid_tank_vulnerability.ogg', 0.84, '坦克易伤', '坦克易傷', 'Tank vulnerable')
Voice('VC-ed1f62b6', 'raid_prepare_heavy_hit.ogg', 0.882, '准备重击', '準備重擊', 'Prepare for heavy hit')
Voice('VC-39c295d3', 'raid_tank_buster.ogg', 0.87, '坦克重击', '坦克重擊', 'Tank buster')
Voice('VC-e8cf0ff1', 'raid_tank_position.ogg', 0.8, '坦克带位', '坦克帶位', 'Tank, reposition')
Voice('VC-7d19bb23', 'raid_pick_up_adds.ogg', 0.622, '接小怪', '接小怪', 'Pick up adds')

Group('healing', 135913)
Voice('VC-27025944', 'raid_2981_3338_wail.ogg', 0.85, '准备群疗', '準備群療', 'Prepare group healing')
Voice('VC-77fb4a38', 'raid_heal_up.ogg', 0.765, '抬团血', '抬團血', 'Heal the raid')
Voice('VC-a134f4eb', 'raid_heal_reduced.ogg', 0.797, '治疗降低', '治療降低', 'Healing reduced')
Voice('VC-5ab13389', 'raid_prepare_mana.ogg', 0.815, '准备回蓝', '準備回藍', 'Prepare to restore mana')
Voice('VC-ec91a1a6', 'raid_mana_recovery.ogg', 0.553, '回蓝', '回藍', 'Restore mana')
Voice('VC-52794395', 'raid_save_allies.ogg', 0.64, '快救人', '快救人', 'Save allies now')

Group('dispel', 135894)
Voice('VC-e11d8a34', 'raid_2981_3344_mycosis.ogg', 1.44, '出人群，等驱散', '出人群，等驅散', 'Move out and wait for dispel')
Voice('VC-a4406c44', 'raid_2981_3341_dispel.ogg', 1.145, '等到位再驱散', '等到位再驅散', 'Wait for positioning before dispelling')
Voice('VC-02299a1e', 'raid_poisoned.ogg', 0.535, '中毒', '中毒', 'Poisoned')
Shared('VC-021c2534') -- 解毒
Voice('VC-bc84a692', 'raid_disease.ogg', 0.49, '疾病', '疾病', 'Disease')
Shared('VC-769bb619') -- 解疾病
Voice('VC-aad8f580', 'raid_curse.ogg', 0.53, '诅咒', '詛咒', 'Curse')
Shared('VC-34231d5b') -- 解诅咒
Voice('VC-6a71c3df', 'raid_magic.ogg', 0.685, '魔法', '魔法', 'Magic')
Shared('VC-9d592d2b') -- 解魔法
Voice('VC-5bb8551d', 'raid_bleed.ogg', 0.515, '流血', '流血', 'Bleeding')

Group('mechanic', 136116)
Voice('VC-fff46109', 'raid_249_1084_roar.ogg', 0.865, '准备防恐', '準備防恐', 'Prepare for fear')
Voice('VC-4910b97d', 'raid_fear_now.ogg', 0.695, '快防恐', '快防恐', 'Use fear protection now')
Voice('VC-58bb267e', 'raid_prepare_aoe.ogg', 1.05, '准备 AOE', '準備 AOE', 'Prepare for AoE')
Voice('VC-600cee0a', 'raid_damage.ogg', 0.920, '全团伤害', '全團傷害', 'Raid damage')
Voice('VC-c0e80bde', 'raid_prepare_target.ogg', 0.847, '准备点名', '準備點名', 'Prepare for marks')
Voice('VC-054329ba', 'raid_watch_target.ogg', 0.71, '注意点名', '注意點名', 'Watch for marks')
Voice('VC-a03a50fa', 'raid_watch_pull.ogg', 0.78, '注意拉人', '注意拉人', 'Watch for pull')
Voice('VC-fc37cd8b', 'raid_empowered.ogg', 0.86, '你被强化了', '你被強化了', 'You are empowered')
if client=='mainline' then
    Shared('VC-6d4ec95a') -- 猎人 · 大狗熊
    Shared('VC-139f52e1') -- 唤魔师 · 深呼吸
else
    Voice('VC-a4881349', 'big_bear.ogg', 0.743, '大狗熊', '大狗熊', 'Big bear')
    Voice('VC-4b6e42f0', 'deep_breath.ogg', 0.815, '深呼吸', '深呼吸', 'Deep Breath')
end

Group('phase', 136106)
Voice('VC-2e8bd8e7', 'raid_prepare_vulnerability.ogg', 0.91, '准备易伤', '準備易傷', 'Prepare for vulnerability')
Voice('VC-3e2ac6b3', 'raid_vulnerability_phase.ogg', 0.815, '易伤阶段', '易傷階段', 'Vulnerability phase')
Voice('VC-fd5cc67b', 'raid_prepare_wake.ogg', 0.78, '准备出梦', '準備出夢', 'Prepare to wake up')
Voice('VC-66299c12', 'raid_2981_3348_wake.ogg', 1.27, '出梦，爆发', '出夢，爆發', 'Wake up and burst')

if not S:RegisterEntries('yui', entries) then return end
for id, recording in pairs(recordings) do pack.entries[id] = recording end
for id, key in pairs(membership) do S.entries[id].raidGroup = key end
S.raidVoiceGroups = groups
