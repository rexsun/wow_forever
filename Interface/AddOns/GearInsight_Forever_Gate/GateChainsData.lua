-- 自动生成：scripts/forever_gate_chains.py（⛔ 别手改；来源与取舍见脚本头。⛔ 不读 DungeonsForever）
-- 门任务（11-23 用户「升级规划加入重要的门任务…点击可以打开悬浮窗，任务追踪，跟睡袋一样」）：和睡袋 SideChainsData 同结构 + 可选字段
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.GateChainsData = {
    { key = "gate-dalaran", gate = true, item = 277507, keyName = "达拉然下水道钥匙", keyNameEn = "Dalaran Sewer Key", icon = "INV_Misc_Key_13", t = "达拉然下水道钥匙", tEn = "Dalaran Sewer Key", door = "达拉然（《无限》新地下城）", doorEn = "City of Dalaran (new dungeon)", minLv = 24, rec = { Alliance = 28, Horde = 28 }, optFac = { Alliance = true }, recWhy = "达拉然地下城 28–33 级；部落只能走下水道，必须有钥匙（全队一把就行）；联盟能走正门，钥匙可选", recWhyEn = "Dalaran is a 28-33 dungeon; Horde must use the sewers and need the key (one per group); Alliance can use the front gate", gist = "部落进达拉然必做：拿到达拉然下水道钥匙（接《扰乱之心》时给）", gistEn = "Horde must have it to enter Dalaran: the sewer key is handed over when you accept Heart of Disruption", finalTxt = "接《扰乱之心》拿钥匙", finalTxtEn = "Accept Heart of Disruption for the key", tips = {
            { "部落：从幽暗城往银松森林方向走，远眺达拉然就能看到下水道入口；钥匙全队有一把即可", "Horde: head from Undercity toward Silverpine; one key per group is enough" },
            { "塔伦米尔同一个 NPC 的《入室偷窃》（544）不是钥匙前置，顺路在收容所一起做", "Prison Break In (544) from the same NPC is not required, but it's in the same camp" },
            { "联盟：湿地港口有新航线到南海镇；天裔可从暴风城法师区二楼传送门直达", "Alliance: new boat from Menethil to Southshore; Earthen can use the Stormwind mage tower portal" },
        }, sources = {
            "wowhead.com/forever/quest=96984",
            "wowhead.com/forever/quest=92458",
            "wowhead.com/forever/quest=92434",
            "wowhead.com/forever/quest=93680",
            "DungeonQuestData（官方入口说明）",
        }, steps = { Horde = {
                { obj = "塔伦米尔 大法师沃迪恩·伍德格莱尔：接《城市的钥匙》", objEn = "Magus Wordeen Voidglare in Tarren Mill: accept Key to the City", act = "接任务", actEn = "Accept", start = 93680, q = "城市的钥匙", qEn = "Key to the City", map = 1424, z = "希尔斯布莱德丘陵", zEn = "Hillsbrad Foothills", x = 61.5, y = 20.7 },
                { obj = "洛丹米尔收容所楼上、凯根附近典狱官的箱子里拿「肮脏的钥匙」，回塔伦米尔交", objEn = "Grab the Grimy Key from the warden's chest upstairs near Kegan, Lordamere Internment Camp; turn in at Tarren Mill", act = "收容所在奥特兰克山脉西南、洛丹米尔湖边（约 20, 84）", actEn = "The camp is by Lordamere Lake in southwest Alterac (about 20, 84)", done = 93680, q = "城市的钥匙", qEn = "Key to the City", map = 1424, z = "希尔斯布莱德丘陵", zEn = "Hillsbrad Foothills", x = 61.5, y = 20.7, via = { 20.0, 84.0 }, warn = "收容所里怪是成群的，30 级以下建议组队", warnEn = "The camp mobs come in packs; group up under 30" },
                { obj = "接《血染街头》，沿洛丹米尔湖找到进城的路，交给大法师莫德拉的影像", objEn = "Accept Blood in the Streets, follow Lordamere Lake into Dalaran, turn in to the Image of Archmage Modera", act = "交任务的影像在达拉然城外（奥特兰克山脉 9.2, 60）", actEn = "The Image stands outside the city (Alterac 9.2, 60)", done = 92434, q = "血染街头", qEn = "Blood in the Streets", map = 1416, z = "奥特兰克山脉", zEn = "Alterac Mountains", x = 9.2, y = 60.0 },
                { obj = "大法师莫德拉的影像：接《扰乱之心》= 拿到达拉然下水道钥匙", objEn = "Image of Archmage Modera: accepting Heart of Disruption gives the Dalaran Sewer Key", act = "接任务时钥匙直接进背包；任务本身是打副本最终首领，可以之后再交", actEn = "The key goes straight into your bags; the quest itself (final boss) can wait", start = 96984, q = "扰乱之心", qEn = "Heart of Disruption", map = 1416, z = "奥特兰克山脉", zEn = "Alterac Mountains", x = 9.2, y = 60.0 },
            }, Alliance = {
                { obj = "南海镇 使者雅克：接《令人担忧的请求》", objEn = "Envoy Jacques in Southshore: accept An Alarming Request", act = "接任务", actEn = "Accept", start = 92432, q = "令人担忧的请求", qEn = "An Alarming Request", map = 1424, z = "希尔斯布莱德丘陵", zEn = "Hillsbrad Foothills", x = 48.4, y = 60.2 },
                { obj = "去达拉然城外，交给大法师莫德拉的影像", objEn = "Go to the Image of Archmage Modera outside Dalaran and turn in", act = "从南海镇往北进奥特兰克山脉，达拉然门口有安东尼达斯塑像", actEn = "North from Southshore into Alterac; Antonidas' statue marks the gate", done = 92432, q = "令人担忧的请求", qEn = "An Alarming Request", map = 1416, z = "奥特兰克山脉", zEn = "Alterac Mountains", x = 9.2, y = 60.0 },
                { obj = "大法师莫德拉的影像：接《扰乱之心》= 拿到达拉然下水道钥匙", objEn = "Image of Archmage Modera: accepting Heart of Disruption gives the Dalaran Sewer Key", act = "联盟能走正门，钥匙只是给走下水道的队伍用", actEn = "Alliance can use the front gate; the key is only for sewer runs", start = 92458, q = "扰乱之心", qEn = "Heart of Disruption", map = 1416, z = "奥特兰克山脉", zEn = "Alterac Mountains", x = 9.2, y = 60.0 },
            } } },
    { key = "gate-brd-key", gate = true, item = 11000, keyName = "暗炉钥匙", keyNameEn = "Shadowforge Key", icon = "INV_Misc_Key_08", t = "暗炉钥匙", tEn = "Shadowforge Key", door = "黑石深渊主城区（暗炉城）/ 熔火之心捷径", doorEn = "Blackrock Depths inner city / Molten Core shortcut", minLv = 48, rec = { Alliance = 52, Horde = 52 }, recWhy = "黑石深渊 52–60；没有钥匙进不了暗炉城那一大段（皇帝 / 熔火之心传送门方向）", recWhyEn = "BRD is 52-60; without the key you can't enter the Shadowforge City half", gist = "黑石深渊必做：杀弗诺斯·达克维尔拿铁胆之锤，放到索瑞森神殿的雕像上换暗炉钥匙", gistEn = "Kill Fineous Darkvire for Ironfel, place it on the statue in the Shrine of Thaurissan for the Shadowforge Key", finalTxt = "把铁胆之锤放上雕像，拿暗炉钥匙", finalTxtEn = "Place Ironfel on the statue for the key", tips = {
            { "弗兰克罗恩·铸铁是鬼魂：要先死掉、灵魂状态才看得见（黑石山中间那座建筑上）", "Franclorn Forgewright is a ghost: you must be dead to see him (central structure in Blackrock Mountain)" },
            { "钥匙在钥匙环里也算有（游戏内实测项）", "Keyring counts (to verify in game)" },
        }, sources = {
            "DungeonQuestData 3801 / 3802",
        }, steps = { Alliance = {
                { obj = "黑石山中间的建筑上：弗兰克罗恩·铸铁（鬼魂）接《黑铁的遗产》并听完", objEn = "Franclorn Forgewright (ghost) on the central structure: accept and finish Dark Iron Legacy", act = "先死一次，灵魂状态跑到雕像那里和他对话", actEn = "Die first, then talk to him as a ghost", done = 3801, q = "黑铁的遗产", qEn = "Dark Iron Legacy", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 29.0, y = 28.9, warn = "活着看不见他", warnEn = "Invisible while alive" },
                { obj = "黑石深渊：杀弗诺斯·达克维尔拿铁胆之锤，放到索瑞森神殿的雕像上", objEn = "BRD: kill Fineous Darkvire for Ironfel, place it on the statue in the Shrine of Thaurissan", act = "交任务 = 拿到暗炉钥匙", actEn = "Turning in gives the key", done = 3802, q = "黑铁的遗产", qEn = "Dark Iron Legacy", inst = true, need = {
                        { 10999, 1, "铁胆之锤", "Ironfel" },
                    }, z = "黑石深渊（副本内）", zEn = "Blackrock Depths (instance)" },
            }, Horde = {
                { obj = "黑石山中间的建筑上：弗兰克罗恩·铸铁（鬼魂）接《黑铁的遗产》并听完", objEn = "Franclorn Forgewright (ghost) on the central structure: accept and finish Dark Iron Legacy", act = "先死一次，灵魂状态跑到雕像那里和他对话", actEn = "Die first, then talk to him as a ghost", done = 3801, q = "黑铁的遗产", qEn = "Dark Iron Legacy", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 29.0, y = 28.9, warn = "活着看不见他", warnEn = "Invisible while alive" },
                { obj = "黑石深渊：杀弗诺斯·达克维尔拿铁胆之锤，放到索瑞森神殿的雕像上", objEn = "BRD: kill Fineous Darkvire for Ironfel, place it on the statue in the Shrine of Thaurissan", act = "交任务 = 拿到暗炉钥匙", actEn = "Turning in gives the key", done = 3802, q = "黑铁的遗产", qEn = "Dark Iron Legacy", inst = true, need = {
                        { 10999, 1, "铁胆之锤", "Ironfel" },
                    }, z = "黑石深渊（副本内）", zEn = "Blackrock Depths (instance)" },
            } } },
    { key = "gate-molten-core", gate = true, icon = "Spell_Fire_Incinerate", t = "熔火之心调和", tEn = "Molten Core attunement", door = "熔火之心（从黑石山洛索斯·天痕处直接传送）", doorEn = "Molten Core (teleport from Lothos Riftwaker)", minLv = 55, rec = { Alliance = 58, Horde = 58 }, opens = "2026-12-10", recWhy = "团本 12-10 开放，可以先做；做完后能在黑石山找洛索斯直接传送进熔火之心", recWhyEn = "Raids open 12-10, you can do it early; afterwards Lothos teleports you into Molten Core", gist = "熔火之心调和：去黑石深渊熔火之心传送门附近拿一块熔火碎片", gistEn = "Grab a Core Fragment near the Molten Core portal in BRD", finalTxt = "回黑石山交给洛索斯·天痕", finalTxtEn = "Return to Lothos Riftwaker", tips = {
            { "熔火碎片在黑石深渊里熔火之心传送门旁边，从黑石深渊后半段走（要暗炉钥匙或从监狱那条路绕）", "The fragment sits by the MC portal deep in BRD" },
        }, sources = {
            "DungeonQuestData 7848",
        }, steps = { Alliance = {
                { obj = "黑石山：洛索斯·天痕 接《熔火之心的传送门》", objEn = "Lothos Riftwaker in Blackrock Mountain: accept Attunement to the Core", act = "接任务", actEn = "Accept", start = 7848, q = "熔火之心的传送门", qEn = "Attunement to the Core", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 26.4, y = 24.6 },
                { obj = "黑石深渊：熔火之心传送门旁边拿熔火碎片", objEn = "BRD: grab the Core Fragment by the Molten Core portal", act = "在副本深处", actEn = "Deep inside the instance", inst = true, need = {
                        { 18412, 1, "熔火碎片", "Core Fragment" },
                    }, z = "黑石深渊（副本内）", zEn = "Blackrock Depths (instance)" },
                { obj = "回黑石山交给洛索斯·天痕", objEn = "Turn in to Lothos Riftwaker", act = "交任务 = 调和完成", actEn = "Turn in to finish", done = 7848, q = "熔火之心的传送门", qEn = "Attunement to the Core", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 26.4, y = 24.6 },
            }, Horde = {
                { obj = "黑石山：洛索斯·天痕 接《熔火之心的传送门》", objEn = "Lothos Riftwaker in Blackrock Mountain: accept Attunement to the Core", act = "接任务", actEn = "Accept", start = 7848, q = "熔火之心的传送门", qEn = "Attunement to the Core", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 26.4, y = 24.6 },
                { obj = "黑石深渊：熔火之心传送门旁边拿熔火碎片", objEn = "BRD: grab the Core Fragment by the Molten Core portal", act = "在副本深处", actEn = "Deep inside the instance", inst = true, need = {
                        { 18412, 1, "熔火碎片", "Core Fragment" },
                    }, z = "黑石深渊（副本内）", zEn = "Blackrock Depths (instance)" },
                { obj = "回黑石山交给洛索斯·天痕", objEn = "Turn in to Lothos Riftwaker", act = "交任务 = 调和完成", actEn = "Turn in to finish", done = 7848, q = "熔火之心的传送门", qEn = "Attunement to the Core", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 26.4, y = 24.6 },
            } } },
    { key = "gate-ubrs-seal", gate = true, item = 12344, keyName = "晋升印章", keyNameEn = "Seal of Ascension", icon = "INV_Jewelry_Ring_01", t = "晋升印章", tEn = "Seal of Ascension", door = "黑石塔上层", doorEn = "Upper Blackrock Spire", minLv = 55, rec = { Alliance = 58, Horde = 58 }, recWhy = "进黑石塔上层要队里有人戴晋升印章（全队一枚即可）", recWhyEn = "One Seal of Ascension per group opens UBRS", gist = "黑石塔上层的门：下层三将军各掉一颗宝钻 + 原始印章，再去尘泥沼泽让埃博斯塔夫用龙火锻造", gistEn = "Three gems from LBRS bosses + the Unadorned Seal, then have Emberstrife forge it in Dustwallow", finalTxt = "回黑石塔下层交给维埃兰", finalTxtEn = "Turn in to Vaelan in LBRS", tips = {
            { "三颗宝钻：欧莫克大王（尖石）、指挥官沃恩（燃棘）、维姆萨拉克（血斧）；原始印章是下层小怪掉的", "Gems: Highlord Omokk (Spirestone), War Master Voone (Smolderthorn), Overlord Wyrmthalak (Bloodaxe); the Unadorned Seal drops from LBRS trash" },
            { "锻造那步要组队：埃博斯塔夫血量压到 10% 以下再用龙能宝珠", "The forging step needs a group: get Emberstrife under 10% first" },
        }, sources = {
            "DungeonQuestData 4742 / 4743",
        }, steps = { Alliance = {
                { obj = "黑石塔下层：裂盾渗透者（维埃兰）接《晋升印章》", objEn = "LBRS: Vaelan (Scarshield Infiltrator) - accept Seal of Ascension", act = "副本门口附近", actEn = "Near the instance entrance", start = 4742, q = "晋升印章", qEn = "Seal of Ascension", inst = true, z = "黑石塔下层（副本内）", zEn = "Lower Blackrock Spire (instance)" },
                { obj = "集齐三颗宝钻 + 原始晋升印章，交给维埃兰", objEn = "Collect the three gems + Unadorned Seal and turn in to Vaelan", act = "三个将军各一颗", actEn = "One gem per boss", done = 4742, q = "晋升印章", qEn = "Seal of Ascension", inst = true, need = {
                        { 12336, 1, "尖石宝钻", "Gemstone of Spirestone" },
                        { 12335, 1, "燃棘宝钻", "Gemstone of Smolderthorn" },
                        { 12337, 1, "血斧宝钻", "Gemstone of Bloodaxe" },
                        { 12219, 1, "原始晋升印章", "Unadorned Seal of Ascension" },
                    }, z = "黑石塔下层（副本内）", zEn = "Lower Blackrock Spire (instance)" },
                { obj = "尘泥沼泽：让埃博斯塔夫用龙火锻造印章", objEn = "Dustwallow Marsh: have Emberstrife forge the seal", act = "埃博斯塔夫在龙巢最南边", actEn = "Emberstrife is at the south end of the Wyrmbog", map = 1445, z = "尘泥沼泽", zEn = "Dustwallow Marsh", x = 56.6, y = 87.6, need = {
                        { 12324, 1, "铸造好的晋升印章", "Forged Seal of Ascension" },
                    }, warn = "精英巨龙，要组队", warnEn = "Elite dragon, bring a group" },
                { obj = "回黑石塔下层交给维埃兰 = 拿到晋升印章", objEn = "Back to Vaelan in LBRS for the Seal of Ascension", act = "交任务", actEn = "Turn in", done = 4743, q = "晋升印章", qEn = "Seal of Ascension", inst = true, z = "黑石塔下层（副本内）", zEn = "Lower Blackrock Spire (instance)" },
            }, Horde = {
                { obj = "黑石塔下层：裂盾渗透者（维埃兰）接《晋升印章》", objEn = "LBRS: Vaelan (Scarshield Infiltrator) - accept Seal of Ascension", act = "副本门口附近", actEn = "Near the instance entrance", start = 4742, q = "晋升印章", qEn = "Seal of Ascension", inst = true, z = "黑石塔下层（副本内）", zEn = "Lower Blackrock Spire (instance)" },
                { obj = "集齐三颗宝钻 + 原始晋升印章，交给维埃兰", objEn = "Collect the three gems + Unadorned Seal and turn in to Vaelan", act = "三个将军各一颗", actEn = "One gem per boss", done = 4742, q = "晋升印章", qEn = "Seal of Ascension", inst = true, need = {
                        { 12336, 1, "尖石宝钻", "Gemstone of Spirestone" },
                        { 12335, 1, "燃棘宝钻", "Gemstone of Smolderthorn" },
                        { 12337, 1, "血斧宝钻", "Gemstone of Bloodaxe" },
                        { 12219, 1, "原始晋升印章", "Unadorned Seal of Ascension" },
                    }, z = "黑石塔下层（副本内）", zEn = "Lower Blackrock Spire (instance)" },
                { obj = "尘泥沼泽：让埃博斯塔夫用龙火锻造印章", objEn = "Dustwallow Marsh: have Emberstrife forge the seal", act = "埃博斯塔夫在龙巢最南边", actEn = "Emberstrife is at the south end of the Wyrmbog", map = 1445, z = "尘泥沼泽", zEn = "Dustwallow Marsh", x = 56.6, y = 87.6, need = {
                        { 12324, 1, "铸造好的晋升印章", "Forged Seal of Ascension" },
                    }, warn = "精英巨龙，要组队", warnEn = "Elite dragon, bring a group" },
                { obj = "回黑石塔下层交给维埃兰 = 拿到晋升印章", objEn = "Back to Vaelan in LBRS for the Seal of Ascension", act = "交任务", actEn = "Turn in", done = 4743, q = "晋升印章", qEn = "Seal of Ascension", inst = true, z = "黑石塔下层（副本内）", zEn = "Lower Blackrock Spire (instance)" },
            } } },
    { key = "gate-onyxia-a", gate = true, item = 16309, keyName = "龙火护符", keyNameEn = "Drakefire Amulet", icon = "INV_Jewelry_Talisman_11", t = "奥妮克希亚调和（联盟）", tEn = "Onyxia attunement (Alliance)", door = "奥妮克希亚的巢穴", doorEn = "Onyxia's Lair", minLv = 50, rec = { Alliance = 55 }, opens = "2026-12-10", recWhy = "《无限》奥妮克希亚保留调和、不是账号共享；中段要打黑石深渊，收尾要打黑石塔上层（60 级）", recWhyEn = "Forever keeps the attunement (not account-wide); BRD mid-way, UBRS at the end (60)", gist = "联盟龙火护符：燃烧平原 → 赤脊山 → 暴风城 → 黑石深渊救温德索尔 → 暴风城揭穿普瑞斯托女士 → 冬泉谷 → 黑石塔上层", gistEn = "Burning Steppes, Redridge, Stormwind, rescue Windsor in BRD, unmask Lady Prestor, Winterspring, UBRS", finalTxt = "把黑龙勇士之血交给哈尔琳拿龙火护符", finalTxtEn = "Bring the Blood to Haleh for the Drakefire Amulet", tips = {
            { "温德索尔护送（冲破牢笼）一路有精英，别掉线；失败了去黑石深渊重新接", "The Windsor escort is long and full of elites; don't disconnect" },
            { "暴风城护送雷吉纳德·温德索尔进城：全程别离他太远", "Stay close to Reginald Windsor on the Stormwind escort" },
            { "黑龙勇士之血：黑石塔上层达基萨斯将军掉", "Blood of the Black Dragon Champion drops from General Drakkisath (UBRS)" },
        }, sources = {
            "DungeonQuestData 4182–6502",
            "warcrafttavern.com（调和保留）",
        }, steps = { Alliance = {
                { obj = "燃烧平原 摩根的岗哨：赫林迪斯·河角《黑龙的威胁》（杀龙人）", objEn = "Helendis Riverhorn at Morgan's Vigil: Dragonkin Menace", act = "接 + 交", actEn = "Accept and turn in", done = 4182, q = "黑龙的威胁", qEn = "Dragonkin Menace", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 85.6, y = 69.0 },
                { obj = "赤脊山 湖畔镇：所罗门镇长《真正的主人》", objEn = "Magistrate Solomon in Lakeshire: The True Masters", done = 4183, q = "真正的主人", qEn = "The True Masters", map = 1433, z = "赤脊山", zEn = "Redridge Mountains", x = 24.9, y = 44.2 },
                { obj = "暴风城 王座：伯瓦尔·弗塔根公爵", objEn = "Highlord Bolvar Fordragon in Stormwind Keep", done = 4184, q = "真正的主人", qEn = "The True Masters", map = 1453, z = "暴风城", zEn = "Stormwind City", x = 80.0, y = 38.4 },
                { obj = "暴风城：和普瑞斯托女士谈完回伯瓦尔", objEn = "Speak with Lady Prestor, back to Bolvar", done = 4185, q = "真正的主人", qEn = "The True Masters", map = 1453, z = "暴风城", zEn = "Stormwind City", x = 80.0, y = 38.4 },
                { obj = "回赤脊山所罗门镇长", objEn = "Back to Magistrate Solomon", done = 4186, q = "真正的主人", qEn = "The True Masters", map = 1433, z = "赤脊山", zEn = "Redridge Mountains", x = 24.9, y = 44.2 },
                { obj = "燃烧平原：麦克斯韦尔元帅", objEn = "Marshal Maxwell in Burning Steppes", done = 4223, q = "真正的主人", qEn = "The True Masters", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 84.6, y = 68.8 },
                { obj = "燃烧平原：找衣衫褴褛的约翰，回麦克斯韦尔", objEn = "Find Ragged John, back to Maxwell", done = 4224, q = "真正的主人", qEn = "The True Masters", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 84.6, y = 68.8 },
                { obj = "黑石深渊：找到温德索尔元帅", objEn = "BRD: find Marshal Windsor", act = "监狱区", actEn = "Detention block", done = 4241, q = "温德索尔元帅", qEn = "Marshal Windsor", inst = true, z = "黑石深渊（副本内）", zEn = "Blackrock Depths (instance)" },
                { obj = "回燃烧平原麦克斯韦尔《被遗弃的希望》", objEn = "Back to Maxwell: Abandoned Hope", done = 4242, q = "被遗弃的希望", qEn = "Abandoned Hope", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 84.6, y = 68.8 },
                { obj = "黑石深渊：小怪掉「弄皱的便笺」，交给温德索尔", objEn = "BRD: a Crumpled Up Note drops; give it to Windsor", done = 4264, q = "弄皱的便笺", qEn = "A Crumpled Up Note", inst = true, need = {
                        { 11446, 1, "弄皱的便笺", "A Crumpled Up Note" },
                    }, z = "黑石深渊（副本内）", zEn = "Blackrock Depths (instance)" },
                { obj = "黑石深渊：两份遗失的情报（傀儡统帅阿格曼奇 / 安格弗将军），交给温德索尔", objEn = "BRD: both pieces of lost intel (Argelmach / Angerforge) to Windsor", done = 4282, q = "一丝希望", qEn = "A Shred of Hope", inst = true, need = {
                        { 11464, 1, "温德索尔元帅遗失的情报", "Marshal Windsor's Lost Information" },
                        { 11465, 1, "温德索尔元帅遗失的情报", "Marshal Windsor's Lost Information" },
                    }, z = "黑石深渊（副本内）", zEn = "Blackrock Depths (instance)" },
                { obj = "黑石深渊：护送温德索尔越狱，回燃烧平原交麦克斯韦尔", objEn = "BRD: escort Windsor out (Jail Break!), turn in to Maxwell", done = 4322, q = "冲破牢笼！", qEn = "Jail Break!", map = 1428, z = "燃烧平原", zEn = "Burning Steppes", x = 84.6, y = 68.8, warn = "长护送，精英多", warnEn = "Long escort with elites" },
                { obj = "暴风城门口：雷吉纳德·温德索尔《集合在暴风城》", objEn = "Reginald Windsor at the Stormwind gates: Stormwind Rendezvous", done = 6402, q = "集合在暴风城", qEn = "Stormwind Rendezvous", map = 1429, z = "艾尔文森林", zEn = "Elwynn Forest", x = 32.0, y = 49.2 },
                { obj = "护送雷吉纳德进城揭穿普瑞斯托女士，交给伯瓦尔", objEn = "Escort Reginald and unmask Lady Prestor, turn in to Bolvar", done = 6403, q = "潜藏者", qEn = "The Great Masquerade", map = 1453, z = "暴风城", zEn = "Stormwind City", x = 80.0, y = 38.4 },
                { obj = "冬泉谷 麦索瑞尔：哈尔琳《巨龙之眼》", objEn = "Haleh atop Mazthoril, Winterspring: The Dragon's Eye", done = 6501, q = "巨龙之眼", qEn = "The Dragon's Eye", map = 1452, z = "冬泉谷", zEn = "Winterspring", x = 54.4, y = 51.2 },
                { obj = "黑石塔上层拿黑龙勇士之血，交给哈尔琳", objEn = "Get the Blood of the Black Dragon Champion in UBRS, turn in to Haleh", done = 6502, q = "龙火护符", qEn = "Drakefire Amulet", map = 1452, z = "冬泉谷", zEn = "Winterspring", x = 54.4, y = 51.2, need = {
                        { 16663, 1, "黑龙勇士之血", "Blood of the Black Dragon Champion" },
                    } },
            } } },
    { key = "gate-onyxia-h", gate = true, item = 16309, keyName = "龙火护符", keyNameEn = "Drakefire Amulet", icon = "INV_Jewelry_Talisman_11", t = "奥妮克希亚调和（部落）", tEn = "Onyxia attunement (Horde)", door = "奥妮克希亚的巢穴", doorEn = "Onyxia's Lair", minLv = 55, rec = { Horde = 58 }, opens = "2026-12-10", recWhy = "《无限》奥妮克希亚保留调和、不是账号共享；要打黑石塔下层 / 上层，三颗龙骨要组队打精英幼龙", recWhyEn = "Forever keeps the attunement; LBRS / UBRS plus four elite drakes", gist = "部落龙火护符：荒芜之地高图斯 → 萨尔 → 黑石塔上层雷德 → 雷克萨 → 麦兰达 → 埃博斯塔夫 → 四个龙骨试炼 → 黑龙勇士之血", gistEn = "Gorgoth, Thrall, Rend (UBRS), Rexxar, Myranda, Emberstrife, the Tests of Skulls, then the Blood", finalTxt = "把黑龙勇士之血交给雷克萨拿龙火护符", finalTxtEn = "Bring the Blood to Rexxar for the Drakefire Amulet", tips = {
            { "雷克萨在千针石林—菲拉斯之间来回巡逻，地图点是大概位置", "Rexxar patrols between Feralas and Desolace; the map pin is approximate" },
            { "三颗龙骨（斯克瑞尔 冬泉谷 / 索姆努斯 悲伤沼泽 / 克罗纳里斯 塔纳利斯）可以并行，再加湿地的埃克托兹", "The three skulls can be done in any order, plus Axtroz in the Wetlands" },
            { "黑色龙人的眼球要 20 个，黑石塔上层的龙人掉", "20 Black Dragonspawn Eyes from UBRS" },
        }, sources = {
            "DungeonQuestData 4903–6602",
            "warcrafttavern.com（调和保留）",
        }, steps = { Horde = {
                { obj = "荒芜之地：军官高图斯《高图斯的命令》—— 黑石塔下层三首领 + 重要的黑石文件", objEn = "Warlord Goretooth: kill three LBRS bosses + Important Blackrock Documents", done = 4903, q = "高图斯的命令", qEn = "Warlord's Command", map = 1418, z = "荒芜之地", zEn = "Badlands", x = 5.8, y = 47.4, need = {
                        { 12562, 1, "重要的黑石文件", "Important Blackrock Documents" },
                    } },
                { obj = "奥格瑞玛：萨尔《伊崔格的智慧》", objEn = "Thrall in Orgrimmar: Eitrigg's Wisdom", done = 4941, q = "伊崔格的智慧", qEn = "Eitrigg's Wisdom", map = 1454, z = "奥格瑞玛", zEn = "Orgrimmar", x = 32.0, y = 37.8 },
                { obj = "黑石塔上层：雷德·黑手的头颅交给萨尔", objEn = "UBRS: Rend Blackhand's head to Thrall", done = 4974, q = "为部落而战！", qEn = "For The Horde!", map = 1454, z = "奥格瑞玛", zEn = "Orgrimmar", x = 32.0, y = 37.8, need = {
                        { 12630, 1, "雷德·黑手的头颅", "Head of Rend Blackhand" },
                    } },
                { obj = "萨尔《风吹来的消息》", objEn = "Thrall: What the Wind Carries", done = 6566, q = "风吹来的消息", qEn = "What the Wind Carries", map = 1454, z = "奥格瑞玛", zEn = "Orgrimmar", x = 32.0, y = 37.8 },
                { obj = "菲拉斯：找雷克萨", objEn = "Find Rexxar in Feralas", done = 6567, q = "部落的勇士", qEn = "The Champion of the Horde", map = 1444, z = "菲拉斯", zEn = "Feralas", x = 45.2, y = 2.6, warn = "他在巡逻", warnEn = "He patrols" },
                { obj = "西瘟疫之地 安多哈尔：巫女麦兰达", objEn = "Myranda the Hag in Western Plaguelands", done = 6568, q = "幻术的欺诈", qEn = "The Testament of Rexxar", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 50.8, y = 77.8 },
                { obj = "黑石塔上层：20 个黑色龙人的眼球交给麦兰达", objEn = "UBRS: 20 Black Dragonspawn Eyes to Myranda", done = 6569, q = "黑龙幻象", qEn = "Oculus Illusions", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 50.8, y = 77.8, need = {
                        { 16786, 20, "黑色龙人的眼球", "Black Dragonspawn Eye" },
                    } },
                { obj = "尘泥沼泽 龙巢：用幻象找埃博斯塔夫", objEn = "Dustwallow Wyrmbog: meet Emberstrife in disguise", done = 6570, q = "埃博斯塔夫", qEn = "Emberstrife", map = 1445, z = "尘泥沼泽", zEn = "Dustwallow Marsh", x = 56.6, y = 87.6 },
                { obj = "三个龙骨试炼：斯克瑞尔 / 索姆努斯 / 克罗纳里斯的头骨交给埃博斯塔夫", objEn = "Tests of Skulls: Scryer, Somnus, Chronalis to Emberstrife", act = "三个可以按任意顺序", actEn = "Any order", map = 1445, z = "尘泥沼泽", zEn = "Dustwallow Marsh", x = 56.7, y = 87.7, doneAll = { 6582, 6583, 6584 }, q = "龙骨试炼 ×3", qEn = "The Test of Skulls x3", warn = "都是精英幼龙，要组队", warnEn = "Elite drakes, group up" },
                { obj = "湿地：埃克托兹的头骨交给埃博斯塔夫", objEn = "Wetlands: Axtroz's skull to Emberstrife", done = 6585, q = "龙骨试炼，埃克托兹", qEn = "The Test of Skulls, Axtroz", map = 1445, z = "尘泥沼泽", zEn = "Dustwallow Marsh", x = 56.6, y = 87.6 },
                { obj = "回菲拉斯找雷克萨《晋升……》", objEn = "Back to Rexxar: Ascension...", done = 6601, q = "晋升……", qEn = "Ascension...", map = 1444, z = "菲拉斯", zEn = "Feralas", x = 45.2, y = 2.6 },
                { obj = "黑石塔上层拿黑龙勇士之血，交给雷克萨", objEn = "Get the Blood of the Black Dragon Champion in UBRS, turn in to Rexxar", done = 6602, q = "黑龙勇士之血", qEn = "Blood of the Black Dragon Champion", map = 1444, z = "菲拉斯", zEn = "Feralas", x = 45.2, y = 2.6, need = {
                        { 16663, 1, "黑龙勇士之血", "Blood of the Black Dragon Champion" },
                    } },
            } } },
    { key = "gate-bwl", gate = true, icon = "INV_Misc_Head_Dragon_Black", t = "黑翼之巢调和", tEn = "Blackwing Lair attunement", door = "黑翼之巢", doorEn = "Blackwing Lair", minLv = 58, rec = { Alliance = 60, Horde = 60 }, opens = "2026-12-10", recWhy = "团本开放后要打；在黑石塔上层达基萨斯将军身后摸烙印", recWhyEn = "Touch Drakkisath's Brand behind the general in UBRS", gist = "黑翼之巢：裂盾军需官掉《黑手的命令》，去黑石塔上层达基萨斯身后摸烙印", gistEn = "Blackhand's Command drops from the Scarshield Quartermaster; touch Drakkisath's Brand in UBRS", finalTxt = "摸达基萨斯的烙印", finalTxtEn = "Touch Drakkisath's Brand", tips = {
            { "裂盾军需官在黑石山里、黑石塔下层入口附近的平台上（副本外）", "The Scarshield Quartermaster stands near the LBRS entrance, outside the instance" },
        }, sources = {
            "DungeonQuestData 7761",
        }, steps = { Alliance = {
                { obj = "黑石山：杀裂盾军需官拿《黑手的命令》并开始任务", objEn = "Blackrock Mountain: kill the Scarshield Quartermaster, start Blackhand's Command", act = "副本外，黑石塔下层入口附近", actEn = "Outside, near the LBRS entrance", start = 7761, q = "黑手的命令", qEn = "Blackhand's Command", inst = true, z = "黑石山", zEn = "Blackrock Mountain" },
                { obj = "黑石塔上层：打过达基萨斯将军，摸他身后的烙印", objEn = "UBRS: defeat General Drakkisath and touch the brand behind him", act = "交任务 = 调和完成", actEn = "Completes the attunement", done = 7761, q = "黑手的命令", qEn = "Blackhand's Command", inst = true, z = "黑石塔上层（副本内）", zEn = "Upper Blackrock Spire (instance)" },
            }, Horde = {
                { obj = "黑石山：杀裂盾军需官拿《黑手的命令》并开始任务", objEn = "Blackrock Mountain: kill the Scarshield Quartermaster, start Blackhand's Command", act = "副本外，黑石塔下层入口附近", actEn = "Outside, near the LBRS entrance", start = 7761, q = "黑手的命令", qEn = "Blackhand's Command", inst = true, z = "黑石山", zEn = "Blackrock Mountain" },
                { obj = "黑石塔上层：打过达基萨斯将军，摸他身后的烙印", objEn = "UBRS: defeat General Drakkisath and touch the brand behind him", act = "交任务 = 调和完成", actEn = "Completes the attunement", done = 7761, q = "黑手的命令", qEn = "Blackhand's Command", inst = true, z = "黑石塔上层（副本内）", zEn = "Upper Blackrock Spire (instance)" },
            } } },
    { key = "gate-scholo-key", gate = true, item = 13704, keyName = "骷髅钥匙", keyNameEn = "Skeleton Key", icon = "INV_Misc_Key_11", t = "通灵学院骷髅钥匙", tEn = "Scholomance Skeleton Key", door = "通灵学院", doorEn = "Scholomance", minLv = 52, rec = { Alliance = 58, Horde = 58 }, recWhy = "通灵学院要骷髅钥匙开门（全队一把即可，也可以盗贼开锁）", recWhyEn = "Scholomance needs the Skeleton Key (one per group, or a rogue)", gist = "通灵学院的门：西瘟疫前置 → 骸骨碎片 → 加基森模具 → 火羽山浇铸 → 安多哈尔阿拉基 → 骷髅钥匙", gistEn = "WPL prequests, Skeletal Fragments, the Gadgetzan mold, Fire Plume Ridge, Araj, then the Skeleton Key", finalTxt = "交任务拿骷髅钥匙", finalTxtEn = "Turn in for the Skeleton Key", tips = {
            { "身上有骷髅钥匙（含钥匙环）就算门已开，哪怕最后一个任务名在《无限》里有变化", "Holding the Skeleton Key counts as done" },
        }, sources = {
            "classicdb.ch/?quest=5533 / 5803 / 838 / 5804",
            "warcraft.wiki.gg The_Key_to_Scholomance_quest_chain",
            "DungeonQuestData 5505 / 5511",
        }, steps = { Alliance = {
                { obj = "西瘟疫之地 冰风岗：指挥官瓦罗菲斯特《扫清道路》（哀伤之丘杀剥皮者 / 食尸鬼）", objEn = "Chillwind Camp: Commander Valorfist - Clear the Way (Sorrow Hill)", act = "哀伤之丘在冰风岗东南（约 50, 78）", actEn = "Sorrow Hill is southeast of the camp (about 50, 78)", done = 5092, q = "扫清道路", qEn = "Clear the Way", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 42.7, y = 84.0, via = { 50.0, 78.0 } },
                { obj = "安多哈尔四座哨塔插信号火炬，回去交任务《标记哨塔》", objEn = "Mark the four Andorhal watchtowers with the beacon torch, turn in", act = "安多哈尔在西瘟疫中部（约 44, 68）", actEn = "Andorhal is central WPL (about 44, 68)", done = 5097, q = "标记哨塔", qEn = "All Along the Watchtowers", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 42.7, y = 84.0, via = { 44.0, 68.0 } },
                { obj = "接《通灵学院》，交给化学家阿尔比顿", objEn = "Scholomance: turn in to Alchemist Arbington", done = 5533, q = "通灵学院", qEn = "Scholomance", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 42.6, y = 83.8 },
                { obj = "安多哈尔骷髅掉 15 个骸骨碎片，交给化学家阿尔比顿", objEn = "15 Skeletal Fragments from Andorhal skeletons to Alchemist Arbington", done = 5537, q = "骸骨碎片", qEn = "Skeletal Fragments", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 42.6, y = 83.8, need = {
                        { 14619, 15, "骸骨碎片", "Skeletal Fragments" },
                    } },
                { obj = "塔纳利斯 加基森：克林科·古德斯迪尔买骷髅钥匙模具（15 金）", objEn = "Gadgetzan: buy the Skeleton Key Mold from Krinkle Goodsteel (15g)", act = "提前带够钱", actEn = "Bring the gold", done = 5538, q = "昂贵的模具", qEn = "Mold Rhymes With...", map = 1446, z = "塔纳利斯", zEn = "Tanaris", x = 51.5, y = 28.8 },
                { obj = "安戈洛 火羽山：带 2 块瑟银锭把模具倒进岩浆湖，回去交给化学家阿尔比顿", objEn = "Fire Plume Ridge: pour the mold (2 Thorium Bars) into the lava, back to Alchemist Arbington", act = "火羽山在安戈洛中间（约 50, 46），小心火元素和火焰行者", actEn = "Fire Plume Ridge is central Un'Goro (about 50, 46)", done = 5801, q = "火羽山", qEn = "Fire Plume Forged", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 42.6, y = 83.8, need = {
                        { 12359, 2, "瑟银锭", "Thorium Bar" },
                    }, via = { 50.0, 46.0 } },
                { obj = "安多哈尔：组队杀召唤者阿拉基，拿阿拉基的圣甲虫交给化学家阿尔比顿", objEn = "Andorhal: kill Araj the Summoner (group) for Araj's Scarab, to Alchemist Arbington", done = 5803, q = "阿拉基的圣甲虫", qEn = "Araj's Scarab", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 42.6, y = 83.8, need = {
                        { 14610, 1, "阿拉基的圣甲虫", "Araj's Scarab" },
                    }, warn = "精英，要组队", warnEn = "Elite, bring a group" },
                { obj = "交《通灵学院的钥匙》= 拿到骷髅钥匙", objEn = "The Key to Scholomance: receive the Skeleton Key", done = 5505, q = "通灵学院的钥匙", qEn = "The Key to Scholomance", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 42.6, y = 83.8 },
            }, Horde = {
                { obj = "提瑞斯法 亡灵壁垒：高级执行官德灵顿《误导血色十字军》（烧掉血色指挥帐篷、插天灾战旗）", objEn = "The Bulwark: High Executor Derrington - Scarlet Diversions", act = "血色指挥帐篷在西瘟疫费尔斯通农场和达尔松之泪中间（约 40, 52）", actEn = "The tent is between Felstone Field and Dalson's Tears (about 40, 52)", done = 5096, q = "误导血色十字军", qEn = "Scarlet Diversions", map = 1422, z = "西瘟疫之地", zEn = "Western Plaguelands", x = 40.0, y = 52.0 },
                { obj = "安多哈尔四座哨塔插信号火炬，回去交任务《标记哨塔》", objEn = "Mark the four Andorhal watchtowers with the beacon torch, turn in", act = "安多哈尔在西瘟疫中部（约 44, 68）", actEn = "Andorhal is central WPL (about 44, 68)", done = 5098, q = "标记哨塔", qEn = "All Along the Watchtowers", map = 1420, z = "提瑞斯法林地", zEn = "Tirisfal Glades", x = 83.2, y = 68.1, via = { 44.0, 68.0 } },
                { obj = "接《通灵学院》，交给药剂师迪瑟斯", objEn = "Scholomance: turn in to Apothecary Dithers", done = 838, q = "通灵学院", qEn = "Scholomance", map = 1420, z = "提瑞斯法林地", zEn = "Tirisfal Glades", x = 83.2, y = 69.2 },
                { obj = "安多哈尔骷髅掉 15 个骸骨碎片，交给药剂师迪瑟斯", objEn = "15 Skeletal Fragments from Andorhal skeletons to Apothecary Dithers", done = 964, q = "骸骨碎片", qEn = "Skeletal Fragments", map = 1420, z = "提瑞斯法林地", zEn = "Tirisfal Glades", x = 83.2, y = 69.2, need = {
                        { 14619, 15, "骸骨碎片", "Skeletal Fragments" },
                    } },
                { obj = "塔纳利斯 加基森：克林科·古德斯迪尔买骷髅钥匙模具（15 金）", objEn = "Gadgetzan: buy the Skeleton Key Mold from Krinkle Goodsteel (15g)", act = "提前带够钱", actEn = "Bring the gold", done = 5514, q = "昂贵的模具", qEn = "Mold Rhymes With...", map = 1446, z = "塔纳利斯", zEn = "Tanaris", x = 51.5, y = 28.8 },
                { obj = "安戈洛 火羽山：带 2 块瑟银锭把模具倒进岩浆湖，回去交给药剂师迪瑟斯", objEn = "Fire Plume Ridge: pour the mold (2 Thorium Bars) into the lava, back to Apothecary Dithers", act = "火羽山在安戈洛中间（约 50, 46），小心火元素和火焰行者", actEn = "Fire Plume Ridge is central Un'Goro (about 50, 46)", done = 5802, q = "火羽山", qEn = "Fire Plume Forged", map = 1420, z = "提瑞斯法林地", zEn = "Tirisfal Glades", x = 83.2, y = 69.2, need = {
                        { 12359, 2, "瑟银锭", "Thorium Bar" },
                    }, via = { 50.0, 46.0 } },
                { obj = "安多哈尔：组队杀召唤者阿拉基，拿阿拉基的圣甲虫交给药剂师迪瑟斯", objEn = "Andorhal: kill Araj the Summoner (group) for Araj's Scarab, to Apothecary Dithers", done = 5804, q = "阿拉基的圣甲虫", qEn = "Araj's Scarab", map = 1420, z = "提瑞斯法林地", zEn = "Tirisfal Glades", x = 83.2, y = 69.2, need = {
                        { 14610, 1, "阿拉基的圣甲虫", "Araj's Scarab" },
                    }, warn = "精英，要组队", warnEn = "Elite, bring a group" },
                { obj = "交《通灵学院的钥匙》= 拿到骷髅钥匙", objEn = "The Key to Scholomance: receive the Skeleton Key", done = 5511, q = "通灵学院的钥匙", qEn = "The Key to Scholomance", map = 1420, z = "提瑞斯法林地", zEn = "Tirisfal Glades", x = 83.2, y = 69.2 },
            } } },
    { key = "gate-strat-key", gate = true, hint = true, item = 12382, keyName = "城市大门钥匙", keyNameEn = "Key to the City", icon = "INV_Misc_Key_03", t = "斯坦索姆城市大门钥匙", tEn = "Stratholme Key to the City", door = "斯坦索姆（侧门 / 服务入口）", doorEn = "Stratholme (service entrance)", minLv = 55, rec = { Alliance = 58, Horde = 58 }, gist = "没有任务：斯坦索姆里的巴瑟拉斯镇长掉，拿到后能从服务入口直接进", gistEn = "No quest: drops from Magistrate Barthilas inside Stratholme", src = "巴瑟拉斯镇长（斯坦索姆）", srcEn = "Magistrate Barthilas (Stratholme)" },
    { key = "gate-dm-key", gate = true, hint = true, item = 18249, keyName = "月牙钥匙", keyNameEn = "Crescent Key", icon = "INV_Misc_Key_10", t = "厄运之槌月牙钥匙", tEn = "Dire Maul Crescent Key", door = "厄运之槌北区 / 西区", doorEn = "Dire Maul North / West", minLv = 55, rec = { Alliance = 58, Horde = 58 }, gist = "没有任务：厄运之槌东区追普希林，打完掉月牙钥匙", gistEn = "No quest: chase Pusillin in Dire Maul East for the Crescent Key", src = "普希林（厄运之槌东区）", srcEn = "Pusillin (Dire Maul East)" },
}
