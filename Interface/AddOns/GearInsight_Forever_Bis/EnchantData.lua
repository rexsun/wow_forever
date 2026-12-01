-- 自动生成：scripts/gi_forever_bis_wcl.py，⛔别手改
-- 无限 60 级 BiS 附魔（11-25 用户「60 的 BIS 界面换成正式服的那种，有附魔各种的，展示」）：WCL 60 级地下城日志里每专精每格 ≥10 人在用的前 3 个附魔（只统计装等 ≥58 的角色）。
-- 名字 / 效果 / 怎么获得全部来自《无限》客户端 DB2（SpellItemEnchantment / SpellEffect / SpellName / ItemEffect），⛔ 不用 WCL 给的附魔名（那是正式服名字表）。
-- 插件 GearInsight_Forever_Bis/BisPage.lua 第一次看某专精才按行拆；网站 / 小程序读 gear_<职业>.json 的 ench60 / enchDict（同一次生成）。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.EnchantData = { minN = 10, top = 3, hiIlvl = 58, hiMin = 30, chars = 8622, charsAll = 14631, reports = 4119, from = "2026-11-10", to = "2026-11-23",
  d = [==[

N	Warrior/Arms	43	78	0	head=1:	neck=2:	shoulder=0:	back=5:	chest=15:	wrist=11:	hands=20:	legs=14:	feet=24:	main=26:20034,12	off=0:	ranged=0:
C	Warrior/Arms	head=100,110,108s,93,96	neck=100,80,54,80,64	shoulder=100,109,113s,108s3,82	back=100,100,92,83,77	chest=100s,85s,68,74s3,54s	wrist=100,85,90,83,80	hands=100,114s,78,88,96s3	waist=100,118,89,87,98s3	legs=89,100s3,77,80,82s	feet=100s,72s,66,66,62	finger=100,117,91,98,89,82	main=100,71,91,92,92	off=100,83,79,74,74	ranged=100,109,75,68,65
N	Warrior/Fury	440	719	0	head=14:	neck=53:1249019,48	shoulder=1:	back=55:1219587,20;13882,24	chest=157:13941,56;19057,25;1254768,18	wrist=112:20010,12;13939,69;13661,20	hands=174:20013,36;13887,46;13815,18	legs=120:1254772,34;1254768,33;19057,23	feet=184:9783,70;13890,26;1254768,17	main=213:20034,131;13898,45;13943,12	off=186:20034,112;13898,45;13943,12	ranged=2:
C	Warrior/Fury	head=100,72,65,63,60	neck=100,84,80,80,69,54	shoulder=100,96s4,92,91,72	back=100,65,61,60,50	chest=100,83s4,83,74,62	wrist=100,98,96,86,76s4	hands=100s2,96s3,83,80,76s4	waist=100,99,85,82s3,80s4	legs=100s2,92s4,91,72,66	feet=100s,92,91,90s4,85	finger=100,97,83,81,72,56	main=100s2,96,93,91,77	off=100,98s2,96,92,76	ranged=100,92,81,69,56
N	Warrior/Protection	761	1277	0	head=6:	neck=66:1249019,36;1249060,24	shoulder=0:	back=99:13746,37;1219587,13;13882,33	chest=312:19057,143;13858,45;13941,34	wrist=218:20011,47;13945,34;13939,57	hands=285:19057,105;13815,24;13887,58	legs=235:19057,157;1254768,29;1254772,17	feet=354:9783,105;19057,92;13890,35	main=297:20034,114;13898,64;1248760,55	off=361:9781,149;16623,107;20017,67	ranged=5:
C	Warrior/Protection	head=100s6,99,90,86,66	neck=100,96,81,77,46,42	shoulder=100s3,93s6,87,79,70	back=100,83,81,80,73	chest=100,95,89s6,84,79	wrist=100s3,94s3,89s6,89,86	hands=100s3,89,80s6,78,64	waist=100s3,95,91,89s6,69	legs=100s3,95,91,89s6,72	feet=100s3,89,84s6,84,79	finger=100,98,91,85,69,63	main=100,100,92,91s,72	off=100,96,95,93,87,33	ranged=100,75,60,58,38
N	Paladin/Retribution	460	760	0	head=3:	neck=24:1249057,14;1249019,10	shoulder=3:	back=46:13882,19	chest=129:1254767,32;13941,27;19057,12	wrist=89:13939,42;1220624,16	hands=137:13887,38;1254767,26;19057,13	legs=100:1254767,37;19057,19;1254768,14	feet=149:1254767,32;9783,27;13935,18	main=212:20034,103;13898,48;13937,26	off=4:	ranged=0:
C	Paladin/Retribution	head=100,89,88s3,72,70	neck=100,86,83,79,69,26	shoulder=100s3,80,77,76s3,69	back=100,64,64,63,60,32	chest=100,99s3,88,85,82	wrist=100,100,94,89s3,88	hands=100s3,91,87,75s3,69	waist=100s3,97,94,84,82s3	legs=100s3,99,84,80,71	feet=100s3,93s,73s3,66,64	finger=100,88,75,58,46,28	main=100,98,97,95,92	off=100,86,99,82,79
N	Paladin/Protection	566	939	0	head=1:	neck=39:1249060,21;1249057,15	shoulder=8:	back=79:13746,46;13882,10	chest=280:1254767,69;19057,62;13858,54	wrist=171:13945,40;20011,29;1220624,20	hands=244:1254767,75;19057,57;1254770,29	legs=225:1254767,90;19057,72;1254770,24	feet=277:1254767,81;19057,46;20020,42	main=206:1248805,71;1248760,39;13898,32	off=300:9781,127;16623,93;20017,42	ranged=0:
C	Paladin/Protection	head=100,98s5,94,90,89	neck=100,96,95,86,71	shoulder=100,97s3,89s5,84,71	back=100,96,90,87,81,80	chest=100,92s4,90,89s5,87	wrist=100s3,91s3,83s4,80s5,79	hands=100s3,88s4,85,81s3,68s5	waist=100s3,91,90s4,84s5,67	legs=100s3,80s4,77,72,71s5	feet=100s3,80s4,80s4,75,73s5	finger=100,98,92,88,64	main=100,93,90,89,84	off=100,99,98,95,93
N	Paladin/Holy	251	410	0	head=1:	neck=21:1249058,18	shoulder=1:	back=14:	chest=73:13917,22;1254767,14	wrist=47:13822,12	hands=44:1254767,18;13948,12	legs=41:1254767,17;1254750,12	feet=61:1254767,18;9783,11	main=71:1248805,35;1248757,23	off=12:	ranged=0:
C	Paladin/Holy	head=100,93s5,92,89,87	neck=100,88,75,70,51,38	shoulder=100,91s,83,76,71	back=100,78,65,47,43	chest=100,85,82,74,99s	wrist=100,81,74s2,71,63	hands=100,96,95,88s2,73	waist=100,98,73s5,61,46s2	legs=100,87,74,71,65	feet=100,91,86,80,74	finger=100,82,60,55,55	main=100,80,74,8,6	off=100,93,80,79,77
N	Hunter/BeastMastery	185	388	0	head=4:	neck=11:1249059,11	shoulder=0:	back=22:13882,11	chest=75:19057,20;1254768,14;13941,12	wrist=29:7779,10	hands=80:20012,23;13815,14;19057,11	legs=67:1254768,17;1254772,17;19057,16	feet=60:19057,10	main=22:1248510,10	off=0:	ranged=108:12460,101
C	Hunter/BeastMastery	head=100,91,89,84s6,47	neck=100,81,81,62,55,66	shoulder=100,93,91,84,83s6	back=100,84,72,52,51	chest=100,69s6,67,55,52	wrist=100,95s2,91s6,76,101	hands=100s2,92,78,71s6,66s2	waist=100,96,89,72,60s6	legs=100s2,88,80s6,64,55	feet=100,88s6,83,76,87s	finger=100,80,70,55,46	main=100,86,84,78,74	off=89,75,82,100,92	ranged=100,98,95,94,96
N	Hunter/Marksmanship	742	1181	0	head=26:15402,24	neck=80:1249059,80	shoulder=1:	back=122:1219587,46;13882,46;13419,22	chest=293:19057,64;13941,55;1254768,43	wrist=155:1217203,53;1248500,29;7779,32	hands=374:20012,135;13815,110;19057,34	legs=262:1254772,82;1254768,59;19057,56	feet=281:20023,43;13935,46;19057,34	main=166:1248510,50;27837,48;1248805,26	off=10:	ranged=503:12460,469;12459,16;3975,15
C	Hunter/Marksmanship	head=100,91,89,82s6,46	neck=100,90,70,70,53,48	shoulder=100,98,92s2,90,89s6	back=100,84,72,52,51	chest=100,68s6,66,54,52	wrist=100,99,94s,90s6,75	hands=100s2,90,76,70s6,65s	waist=100,96,92,72,60s6	legs=100s2,89,79s6,65s,54	feet=100,88s6,83,80,76	finger=100,80,73,55,46	main=100,87,86,60,35	off=100,89,75,82,92	ranged=100,98,96,95,94
N	Hunter/Survival	141	218	0	head=7:	neck=11:1249059,11	shoulder=1:	back=16:	chest=49:13941,12	wrist=21:	hands=71:20012,19;13815,19	legs=48:1254768,12;19057,11;1254772,11	feet=53:	main=49:13898,19;20034,15	off=42:13898,18;20034,11	ranged=46:12460,42
C	Hunter/Survival	head=100,93,93,91,110s	neck=100,86,58,85,73	shoulder=100,96,91,88s6,69	back=100,87,79,56,63	chest=100,70s6,66,57,90s	wrist=100,97,96s2,92s6,93s3	hands=100s2,96,75s6,71s2,83	waist=100,93,87,83s2,59s6	legs=100s2,93,84s6,99,83s3	feet=100,91s6,86,92s,87s	finger=100,76,68,57,46	main=100,58s2,52,81,83	off=100,98,86,86s2,49	ranged=100,98,94,92,96
N	Rogue/Assassination	155	234	0	head=2:	neck=23:1249059,23	shoulder=1:	back=24:1219587,12	chest=45:13941,13	wrist=31:1217203,15	hands=67:20012,24;13815,19	legs=47:1254772,18;19057,11	feet=52:1328948,13;13890,12	main=66:20034,39;13898,15	off=60:20034,30;13898,13	ranged=2:
C	Rogue/Assassination	head=100,86,76,74s5,97s3	neck=100,84,64,94,84	shoulder=100,94s3,83s5,75,47s3	back=100,78,62,45,83	chest=100s5,77,75s2,68,55s3	wrist=100s5,93s3,132,122,92	hands=100s2,69s3,63s3,59s5,88	waist=100,51s3,48s5,61s,52	legs=100s2,73s3,73,69s3,63s5	feet=100s3,80s5,48,70,67	finger=100,85,78,67,58,50	main=100,96,94,93,86	off=100,98,93,90,77	ranged=100,97,76,65,49
N	Rogue/Combat	701	1232	0	head=6:	neck=59:1249059,59	shoulder=5:	back=120:1219587,47;13882,49;13419,18	chest=238:19057,52;13941,48;1254768,42	wrist=173:1217203,55;1248500,30;13939,31	hands=361:20012,125;13815,102;19057,36	legs=266:1254772,97;1254768,59;19057,55	feet=304:13890,51;1328948,45;19057,36	main=347:20034,190;13898,103;13943,23	off=285:20034,133;13898,95;13943,21	ranged=2:
C	Rogue/Combat	head=100,84,76,75s5,56s3	neck=100,81,64,64,62,54	shoulder=100,94s3,83s5,75,72	back=100,78,62,54,45	chest=100s5,77s3,75s2,73,68	wrist=100,89,82s5,76s3,74	hands=100s2,71s3,62s2,62s2,60s5	waist=100,51s3,48s5,47s2,59s	legs=100s2,75s3,72,70s3,64s5	feet=100s3,80s5,65,56,48	finger=100,85,78,64,55,50	main=100s2,93,92,92,78	off=100s2,99,97,96,94	ranged=100,97,65,65,65
N	Rogue/Subtlety	42	42	1	head=2:	neck=1:	shoulder=0:	back=8:	chest=15:	wrist=10:	hands=21:	legs=18:	feet=22:	main=23:	off=18:	ranged=1:
C	Rogue/Subtlety	head=100s5,95,129s2,126,106	neck=100,124,125,108,98	shoulder=100s5,133,129s,113,113s2	back=100,205,170,173,119	chest=100,94s2,74s5,52,55	wrist=100s5,93s2,132,119,89	hands=100s2,64s5,96,75s2,83s,62s	waist=100,48s5,57s,53,61,52s2	legs=100s2,96,101,72,73	feet=100s5,61,124s2,83,85	finger=100,65,64,135,123,95	main=100,93,82,82,82,89s2	off=65,100,77,83,84,79	ranged=100,110,98,70,65,101
N	Priest/Shadow	228	396	0	head=10:	neck=26:1249057,26	shoulder=1:	back=37:13746,24	chest=129:1254770,50;1254767,22;13917,18	wrist=86:13822,21;1220624,11	hands=115:1254770,30;1254767,23;13815,17	legs=68:1254767,33;1254770,24	feet=114:1254767,25;13890,24;1254770,18	main=138:1248805,117;1248757,16	off=3:	ranged=0:
C	Priest/Shadow	head=100,93,87,83,77	neck=100,88,85,57,54,150	shoulder=100,94,92,90,59	back=100,95,81,78,99,65	chest=100,91,86,70,63	wrist=100s2,98s4,95s4,71,42	hands=100,98s2,84,78,74s4	waist=100s2,99s4,96,80s4,67	legs=100,98,97,91s3,74	feet=100,97s2,93,87,54	finger=100,89,89,68,44	main=100,95,79,68,11	off=100,78,66,58,59	ranged=100,96,93,89,64
N	Priest/Discipline	141	280	0	head=0:	neck=8:	shoulder=0:	back=33:13746,19	chest=49:13917,16	wrist=46:20009,10	hands=42:13948,11	legs=17:	feet=51:13890,13	main=35:1248757,26	off=1:	ranged=0:
C	Priest/Discipline	head=100,89s5,79,77,64	neck=100,78,72,46,63,40	shoulder=100,93,83s5,74,76	back=100,79,61,50,0	chest=100,85s5,84s,69,73	wrist=100s2,90,88,85s5,72	hands=100,97s2,81s5,127,72	waist=100s2,100,79s5,105,70	legs=100,90,90s5,73,70	feet=100,95,77s5,96s,83	finger=100,92,80,53,50	main=100,99,91,85,84	off=100,97,96,71,71	ranged=100,89,79,6,57
N	Priest/Holy	383	672	0	head=1:	neck=44:1249058,44	shoulder=3:	back=79:13746,47;13794,13	chest=170:13917,56;13941,25;13663,23	wrist=154:20009,32;13822,31;13945,17	hands=115:13815,32;1254767,25;13948,21	legs=58:1254767,28;1254770,11	feet=171:13890,42;20024,25;1328948,20	main=169:1248757,154;1248805,10	off=13:1219579,13	ranged=0:
C	Priest/Holy	head=100,91s6,79,77,64	neck=100,88,78,72,56,46	shoulder=100,93,87s6,74,72	back=100,79,61,50,40,38	chest=100,88s6,73,62,59	wrist=100s2,90s6,90,88,81	hands=100,97s2,84s6,72,69	waist=100,86,82s2,81,68s6	legs=100,92s6,90,73,67	feet=100,96,95,81s6,68	finger=100,92,80,67,53	main=100,99,91,85,84	off=100,97,96,71,71	ranged=100,89,79,0,0
N	Shaman/Enhancement	611	1000	0	head=24:22840,18	neck=52:1249019,51	shoulder=1:	back=69:1219587,24;13882,23;13419,11	chest=239:13941,43;19057,64;10344,23	wrist=153:13939,86;13661,24	hands=254:19057,41;13887,39;13948,34	legs=192:19057,58;1254772,30;10344,22	feet=248:19057,56;1254768,24;9783,23	main=256:20034,122;1248805,58;13937,30	off=0:	ranged=0:
C	Shaman/Enhancement	head=100,92,91,67,54s4	neck=100,83,83,79,66,18	shoulder=100,90,68s2,66,60s4	back=100,64,57,56,49	chest=100,98,83,72s3,54s4	wrist=100,91,85s2,85,55s4	hands=100s3,98,93s2,67,60s4	waist=100s2,100,91s3,66,60s4	legs=100s3,96,89,59,40s4	feet=100s3,68,64,59,32s4	finger=100,88,86,78,65,19	main=100,88,87,84,80	off=100,86,98,80,79
N	Shaman/Elemental	106	183	0	head=2:	neck=6:	shoulder=0:	back=10:	chest=46:1254767,16;1254770,10	wrist=21:	hands=47:1254767,14	legs=38:1254767,12	feet=46:1254767,18	main=43:1248805,40	off=9:	ranged=0:
C	Shaman/Elemental	head=100,95,89,89s,89s6	neck=100,59,55,34,30,25	shoulder=100,92,78s6,120,107	back=100,94,75,103,93,25	chest=100s6,90,68,77s,65	wrist=100s6,90s2,90,110,32	hands=100s2,81s6,72,110s,118	waist=100,69s2,55s6,83,57	legs=100,86,79,76,75	feet=100s6,88,133s,124,79	finger=100,98,94,67,40	main=100,81,76,10,57	off=100,84,50,57,53
N	Shaman/Restoration	372	639	0	head=8:	neck=22:1249058,22	shoulder=0:	back=40:13746,13	chest=107:13917,28;1254767,15;19057,15	wrist=70:13822,16	hands=87:13948,17;1254767,17;19057,14	legs=80:1254767,20;19057,19;1254750,16	feet=111:1254767,22;9783,17;19057,15	main=72:1248757,53;1248805,13	off=32:13905,13	ranged=0:
C	Shaman/Restoration	head=100,89,89,75,75s5	neck=100,86,74,48,36,71	shoulder=100,88s2,81,76,48s5	back=100,80,60,54,47	chest=100,88s5,86,76,60	wrist=100,84s3,79,61,46s5	hands=100,98s3,96,95,74	waist=100,100,84s3,69,43s5	legs=100,88,74s4,74,69	feet=100,94,88,84,52s5	finger=100,83,59,55,53	main=100,100,90,84,82	off=100,94,83,80,75
N	Mage/Arcane	149	219	0	head=0:	neck=9:	shoulder=0:	back=27:13746,17	chest=69:13917,24;1254767,17	wrist=55:13945,12;13822,23	hands=52:1254767,19	legs=32:1254767,23	feet=67:13890,20;1254767,12	main=86:1248805,82	off=1:	ranged=0:
C	Mage/Arcane	head=100,90,87,87s6,101s4	neck=100,88,86,54,36,89	shoulder=100,99,89s6,77s3,63	back=100,93,86,84,70,85	chest=100,90,86s6,82,59	wrist=100s4,82s3,76s6,51s,101	hands=100s3,98,90s6,126s,106	waist=100,74,73s3,68s6,58	legs=100,98s3,97,96s4,81s6	feet=100s3,72,71s6,70,47	finger=100,94,92,75,48	main=100,94,81,65,67	off=100,82,78,65,56	ranged=100,96,61,114,77
N	Mage/Fire	214	321	0	head=3:	neck=23:1249057,23	shoulder=1:	back=36:13746,24	chest=112:13917,44;13663,15;1254767,14	wrist=87:13822,29;1220624,19;20008,12	hands=90:1254767,23;13948,22;13815,18	legs=49:1254767,28	feet=104:13890,28;1254767,18;20020,11	main=153:1248805,150	off=1:	ranged=0:
C	Mage/Fire	head=100,89,80s7,97s6,86s	neck=100,87,83,52,37,39	shoulder=100,98,85s7,75s3,61	back=100,91,89,71,94,23	chest=100,89,82,81s7,61	wrist=100,81s3,70s7,96s6,69s	hands=100s3,100,94,88s7,68	waist=100,75,74s3,65s7,59	legs=100,96s3,96,94s6,78s7	feet=100s3,72,69s7,69,45	finger=100,94,93,69,44	main=100,78,68,59,59	off=100,80,76,61,57	ranged=100,100,93,60,12
N	Mage/Frost	492	768	0	head=10:	neck=43:1249057,43	shoulder=2:	back=90:13746,53;13794,14	chest=232:13917,67;1254767,39;13663,28	wrist=175:13822,68;1220624,30;13945,13	hands=191:13948,54;1254767,52;1254770,19	legs=132:1254767,65;1254750,23;1254770,20	feet=236:13890,76;1254767,38;1328948,29	main=355:1248805,348	off=8:	ranged=0:
C	Mage/Frost	head=100,98s4,89,88,80s5	neck=100,98,84,73,70,44,44	shoulder=100,90,88,76s5,54	back=100,94,86,84,84,67	chest=100,86,82,81s5,61	wrist=100,98s4,71s2,70s5,65	hands=100,94,88,88s2,83s5	waist=100,75,68s2,65s5,59	legs=100,96,95s4,90,78s5	feet=100,96s5,95,95,62	finger=100,94,93,69,44	main=100,94,82,71,66	off=100,82,80,76,44	ranged=100,84,84,51,10
N	Warlock/Affliction	253	502	0	head=13:22844,13	neck=25:1249057,25	shoulder=2:	back=39:13746,21	chest=154:1254770,59;1254767,34;13858,13	wrist=88:13822,26;13945,15;1220624,14	hands=136:1254770,52;1254767,35;13948,18	legs=90:1254767,49;1254770,24	feet=140:13890,35;1254767,29;1328948,23	main=138:1248805,132	off=2:	ranged=0:
C	Warlock/Affliction	head=100,97s4,91,89,78	neck=100,74,62,57,49,40	shoulder=100,89s4,85,83,82	back=100,95,89,83,81,51	chest=100,79,73,66,55	wrist=100s4,99,88s2,65,42	hands=100,83,75,57s4,56	waist=100s4,97,77,73,40	legs=100,99,96s4,96,72	feet=100,93s4,87,79,53	finger=100,96,92,80,36	main=100,83,77,63,57	off=100,84,76,68,59	ranged=100,97,88,62,56
N	Warlock/Demonology	139	276	0	head=7:	neck=13:1249057,13	shoulder=0:	back=23:13746,10	chest=77:1254770,26;1254767,16;13858,11	wrist=43:13945,11	hands=57:1254767,16;13948,13;1254750,10	legs=44:1254767,17;1254750,10	feet=69:13890,23;1328948,10	main=88:1248805,86	off=2:	ranged=0:
C	Warlock/Demonology	head=100,99s4,93,87,75	neck=100,82,71,172,132,62	shoulder=100s4,94,90,49,113	back=100,89,84,92,60,62	chest=100,74,67,56,81	wrist=100s4,97,90s2,62,70s	hands=100s2,98,97,78s4,72	waist=100s2,99s4,97,77,72	legs=100,99,96s4,95,81	feet=100,93s4,85,77,53	finger=100,98,86,79,34	main=100,77,62,59,56	off=100,78,68,67,59	ranged=100,85,54,93,95
N	Warlock/Destruction	48	94	0	head=0:	neck=5:	shoulder=0:	back=6:	chest=25:	wrist=20:	hands=22:	legs=16:1254767,11	feet=25:13890,10	main=28:1248805,28	off=0:	ranged=0:
C	Warlock/Destruction	head=100,89,119s,97s4,81s	neck=100,86,174,129,61,47	shoulder=100,118,105s4,98,87	back=100,97,114,106,61,97	chest=100,83,120,111,107	wrist=100s4,88s2,99,70s,89s4	hands=100s4,173s,154,131,130	waist=100s4,77,98,97,86	legs=100,96,96s4,81,78	feet=100,115,113s,104,103s4	finger=100,94,86,75,78	main=100,91,74,64,63	off=100,69,60,60,118	ranged=100,110,114,111,71
N	Druid/Feral	205	419	0	head=5:	neck=20:1249059,14	shoulder=0:	back=37:1219587,12;13882,11	chest=122:19057,64;13941,14;1254772,10	wrist=65:13939,21	hands=108:20012,16;13815,19;19057,42	legs=109:19057,55;1254772,23;1254768,12	feet=103:13935,15;19057,46	main=79:13937,23;20034,21	off=0:	ranged=0:
C	Druid/Feral	head=100,88,87,72,62	neck=100,78,68,59,59,57	shoulder=100,100,95s5,94,85	back=100,83,80,79,65	chest=100,71,66,59,52	wrist=100s3,98,89s5,87s3,83	hands=100s2,83,80s3,80s5,67s3	waist=100,82s3,72s5,68s3,36	legs=100,97s2,80s3,53,51	feet=100s5,95,86,64,60	finger=100,72,61,57,43,21	main=100,99,97,82,52	off=100,32,29,28,22
N	Druid/Guardian	266	430	0	head=12:	neck=18:	shoulder=7:	back=61:20015,13;13746,30	chest=198:19057,120;13858,13;13941,20	wrist=101:20011,29;13945,19;13939,19	hands=175:19057,102;20012,13;13815,20	legs=182:19057,126;1254772,16;10344,14	feet=176:19057,105;10344,11	main=113:20034,40;13937,29;1248760,16	off=0:	ranged=0:
C	Druid/Guardian	head=100,90,82,82,82	neck=100,93,92,90,81,77	shoulder=100s3,77,75,70,69	back=100,99,86,79,78	chest=100,95,82,77,67	wrist=100s3,85,85,84,78s5	hands=100s3,81,71s5,66s2,22	waist=100s3,98,82,76s5,73	legs=100s3,88,75,74,66s2	feet=100s3,89,75s5,71,70	finger=100,95,95,87,78,53	main=100,83,64,62,58	off=100,68,54,43,25
N	Druid/Balance	147	243	0	head=5:	neck=9:	shoulder=0:	back=6:	chest=65:1254767,28;1254770,15	wrist=21:	hands=65:1254767,32;1254770,14	legs=66:1254767,32;1254770,19	feet=66:1254767,27;1254770,11	main=83:1248805,82	off=0:	ranged=0:
C	Druid/Balance	head=100,96,91,58,89s	neck=100,98,72,72,123,42,30	shoulder=100s2,85s3,75s3,64,48	back=100,94,107,103,25,33	chest=100s2,64,62,55,82	wrist=100s3,69s3,25,72,63	hands=100s3,81,73,60s3,68	waist=100,97s3,94s3,102,52	legs=100,86,82,79,76	feet=100s3,71,70,51,42	finger=100,93,90,71,44	main=100,96,81,76,74	off=100,85,60,57,43
N	Druid/Restoration	403	711	0	head=11:	neck=34:1249058,34	shoulder=0:	back=35:13746,15	chest=154:1254767,38;13917,19;19057,19	wrist=81:23802,13;20009,20;13822,10	hands=125:1254767,37;1254770,20;1254750,17	legs=106:1254767,36;1254750,22;19057,21	feet=134:1254767,33;19057,17;1254750,15	main=129:1248757,92;1248805,29	off=8:	ranged=0:
C	Druid/Restoration	head=100,62,50s4,49,46	neck=100,78,73,56,46,36	shoulder=100s3,94s4,92s2,91,83	back=100,75,62,50,47	chest=100,92,85s2,67s4,51	wrist=100s3,90,78,77,60s4	hands=100s3,93,86,80s3,68s4	waist=100s3,95,89,76s3,73s4	legs=100,99s3,92s3,80s4,71	feet=100s3,91,84,80,66s4	finger=100,92,83,67,53	main=100,92,91,83,77	off=100,97,96,71,71
P3975	32		瞄准镜（+2 伤害）	普通瞄准镜			4406	engineering	1
P7779	247	t	敏捷 +3	附魔护腕 - 初级敏捷		273470			2
P9781	463		秘银盾刺（16-20）	秘银盾刺			7967	blacksmithing	3
P9783	464	f	秘银马刺	秘银马刺			7969	blacksmithing	3
P10344	8487		耐力 +4，护甲 +32	厚重护甲片			8173	leatherworking	4
P12459	663		瞄准镜（+5 伤害）	致命瞄准镜			10546	engineering	1
P12460	664		瞄准镜（+7 伤害）	狙击瞄准镜			10548	engineering	1
P13419	247		敏捷 +3	附魔披风 - 初级敏捷	11039	273482			5	1440,35.1,52.1,A
P13661	856	t	力量 +5	附魔护腕 - 力量		273510			2
P13663	857	t	智力 +6	附魔胸甲 - 强效智力		273511			2
P13746	884	t	护甲 +60	附魔披风 - 强效防御		273518			2
P13794	903	t	所有抗性 +3	附魔披风 - 抗性		273519			2
P13815	1887	t	敏捷 +7	附魔手套 - 敏捷		273520			2
P13822	905	t	智力 +5	附魔护腕 - 智力		273522			2
P13858	908	t	耐力 +8	附魔胸甲 - 超强耐力		273526			2
P13882	849		敏捷 +3	附魔披风 - 次级敏捷	11206	273528			6
P13887	927	t	力量 +7	附魔手套 - 力量		273529			2
P13890	911	ft	移动速度略微提升	附魔靴子 - 初级速度		273530			2
P13898	803		灼热武器	附魔武器 - 烈焰	11207	273531			7
P13905	907	t	精神 +7	附魔盾牌 - 强效精神		273532			2
P13917	913	t	智力 +8	附魔胸甲 - 超强智力		273534			2
P13935	904	t	敏捷 +5	附魔靴子 - 敏捷		273537			2
P13937	963	t	武器伤害 +7	附魔双手武器 - 强效冲击		273538			2
P13939	927	t	力量 +7	附魔护腕 - 强效力量		273539			2
P13941	928	t	所有属性 +3	附魔胸甲 - 状态		273540			2
P13943	805	t	武器伤害 +4	附魔武器 - 强效攻击		273541			2
P13945	929		耐力 +7	附魔护腕 - 强效耐力	11225	273542			8
P13948	931	t	急速 +1%	附魔手套 - 初级加速		273544			2
P15402	1508		敏捷 +8	次级奥术融合			11647		9	1428,65.0,23.6,AH
G15402	b	任务「贪婪圣典」· 玛瑟迪斯·火芒（燃烧平原）	Quest "Libram of Voracity" · Mathredis Firestar (Burning Steppes)	材料：贪婪圣典 1、黑钻石 1、鞭根块茎 4、精神水晶 4，外加 30 金；不用学任何专业	Mats: Libram of Voracity, Black Diamond, 4 Whipper Root Tuber, 4 Crystal Force, plus 30 gold; no profession needed	贪婪圣典（黑石深渊 / 西瘟疫之地 / 费伍德等地怪物掉）、黑钻石（黑石深渊的怪掉）都不绑定，拍卖行能买	The libram (drops in BRD, Western Plaguelands, Felwood...) and the Black Diamond (BRD mobs) are not bound, buy them on the AH	精神水晶（拾取绑定）先做前置：安戈洛马绍尔营地科琳 (41.8, 2.5) 交「能量水晶」四色各 7 块，再看北 / 东 / 西三座水晶塔，回她交「分析水晶塔」	Crystal Force (BoP) prereqs: J.D. Collie at Marshal's Refuge, Un'Goro (41.8, 2.5): "Crystals of Power" (7 of each color), visit the N / E / W pylons, then "Making Sense of It"	东部水晶塔 (77.3, 50.0) 交 10 绿 + 10 蓝能量水晶（安戈洛地上捡 / 怪掉），一次得 6 个精神水晶，够用	At the Eastern Crystal Pylon (77.3, 50.0) turn in 10 green + 10 blue Power Crystals (ground pickups / mob drops in Un'Goro): 6 Crystal Force, enough	鞭根块茎（拾取绑定）在费伍德翡翠圣地：联盟找阿拉珊蒂丝·银空 (54.2, 86.8)、部落找梅贝丝·河风 (46.8, 83.0)，先交「净化费伍德」15 颗血琥珀（北边铁木山洞约 57, 19 的曲木元素掉）	Whipper Root Tuber (BoP), Emerald Sanctuary, Felwood: Arathandris Silversky (54.2, 86.8, Alliance) / Maybess Riverbreeze (46.8, 83.0, Horde); first "Cleansing Felwood": 15 Blood Amber (Warpwood elementals, Irontree Cavern ~57, 19)	再跟她对话要塞纳里奥信标，带着它杀费伍德被腐化的怪掉被污染的灵魂碎片，6 个交「狩猎换药膏」换 2 瓶塞纳里奥植物药膏（可重复）	Then ask her for a Cenarion Beacon; with it, tainted Felwood mobs drop Corrupted Soul Shards: 6 shards = 2 Cenarion Plant Salve ("Salve via Hunting", repeatable)	被腐化的鞭根草（费伍德 40.2,85.2 / 34.1,60.3 / 43.0,46.9 / 40.7,19.2 / 50.6,18.2 / 49.4,12.2）：交 3 瓶药膏净化，再点它采块茎，一次随机几个，不够换下一株	Corrupted Whipper Root (Felwood 40.2,85.2 / 34.1,60.3 / 43.0,46.9 / 40.7,19.2 / 50.6,18.2 / 49.4,12.2): hand in 3 salves to cleanse it, then click it for a random handful of tubers; repeat at the next root	到燃烧平原找玛瑟迪斯·火芒 (65.0, 23.6) 交任务，奖励 5 选 1（力量 / 敏捷 / 耐力 / 智力 / 精神 +8），这里推荐敏捷；右键附到头部或腿部	Turn in to Mathredis Firestar in Burning Steppes (65.0, 23.6); pick 1 of 5 (+8 Str / Agi / Sta / Int / Spi), Agility here; use it on your head or legs
J15402	i:11737,11754	i:11737,11754	m:1449,41.8,2.5	m:1449,77.3,50.0	m:1448,54.2,86.8,A;1448,46.8,83.0,H	m:1448,54.2,86.8,A;1448,46.8,83.0,H	m:1448,40.2,85.2;1448,34.1,60.3;1448,43.0,46.9;1448,40.7,19.2;1448,50.6,18.2;1448,49.4,12.2	m:1428,65.0,23.6
K15402	30	11737,1,1;11754,1,1;11951,4,0;11563,4,0
P16623	1704		瑟银盾刺（20-30）	瑟银盾刺			12645	blacksmithing	3
P19057	8490		耐力 +5，护甲 +40	毛皮护甲片			15564	leatherworking	4
P20008	1883		智力 +7	附魔护腕 - 强效智力	16214	273545			10
P20009	1884		精神 +9	附魔护腕 - 超强精神	16218	273546			8
P20010	1885		力量 +9	附魔护腕 - 超强力量	16246	273547			11
P20011	1886		耐力 +9	附魔护腕 - 超强耐力	16251	273548			8
P20012	8206		敏捷 +10	附魔手套 - 强效敏捷	16219	273549			12
P20013	8207		力量 +10	附魔手套 - 强效力量	16244	273550			13
P20015	1889		护甲 +70	附魔披风 - 超级防御	16224	273552			14	1450,48.2,40.1,AH
P20017	1886		耐力 +9	附魔盾牌 - 强效耐力	16217	273554			15	1457,61.0,17.7,A
P20020	929		耐力 +7	附魔靴子 - 强效耐力	16215	273555			8
P20023	1887		敏捷 +7	附魔靴子 - 强效敏捷	16245	273556			8
P20024	851		精神 +5	附魔靴子 - 精神	16220	273557			8
P20034	1900		十字军	附魔武器 - 十字军	16252	273566			16
P22840	2543		攻击速度 +1%	急速秘药			18329		17
G22840	b	任务「急速圣典」· 博学者莱德罗斯（厄运之槌北 · 图书馆）	Quest "Libram of Rapidity" · Lorekeeper Lydros (Dire Maul North, library)	材料：急速圣典 1、原始黑钻石 1、大块魔光碎片 2、英雄之血 2；不用学任何专业	Mats: Libram of Rapidity, Pristine Black Diamond, 2 Large Brilliant Shard, 2 Blood of Heroes; no profession needed	急速圣典（厄运之槌怪物掉落）、原始黑钻石、大块魔光碎片都能在拍卖行买	The libram (drops in Dire Maul), the diamond and the shards are all on the AH	英雄之血拾取绑定要自己采：东 / 西瘟疫之地地上随机刷新，点开就拿到，可能冒出一只怪	Blood of Heroes is BoP: random ground spawns in Eastern / Western Plaguelands; click to loot, a mob may spawn	进厄运之槌北，到图书馆找博学者莱德罗斯交任务（门用钥匙 / 工程炸弹 / 盗贼开锁，或跟队打进去）	Enter Dire Maul North, turn in to Lorekeeper Lydros in the library (door: key, engineering charge, rogue lockpick, or run the dungeon)	得到急速秘药（拾取绑定），右键附到头部或腿部；另得辛德拉声望 +200	You get the arcanum (BoP): use it on your head or legs; +200 Shen'dralar reputation
J22840	i:18332,18335,14344	i:18332,18335,14344	z:1422	z:1444	z:1444
K22840	0	18332,1,1;18335,1,1;14344,2,1;12938,2,0
P22844	2544		治疗和法术伤害 +8	专注秘药			18330		18
G22844	b	任务「专注圣典」· 博学者莱德罗斯（厄运之槌北 · 图书馆）	Quest "Libram of Focus" · Lorekeeper Lydros (Dire Maul North, library)	材料：专注圣典 1、原始黑钻石 1、大块魔光碎片 4、暗影之皮 2；不用学任何专业	Mats: Libram of Focus, Pristine Black Diamond, 4 Large Brilliant Shard, 2 Skin of Shadow; no profession needed	专注圣典（厄运之槌怪物掉落）、原始黑钻石、大块魔光碎片都能在拍卖行买	The libram (drops in Dire Maul), the diamond and the shards are all on the AH	暗影之皮拾取绑定：通灵学院怪物掉落	Skin of Shadow is BoP: drops from Scholomance mobs	进厄运之槌北，到图书馆找博学者莱德罗斯交任务（同急速秘药）	Turn in to Lorekeeper Lydros in the Dire Maul North library (same as the haste arcanum)	得到专注秘药（拾取绑定），右键附到头部或腿部；另得辛德拉声望 +200	You get the arcanum (BoP): use it on your head or legs; +200 Shen'dralar reputation
J22844	i:18333,18335,14344	i:18333,18335,14344	m:1422,69.7,73.3	z:1444	z:1444
K22844	0	18333,1,1;18335,1,1;14344,4,1;12753,2,0
P23802	2566		治疗法术 +24	附魔护腕 - 治疗能力	19447	273575			19	1420,83.3,68.1,AH
P27837	2646		敏捷 +25	附魔双手武器 - 敏捷	22392	273589			20	1448,65.7,2.8,
P1217203	7656		+9 敏捷	附魔护腕 - 敏捷	235528	273597			21
P1219579	7661		+6 智力，+5 精神	附魔副手 - 智慧	274393	273600			21
P1219587	7667		+5 敏捷	附魔披风 - 敏捷	274399	273604			21
P1220624	7665		+16 法术强度	附魔护腕 - 强效法术能量	274401	273606			21
P1248500	1887		敏捷 +7	附魔护腕 - 强效敏捷	249514	273616			21
P1248510	2618		敏捷 +15	附魔双手武器 - 次级敏捷	249511	273617			21
P1248757	8216		洞察	附魔武器 - 洞察	249479	273627			21
P1248760	8721		恢复	附魔武器 - 恢复	249480	273628			21
P1248805	8217		启示	附魔武器 - 启示	249481	273629			21
P1249019	856		力量 +5	附魔项链 - 力量	249496	273630			21
P1249057	8218		+6 法术强度	附魔项链 - 法术强度	249502	273631			21
P1249058	8219		治疗法术 +11，伤害法术 +4	附魔项链 - 治疗强度	249503	273632			21
P1249059	904		敏捷 +5	附魔项链 - 敏捷	249504	273633			21
P1249060	925		防御 +5	附魔项链 - 偏斜	249505	273634			21
P1254750	8485		法术强度 +4，护甲 +24	秘法重型护甲片			252452	leatherworking	4
P1254767	8489		法术强度 +5，护甲 +32	秘法厚重护甲片			252462	leatherworking	4
P1254768	8488		攻击强度 +8，护甲 +32	力效厚重护甲片			252463	leatherworking	4
P1254770	8492		法术强度 +6，护甲 +40	秘法毛皮护甲片			252487	leatherworking	4
P1254772	8491		攻击强度 +10，护甲 +40	力效毛皮护甲片			252488	leatherworking	4
P1328948	8737	f	移动速度提升	附魔靴子 - 速度	289560	289559			21
R1	craft	制造：工程学	Crafted: Engineering
R2	trainer	附魔训练师	Enchanting trainer
R3	craft	制造：锻造	Crafted: Blacksmithing
R4	craft	制造：制皮	Crafted: Leatherworking
R5	vendor	商人 · 达利亚	Vendor · Dalria
R6	world	野外 · 辛迪加刺客	World · Syndicate Assassin
R7	drop	黑石深渊 · 控火师罗格雷恩	Blackrock Depths · Pyromancer Loregrain
R8	world	世界掉落	World drop
R9	quest	任务：贪婪圣典 · 玛瑟迪斯·火芒（燃烧平原）	Quest: Libram of Voracity · Mathredis Firestar (Burning Steppes)
R10	world	野外 · 邪枝暗影法师	World · Vilebranch Shadowcaster
R11	world	野外 · 逆风术士	World · Deadwind Warlock
R12	world	野外 · 雷加斯潜行者	World · Legashi Rogue
R13	drop	黑石塔下层 · 小怪	Lower Blackrock Spire · Trash mobs
R14	vendor	商人 · 罗莱尔·冬歌	Vendor · Lorelae Wintersong
R15	vendor	商人 · 迈斯林迪尔	Vendor · Mythrin'dir
R16	world	野外 · 血色缚法者	World · Scarlet Spellbinder
R17	quest	任务：急速圣典 · 博学者莱德罗斯（厄运之槌）	Quest: Libram of Rapidity · Lorekeeper Lydros (Dire Maul)
R18	quest	任务：专注圣典 · 博学者莱德罗斯（厄运之槌）	Quest: Libram of Focus · Lorekeeper Lydros (Dire Maul)
R19	rep	声望：银色黎明 崇敬 · 银色黎明军需官哈萨娜（提瑞斯法林地）等 3 人	Reputation: Argent Dawn - Revered · Argent Quartermaster Hasana (Tirisfal Glades) +2
R20	rep	声望：木喉要塞 友善 · 梅罗什（费伍德森林）	Reputation: Timbermaw Hold - Friendly · Meilosh (Felwood)
R21	world	配方来源待补（无限新配方）	Recipe source TBD (Forever new)
]==],
}
