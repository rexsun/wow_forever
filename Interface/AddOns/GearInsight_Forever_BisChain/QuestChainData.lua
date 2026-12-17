-- 自动生成：scripts/gi_forever_bis_quest_chain.py，⛔别手改
-- 无限 60 级 BiS 任务奖励件的完整任务线（11-26 用户「点击都可以看到任务线才行」）：QuestieDB（Forever）沿前置任务往前追到头，按先后排好。
-- C 委任徽章行（11-27）：C12846<TAB>阵营:任务|…（A 联盟 / H 部落 / 空 = 两阵营通用）<TAB>同效果的 BiS 件（黎明之印 / 黎明符文：任务线面板下面按玩家阵营列委任徽章去哪接）
-- d = 一个长字符串，每行一条：I 物品行（阵营:任务,任务,…，A 联盟 / H 部落 / 空 = 都一样，最后一个任务奖励这件；「=物品」= 任务线同那件）· Q 任务行（任务等级、需要等级、中文名、英文名、接任务的人 N 行号、一句话目标中文 / 英文；英文同中文留空）· N 接任务的人行（中文 / 英文、地区中文 / 英文、坐标 7 字符 = uiMapID 3 + x*10 2 + y*10 2，base64url，没有留空）· O 任务说明行（中文 / 英文原文，悬停看全）
-- 插件 GearInsight_Forever_BisChain/BisChain.lua 点任务奖励件时才按行拆（ns.BisQuestChain）；QuestieDB 里没有的任务不在这里（照旧只写来源）。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.QuestChainData = { date = "2026-12-16", items = 203, quests = 235,
  d = [==[

I9534	:2768
I9654	A:2939,2940,2941,2944,2943,2879,2942
I10418	A:2758,2759,2760,2771,2772,2773,3321|H:2756,2757,2760,2771,2772,2773,3321
I10455	:3373
I11866	:4201
I11874	A:939,4441,4442,4261
I11904	:3844,3845,3908,3909,3912,3913,3914,3941,3942,4084,4005,3961,3962
I11962	=11866
I12059	H:4122,4121,4132
I12543	A:3702,3701,4341,4361,4362,4363
I12544	H:3906,3981,3982,4001,4002,4003,4004
I12545	=12544
I12548	=12543
I12752	:5047,5063
I12756	:5047,5067
I12757	:5047,5068
I12895	:5160,5161,5162,5164,5166
I12903	:5160,5161,5162,5164,5167
I12945	=12903
I13243	:5251,5262,5263,5264,5265
I13246	=13243
I13958	H:4903
I13959	=13958
I13961	=13958
I13963	=13958
I13965	H:4903,4941,4974
I13968	=13965
I13982	:5382,5515,5384,5461,5462,5463,5464,5465,5466
I15411	:5542,5543,5544,5742,5781,5845,5846,5848,5861,5862,5944
I15413	=15411
I15418	=15411
I15421	=15411
I15805	:5382,5515,5384
I15806	=15805
I15855	:5142,5149,5152,5153,5154,5210,5168,5181,5206,5941,5721,5942
I16058	=15411
I16996	H:6144,6145,6146,6147,6148
I17045	:5122,5125
I18348	:7507,7508,7509
I18367	:1318
I18368	=18367
I18403	A:7495,7496|H:7490,7491
I18404	=18403
I18420	A:7461,7462|H:7461,7877
I18421	=18420
I18466	:7499
I18467	:7502
I18471	:7505
I18473	:7503
I18491	A:7494,7488|H:7492,7489
I19106	H:7181|A:7202
I19107	=19106
I19108	=19106
I19120	H:7862
I19121	H:7861
I19287	:7928
I19288	:7907
I19289	:7929
I19426	:7940
I19491	:7981
I19984	:8233,8234,8235,8236
I20037	:8250,8251,8252,8253
I20082	:8254,8255,8256,8257
I20133	H:7667,8258
I20134	=20133
I20512	A:8415,8414,8416,8418
I20521	:8423,8424,8425
I21318	:8464
I21319	=21318
I21517	:8575,8576,8597,8598,8606,8620
I22149	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949
I22150	=22149
I221344	:82084
I226772	A:8905,8922,8921,8924,8925,8928,8977,8926|H:8913,8923,8921,8924,8925,8928,8978,8927
I226773	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951,8960,8961,8965,8986,8989,8994,8995,8996,8997,8999|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957,9032,8961,8965,8986,8989,8994,8995,8996,8998,9007
I226774	A:8905,8922,8921,8924,8925,8928,8977,8926,8929,8945,8946,8947,8948,8949,8950,9015,8951|H:8913,8923,8921,8924,8925,8928,8978,8927,8930,8945,8946,8947,8948,8949,8950,9015,8957
I226775	A:8905|H:8913
I226776	=226773
I226777	=226772
I226778	=226774
I226779	=226774
I226780	=226772
I226781	=226774
I226782	=226775
I226783	=226773
I226784	=226772
I226785	=226774
I226786	=226773
I226787	=226774
I226788	=226775
I226789	=226772
I226790	=226774
I226791	=226774
I226792	=226773
I226793	=226772
I226794	=226774
I226795	=226773
I226796	=226775
I226797	=226772
I226798	=226774
I226799	=226774
I226801	=226773
I226802	=226772
I226803	=226774
I226804	=226773
I226825	=226773
I226826	=226774
I226827	=226774
I226828	=226772
I226829	=226773
I226830	=226775
I226831	=226774
I226832	=226772
I226857	=226774
I226858	=226774
I226859	=226774
I226860	=226773
I226861	=226772
I226862	=226773
I226863	=226775
I226864	=226772
I226865	=226775
I226866	=226772
I226867	=226774
I226868	=226774
I226869	=226773
I226870	=226772
I226871	=226774
I226872	=226773
I226881	=226774
I226882	=226774
I226883	=226772
I226885	=226775
I226886	=226773
I226887	=226773
I226905	=226772
I226907	=226775
I226909	=226773
I226910	=226774
I226911	=226772
I226929	=226775
I226930	=226772
I226931	=226774
I226932	=226773
I226933	=226774
I226934	=226772
I226935	=226773
I226936	=226774
I226945	=226773
I226946	=226774
I226947	=226773
I226948	=226772
I226949	=226775
I226950	=226772
I226951	=226774
I226952	=226774
I226953	=226775
I226954	=226772
I226955	=226774
I226956	=226774
I226957	=226773
I226958	=226772
I226959	=226774
I226960	=226773
I226969	=226774
I226970	=226775
I226971	=226772
I226974	=226774
I226975	=226772
I226977	=226775
I226978	=226772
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
I270115	:1446
I270124	=18491
I270125	=18491
I270225	=19120
I270275	A:2988,2989,2990,2991,2992,2993,2994
I270276	=270275
I275736	:96321,96131,92612,96209,95006,93773,96930,96931,96939,92317,96964,92335,92171,92500,90647,92169,92833,93848
I275740	=275736
I279905	A:95924
I279906	H:95928
I279910	A:95925|H:95926
Q939	54	49	萨瓦里克长笛	Flute of Xavaric	1	将萨瓦里克长笛和5个碧火魔符交给费伍德森林南部的艾瑞丹·蓝风。	Bring the Flute of Xavaric and 5 Jadefire Felbind samples to Eridan Bluewind in southern Felwood.
Q1318	60	56	戈多克食人魔的事务	Unfinished Gordok Business	2	找到戈多克力量护手，并将它交给厄运之槌的克罗卡斯。	Find the Gauntlet of Gordok Might and return it to Captain Kromcrush in Dire Maul.
Q1446	53	38	预言者迦玛兰	Jammal'an the Prophet	3	辛特兰的阿塔莱流放者要你给他带回迦玛兰的头。	The Atal'ai Exile in The Hinterlands wants the Head of Jammal'an.
Q2756	40	40	古老的技艺	The Old Ways	4	将4套钢质胸甲和4顶钢质头盔交给奥格瑞玛的铁砧阿图尔克。	Bring four Steel Breastplates and four Steel Plate Helms to Aturk the Anvil in Orgrimmar.
Q2757	40	40	藏宝海湾之旅！	Booty Bay or Bust!	5	与藏宝海湾的马克迦文谈一谈。	Speak with McGavan in Booty Bay.
Q2758	40	40	锻造的本源	The Origins of Smithing	6	将6副金鳞护腕交给暴风城的巨锤汉克。	Bring six Golden Scale Bracers to Hank the Hammer in Stormwind.
Q2759	40	40	寻找加尔文	In Search of Galvan	6	与藏宝海湾的马克迦文谈一谈。	Speak with McGavan in Booty Bay.
Q2760	40	40	秘银会	The Mithril Order	7	和荆棘谷的加尔文谈一谈。	Speak with Galvan the Ancient in Stranglethorn Vale.
Q2768	47	40	探水棒	Divino-matic Rod	8	把探水棒交给加基森的首席工程师沙克斯·比格维兹。	Bring the Divino-matic Rod to Chief Engineer Bilgewhizzle in Gadgetzan.
Q2771	45	40	罩帽和护肩	A Good Head On Your Shoulders	9	将2顶秘银罩帽和1副精制秘银护肩带秘银护肩交给特伦顿·轻锤。	Bring two Mithril Coifs and one Ornate Mithril Shoulder to Trenton Lighthammer.
Q2772	45	40	世界在你脚下	The World At Your Feet	9	将2双秘银重靴和1条精制秘银短裤交秘银短裤交给特伦顿·轻锤。	Bring two Heavy Mithril Boots and one Ornate Mithril Pants to Trenton Lighthammer.
Q2773	45	40	秘银小子	The Mithril Kid	9	将2件重型秘银胸甲和1副精制秘银手套带给特秘银手套交给特伦顿·轻锤。	Bring two Heavy Mithril Breastplates and one Ornate Mithril Gloves to Trenton Lighthammer.
Q2879	50	42	艾奎尼克斯法杖	The Stave of Equinex	10	给特洛亚斯的法杖注入能量，并找到艾奎尼克斯石碑。	Energize Troyas' Stave and find the Equinex Monolith.
Q2939	47	42	寻找知识	In Search of Knowledge	10	与鲁瑟兰村的达蕾恩·轻风谈一谈。	Talk to Daryn Lightwind in Rut'theran Village.
Q2940	47	42	菲拉斯的历史	Feralas: A History	11	如果你想借达蕾恩·轻风的书，要先得到她的允许。	Ask Daryn Lightwind if you may borrow her book.
Q2941	48	42	海龟照片	The Borrower	12	把信交给塔纳利斯的克格尔·曲藤。	Take the letter to Curgle Cranklehop in Tanaris.
Q2942	50	42	晨光石	The Morrow Stone	13	将闪光的石头和艾奎尼克斯法杖交给羽月要塞的特洛亚斯·月风。	Return the Sparkling Stone and the Stave of Equinex to Troyas Moonbreeze in Feathermoon Stronghold.
Q2943	48	42	向特洛亚斯回复	Return to Troyas	12	把书交给羽月要塞的特洛亚斯·月风。	Deliver the book to Troyas Moonbreeze in Feathermoon Stronghold.
Q2944	48	42	超级摄影器FX	The Super Snapper FX	14	用超级摄影器FX给加莫里塔拍张照片，然后把它交给鲁瑟兰村的达蕾恩·轻风。	Use the Super Snapper FX to take a snapshot of Gammerita, then return to Daryn Lightwind in Rut'theran Village.
Q2988	45	40	枯木巨魔的牢笼	Witherbark Cages	15	检查两个枯木巨魔村落里的笼子，然后向狮鹫管理员沙拉克·鹰斧回复。	Check the cages at the two Witherbark villages, then return to Gryphon Master Talonaxe.
Q2989	48	40	祖尔祭坛	The Altar of Zul	15	检查祖尔祭坛的顶部，然后向狮鹫管理员沙拉克·鹰斧报告。	Check the top of the Altar of Zul, then return to Gryphon Master Talonaxe.
Q2990	47	40	萨迪斯·格希德	Thadius Grimshade	15	将沙普比克的羽毛交给诅咒之地的萨迪斯·格希德。	Bring Sharpbeak's Feather to Thadius Grimshade in the Blasted Lands.
Q2991	47	40	耐克鲁姆的徽章	Nekrum's Medallion	16	将耐克鲁姆的徽章交给诅咒之地的萨迪斯·格希德。	Bring Nekrum's Medallion to Thadius Grimshade in the Blasted Lands.
Q2992	47	40	占卜	The Divination	16	等待萨迪斯完成占卜仪式。	Wait until Grimshade performs the ritual of divination.
Q2993	47	40	返回辛特兰	Return to the Hinterlands	16	与辛特兰的狮鹫管理员沙拉克·鹰斧谈一谈。	Speak with Gryphon Master Talonaxe.
Q2994	53	40	拯救沙普比克	Saving Sharpbeak	15	到辛萨罗山顶去，杀掉邪恶祭司海克斯，找到沙普比克笼子的钥匙，然后救出沙普比克。	Fight to the top of Jintha'Alor, kill Vile Priestess Hexx for the key to Sharpbeak's cage, and save Sharpbeak.
Q3321	50	40	秘银会的认可	Did You Lose This?	9	等待特伦顿完成他的工作。	Wait for Trenton to finish his work.
Q3373	55	48	伊兰尼库斯精华	The Essence of Eranikus	17	把伊兰尼库斯精华放在精华之泉里，精华之泉就在沉没的神庙中，伊兰尼库斯的巢穴里。	Place the Essence of Eranikus in the Essence Font located in this lair in the Sunken Temple.
Q3701	54	50	索瑞森废墟	The Smoldering Ruins of Thaurissan	18	使用 索瑞森遗物	Use Thaurissan Relic
Q3702	54	50	索瑞森废墟	The Smoldering Ruins of Thaurissan	18	听皇家历史学家阿克瑟努斯讲述索瑞森的历史。	Listen to Royal Historian Archesonus recant the history of Thaurissan.
Q3844	52	47	无人知晓的秘密	It's a Secret to Everybody	19	在池塘附近查找与搁浅的小艇有关的线索。	Look around in the pond for a clue about who this wrecked raft may belong to.
Q3845	52	47	无人知晓的秘密	It's a Secret to Everybody	20	查看袋子里的东西，然后将它们交给物主。	Examine the items inside the pack and bring them to their owner.
Q3906	52	48	不和谐的烈焰	Disharmony of Flame	21	到黑石山脉的采石场去干掉征服者派隆，然后向桑德哈特回报。	Travel to the quarry in Blackrock Mountain and slay Overmaster Pyron. Return to Thunderheart when you have completed this assignment.
Q3908	52	47	无人知晓的秘密	It's a Secret to Everybody	22	把林克的剑交给冬泉谷的多诺瓦·雪山。	Take Linken's Sword to Donova Snowden in Winterspring.
Q3909	52	47	视灵药剂	The Videre Elixir	23	收集 视灵药剂	Collect Videre Elixir
Q3912	52	47	墓地相见	Meet at the Grave	23	在加基森镇外的墓地中使用视灵药剂，然后按照多诺瓦的指示找到加里杨。	Go to the graveyard outside Gadgetzan, and use the Videre Elixir. Follow the rest of Donova's instructions to find Gaeriyan.
Q3913	52	47	寻找墓碑	A Grave Situation	24	复活，然后寻找加里杨让你去找的那块墓碑。	Resurrect, then look for the gravestone that Gaeriyan told you to find.
Q3914	52	47	林克的剑	Linken's Sword	25	把林克的强化之剑交给安戈洛尔环形山的林克。	Deliver Linken's Superior Sword to Linken in Un'Goro Crater.
Q3941	52	47	侏儒的援助	A Gnome's Assistance	22	到马绍尔营地那里的山洞中去找科琳。	Find J.D. Collie in the cave at Marshal's Refuge.
Q3942	54	47	林克的记忆	Linken's Memory	26	到费伍德森林去找艾瑞丹·蓝风。	Find Eridan Bluewind in southern Felwood.
Q3961	54	47	林克的冒险	Linken's Adventure	26	把亚奎门塔斯的银图腾交给马绍尔营地里的林克。	Take the Silver Totem of Aquementas to Linken in Marshal's Refuge.
Q3962	56	47	结伴而行	It's Dangerous to Go Alone	22	到马绍尔营地南边的火羽山去。	Travel to Fire Plume Ridge, south of Marshal's Refuge.
Q3981	52	48	指挥官哥沙克	Commander Gor'shak	27	在黑石深渊里找到指挥官哥沙克。	Find Commander Gor'shak in Blackrock Depths.
Q3982	54	48	出了什么事？	What Is Going On?	28	保护哥沙克。	Defend Gor'shak.
Q4001	54	48	出了什么事？	What Is Going On?	28	去找 萨尔 交任务	Go to Thrall
Q4002	54	48	东部王国	The Eastern Kingdom	29	如果你准备好要接受萨尔所安排的任务，就去找他谈一谈。	Speak with Thrall if you are prepared to take on the mission he has planned.
Q4003	59	48	拯救公主	The Royal Rescue	29	杀掉达格兰·索瑞森大帝，然后将铁炉堡公主茉艾拉·铜须从他的邪恶诅咒中拯救出来。	Slay Emperor Dagran Thaurissan and free Princess Moira Bronzebeard from his evil spell.
Q4004	60	48	拯救公主？	The Princess Saved?	30	向萨尔报告！	Return to Thrall!
Q4005	54	47	亚奎门塔斯	Aquementas	31	把阿奎尔之书、银爪和铁树之心带到塔纳利斯去。	Take the Book of Aquor, the Silvery Claws, and the Irontree Heart to Tanaris.
Q4084	55	47	银爪铁心	Silver Heart	31	为费伍德森林的艾瑞丹·蓝风收集11只银爪和1颗铁树之心。	Collect 11 Silvery Claws and 1 Irontree Heart for Eridan Bluewind in Felwood.
Q4121	58	52	押送囚徒	Precarious Predicament	32	押送你的囚犯格拉克·洛克鲁布。穿过燃烧平原和黑石山脉，一直走到灼热峡谷。	Escort your prisoner, Grark Lorkrub, through Burning Steppes and through Blackrock Mountain to the Searing Gorge.
Q4122	58	52	格拉克·洛克鲁布	Grark Lorkrub	33	去找 格拉克·洛克鲁布 交任务	Go to Grark Lorkrub
Q4132	58	52	行动：杀死安格弗将军	Operation: Death to Angerforge	34	到黑石深渊去杀掉安格弗将军！当任务完成之后向军官高图斯复命。	Travel to Blackrock Depths and slay General Angerforge! Return to Warlord Goretooth when the task is complete.
Q4201	54	50	爱情药水	The Love Potion	35	将4份格罗姆之血、10块巨型银矿和装满水的娜玛拉之瓶交给黑石深渊的娜玛拉小姐。	Bring 4 Gromsblood, 10 Giant Silver Veins and Nagmara's Filled Vial to Mistress Nagmara in Blackrock Depths.
Q4261	56	49	远古之灵	Ancient Spirit	36	护送艾雷到灰谷，然后和灰谷东部的林歌神殿中的凯尼斯·静风谈一谈。	Escort Arei to safety, then speak with Kayneth Stillwind in Forest Song, in eastern Ashenvale.
Q4341	59	50	卡兰·巨锤	Kharan Mighthammer	37	去黑石深渊找到卡兰·巨锤。	Travel to Blackrock Depths and find Kharan Mighthammer.
Q4361	59	50	糟糕的消息	The Bearer of Bad News	38	回到铁炉堡，把这个坏消息带给国王麦格尼·铜须。	Return to Ironforge and deliver the bad news to King Magni Bronzebeard.
Q4362	59	50	王国的命运	The Fate of the Kingdom	37	回到黑石深渊，从达格兰·索瑞森大帝的魔掌中救出铁炉堡公主茉艾拉·铜须。	Return to Blackrock Depths and rescue Princess Moira Bronzebeard from the evil clutches of Emperor Dagran Thaurissan.
Q4363	59	50	语出惊人的公主	The Princess's Surprise	30	回到铁炉堡去，与国王麦格尼·铜须谈一谈。	Return to Ironforge and speak with King Magni Bronzebeard.
Q4441	54	49	被禁锢的古树	Felbound Ancients	31	到达纳苏斯去，用艾瑞丹的瓶子收集月神殿中的祝福之水，然后回到艾瑞丹那儿。	Travel to Darnassus and use Eridan's Vial to collect a Vial of Blessed Water from the Temple of the Moon. Return to Eridan with the filled vial.
Q4442	54	49	净化！	Purified!	31	过一会儿再与艾瑞丹对话。	Speak to Eridan again in a moment.
Q4903	60	55	高图斯的命令	Warlord's Command	34	击杀 维姆萨拉克、欧莫克大王、指挥官沃恩，收集 重要的黑石文件	Kill Overlord Wyrmthalak, Highlord Omokk, War Master Voone; Collect Important Blackrock Documents
Q4941	60	55	伊崔格的智慧	Eitrigg's Wisdom	34	和奥格瑞玛的伊崔格谈一谈。讨论完毕后，咨询萨尔的意见。	Speak with Eitrigg in Orgrimmar. When you have discussed matters with Eitrigg, seek council from Thrall.
Q4974	60	55	为部落而战！	For The Horde!	29	去黑石塔杀死大酋长雷德·黑手，带着他的头颅返回奥格瑞玛。	Travel to Blackrock Spire and slay Warchief Rend Blackhand. Take his head and return to Orgrimmar.
Q5047	60	55	皮普·急智，为您效劳！	Finkle Einhorn, At Your Service!	39	与永望镇的玛雷弗斯·暗锤谈一谈。	Talk to Malyfous Darkhammer in Everlook.
Q5063	60	57	血色学者之帽	Cap of the Scarlet Savant	40	收集 比斯巨兽的皮、磨损的憎恶缝合线×5、奥术水晶×8 等，交给 玛雷弗斯·暗锤	Collect Pristine Hide of the Beast, 5 Frayed Abomination Stitching, 8 Arcane Crystal etc.; turn in to Malyfous Darkhammer
Q5067	50	57	阿卡纳护腿	Leggings of Arcana	40	收集 比斯巨兽的皮、磨损的憎恶缝合线×5、奥金锭×5 等，交给 玛雷弗斯·暗锤	Collect Pristine Hide of the Beast, 5 Frayed Abomination Stitching, 5 Arcanite Bar etc.; turn in to Malyfous Darkhammer
Q5068	60	57	嗜血胸甲	Breastplate of Bloodthirst	40	收集 比斯巨兽的皮、磨损的憎恶缝合线×10、奥金锭×5 等，交给 玛雷弗斯·暗锤	Collect Pristine Hide of the Beast, 10 Frayed Abomination Stitching, 5 Arcanite Bar etc.; turn in to Malyfous Darkhammer
Q5122	60	55	信仰奖章	The Medallion of Faith	41	收集 信仰奖章	Collect Medallion of Faith
Q5125	60	55	奥里克斯的清算	Aurius' Reckoning	41	和 奥里克斯 对话交任务	Talk to Aurius
Q5142	55	50	小帕米拉	Little Pamela	42	找到帕米拉·雷德帕斯。	Find Pamela Redpath.
Q5149	55	50	帕米拉的洋娃娃	Pamela's Doll	43	找到帕米拉的洋娃娃。	Find Pamela's doll.
Q5152	56	50	玛莱恩姑妈	Auntie Marlene	43	与安多哈尔废墟南边的玛莱恩谈一谈。	Speak with Marlene, south of the Ruins of Andorhal.
Q5153	56	50	古怪的历史学家	A Strange Historian	42	把约瑟夫的结婚戒指交给安多哈尔的克罗米。	Bring Joseph's Wedding Ring to Chromie.
Q5154	56	50	达隆郡的历史	The Annals of Darrowshire	44	把《达隆郡的历史》交给安多哈尔的克罗米。	Bring the Annals of Darrowshire to Chromie in Andorhal.
Q5160	60	57	监护者	The Matron Protectorate	45	到冬泉谷去找到哈尔琳，把奥比的鳞片交给她。	Travel to Winterspring and find Haleh. Give her Awbee's scale.
Q5161	60	57	蓝龙之怒	Wrath of the Blue Flight	46	要是你想继续的话，就与哈尔琳谈一谈。	Speak with Haleh if you wish to continue.
Q5162	60	57	蓝龙之怒	Wrath of the Blue Flight	46	与瘟疫之地的耶兹巴交谈。他居住在安多哈尔。	Speak with Jeziba in the Plaguelands. He resides in Andorhal.
Q5164	60	57	游荡者目录	Catalogue of the Wayward	47	阅读游荡者目录。	Read from the Catalogue of the Wayward.
Q5166	60	57	多彩巨龙胸甲	Breastplate of the Chromatic Flight	48	为了铸造多彩巨龙胸甲，你必须把以下材料交给雕刻者耶兹巴：	To forge the Breastplate of the Chromatic Flight, you will be required to bring the following items to Jeziba the 'Sculptor':
Q5167	60	57	多彩挑战者腿甲	Legplates of the Chromatic Defier	48	为了铸造多彩挑战者腿甲，你必须把以下材料交给雕刻者耶兹巴：	To forge the Legplates of the Chromatic Defier, you will be required to bring the following items to Jeziba the 'Sculptor':
Q5168	56	50	达隆郡的英雄	Heroes of Darrowshire	49	把达维的圣契和雷德帕斯之盾交给卡林·雷德帕斯。	Bring Davil's Libram and Redpath's Shield to Carlin Redpath.
Q5181	57	50	达隆郡的恶魔	Villains of Darrowshire	49	将霍古斯的颅骨和马杜克的破碎之剑交给圣光之愿礼拜堂的卡林·雷德帕斯。	Bring the Skull of Horgus and the Shattered Sword of Marduk to Carlin Redpath at Light's Hope Chapel.
Q5206	60	50	达隆郡的掠夺者	Marauders of Darrowshire	49	把5个共鸣颅骨和神秘水晶交给东瘟疫之地的卡林·雷德帕斯。	Bring 5 Resonating Skulls and the Mystic Crystal to Carlin Redpath in Eastern Plaguelands.
Q5210	56	50	卡林·雷德帕斯	Brother Carlin	44	将《达隆镇全史》交给东瘟疫之地的卡林·雷德帕斯。	Bring the Extended Annals of Darrowshire to Carlin Redpath in Eastern Plaguelands.
Q5251	60	55	档案管理员	The Archivist	50	在斯坦索姆城中找到血色十字军的档案管理员加尔福特，杀掉他，然后烧毁血色十字军档案。	Travel to Stratholme and find Archivist Galford of the Scarlet Crusade. Destroy him and burn down the Scarlet Archive.
Q5262	60	55	可怕的真相	The Truth Comes Crashing Down	51	将巴纳扎尔的头颅交给东瘟疫之地的尼古拉斯·瑟伦霍夫公爵。	Take the Head of Balnazzar to Duke Nicholas Zverenhoff in the Eastern Plaguelands.
Q5263	60	55	超越	Above and Beyond	50	到斯坦索姆去杀掉瑞文戴尔男爵，把他的头颅交给尼古拉斯·瑟伦霍夫公爵。	Venture to Stratholme and destroy Baron Rivendare. Take his head and return to Duke Nicholas Zverenhoff.
Q5264	60	55	玛克斯韦尔·泰罗索斯男爵	Lord Maxwell Tyrosus	50	和玛克斯韦尔·泰罗索斯男爵谈一谈。他就在教堂里面。	Speak with Lord Maxwell Tyrosus. He is inside the church.
Q5265	60	55	银色黎明宝箱	The Argent Hold	52	打开银色黎明宝箱，拿取你应得的奖励。	Open the Argent Hold and claim your reward.
Q5382	60	55	瑟尔林·卡斯迪诺夫教授	Doctor Theolen Krastinov, the Butcher	53	击杀 瑟尔林·卡斯迪诺夫教授，使用 艾瓦·萨克霍夫的遗体、卢森·萨克霍夫的遗体	Kill Doctor Theolen Krastinov; Use Remains of Eva Sarkhoff, Remains of Lucien Sarkhoff
Q5384	60	55	传令官基尔图诺斯	Kirtonos the Herald	53	带着无辜者之血回到通灵学院，将它放在门廊的火盆下面，基尔图诺斯会前来吞噬你的灵魂。	Return to the Scholomance with the Blood of Innocents. Find the porch and place the Blood of Innocents in the brazier. Kirtonos will come to feast upon your soul.
Q5461	60	57	莱斯·霜语	The Human, Ras Frostwhisper	54	收集 巫妖生前的遗物	Collect Keepsake of Remembrance
Q5462	60	57	亡灵莱斯·霜语	The Dying, Ras Frostwhisper	54	去找 莱尼德·巴萨罗梅 交任务	Go to Leonid Barthalomew the Revered
Q5463	60	57	米奈希尔的礼物	Menethil's Gift	55	到斯坦索姆城里去找到米奈希尔的礼物，把巫妖生前的遗物放在那块邪恶的土地上。	Travel to Stratholme and find Menethil's Gift. Place the Keepsake of Remembrance upon the unholy ground.
Q5464	60	57	米奈希尔的礼物	Menethil's Gift	56	把禁锢灵魂的遗物交给东瘟疫之地的莱尼德·巴萨罗梅。	Take the Soulbound Keepsake to Leonid Barthalomew in Eastern Plaguelands.
Q5465	60	57	禁锢灵魂的遗物	Soulbound Keepsake	55	回到凯尔达隆的马杜克镇长那里，把禁锢灵魂的遗物交给他。	Return to Magistrate Marduke in Caer Darrow. Show him the Soulbound Keepsake.
Q5466	60	57	巫妖莱斯·霜语	The Lich, Ras Frostwhisper	54	收集 莱斯·霜语的头颅	Collect Human Head of Ras Frostwhisper
Q5515	60	55	卡斯迪诺夫的恐惧之袋	Krastinov's Bag of Horrors	53	收集 卡斯迪诺夫的恐惧之袋	Collect Krastinov's Bag of Horrors
Q5542	56	52	恶魔之犬	Demon Dogs	57	杀掉20条瘟疫幼犬、5条瘟疫犬和5条狂怒的瘟疫犬。任务完成之后向提里奥·弗丁复命。	Slay 20 Plaguehound Runts, 5 Plaguehounds and 5 Frenzied Plaguehounds. Return to Tirion Fordring when the task is complete.
Q5543	56	52	血染的天空	Blood Tinged Skies	57	杀死30只瘟疫蝙蝠，然后向提里奥·弗丁复命。	Slay 30 Plaguebats and return to Tirion Fordring.
Q5544	56	52	腐肉虫	Carrion Grubbage	57	收集 食腐虫肉块	Collect Slab of Carrion Worm Meat
Q5721	60	55	达隆郡的战斗	The Battle of Darrowshire	44	将遗物包裹放在达隆郡的广场中。	Place the Relic Bundle at the Darrowshire town square.
Q5742	56	52	救赎	Redemption	57	听听提里奥·弗丁要说什么。	Listen to what Tirion Fordring has to say.
Q5781	57	52	遗忘的记忆	Of Forgotten Memories	57	到东瘟疫之地最南端的墓室去找回泰兰之锤。完成目标之后，返回提里奥·弗丁那里。	Travel to the Undercroft - at the southernmost section of the Eastern Plaguelands - and recover Taelan's Hammer. Return to Tirion Fordring upon completion of your objective.
Q5845	58	52	失落的荣耀	Of Lost Honor	57	到东瘟疫之地东北部的北谷去，找到失落荣耀的象征。完成目标之后向提里奥·弗丁复命。	Travel to Northdale, in the northeastern region of the Eastern Plaguelands, and recover the Symbol of Lost Honor. Return to Tirion Fordring upon completion of your objective.
Q5846	58	52	爱与家庭	Of Love and Family	57	到凯尔达隆岛去，寻找关于那副画的线索。凯尔达隆岛在瘟疫之地南部的湖中央。	Travel to island of Caer Darrow, in the south-central region of the Plaguelands, and look for any clues as to the whereabouts of the painting.
Q5848	60	52	爱与家庭	Of Love and Family	58	收集 爱与家庭，交给 提里奥·弗丁	Collect Of Love and Family; turn in to Tirion Fordring
Q5861	60	52	寻找麦兰达	Find Myranda	57	到瘟疫之地南部的乌瑟尔之墓去，将提里奥的礼物交给巫女麦兰达。	Travel to Uther's Tomb, located in the southern Plaguelands. Show Myranda the Hag Tirion's Gift.
Q5862	60	52	血色幻象	Scarlet Subterfuge	59	去找 大领主泰兰·弗丁 交任务	Go to Highlord Taelan Fordring
Q5941	60	50	返回克罗米身边	Return to Chromie	49	将一包遗物交给安多哈尔的克罗米。	Take the Bundle of Relics to Chromie in Andorhal.
Q5942	60	50	隐藏的宝藏	Hidden Treasures	43	用约瑟夫的钥匙打开约瑟夫的箱子。	Bring Joseph's Key to Joseph's Chest.
Q5944	60	52	在梦中	In Dreams	60	护送泰兰·弗丁走出壁炉谷。	Escort Taelan Fordring out of Hearthglen.
Q6144	60	56	上级的命令	The Call to Command	61	到幽暗城去与瓦里玛萨斯谈一谈。	Travel to the Undercity and speak with Varimathras.
Q6145	60	56	红衣信使	The Crimson Courier	62	返回东瘟疫之地，找到并杀死红衣信使，拿到大十字军的命令。	Return to Eastern Plaguelands and track down the Crimson Courier. Kill the Courier and recover the Grand Crusader's Command.
Q6146	60	56	纳萨诺斯的计谋	Nathanos' Ruse	61	收集 大十字军的命令，交给 十字军领主瓦德玛尔	Collect The Grand Crusader's Command; turn in to Crusader Lord Valdelmar
Q6147	60	56	向纳萨诺斯复命	Return to Nathanos	63	带着新情报返回纳萨诺斯·凋零者那里。	Return to Nathanos Blightcaller with the new information.
Q6148	60	56	血色十字军圣者，德米提雅	The Scarlet Oracle, Demetria	61	击杀 德米提雅	Kill Demetria
Q7181	60	51	科尔拉克的传说	The Legend of Korrak	64	击杀 血怒者科尔拉克，交给 拉格隆德	Kill Korrak the Bloodrager; turn in to Warmaster Laggrond
Q7202	60	51	血怒者科尔拉克	Korrak the Bloodrager	65	击杀血怒者科尔拉克，交给哈格丁中尉	Kill Korrak the Bloodrager; return to Lieutenant Haggerdin
Q7461	60	56	伊莫塔尔的疯狂	The Madness Within	66	清掉 5 座水晶塔的守卫，击杀伊莫塔尔，再到图书馆击杀托塞德林王子	Clear the 5 pylon guardians, kill Immol'thar, then Prince Tortheldrin in the Athenaeum
Q7462	60	56	辛德拉的宝藏	The Treasure of the Shen'dralar	66	回图书馆，打开楼梯下的「辛德拉的宝藏」选奖励	Open the Treasure of the Shen'dralar under the Athenaeum stairs
Q7488	57	54	蕾瑟塔蒂丝的网	Lethtendris's Web	67	把蕾瑟塔蒂丝的网交给菲拉斯羽月要塞的拉托尼库斯·月矛。	Bring Lethtendris' Web to Latronicus Moonspear at the Feathermoon Stronghold in Feralas.
Q7489	57	54	蕾瑟塔蒂丝的网	Lethtendris's Web	68	把蕾瑟塔蒂丝的网交给非拉斯莫沙彻营地的塔罗·刺蹄。	Bring Lethtendris's Web to Talo Thornhoof at Camp Mojache in Feralas.
Q7490	60	60	部落的胜利	Victory for the Horde	69	将奥妮克希亚的头颅交给奥格瑞玛的萨尔。	Take the Head of Onyxia to Thrall in Orgrimmar.
Q7491	60	60	万众敬仰	For All To See	29	在力量谷找到伦萨克。	Seek out Overlord Runthak in the Valley of Strength.
Q7492	57	54	莫沙彻营地	Camp Mojache	70	和菲拉斯莫沙彻营地的塔罗·刺蹄谈一谈。	Speak with Talo Thornhoof at Camp Mojache in Feralas.
Q7494	57	54	羽月要塞	Feathermoon Stronghold	71	和菲拉斯羽月要塞的拉托尼库斯·月矛谈一谈。	Speak with Latronicus Moonspear at the Feathermoon Stronghold in Feralas.
Q7495	60	50	联盟的胜利	Victory for the Alliance	72	将奥妮克希亚的头颅交给暴风城的伯瓦尔·弗塔根公爵。	Take the Head of Onyxia to Highlord Bolvar Fordragon in Stormwind.
Q7496	60	60	英雄庆典	Celebrating Good Times	73	在英雄谷找到玛丁雷少校。	Seek out Major Mattingly in the Valley of Heroes.
Q7499	60	54	防御宝典	Codex of Defense	74	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7502	60	54	束缚之影	Harnessing Shadows	75	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7503	60	54	最伟大的猎手	The Greatest Race of Hunters	76	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7505	60	54	你与冰霜震击	Frost Shock and You	77	将这本典籍交给它的主人。	Return the book to its rightful owners.
Q7507	60	60	诺斯特罗的屠龙技术纲要	Foror's Compendium	78	将《诺斯特罗的屠龙技术纲要》还回图书馆。	Return Foror's Compendium of Dragon Slaying to the Athenaeum.
Q7508	60	60	铸造奎尔塞拉	The Forging of Quel'Serrar	79	把黯淡的精灵剑交给博学者莱德罗斯。	Give the Dull and Flat Elven Blade to Lorekeeper Lydros.
Q7509	60	60	铸造奎尔塞拉	The Forging of Quel'Serrar	80	收集 精制上古之刃	Collect Treated Ancient Blade
Q7667	60	58	收集材料	Material Assistance	81	如果你愿意帮助奥格瑞玛智慧谷的萨格尼，就将一块艾泽拉斯钻石和一块原始黑钻石交给他。	If you are interested in helping Sagorne Crestrider in Orgrimmar's Valley of Wisdom, bring him an Azerothian Diamond and a Pristine Black Diamond.
Q7861	51	46	通缉：邪恶祭司海克斯和她的爪牙	Wanted: Vile Priestess Hexx and Her Minions	82	击杀 邪恶祭司海克斯、邪枝精英卫兵×20，交给 断齿族长	Kill Vile Priestess Hexx, 20 Vilebranch Aman'zasi Guard; turn in to Primal Torntusk
Q7862	51	46	职位空缺：恶齿村卫兵队长	Job Opening: Guard Captain of Revantusk Village	82	你必须消灭20个邪枝狂战士、20个邪枝暗影猎手、20个邪枝饮血者和20个邪枝噬魂者。	You have been tasked with the decimation of 20 Vilebranch Berserkers, 20 Vilebranch Shadow Hunters, 20 Vilebranch Blood Drinkers, and 20 Vilebranch Soul Eaters.
Q7877	60	56	辛德拉的宝藏	The Treasure of the Shen'dralar	66	回图书馆，打开楼梯下的「辛德拉的宝藏」选奖励	Open the Treasure of the Shen'dralar under the Athenaeum stairs
Q7907	55	1	暗月野兽套牌	Darkmoon Beast Deck	83	当暗月马戏团来到镇上的时候，把野兽套牌交给他们。	Return the Beast Deck to the Darkmoon Faire when it comes to town.
Q7928	55	1	暗月督军套牌	Darkmoon Warlords Deck	84	当暗月马戏团来到镇上的时候，把督军套牌交给他们。	Return the Warlords Deck to the Darkmoon Faire when it comes to town.
Q7929	55	1	暗月元素套牌	Darkmoon Elementals Deck	85	当暗月马戏团来到镇上的时候，把元素套牌交给他们。	Return the Elementals Deck to the Darkmoon Faire when it comes to town.
Q7940	60	55	1200张奖券 - 暗月宝珠	1200 Tickets - Orb of the Darkmoon	86	收集 暗月马戏团奖券	Collect Darkmoon Faire Prize Ticket
Q7981	60	55	1200张奖券 - 暗月护符	1200 Tickets - Amulet of the Darkmoon	86	收集 暗月马戏团奖券	Collect Darkmoon Faire Prize Ticket
Q8233	52	50	简单的要求	A Simple Request	87	前往拉文霍德庄园，和乔拉齐·拉文霍德公爵谈一谈。	Speak with Lord Jorach Ravenholdt in Ravenholdt Manor.
Q8234	52	50	密封的蓝袋子	Sealed Azure Bag	88	从艾萨拉的木喉萨满祭司那儿取回密封的蓝袋子，将它交给艾萨拉的大法师克希雷姆。	Retrieve the Sealed Azure Bag from the Timbermaw Shaman in Azshara. Then take the bag to Archmage Xylem, also found in Azshara.
Q8235	52	50	密文碎片	Encoded Fragments	89	将10块密文碎片交给艾萨拉的大法师克希雷姆。	Bring 10 Encoded Fragments to Archmage Xylem in Azshara.
Q8236	52	50	碧蓝钥匙	The Azure Key	89	将碧蓝钥匙交给乔拉齐·拉文霍德公爵。	Return the Azure Key to Lord Jorach Ravenholdt.
Q8250	52	50	法师的会见	Magecraft	90	找到萨纳斯，让他将你传送到大法师克希雷姆那儿。	Seek out Sanath Lim-yo and gain passage to see Archmage Xylem.
Q8251	52	50	魔法的尘埃	Magic Dust	89	为大法师克希雷姆收集10份闪光尘埃。	Bring 10 Glittering Dust to Archmage Xylem.
Q8252	52	50	纳迦的珊瑚	The Siren's Coral	89	收集6块魔化珊瑚，然后把它们交给大法师克希雷姆。	Collect 6 Enchanted Coral and return them to Archmage Xylem.
Q8253	52	50	毁灭摩弗拉斯	Destroy Morphaz	89	从摩弗拉斯身上取回奥术碎片，然后返回大法师克希雷姆那儿。	Retrieve the Arcane Shard from Morphaz and return to Archmage Xylem.
Q8254	52	50	塞纳里奥议会的求助	Cenarion Aid	91	找到艾萨拉的奥汀克。	Seek out Ogtinc in Azshara.
Q8255	52	50	苔蹄快步者	Of Coursers We Know	92	收集 健康的野鹿腺体×4	Collect 4 Healthy Courser Gland
Q8256	52	50	亡灵的腐液	The Ichor of Undeath	92	为艾萨拉的奥汀克带回一份亡灵腐液。奥汀克住在埃达拉斯废墟东北部悬崖的顶端。	Acquire an Ichor of Undeath for Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast the Ruins of Eldarath.
Q8257	52	50	摩弗拉斯之血	Blood of Morphaz	92	收集 摩弗拉斯之血，交给 格雷塔·苔蹄	Collect Blood of Morphaz; turn in to Greta Mosshoof
Q8258	60	60	达克雷尔的威胁	The Darkreaver Menace	81	收集 达克雷尔的头颅	Collect Darkreaver's Head
Q8414	52	50	驱散邪恶	Dispelling Evil	93	收集20个爪牙的天灾石，并将它们交给西瘟疫之地的高阶牧师赛尔丹尼斯。	Collect 20 Minion's Scourgestones and bring them to High Priest Thel'danis in the Western Plaguelands.
Q8415	52	50	冰风岗	Chillwind Point	94	与冰风岗的指挥官阿什拉姆·瓦罗菲斯特谈一谈。	Speak to Commander Ashlam Valorfist at Chillwind Camp.
Q8416	52	50	惰性天灾石	Inert Scourgestones	95	将惰性天灾石交给冰风岗的指挥官阿什拉姆·瓦罗菲斯特。	Bring the Inert Scourgestone to Commander Ashlan Valorfist in Chillwind Point.
Q8418	52	50	铸造力量之石	Forging the Mightstone	93	前往沉没的神庙，从巨魔守护者们身上取得巫毒羽毛，然后把它们交给阿什拉姆·瓦罗菲斯特。	Bring the voodoo feathers to Ashlam Valorfist.
Q8423	52	50	战士的血脉	Warrior Kinship	96	杀死7头地狱野猪，然后回到部落英雄的灵魂那儿。	Kill 7 Helboar in the Blasted Lands and return to the Fallen Hero of the Horde.
Q8424	52	50	魔誓者之战	War on the Shadowsworn	96	杀死诅咒之地的魔誓者，然后回到部落英雄的灵魂那儿。	Slaughter the Shadowsworn in the Blasted Lands and return to the Fallen Hero of the Horde.
Q8425	52	50	巫毒羽毛	Voodoo Feathers	96	将你从沉没的神庙的巨魔身上得到的巫毒羽毛交给部落英雄的灵魂。	Bring the Voodoo Feathers from the trolls in the Sunken Temple to the Fallen Hero of the Horde.
Q8464	58	45	冬泉熊怪的活动	Winterfall Activity	97	击杀 冬泉萨满祭司×8、冬泉巢穴守卫×8、冬泉巨熊怪×8	Kill 8 Winterfall Shaman, 8 Winterfall Den Watcher, 8 Winterfall Ursa
Q8575	60	60	艾索雷葛斯的魔法账本	Azuregos's Magical Ledger	98	把魔法账本交给塔纳利斯的纳瑞安。	Deliver Azuregos's Magical Ledger to Narain Soothfancy in Tanaris.
Q8576	60	60	翻译龙语	Translating the Ledger	99	和 纳瑞安 对话交任务	Talk to Narain Soothfancy
Q8597	60	60	龙语傻瓜教程	Draconic for Dummies	99	寻找纳瑞安埋在南海的某座小岛上的书。	Find Narain Soothfancy's book, buried on an island in the South Seas.
Q8598	60	60	敲诈	rAnS0m	100	把勒索信交给塔纳利斯的纳瑞安。	Return the Ransom Letter to Narain Soothfancy in Tanaris.
Q8606	60	60	螳螂捕蝉！	Decoy!	99	完成：人造猿二号	Who Does Number Two Work For?
Q8620	60	60	唯一的方案	The Only Prescription	99	收集 龙语傻瓜教程：第二卷	Collect Draconic For Dummies: Volume II
Q8905	60	58	热心的建议	An Earnest Proposition	101	将15份冬泉谷血样、20枚金币以及一副野性之心护腕交给铁炉堡的德莉亚娜。	Acquire 15 Winterspring Blood Samples and 20 gold and bring them along with a set of Wildheart Bracers to Deliana in Ironforge.
Q8913	60	58	热心的建议	An Earnest Proposition	102	将15份希利苏斯毒液样品、20枚金币以及一副野性之心护腕交给奥格瑞玛的莫克瓦尔。	Acquire 15 Silithus Venom Samples and 20 gold and bring them along with a set of Wildheart Bracers to Mokvar in Orgrimmar.
Q8921	60	58	灵质提纯器	The Ectoplasmic Distiller	103	收集 精密奥金转换器、强效不灭精华×4、石鳞鱼油×10 等	Collect Delicate Arcanite Converter, 4 Greater Eternal Essence, 10 Stonescale Oil etc.
Q8922	60	58	超自然的设备	A Supernatural Device	101	将封起来的血液容器交给加基森的穆克斯·玛纳斯卡波。	Bring the Sealed Blood Container to Mux Manascrambler inside Gadgetzan in Tanaris.
Q8923	60	58	超自然的设备	A Supernatural Device	102	将封起来的毒液容器交给加基森的穆克斯·玛纳斯卡波。	Take the Sealed Venom Container to Mux Manascrambler in Gadgetzan.
Q8924	60	58	猎取灵质	Hunting for Ectoplasm	103	收集 烧焦的灵质×12、冰冻的灵质×12、稳定的灵质×12	Collect 12 Scorched Ectoplasm, 12 Frozen Ectoplasm, 12 Stable Ectoplasm
Q8925	60	58	便携的能量源	A Portable Power Source	103	前往燃烧平原，找到熔岩领主博奥克，把它的岩浆核心交给加基森的穆克斯·玛纳斯卡波。	Find Magma Lord Bokk in the Burning Steppes, obtain his Magma Core and bring it to Mux Manascrambler in Gadgetzan.
Q8926	60	58	小小的补偿	Just Compensation	101	将一条野性之心腰带和一副野性之心手套交给铁炉堡的德莉亚娜。	Bring a Wildheart Belt and a set of Wildheart Gloves Deliana in Ironforge.
Q8927	60	58	小小的补偿	Just Compensation	102	将一条野性之心腰带和一副野性之心手套交给奥格瑞玛的莫克瓦尔。	Bring a Wildheart Belt and a set of Wildheart Gloves to Mokvar in Orgrimmar.
Q8928	60	58	小巧的商人	A Shifty Merchant	103	收集 恶魔元素之杖	Collect Fel Elemental Rod
Q8929	60	58	寻找安泰恩	In Search of Anthion	101	在斯坦索姆的入口处使用超维度幽灵显形器，然后与安泰恩·哈尔蒙的灵魂交谈。	Use the Extra-Dimensional Ghost Revealer at the entrance to Stratholme and speak with the ghost of Anthion Harmon.
Q8930	60	58	寻找安泰恩	In Search of Anthion	102	在斯坦索姆的入口处使用超维度幽灵显形器，然后与安泰恩·哈尔蒙的灵魂交谈。	Use the Extra-Dimensional Ghost Revealer at the entrance to Stratholme and speak with the ghost of Anthion Harmon.
Q8945	60	58	死人的请求	Dead Man's Plea	104	进入斯坦索姆，从瑞文戴尔男爵手中救出伊思达。	Go into Stratholme and rescue Ysida Harmon from Baron Rivendare.
Q8946	60	58	生命的证据	Proof of Life	105	将伊思达的盒子交给东瘟疫之地的安泰恩·哈尔蒙。	Bring Ysida's Locket to Anthion Harmon in Eastern Plaguelands.
Q8947	60	58	安泰恩的奇怪请求	Anthion's Strange Request	104	将3块黑铁锭、20张魔化皮、3块月布和4块熟化毛皮交给东瘟疫之地的安泰恩·哈尔蒙。	Bring 3 Dark Iron Bars, 20 Enchanted Leather, 3 Mooncloth and 4 Cured Rugged Hides to Anthion Harmon in the Eastern Plaguelands.
Q8948	60	58	安泰恩的老朋友	Anthion's Old Friend	104	将未完成的挑战之旗交给厄运之槌图书馆内的法尔林·树影。	Take the incomplete Banner of Provocation to Falrin Treeshaper at the library in Dire Maul.
Q8949	60	58	法尔林的复仇	Falrin's Vendetta	106	收集 食人魔珠串×25	Collect 25 Ogre Warbeads
Q8950	60	58	旗帜上的附魔	The Instigator's Enchantment	106	收集 游荡鬼灵的精华、黑暗符文×4、大块魔光碎片×8	Collect Jeering Spectre's Essence, 4 Dark Rune, 8 Large Brilliant Shard
Q8951	60	58	告别安泰恩	Anthion's Parting Words	104	收集 野性之心长靴、野性之心褶裙、野性之心肩甲，交给 德莉亚娜	Collect Wildheart Boots, Wildheart Kilt, Wildheart Spaulders; turn in to Deliana
Q8957	60	58	告别安泰恩	Anthion's Parting Words	104	带上一双元素长靴、一条元素护腿和一副元素护肩，回去向奥格瑞玛的莫克瓦尔复命。	Return to Mokvar in Orgimmar with a set of Boots of Elements, Kilt of Elements and Pauldrons of Elements.
Q8960	60	58	伯德雷的不幸	Bodley's Unfortunate Fate	101	到黑石山去，使用超维度幽灵显形器找到伯德雷。	Travel to Blackrock Mountain and use the Extra-Dimensional Ghost Revealer to find Bodley near Blackrock Spire.
Q8961	60	58	烈焰之王	Three Kings of Flame	107	收集 伊森迪奥斯的余炭、艾博希尔灰烬、灰烬公爵的残渣 等	Collect Incendicite of Incendius, Ember of Emberseer, Cinder of Cynders etc.
Q8965	60	58	重要的材料	Components of Importance	107	拿到放逐者的灵魂灰烬，把它交给黑石山的伯德雷。	Obtain Soul Ashes of the Banished and return them to Bodley inside Blackrock Mountain.
Q8977	60	58	向德莉亚娜回复	Return to Deliana	103	将超维度幽灵显形器交给铁炉堡的德莉亚娜。	Bring the Extra-Dimensional Ghost Revealer to Deliana in Ironforge.
Q8978	60	58	向莫克瓦尔回复	Return to Mokvar	103	将超维度幽灵显形器交给奥格瑞玛的莫克瓦尔。	Return to Mokvar in Orgrimmar with the Extra-Dimensional Ghost Revealer.
Q8986	60	58	更多重要的材料	More Components of Importance	107	收集德鲁伊的遗骸，把它们交给黑石山的伯德雷。	Acquire Druidical Remains and return them to Bodley inside Blackrock Mountain.
Q8989	60	58	瓦塔拉克饰品的右瓣	The Right Piece of Lord Valthalak's Amulet	108	击杀 莫尔·灰蹄，收集 瓦塔拉克饰品	Kill Mor Grayhoof; Collect Lord Valthalak's Amulet
Q8994	60	58	最后的准备	Final Preparations	107	收集 黑石护腕×40、超级能量合剂	Collect 40 Blackrock Bracer, Flask of Supreme Power
Q8995	60	58	瓦塔拉克公爵	Mea Culpa, Lord Valthalak	108	击杀 瓦塔拉克公爵，收集 瓦塔拉克饰品，交给 瓦塔拉克公爵之魂	Kill Lord Valthalak; Collect Lord Valthalak's Amulet; turn in to Spirit of Lord Valthalak
Q8996	60	58	向伯德雷回复	Return to Bodley	109	回到黑石山的伯德雷那里去，把召唤火盆交给他。	Return to Bodley inside Blackrock Mountain and give him the Brazier of Beckoning.
Q8997	60	58	回到起点	Back to the Beginning	110	跟铁炉堡王座大厅内的德莉亚娜谈一谈。	Speak with Deliana at The High Seat in Ironforge.
Q8998	60	58	回到起点	Back to the Beginning	111	跟位于奥格瑞玛智慧谷里的莫克瓦尔谈一谈。	Speak with Mokvar at Grommash Hold in Orgrimmar's Valley of Wisdom.
Q8999	60	58	最后的奖赏	Saving the Best for Last	101	将你的野性之心兜帽与野性之心外衣交给德莉亚娜。	Give Deliana your Wildheart Cowl and Wildheart Vest.
Q9007	60	58	最后的奖赏	Saving the Best for Last	102	将你的野性之心兜帽与野性之心外衣交给莫克瓦尔。	Give Mokvar your Wildheart Cowl and Wildheart Vest.
Q9015	60	58	挑战	The Challenge	106	收集 瓦塔拉克饰品的上瓣，交给 安泰恩·哈尔蒙	Collect Top Piece of Lord Valthalak's Amulet; turn in to Anthion Harmon
Q9032	60	58	伯德雷的不幸	Bodley's Unfortunate Fate	102	到黑石山去，使用超维度幽灵显形器找到伯德雷。	Travel to Blackrock Mountain and use the Extra-Dimensional Ghost Revealer to find Bodley near Blackrock Spire.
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
Q93773	58	54	契约	The Pact	121	向海加尔山的凯萨拉斯复命	Report back to Ketharas
Q93848	60	54	大功告成	Work Well Done	117	返回凯萨拉斯处，向他报告永恒之巅发生的事情	Report back to Ketharas
Q95006	58	54	失窃的力量	Stolen Power	122	准备好后与奥洛凯交谈，看看他从微光树枝中得知了什么	Speak with Orokai
Q95924	60	55	挖掘场的恐慌	Panic at the Digsite	123	在塑造者之台消灭6只暴掠龙女王、9只铁皮暴掠龙以及毒脊	Kill 6 Ravasaur Matriarchs, 9 Ironhide Ravasaurs and Venomridge
Q95925	60	55	绘制前路	Mapping the Way Forward	123	在塑造者之台找到那些有趣的地标，并在每处地点填补探险者地图	Map 5 landmarks in Shaper's Terrace
Q95926	60	55	暗影水晶	The Dark Crystal	124	前往塑造者之台，在无色水晶附近采集一块耗尽的水晶碎片	Gather a Drained Crystal Fragment
Q95928	60	55	晶化元素	Crystalline Elements	125	前往塑造者之台，为玛耶娜·寻地者带回潮湿的水晶、充能的水晶、有毒的水晶和炽热的水晶各一块	Bring Mayena a Moist, Charged, Noxious and Fiery Crystal
Q96131	58	54	老顽固，老朋友	An Oldstone But An Old Friend	126	将微光树枝交给凯萨拉斯	Take the Branch to Ketharas
Q96209	58	54	古树奥洛凯	The Ancient, Orokai	121	找到月光林地的奥洛凯	Find Orokai in Moonglade
Q96321	58	54	垂死的神灵	The Dying God	127	在海加尔山寻找可能对微光法杖感兴趣的人	Find someone interested in the Faintly Glowing Staff
Q96930	58	54	善变的乌鸦	The Capricious Corvid	114	回到好奇的乌鸦那里	Return to the Curious Crow
Q96931	58	54	向山顶进发	Heading Up the Mountain	126	在俯瞰宁静摇篮的桥上触碰乌鸦雕像，呼唤荒野之神杰雷曼	Touch the Crow Effigy to call Jereman
Q96939	58	54	生与死的平衡	The Balance of Life and Death	128	与荒野之神玛罗西斯交谈	Speak to Marrosis
Q96964	59	54	一个聪明的家伙	A Clever Creature	128	与荒野之神雷纳拉德交谈	Speak to Renalard
N1	物品：萨瓦里克长笛	Item: Flute of Xavaric	费伍德森林	Felwood	
N2			厄运之槌	Dire Maul	
N3	阿塔莱流放者	Atal'ai Exile	辛特兰	The Hinterlands	AWRFSLw
N4	铁砧阿图尔克	Aturk the Anvil	奥格瑞玛	Orgrimmar	AWuMpDp
N5	奥克斯	Ox	奥格瑞玛	Orgrimmar	AWuMlDr
N6	巨锤汉克	Hank the Hammer	暴风城	Stormwind City	AWtJ1Fw
N7	马克迦文	McGavan	荆棘谷	Stranglethorn Vale	AWaEhLy
N8	首席工程师沙克斯·比格维兹	Chief Engineer Bilgewhizzle	塔纳利斯	Tanaris	AWmINEd
N9	特伦顿·轻锤	Trenton Lighthammer	塔纳利斯	Tanaris	AWmICEg
N10	特洛亚斯·月风	Troyas Moonbreeze	菲拉斯	Feralas	AWkE-HH
N11	菲拉斯的历史	Feralas: A History	泰达希尔	Teldrassil	AWeIoOT
N12	达蕾恩·轻风	Daryn Lightwind	泰达希尔	Teldrassil	AWeIqOa
N13	艾奎尼克斯石碑	Equinex Monolith	菲拉斯	Feralas	AWkGECE
N14	克格尔·曲藤	Curgle Cranklehop	塔纳利斯	Tanaris	AWmIMEN
N15	狮鹫管理员沙拉克·鹰斧	Gryphon Master Talonaxe	辛特兰	The Hinterlands	AWRBiG9
N16	萨迪斯·格希德	Thadius Grimshade	诅咒之地	Blasted Lands	AWLKdDD
N17	物品：伊兰尼库斯精华	Item: Essence of Eranikus	沉没的神庙	Sunken Temple	
N18	皇家历史学家阿克瑟努斯	Royal Historian Archesonus	铁炉堡	Ironforge	AWvGAIp
N19	破碎的木筏	A Wrecked Raft	安戈洛环形山	Un'Goro Crater	AWpJ2Ku
N20	小背包	A Small Pack	安戈洛环形山	Un'Goro Crater	AWpJ3Kz
N21	桑德哈特	Thunderheart	荒芜之地	Badlands	AWKAhHj
N22	林克	Linken	安戈洛环形山	Un'Goro Crater	AWpG_BR
N23	多诺瓦·雪山	Donova Snowden	冬泉谷	Winterspring	AWsE5HE
N24	加里杨	Gaeriyan	塔纳利斯	Tanaris	AWmIbDp
N25	明显的墓碑	A Conspicuous Gravestone	塔纳利斯	Tanaris	AWmIaEj
N26	科琳	J.D. Collie	安戈洛环形山	Un'Goro Crater	AWpGjAb
N27	神射手贾拉玛弗	Galamav the Marksman	荒芜之地	Badlands	AWKA8Hd
N28	指挥官哥沙克	Commander Gor'shak	黑石深渊	Blackrock Depths	
N29	萨尔	Thrall	奥格瑞玛	Orgrimmar	AWuE9F6
N30	铁炉堡公主茉艾拉·铜须	Princess Moira Bronzebeard	黑石深渊	Blackrock Depths	
N31	艾瑞丹·蓝风	Eridan Bluewind	费伍德森林	Felwood	AWoICMv
N32	格拉克·洛克鲁布	Grark Lorkrub	燃烧平原	Burning Steppes	AWUGSFW
N33	雷克斯洛特	Lexlort	荒芜之地	Badlands	AWKA7Hc
N34	军官高图斯	Warlord Goretooth	荒芜之地	Badlands	AWKA6Hb
N35	娜玛拉小姐	Mistress Nagmara	黑石深渊	Blackrock Depths	
N36	艾雷	Arei	费伍德森林	Felwood	
N37	国王麦格尼·铜须	King Magni Bronzebeard	铁炉堡	Ironforge	AWvGHIy
N38	卡兰·巨锤	Kharan Mighthammer	黑石深渊	Blackrock Depths	
N39	皮普·急智	Finkle Einhorn	黑石塔	Blackrock Spire	
N40	玛雷弗斯的目录	Malyfous's Catalogue	冬泉谷	Winterspring	AWsJiGE
N41	奥里克斯	Aurius	斯坦索姆	Stratholme	
N42	玛莱恩·雷德帕斯	Marlene Redpath	西瘟疫之地	Western Plaguelands	AWOHsMS
N43	帕米拉·雷德帕斯	Pamela Redpath	东瘟疫之地	Eastern Plaguelands	AWPE3MM
N44	克罗米	Chromie	西瘟疫之地	Western Plaguelands	AWOGLKc
N45	奥比	Awbee	黑石塔	Blackrock Spire	
N46	哈尔琳	Haleh	冬泉谷	Winterspring	AWsIhIA
N47	耶兹巴	Jeziba	西瘟疫之地	Western Plaguelands	AWOGKKc
N48	游荡者目录	Catalogue of the Wayward	西瘟疫之地	Western Plaguelands	AWOGKKa
N49	卡林·雷德帕斯	Carlin Redpath	东瘟疫之地	Eastern Plaguelands	AWPLNH0
N50	尼古拉斯·瑟伦霍夫公爵	Duke Nicholas Zverenhoff	东瘟疫之地	Eastern Plaguelands	AWPLMH1
N51	物品：巴纳扎尔的头颅	Item: Head of Balnazzar	斯坦索姆	Stratholme	
N52	玛克斯韦尔·泰罗索斯男爵	Lord Maxwell Tyrosus	东瘟疫之地	Eastern Plaguelands	AWPLPHk
N53	艾瓦·萨克霍夫	Eva Sarkhoff	西瘟疫之地	Western Plaguelands	AWOK-Lh
N54	马杜克镇长	Magistrate Marduke	西瘟疫之地	Western Plaguelands	AWOLCLl
N55	莱尼德·巴萨罗梅	Leonid Barthalomew the Revered	东瘟疫之地	Eastern Plaguelands	AWPLPHj
N56	米奈希尔的礼物	Menethil's Gift	斯坦索姆	Stratholme	
N57	提里奥·弗丁	Tirion Fordring	东瘟疫之地	Eastern Plaguelands	AWPA0Fk
N58	画家瑞弗蕾	Artist Renfray	西瘟疫之地	Western Plaguelands	AWOKSLy
N59	巫女麦兰达	Myranda the Hag	西瘟疫之地	Western Plaguelands	AWOH8MK
N60	大领主泰兰·弗丁	Highlord Taelan Fordring	西瘟疫之地	Western Plaguelands	AWOGkCU
N61	纳萨诺斯·凋零者	Nathanos Blightcaller	东瘟疫之地	Eastern Plaguelands	AWPDeJ7
N62	瓦里玛萨斯	Varimathras	幽暗城	Undercity	AWyIyOa
N63	十字军领主瓦德玛尔	Crusader Lord Valdelmar	东瘟疫之地	Eastern Plaguelands	AWPLwLI
N64	战争大师拉格隆德	Warmaster Laggrond	奥特兰克山脉 · 奥特兰克山谷部落入口	Alterac Mountains - AV Horde entrance	AWIJvJN
N65	哈格丁中尉	Lieutenant Haggerdin	奥特兰克山脉 · 奥特兰克山谷联盟入口	Alterac Mountains - AV Alliance entrance	AWIGLMs
N66	辛德拉古灵	Shen'dralar Ancient	厄运之槌 · 西区庭院	Dire Maul - West courtyard	
N67	拉托尼库斯·月矛	Latronicus Moonspear	菲拉斯	Feralas	AWkEwHO
N68	塔罗·刺蹄	Talo Thornhoof	菲拉斯	Feralas	AWkL6G2
N69	物品：奥妮克希亚的头颅	Item: Head of Onyxia	奥格瑞玛	Orgrimmar	
N70	公告员高拉克	Warcaller Gorlach	奥格瑞玛	Orgrimmar	AWuF4Ly
N71	公告员古德曼	Crier Goodman	暴风城	Stormwind City	AWtI0Ll
N72	物品：奥妮克希亚的头颅	Item: Head of Onyxia	暴风城	Stormwind City	
N73	伯瓦尔·弗塔根公爵	Highlord Bolvar Fordragon	暴风城	Stormwind City	AWtMiGA
N74	物品：防御宝典	Item: Codex of Defense	厄运之槌	Dire Maul	
N75	物品：束缚之影	Item: Harnessing Shadows	厄运之槌	Dire Maul	
N76	物品：最伟大的猎手	Item: The Greatest Race of Hunters	厄运之槌	Dire Maul	
N77	物品：你与冰霜震击	Item: Frost Shock and You	厄运之槌	Dire Maul	
N78	物品：诺斯特罗的屠龙技术纲要	Item: Foror's Compendium of Dragon Slaying	厄运之槌	Dire Maul	
N79	物品：黯淡的精灵剑	Item: A Dull and Flat Elven Blade	厄运之槌	Dire Maul	
N80	博学者莱德罗斯	Lorekeeper Lydros	厄运之槌	Dire Maul	
N81	萨格尼	Sagorne Creststrider	奥格瑞玛	Orgrimmar	AWuGDFn
N82	作战公告！	Call to Arms!	辛特兰	The Hinterlands	AWRMXMW
N83	物品：野兽套牌	Item: Beasts Deck			
N84	物品：督军套牌	Item: Warlords Deck			
N85	物品：元素套牌	Item: Elementals Deck			
N86	吉瓦斯·格里加特	Gelvas Grimegate	莫高雷	Mulgore	AWEF9G_
N87	奥莫克	Ormok	奥格瑞玛	Orgrimmar	AWuG3Ii
N88	乔拉齐·拉文霍德公爵	Lord Jorach Ravenholdt	奥特兰克山脉	Alterac Mountains	AWINcMV
N89	大法师克希雷姆	Archmage Xylem	艾萨拉	Azshara	AWnEkGS
N90	瑟斯顿·科萨恩	Thurston Xane	雷霆崖	Thunder Bluff	AWwD8DS
N91	高阶牧师劳瑞娜	High Priestess Laurena	暴风城	Stormwind City	AWtHvG-
N92	奥汀克	Ogtinc	艾萨拉	Azshara	AWnGoGq
N93	指挥官阿什拉姆·瓦罗菲斯特	Commander Ashlam Valorfist	西瘟疫之地	Western Plaguelands	AWOGrNI
N94	格雷森·沙东布瑞克公爵	Lord Grayson Shadowbreaker	暴风城	Stormwind City	AWtHkH2
N95	高阶牧师赛尔丹尼斯	High Priest Thel'danis	西瘟疫之地	Western Plaguelands	AWOIINB
N96	部落英雄的灵魂	Fallen Hero of the Horde	悲伤沼泽	Swamp of Sorrows	AWbFXKV
N97	萨尔法	Salfa	冬泉谷	Winterspring	AWsEVFZ
N98	物品：魔法账本	Item: Magical Ledger	艾萨拉	Azshara	
N99	纳瑞安	Narain Soothfancy	塔纳利斯	Tanaris	AWmKMC6
N100	刚挖开的土堆	Freshly Dug Dirt	塔纳利斯	Tanaris	
N101	德莉亚娜	Deliana	铁炉堡	Ironforge	AWvGzIO
N102	莫克瓦尔	Mokvar	奥格瑞玛	Orgrimmar	AWuFeF_
N103	穆克斯·玛纳斯卡波	Mux Manascrambler	塔纳利斯	Tanaris	AWmINEQ
N104	安泰恩·哈尔蒙	Anthion Harmon	东瘟疫之地	Eastern Plaguelands	AWPEFBx
N105	伊思达·哈尔蒙	Ysida Harmon	东瘟疫之地	Eastern Plaguelands	
N106	法尔林·树影	Falrin Treeshaper	厄运之槌	Dire Maul	
N107	伯德雷	Bodley	黑石山	Blackrock Mountain	
N108	伯德雷	Bodley	黑石塔	Blackrock Spire	
N109	瓦塔拉克公爵之魂	Spirit of Lord Valthalak	黑石山	Blackrock Mountain	
N110	伯德雷	Bodley	铁炉堡	Ironforge	
N111	伯德雷	Bodley	奥格瑞玛	Orgrimmar	
N112	加里昂·温德尔（联盟）/ 欧文·萨德（部落）	Garion Wendell (Alliance) / Owen Thadd (Horde)	暴风城 / 幽暗城	Stormwind City / Undercity	
N113	伯杜恩·崖酿	Berdun Cliffbrew	艾萨拉 · 塔伦迪斯营地	Azshara - Talrendis Point	AWnB-MG
N114	凯萨拉斯	Ketharas	海加尔山	Mount Hyjal	AmyLdMz
N115	库尔	Kurll	艾萨拉 · 瓦罗莫克	Azshara - Valormok	AWnDaIJ
N116	护门者拉格罗尔	Gatekeeper Rageroar	艾萨拉 · 乌索兰	Azshara - Ursolan	AWnGoDR
N117	蒂亚拉·白鬃	Tiala Whitemane	海加尔山	Mount Hyjal	AmyKwH6
N118	玛罗西斯	Marrosis	海加尔山	Mount Hyjal	AmyEPH0
N119	雷纳拉德	Renalard	海加尔山	Mount Hyjal	AmyJYHu
N120	啸天者欧穆隆	Skylord Omnuron	海加尔山	Mount Hyjal	AmyIfKA
N121	德迪利特·星焰	Dendrite Starblaze	月光林地	Moonglade	AWqIyEy
N122	奥洛凯	Orokai	月光林地	Moonglade	AWqGfG0
N123	索里奥斯馆长	Curator Thorius	铁炉堡	Ironforge	AWvLLCd
N124	大药剂师法拉尼尔	Master Apothecary Faranell	幽暗城	Undercity	AWyHoK1
N125	玛耶娜·寻地者	Mayena Earthseeker	莫高雷	Mulgore	AWEFdDd
N126	好奇的乌鸦	Curious Crow	海加尔山	Mount Hyjal	AmyHjNZ
N127	维利西安	Velician	海加尔山	Mount Hyjal	AmyFvMP
N128	杰雷曼	Jereman	海加尔山	Mount Hyjal	AmyGdHF
O1318	找到戈多克力量护手，并将它交给厄运之槌的克罗卡斯。 根据克罗卡斯所说的，“传说”自称是王子的精灵托塞德林从一名戈多克食人魔手中偷走了那件神器。	Find the Gauntlet of Gordok Might and return it to Captain Kromcrush in Dire Maul. According to Kromcrush, the "old timey story" says that Tortheldrin - a "creepy" elf who called himself a prince - stole it from one of the Gordok kings.
O3701	到燃烧平原的索瑞森废墟中去，从索瑞森遗物上搜集信息。当你收集到足够的信息之后，就回到皇家历史学家阿克瑟努斯那里。	Venture to the Ruins of Thaurissan in the Burning Steppes and recover information from the Thaurissan Relics. Return to Royal Historian Archesonus when you have recovered the information.
O3909	去菲拉斯找格雷甘·山酒。从他那里问到获取视灵药剂的方法，然后向冬泉谷的多诺瓦·雪山复命。	Seek out Gregan Brewspewer in northern Feralas. From him, learn how you may acquire the Videre Elixir, then return to Donova Snowden in Winterspring.
O3962	到马绍尔营地南边的火羽山去。 找到火焰使者，并使用图腾除掉它的防护光环。在击败它之后从洞中取得金色火焰。	Travel to Fire Plume Ridge, south of Marshal's Refuge. Find Blazerunner and use the totem to remove his protective aura. Once he has been defeated, acquire the Golden Flame from the cave.
O3981	在黑石深渊里找到指挥官哥沙克。 在那幅草图上画着的是一个铁栏后面的兽人，也许你应该到某个类似监狱的地方去找找看。	Find Commander Gor'shak in Blackrock Depths. You recall that the crudely drawn picture of the orc included bars drawn over the portrait. Perhaps you should search for a prison of some sort.
O4001	与卡兰·巨锤谈一谈，收集关于绑架公主铁炉堡公主茉艾拉·铜须这一事件的情报。将情报反馈给奥格瑞玛城里的萨尔。 哥沙克提到过卡兰被关在附近的某个牢房中。	Speak with Kharan Mighthammer and gather information about Princess Moira Bronzebeard's kidnapping. Take that information to Thrall in Orgrimmar. You recall Gor'shak mentioning that Kharan is being held in a cell nearby.
O4005	把阿奎尔之书、银爪和铁树之心带到塔纳利斯去。 使用这本书召唤亚奎门塔斯。 在图腾完成之后，把它交给马绍尔营地的科琳。	Take the Book of Aquor, the Silvery Claws, and the Irontree Heart to Tanaris. Use the Book of Aquor to summon Aquementas. After you have the completed totem, take it to J.D. Collie in Marshal's Refuge.
O4121	押送你的囚犯格拉克·洛克鲁布。穿过燃烧平原和黑石山脉，一直走到灼热峡谷。 雷克斯洛特曾经告诉过你，他会让他的人等在黑石山脉的另外一边准备接收格拉克。 另外，你还要把瑟银镣铐一并还给雷克斯洛特。	Escort your prisoner, Grark Lorkrub, through Burning Steppes and through Blackrock Mountain to the Searing Gorge. You recall Lexlort mentioning that he would have his men waiting on the other side to take Grark into custody. You will also be required to hand over your Thorium Shackles to Lexlort.
O4122	到燃烧平原去找到格拉克·洛克鲁布。你回忆起雷克斯洛特曾经提起过，格拉克应该是在一座大型的黑石要塞中。 当你找到格拉克·洛克鲁布之后，用瑟银镣铐把他铐起来，然后将其带回灼热峡谷。雷克斯洛特会让他的部下等在那里接应你。	Travel to the Burning Steppes and find Grark Lorkrub. You recall Lexlort mentioning that he was last seen in a massive Blackrock fortress. When you find Grark Lorkrub, use the Thorium Shackles to bind him and then lead him back through Blackrock Mountain to the Searing Gorge. Lexlort will have his men waiting on the other side to take Grark into custody.
O4341	去黑石深渊找到卡兰·巨锤。 国王提到卡兰在那里负责看守囚犯——也许你应该在监狱附近寻找他。	Travel to Blackrock Depths and find Kharan Mighthammer. The King mentioned that Kharan was being held prisoner there - perhaps you should try looking for a prison.
O4903	杀死欧莫克大王、指挥官沃恩和维姆萨拉克。找到重要的黑石文件，然后向卡加斯的军官高图斯汇报。	Slay Highlord Omokk, War Master Voone, and Overlord Wyrmthalak. Recover Important Blackrock Documents. Return to Warlord Goretooth in Kargath when the mission has been accomplished.
O4941	和奥格瑞玛的伊崔格谈一谈。讨论完毕后，咨询萨尔的意见。 你回忆起曾在萨尔的大厅中见过伊崔格。	Speak with Eitrigg in Orgrimmar. When you have discussed matters with Eitrigg, seek council from Thrall. You recall having seen Eitrigg in Thrall's chamber.
O5063	为了制造血色学者之帽，你必须将下列物品交给玛雷弗斯·暗锤：1块比斯巨兽的皮，5根磨损的憎恶缝合线，8块奥术水晶，5根魔化红线。 另外你还必须支付50金币的制作费用。	In order to create the Cap of the Scarlet Savant, you will be required to bring the following items back to Malyfous Darkhammer: 1 Pristine Hide of the Beast; 5 Frayed Abomination Stitchings; 8 Arcane Crystals; 5 Enchanted Scarlet Thread. You will also be required to pay 50 gold pieces for the crafting of the item.
O5067	为了制造阿卡纳护腿，你必须将下列物品交给玛雷弗斯·暗锤：1块比斯巨兽的皮，5根磨损的憎恶缝合线，5块奥金锭，5份莱斯·霜语的防腐液。 另外你还必须支付50金币的制作费用。	In order to create the Leggings of Arcana, you will be required to bring the following items back to Malyfous Darkhammer: 1 Pristine Hide of the Beast; 5 Frayed Abomination Stitchings; 5 Arcanite Bars; 5 Frostwhisper's Embalming Fluid. You will also be required to pay 50 gold pieces for the crafting of the item.
O5068	为了制造嗜血胸甲，你必须将下列物品交给玛雷弗斯·暗锤：1块比斯巨兽的皮，10根磨损的憎恶缝合线，5块奥金锭，5块暗影之皮。 另外你还必须支付50金币的制作费用。	In order to create the Breastplate of Bloodthirst, you will be required to bring the following items back to Malyfous Darkhammer: 1 Pristine Hide of the Beast; 10 Frayed Abomination Stitchings; 5 Arcanite Bars; 5 Skin of Shadow. You will also be required to pay 50 gold pieces for the crafting of the item.
O5166	为了铸造多彩巨龙胸甲，你必须把以下材料交给雕刻者耶兹巴： 1块多彩龙鳞。 10块闪亮的彩色龙鳞。 10份英雄之血。 10块磨损的憎恶缝合线。	To forge the Breastplate of the Chromatic Flight, you will be required to bring the following items to Jeziba the 'Sculptor': 1 Chromatic Carapace. 10 Brilliant Chromatic Scales. 10 Blood of Heroes. 10 Frayed Abomination Stitchings.
O5167	为了铸造多彩挑战者腿甲，你必须把以下材料交给雕刻者耶兹巴： 1块多彩龙鳞。 10块闪亮的彩色龙鳞。 10份英雄之血。 5块暗影之皮。	To forge the Legplates of the Chromatic Defier, you will be required to bring the following items to Jeziba the 'Sculptor': 1 Chromatic Carapace. 10 Brilliant Chromatic Scales. 10 Blood of Heroes. 5 Skin of Shadow.
O5382	在通灵学院中找到瑟尔林·卡斯迪诺夫教授。杀死他，并烧毁艾瓦·萨克霍夫和卢森·萨克霍夫的遗体。任务完成后就回到艾瓦·萨克霍夫那儿。	Find Doctor Theolen Krastinov inside the Scholomance. Destroy him, then burn the Remains of Eva Sarkhoff and the Remains of Lucien Sarkhoff. Return to Eva Sarkhoff when the task is complete.
O5384	带着无辜者之血回到通灵学院，将它放在门廊的火盆下面，基尔图诺斯会前来吞噬你的灵魂。 勇敢地战斗吧，不要退缩！杀死基尔图诺斯，然后回到艾瓦·萨克霍夫那儿。	Return to the Scholomance with the Blood of Innocents. Find the porch and place the Blood of Innocents in the brazier. Kirtonos will come to feast upon your soul. Fight valiantly, do not give an inch! Destroy Kirtonos and return to Eva Sarkhoff.
O5461	到阿拉希高地的激流堡遗迹里面寻找巫妖生前的遗物。如果你能找到这样的东西，就把它交给马杜克镇长。	Travel to the Arathi Highlands, to the ruins of Stromgarde. Search Stromgarde for a Keepsake of Remembrance. If you find such an item, return with it to Magistrate Marduke.
O5462	到东瘟疫之地的圣光之愿礼拜堂去找到莱尼德·巴萨罗梅，给他看看巫妖生前的遗物，并告诉他你收集到的情报。	Travel to Light's Hope in Eastern Plaguelands and seek out Leonid Barthalomew the Revered. Show him the Keepsake of Remembrance and tell him all that you have discovered.
O5466	在通灵学院里找到莱斯·霜语。当你找到他之后，使用禁锢灵魂的遗物破除其亡灵的外壳。如果你成功地破除了他的不死之身，就杀掉他并拿到莱斯·霜语的头颅。把那个头颅交给马杜克镇长。	Find Ras Frostwhisper in the Scholomance. When you have found him, use the Soulbound Keepsake on his undead visage. Should you succeed in reverting him to a mortal, strike him down and recover the Human Head of Ras Frostwhisper. Take the head back to Magistrate Marduke.
O5515	在通灵学院找到詹迪斯·巴罗夫并打败她。从她的尸体上找到卡斯迪诺夫的恐惧之袋，然后将其交给艾瓦·萨克霍夫。	Locate Jandice Barov in the Scholomance and destroy her. From her corpse recover Krastinov's Bag of Horrors. Return the bag to Eva Sarkhoff.
O5544	在东瘟疫之地搜索腐肉虫和腐肉吞噬者。杀了它们并收集它们的肉。当你收集到15块食腐虫肉块之后，就回到提里奥·弗丁那里。	Seek out the Carrion Grubs and Devourers of the region. Slay them and harvest their meat. Return to Tirion Fordring when you have gathered 15 Slabs of Carrion Worm Meat.
O5721	将遗物包裹放在达隆郡的广场中。 在霍古斯死亡之前，达维必须存活。 在雷德帕斯队长堕落之前保证他存活。 击败堕落的雷德帕斯。 当约瑟夫·雷德帕斯出现在广场中时，与他的灵魂进行交谈，然后回到帕米拉的家中去找帕米拉。	Place the Relic Bundle at the Darrowshire town square. Prevent Davil Lightfire's death until the death of Horgus. Prevent Captain Redpath's death until Redpath the Corrupted appears. Defeat Redpath the Corrupted. Speak with the spirit of Joseph Redpath when he appears at the town square, then speak with Pamela at her home.
O5848	到瘟疫之地北部的斯坦索姆去。你可以在血色十字军堡垒中找到“爱与家庭”这幅画，它被隐藏在另一幅描绘两个月亮的画之后。 把这幅画还给提里奥·弗丁。	Travel to Stratholme, in the northern part of the Plaguelands. It is in the Scarlet Bastion that you will find the painting 'Of Love and Family,' hidden behind another painting depicting the twin moons of our world. Return the painting to Tirion Fordring.
O5862	和巫女麦兰达交谈以获得血色幻象的效果。在血色幻象的掩护下深入壁炉谷，将提里奥的礼物交给大领主泰兰·弗丁。 壁炉谷在北方，泰兰应该在玛登霍尔德城堡里面。	Speak to Myranda to gain the Scarlet Illusion. Travel to Hearthglen while under the Scarlet Illusion and deliver Tirion's Gift to Highlord Taelan Fordring. Hearthglen is to the north, Taelan should be inside of Mardenholde Keep.
O6145	返回东瘟疫之地，找到并杀死红衣信使，拿到大十字军的命令。 把命令交给纳萨诺斯·凋零者，并等待进一步的指示。	Return to Eastern Plaguelands and track down the Crimson Courier. Kill the Courier and recover the Grand Crusader's Command. Take the command to Nathanos Blightcaller for further instruction.
O6146	到玛瑞斯农场东南方的提尔之手去，抵达那里之后就咬一口烂苹果。在血色十字军伪装的掩护下，把大十字军的命令交给十字军领主瓦德玛尔。	Travel to Tyr's Hand, southeast of the Marris Stead. Once there, take a bite of the Rotten Apple. While under the guise of the Scarlet Crusade, deliver the Grand Crusader's Command to Crusader Lord Valdelmar.
O6148	血色十字军正在从提尔之手到斯坦索姆的路上巡逻，你可以在巡逻队中找到圣者德米提雅和她的随从，找到并杀死她。如果你成功了，就回到纳萨诺斯·凋零者那里去复命。	The Scarlet Crusade is on the move. Somewhere along the road from Tyr's Hand to Stratholme you will find the Oracle, Demetria, and her entourage. Hunt her down and slay her. Return to Nathanos Blightcaller should you succeed.
O7181	血怒者科尔拉克躲在冰斧洞穴的深处。据说只有在第1001个冰斧巨魔被干掉的时候，这个强大的冰斧巨魔领袖才会出现。 到冰斧洞穴中去，杀掉所有挡在你面前的巨魔，直到科尔拉克出现为止。杀掉科尔拉克，然后向拉格隆德复命。	According to legend, the leader of the mighty Winterax trolls appears at will to wreak havoc on the denizens of Alterac Valley. Should Korrak make himself known, destroy him and return to Warmaster Laggrond.
O7461	你必须干掉5座水晶塔周围的守卫，那5座水晶塔维持着关押伊莫塔尔的监狱。一旦水晶塔的能量被削弱，伊莫塔尔周围的能量力场就会消散。 进入伊莫塔尔的监狱，干掉站在中间的那个恶魔。最后，在图书馆挑战托塞德林王子。 当任务完成之后，到庭院中去找辛德拉古灵。	You must destroy the guardians surrounding the 5 Pylons that power the Prison of Immol'thar. Once the Pylons have powered down, the force field surrounding Immol'thar will have dissipated. Enter the Prison of Immol'thar and eradicate the foul demon that stands at its heart. Finally, confront Prince Tortheldrin in Athenaeum. Return to the Shen'dralar Ancient in the courtyard should you complete this quest.
O7462	返回图书馆去找到辛德拉的宝藏。拿取你的奖励吧！	Return to the Athenaeum and find the Treasure of the Shen'dralar. Claim your reward!
O7509	你必须设法让奥妮克希亚对这把未淬火的的上古之刃喷射火焰。完成之后，捡起加热过的上古之刃。你要注意的是，加热过的上古之刃不会一直保持被加热的状态，时间非常紧迫。 在把它给我拿回来之前的最后一步是杀掉那条龙，并将加热过的上古之刃插入她的尸体中。 完成这些之后，奎尔塞拉就是你的了。	You must get Onyxia to breathe fire on the Unfired Ancient Blade. Once this is done, pick up the now Heated Ancient Blade. Be warned, a Heated Ancient Blade will not remain heated forever - time is of the essence. The last step before returning to me is to slay the beast and drive the Heated Ancient Blade into her corpse. Do this and Quel'Serrar will be yours.
O7861	你必须杀掉邪恶祭司海克斯和20名邪枝精英守卫。任务完成之后回到辛特兰的恶齿村，向断齿族长报告。 你可以在辛特兰的邪枝巨魔城市辛萨罗的顶部找到他们。	You have been ordered to slay Vile Priestess Hexx and 20 Vilebranch Aman'zasi Guards. See Primal Torntusk at Revantusk Village in the Hinterlands once this task is complete. Vile Priestess Hexx and the Aman'zasi Guards can be found atop Jintha'alor in the Hinterlands.
O7862	你必须消灭20个邪枝狂战士、20个邪枝暗影猎手、20个邪枝饮血者和20个邪枝噬魂者。 完成任务之后向辛特兰恶齿村的断齿族长复命。	You have been tasked with the decimation of 20 Vilebranch Berserkers, 20 Vilebranch Shadow Hunters, 20 Vilebranch Blood Drinkers, and 20 Vilebranch Soul Eaters. Should you complete this task, return to Primal Torntusk at Revantusk Village in the Hinterlands.
O7877	返回图书馆去找到辛德拉的宝藏。拿取你的奖励吧！	Return to the Athenaeum and find the Treasure of the Shen'dralar. Claim your reward!
O8255	收集4份健康的野鹿腺体，把它们交给艾萨拉的奥汀克。奥汀克住在埃达拉斯废墟东北部悬崖的顶部。	Acquire 4 Healthy Courser Glands and bring them to Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast the Ruins of Eldarath.
O8257	前往沉没的阿塔哈卡神庙，杀死绿龙摩弗拉斯，将他的血液交给费伍德森林中的格雷塔·苔蹄。沉没的神庙的入口就在悲伤沼泽中。	Kill Morphaz in the sunken temple of Atal'Hakkar, and return his blood to Greta Mosshoof in Felwood. The entrance to the sunken temple can be found in the Swamp of Sorrows.
O8258	在斯坦索姆地下室的尸骨储藏所的中心使用预言水晶球。然后你必须与被召唤出来的幽灵作战。击败这些幽灵之后，死亡骑士达克雷尔才会出现，你的任务就是击败他。 把死亡骑士达克雷尔的头颅交给奥格瑞玛智慧谷的萨格尼。	Use the Divination Scryer in the heart of the Great Ossuary's basement in the Scholomance. Doing so will bring forth spirits you must fight. Defeating these spirits will summon forth Death Knight Darkreaver; defeat him. Bring Darkreaver's Head to Sagorne Creststrider in the Valley of Wisdom, Orgrimmar.
O8464	萨尔法要你去杀死8个冬泉萨满祭司、8个冬泉巢穴守卫和8个冬泉巨熊怪。萨尔法就站在冬泉谷的木喉要塞入口处。	Salfa wants you to kill 8 Winterfall Shaman, 8 Winterfall Den Watchers, and 8 Winterfall Ursa. Salfa is located just outside the entrance to Timbermaw Hold in Winterspring.
O8606	塔纳利斯的纳瑞安要你去冬泉谷，把一袋金子放在绑匪的勒索信上所写的位置。他还要求你教训一下那些家伙！	Narain Soothfancy in Tanaris wants you to travel to Winterspring and place the Bag of Gold at the drop off point documented by the booknappers.
O8620	把8章《龙语傻瓜教程》的章节用魔法书封面合起来，然后把完整的《龙语傻瓜教程：第二卷》交给塔纳利斯的纳瑞安。	Recover the 8 lost chapters of Draconic for Dummies and combine them with the Magical Book Binding and return the completed book of Draconic for Dummies: Volume II to Narain Soothfancy in Tanaris.
O8921	将1个精密奥金转换器、4份强效不灭精华、10瓶石鳞鱼油、25份火山灰和40枚金币交给加基森的穆克斯·玛纳斯卡波。	Return to Mux Manascrambler in Gadgetzan with 1 Delicate Arcanite Converter, 4 Greater Eternal Essence, 10 Stonescale Oil, 25 Volcanic Ash and 40 gold.
O8924	使用灵质提纯器在希利苏斯收集12份烧焦的灵质，在冬泉谷收集12份冰冻的灵质，以及在东瘟疫之地收集12份稳定的灵质。然后将这些东西与灵质提纯器一起交给加基森的穆克斯·玛纳斯卡波。	Use the Ectoplasmic Distiller near incorporeal undead to collect 12 Scorched Ectoplasms in Silithus, 12 Frozen Ectoplasms in Winterspring and 12 Stable Ectoplasms in the Eastern Plaguelands. Bring them along with the Ectoplasmic Distiller back to Mux Manascrambler in Gadgetzan.
O8928	到冬泉谷南部的暗语峡谷入口附近去，在那里的一处洞穴内的某个小鬼那里购买一根恶魔元素之杖，并把它交给加基森的穆克斯·玛纳斯卡波。	Search for an imp inside a cave at the entrance of Darkwhisper Gorge in southern Winterspring, purchase a Fel Elemental Rod and return to Mux Manascrambler in Gadgetzan.
O8949	在厄运之槌和黑石塔的食人魔身上收集25串食人魔珠串，然后回去向厄运之槌图书馆内的法尔林·树影复命。	Collect 25 Ogre Warbeads from Ogres inside Dire Maul or Blackrock Spire and return to Falrin Treeshaper inside the Athenaeum in Dire Maul.
O8950	将1份游荡鬼灵的精华、4个黑暗符文和8个大块魔光碎片交给厄运之槌图书馆内的法尔林·树影。	Bring the following to Falrin Treeshaper inside Dire Maul: 1 Jeering Spectre's Essence, 4 Dark Runes and 8 Large Brilliant Shards.
O8951	带上一双野性之心长靴、一条野性之心褶裙和一副野性之心肩甲，回去向铁炉堡的德莉亚娜复命。	Return to Deliana in Ironforge with a set of Wildheart Boots, a Wildheart Kilt and Wildheart Spaulders.
O8961	收集伊森迪奥斯的余炭、艾博希尔灰烬和灰烬公爵的残渣，并从银色黎明军需官那儿购买一只空火盆，然后将这些东西交给黑石山的伯德雷。	Gather the Incendicite of Incendius, the Ember of Emberseer and the Cinder of Cynders, along with a Hallowed Brazier, and return them to Bodley inside Blackrock Mountain.
O8989	使用召唤火盆召唤出莫尔·灰蹄的灵魂，然后杀掉他。完成之后，将召唤火盆与瓦塔拉克公爵的饰品还给黑石山里的伯德雷。	Use the Brazier of Beckoning to summon forth the spirit of Mor Grayhoof and slay him. Return to Bodley inside Blackrock Mountain with the recombined Lord Valthalak's Amulet and the Brazier of Beckoning.
O8994	从黑石塔的兽人那儿收集40副黑石护腕，把它们和一瓶超级能量合剂一起交给黑石山的伯德雷。	Gather 40 Blackrock Bracers and acquire a Flask of Supreme Power. Return them to Bodley inside Blackrock Mountain.
O8995	在比斯巨兽的房间里使用召唤火盆，召唤瓦塔拉克公爵。杀死他，对尸体使用瓦塔拉克的饰品。然后将瓦塔拉克的饰品还给瓦塔拉克公爵之魂。	Use the Brazier of Beckoning to summon Lord Valthalak. Dispatch him, and use Lord Valthalak's Amulet on the corpse. Then, return Lord Valthalak's Amulet to the Spirit of Lord Valthalak.
O9015	到黑石深渊的竞技场去，在你被裁决者格里斯通宣判之后将挑战之旗插在场地中央。杀死塞尔德林和他的角斗士，然后将瓦塔拉克饰品第一部分交给东瘟疫之地的安泰恩·哈尔蒙。	Travel to the Ring of the Law in Blackrock Depths and place the Banner of Provocation in its center as you are sentenced by High Justice Grimstone. Slay Theldren and his gladiators and return to Anthion Harmon in the Eastern Plaguelands with the first piece of Lord Valthalak's amulet.
]==] }
