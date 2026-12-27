-- 自动生成：scripts/gi_forever_bis_wcl.py，⛔别手改
-- 无限 60 级 BiS 附魔（11-25 用户「60 的 BIS 界面换成正式服的那种，有附魔各种的，展示」）：WCL 60 级地下城日志里每专精每格 ≥1 人在用的前 3 个附魔（只统计装等 ≥55 的角色）。
-- 名字 / 效果 / 怎么获得全部来自《无限》客户端 DB2（SpellItemEnchantment / SpellEffect / SpellName / ItemEffect），⛔ 不用 WCL 给的附魔名（那是正式服名字表）。
-- 插件 GearInsight_Forever_Bis/BisPage.lua 第一次看某专精才按行拆；网站 / 小程序读 gear_<职业>.json 的 ench60 / enchDict（同一次生成）。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.EnchantData = { minN = 1, minPct = 0, top = 3, hiIlvl = 55, hiMin = 30, chars = 560, charsAll = 560, reports = 2800, from = "2026-12-16", to = "2026-12-27",
  d = [==[

N	Warrior/Arms	20	20	0	head=20:22840,16;15397,4	neck=20:1249019,17;1249059,3	shoulder=5:22597,4	back=20:1219587,19	chest=20:20025,13;13941,6	wrist=20:20010,17;13939,3	hands=20:20013,16	legs=19:22840,15;1254772,2	feet=20:1328948,14;20023,5	main=20:20034,20	off=0:	ranged=1:
C	Warrior/Arms	head=100,87,s	neck=74,100,87,85s2,83	shoulder=100s2,87,s,61,81s3	back=78,95s2,51,100,81	chest=74,100,73s,55	wrist=76,68,96,100,66s3	hands=70s2,67s3,s,100	waist=80,100,80,77s2,66s3	legs=79s2,75s3,s,100,77	feet=100s3,s,81s2,49,72s	finger=100,73,59,83,71	main=74,98,100,79	ranged=51,63,100,58,65
N	Warrior/Fury	20	20	0	head=20:22840,19	neck=19:1249019,19	shoulder=4:22597,2	back=20:1219587,19	chest=20:20025,11;13941,9	wrist=20:20010,17;13939,3	hands=20:20013,18	legs=20:22840,16;15397,3	feet=19:1328948,11;20023,7	main=20:20034,20	off=20:20034,20	ranged=2:
C	Warrior/Fury	head=100	neck=69,96,100,83	shoulder=s,88s2,100,95,76	back=78,100	chest=100,74,s	wrist=77,98,100	hands=70s2,67s2,100,65,	waist=80,97,100,80,68	legs=79s2,100,s,75s2,58	feet=81s2,,s,100s2,70	finger=95,69,78,57,100,50	main=98,90,100,98,79	off=91,61,98,100,96,81	ranged=54,67,59,100,62
N	Warrior/Protection	20	20	0	head=20:15397,8;22840,7;15389,5	neck=19:1249059,5;1249019,14	shoulder=12:22597,10;22599,2	back=20:1219587,19	chest=20:20025,8;1306907,5;20026,4	wrist=20:20011,7;1217203,2;20010,11	hands=20:20013,10;1248640,4;1306907,4	legs=18:1306907,7;15397,6;15389,4	feet=20:20023,7;1328948,7;1306907,4	main=20:20034,20	off=19:16623,17;20017,2	ranged=1:
C	Warrior/Protection	head=84,s,s,100s5	neck=98,84,96,100,100	shoulder=s,s,95s5,100s5,70	back=63,87,100,76,70	chest=s,89s5,93,100s2,77s	wrist=64,100,95s5,82,73	hands=s,81s5,100s5,78,64	waist=86,82,62,100,90s5	legs=72,100s5,s,,88s5	feet=80s5,75,s,100s2,75s2,46	finger=100,95,83,98,68	main=71,76,100,90,89	off=34,94,100,34	ranged=43,51,45,71,100
N	Paladin/Retribution	20	20	0	head=19:22840,18	neck=19:1249057,15;1249019,4	shoulder=6:22593,2;22597,2;22596,2	back=19:1219587,18	chest=20:20025,9;13941,9	wrist=20:1220624,18;20010,2	hands=19:13948,11;20013,5;1248640,2	legs=20:22840,18	feet=20:20023,11;1254770,6;13935,2	main=20:20034,20	off=0:	ranged=0:
C	Paladin/Retribution	head=100,80s6,75,71	neck=77,66,100,88,71	shoulder=26s6,100,34,s	back=50,100,79	chest=76s6,100,53,s	wrist=67s6,100,72	hands=85s6,100,59,s	waist=84s6,73,100,80	legs=64,100,44,72s6,61	feet=100s6,94s,s,78s,65	finger=100,51,74,55,54	main=100,76,99,92,43
N	Paladin/Protection	20	20	0	head=20:15389,11;15400,2;22844,6	neck=20:1249057,14;1249060,6	shoulder=15:22597,9;22599,4;22593,2	back=16:20015,2;1219587,6;20014,5	chest=20:1306907,11;20026,4;1254770,4	wrist=20:1220624,10;1248665,7;20011,3	hands=20:1306907,9;1213622,8	legs=20:1306907,12;15389,4;1254770,2	feet=20:1306907,14;1254770,3	main=20:20034,15;22749,2	off=20:16623,14;20017,5	ranged=0:
C	Paladin/Protection	head=s,100s5,82,95,94	neck=84,81,98,80,100	shoulder=78s5,s,92s5,100,95	back=58,100,67,64,7	chest=100s5,s,85s3,87s2,s	wrist=72s5,65s5,100,75,63	hands=82s5,100s3,67s5,s,98s4,73s3	waist=73s5,81s5,100,73s3,54	legs=89s5,100,73s2,71s3,51	feet=85s5,s,100s3,98s4,69s3	finger=56,55,100,54,52	main=98,99,100,87,82	off=98,81,79,100,62
N	Paladin/Holy	20	20	0	head=14:22844,10;15404,4	neck=20:1249058,20	shoulder=6:22597,2;22599,2	back=13:20014,13	chest=20:20028,8;13917,11	wrist=19:23802,16;1248661,2	hands=20:1254770,15;1254767,3;13948,2	legs=19:22844,5;1254767,5;1254770,5	feet=20:1254770,11;1254767,5;20024,3	main=20:1248805,15;1248757,4	off=16:1220623,13;1219579,2	ranged=0:
C	Paladin/Holy	head=65s5,57,100,78,57	neck=38,100,99,74,73	shoulder=100,79,76s5,76,74s2	back=100,78,65,63,17	chest=75s5,52,100,58	wrist=40,33s5,36,100,42	hands=95s5,83s2,94s,83s2,100,94s	waist=62s5,61,47,100,94	legs=100,64s5,60,54,	feet=100s5,s,86,80,58s	finger=100,94,83,28,32	main=69,86,73,100	off=55,100,69
N	Hunter/BeastMastery	20	20	0	head=19:15402,15;22840,4	neck=19:1249059,19	shoulder=5:22597,5	back=20:1219587,19	chest=20:20025,12;13941,8	wrist=20:1217203,20	hands=20:20012,20	legs=20:15402,11;22840,4;1254772,4	feet=19:20023,12;1328948,5	main=20:27837,19	off=0:	ranged=20:1307050,16;12460,4
C	Hunter/BeastMastery	head=100,s	neck=100,67,77,79s2,65	shoulder=s,100,84s2,64,62s	back=63,100,54,91s2	chest=100	wrist=94s,100,99,71	hands=88s2,s,59s,100,84s,69	waist=92,88,100,83,76s	legs=100s2,94,,88,76s2	feet=s,90,90s,100s2,74s2	finger=91,80,47,100,56	main=71,100,85,19	ranged=100,95,97,78,77
N	Hunter/Marksmanship	20	20	0	head=20:15402,18;22840,2	neck=20:1249059,20	shoulder=5:22597,4	back=20:1219587,18	chest=20:20025,15;13941,4	wrist=20:1217203,20	hands=20:20012,20	legs=19:15402,18	feet=20:20023,11;1328948,8	main=20:27837,18	off=1:	ranged=20:1307050,18;12460,2
C	Hunter/Marksmanship	head=76,100	neck=68,100,63,90,75	shoulder=s,64,100,84s2,57	back=63,100,75,41,38	chest=100	wrist=56s,100,42,59,49s	hands=89s2,80,100,82s2,65	waist=75,100,71,69	legs=77s2,100,,68,65s	feet=80,s,100,89s2,67	finger=85,100,50,80,62	main=71,100,86,36,19	off=100	ranged=100,95,97,80,77
N	Hunter/Survival	20	20	0	head=20:15402,11;22840,9	neck=20:1249059,20	shoulder=6:22593,3;22597,2	back=20:1219587,20	chest=20:20025,17;13941,3	wrist=20:1217203,19	hands=20:20012,14;13948,6	legs=20:15402,11;22840,8	feet=20:1328948,15;20023,4	main=20:27837,10;20034,6;13898,4	off=10:23800,9	ranged=19:1307050,11;12460,8
C	Hunter/Survival	head=100,s	neck=64,100	shoulder=s,100,86s2,65,86s2	back=80,92,100	chest=91,100,82s,s	wrist=88,85s,100,77	hands=98s2,s,100s2,100s2,74	waist=93,58,100,86,81	legs=95s2,100,94,92,88	feet=s,100,80,92s2,92s2	finger=100,91,62,65,54	main=100,28,23,41,36s	off=59,100s,40	ranged=81,76,100,77,76
N	Rogue/Assassination	20	20	0	head=20:15402,11;22840,9	neck=19:1249059,19	shoulder=4:22597,3	back=19:1219587,19	chest=20:20025,11;13941,7;1254772,2	wrist=20:1217203,18	hands=20:20012,20	legs=19:22840,9;15402,7;1254772,3	feet=20:1328948,15;20023,2	main=20:20034,20	off=20:20034,19	ranged=2:
C	Rogue/Assassination	head=100s4,s	neck=67,100,80,98	shoulder=50s3,100s4,s,	back=78,100,61,94s,77	chest=93s4,100,s,40s3	wrist=69s4,100	hands=63s3,69s4,100s2,s,	waist=100,51s4	legs=46s3,73s4,100s2,s,	feet=100s4,s	finger=70,83,47,100	main=84,78,100,99,83	off=72,79,80,100,78	ranged=64,66,50,100,42
N	Rogue/Combat	20	20	0	head=17:15402,11;22840,5	neck=17:1249059,17	shoulder=3:22596,2	back=20:1219587,14;13882,5	chest=18:20025,8;13941,6;1254768,2	wrist=20:1217203,16;1248500,3	hands=20:20012,18	legs=20:15402,10;22840,4;1254768,3	feet=20:1328948,11;20023,6	main=20:20034,20	off=20:20034,19	ranged=2:12460,2
C	Rogue/Combat	head=72s5,s,100,62	neck=66,100,82,74s2,84	shoulder=100s5,s	back=78,61,100,92s2,48	chest=88s5,93,100,s	wrist=76s5,100	hands=97s2,69s5,s,100	waist=100,51s5	legs=100s2,75s5,s	feet=100s5,82,99,s	finger=91,79,100,51,61	main=82s2,97,100,93,93	off=79s2,100,79,77,61	ranged=97,74,100,97,65
N	Rogue/Subtlety	20	20	0	head=20:15402,19	neck=18:1249059,18	shoulder=8:22597,3;22596,2	back=20:1219587,20	chest=20:20025,14;13941,4;1254772,2	wrist=20:1217203,20	hands=20:20012,20	legs=20:15402,17;22840,2	feet=20:1328948,16;20023,4	main=20:20034,20	off=20:20034,17;23800,3	ranged=2:12460,2
C	Rogue/Subtlety	head=80s5,s,100	neck=58,89,72,100,72	shoulder=100s5,s,	back=75,62,100,83	chest=93,87s5,s,100	wrist=45s5,57,100,77,64	hands=100s2,75s5,s	waist=100,52s5	legs=100s2,79s5,s,93,	feet=100s5,s,83	finger=88,80,100,75,49	main=92,100,99,96,96	off=81,74,63,100,80	ranged=51,100,65,66,64
N	Priest/Shadow	20	20	0	head=20:22844,20	neck=20:1249057,20	shoulder=5:22596,3	back=12:20014,6;13522,5	chest=20:1254770,20	wrist=20:1220624,20	hands=20:1254770,20	legs=20:22844,12;1254770,8	feet=20:1328948,12;1254770,8	main=20:1219580,19	off=0:	ranged=0:
C	Priest/Shadow	head=69,s,100,78,75	neck=49,100,67	shoulder=100s2,96,99,97,s	back=94,100	chest=87,97,61,100,90	wrist=31,100,88,0,0	hands=85,100,71,30	waist=100,87,67,0,40	legs=100,72,0,0,0	feet=92s2,100,66,75,62	finger=100,76,50,79,17	main=70,67,100,92,90	off=100	ranged=95,98,100,83
N	Priest/Discipline	20	20	0	head=8:22844,3;15406,3	neck=20:1249058,20	shoulder=5:22597,2	back=14:20014,9;13794,2	chest=19:20028,4;13917,8;13941,2	wrist=19:23802,12;13822,2;1220624,2	hands=18:13948,8;1254770,7;1254767,3	legs=15:1254770,7;1254767,4;15406,2	feet=20:1328948,14;20024,2;13890,2	main=20:1248757,16;1248636,3	off=13:1219579,13	ranged=0:
C	Priest/Discipline	head=100s7,92,81s5,s,0	neck=100,88,78,72,36	shoulder=100s7,82,74s5,89,83s2	back=100,79	chest=68s7,100,62,82,49	wrist=97s7,71s5,86,75,100	hands=85s7,100,79,64s5,96	waist=68,100,77s7,89,0	legs=67s7,66,59s5,60,100	feet=100s7,65s5,84,70,0	finger=87,85,80,100,	main=70,100,85,65,65	off=72,100,70,69	ranged=65,69,100,69,45
N	Priest/Holy	20	20	0	head=16:22844,15	neck=20:1249058,20	shoulder=9:22597,6;22596,2	back=16:20014,16	chest=20:1254770,10;20025,4;13941,2	wrist=20:23802,17;20009,2	hands=20:1254770,15;13948,3;1254767,2	legs=20:1254770,8;22844,7;1254767,4	feet=20:1328948,13;1254770,4;20024,2	main=20:1248757,15;1248636,3;22750,2	off=17:1219579,17	ranged=0:
C	Priest/Holy	head=90s5,s,86,100,78	neck=100,88	shoulder=86s5,76s2,76,s,100,98s2	back=96,76,100	chest=65s5,100,62,82	wrist=100s5,83,81	hands=80s5,100,79,s	waist=54,100,58s5,79,66	legs=64s5,100,s,60,55s	feet=79s5,83,65s2,100,75s2,67	finger=87,84,80,100,73	main=70,93,100,85,65	off=72,100,70,94	ranged=100,68,68,63,47
N	Shaman/Enhancement	20	20	0	head=20:22840,19	neck=20:1249019,19	shoulder=6:22597,5	back=20:1219587,18	chest=20:20025,11;13941,6;20028,3	wrist=20:1220624,9;20010,8;13939,2	hands=20:13948,17;20013,2	legs=20:22840,18	feet=20:1328948,16;20023,3	main=20:20034,11;1219580,9	off=0:	ranged=0:
C	Shaman/Enhancement	head=100s6,s,84	neck=62,77,100,88,96	shoulder=70s6,s,80s6,100,90	back=45,100,79	chest=85s6,97,s,100,72	wrist=72s6,100,81,72	hands=66s6,56s6,s,100,69	waist=82s6,83,100,92,72	legs=86,54,s,100	feet=s,100s,77s6,78	finger=46,100,68,48,50	main=98,98,91,100,43
N	Shaman/Elemental	20	20	0	head=19:22844,18	neck=20:1249057,20	shoulder=3:22597,2	back=10:20014,6;13746,2	chest=20:1254770,17;1254767,3	wrist=20:1220624,20	hands=20:1248645,10;13948,6;1254770,3	legs=20:22844,10;1254770,7;1254767,2	feet=20:1254770,11;1328948,8	main=20:1248805,19	off=18:1220623,10;1219579,6;13905,2	ranged=0:
C	Shaman/Elemental	head=99s6,82,s,100,97	neck=53,89,27,100	shoulder=94s6,92,84,100s2,39s	back=100,99	chest=51,84,100,82,81s6	wrist=75s6,100,0,0,0	hands=35s6,21,100,s	waist=69s6,80,100,83,53	legs=100,100,89	feet=100s6,88,81,80,67	finger=40,71,98,100,67	main=76,100,99,98,72	off=100,100,72,72,67
N	Shaman/Restoration	20	20	0	head=16:22844,10;15404,4;22840,2	neck=20:1249058,20	shoulder=7:22597,6	back=14:20014,11	chest=20:20028,14;13917,5	wrist=19:23802,19	hands=20:13948,11;1254770,9	legs=19:1254770,7;22844,5;15404,4	feet=20:1328948,14;1254770,4	main=20:1248757,14;1248636,4;1248805,2	off=12:1219579,11	ranged=0:
C	Shaman/Restoration	head=100,88,67s3,70,56	neck=100,94,86,36	shoulder=100,56s3,47s2,75,56	back=54,100,34,43,26	chest=92s3,76,71,100,76	wrist=99,83s3,100,86	hands=82,80s3,100,78,74	waist=94,100,96,77,65s3	legs=90,100,91,71,58	feet=100s3,90s2,99,87,100	finger=100,93,83,66,54	main=81,100,76	off=66,100,55
N	Mage/Arcane	20	20	0	head=19:22844,19	neck=20:1249057,20	shoulder=6:22593,3;22599,2	back=13:20014,10	chest=20:20028,12;1254770,8	wrist=20:1220624,20	hands=20:1254770,18;13948,2	legs=20:22844,13;1254770,7	feet=20:1254770,12;1328948,8	main=20:1248805,11;1219580,9	off=9:1219579,9	ranged=0:
C	Mage/Arcane	head=100s6,s,93	neck=57,100	shoulder=100s6,s	back=69,100	chest=99,100s6,s	wrist=68s6,100	hands=100s6,99,s	waist=88,80s6,100,58	legs=83s6,100,91,69,s	feet=100s6,s	finger=44,85,100,63,53	main=24,100,95,87,73	off=56,100,80,72,58	ranged=72,100,73
N	Mage/Fire	20	20	0	head=20:22844,19	neck=20:1249057,20	shoulder=5:22597,3	back=14:20014,10	chest=20:1254770,17;20028,2	wrist=20:1220624,20	hands=20:1254770,18	legs=20:22844,13;1254770,5	feet=20:1254770,14;1328948,5	main=20:1219580,16;1248805,4	off=4:1219579,4	ranged=0:
C	Mage/Fire	head=100s6,85,s	neck=54,100,71	shoulder=100s6,s,	back=69,100,97,71	chest=100,s,98s6,90,61	wrist=100s6,0	hands=100s6,s	waist=82s6,89,59,100,78	legs=91s6,77,100	feet=100s6,s	finger=42,69,90,100,97	main=89,24,100,88,45	off=100,73,49	ranged=100,88
N	Mage/Frost	20	20	0	head=14:22844,13	neck=18:1249057,18	shoulder=4:22596,2	back=7:20014,5	chest=19:1254770,12;1254767,3;20028,2	wrist=19:1220624,19	hands=20:1254770,8;13948,7;1254767,4	legs=19:1254770,8;22844,7;1254767,3	feet=20:1254770,11;1328948,7;1254767,2	main=20:1219580,11;1248805,9	off=2:1219579,2	ranged=0:
C	Mage/Frost	head=94s6,80,s,100,64	neck=55,75,100,33,33	shoulder=76s6,100,90,54,	back=69,100	chest=100,98s6,61,s	wrist=77s6,100,92	hands=88s6,100s2,s	waist=82s6,89,100,59,78	legs=97s6,s,100s2,94	feet=100s6,68,64,42	finger=44,93,71,69,100	main=46,100,52,46,31	off=100,51	ranged=95,100,10
N	Warlock/Affliction	20	20	0	head=20:22844,20	neck=20:1249057,20	shoulder=7:22593,3;22597,2	back=13:20014,10;13657,3	chest=20:1254770,20	wrist=20:1220624,20	hands=20:1254770,19	legs=20:22844,15;1254770,5	feet=19:1254770,11;1328948,8	main=20:1219580,19	off=1:	ranged=0:
C	Warlock/Affliction	head=62,100,72,s	neck=100,88,51,88,35	shoulder=71,100,95,80,0	back=64,100,95	chest=100,85,79	wrist=0,100,0,0,0	hands=91,100,71,51	waist=91,0,100	legs=100,76,0,94,82	feet=70,0,100,78,0	finger=87,100,87,39,76	main=72,100,96,73,92	off=100	ranged=70,71,100
N	Warlock/Demonology	20	20	0	head=19:22844,19	neck=20:1249057,20	shoulder=4:22597,3	back=11:20014,10	chest=20:1254770,20	wrist=20:1220624,20	hands=20:1254770,14;13948,5	legs=19:22844,14;1254770,3;1254767,2	feet=20:1328948,10;1254770,9	main=20:1248805,10;1219580,9	off=6:1219579,6	ranged=0:
C	Warlock/Demonology	head=75,s,100	neck=51,100	shoulder=63,72,s,,100s2	back=100	chest=100,56,s	wrist=82,100,52,0,0	hands=68s,s,100,90,66	waist=91,100,64,85	legs=82,,100,95,s	feet=71,79,64,100s2,44	finger=38,87,96,100,89	main=28,79,100,50,62	off=73,45,100,67	ranged=71,100,74,62
N	Warlock/Destruction	20	20	0	head=18:22844,18	neck=19:1249057,19	shoulder=5:22597,3	back=12:20014,9	chest=20:1254770,16;1254767,4	wrist=20:1220624,20	hands=20:1254770,11;1254767,5;13948,4	legs=20:1254770,9;22844,7;1254767,3	feet=20:1328948,11;1254770,6;1254767,2	main=20:1248805,10;1219580,7;22749,3	off=7:1219579,7	ranged=0:
C	Warlock/Destruction	head=78,s,100,92s3	neck=51,100,59,35,31	shoulder=100s2,s,75s3,66,75	back=85,100	chest=55,100,s,79,0	wrist=72s3,0,100,100,75,0	hands=83s3,99,81,100s2,34	waist=100,91,86s3,83,82,63	legs=88,79s3,,100,s	feet=100s2,72,92s3,100s2,66	finger=31,80,70,100,18	main=28,100,63,92,79	off=100,86,73,65,53	ranged=96,100,85
N	Druid/Feral	20	20	0	head=20:15402,20	neck=20:1249059,20	shoulder=6:22599,4;22597,2	back=20:1219587,18;13882,2	chest=20:20025,14;13941,6	wrist=20:1217203,20	hands=20:1248640,4;20012,16	legs=20:15402,16;1254772,4	feet=20:20023,20	main=20:20030,20	off=0:	ranged=0:
C	Druid/Feral	head=91s4,74,100,4	neck=100,68,79s	shoulder=68s4,100,66,89,5	back=63,100,73,93	chest=83,100,71s4	wrist=92s4,100,76,91,5	hands=78,100,62s4,98,31	waist=81,100,88,66s4	legs=86,80,100,63s4	feet=79s4,84,100,74,s	finger=100,88,79,86,64,	main=38,86,85,100,58
N	Druid/Guardian	20	20	0	head=19:15389,2;15400,5;15402,9	neck=19:1249059,13;1249019,3;1249060,3	shoulder=7:22597,7	back=20:20015,7;1219587,13	chest=19:20025,10;1306907,4;13941,3	wrist=20:1217203,11;1248665,4;20010,3	hands=20:20012,7;1306907,6;20013,4	legs=19:15402,6;1306907,6;1254772,4	feet=20:20023,8;1306907,5;1328948,5	main=20:20034,11;20030,8	off=0:	ranged=0:
C	Druid/Guardian	head=78s4,100s4,s,95,63	neck=100,70,77,62,71s	shoulder=87,63s4,99,100s3,s	back=93,56,100,99,80	chest=60,100s4,s,72s4,91s3	wrist=72s4,86s4,100,90,73	hands=60s4,100s3,84,s,66	waist=75,77s4,100,87,60	legs=69,96,92s4,s,100	feet=s,85s4,66s4,100s3,81	finger=81,88,69,100,58	main=18,69,100,56,52
N	Druid/Balance	20	20	0	head=19:22844,19	neck=20:1249057,20	shoulder=7:22597,4	back=13:20014,10;13746,3	chest=20:1254770,19	wrist=20:1220624,20	hands=20:1213626,8;13948,6;1254770,6	legs=20:22844,12;1254770,7	feet=20:1254770,15;1328948,3	main=20:1219580,13;1248805,7	off=6:1219579,6	ranged=0:
C	Druid/Balance	head=100s6,75,87,90	neck=53,100,74,69,31	shoulder=88s6,78,100,74,46	back=100,99	chest=91s6,51,100,90	wrist=100s6,93,0,90s6	hands=45s6,100	waist=86s6,100,66	legs=100,89	feet=100s6,76,64	finger=42,65,89,75,100	main=84,87,44,100,80	off=85,100,73,57
N	Druid/Restoration	20	20	0	head=14:22844,7;15406,7	neck=20:1249058,19	shoulder=3:	back=13:20014,8;13746,2	chest=19:13941,7;1254770,6;20025,2	wrist=19:23802,11;20009,6;1248498,2	hands=19:1254770,10;13948,5;1254767,4	legs=17:1254770,10;1254767,3;15406,2	feet=19:1328948,12;1254770,4	main=20:1248757,18;1248636,2	off=14:1219579,13	ranged=0:
C	Druid/Restoration	head=91,60s5,100,62s6,s	neck=100,88	shoulder=74s5,70,100,75s6	back=100,81,59,46,40	chest=76,90,81s5,100,83	wrist=91s5,100,81,75,75	hands=65s5,64,100,64s6,48s2	waist=59s5,84,100,54,68	legs=64s5,100,55s,53,48	feet=100s5,94s6,88,84,68s2	finger=80,87,84,73,100	main=69,99,100,67,65	off=70,100,68
P12460	664		瞄准镜（+7 伤害）	狙击瞄准镜			10548	engineering	1
P13522	804		暗影抗性 +10	附魔披风 - 次级暗影抵抗	11098	273488			2
P13657	2463	t	+12 火焰抗性	附魔披风 - 火焰抗性		273508			3
P13746	884	t	护甲 +60	附魔披风 - 强效防御		273518			3
P13794	903	t	所有抗性 +3	附魔披风 - 抗性		273519			3
P13822	905	t	智力 +5	附魔护腕 - 智力		273522			3
P13882	849		敏捷 +3	附魔披风 - 次级敏捷	11206	273528			4
P13890	911	ft	移动速度略微提升	附魔靴子 - 初级速度		273530			3
P13898	803		灼热武器	附魔武器 - 烈焰	11207	273531			5
P13905	907	t	精神 +7	附魔盾牌 - 强效精神		273532			3
P13917	913	t	智力 +8	附魔胸甲 - 超强智力		273534			3
P13935	904	t	敏捷 +5	附魔靴子 - 敏捷		273537			3
P13939	927	t	力量 +7	附魔护腕 - 强效力量		273539			3
P13941	928	t	所有属性 +3	附魔胸甲 - 状态		273540			3
P13948	931	t	急速 +1%	附魔手套 - 初级加速		273544			3
P15389	1503		生命值 +100	次级奥术融合			11642		6	1428,65.0,23.6,AH
P15397	1506		力量 +8	次级奥术融合			11645		7	1428,65.0,23.6,AH
P15400	1507		耐力 +8	次级奥术融合			11646		7	1428,65.0,23.6,AH
P15402	1508		敏捷 +8	次级奥术融合			11647		7	1428,65.0,23.6,AH
G15402	b	任务「贪婪圣典」· 玛瑟迪斯·火芒（燃烧平原）	Quest "Libram of Voracity" · Mathredis Firestar (Burning Steppes)	材料：贪婪圣典 1、黑钻石 1、鞭根块茎 4、精神水晶 4，外加 30 金；不用学任何专业	Mats: Libram of Voracity, Black Diamond, 4 Whipper Root Tuber, 4 Crystal Force, plus 30 gold; no profession needed	贪婪圣典（黑石深渊 / 西瘟疫之地 / 费伍德等地怪物掉）、黑钻石（黑石深渊的怪掉）都不绑定，拍卖行能买	The libram (drops in BRD, Western Plaguelands, Felwood...) and the Black Diamond (BRD mobs) are not bound, buy them on the AH	精神水晶（拾取绑定）先做前置：安戈洛马绍尔营地科琳 (41.8, 2.5) 交「能量水晶」四色各 7 块，再看北 / 东 / 西三座水晶塔，回她交「分析水晶塔」	Crystal Force (BoP) prereqs: J.D. Collie at Marshal's Refuge, Un'Goro (41.8, 2.5): "Crystals of Power" (7 of each color), visit the N / E / W pylons, then "Making Sense of It"	东部水晶塔 (77.3, 50.0) 交 10 绿 + 10 蓝能量水晶（安戈洛地上捡 / 怪掉），一次得 6 个精神水晶，够用	At the Eastern Crystal Pylon (77.3, 50.0) turn in 10 green + 10 blue Power Crystals (ground pickups / mob drops in Un'Goro): 6 Crystal Force, enough	鞭根块茎（拾取绑定）在费伍德翡翠圣地：联盟找阿拉珊蒂丝·银空 (54.2, 86.8)、部落找梅贝丝·河风 (46.8, 83.0)，先交「净化费伍德」15 颗血琥珀（北边铁木山洞约 57, 19 的曲木元素掉）	Whipper Root Tuber (BoP), Emerald Sanctuary, Felwood: Arathandris Silversky (54.2, 86.8, Alliance) / Maybess Riverbreeze (46.8, 83.0, Horde); first "Cleansing Felwood": 15 Blood Amber (Warpwood elementals, Irontree Cavern ~57, 19)	再跟她对话要塞纳里奥信标，带着它杀费伍德被腐化的怪掉被污染的灵魂碎片，6 个交「狩猎换药膏」换 2 瓶塞纳里奥植物药膏（可重复）	Then ask her for a Cenarion Beacon; with it, tainted Felwood mobs drop Corrupted Soul Shards: 6 shards = 2 Cenarion Plant Salve ("Salve via Hunting", repeatable)	被腐化的鞭根草（费伍德 40.2,85.2 / 34.1,60.3 / 43.0,46.9 / 40.7,19.2 / 50.6,18.2 / 49.4,12.2）：交 3 瓶药膏净化，再点它采块茎，一次随机几个，不够换下一株	Corrupted Whipper Root (Felwood 40.2,85.2 / 34.1,60.3 / 43.0,46.9 / 40.7,19.2 / 50.6,18.2 / 49.4,12.2): hand in 3 salves to cleanse it, then click it for a random handful of tubers; repeat at the next root	到燃烧平原找玛瑟迪斯·火芒 (65.0, 23.6) 交任务，奖励 5 选 1（力量 / 敏捷 / 耐力 / 智力 / 精神 +8），这里推荐敏捷；右键附到头部或腿部	Turn in to Mathredis Firestar in Burning Steppes (65.0, 23.6); pick 1 of 5 (+8 Str / Agi / Sta / Int / Spi), Agility here; use it on your head or legs
J15402	i:11737,11754	i:11737,11754	m:1449,41.8,2.5	m:1449,77.3,50.0	m:1448,54.2,86.8,A;1448,46.8,83.0,H	m:1448,54.2,86.8,A;1448,46.8,83.0,H	m:1448,40.2,85.2;1448,34.1,60.3;1448,43.0,46.9;1448,40.7,19.2;1448,50.6,18.2;1448,49.4,12.2	m:1428,65.0,23.6
K15402	30	11737,1,1;11754,1,1;11951,4,0;11563,4,0
P15404	1509		智力 +8	次级奥术融合			11648		7	1428,65.0,23.6,AH
P15406	1510		精神 +8	次级奥术融合			11649		7	1428,65.0,23.6,AH
P16623	1704		瑟银盾刺（20-30）	瑟银盾刺			12645	blacksmithing	8
P20009	1884		精神 +9	附魔护腕 - 超强精神	16218	273546			2
P20010	1885		力量 +9	附魔护腕 - 超强力量	16246	273547			9
P20011	1886		耐力 +9	附魔护腕 - 超强耐力	16251	273548			2
P20012	8206		敏捷 +10	附魔手套 - 强效敏捷	16219	273549			10
P20013	8207		力量 +10	附魔手套 - 强效力量	16244	273550			11
P20014	1888		所有抗性 +5	附魔披风 - 强效抗性	16216	273551			12
P20015	1889		护甲 +70	附魔披风 - 超级防御	16224	273552			13	1450,48.2,40.1,AH
P20017	1886		耐力 +9	附魔盾牌 - 强效耐力	16217	273554			14	1457,61.0,17.7,A
P20023	1887		敏捷 +7	附魔靴子 - 强效敏捷	16245	273556			2
P20024	851		精神 +5	附魔靴子 - 精神	16220	273557			2
P20025	1891		所有属性 +4	附魔胸甲 - 强效属性	16253	273558			15
P20026	1892		+10 耐力	附魔胸甲 - 极效耐力	16221	273559			16	1452,61.2,37.2,AH
P20028	1893		智力 +10	附魔胸甲 - 极效智力	16242	273560			17
P20030	1896		武器伤害 +9	附魔双手武器 - 超强冲击	16247	273562			18
P20034	1900		十字军	附魔武器 - 十字军	16252	273566			19
P22593	2483		+5 火焰抗性	火焰黎明衬肩			18169		20	1420,83.3,68.1,AH
P22596	2487		+5 暗影抗性	暗影黎明衬肩			18173		20	1420,83.3,68.1,AH
P22597	2486		+5 自然抗性	自然黎明衬肩			18172		20	1420,83.3,68.1,AH
P22599	2488		所有抗性 +5	多彩黎明衬肩			18182		21	1423,62.9,41.5,AH
P22749	2504		法术强度 +30	附魔武器 - 法术能量	18259	273570			22
P22750	2505		治疗法术 +55	附魔武器 - 治疗能量	18260	273571			22
P22840	2543		攻击速度 +1%	急速秘药			18329		23
G22840	b	任务「急速圣典」· 博学者莱德罗斯（厄运之槌北 · 图书馆）	Quest "Libram of Rapidity" · Lorekeeper Lydros (Dire Maul North, library)	材料：急速圣典 1、原始黑钻石 1、大块魔光碎片 2、英雄之血 2；不用学任何专业	Mats: Libram of Rapidity, Pristine Black Diamond, 2 Large Brilliant Shard, 2 Blood of Heroes; no profession needed	急速圣典（厄运之槌怪物掉落）、原始黑钻石、大块魔光碎片都能在拍卖行买	The libram (drops in Dire Maul), the diamond and the shards are all on the AH	英雄之血拾取绑定要自己采：东 / 西瘟疫之地地上随机刷新，点开就拿到，可能冒出一只怪	Blood of Heroes is BoP: random ground spawns in Eastern / Western Plaguelands; click to loot, a mob may spawn	进厄运之槌北，到图书馆找博学者莱德罗斯交任务（门用钥匙 / 工程炸弹 / 盗贼开锁，或跟队打进去）	Enter Dire Maul North, turn in to Lorekeeper Lydros in the library (door: key, engineering charge, rogue lockpick, or run the dungeon)	得到急速秘药（拾取绑定），右键附到头部或腿部；另得辛德拉声望 +200	You get the arcanum (BoP): use it on your head or legs; +200 Shen'dralar reputation
J22840	i:18332,18335,14344	i:18332,18335,14344	z:1422	z:1444	z:1444
K22840	0	18332,1,1;18335,1,1;14344,2,1;12938,2,0
P22844	2544		治疗和法术伤害 +8	专注秘药			18330		24
G22844	b	任务「专注圣典」· 博学者莱德罗斯（厄运之槌北 · 图书馆）	Quest "Libram of Focus" · Lorekeeper Lydros (Dire Maul North, library)	材料：专注圣典 1、原始黑钻石 1、大块魔光碎片 4、暗影之皮 2；不用学任何专业	Mats: Libram of Focus, Pristine Black Diamond, 4 Large Brilliant Shard, 2 Skin of Shadow; no profession needed	专注圣典（厄运之槌怪物掉落）、原始黑钻石、大块魔光碎片都能在拍卖行买	The libram (drops in Dire Maul), the diamond and the shards are all on the AH	暗影之皮拾取绑定：通灵学院怪物掉落	Skin of Shadow is BoP: drops from Scholomance mobs	进厄运之槌北，到图书馆找博学者莱德罗斯交任务（同急速秘药）	Turn in to Lorekeeper Lydros in the Dire Maul North library (same as the haste arcanum)	得到专注秘药（拾取绑定），右键附到头部或腿部；另得辛德拉声望 +200	You get the arcanum (BoP): use it on your head or legs; +200 Shen'dralar reputation
J22844	i:18333,18335,14344	i:18333,18335,14344	m:1422,69.7,73.3	z:1444	z:1444
K22844	0	18333,1,1;18335,1,1;14344,4,1;12753,2,0
P23800	2564		敏捷 +15	附魔武器 - 敏捷	19445	273573			25	1448,65.7,2.8,
P23802	2566		治疗法术 +24	附魔护腕 - 治疗能力	19447	273575			26	1420,83.3,68.1,AH
P27837	2646		敏捷 +25	附魔双手武器 - 敏捷	22392	273589			27	1448,65.7,2.8,
P1213622	7646		神圣伤害 +20	附魔手套 - 神圣能量	233998	273594			22
P1213626	7647		奥术伤害 +20	附魔手套 - 奥术强化	233999	273595			22
P1217203	7656		+9 敏捷	附魔护腕 - 敏捷	235528	273597			22
P1219579	7661		+6 智力，+5 精神	附魔副手 - 智慧	274393	273600			22
P1219580	7662		+65 法术强度	附魔双手武器 - 法术冲击	274394	273601			22
P1219587	7667		+5 敏捷	附魔披风 - 敏捷	274399	273604			22
P1220623	7664		+1% 爆击几率	附魔盾牌 - 爆击	274400	273605			22
P1220624	7665		+16 法术强度	附魔护腕 - 强效法术能量	274401	273606			22
P1248498	8209		治疗法术 +16，伤害法术 +6	附魔护腕 - 次级治疗强度	249489	273615			22
P1248500	1887		敏捷 +7	附魔护腕 - 强效敏捷	249514	273616			22
P1248636	8212		治疗法术 +100，伤害法术 +34	Enchant 2H Weapon - Mighty Healing Power	249526	273622			22
P1248640	2563		力量 +15	附魔手套 - 超强力量	274398	273623	273603		22
P1248645	8213		自然伤害 +20	附魔手套 - 自然能量	249535	273624			22
P1248661	1901		智力 +9	附魔护腕 - 超强智力	249538	273625			22
P1248665	8214		防御 +9	附魔护腕 - 超强偏斜	249539	273626			22
P1248757	8216		洞察	附魔武器 - 洞察	249479	273627			22
P1248805	8217		启示	附魔武器 - 启示	249481	273629			22
P1249019	856		力量 +5	附魔项链 - 力量	249496	273630			22
P1249057	8218		+6 法术强度	附魔项链 - 法术强度	249502	273631			22
P1249058	8219		治疗法术 +11，伤害法术 +4	附魔项链 - 治疗强度	249503	273632			22
P1249059	904		敏捷 +5	附魔项链 - 敏捷	249504	273633			22
P1249060	925		防御 +5	附魔项链 - 偏斜	249505	273634			22
P1254767	8489		法术强度 +5，护甲 +32	秘法厚重护甲片			252462	leatherworking	28
P1254768	8488		攻击强度 +8，护甲 +32	力效厚重护甲片			252463	leatherworking	28
P1254770	8492		法术强度 +6，护甲 +40	秘法毛皮护甲片			252487	leatherworking	28
P1254772	8491		攻击强度 +10，护甲 +40	力效毛皮护甲片			252488	leatherworking	28
P1306907	8719		防御 +4，耐力 +10	蛮皮护甲片			279258	leatherworking	28
P1307050	8720		+2% 爆击	安全型超级精确瞄准镜			279272	engineering	1
P1328948	8737	f	移动速度提升	附魔靴子 - 速度	289560	289559			22
R1	craft	制造：工程学	Crafted: Engineering
R2	world	世界掉落	World drop
R3	trainer	附魔训练师	Enchanting trainer
R4	world	野外 · 辛迪加刺客	World · Syndicate Assassin
R5	drop	黑石深渊 · 控火师罗格雷恩	Blackrock Depths · Pyromancer Loregrain
R6	quest	任务：体质圣典 · 玛瑟迪斯·火芒（燃烧平原）	Quest: Libram of Constitution · Mathredis Firestar (Burning Steppes)
R7	quest	任务：贪婪圣典 · 玛瑟迪斯·火芒（燃烧平原）	Quest: Libram of Voracity · Mathredis Firestar (Burning Steppes)
R8	craft	制造：锻造	Crafted: Blacksmithing
R9	world	野外 · 逆风术士	World · Deadwind Warlock
R10	world	野外 · 雷加斯潜行者	World · Legashi Rogue
R11	drop	黑石塔下层 · 小怪	Lower Blackrock Spire · Trash mobs
R12	drop	沉没的神庙 · 小怪	Sunken Temple · Trash mobs
R13	vendor	商人 · 罗莱尔·冬歌	Vendor · Lorelae Wintersong
R14	vendor	商人 · 迈斯林迪尔	Vendor · Mythrin'dir
R15	drop	黑石塔 · 小怪	Blackrock Spire · Trash
R16	vendor	商人 · 琦亚	Vendor · Qia
R17	world	野外 · 血色巫术师	World · Scarlet Enchanter
R18	drop	黑石塔上层 · 小怪	Upper Blackrock Spire · Trash mobs
R19	world	野外 · 血色缚法者	World · Scarlet Spellbinder
R20	vendor	商人 · 银色黎明军需官哈萨娜	Vendor · Argent Quartermaster Hasana
R21	quest	任务：多彩黎明衬肩 · 军需官米兰达·布利洛克（东瘟疫之地）	Quest: Chromatic Mantle of the Dawn · Quartermaster Miranda Breechlock (Eastern Plaguelands)
R22	world	配方来源待补（无限新配方）	Recipe source TBD (Forever new)
R23	quest	任务：急速圣典 · 博学者莱德罗斯（厄运之槌）	Quest: Libram of Rapidity · Lorekeeper Lydros (Dire Maul)
R24	quest	任务：专注圣典 · 博学者莱德罗斯（厄运之槌）	Quest: Libram of Focus · Lorekeeper Lydros (Dire Maul)
R25	rep	声望：木喉要塞 尊敬 · 梅罗什（费伍德森林）	Reputation: Timbermaw Hold - Honored · Meilosh (Felwood)
R26	rep	声望：银色黎明 崇敬 · 银色黎明军需官哈萨娜（提瑞斯法林地）等 3 人	Reputation: Argent Dawn - Revered · Argent Quartermaster Hasana (Tirisfal Glades) +2
R27	rep	声望：木喉要塞 友善 · 梅罗什（费伍德森林）	Reputation: Timbermaw Hold - Friendly · Meilosh (Felwood)
R28	craft	制造：制皮	Crafted: Leatherworking
]==],
}
