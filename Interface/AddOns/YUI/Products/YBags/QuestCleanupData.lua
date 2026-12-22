local _,YUI=...
YUI=_G.YUI or YUI
local B=YUI and YUI.YBags
if not B then return end

-- 国服 wowf 1.60.1.71139，按 questcache.wdb 发放物和交付目标反查，并核对客户端物品资料。
-- questOnly 表示任务专用品；verified 表示关联已核验，可结合角色任务状态建议清理。
-- 任务专用品的原生类别默认为任务；classID 记录已核验的其他原生类别。
-- activeOnly 记录已核对的当前任务目标，用于保护还在日志里的交付物。
B.QuestCleanupData={
    build="1.60.1.71139",
    [772]={60,questOnly=true,verified=true},       -- 大蜡烛，目标 380129
    [780]={46,questOnly=true,verified=true},       -- 破损的鱼人鳞片，目标 381283
    [841]={64,questOnly=true,verified=true},       -- 法布隆的怀表，目标 379995
    [1256]={112,questOnly=true,verified=true},     -- 水晶藻叶，目标 380094
    [1528]={151,questOnly=true,verified=true},     -- 一捧燕麦，目标 381110
    [2636]={297,questOnly=true,verified=true},     -- 小石像，目标 380382
    [3827]={3375,94262,ordinary=true},             -- 法力药水，两项交付之外仍可用于恢复法力
    [3898]={578,579,questOnly=true,verified=true,followup=true}, -- 图书馆手稿，578 发放，579 交付
    [6212]={1446,activeOnly=true},                 -- 加玛兰的头颅，目标 381343
    [7516]={1948,questOnly=true,verified=true,classID=0}, -- 塔贝萨的指令，1948 发放
    [9259]={2880,2881,keep=true},                  -- 巨魔部族项链，两项交付
    [10446]={3566,questOnly=true,verified=true},   -- 奥比斯顿的心脏，目标 382447
    [10447]={3566,questOnly=true,verified=true},   -- 黑衣拉索里克的头颅，目标 382446
    [11108]={3845,questOnly=true,verified=true,since="1.60.1.71542"}, -- 褪色的照片，包裹内的阅读物
    [11133]={3908,questOnly=true,verified=true},   -- 林克的训练之剑，3908 发放并交付，目标 383206
    [11318]={4143,4146,activeOnly=true},            -- 阿塔莱之雾，目标 383241、383374
    [11569]={4292,questOnly=true,verified=true},   -- 蛇颈龙肉，11568 麻袋内的召唤诱饵
    [11570]={4292,questOnly=true,verified=true},   -- 恐龙信息素，11568 麻袋内的召唤诱饵
    [16303]={23,starter=true},
    [16304]={24,starter=true},
    [16305]={2,starter=true},
    [17760]={7066,questOnly=true,verified=true},   -- 生命之种，7066 发放并交付，目标 383932
    [17781]={7067,questOnly=true,verified=true},   -- 贱民的指引，7067 发放
    [18422]={7490,starter=true},
    [18423]={7495,starter=true},
    [19002]={7783,starter=true},
    [19003]={7781,starter=true},
    [19802]={8183,starter=true},
    [20085]={8253,activeOnly=true},                -- 奥术碎片，目标 384062
    [21377]={8466,8467,keep=true},                 -- 死木头饰羽毛，两项循环交付
    [263439]={93925,keep=true},                    -- 死木部落珠串，循环交付与军需官兑换
    [268520]={95124,questOnly=true,verified=true,since="1.60.1.71542"}, -- 拉莫拉的钥匙，开锁 4347 取交付物 268506
    [274077]={96337,questOnly=true,verified=true}, -- 石匠的便条，96337 发放
    [274981]={95066,questOnly=true,verified=true}, -- 洛格玛报告，95066 发放
    [276890]={96772,activeOnly=true},               -- 扎拉的日记，目标 475392
    [280417]={87492,activeOnly=true},               -- 破损的蓝水晶，目标 477374
    [285356]={93963,questOnly=true,verified=true,since="1.60.1.71542"}, -- 顾问埃默森的指示
    -- 失败产物仅用对应任务的交付记录作清理门槛，不显示为任务交付目标。
    [7135]={1846,questOnly=true,verified=true,byproduct=true,since="1.60.1.71542"},
    [13159]={5206,questOnly=true,verified=true,byproduct=true,since="1.60.1.71542"},
    [15696]={5154,questOnly=true,verified=true,byproduct=true,since="1.60.1.71542"},
}

function B:GetQuestItemRelation(itemID,includeGenerated)
    if not YUI.IsForever then return end
    local reviewed=self.QuestCleanupData[itemID]
    local generated=includeGenerated and self.QuestItemRelations
    if generated then return reviewed,generated.items[itemID],generated.materials[itemID],generated.uses and generated.uses[itemID] end
    return reviewed
end
