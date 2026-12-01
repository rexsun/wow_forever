-- 自动生成：scripts/gi_forever_bis_quest_chain.py，⛔别手改
-- 无限 60 级 BiS 任务奖励件的完整任务线（11-26 用户「点击都可以看到任务线才行」）：QuestieDB（Forever）沿前置任务往前追到头，按先后排好。
-- C 委任徽章行（11-27）：C12846<TAB>阵营:任务|…（A 联盟 / H 部落 / 空 = 两阵营通用）<TAB>同效果的 BiS 件（黎明之印 / 黎明符文：任务线面板下面按玩家阵营列委任徽章去哪接）
-- d = 一个长字符串，每行一条：I 物品行（阵营:任务,任务,…，A 联盟 / H 部落 / 空 = 都一样，最后一个任务奖励这件；「=物品」= 任务线同那件）· Q 任务行（任务等级、需要等级、中文名、英文名、接任务的人 N 行号、一句话目标中文 / 英文；英文同中文留空）· N 接任务的人行（中文 / 英文、地区中文 / 英文、坐标 7 字符 = uiMapID 3 + x*10 2 + y*10 2，base64url，没有留空）· O 任务说明行（中文 / 英文原文，悬停看全）
-- 插件 GearInsight_Forever_BisChain/BisChain.lua 点任务奖励件时才按行拆（ns.BisQuestChain）；QuestieDB 里没有的任务不在这里（照旧只写来源）。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.QuestChainData = { date = "2026-11-28", items = 217, quests = 285,
  d = [==[

C12846	A:5401|H:5405|:5503	13209,19812
I7515	:1953,1954,1955,1956,1957,1958
I9533	:2768
I9534	=9533
I9623	H:2841
I10751	:3520,3527,4787,3528
I11124	:1446
I11263	:1947,1949,1950,1951,1952
I11904	:3844,3845,3908,3909,3912,3913,3914,3941,3942,4084,4005,3961,3962
I11962	:4201
I12082	:3441,3442,3443,3452,3453,3454,3462,3463,3481,4022,4024
I12083	=12082
I12543	A:3702,3701,4341,4361,4362,4363
I12544	H:3906,3981,3982,4001,4002,4003,4004
I12545	=12544
I12548	=12543
I13209	:5212,5213
I13243	:5251,5262,5263,5264,5265
I13246	=13243
I13249	=13243
I13958	H:4903
I13959	=13958
I13961	=13958
I13962	=13958
I13963	=13958
I13965	H:4903,4941,4974
I13966	=13965
I13968	=13965
I15107	:1799,4961,4976,4975
I15108	:1799,4961,4976,4964
I15411	:5542,5543,5544,5742,5781,5845,5846,5848,5861,5862,5944
I15413	=15411
I15421	=15411
I15787	:5083,5084,5085,5086,5087,5121
I15789	:974,980,4842
I15805	:5382,5515,5384
I15806	=15805
I16058	=15411
I17044	:5122,5125
I17045	=17044
I17705	A:7065|H:7064
I17774	:7067
I18420	A:7461,7462|H:7461,7877
I18421	=18420
I18424	=18420
I18467	:7502
I18469	:7504
I18470	:7506
I18471	:7505
I18472	:7501
I18491	A:7494,7488|H:7492,7489
I19106	H:7181|A:7202
I19107	=19106
I19108	=19106
I19120	H:7862
I19121	H:7861
I19159	=19121
I19289	:7929
I19491	:7981
I19812	=13209
I19982	:8233,8234,8235,8236
I19984	=19982
I19990	:8254,8255,8256,8257
I19992	:8151,8153,8231,8232
I20035	:8250,8251,8252,8253
I20037	=20035
I20082	=19990
I20083	=19992
I20133	H:7667,8258
I20134	=20133
I20255	=19982
I20369	H:8410,8412,8413
I20503	=20369
I20505	A:8415,8414,8416,8418
I20512	=20505
I20517	:8423,8424,8425
I20521	=20517
I20530	:8419,8421,8422
I20534	=20530
I20536	=20530
I20716	:8304,8309,8310,8314,8315,8381
I20717	:8304,8309,8310,8314,8315,8379
I21316	:8461
I21318	:8464
I21995	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8959|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,9022
I21997	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,9006|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9013
I21998	A:8905,8922,8921,8924,8925,8928,8977,8937|H:8913,8923,8921,8924,8925,8928,8978,8944
I21999	=21997
I22013	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,9000|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9008
I22060	=22013
I22061	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8952|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,9017
I22065	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,9001|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9014
I22066	A:8905,8922,8921,8924,8925,8928,8977,8932|H:8913,8923,8921,8924,8925,8928,8978,8939
I22074	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,9005|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9012
I22076	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8958|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,9021
I22077	A:8905,8922,8921,8924,8925,8928,8977,8936|H:8913,8923,8921,8924,8925,8928,8978,8943
I22083	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,9003|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9009
I22084	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8955|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,9019
I22089	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,9002
I22096	H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957
I22097	H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9011
I22099	H:8913,8923,8921,8924,8925,8928,8978,8942
I22102	=22097
I22109	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,8999|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9007
I22149	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949
I22150	=22149
I22272	:9063,9052,9051,9053
I22274	=22272
I22458	=22272
I221344	:82084
I226772	A:8905,8922,8921,8924,8925,8928,8977,8926|H:8913,8923,8921,8924,8925,8928,8978,8927
I226774	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957
I226775	A:8905|H:8913
I226777	=226772
I226778	=226774
I226780	=226772
I226781	=226774
I226782	=226775
I226784	=226772
I226785	=226774
I226787	=226774
I226788	=226775
I226789	=226772
I226793	=226772
I226796	=226775
I226797	=226772
I226798	=226774
I226799	=226774
I226802	=226772
I226803	=226774
I226825	=22109
I226826	=226774
I226827	=226774
I226828	=226772
I226829	=22109
I226830	=226775
I226831	=226774
I226832	=226772
I226861	=226772
I226863	=226775
I226864	=226772
I226865	=226775
I226866	=226772
I226867	=226774
I226870	=226772
I226871	=226774
I226883	=226772
I226885	=226775
I226888	=226772
I226905	=226772
I226907	=226775
I226911	=226772
I226929	=226775
I226930	=226772
I226931	=226774
I226933	=226774
I226934	=226772
I226936	=226774
I226948	=226772
I226949	=226775
I226950	=226772
I226953	=226775
I226954	=226772
I226958	=226772
I226969	=226774
I226970	=226775
I226971	=226772
I226974	=226774
I226975	=226772
I226977	=226775
I226982	=226772
I226985	=226775
I226986	=226772
I226987	=226774
I226988	=226774
I226990	=226772
I226991	=226774
I227001	=226775
I227006	=226772
I227008	=226772
I227009	=226775
I227010	=226772
I227014	=226772
I227017	=226775
I227018	=226772
I227019	=226774
I227022	=226772
I260211	A:89015|H:91611
I260212	=260211
I260216	:92065
I260219	=260216
I263411	A:27,29,272,5061|H:26,28,30,31
I263412	H:1522
I270115	=11124
I270117	=10751
I270123	A:4128,4126|H:4133,4134
I270124	=18491
I270125	=18491
I270126	H:4122,4121,4132
I270225	=19120
I270275	A:2988,2989,2990,2991,2992,2993,2994
I270276	=270275
I275736	:96321,96131,92612,96209,95006,93773,96930,96931,96939,92317,96964,92335,92171,92500,90647,92169,92833,93848
I275737	=275736
I275740	=275736
I279831	A:95194,95196,95198,95262,95263,95264|H:95483
I279833	=279831
I279901	A:95790
I279902	H:97049
I279903	A:95924
I279904	H:95928
I279905	=279903
I279906	=279904
I279908	A:95925|H:95926
I279910	=279908
I279912	=279908
I279931	=279901
I279932	=279902
Q26	16	16	必修的课程	A Lesson to Learn	1	与月光林地永夜港的德迪利特·星焰谈一谈。	Speak with Dendrite Starblaze in the village of Nighthaven, Moonglade.
Q27	16	16	必修的课程	A Lesson to Learn	2	与月光林地永夜港的德迪利特·星焰谈一谈。	Speak with Dendrite Starblaze in the village of Nighthaven, Moonglade.
Q28	16	16	湖中试炼	Trial of the Lake	3	去找 塔加里 交任务	Go to Tajarri
Q29	16	16	湖中试炼	Trial of the Lake	3	去找 塔加里 交任务	Go to Tajarri
Q30	16	16	海狮试炼	Trial of the Sea Lion	4	寻找水兽耐力坠饰和水兽敏捷坠饰。与月光林地的居民谈一谈，找出这些东西可能被放在哪里。	Find the Half Pendant of Aquatic Agility and the Half Pendant of Aquatic Endurance. Speak with the residents of Moonglade to learn clues as to where these items may be located.
Q31	16	16	水栖形态	Aquatic Form	3	回到雷霆崖，让图拉克·符文图腾看看你的海狮坠饰。	Return to Thunder Bluff and show Turak Runetotem the Pendant of the Sea Lion.
Q272	16	16	海狮试炼	Trial of the Sea Lion	4	寻找水兽耐力坠饰和水兽敏捷坠饰。与月光林地的居民谈一谈，找出这些东西可能被放在哪里。	Find the Half Pendant of Aquatic Agility and the Half Pendant of Aquatic Endurance. Speak with the residents of Moonglade to learn clues as to where these items may be located.
Q974	55	51	究根问底	Finding the Source	5	安戈洛尔环形山的克拉兰克要你去找到火羽山中温度最高的地方。	Krakle in Un'Goro Crater wants you to find the hottest area of Fire Plume Ridge.
Q980	55	51	新的泉水	The New Springs	5	到冬泉谷去和多诺瓦·雪山谈一谈。	Travel to Winterspring and speak with Donova Snowden.
Q1446	53	38	预言者迦玛兰	Jammal'an the Prophet	6	辛特兰的阿塔莱流放者要你给他带回迦玛兰的头。	The Atal'ai Exile in The Hinterlands wants the Head of Jammal'an.
Q1522	10	10	火焰的召唤	Call of Fire	7	去贫瘠之地找到卡纳尔·菲斯。	Find Kranal Fiss in the Barrens.
Q1799	40	35	宝珠碎片	Fragments of the Orb of Orahil	8	在棘齿城外的塔里与梅纳拉的侍僧们谈话，选择自己修行的方式。	Speak to Menara's acolytes inside the tower above Ratchet and choose one of their paths to follow.
Q1947	38	30	沼泽之旅	Journey to the Marsh	9	和塔贝萨谈一谈。	Speak with Tabetha.
Q1949	38	30	隐藏的秘密	Hidden Secrets	10	和闪光平原的大法师提尔斯谈一谈。	Speak with Magus Tirth in the Shimmering Flats.
Q1950	30	30	解封咒语	Get the Scoop	11	找到提尔斯保险箱的解封咒语，然后向提尔斯复命。	Find the phrase to Tirth's strongbox, then return to Tirth.
Q1951	40	30	能量仪祭	Rituals of Power	11	将《能量仪祭》交给尘泥沼泽的塔贝萨。	Bring the book Rituals of Power to Tabetha in Dustwallow Marsh.
Q1952	40	30	法师的魔杖	Mage's Wand	10	等塔贝萨的仪式完成后，和她谈一谈。	Speak with Tabetha after her ritual.
Q1953	40	35	返回沼泽	Return to the Marsh	12	和塔贝萨谈一谈。	Speak with Tabetha.
Q1954	40	35	地狱火宝珠	The Infernal Orb	10	将一颗地狱火宝珠交给尘泥沼泽的塔贝萨。	Bring an Infernal Orb to Tabetha in Dustwallow Marsh.
Q1955	40	35	驱除魔鬼	The Exorcism	10	杀死宝珠之魔，然后与塔贝萨谈一谈。	Kill the Demon of the Orb, then speak with Tabetha.
Q1956	40	35	奥达曼的能量源	Power in Uldaman	10	找到一个黑曜石能量源，将其交给尘泥沼泽的塔贝萨。	Retrieve an Obsidian Power Source and bring it to Tabetha in Dustwallow Marsh.
Q1957	40	35	法力怒灵	Mana Surges	10	在限定时间内杀死12只法力怒灵。	Kill 12 Mana Surges in the allowed time limit.
Q1958	40	35	苍穹之力	Celestial Power	10	和 塔贝萨 对话交任务	Talk to Tabetha
Q2768	47	40	探水棒	Divino-matic Rod	13	把探水棒交给加基森的首席工程师沙克斯·比格维兹。	Bring the Divino-matic Rod to Chief Engineer Bilgewhizzle in Gadgetzan.
Q2841	35	25	设备之战	Rig Wars	14	从诺莫瑞根拿到钻探设备蓝图和麦克尼尔的保险箱密码，把它们交给奥格瑞玛的诺格。	Retrieve the Rig Blueprints and Thermaplugg's Safe Combination from Gnomeregan and bring them to Nogg in Orgrimmar.
Q2988	45	40	枯木巨魔的牢笼	Witherbark Cages	15	检查两个枯木巨魔村落里的笼子，然后向狮鹫管理员沙拉克·鹰斧回复。	Check the cages at the two Witherbark villages, then return to Gryphon Master Talonaxe.
Q2989	48	40	祖尔祭坛	The Altar of Zul	15	检查祖尔祭坛的顶部，然后向狮鹫管理员沙拉克·鹰斧报告。	Check the top of the Altar of Zul, then return to Gryphon Master Talonaxe.
Q2990	47	40	萨迪斯·格希德	Thadius Grimshade	15	将沙普比克的羽毛交给诅咒之地的萨迪斯·格希德。	Bring Sharpbeak's Feather to Thadius Grimshade in the Blasted Lands.
Q2991	47	40	耐克鲁姆的徽章	Nekrum's Medallion	16	将耐克鲁姆的徽章交给诅咒之地的萨迪斯·格希德。	Bring Nekrum's Medallion to Thadius Grimshade in the Blasted Lands.
Q2992	47	40	占卜	The Divination	16	等待萨迪斯完成占卜仪式。	Wait until Grimshade performs the ritual of divination.
Q2993	47	40	返回辛特兰	Return to the Hinterlands	16	与辛特兰的狮鹫管理员沙拉克·鹰斧谈一谈。	Speak with Gryphon Master Talonaxe.
Q2994	53	40	拯救沙普比克	Saving Sharpbeak	15	到辛萨罗山顶去，杀掉邪恶祭司海克斯，找到沙普比克笼子的钥匙，然后救出沙普比克。	Fight to the top of Jintha'Alor, kill Vile Priestess Hexx for the key to Sharpbeak's cage, and save Sharpbeak.
Q3441	48	40	神圣的惩戒	Divine Retribution	17	听卡拉然·温布雷讲述他的故事。	Listen as Kalaran Windblade tells his story.
Q3442	48	40	无瑕之焰	The Flawless Flame	17	收集4份烈焰之心和4份傀儡之油，然后把这些东西交给卡拉然·温布雷。	Collect 4 Hearts of Flame and 4 globes of Golem Oil and return the items to Kalaran Windblade.
Q3443	48	40	铸造火炬杆	Forging the Shaft	17	给卡拉然带去8把瑟银匕首。	Bring 8 Thorium Plated Daggers to Kalaran Windblade.
Q3452	50	40	烈焰之盒	The Flame's Casing	17	找到一个拉格纳罗斯符记，把它交给卡拉然·温布雷。	Find and return a Symbol of Ragnaros to Kalaran Windblade.
Q3453	50	40	惩戒火炬	The Torch of Retribution	17	等待卡拉然·温布雷完成惩戒火炬。	Wait for Kalaran Windblade to complete the Torch of Retribution.
Q3454	50	40	惩戒火炬	The Torch of Retribution	17	拿起惩戒火炬。	Take the Torch of Retribution.
Q3462	50	40	侍卫玛特拉克	Squire Maltrake	17	与侍卫玛特拉克谈一谈。	Speak with Squire Maltrake.
Q3463	52	40	烧掉它们！	Set Them Ablaze!	18	使用惩戒火炬点燃北部、南部、东部和西部的哨塔。	Set the North, South, East, and West Sentry Towers on fire by using the Torch of Retribution inside each of the buildings.
Q3481	50	40	打开箱子…	Trinkets...	19	打开箱子。	Open the chest.
Q3520	44	40	尖啸者的灵魂	Screecher Spirits	20	在菲拉斯捕获3个尖啸者的灵魂，然后回到热砂港的叶基亚那里去。	Capture the spirits of 3 screechers in Feralas, then return to Yeh'kinya in Steamwheedle Port.
Q3527	47	40	摩沙鲁的预言	The Prophecy of Mosh'aru	20	将第一块和第二块摩沙鲁石板交给塔纳利斯的叶基亚。	Bring the First and Second Mosh'aru Tablets to Yeh'kinya in Tanaris.
Q3528	53	40	神灵哈卡	The God Hakkar	20	将装满的哈卡之卵交给塔纳利斯的叶基亚。	Bring the Filled Egg of Hakkar to Yeh'kinya in Tanaris.
Q3701	54	50	索瑞森废墟	The Smoldering Ruins of Thaurissan	21	使用 索瑞森遗物	Use Thaurissan Relic
Q3702	54	50	索瑞森废墟	The Smoldering Ruins of Thaurissan	21	听皇家历史学家阿克瑟努斯讲述索瑞森的历史。	Listen to Royal Historian Archesonus recant the history of Thaurissan.
Q3844	52	47	无人知晓的秘密	It's a Secret to Everybody	22	在池塘附近查找与搁浅的小艇有关的线索。	Look around in the pond for a clue about who this wrecked raft may belong to.
Q3845	52	47	无人知晓的秘密	It's a Secret to Everybody	23	查看袋子里的东西，然后将它们交给物主。	Examine the items inside the pack and bring them to their owner.
Q3906	52	48	不和谐的烈焰	Disharmony of Flame	24	到黑石山脉的采石场去干掉征服者派隆，然后向桑德哈特回报。	Travel to the quarry in Blackrock Mountain and slay Overmaster Pyron. Return to Thunderheart when you have completed this assignment.
Q3908	52	47	无人知晓的秘密	It's a Secret to Everybody	25	把林克的剑交给冬泉谷的多诺瓦·雪山。	Take Linken's Sword to Donova Snowden in Winterspring.
Q3909	52	47	视灵药剂	The Videre Elixir	26	收集 视灵药剂	Collect Videre Elixir
Q3912	52	47	墓地相见	Meet at the Grave	26	在加基森镇外的墓地中使用视灵药剂，然后按照多诺瓦的指示找到加里杨。	Go to the graveyard outside Gadgetzan, and use the Videre Elixir. Follow the rest of Donova's instructions to find Gaeriyan.
Q3913	52	47	寻找墓碑	A Grave Situation	27	复活，然后寻找加里杨让你去找的那块墓碑。	Resurrect, then look for the gravestone that Gaeriyan told you to find.
Q3914	52	47	林克的剑	Linken's Sword	28	把林克的强化之剑交给安戈洛尔环形山的林克。	Deliver Linken's Superior Sword to Linken in Un'Goro Crater.
Q3941	52	47	侏儒的援助	A Gnome's Assistance	25	到马绍尔营地那里的山洞中去找科琳。	Find J.D. Collie in the cave at Marshal's Refuge.
Q3942	54	47	林克的记忆	Linken's Memory	29	到费伍德森林去找艾瑞丹·蓝风。	Find Eridan Bluewind in southern Felwood.
Q3961	54	47	林克的冒险	Linken's Adventure	29	把亚奎门塔斯的银图腾交给马绍尔营地里的林克。	Take the Silver Totem of Aquementas to Linken in Marshal's Refuge.
Q3962	56	47	结伴而行	It's Dangerous to Go Alone	25	到马绍尔营地南边的火羽山去。	Travel to Fire Plume Ridge, south of Marshal's Refuge.
Q3981	52	48	指挥官哥沙克	Commander Gor'shak	30	在黑石深渊里找到指挥官哥沙克。	Find Commander Gor'shak in Blackrock Depths.
Q3982	54	48	出了什么事？	What Is Going On?	31	保护哥沙克。	Defend Gor'shak.
Q4001	54	48	出了什么事？	What Is Going On?	31	去找 萨尔 交任务	Go to Thrall
Q4002	54	48	东部王国	The Eastern Kingdom	32	如果你准备好要接受萨尔所安排的任务，就去找他谈一谈。	Speak with Thrall if you are prepared to take on the mission he has planned.
Q4003	59	48	拯救公主	The Royal Rescue	32	杀掉达格兰·索瑞森大帝，然后将铁炉堡公主茉艾拉·铜须从他的邪恶诅咒中拯救出来。	Slay Emperor Dagran Thaurissan and free Princess Moira Bronzebeard from his evil spell.
Q4004	60	48	拯救公主？	The Princess Saved?	33	向萨尔报告！	Return to Thrall!
Q4005	54	47	亚奎门塔斯	Aquementas	34	把阿奎尔之书、银爪和铁树之心带到塔纳利斯去。	Take the Book of Aquor, the Silvery Claws, and the Irontree Heart to Tanaris.
Q4022	54	52	烈焰精华	A Taste of Flame	35	向塞勒斯·萨雷芬图斯展示你从卡拉然·温布雷那里得到的黑龙皮。	Show Cyrus Therepentous the Black Dragonflight Molt you received from Kalaran Windblade.
Q4024	58	52	烈焰精华	A Taste of Flame	35	到黑石深渊去杀掉贝尔加。	Travel to Blackrock Depths and slay Bael'Gar.
Q4084	55	47	银爪铁心	Silver Heart	34	为费伍德森林的艾瑞丹·蓝风收集11只银爪和1颗铁树之心。	Collect 11 Silvery Claws and 1 Irontree Heart for Eridan Bluewind in Felwood.
Q4121	58	52	押送囚徒	Precarious Predicament	36	押送你的囚犯格拉克·洛克鲁布。穿过燃烧平原和黑石山脉，一直走到灼热峡谷。	Escort your prisoner, Grark Lorkrub, through Burning Steppes and through Blackrock Mountain to the Searing Gorge.
Q4122	58	52	格拉克·洛克鲁布	Grark Lorkrub	37	去找 格拉克·洛克鲁布 交任务	Go to Grark Lorkrub
Q4126	55	50	霍尔雷·黑须	Hurley Blackbreath	38	把遗失的雷酒秘方带给卡拉诺斯的拉格纳·雷酒。	Bring the Lost Thunderbrew Recipe to Ragnar Thunderbrew in Kharanos.
Q4128	55	50	拉格纳·雷酒	Ragnar Thunderbrew	39	和拉格纳·雷酒谈一谈。	Speak with Ragnar Thunderbrew.
Q4132	58	52	行动：杀死安格弗将军	Operation: Death to Angerforge	40	到黑石深渊去杀掉安格弗将军！当任务完成之后向军官高图斯复命。	Travel to Blackrock Depths and slay General Angerforge! Return to Warlord Goretooth when the task is complete.
Q4133	55	50	薇薇安·拉格雷	Vivian Lagrave	41	与卡加斯的暗法师薇薇安·拉格雷谈一谈。	Speak with Shadowmaster Vivian Lagrave in Kargath.
Q4134	55	50	遗失的雷酒秘方	Lost Thunderbrew Recipe	42	把遗失的雷酒秘方交给卡加斯的薇薇安·拉格雷。	Bring the Lost Thunderbrew Recipe to Vivian Lagrave in Kargath.
Q4201	54	50	爱情药水	The Love Potion	43	将4份格罗姆之血、10块巨型银矿和装满水的娜玛拉之瓶交给黑石深渊的娜玛拉小姐。	Bring 4 Gromsblood, 10 Giant Silver Veins and Nagmara's Filled Vial to Mistress Nagmara in Blackrock Depths.
Q4341	59	50	卡兰·巨锤	Kharan Mighthammer	44	去黑石深渊找到卡兰·巨锤。	Travel to Blackrock Depths and find Kharan Mighthammer.
Q4361	59	50	糟糕的消息	The Bearer of Bad News	45	回到铁炉堡，把这个坏消息带给国王麦格尼·铜须。	Return to Ironforge and deliver the bad news to King Magni Bronzebeard.
Q4362	59	50	王国的命运	The Fate of the Kingdom	44	回到黑石深渊，从达格兰·索瑞森大帝的魔掌中救出铁炉堡公主茉艾拉·铜须。	Return to Blackrock Depths and rescue Princess Moira Bronzebeard from the evil clutches of Emperor Dagran Thaurissan.
Q4363	59	50	语出惊人的公主	The Princess's Surprise	33	回到铁炉堡去，与国王麦格尼·铜须谈一谈。	Return to Ironforge and speak with King Magni Bronzebeard.
Q4787	50	40	远古之卵	The Ancient Egg	20	将远古之卵交给塔纳利斯的叶基亚。	Bring the Ancient Egg to Yeh'kinya in Tanaris.
Q4842	56	51	奇怪的源头	Strange Sources	26	根据多诺瓦·雪山的指示行动，然后回到她那里报告。	Follow Donova Snowden's instructions, then report back.
Q4903	60	55	高图斯的命令	Warlord's Command	40	击杀 维姆萨拉克、欧莫克大王、指挥官沃恩，收集 重要的黑石文件	Kill Overlord Wyrmthalak, Highlord Omokk, War Master Voone; Collect Important Blackrock Documents
Q4941	60	55	伊崔格的智慧	Eitrigg's Wisdom	40	和奥格瑞玛的伊崔格谈一谈。讨论完毕后，咨询萨尔的意见。	Speak with Eitrigg in Orgrimmar. When you have discussed matters with Eitrigg, seek council from Thrall.
Q4961	40	35	奥拉赫宝珠的净化	Cleansing of the Orb of Orahil	10	杀死宝珠之魔，然后与塔贝萨谈一谈。	Kill the Demon of the Orb, then speak with Tabetha.
Q4964	40	35	达奥拉赫宝珠	The Completed Orb of Dar'Orahil	8	等待梅纳拉·沃伦德完成达奥拉赫宝珠，然后再与她谈一谈。	Wait for Menara Voidrender to complete the Orb of Dar'Orahil and then speak to her again.
Q4974	60	55	为部落而战！	For The Horde!	32	去黑石塔杀死大酋长雷德·黑手，带着他的头颅返回奥格瑞玛。	Travel to Blackrock Spire and slay Warchief Rend Blackhand. Take his head and return to Orgrimmar.
Q4975	40	35	诺奥拉赫宝珠	The Completed Orb of Noh'Orahil	8	等待梅纳拉·沃伦德完成诺奥拉赫宝珠，然后再与她谈一谈。	Wait for Menara Voidrender to complete the Orb of Noh'Orahil and then speak to her again.
Q4976	40	35	归还净化过的宝珠	Returning the Cleansed Orb	10	将净化过的地狱火宝珠交给贫瘠之地的梅纳拉·沃伦德。	Return the Cleansed Infernal Orb to Menara Voidrender in the Barrens.
Q5061	16	16	水栖形态	Aquatic Form	3	回到达纳苏斯，让玛斯雷·驭熊者看看你的海狮坠饰。	Return to Darnassus and show Mathrengyl Bearwalker the Pendant of the Sea Lion.
Q5083	56	52	冬泉火酒	Winterfall Firewater	46	将空的火酒瓶交给冬泉谷的多诺瓦·雪山。	Bring the Empty Firewater Flask to Donova Snowden in Winterspring.
Q5084	56	52	堕落熊怪	Falling to Corruption	26	搜寻费伍德森林北部的死木熊怪的营帐，继续寻找线索。	Search the Deadwood furbolg camp in northern Felwood for a clue.
Q5085	56	52	神秘的粘液	Mystery Goo	47	将你的发现报告给多诺瓦·雪山。	Report back to Donova Snowden with your findings.
Q5086	56	52	剧毒之水	Toxic Horrors	26	为冬泉谷的多诺瓦·雪山收集3份剧毒水滴。	Collect 3 Toxic Horror Droplets for Donova Snowden in Winterspring.
Q5087	57	52	冬泉信使	Winterfall Runners	26	找到冬泉信使，阻止他们向冬泉村运送物品。	Find the Winterfall Runners and stop them from delivering their shipment to Winterfall Village.
Q5121	59	52	冬泉酋长	High Chief Winterfall	26	冬泉谷的多诺瓦·雪山要你去击败冬泉酋长。	Donova Snowden in Winterspring wants you to defeat High Chief Winterfall.
Q5122	60	55	信仰奖章	The Medallion of Faith	48	收集 信仰奖章	Collect Medallion of Faith
Q5125	60	55	奥里克斯的清算	Aurius' Reckoning	48	和 奥里克斯 对话交任务	Talk to Aurius
Q5212	60	55	血肉不会撒谎	The Flesh Does Not Lie	49	收集 瘟疫肉块×10	Collect 10 Plagued Flesh Sample
Q5213	60	55	活跃的探子	The Active Agent	49	到斯坦索姆去探索那里的通灵塔。找到新的天灾军团档案，把它交给贝蒂娜·比格辛克。	Travel to Stratholme and search the ziggurats. Find and return new Scourge Data to Betina Bigglezink.
Q5251	60	55	档案管理员	The Archivist	50	在斯坦索姆城中找到血色十字军的档案管理员加尔福特，杀掉他，然后烧毁血色十字军档案。	Travel to Stratholme and find Archivist Galford of the Scarlet Crusade. Destroy him and burn down the Scarlet Archive.
Q5262	60	55	可怕的真相	The Truth Comes Crashing Down	51	将巴纳扎尔的头颅交给东瘟疫之地的尼古拉斯·瑟伦霍夫公爵。	Take the Head of Balnazzar to Duke Nicholas Zverenhoff in the Eastern Plaguelands.
Q5263	60	55	超越	Above and Beyond	50	到斯坦索姆去杀掉瑞文戴尔男爵，把他的头颅交给尼古拉斯·瑟伦霍夫公爵。	Venture to Stratholme and destroy Baron Rivendare. Take his head and return to Duke Nicholas Zverenhoff.
Q5264	60	55	玛克斯韦尔·泰罗索斯男爵	Lord Maxwell Tyrosus	50	和玛克斯韦尔·泰罗索斯男爵谈一谈。他就在教堂里面。	Speak with Lord Maxwell Tyrosus. He is inside the church.
Q5265	60	55	银色黎明宝箱	The Argent Hold	52	打开银色黎明宝箱，拿取你应得的奖励。	Open the Argent Hold and claim your reward.
Q5382	60	55	瑟尔林·卡斯迪诺夫教授	Doctor Theolen Krastinov, the Butcher	53	击杀 瑟尔林·卡斯迪诺夫教授，使用 艾瓦·萨克霍夫的遗体、卢森·萨克霍夫的遗体	Kill Doctor Theolen Krastinov; Use Remains of Eva Sarkhoff, Remains of Lucien Sarkhoff
Q5384	60	55	传令官基尔图诺斯	Kirtonos the Herald	53	带着无辜者之血回到通灵学院，将它放在门廊的火盆下面，基尔图诺斯会前来吞噬你的灵魂。	Return to the Scholomance with the Blood of Innocents. Find the porch and place the Blood of Innocents in the brazier. Kirtonos will come to feast upon your soul.
Q5401	55	50	银色黎明委任徽章	Argent Dawn Commission	54	和 银色黎明军官普尔哈特 对话交任务	Talk to Argent Officer Pureheart
Q5405	55	50	银色黎明委任徽章	Argent Dawn Commission	55	和 银色黎明军官加鲁什 对话交任务	Talk to Argent Officer Garush
Q5503	55	50	银色黎明委任徽章	Argent Dawn Commission	50	和 尼古拉斯·瑟伦霍夫公爵 对话交任务	Talk to Duke Nicholas Zverenhoff
Q5515	60	55	卡斯迪诺夫的恐惧之袋	Krastinov's Bag of Horrors	53	收集 卡斯迪诺夫的恐惧之袋	Collect Krastinov's Bag of Horrors
Q5542	56	52	恶魔之犬	Demon Dogs	56	杀掉20条瘟疫幼犬、5条瘟疫犬和5条狂怒的瘟疫犬。任务完成之后向提里奥·弗丁复命。	Slay 20 Plaguehound Runts, 5 Plaguehounds and 5 Frenzied Plaguehounds. Return to Tirion Fordring when the task is complete.
Q5543	56	52	血染的天空	Blood Tinged Skies	56	杀死30只瘟疫蝙蝠，然后向提里奥·弗丁复命。	Slay 30 Plaguebats and return to Tirion Fordring.
Q5544	56	52	腐肉虫	Carrion Grubbage	56	收集 食腐虫肉块	Collect Slab of Carrion Worm Meat
Q5742	56	52	救赎	Redemption	56	听听提里奥·弗丁要说什么。	Listen to what Tirion Fordring has to say.
Q5781	57	52	遗忘的记忆	Of Forgotten Memories	56	到东瘟疫之地最南端的墓室去找回泰兰之锤。完成目标之后，返回提里奥·弗丁那里。	Travel to the Undercroft - at the southernmost section of the Eastern Plaguelands - and recover Taelan's Hammer. Return to Tirion Fordring upon completion of your objective.
Q5845	58	52	失落的荣耀	Of Lost Honor	56	到东瘟疫之地东北部的北谷去，找到失落荣耀的象征。完成目标之后向提里奥·弗丁复命。	Travel to Northdale, in the northeastern region of the Eastern Plaguelands, and recover the Symbol of Lost Honor. Return to Tirion Fordring upon completion of your objective.
Q5846	58	52	爱与家庭	Of Love and Family	56	到凯尔达隆岛去，寻找关于那副画的线索。凯尔达隆岛在瘟疫之地南部的湖中央。	Travel to island of Caer Darrow, in the south-central region of the Plaguelands, and look for any clues as to the whereabouts of the painting.
Q5848	60	52	爱与家庭	Of Love and Family	57	收集 爱与家庭，交给 提里奥·弗丁	Collect Of Love and Family; turn in to Tirion Fordring
Q5861	60	52	寻找麦兰达	Find Myranda	56	到瘟疫之地南部的乌瑟尔之墓去，将提里奥的礼物交给巫女麦兰达。	Travel to Uther's Tomb, located in the southern Plaguelands. Show Myranda the Hag Tirion's Gift.
Q5862	60	52	血色幻象	Scarlet Subterfuge	58	去找 大领主泰兰·弗丁 交任务	Go to Highlord Taelan Fordring
Q5944	60	52	在梦中	In Dreams	59	护送泰兰·弗丁走出壁炉谷。	Escort Taelan Fordring out of Hearthglen.
Q7064	51	45	大地的污染	Corruption of Earth and Seed	60	杀死瑟莱德丝公主，然后回到凄凉之地葬影村附近的瑟琳德拉那里复命。	Slay Princess Theradras and return to Selendra near Shadowprey Village in Desolace.
Q7065	51	45	大地的污染	Corruption of Earth and Seed	61	杀死瑟莱德丝公主，然后回到凄凉之地尼耶尔前哨站的守护者玛兰迪斯那里复命。	Slay Princess Theradras and return to Keeper Marandis at Nijel's Point in Desolace.
Q7067	48	39	贱民的指引	The Pariah's Instructions	62	阅读贱民的指引，然后从玛拉顿得到联合坠饰，将其交给凄凉之地南部的半人马贱民。	Read the Pariah's Instructions. Afterwards, obtain the Amulet of Union from Maraudon and return it to the Centaur Pariah in southern Desolace.
Q7181	60	51	科尔拉克的传说	The Legend of Korrak	63	击杀 血怒者科尔拉克，交给 拉格隆德	Kill Korrak the Bloodrager; turn in to Warmaster Laggrond
Q7202	60	51	血怒者科尔拉克	Korrak the Bloodrager	64	击杀血怒者科尔拉克，交给哈格丁中尉	Kill Korrak the Bloodrager; return to Lieutenant Haggerdin
Q7461	60	56	伊莫塔尔的疯狂	The Madness Within	65	清掉 5 座水晶塔的守卫，击杀伊莫塔尔，再到图书馆击杀托塞德林王子	Clear the 5 pylon guardians, kill Immol'thar, then Prince Tortheldrin in the Athenaeum
Q7462	60	56	辛德拉的宝藏	The Treasure of the Shen'dralar	65	回图书馆，打开楼梯下的「辛德拉的宝藏」选奖励	Open the Treasure of the Shen'dralar under the Athenaeum stairs
Q7488	57	54	蕾瑟塔蒂丝的网	Lethtendris's Web	66	把蕾瑟塔蒂丝的网交给菲拉斯羽月要塞的拉托尼库斯·月矛。	Bring Lethtendris' Web to Latronicus Moonspear at the Feathermoon Stronghold in Feralas.
Q7489	57	54	蕾瑟塔蒂丝的网	Lethtendris's Web	67	把蕾瑟塔蒂丝的网交给非拉斯莫沙彻营地的塔罗·刺蹄。	Bring Lethtendris's Web to Talo Thornhoof at Camp Mojache in Feralas.
Q7492	57	54	莫沙彻营地	Camp Mojache	68	和菲拉斯莫沙彻营地的塔罗·刺蹄谈一谈。	Speak with Talo Thornhoof at Camp Mojache in Feralas.
Q7494	57	54	羽月要塞	Feathermoon Stronghold	69	和菲拉斯羽月要塞的拉托尼库斯·月矛谈一谈。	Speak with Latronicus Moonspear at the Feathermoon Stronghold in Feralas.
Q7501	60	54	圣光之力	The Light and How To Swing It	70	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7502	60	54	束缚之影	Harnessing Shadows	71	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7504	60	54	光明不会告诉你的事情	Holy Bologna: What the Light Won't Tell You	72	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7505	60	54	你与冰霜震击	Frost Shock and You	73	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7506	60	54	翡翠梦境……	The Emerald Dream...	74	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7667	60	58	收集材料	Material Assistance	75	如果你愿意帮助奥格瑞玛智慧谷的萨格尼，就将一块艾泽拉斯钻石和一块原始黑钻石交给他。	If you are interested in helping Sagorne Crestrider in Orgrimmar's Valley of Wisdom, bring him an Azerothian Diamond and a Pristine Black Diamond.
Q7861	51	46	通缉：邪恶祭司海克斯和她的爪牙	Wanted: Vile Priestess Hexx and Her Minions	76	击杀 邪恶祭司海克斯、邪枝精英卫兵×20，交给 断齿族长	Kill Vile Priestess Hexx, 20 Vilebranch Aman'zasi Guard; turn in to Primal Torntusk
Q7862	51	46	职位空缺：恶齿村卫兵队长	Job Opening: Guard Captain of Revantusk Village	76	你必须消灭20个邪枝狂战士、20个邪枝暗影猎手、20个邪枝饮血者和20个邪枝噬魂者。	You have been tasked with the decimation of 20 Vilebranch Berserkers, 20 Vilebranch Shadow Hunters, 20 Vilebranch Blood Drinkers, and 20 Vilebranch Soul Eaters.
Q7877	60	56	辛德拉的宝藏	The Treasure of the Shen'dralar	65	回图书馆，打开楼梯下的「辛德拉的宝藏」选奖励	Open the Treasure of the Shen'dralar under the Athenaeum stairs
Q7929	55	1	暗月元素套牌	Darkmoon Elementals Deck	77	当暗月马戏团来到镇上的时候，把元素套牌交给他们。	Return the Elementals Deck to the Darkmoon Faire when it comes to town.
Q7981	60	55	1200张奖券 - 暗月护符	1200 Tickets - Amulet of the Darkmoon	78	收集 暗月马戏团奖券	Collect Darkmoon Faire Prize Ticket
Q8151	52	50	猎人的护符	The Hunter's Charm	79	跟艾萨拉的奥汀克谈一谈。	Speak to Ogtinc in Azshara.
Q8153	52	50	苔蹄快步者的鹿角	Courser Antlers	80	收集 完美的鹿角	Collect Perfect Courser Antler
Q8231	52	50	碎浪多头怪	Wavethrashing	80	将6块碎浪多头怪的鳞片交给艾萨拉的奥汀克。奥汀克居住在埃达拉斯废墟东北部的悬崖顶部。	Bring 6 Wavethrasher Scales to Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast the Ruins of Eldarath.
Q8232	52	50	神庙中的绿龙	The Green Drake	80	将摩弗拉斯的牙齿交给艾萨拉的奥汀克。他住在埃达拉斯废墟东北部悬崖的顶端。	Bring the Tooth of Morphaz to Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast the Ruins of Eldarath.
Q8233	52	50	简单的要求	A Simple Request	81	前往拉文霍德庄园，和乔拉齐·拉文霍德公爵谈一谈。	Speak with Lord Jorach Ravenholdt in Ravenholdt Manor.
Q8234	52	50	密封的蓝袋子	Sealed Azure Bag	82	从艾萨拉的木喉萨满祭司那儿取回密封的蓝袋子，将它交给艾萨拉的大法师克希雷姆。	Retrieve the Sealed Azure Bag from the Timbermaw Shaman in Azshara. Then take the bag to Archmage Xylem, also found in Azshara.
Q8235	52	50	密文碎片	Encoded Fragments	83	将10块密文碎片交给艾萨拉的大法师克希雷姆。	Bring 10 Encoded Fragments to Archmage Xylem in Azshara.
Q8236	52	50	碧蓝钥匙	The Azure Key	83	将碧蓝钥匙交给乔拉齐·拉文霍德公爵。	Return the Azure Key to Lord Jorach Ravenholdt.
Q8250	52	50	法师的会见	Magecraft	84	找到萨纳斯，让他将你传送到大法师克希雷姆那儿。	Seek out Sanath Lim-yo and gain passage to see Archmage Xylem.
Q8251	52	50	魔法的尘埃	Magic Dust	83	为大法师克希雷姆收集10份闪光尘埃。	Bring 10 Glittering Dust to Archmage Xylem.
Q8252	52	50	纳迦的珊瑚	The Siren's Coral	83	收集6块魔化珊瑚，然后把它们交给大法师克希雷姆。	Collect 6 Enchanted Coral and return them to Archmage Xylem.
Q8253	52	50	毁灭摩弗拉斯	Destroy Morphaz	83	从摩弗拉斯身上取回奥术碎片，然后返回大法师克希雷姆那儿。	Retrieve the Arcane Shard from Morphaz and return to Archmage Xylem.
Q8254	52	50	塞纳里奥议会的求助	Cenarion Aid	85	找到艾萨拉的奥汀克。	Seek out Ogtinc in Azshara.
Q8255	52	50	苔蹄快步者	Of Coursers We Know	80	收集 健康的野鹿腺体×4	Collect 4 Healthy Courser Gland
Q8256	52	50	亡灵的腐液	The Ichor of Undeath	80	为艾萨拉的奥汀克带回一份亡灵腐液。奥汀克住在埃达拉斯废墟东北部悬崖的顶端。	Acquire an Ichor of Undeath for Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast the Ruins of Eldarath.
Q8257	52	50	摩弗拉斯之血	Blood of Morphaz	80	收集 摩弗拉斯之血，交给 格雷塔·苔蹄	Collect Blood of Morphaz; turn in to Greta Mosshoof
Q8258	60	60	达克雷尔的威胁	The Darkreaver Menace	75	收集 达克雷尔的头颅	Collect Darkreaver's Head
Q8304	60	60	亲爱的纳塔莉亚	Dearest Natalia	86	到铜须营地询问弗兰卡·石桥和鲁特加尔·雕石，回去找指挥官玛尔利斯	Question Frankal Stonebridge and Rutgar Glyphshaper at Bronzebeard's Encampment; return to Commander Mar'alith
Q8309	60	58	追查雕文	Glyph Chasing	87	收集 亚什拓印、佐拉拓印、雷戈拓印	Collect Hive'Ashi Rubbing, Hive'Zora Rubbing, Hive'Regal Rubbing
Q8310	60	58	破译密码	Breaking the Code	88	收集 亚什异种虫脑、佐拉异种虫脑、雷戈异种虫脑	Collect Hive'Ashi Silithid Brain, Hive'Zora Silithid Brain, Hive'Regal Silithid Brain
Q8314	60	58	揭开秘密	Unraveling the Mystery	87	去找 地质学家拉克斯班 交任务	Go to Geologist Larksbane
Q8315	60	58	召唤	The Calling	89	希利苏斯塞纳里奥要塞的地质学家拉克斯班想让你从其拉虫人使者那里取回水晶分解装置。	Geologist Larksbane at Cenarion Hold in Silithus wants you to recover the Crystal Unlocking Mechanism from the Qiraji Emissary.
Q8379	60	58	军备物资	Armaments of War	89	和 地质学家拉克斯班 对话交任务	Talk to Geologist Larksbane
Q8381	60	58	军备物资	Armaments of War	89	和 地质学家拉克斯班 对话交任务	Talk to Geologist Larksbane
Q8410	50	50	元素掌握	Elemental Mastery	90	为捕风者巴斯拉收集一份空气样本、一份火元素样本、一份土元素样本和一份水元素样本。	Collect a sample of air, fire, earth and water for Bath'rah the Windwatcher.
Q8412	52	50	灵魂图腾	Spirit Totem	91	将灵魂图腾所需的材料交给捕风者巴斯拉。	Bring the pieces for the spirit totem to Bath'rah the Windwatcher.
Q8413	52	50	巫毒羽毛	Da Voodoo	91	将巫毒羽毛交给捕风者巴斯拉。	Bring the voodoo feathers to Bath'rah the Windwatcher.
Q8414	52	50	驱散邪恶	Dispelling Evil	92	收集20个爪牙的天灾石，并将它们交给西瘟疫之地的高阶牧师赛尔丹尼斯。	Collect 20 Minion's Scourgestones and bring them to High Priest Thel'danis in the Western Plaguelands.
Q8415	52	50	冰风岗	Chillwind Point	93	与冰风岗的指挥官阿什拉姆·瓦罗菲斯特谈一谈。	Speak to Commander Ashlam Valorfist at Chillwind Camp.
Q8416	52	50	惰性天灾石	Inert Scourgestones	94	将惰性天灾石交给冰风岗的指挥官阿什拉姆·瓦罗菲斯特。	Bring the Inert Scourgestone to Commander Ashlan Valorfist in Chillwind Point.
Q8418	52	50	铸造力量之石	Forging the Mightstone	92	前往沉没的神庙，从巨魔守护者们身上取得巫毒羽毛，然后把它们交给阿什拉姆·瓦罗菲斯特。	Bring the voodoo feathers to Ashlam Valorfist.
Q8419	52	50	小鬼的要求	An Imp's Request	95	将一块恶魔布交给费伍德森林的伊普斯。	Bring a piece of felcloth to Impsy in Felwood.
Q8421	52	50	奇怪的材料	The Wrong Stuff	96	将10块腐烂的木头和4个血毒精华交给费伍德森林的伊普斯。	Bring 10 Rotting Wood and 4 Bloodvenom Essence to Impsy in Felwood.
Q8422	52	50	巨魔的羽毛	Trolls of a Feather	96	到沉没的神庙去，从巨魔们身上获得6支巫毒羽毛。	Bring a total of 6 Voodoo Feathers from the trolls in sunken temple.
Q8423	52	50	战士的血脉	Warrior Kinship	97	杀死7头地狱野猪，然后回到部落英雄的灵魂那儿。	Kill 7 Helboar in the Blasted Lands and return to the Fallen Hero of the Horde.
Q8424	52	50	魔誓者之战	War on the Shadowsworn	97	杀死诅咒之地的魔誓者，然后回到部落英雄的灵魂那儿。	Slaughter the Shadowsworn in the Blasted Lands and return to the Fallen Hero of the Horde.
Q8425	52	50	巫毒羽毛	Voodoo Feathers	97	将你从沉没的神庙的巨魔身上得到的巫毒羽毛交给部落英雄的灵魂。	Bring the Voodoo Feathers from the trolls in the Sunken Temple to the Fallen Hero of the Horde.
Q8461	55	45	北方的死木熊怪	Deadwood of the North	98	格拉兹要你去杀死6个死木守卫、6个死木复仇者和6个死木萨满祭司。	Nafien would like you to kill 6 Deadwood Den Watchers, 6 Deadwood Avengers, and 6 Deadwood Shamans. Return to him in northern Felwood near the entrance to Timbermaw Hold.
Q8464	58	45	冬泉熊怪的活动	Winterfall Activity	99	击杀 冬泉萨满祭司×8、冬泉巢穴守卫×8、冬泉巨熊怪×8	Kill 8 Winterfall Shaman, 8 Winterfall Den Watcher, 8 Winterfall Ursa
Q8905	60	58	热心的建议	An Earnest Proposition	100	将15份冬泉谷血样、20枚金币以及一副野性之心护腕交给铁炉堡的德莉亚娜。	Acquire 15 Winterspring Blood Samples and 20 gold and bring them along with a set of Wildheart Bracers to Deliana in Ironforge.
Q8913	60	58	热心的建议	An Earnest Proposition	101	将15份希利苏斯毒液样品、20枚金币以及一副野性之心护腕交给奥格瑞玛的莫克瓦尔。	Acquire 15 Silithus Venom Samples and 20 gold and bring them along with a set of Wildheart Bracers to Mokvar in Orgrimmar.
Q8921	60	58	灵质提纯器	The Ectoplasmic Distiller	102	收集 精密奥金转换器、强效不灭精华×4、石鳞鱼油×10 等	Collect Delicate Arcanite Converter, 4 Greater Eternal Essence, 10 Stonescale Oil etc.
Q8922	60	58	超自然的设备	A Supernatural Device	100	将封起来的血液容器交给加基森的穆克斯·玛纳斯卡波。	Bring the Sealed Blood Container to Mux Manascrambler inside Gadgetzan in Tanaris.
Q8923	60	58	超自然的设备	A Supernatural Device	101	将封起来的毒液容器交给加基森的穆克斯·玛纳斯卡波。	Take the Sealed Venom Container to Mux Manascrambler in Gadgetzan.
Q8924	60	58	猎取灵质	Hunting for Ectoplasm	102	收集 烧焦的灵质×12、冰冻的灵质×12、稳定的灵质×12	Collect 12 Scorched Ectoplasm, 12 Frozen Ectoplasm, 12 Stable Ectoplasm
Q8925	60	58	便携的能量源	A Portable Power Source	102	前往燃烧平原，找到熔岩领主博奥克，把它的岩浆核心交给加基森的穆克斯·玛纳斯卡波。	Find Magma Lord Bokk in the Burning Steppes, obtain his Magma Core and bring it to Mux Manascrambler in Gadgetzan.
Q8926	60	58	小小的补偿	Just Compensation	100	将一条野性之心腰带和一副野性之心手套交给铁炉堡的德莉亚娜。	Bring a Wildheart Belt and a set of Wildheart Gloves Deliana in Ironforge.
Q8927	60	58	小小的补偿	Just Compensation	101	将一条野性之心腰带和一副野性之心手套交给奥格瑞玛的莫克瓦尔。	Bring a Wildheart Belt and a set of Wildheart Gloves to Mokvar in Orgrimmar.
Q8928	60	58	小巧的商人	A Shifty Merchant	102	收集 恶魔元素之杖	Collect Fel Elemental Rod
Q8929	60	58	寻找安泰恩	In Search of Anthion	100	在斯坦索姆的入口处使用超维度幽灵显形器，然后与安泰恩·哈尔蒙的灵魂交谈。	Use the Extra-Dimensional Ghost Revealer at the entrance to Stratholme and speak with the ghost of Anthion Harmon.
Q8930	60	58	寻找安泰恩	In Search of Anthion	101	在斯坦索姆的入口处使用超维度幽灵显形器，然后与安泰恩·哈尔蒙的灵魂交谈。	Use the Extra-Dimensional Ghost Revealer at the entrance to Stratholme and speak with the ghost of Anthion Harmon.
Q8932	60	58	小小的补偿	Just Compensation	100	将一条博学者腰带和一副博学者手套交给铁炉堡的德莉亚娜。	Bring a Magister's Belt and a set of Magister's Gloves to Deliana in Ironforge.
Q8936	60	58	小小的补偿	Just Compensation	100	将一条鬼雾腰带和一副鬼雾手套交给铁炉堡的德莉亚娜。	Bring a Dreadmist Belt and a set of Dreadmist Wraps to Deliana in Ironforge.
Q8937	60	58	小小的补偿	Just Compensation	100	将一条勇气腰带和一副勇气护手交给铁炉堡的德莉亚娜。	Bring a Belt of Valor and a set of Gauntlets of Valor to Deliana in Ironforge.
Q8939	60	58	小小的补偿	Just Compensation	101	将一条博学者腰带和一副博学者手套交给奥格瑞玛的莫克瓦尔。	Bring a Magister's Belt and a set of Magister's Gloves to Mokvar in Orgrimmar.
Q8942	60	58	小小的补偿	Just Compensation	101	将一条元素束腰和一副元素护手交给奥格瑞玛的莫克瓦尔。	Bring a Cord of Elements and a set of Gauntlets of Elements to Mokvar in Orgrimmar.
Q8943	60	58	小小的补偿	Just Compensation	101	将一条鬼雾腰带和一副鬼雾手套交给奥格瑞玛的莫克瓦尔。	Bring a Dreadmist Belt and a set of Dreadmist Wraps to Mokvar in Orgrimmar.
Q8944	60	58	小小的补偿	Just Compensation	101	将一条勇气腰带和一副勇气护手交给奥格瑞玛的莫克瓦尔。	Bring a Belt of Valor and a set of Gauntlets of Valor to Mokvar in Orgrimmar.
Q8945	60	58	死人的请求	Dead Man's Plea	103	进入斯坦索姆，从瑞文戴尔男爵手中救出伊思达。	Go into Stratholme and rescue Ysida Harmon from Baron Rivendare.
Q8946	60	58	生命的证据	Proof of Life	104	将伊思达的盒子交给东瘟疫之地的安泰恩·哈尔蒙。	Bring Ysida's Locket to Anthion Harmon in Eastern Plaguelands.
Q8947	60	58	安泰恩的奇怪请求	Anthion's Strange Request	103	将3块黑铁锭、20张魔化皮、3块月布和4块熟化毛皮交给东瘟疫之地的安泰恩·哈尔蒙。	Bring 3 Dark Iron Bars, 20 Enchanted Leather, 3 Mooncloth and 4 Cured Rugged Hides to Anthion Harmon in the Eastern Plaguelands.
Q8948	60	58	安泰恩的老朋友	Anthion's Old Friend	103	将未完成的挑战之旗交给厄运之槌图书馆内的法尔林·树影。	Take the incomplete Banner of Provocation to Falrin Treeshaper at the library in Dire Maul.
Q8949	60	58	法尔林的复仇	Falrin's Vendetta	105	收集 食人魔珠串×25	Collect 25 Ogre Warbeads
Q8950	60	58	旗帜上的附魔	The Instigator's Enchantment	105	收集 游荡鬼灵的精华、黑暗符文×4、大块魔光碎片×8	Collect Jeering Spectre's Essence, 4 Dark Rune, 8 Large Brilliant Shard
Q8951	60	58	告别安泰恩	Anthion's Parting Words	103	收集 野性之心长靴、野性之心褶裙、野性之心肩甲，交给 德莉亚娜	Collect Wildheart Boots, Wildheart Kilt, Wildheart Spaulders; turn in to Deliana
Q8952	60	58	告别安泰恩	Anthion's Parting Words	103	收集 野兽追猎者长靴、野兽追猎者短裤、野兽追猎者衬肩，交给 德莉亚娜	Collect Beaststalker's Boots, Beaststalker's Pants, Beaststalker's Mantle; turn in to Deliana
Q8955	60	58	告别安泰恩	Anthion's Parting Words	103	带上一双虔诚软鞋、一条虔诚长裙和一副虔诚衬肩，回去向铁炉堡的德莉亚娜复命。	Return to Deliana in Ironforge with a set of Devout Sandals, Devout Skirt and Devout Mantle.
Q8957	60	58	告别安泰恩	Anthion's Parting Words	103	带上一双元素长靴、一条元素护腿和一副元素护肩，回去向奥格瑞玛的莫克瓦尔复命。	Return to Mokvar in Orgimmar with a set of Boots of Elements, Kilt of Elements and Pauldrons of Elements.
Q8958	60	58	告别安泰恩	Anthion's Parting Words	103	带上一双鬼雾便鞋、一条鬼雾护腿和一副鬼雾衬肩，回去向铁炉堡的德莉亚娜复命。	Return to Deliana in Ironforge with a set of Dreadmist Sandals, Dreadmist Leggings and Dreadmist Mantle.
Q8959	60	58	告别安泰恩	Anthion's Parting Words	103	带上一双勇气战靴、一条勇气腿铠和一副勇气肩甲，回去向铁炉堡的德莉亚娜复命。	Return to Deliana in Ironforge with a set of Boots of Valor, Legplates of Valor and Spaulders of Valor.
Q8960	60	58	伯德雷的不幸	Bodley's Unfortunate Fate	100	到黑石山去，使用超维度幽灵显形器找到伯德雷。	Travel to Blackrock Mountain and use the Extra-Dimensional Ghost Revealer to find Bodley near Blackrock Spire.
Q8961	60	58	烈焰之王	Three Kings of Flame	106	收集 伊森迪奥斯的余炭、艾博希尔灰烬、灰烬公爵的残渣 等	Collect Incendicite of Incendius, Ember of Emberseer, Cinder of Cynders etc.
Q8965	60	58	重要的材料	Components of Importance	106	拿到放逐者的灵魂灰烬，把它交给黑石山的伯德雷。	Obtain Soul Ashes of the Banished and return them to Bodley inside Blackrock Mountain.
Q8977	60	58	向德莉亚娜回复	Return to Deliana	102	将超维度幽灵显形器交给铁炉堡的德莉亚娜。	Bring the Extra-Dimensional Ghost Revealer to Deliana in Ironforge.
Q8978	60	58	向莫克瓦尔回复	Return to Mokvar	102	将超维度幽灵显形器交给奥格瑞玛的莫克瓦尔。	Return to Mokvar in Orgrimmar with the Extra-Dimensional Ghost Revealer.
Q8986	60	58	更多重要的材料	More Components of Importance	106	收集德鲁伊的遗骸，把它们交给黑石山的伯德雷。	Acquire Druidical Remains and return them to Bodley inside Blackrock Mountain.
Q8989	60	58	瓦塔拉克饰品的右瓣	The Right Piece of Lord Valthalak's Amulet	107	击杀 莫尔·灰蹄，收集 瓦塔拉克饰品	Kill Mor Grayhoof; Collect Lord Valthalak's Amulet
Q8994	60	58	最后的准备	Final Preparations	106	收集 黑石护腕×40、超级能量合剂	Collect 40 Blackrock Bracer, Flask of Supreme Power
Q8995	60	58	瓦塔拉克公爵	Mea Culpa, Lord Valthalak	107	击杀 瓦塔拉克公爵，收集 瓦塔拉克饰品，交给 瓦塔拉克公爵之魂	Kill Lord Valthalak; Collect Lord Valthalak's Amulet; turn in to Spirit of Lord Valthalak
Q8996	60	58	向伯德雷回复	Return to Bodley	108	回到黑石山的伯德雷那里去，把召唤火盆交给他。	Return to Bodley inside Blackrock Mountain and give him the Brazier of Beckoning.
Q8997	60	58	回到起点	Back to the Beginning	109	跟铁炉堡王座大厅内的德莉亚娜谈一谈。	Speak with Deliana at The High Seat in Ironforge.
Q8998	60	58	回到起点	Back to the Beginning	110	跟位于奥格瑞玛智慧谷里的莫克瓦尔谈一谈。	Speak with Mokvar at Grommash Hold in Orgrimmar's Valley of Wisdom.
Q8999	60	58	最后的奖赏	Saving the Best for Last	100	将你的野性之心兜帽与野性之心外衣交给德莉亚娜。	Give Deliana your Wildheart Cowl and Wildheart Vest.
Q9000	60	58	最后的奖赏	Saving the Best for Last	100	将你的野兽追猎者之帽与野兽追猎者外套交给德莉亚娜。	Give Deliana your Beaststalker's Cap and Beaststalker's Tunic.
Q9001	60	58	最后的奖赏	Saving the Best for Last	100	将你的博学者头冠与博学者长袍交给德莉亚娜。	Give Deliana your Magister's Crown and Magister's Robes.
Q9002	60	58	最后的奖赏	Saving the Best for Last	100	将你的光铸头盔与光铸胸甲交给德莉亚娜。	Give Deliana your Lightforge Helm and Lightforge Breastplate.
Q9003	60	58	最后的奖赏	Saving the Best for Last	100	将你的虔诚头冠与虔诚长袍交给德莉亚娜。	Give Deliana your Devout Crown and Devout Robe.
Q9005	60	58	最后的奖赏	Saving the Best for Last	100	将你的鬼雾面具与鬼雾长袍交给德莉亚娜。	Give Deliana your Dreadmist Mask and Dreadmist Robe.
Q9006	60	58	最后的奖赏	Saving the Best for Last	100	将你的勇气头盔与勇气胸甲交给德莉亚娜。	Give Deliana your Helm of Valor and Breastplate of Valor.
Q9007	60	58	最后的奖赏	Saving the Best for Last	101	将你的野性之心兜帽与野性之心外衣交给莫克瓦尔。	Give Mokvar your Wildheart Cowl and Wildheart Vest.
Q9008	60	58	最后的奖赏	Saving the Best for Last	101	将你的野兽追猎者之帽与野兽追猎者外套交给莫克瓦尔。	Give Mokvar your Beaststalker's Cap and Beaststalker's Tunic.
Q9009	60	58	最后的奖赏	Saving the Best for Last	101	将你的虔诚头冠与虔诚长袍交给莫克瓦尔。	Give Mokvar your Devout Crown and Devout Robe.
Q9011	60	58	最后的奖赏	Saving the Best for Last	101	将你的元素罩帽与元素外衣交给莫克瓦尔。	Give Mokvar your Coif of Elements and Vest of Elements.
Q9012	60	58	最后的奖赏	Saving the Best for Last	101	将你的鬼雾面具与鬼雾长袍交给莫克瓦尔。	Give Mokvar your Dreadmist Mask and Dreadmist Robe.
Q9013	60	58	最后的奖赏	Saving the Best for Last	101	将你的勇气头盔与勇气胸甲交给莫克瓦尔。	Give Mokvar your Helm of Valor and Breastplate of Valor.
Q9014	60	58	最后的奖赏	Saving the Best for Last	101	将你的博学者头冠与博学者长袍交给莫克瓦尔。	Give Mokvar your Magister's Crown and Magister's Robes.
Q9015	60	58	挑战	The Challenge	105	收集 瓦塔拉克饰品的上瓣，交给 安泰恩·哈尔蒙	Collect Top Piece of Lord Valthalak's Amulet; turn in to Anthion Harmon
Q9017	60	58	告别安泰恩	Anthion's Parting Words	103	收集 野兽追猎者长靴、野兽追猎者短裤、野兽追猎者衬肩，交给 莫克瓦尔	Collect Beaststalker's Boots, Beaststalker's Pants, Beaststalker's Mantle; turn in to Mokvar
Q9019	60	58	告别安泰恩	Anthion's Parting Words	103	带上一双虔诚软鞋、一条虔诚长裙和一副虔诚衬肩，回去向奥格瑞玛的莫克瓦尔复命。	Return to Mokvar in Orgimmar with a set of Devout Sandals, Devout Skirt and Devout Mantle.
Q9021	60	58	告别安泰恩	Anthion's Parting Words	103	带上一双鬼雾便鞋、一条鬼雾护腿和一副鬼雾衬肩，回去向奥格瑞玛的莫克瓦尔复命。	Return to Mokvar in Orgimmar with a set of Dreadmist Sandals, Dreadmist Leggings and Dreadmist Mantle.
Q9022	60	58	告别安泰恩	Anthion's Parting Words	103	带上一双勇气战靴、一条勇气腿铠和一副勇气肩甲，回去向奥格瑞玛的莫克瓦尔复命。	Return to Mokvar in Orgimmar with a set of Boots of Valor, Legplates of Valor and Spaulders of Valor.
Q9032	60	58	伯德雷的不幸	Bodley's Unfortunate Fate	101	到黑石山去，使用超维度幽灵显形器找到伯德雷。	Travel to Blackrock Mountain and use the Extra-Dimensional Ghost Revealer to find Bodley near Blackrock Spire.
Q9051	52	50	毒性测试	Toxic Test	111	将魔暴龙之刺扎入一只魔暴龙的体内。	Stab a Devilsaur with the Devilsaur Barb. Return to Torwa Pathfinder in Un'Goro Crater when you have completed this task.
Q9052	52	50	血瓣毒药	Bloodpetal Poison	111	收集一些血帽和格里什钉刺，然后向托尔瓦·寻路者复命。	Collect 8 Bloodcap and 8 Gorishi Stings, and return to Torwa Pathfinder in Un'Goro Crater.
Q9053	52	50	更好的材料	A Better Ingredient	111	从沉没的神庙底部的守卫身上得到一些腐烂藤蔓，把它们交给托尔瓦·寻路者。	Retrieve a Putrid Vine from the guardian at the bottom of the Sunken Temple and return to Torwa Pathfinder.
Q9063	52	50	托尔瓦·寻路者	Torwa Pathfinder	1	与安戈洛环形山的托尔瓦·寻路者谈一谈。	Speak with Torwa Pathfinder in Un'Goro Crater.
Q82084	45	42	识字课	A Lesson in Literacy	112	（法师）收集图书管理员要的法术书材料：完好的枭兽之羽、5 份祖卡什虫脂、8 张法拉基莎草纸	(Mage) Pristine Owlbeast Quill, 5 Zukk'ash Resin, 8 Farraki Papyrus
Q89015	56	50	致命捕捞	Deadliest Catch	113	将一块巨型鲨鱼排交给艾萨拉塔伦迪斯营地的伯杜恩·崖酿	Bring a Mammoth Shark Steak to Berdun Cliffbrew
Q90647	57	54	山岳法杖	The Staff of the Mountain	114	将山岳法杖带给永恒之巅的蒂亚拉·白鬃	Bring the Staff of the Mountain to Tiala Whitemane
Q91611	56	50	致命捕捞	Deadliest Catch	115	将一块巨型鲨鱼排交给瓦罗莫克的库尔	Bring a Mammoth Shark Steak to Kurll
Q92065	60	47	光复黑喉	Blackmaw Reclamation	116	将瓦罗克斯·暗蹄的头颅交给乌索兰的护门者拉格罗尔	Bring Varrox Bleakhoof's Head to Rageroar
Q92169	59	54	清算黑棘契约	Paying Back the Pact	117	对永恒之巅的10名黑棘契约成员使用山岳法杖，驱散他们的结界后再将其消灭	Use the Staff on 10 Blackthorne Pact members, then kill them
Q92171	58	54	飞向高空	Taking to New Heights	114	前往海加尔山的艾维娜圣殿，寻求啸天者欧穆隆的帮助	Seek Skylord Omnuron at the Shrine of Aviana
Q92317	58	54	窃取的生命	Stolen Life	118	从海加尔山废墟中的天灾军团身上获取一滴失落生命之滴，然后返回凯萨拉斯处	Get a Drop of Stolen Life; return to Ketharas
Q92335	59	54	军团高地的灰烬	Ashes of the Legion Ascent	119	从海加尔山的达尔苟废墟中取回一小撮阿兹加洛的灰烬	Fetch Azgalor's Ashes from Dae'gun
Q92500	58	54	天空的碎片	A Bit of the Sky	120	在海加尔山的虫翅鹰身人巢穴中找到地平线明珠，并将它带给凯萨拉斯	Bring the Jewel of the Horizon to Ketharas
Q92612	58	54	来自月光林地的援助	Aid from Moonglade	114	前往月光林地的永夜港，代表凯萨拉斯向德迪利特·星焰寻求帮助	Ask Dendrite Starblaze in Moonglade for aid
Q92833	60	54	维罕之陨	Ve'han's Fall	117	使用山岳法杖，剥离维罕·攫爪窃取的力量，然后将他消灭	Use the Staff to strip Ve'han Talongrasp's power, then kill him
Q93773	58	54	契约	The Pact	3	向海加尔山的凯萨拉斯复命	Report back to Ketharas
Q93848	60	54	大功告成	Work Well Done	117	返回凯萨拉斯处，向他报告永恒之巅发生的事情	Report back to Ketharas
Q95006	58	54	失窃的力量	Stolen Power	121	准备好后与奥洛凯交谈，看看他从微光树枝中得知了什么	Speak with Orokai
Q95194	53	48	塞拉摩的内线	Our Man in Theramore	122	寻找驻扎在塞拉摩岛的军情七处特工	Find the SI:7 agent in Theramore
Q95196	53	48	当心背后！	Watch Yer Back	123	前往尘泥沼泽与萨利·麦克利里会合，了解关于任务的更多细节	Meet Sully McCleary
Q95198	53	48	国王归来？	The Return of the King?	124	使用军情七处伪装套件，在塞拉摩法师塔内窃听吉安娜及其心腹的密谈	Use the SI:7 Disguise Kit to eavesdrop on Jaina
Q95262	53	48	秘密监狱	The Secret Prison	124	潜入奥卡兹监狱，查明暴风城国王的下落	Enter Alcaz Prison; learn Varian Wrynn's fate
Q95263	53	48	沉重的噩耗	Somber News	125	返回尘泥沼泽，向萨利·麦克利里复命	Return to Sully McCleary
Q95264	53	48	事关重大	Shaw Needs To Know	124	将情报面呈暴风城的马迪亚斯·肖尔	Bring the news to Mathias Shaw
Q95483	53	48	大酋长必须知情	Thrall Needs to Know	125	前往奥格瑞玛，将瓦里安·乌瑞恩的死讯呈报给萨尔	Tell Thrall of Varian Wrynn's fate
Q95790	60	55	可消化的研究	Digestible Research	125	前往塑造者之台，收集15张消化了一半的日记书页（交给铁炉堡的索里奥斯馆长）	Collect 15 Partially Digested Journal Pages
Q95924	60	55	挖掘场的恐慌	Panic at the Digsite	126	在塑造者之台消灭6只暴掠龙女王、9只铁皮暴掠龙以及毒脊	Kill 6 Ravasaur Matriarchs, 9 Ironhide Ravasaurs and Venomridge
Q95925	60	55	绘制前路	Mapping the Way Forward	126	在塑造者之台找到那些有趣的地标，并在每处地点填补探险者地图	Map 5 landmarks in Shaper's Terrace
Q95926	60	55	暗影水晶	The Dark Crystal	127	前往塑造者之台，在无色水晶附近采集一块耗尽的水晶碎片	Gather a Drained Crystal Fragment
Q95928	60	55	晶化元素	Crystalline Elements	128	前往塑造者之台，为玛耶娜·寻地者带回潮湿的水晶、充能的水晶、有毒的水晶和炽热的水晶各一块	Bring Mayena a Moist, Charged, Noxious and Fiery Crystal
Q96131	58	54	老顽固，老朋友	An Oldstone But An Old Friend	129	将微光树枝交给凯萨拉斯	Take the Branch to Ketharas
Q96209	58	54	古树奥洛凯	The Ancient, Orokai	3	找到月光林地的奥洛凯	Find Orokai in Moonglade
Q96321	58	54	垂死的神灵	The Dying God	130	在海加尔山寻找可能对微光法杖感兴趣的人	Find someone interested in the Faintly Glowing Staff
Q96930	58	54	善变的乌鸦	The Capricious Corvid	114	回到好奇的乌鸦那里	Return to the Curious Crow
Q96931	58	54	向山顶进发	Heading Up the Mountain	129	在俯瞰宁静摇篮的桥上触碰乌鸦雕像，呼唤荒野之神杰雷曼	Touch the Crow Effigy to call Jereman
Q96939	58	54	生与死的平衡	The Balance of Life and Death	131	与荒野之神玛罗西斯交谈	Speak to Marrosis
Q96964	59	54	一个聪明的家伙	A Clever Creature	131	与荒野之神雷纳拉德交谈	Speak to Renalard
Q97049	60	55	渗漏的软泥怪精华	Essence of Seeping Slimes	132	在塑造者之台收集8份渗漏的软泥怪精华	Gather 8 Seeping Slime Essence
N1	图拉克·符文图腾	Turak Runetotem	雷霆崖	Thunder Bluff	AWwL9EQ
N2	玛斯雷·驭熊者	Mathrengyl Bearwalker	达纳苏斯	Darnassus	AWxFiBU
N3	德迪利特·星焰	Dendrite Starblaze	月光林地	Moonglade	AWqIyEy
N4	塔加里	Tajarri	月光林地	Moonglade	AWqFtGR
N5	克拉兰克	Krakle	安戈洛环形山	Un'Goro Crater	AWpE1H4
N6	阿塔莱流放者	Atal'ai Exile	辛特兰	The Hinterlands	AWRFSLw
N7	希尔恩·火结	Searn Firewarder	奥格瑞玛	Orgrimmar	AWuF8F5
N8	梅纳拉·沃伦德	Menara Voidrender	贫瘠之地	The Barrens	AWFJxFj
N9	詹妮亚·坎农	Jennea Cannon	暴风城	Stormwind City	AWtHwNa
N10	塔贝萨	Tabetha	尘泥沼泽	Dustwallow Marsh	AWlHNI7
N11	大法师提尔斯	Magus Tirth	千针石林	Thousand Needles	AWhMPL1
N12	安娜斯塔西娅·哈特威尔	Anastasia Hartwell	幽暗城	Undercity	AWyNTBk
N13	首席工程师沙克斯·比格维兹	Chief Engineer Bilgewhizzle	塔纳利斯	Tanaris	AWmINEd
N14	诺格	Nogg	奥格瑞玛	Orgrimmar	AWuL4D-
N15	狮鹫管理员沙拉克·鹰斧	Gryphon Master Talonaxe	辛特兰	The Hinterlands	AWRBiG9
N16	萨迪斯·格希德	Thadius Grimshade	诅咒之地	Blasted Lands	AWLKdDD
N17	卡拉然·温布雷	Kalaran Windblade	灼热峡谷	Searing Gorge	AWTGHGG
N18	侍卫玛特拉克	Squire Maltrake	灼热峡谷	Searing Gorge	AWTGIGG
N19	黑龙的财宝	Hoard of the Black Dragonflight	灼热峡谷	Searing Gorge	AWTGFGG
N20	叶基亚	Yeh'kinya	塔纳利斯	Tanaris	AWmKeDg
N21	皇家历史学家阿克瑟努斯	Royal Historian Archesonus	铁炉堡	Ironforge	AWvGAIp
N22	破碎的木筏	A Wrecked Raft	安戈洛环形山	Un'Goro Crater	AWpJ2Ku
N23	小背包	A Small Pack	安戈洛环形山	Un'Goro Crater	AWpJ3Kz
N24	桑德哈特	Thunderheart	荒芜之地	Badlands	AWKAhHj
N25	林克	Linken	安戈洛环形山	Un'Goro Crater	AWpG_BR
N26	多诺瓦·雪山	Donova Snowden	冬泉谷	Winterspring	AWsE5HE
N27	加里杨	Gaeriyan	塔纳利斯	Tanaris	AWmIbDp
N28	明显的墓碑	A Conspicuous Gravestone	塔纳利斯	Tanaris	AWmIaEj
N29	科琳	J.D. Collie	安戈洛环形山	Un'Goro Crater	AWpGjAb
N30	神射手贾拉玛弗	Galamav the Marksman	荒芜之地	Badlands	AWKA8Hd
N31	指挥官哥沙克	Commander Gor'shak	黑石深渊	Blackrock Depths	
N32	萨尔	Thrall	奥格瑞玛	Orgrimmar	AWuE9F6
N33	铁炉堡公主茉艾拉·铜须	Princess Moira Bronzebeard	黑石深渊	Blackrock Depths	
N34	艾瑞丹·蓝风	Eridan Bluewind	费伍德森林	Felwood	AWoICMv
N35	塞勒斯·萨雷芬图斯	Cyrus Therepentous	燃烧平原	Burning Steppes	AWUO3E8
N36	格拉克·洛克鲁布	Grark Lorkrub	燃烧平原	Burning Steppes	AWUGSFW
N37	雷克斯洛特	Lexlort	荒芜之地	Badlands	AWKA7Hc
N38	拉格纳·雷酒	Ragnar Thunderbrew	丹莫罗	Dun Morogh	AWSHUIM
N39	恩诺哈尔·雷酒	Enohar Thunderbrew	诅咒之地	Blasted Lands	AWLJ8DO
N40	军官高图斯	Warlord Goretooth	荒芜之地	Badlands	AWKA6Hb
N41	药剂师金格	Apothecary Zinge	幽暗城	Undercity	AWyH1Ko
N42	暗法师薇薇安·拉格雷	Shadowmage Vivian Lagrave	荒芜之地	Badlands	AWKAdHe
N43	娜玛拉小姐	Mistress Nagmara	黑石深渊	Blackrock Depths	
N44	国王麦格尼·铜须	King Magni Bronzebeard	铁炉堡	Ironforge	AWvGHIy
N45	卡兰·巨锤	Kharan Mighthammer	黑石深渊	Blackrock Depths	
N46	物品：空的火酒瓶	Item: Empty Firewater Flask	冬泉谷	Winterspring	
N47	死木蒸锅	Deadwood Cauldron	费伍德森林	Felwood	AWoJaA6
N48	奥里克斯	Aurius	斯坦索姆	Stratholme	
N49	贝蒂娜·比格辛克	Betina Bigglezink	东瘟疫之地	Eastern Plaguelands	AWPLNHz
N50	尼古拉斯·瑟伦霍夫公爵	Duke Nicholas Zverenhoff	东瘟疫之地	Eastern Plaguelands	AWPLMH1
N51	物品：巴纳扎尔的头颅	Item: Head of Balnazzar	斯坦索姆	Stratholme	
N52	玛克斯韦尔·泰罗索斯男爵	Lord Maxwell Tyrosus	东瘟疫之地	Eastern Plaguelands	AWPLPHk
N53	艾瓦·萨克霍夫	Eva Sarkhoff	西瘟疫之地	Western Plaguelands	AWOK-Lh
N54	银色黎明军官普尔哈特	Argent Officer Pureheart	西瘟疫之地 · 冰风岗	Western Plaguelands - Chillwind Camp	AWOGtNE
N55	银色黎明军官加鲁什	Argent Officer Garush	提瑞斯法林地 · 壁垒	Tirisfal Glades - The Bulwark	AWMNAKt
N56	提里奥·弗丁	Tirion Fordring	东瘟疫之地	Eastern Plaguelands	AWPA0Fk
N57	画家瑞弗蕾	Artist Renfray	西瘟疫之地	Western Plaguelands	AWOKSLy
N58	巫女麦兰达	Myranda the Hag	西瘟疫之地	Western Plaguelands	AWOH8MK
N59	大领主泰兰·弗丁	Highlord Taelan Fordring	西瘟疫之地	Western Plaguelands	AWOGkCU
N60	瑟琳德拉	Selendra	凄凉之地	Desolace	AWjENMJ
N61	守护者玛兰迪斯	Keeper Marandis	凄凉之地	Desolace	AWjJ-Br
N62	半人马贱民	Centaur Pariah	凄凉之地	Desolace	AWjH4Nj
N63	战争大师拉格隆德	Warmaster Laggrond	奥特兰克山脉 · 奥特兰克山谷部落入口	Alterac Mountains - AV Horde entrance	AWIJvJN
N64	哈格丁中尉	Lieutenant Haggerdin	奥特兰克山脉 · 奥特兰克山谷联盟入口	Alterac Mountains - AV Alliance entrance	AWIGLMs
N65	辛德拉古灵	Shen'dralar Ancient	厄运之槌 · 西区庭院	Dire Maul - West courtyard	
N66	拉托尼库斯·月矛	Latronicus Moonspear	菲拉斯	Feralas	AWkEwHO
N67	塔罗·刺蹄	Talo Thornhoof	菲拉斯	Feralas	AWkL6G2
N68	公告员高拉克	Warcaller Gorlach	奥格瑞玛	Orgrimmar	AWuF4Ly
N69	公告员古德曼	Crier Goodman	暴风城	Stormwind City	AWtI0Ll
N70	物品：圣光之力	Item: The Light and How to Swing It	厄运之槌	Dire Maul	
N71	物品：束缚之影	Item: Harnessing Shadows	厄运之槌	Dire Maul	
N72	物品：光明不会告诉你的事情	Item: Holy Bologna: What the Light Won't Tell You	厄运之槌	Dire Maul	
N73	物品：你与冰霜震击	Item: Frost Shock and You	厄运之槌	Dire Maul	
N74	物品：翡翠梦境	Item: The Emerald Dream	厄运之槌	Dire Maul	
N75	萨格尼	Sagorne Creststrider	奥格瑞玛	Orgrimmar	AWuGDFn
N76	作战公告！	Call to Arms!	辛特兰	The Hinterlands	AWRMXMW
N77	物品：元素套牌	Item: Elementals Deck			
N78	吉瓦斯·格里加特	Gelvas Grimegate	莫高雷	Mulgore	AWEF9G_
N79	卡瑞·雷角	Kary Thunderhorn	雷霆崖	Thunder Bluff	AWwJJNz
N80	奥汀克	Ogtinc	艾萨拉	Azshara	AWnGoGq
N81	奥莫克	Ormok	奥格瑞玛	Orgrimmar	AWuG3Ii
N82	乔拉齐·拉文霍德公爵	Lord Jorach Ravenholdt	奥特兰克山脉	Alterac Mountains	AWINcMV
N83	大法师克希雷姆	Archmage Xylem	艾萨拉	Azshara	AWnEkGS
N84	瑟斯顿·科萨恩	Thurston Xane	雷霆崖	Thunder Bluff	AWwD8DS
N85	高阶牧师劳瑞娜	High Priestess Laurena	暴风城	Stormwind City	AWtHvG-
N86	指挥官玛尔利斯	Commander Mar'alith	希利苏斯	Silithus	AWrHsFW
N87	鲁特加尔·雕石	Rutgar Glyphshaper	希利苏斯	Silithus	AWrGdN1
N88	弗兰卡·石桥	Frankal Stonebridge	希利苏斯	Silithus	AWrGYN5
N89	地质学家拉克斯班	Geologist Larksbane	希利苏斯	Silithus	AWrHxF3
N90	哈洛姆	Haromm	悲伤沼泽	Swamp of Sorrows	AWbHiJD
N91	捕风者巴斯拉	Bath'rah the Windwatcher	奥特兰克山脉	Alterac Mountains	AWIMlKd
N92	指挥官阿什拉姆·瓦罗菲斯特	Commander Ashlam Valorfist	西瘟疫之地	Western Plaguelands	AWOGrNI
N93	格雷森·沙东布瑞克公爵	Lord Grayson Shadowbreaker	暴风城	Stormwind City	AWtHkH2
N94	高阶牧师赛尔丹尼斯	High Priest Thel'danis	西瘟疫之地	Western Plaguelands	AWOIINB
N95	德米赛特·克劳斯	Demisette Cloyce	暴风城	Stormwind City	AWtGINS
N96	伊普斯	Impsy	费伍德森林	Felwood	AWoGeHC
N97	部落英雄的灵魂	Fallen Hero of the Horde	悲伤沼泽	Swamp of Sorrows	AWbFXKV
N98	纳菲恩	Nafien	费伍德森林	Felwood	AWoKIBR
N99	萨尔法	Salfa	冬泉谷	Winterspring	AWsEVFZ
N100	德莉亚娜	Deliana	铁炉堡	Ironforge	AWvGzIO
N101	莫克瓦尔	Mokvar	奥格瑞玛	Orgrimmar	AWuFeF_
N102	穆克斯·玛纳斯卡波	Mux Manascrambler	塔纳利斯	Tanaris	AWmINEQ
N103	安泰恩·哈尔蒙	Anthion Harmon	东瘟疫之地	Eastern Plaguelands	AWPEFBx
N104	伊思达·哈尔蒙	Ysida Harmon	东瘟疫之地	Eastern Plaguelands	
N105	法尔林·树影	Falrin Treeshaper	厄运之槌	Dire Maul	
N106	伯德雷	Bodley	黑石山	Blackrock Mountain	
N107	伯德雷	Bodley	黑石塔	Blackrock Spire	
N108	瓦塔拉克公爵之魂	Spirit of Lord Valthalak	黑石山	Blackrock Mountain	
N109	伯德雷	Bodley	铁炉堡	Ironforge	
N110	伯德雷	Bodley	奥格瑞玛	Orgrimmar	
N111	托尔瓦·寻路者	Torwa Pathfinder	安戈洛环形山	Un'Goro Crater	AWpLML4
N112	加里昂·温德尔（联盟）/ 欧文·萨德（部落）	Garion Wendell (Alliance) / Owen Thadd (Horde)	暴风城 / 幽暗城	Stormwind City / Undercity	
N113	伯杜恩·崖酿	Berdun Cliffbrew	艾萨拉 · 塔伦迪斯营地	Azshara - Talrendis Point	AWnB-MG
N114	凯萨拉斯	Ketharas	海加尔山	Mount Hyjal	AmyLdMz
N115	库尔	Kurll	艾萨拉 · 瓦罗莫克	Azshara - Valormok	AWnDaIJ
N116	护门者拉格罗尔	Gatekeeper Rageroar	艾萨拉 · 乌索兰	Azshara - Ursolan	AWnGoDR
N117	蒂亚拉·白鬃	Tiala Whitemane	海加尔山	Mount Hyjal	AmyKwH6
N118	玛罗西斯	Marrosis	海加尔山	Mount Hyjal	AmyEPH0
N119	雷纳拉德	Renalard	海加尔山	Mount Hyjal	AmyJYHu
N120	啸天者欧穆隆	Skylord Omnuron	海加尔山	Mount Hyjal	AmyIfKA
N121	奥洛凯	Orokai	月光林地	Moonglade	AWqGfG0
N122	马迪亚斯·肖尔	Master Mathias Shaw	暴风城	Stormwind City	AWtMPLD
N123	萨利·麦克利里	Sully McCleary	尘泥沼泽	Dustwallow Marsh	AWlKWHD
N124	萨利·麦克利里	Sully McCleary	尘泥沼泽	Dustwallow Marsh	AWlJ7Gn
N125					
N126	索里奥斯馆长	Curator Thorius	铁炉堡	Ironforge	AWvLLCd
N127	大药剂师法拉尼尔	Master Apothecary Faranell	幽暗城	Undercity	AWyHoK1
N128	玛耶娜·寻地者	Mayena Earthseeker	莫高雷	Mulgore	AWEFdDd
N129	好奇的乌鸦	Curious Crow	海加尔山	Mount Hyjal	AmyHjNZ
N130	维利西安	Velician	海加尔山	Mount Hyjal	AmyFvMP
N131	杰雷曼	Jereman	海加尔山	Mount Hyjal	AmyGdHF
N132	化学家弗雷	Chemist Fuely	幽暗城	Undercity	AWyHbLd
O28	在月神湖寻找神殿灵珠，把它带到月光林地西北部的雷姆洛斯神殿去。在神殿中使用神殿灵珠，然后与神殿中的塔加里谈话来完成试炼。	Find a Shrine Bauble in Lake Elune'ara, and take it to the Shrine of Remulos in northwestern Moonglade. Once there, use the Shrine Bauble. You must speak with Tajarri at the shrine afterwards in order to complete the trial.
O29	在月神湖寻找神殿灵珠，把它带到月光林地西北部的雷姆洛斯神殿去。在神殿中使用神殿灵珠，然后与神殿中的塔加里谈话来完成试炼。	Find a Shrine Bauble in Lake Elune'ara, and take it to the Shrine of Remulos in northwestern Moonglade. Once there, use the Shrine Bauble. You must speak with Tajarri at the shrine afterwards in order to complete the trial.
O30	寻找水兽耐力坠饰和水兽敏捷坠饰。与月光林地的居民谈一谈，找出这些东西可能被放在哪里。 在雷姆洛斯神殿附近将海狮坠饰的两部分合而为一。 将合并好的坠饰交给月光林地永夜港中的德迪利特·星焰。	Find the Half Pendant of Aquatic Agility and the Half Pendant of Aquatic Endurance. Speak with the residents of Moonglade to learn clues as to where these items may be located. Form the Pendant of the Sea Lion from the two pendant halves. You need to be in proximity of the Shrine of Remulos to do this. Bring the joined pendant to Dendrite Starblaze in the village of Nighthaven, Moonglade.
O272	寻找水兽耐力坠饰和水兽敏捷坠饰。与月光林地的居民谈一谈，找出这些东西可能被放在哪里。 在雷姆洛斯神殿附近将海狮坠饰的两部分合而为一。 将合并好的坠饰交给月光林地永夜港中的德迪利特·星焰。	Find the Half Pendant of Aquatic Agility and the Half Pendant of Aquatic Endurance. Speak with the residents of Moonglade to learn clues as to where these items may be located. Form the Pendant of the Sea Lion from the two pendant halves. You need to be in proximity of the Shrine of Remulos to do this. Bring the joined pendant to Dendrite Starblaze in the village of Nighthaven, Moonglade.
O974	安戈洛尔环形山的克拉兰克要你去找到火羽山中温度最高的地方。 当你找到一个看上去很热的地方时，就右键点击温度计来测量当地的温度。不断尝试，直到你找到温度最高的地方。	Krakle in Un'Goro Crater wants you to find the hottest area of Fire Plume Ridge. Whenever you find a hot spot, right click the thermometer to check the temperature. Keep looking until you find the hottest one.
O1799	在棘齿城外的塔里与梅纳拉的侍僧们谈话，选择自己修行的方式。 然后给尘泥沼泽的塔贝萨带去一颗地狱火珠。	Speak to Menara's acolytes inside the tower above Ratchet and choose one of their paths to follow. Afterwards, bring an Infernal Orb to Tabetha in Dustwallow Marsh.
O3701	到燃烧平原的索瑞森废墟中去，从索瑞森遗物上搜集信息。当你收集到足够的信息之后，就回到皇家历史学家阿克瑟努斯那里。	Venture to the Ruins of Thaurissan in the Burning Steppes and recover information from the Thaurissan Relics. Return to Royal Historian Archesonus when you have recovered the information.
O3909	去菲拉斯找格雷甘·山酒。从他那里问到获取视灵药剂的方法，然后向冬泉谷的多诺瓦·雪山复命。	Seek out Gregan Brewspewer in northern Feralas. From him, learn how you may acquire the Videre Elixir, then return to Donova Snowden in Winterspring.
O3962	到马绍尔营地南边的火羽山去。 找到火焰使者，并使用图腾除掉它的防护光环。在击败它之后从洞中取得金色火焰。	Travel to Fire Plume Ridge, south of Marshal's Refuge. Find Blazerunner and use the totem to remove his protective aura. Once he has been defeated, acquire the Golden Flame from the cave.
O3981	在黑石深渊里找到指挥官哥沙克。 在那幅草图上画着的是一个铁栏后面的兽人，也许你应该到某个类似监狱的地方去找找看。	Find Commander Gor'shak in Blackrock Depths. You recall that the crudely drawn picture of the orc included bars drawn over the portrait. Perhaps you should search for a prison of some sort.
O4001	与卡兰·巨锤谈一谈，收集关于绑架公主铁炉堡公主茉艾拉·铜须这一事件的情报。将情报反馈给奥格瑞玛城里的萨尔。 哥沙克提到过卡兰被关在附近的某个牢房中。	Speak with Kharan Mighthammer and gather information about Princess Moira Bronzebeard's kidnapping. Take that information to Thrall in Orgrimmar. You recall Gor'shak mentioning that Kharan is being held in a cell nearby.
O4005	把阿奎尔之书、银爪和铁树之心带到塔纳利斯去。 使用这本书召唤亚奎门塔斯。 在图腾完成之后，把它交给马绍尔营地的科琳。	Take the Book of Aquor, the Silvery Claws, and the Irontree Heart to Tanaris. Use the Book of Aquor to summon Aquementas. After you have the completed totem, take it to J.D. Collie in Marshal's Refuge.
O4024	到黑石深渊去杀掉贝尔加。 你只知道这个巨型怪物住在黑石深渊的最深处。记住你要使用特殊的黑龙皮从贝尔加的尸体上采集烈焰精华。 将你采集到的烈焰精华交给塞勒斯·萨雷芬图斯。	Travel to Blackrock Depths and slay Bael'Gar. You only know that the giant resides inside Blackrock Depths. Remember to use the Altered Black Dragonflight Molt on Bael'Gar's remains to capture the Fiery Essence. Return the Encased Fiery Essence to Cyrus Therepentous.
O4121	押送你的囚犯格拉克·洛克鲁布。穿过燃烧平原和黑石山脉，一直走到灼热峡谷。 雷克斯洛特曾经告诉过你，他会让他的人等在黑石山脉的另外一边准备接收格拉克。 另外，你还要把瑟银镣铐一并还给雷克斯洛特。	Escort your prisoner, Grark Lorkrub, through Burning Steppes and through Blackrock Mountain to the Searing Gorge. You recall Lexlort mentioning that he would have his men waiting on the other side to take Grark into custody. You will also be required to hand over your Thorium Shackles to Lexlort.
O4122	到燃烧平原去找到格拉克·洛克鲁布。你回忆起雷克斯洛特曾经提起过，格拉克应该是在一座大型的黑石要塞中。 当你找到格拉克·洛克鲁布之后，用瑟银镣铐把他铐起来，然后将其带回灼热峡谷。雷克斯洛特会让他的部下等在那里接应你。	Travel to the Burning Steppes and find Grark Lorkrub. You recall Lexlort mentioning that he was last seen in a massive Blackrock fortress. When you find Grark Lorkrub, use the Thorium Shackles to bind him and then lead him back through Blackrock Mountain to the Searing Gorge. Lexlort will have his men waiting on the other side to take Grark into custody.
O4341	去黑石深渊找到卡兰·巨锤。 国王提到卡兰在那里负责看守囚犯——也许你应该在监狱附近寻找他。	Travel to Blackrock Depths and find Kharan Mighthammer. The King mentioned that Kharan was being held prisoner there - perhaps you should try looking for a prison.
O4903	杀死欧莫克大王、指挥官沃恩和维姆萨拉克。找到重要的黑石文件，然后向卡加斯的军官高图斯汇报。	Slay Highlord Omokk, War Master Voone, and Overlord Wyrmthalak. Recover Important Blackrock Documents. Return to Warlord Goretooth in Kargath when the mission has been accomplished.
O4941	和奥格瑞玛的伊崔格谈一谈。讨论完毕后，咨询萨尔的意见。 你回忆起曾在萨尔的大厅中见过伊崔格。	Speak with Eitrigg in Orgrimmar. When you have discussed matters with Eitrigg, seek council from Thrall. You recall having seen Eitrigg in Thrall's chamber.
O5212	从斯坦索姆找回20个瘟疫肉块，并把它们交给贝蒂娜·比格辛克。你觉得斯坦索姆中的生灵都不大可能长着肉……	Recover 10 Plagued Flesh Samples from Stratholme and return them to Betina Bigglezink. You suspect that any creature in Stratholme would have said flesh sample.
O5382	在通灵学院中找到瑟尔林·卡斯迪诺夫教授。杀死他，并烧毁艾瓦·萨克霍夫和卢森·萨克霍夫的遗体。任务完成后就回到艾瓦·萨克霍夫那儿。	Find Doctor Theolen Krastinov inside the Scholomance. Destroy him, then burn the Remains of Eva Sarkhoff and the Remains of Lucien Sarkhoff. Return to Eva Sarkhoff when the task is complete.
O5384	带着无辜者之血回到通灵学院，将它放在门廊的火盆下面，基尔图诺斯会前来吞噬你的灵魂。 勇敢地战斗吧，不要退缩！杀死基尔图诺斯，然后回到艾瓦·萨克霍夫那儿。	Return to the Scholomance with the Blood of Innocents. Find the porch and place the Blood of Innocents in the brazier. Kirtonos will come to feast upon your soul. Fight valiantly, do not give an inch! Destroy Kirtonos and return to Eva Sarkhoff.
O5515	在通灵学院找到詹迪斯·巴罗夫并打败她。从她的尸体上找到卡斯迪诺夫的恐惧之袋，然后将其交给艾瓦·萨克霍夫。	Locate Jandice Barov in the Scholomance and destroy her. From her corpse recover Krastinov's Bag of Horrors. Return the bag to Eva Sarkhoff.
O5544	在东瘟疫之地搜索腐肉虫和腐肉吞噬者。杀了它们并收集它们的肉。当你收集到15块食腐虫肉块之后，就回到提里奥·弗丁那里。	Seek out the Carrion Grubs and Devourers of the region. Slay them and harvest their meat. Return to Tirion Fordring when you have gathered 15 Slabs of Carrion Worm Meat.
O5848	到瘟疫之地北部的斯坦索姆去。你可以在血色十字军堡垒中找到“爱与家庭”这幅画，它被隐藏在另一幅描绘两个月亮的画之后。 把这幅画还给提里奥·弗丁。	Travel to Stratholme, in the northern part of the Plaguelands. It is in the Scarlet Bastion that you will find the painting 'Of Love and Family,' hidden behind another painting depicting the twin moons of our world. Return the painting to Tirion Fordring.
O5862	和巫女麦兰达交谈以获得血色幻象的效果。在血色幻象的掩护下深入壁炉谷，将提里奥的礼物交给大领主泰兰·弗丁。 壁炉谷在北方，泰兰应该在玛登霍尔德城堡里面。	Speak to Myranda to gain the Scarlet Illusion. Travel to Hearthglen while under the Scarlet Illusion and deliver Tirion's Gift to Highlord Taelan Fordring. Hearthglen is to the north, Taelan should be inside of Mardenholde Keep.
O7181	血怒者科尔拉克躲在冰斧洞穴的深处。据说只有在第1001个冰斧巨魔被干掉的时候，这个强大的冰斧巨魔领袖才会出现。 到冰斧洞穴中去，杀掉所有挡在你面前的巨魔，直到科尔拉克出现为止。杀掉科尔拉克，然后向拉格隆德复命。	According to legend, the leader of the mighty Winterax trolls appears at will to wreak havoc on the denizens of Alterac Valley. Should Korrak make himself known, destroy him and return to Warmaster Laggrond.
O7461	你必须干掉5座水晶塔周围的守卫，那5座水晶塔维持着关押伊莫塔尔的监狱。一旦水晶塔的能量被削弱，伊莫塔尔周围的能量力场就会消散。 进入伊莫塔尔的监狱，干掉站在中间的那个恶魔。最后，在图书馆挑战托塞德林王子。 当任务完成之后，到庭院中去找辛德拉古灵。	You must destroy the guardians surrounding the 5 Pylons that power the Prison of Immol'thar. Once the Pylons have powered down, the force field surrounding Immol'thar will have dissipated. Enter the Prison of Immol'thar and eradicate the foul demon that stands at its heart. Finally, confront Prince Tortheldrin in Athenaeum. Return to the Shen'dralar Ancient in the courtyard should you complete this quest.
O7462	返回图书馆去找到辛德拉的宝藏。拿取你的奖励吧！	Return to the Athenaeum and find the Treasure of the Shen'dralar. Claim your reward!
O7861	你必须杀掉邪恶祭司海克斯和20名邪枝精英守卫。任务完成之后回到辛特兰的恶齿村，向断齿族长报告。 你可以在辛特兰的邪枝巨魔城市辛萨罗的顶部找到他们。	You have been ordered to slay Vile Priestess Hexx and 20 Vilebranch Aman'zasi Guards. See Primal Torntusk at Revantusk Village in the Hinterlands once this task is complete. Vile Priestess Hexx and the Aman'zasi Guards can be found atop Jintha'alor in the Hinterlands.
O7862	你必须消灭20个邪枝狂战士、20个邪枝暗影猎手、20个邪枝饮血者和20个邪枝噬魂者。 完成任务之后向辛特兰恶齿村的断齿族长复命。	You have been tasked with the decimation of 20 Vilebranch Berserkers, 20 Vilebranch Shadow Hunters, 20 Vilebranch Blood Drinkers, and 20 Vilebranch Soul Eaters. Should you complete this task, return to Primal Torntusk at Revantusk Village in the Hinterlands.
O7877	返回图书馆去找到辛德拉的宝藏。拿取你的奖励吧！	Return to the Athenaeum and find the Treasure of the Shen'dralar. Claim your reward!
O8153	将一副完好的苔蹄快步者鹿角交给艾萨拉的奥汀克。奥汀克居住在埃达拉斯废墟东北部的悬崖顶。	Bring a pair of Perfect Courser Antlers to Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast of the Ruins of Eldarath.
O8255	收集4份健康的野鹿腺体，把它们交给艾萨拉的奥汀克。奥汀克住在埃达拉斯废墟东北部悬崖的顶部。	Acquire 4 Healthy Courser Glands and bring them to Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast the Ruins of Eldarath.
O8257	前往沉没的阿塔哈卡神庙，杀死绿龙摩弗拉斯，将他的血液交给费伍德森林中的格雷塔·苔蹄。沉没的神庙的入口就在悲伤沼泽中。	Kill Morphaz in the sunken temple of Atal'Hakkar, and return his blood to Greta Mosshoof in Felwood. The entrance to the sunken temple can be found in the Swamp of Sorrows.
O8258	在斯坦索姆地下室的尸骨储藏所的中心使用预言水晶球。然后你必须与被召唤出来的幽灵作战。击败这些幽灵之后，死亡骑士达克雷尔才会出现，你的任务就是击败他。 把死亡骑士达克雷尔的头颅交给奥格瑞玛智慧谷的萨格尼。	Use the Divination Scryer in the heart of the Great Ossuary's basement in the Scholomance. Doing so will bring forth spirits you must fight. Defeating these spirits will summon forth Death Knight Darkreaver; defeat him. Bring Darkreaver's Head to Sagorne Creststrider in the Valley of Wisdom, Orgrimmar.
O8304	希利苏斯塞纳里奥要塞的指挥官玛尔利斯想要你询问铜须营地的矮人。你可以在塞纳里奥要塞以南找到铜须营地。 一旦你收集到有用的信息，就回到指挥官玛尔利斯那儿。	Commander Mar'alith at Cenarion Hold in Silithus wants you to question the inhabitants of Bronzebeard's Encampment. You will find Bronzebeard's Encampment south of Cenarion Hold. Once you have gathered the requested information, return to Commander Mar'alith.
O8309	希利苏斯铜须营地的鲁特加尔·雕石想要你前往亚什虫巢、佐拉虫巢和雷戈虫巢，从虫巢中的雕文水晶上取下拓文。 使用地质学家的抄录工具包获取古老雕文的摹本。完成任务后回到鲁特加尔·雕石那儿。	Rutgar Glyphshaper at Bronzebeard's Encampment in Silithus wants you to venture to Hive'Ashi, Hive'Zora, and Hive'Regal and recover Glyphed Rubbings from the Glyphed Crystals of each hive. Use the Geologist's Transcription Kit to make a reasonable facsimile of the ancient glyphs. Return to Rutgar Glyphshaper when you complete this task.
O8310	希利苏斯铜须营地的弗兰卡·石桥想让你取回一个亚什异种虫脑、一个佐拉异种虫脑和一个雷戈异种虫脑。完成任务后回到弗兰卡那儿。	Frankal Stonebridge at Bronzebeard's Encampment in Silithus wants you to recover a Hive'Zora Silithid Brain, Hive'Ashi Silithid Brain, and a Hive'Regal Silithid Brain. Return to Frankal when you have completed this task.
O8314	铜须营地的鲁特加尔·雕石想让你将雕文水晶棱柱交给希利苏斯塞纳里奥要塞的地质学家拉克斯班。	Rutgar Glyphshaper at Bronzebeard's Encampment wants you to deliver the Glyphed Crystal Prism to Geologist Larksbane at the Cenarion Hold in Silithus.
O8315	希利苏斯塞纳里奥要塞的地质学家拉克斯班想让你从其拉虫人使者那里取回水晶分解装置。 你已经奉命将召唤雕文带往塞纳里奥要塞以南的格拉卡洛之骨处，将它们从沙中引出。一旦其拉虫人使者露面，就杀死它，获得水晶分解装置。成功之后回到地质学家拉克斯班那儿去。 你必须召集一支强大的军队来完成这项任务，<name>！	Geologist Larksbane at Cenarion Hold in Silithus wants you to recover the Crystal Unlocking Mechanism from the Qiraji Emissary. You have been instructed to take the Glyphs of Calling to the Bones of Grakkarond, south of Cenarion Hold, and draw them in the sand. Should the Qiraji Emissary appear, slay it and recover the Crystal Unlocking Mechanism. Return to Geologist Larksbane if you succeed. Assemble an army for this task, $N!
O8464	萨尔法要你去杀死8个冬泉萨满祭司、8个冬泉巢穴守卫和8个冬泉巨熊怪。萨尔法就站在冬泉谷的木喉要塞入口处。	Salfa wants you to kill 8 Winterfall Shaman, 8 Winterfall Den Watchers, and 8 Winterfall Ursa. Salfa is located just outside the entrance to Timbermaw Hold in Winterspring.
O8921	将1个精密奥金转换器、4份强效不灭精华、10瓶石鳞鱼油、25份火山灰和40枚金币交给加基森的穆克斯·玛纳斯卡波。	Return to Mux Manascrambler in Gadgetzan with 1 Delicate Arcanite Converter, 4 Greater Eternal Essence, 10 Stonescale Oil, 25 Volcanic Ash and 40 gold.
O8924	使用灵质提纯器在希利苏斯收集12份烧焦的灵质，在冬泉谷收集12份冰冻的灵质，以及在东瘟疫之地收集12份稳定的灵质。然后将这些东西与灵质提纯器一起交给加基森的穆克斯·玛纳斯卡波。	Use the Ectoplasmic Distiller near incorporeal undead to collect 12 Scorched Ectoplasms in Silithus, 12 Frozen Ectoplasms in Winterspring and 12 Stable Ectoplasms in the Eastern Plaguelands. Bring them along with the Ectoplasmic Distiller back to Mux Manascrambler in Gadgetzan.
O8928	到冬泉谷南部的暗语峡谷入口附近去，在那里的一处洞穴内的某个小鬼那里购买一根恶魔元素之杖，并把它交给加基森的穆克斯·玛纳斯卡波。	Search for an imp inside a cave at the entrance of Darkwhisper Gorge in southern Winterspring, purchase a Fel Elemental Rod and return to Mux Manascrambler in Gadgetzan.
O8949	在厄运之槌和黑石塔的食人魔身上收集25串食人魔珠串，然后回去向厄运之槌图书馆内的法尔林·树影复命。	Collect 25 Ogre Warbeads from Ogres inside Dire Maul or Blackrock Spire and return to Falrin Treeshaper inside the Athenaeum in Dire Maul.
O8950	将1份游荡鬼灵的精华、4个黑暗符文和8个大块魔光碎片交给厄运之槌图书馆内的法尔林·树影。	Bring the following to Falrin Treeshaper inside Dire Maul: 1 Jeering Spectre's Essence, 4 Dark Runes and 8 Large Brilliant Shards.
O8951	带上一双野性之心长靴、一条野性之心褶裙和一副野性之心肩甲，回去向铁炉堡的德莉亚娜复命。	Return to Deliana in Ironforge with a set of Wildheart Boots, a Wildheart Kilt and Wildheart Spaulders.
O8952	带上一双野兽追猎者长靴、一条野兽追猎者短裤和一副野兽追猎者衬肩，回去向铁炉堡的德莉亚娜复命。	Return to Deliana in Ironforge with a set of Beaststalker's Boots, Beaststalker's Pants and Beaststalker's Mantle.
O8961	收集伊森迪奥斯的余炭、艾博希尔灰烬和灰烬公爵的残渣，并从银色黎明军需官那儿购买一只空火盆，然后将这些东西交给黑石山的伯德雷。	Gather the Incendicite of Incendius, the Ember of Emberseer and the Cinder of Cynders, along with a Hallowed Brazier, and return them to Bodley inside Blackrock Mountain.
O8989	使用召唤火盆召唤出莫尔·灰蹄的灵魂，然后杀掉他。完成之后，将召唤火盆与瓦塔拉克公爵的饰品还给黑石山里的伯德雷。	Use the Brazier of Beckoning to summon forth the spirit of Mor Grayhoof and slay him. Return to Bodley inside Blackrock Mountain with the recombined Lord Valthalak's Amulet and the Brazier of Beckoning.
O8994	从黑石塔的兽人那儿收集40副黑石护腕，把它们和一瓶超级能量合剂一起交给黑石山的伯德雷。	Gather 40 Blackrock Bracers and acquire a Flask of Supreme Power. Return them to Bodley inside Blackrock Mountain.
O8995	在比斯巨兽的房间里使用召唤火盆，召唤瓦塔拉克公爵。杀死他，对尸体使用瓦塔拉克的饰品。然后将瓦塔拉克的饰品还给瓦塔拉克公爵之魂。	Use the Brazier of Beckoning to summon Lord Valthalak. Dispatch him, and use Lord Valthalak's Amulet on the corpse. Then, return Lord Valthalak's Amulet to the Spirit of Lord Valthalak.
O9015	到黑石深渊的竞技场去，在你被裁决者格里斯通宣判之后将挑战之旗插在场地中央。杀死塞尔德林和他的角斗士，然后将瓦塔拉克饰品第一部分交给东瘟疫之地的安泰恩·哈尔蒙。	Travel to the Ring of the Law in Blackrock Depths and place the Banner of Provocation in its center as you are sentenced by High Justice Grimstone. Slay Theldren and his gladiators and return to Anthion Harmon in the Eastern Plaguelands with the first piece of Lord Valthalak's amulet.
O9017	带上一双野兽追猎者长靴、一条野兽追猎者短裤和一副野兽追猎者衬肩，回去向奥格瑞玛的莫克瓦尔复命。	Return to Mokvar in Orgimmar with a set of Beaststalker's Boots, Beaststalker's Pants and Beaststalker's Mantle.
]==] }
