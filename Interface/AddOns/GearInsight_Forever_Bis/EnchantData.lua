-- 自动生成：scripts/gi_forever_bis_wcl.py，⛔别手改
-- 无限 60 级 BiS 附魔（11-25 用户「60 的 BIS 界面换成正式服的那种，有附魔各种的，展示」）：WCL 60 级地下城日志里每专精每格 ≥1 人在用的前 3 个附魔（只统计装等 ≥55 的角色）。
-- 名字 / 效果 / 怎么获得全部来自《无限》客户端 DB2（SpellItemEnchantment / SpellEffect / SpellName / ItemEffect），⛔ 不用 WCL 给的附魔名（那是正式服名字表）。
-- 插件 GearInsight_Forever_Bis/BisPage.lua 第一次看某专精才按行拆；网站 / 小程序读 gear_<职业>.json 的 ench60 / enchDict（同一次生成）。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.EnchantData = { minN = 1, minPct = 0, top = 3, hiIlvl = 55, hiMin = 30, chars = 560, charsAll = 560, reports = 2800, from = "2026-12-16", to = "2026-12-27",
  d = [==[

N	Warrior/Arms	20	20	0	head=20:22840,16;15397,4	neck=20:1249019,17;1249059,3	shoulder=5:22597,4	back=20:1219587,19	chest=20:20025,13;13941,6	wrist=20:20010,17;13939,3	hands=20:20013,16	legs=19:22840,15;1254772,2	feet=20:1328948,14;20023,5	main=20:20034,20	off=0:	ranged=1:
C	Warrior/Arms	head=100s3,55,48	neck=100,72,97,85,83s2	shoulder=100s3,95s2,82,58,77s3	back=100,78,95s2,51,81	chest=100,74,73s,55	wrist=100,76,68,96,66s3	hands=100,70s2,67s3,67s3	waist=100,80,80,77s2,66s3	legs=100s3,72s2,68s3,90,70	feet=100s3,96s3,78s2,48,70s	finger=100,95,69,56,78	main=100,74,98,79	ranged=51,63,100,58,65
N	Warrior/Fury	20	20	0	head=20:22840,19	neck=19:1249019,19	shoulder=4:22597,2	back=20:1219587,19	chest=20:20025,11;13941,9	wrist=20:20010,17;13939,3	hands=20:20013,18	legs=20:22840,16;15397,3	feet=19:1328948,11;20023,7	main=20:20034,20	off=20:20034,20	ranged=2:
C	Warrior/Fury	head=100	neck=100,69,96,83	shoulder=93s2,88s2,100,95,76	back=100,78	chest=100s2,80,60	wrist=100,77,98	hands=100,70s2,67s2,65,58	waist=100,80,97,80,68	legs=100s2,72s2,90,68s2,52	feet=100s2,78s2,88,96s2,68	finger=100,79,58,65,48,83	main=98,90,100,98,79	off=100,91,61,98,96	ranged=54,67,59,100,62
N	Warrior/Protection	20	20	0	head=20:15397,8;22840,7;15389,5	neck=19:1249059,5;1249019,14	shoulder=12:22597,10;22599,2	back=20:1219587,19	chest=20:20025,8;1306907,5;20026,4	wrist=20:20011,7;1217203,2;20010,11	hands=20:20013,10;1248640,4;1306907,4	legs=18:1306907,7;15397,6;15389,4	feet=20:20023,7;1328948,7;1306907,4	main=20:20034,20	off=19:16623,17;20017,2	ranged=1:
C	Warrior/Protection	head=100s3,69,85s3,82s5	neck=98,84,96,100,100	shoulder=92s3,100s3,80s5,84s5,59	back=100,63,87,76,70	chest=94s3,89s5,93,100s2,77s	wrist=100,64,95s5,82,73	hands=100s3,81s5,99s5,78,64	waist=98,86,82,62,100	legs=100s3,60,83s5,,74s5	feet=97s3,80s5,75,100s2,75s2,46	finger=100,95,90,79,93	main=100,68,73,96,86	off=100,34,94,34	ranged=43,51,45,71,100
N	Paladin/Retribution	20	20	0	head=19:22840,18	neck=19:1249057,15;1249019,4	shoulder=6:22593,2;22597,2;22596,2	back=19:1219587,18	chest=20:20025,9;13941,9	wrist=20:1220624,18;20010,2	hands=19:13948,11;20013,5;1248640,2	legs=20:22840,18	feet=20:20023,11;1254770,6;13935,2	main=20:20034,20	off=0:	ranged=0:
C	Paladin/Retribution	head=100,80s6,75,71	neck=100,73,62,95,83	shoulder=100,26s6,34,44s3	back=100,50,79	chest=100,76s6,69s3,53	wrist=100,67s6,72	hands=100s3,77s6,91,54	waist=100,84s6,73,80	legs=100,63,98,43,70s6	feet=100s3,80s6,76s,62s,53	finger=100,51,74,55,54	main=100,76,99,92,43
N	Paladin/Protection	20	20	0	head=20:15389,11;15400,2;22844,6	neck=20:1249057,14;1249060,6	shoulder=15:22597,9;22599,4;22593,2	back=16:20015,2;1219587,6;20014,5	chest=20:1306907,11;20026,4;1254770,4	wrist=20:1220624,10;1248665,7;20011,3	hands=20:1306907,9;1213622,8	legs=20:1306907,12;15389,4;1254770,2	feet=20:1306907,14;1254770,3	main=20:20034,15;22749,2	off=20:16623,14;20017,5	ranged=0:
C	Paladin/Protection	head=100s2,87s5,72,83,82	neck=100,84,81,98,80	shoulder=100s2,63s5,75s5,81,77	back=100,58,67,64,7	chest=100s2,85s5,86s2,72s3,74s2	wrist=100,72s5,65s5,75,63	hands=100s2,77s5,93s3,89s2,63s5,91s4	waist=100,65s5,71s5,88,65s3	legs=100s2,86s5,97,71s2,69s3	feet=98s2,85s5,100s3,98s4,69s3	finger=100,56,55,54,52	main=99,98,100,87,82	off=98,81,79,100,62
N	Paladin/Holy	20	20	0	head=14:22844,10;15404,4	neck=20:1249058,20	shoulder=6:22597,2;22599,2	back=13:20014,13	chest=20:20028,8;13917,11	wrist=19:23802,16;1248661,2	hands=20:1254770,15;1254767,3;13948,2	legs=19:22844,5;1254767,5;1254770,5	feet=20:1254770,11;1254767,5;20024,3	main=20:1248805,15;1248757,4	off=16:1220623,13;1219579,2	ranged=0:
C	Paladin/Holy	head=100,56s5,49,85,67	neck=100,25,67,67,50	shoulder=100,79,76s5,76,74s2	back=100,78,65,63,17	chest=100,75s5,52,58	wrist=100,40,33s5,36,42	hands=100,84s5,73s2,83s,73s2,89	waist=100,26s5,26,26,42	legs=100,86,55s5,60,52	feet=100s,87s5,75,70,50s	finger=100,91,85,75,46	main=100,69,86,73	off=75,100,69
N	Hunter/BeastMastery	20	20	0	head=19:15402,15;22840,4	neck=19:1249059,19	shoulder=5:22597,5	back=20:1219587,19	chest=20:20025,12;13941,8	wrist=20:1217203,20	hands=20:20012,20	legs=20:15402,11;22840,4;1254772,4	feet=19:20023,12;1328948,5	main=20:27837,19	off=0:	ranged=20:1307050,16;12460,4
C	Hunter/BeastMastery	head=100s4,88	neck=100,67,77,79s2,65	shoulder=100s4,98,82s2,63,61s	back=100,63,54,91s2	chest=100	wrist=94s,100,99,71	hands=100,88s2,93s4,59s,84s,69	waist=100,72,69,78,64	legs=100,77s2,77,72,68	feet=100s4,66,66s,73s2,54s2	finger=100,91,80,47,56	main=100,71,85,19	ranged=100,95,97,78,77
N	Hunter/Marksmanship	20	20	0	head=20:15402,18;22840,2	neck=20:1249059,20	shoulder=5:22597,4	back=20:1219587,18	chest=20:20025,15;13941,4	wrist=20:1217203,20	hands=20:20012,20	legs=19:15402,18	feet=20:20023,11;1328948,8	main=20:27837,18	off=1:	ranged=20:1307050,18;12460,2
C	Hunter/Marksmanship	head=100,76	neck=100,68,63,90,75	shoulder=100s2,62,96,81s2,55	back=100,63,75,41,38	chest=100	wrist=100,56s,42,59,49s	hands=100,89s2,80,82s2,65	waist=100,75,71,69	legs=100,77s2,78,68,65s	feet=100s2,65,81,72s2,54	finger=91,85,100,50,80	main=100,71,86,36,19	off=100	ranged=100,95,97,80,77
N	Hunter/Survival	20	20	0	head=20:15402,11;22840,9	neck=20:1249059,20	shoulder=6:22593,3;22597,2	back=20:1219587,20	chest=20:20025,17;13941,3	wrist=20:1217203,19	hands=20:20012,14;13948,6	legs=20:15402,11;22840,8	feet=20:1328948,15;20023,4	main=20:27837,10;20034,6;13898,4	off=10:23800,9	ranged=19:1307050,11;12460,8
C	Hunter/Survival	head=100s3,85	neck=100,64	shoulder=100s3,98,84s2,64,84s2	back=100,80,92	chest=100,91,95s3,82s	wrist=100,88,85s,77	hands=100,85s2,94s3,87s2,87s2	waist=100,75,47,81,70	legs=100,75s2,79,74,73	feet=100s3,82,66,76s2,76s2	finger=100,91,62,65,54	main=100,28,23,41,36s	off=100s,59,40	ranged=81,76,100,77,76
N	Rogue/Assassination	20	20	0	head=20:15402,11;22840,9	neck=19:1249059,19	shoulder=4:22597,3	back=19:1219587,19	chest=20:20025,11;13941,7;1254772,2	wrist=20:1217203,18	hands=20:20012,20	legs=19:22840,9;15402,7;1254772,3	feet=20:1328948,15;20023,2	main=20:20034,20	off=20:20034,19	ranged=2:
C	Rogue/Assassination	head=100s4,68s4	neck=100,67,80,98	shoulder=100s4,37s3,75s4,81	back=100,78,61,94s,77	chest=100s4,77s4,83,33s3	wrist=100,69s4	hands=100s4,61s3,67s4,97s2,80	waist=100,51s4	legs=100s4,36s3,57s4,78s2,82	feet=100s4,76s4	finger=100,70,83,47	main=100,84,78,99,83	off=100,72,79,80,78	ranged=64,66,50,100,42
N	Rogue/Combat	20	20	0	head=17:15402,11;22840,5	neck=17:1249059,17	shoulder=3:22596,2	back=20:1219587,14;13882,5	chest=18:20025,8;13941,6;1254768,2	wrist=20:1217203,16;1248500,3	hands=20:20012,18	legs=20:15402,10;22840,4;1254768,3	feet=20:1328948,11;20023,6	main=20:20034,20	off=20:20034,19	ranged=2:12460,2
C	Rogue/Combat	head=100s4,66s5,92,58	neck=100,66,82,74s2,84	shoulder=100s4,77s5	back=100,78,61,92s2,48	chest=100s4,78s5,83,89	wrist=76s5,100	hands=100s4,97s2,68s5,100	waist=100,51s5	legs=100s4,77s2,57s5	feet=100s4,76s5,62,76	finger=100,91,79,51,61	main=100,82s2,97,93,93	off=100,79s2,79,77,61	ranged=97,74,100,97,65
N	Rogue/Subtlety	20	20	0	head=20:15402,19	neck=18:1249059,18	shoulder=8:22597,3;22596,2	back=20:1219587,20	chest=20:20025,14;13941,4;1254772,2	wrist=20:1217203,20	hands=20:20012,20	legs=20:15402,17;22840,2	feet=20:1328948,16;20023,4	main=20:20034,20	off=20:20034,17;23800,3	ranged=2:12460,2
C	Rogue/Subtlety	head=100s4,68s5,84	neck=100,58,89,72,72	shoulder=100s4,78s5,81	back=100,75,62,83	chest=100s4,84,79s5,91	wrist=100,45s5,57,77,64	hands=100s4,94s2,71s5	waist=100,52s5	legs=100s4,75s2,59s5,82,70	feet=100s4,77s5,64	finger=100,78,71,89,66	main=100,89,97,96,93	off=100,79,72,61,97	ranged=51,100,65,66,64
N	Priest/Shadow	20	20	0	head=20:22844,20	neck=20:1249057,20	shoulder=5:22596,3	back=12:20014,6;13522,5	chest=20:1254770,20	wrist=20:1220624,20	hands=20:1254770,20	legs=20:22844,12;1254770,8	feet=20:1328948,12;1254770,8	main=20:1219580,19	off=0:	ranged=0:
C	Priest/Shadow	head=100,69,83s2,78,75	neck=67,49,100	shoulder=100,86s2,94,99s2,85	back=100,94	chest=87,97,61,100,90	wrist=100,31,88,0,0	hands=100,85,71,48	waist=100,77,59,0,36	legs=100,72,0,0,0	feet=100,92s2,66,75,62	finger=100,86,67,66,68	main=100,70,67,92,90	off=100	ranged=97,97,100,85
N	Priest/Discipline	20	20	0	head=8:22844,3;15406,3	neck=20:1249058,20	shoulder=5:22597,2	back=14:20014,9;13794,2	chest=19:20028,4;13917,8;13941,2	wrist=19:23802,12;13822,2;1220624,2	hands=18:13948,8;1254770,7;1254767,3	legs=15:1254770,7;1254767,4;15406,2	feet=20:1328948,14;20024,2;13890,2	main=20:1248757,16;1248636,3	off=13:1219579,13	ranged=0:
C	Priest/Discipline	head=100,62s7,56,70s3,50s5	neck=100,88,78,72,36	shoulder=100s3,75s7,62,56s5,67	back=100,79	chest=82,68s7,100,62,49	wrist=100,69s7,51s5,61,53	hands=97s3,85s7,100,79,64s5	waist=100,54,79,61s7,70	legs=100,67s7,66,59s5,60	feet=100,92s7,60s5,78,65	finger=100,87,84,80,100	main=100,70,85,65,65	off=72,100,70,69	ranged=64,65,100,63,32
N	Priest/Holy	20	20	0	head=16:22844,15	neck=20:1249058,20	shoulder=9:22597,6;22596,2	back=16:20014,16	chest=20:1254770,10;20025,4;13941,2	wrist=20:23802,17;20009,2	hands=20:1254770,15;13948,3;1254767,2	legs=20:1254770,8;22844,7;1254767,4	feet=20:1328948,13;1254770,4;20024,2	main=20:1248757,15;1248636,3;22750,2	off=17:1219579,17	ranged=0:
C	Priest/Holy	head=100,59s5,71s2,56,66	neck=100,88	shoulder=100s2,70s5,61s2,61,81	back=100,96,76	chest=82,65s5,100,62	wrist=100s5,83,81	hands=99s2,80s5,100,79	waist=100,54,58s5,79,66	legs=100,64s5,77s2,60,55s	feet=100,79s5,83,65s2,75s2,67	finger=100,73,71,67,84	main=100,70,93,85,65	off=94,72,100,70	ranged=100,63,62,61,33
N	Shaman/Enhancement	20	20	0	head=20:22840,19	neck=20:1249019,19	shoulder=6:22597,5	back=20:1219587,18	chest=20:20025,11;13941,6;20028,3	wrist=20:1220624,9;20010,8;13939,2	hands=20:13948,17;20013,2	legs=20:22840,18	feet=20:1328948,16;20023,3	main=20:20034,11;1219580,9	off=0:	ranged=0:
C	Shaman/Enhancement	head=100s6,s,84	neck=100,62,77,88,96	shoulder=98s3,70s6,80s6,100,90	back=100,45,79	chest=100s3,85s6,97,100,72	wrist=100,72s6,81,72	hands=100,66s6,56s6,89s3,69	waist=100,82s6,83,92,72	legs=100s3,72,45,84	feet=100s3,86s,67s6,67	finger=68,46,100,48,50	main=98,98,91,100,43
N	Shaman/Elemental	20	20	0	head=19:22844,18	neck=20:1249057,20	shoulder=3:22597,2	back=10:20014,6;13746,2	chest=20:1254770,17;1254767,3	wrist=20:1220624,20	hands=20:1248645,10;13948,6;1254770,3	legs=20:22844,10;1254770,7;1254767,2	feet=20:1254770,11;1328948,8	main=20:1248805,19	off=18:1220623,10;1219579,6;13905,2	ranged=0:
C	Shaman/Elemental	head=100s2,96s6,78,99,94	neck=100,53,89,25	shoulder=94,94s6,86,100s2,39s	back=100,99	chest=100,51,81,82,78s6	wrist=100,73s6,100,0,0	hands=100,33s6,21,39s2	waist=100,67s6,79,74,53	legs=100,84,75	feet=100s6,93,85,79,68	finger=84,84,73,100,99	main=100,72,95,93,93	off=100,100,72,69,67
N	Shaman/Restoration	20	20	0	head=16:22844,10;15404,4;22840,2	neck=20:1249058,20	shoulder=7:22597,6	back=14:20014,11	chest=20:20028,14;13917,5	wrist=19:23802,19	hands=20:13948,11;1254770,9	legs=19:1254770,7;22844,5;15404,4	feet=20:1328948,14;1254770,4	main=20:1248757,14;1248636,4;1248805,2	off=12:1219579,11	ranged=0:
C	Shaman/Restoration	head=100,85,75,57s3,60	neck=100,94,86,36	shoulder=100,56s3,47s2,75,56	back=100,54,34,43,26	chest=100,92s3,76,71,76	wrist=100,99,83s3,86	hands=100,82,80s3,78,74	waist=94,100,96,77,65s3	legs=100,63,71,65,58	feet=100,77s3,69s2,77,67	finger=100,86,80,72,57	main=81,100,76	off=66,100,55
N	Mage/Arcane	20	20	0	head=19:22844,19	neck=20:1249057,20	shoulder=6:22593,3;22599,2	back=13:20014,10	chest=20:20028,12;1254770,8	wrist=20:1220624,20	hands=20:1254770,18;13948,2	legs=20:22844,13;1254770,7	feet=20:1254770,12;1328948,8	main=20:1248805,11;1219580,9	off=9:1219579,9	ranged=0:
C	Mage/Arcane	head=100s3,87s6,78	neck=100,54	shoulder=100s3,73s6	back=100,72	chest=100,78s6,78s3	wrist=100,66s6	hands=100s3,87s6,98	waist=100,71s6,92,53	legs=100,76s6,94s3,91,67	feet=100s3,91s6	finger=100,77,89,62,84	main=100,32,97,85,75	off=100,61,86,75,62	ranged=72,100,70
N	Mage/Fire	20	20	0	head=20:22844,19	neck=20:1249057,20	shoulder=5:22597,3	back=14:20014,10	chest=20:1254770,17;20028,2	wrist=20:1220624,20	hands=20:1254770,18	legs=20:22844,13;1254770,5	feet=20:1254770,14;1328948,5	main=20:1219580,16;1248805,4	off=4:1219579,4	ranged=0:
C	Mage/Fire	head=100s3,85s6,72	neck=74,56,100	shoulder=100s3,70s6,75	back=100,71,97,72	chest=100,75s3,73,72s6,49	wrist=100s6,0	hands=100s3,87s6	waist=68s6,100,51,86,66	legs=100,84s6,76	feet=100s3,89s6	finger=73,66,89,100,88	main=100,93,33,87,61	off=100,73,48	ranged=100,91
N	Mage/Frost	20	20	0	head=14:22844,13	neck=18:1249057,18	shoulder=4:22596,2	back=7:20014,5	chest=19:1254770,12;1254767,3;20028,2	wrist=19:1220624,19	hands=20:1254770,8;13948,7;1254767,4	legs=19:1254770,8;22844,7;1254767,3	feet=20:1254770,11;1328948,7;1254767,2	main=20:1219580,11;1248805,9	off=2:1219579,2	ranged=0:
C	Mage/Frost	head=100s2,82s6,69,89,54	neck=100,52,71,31,24	shoulder=100s2,67s6,96,84,72	back=100,71	chest=100,73s6,50,79s2	wrist=85,77s6,100	hands=97s2,80s6,100s2	waist=70s6,100,88,52,68	legs=100s2,79s6,86s2,84	feet=100s6,74,70,43	finger=100,73,89,66,63	main=100,47,50,44,32	off=100,51	ranged=92,100,21
N	Warlock/Affliction	20	20	0	head=20:22844,20	neck=20:1249057,20	shoulder=7:22593,3;22597,2	back=13:20014,10;13657,3	chest=20:1254770,20	wrist=20:1220624,20	hands=20:1254770,19	legs=20:22844,15;1254770,5	feet=19:1254770,11;1328948,8	main=20:1219580,19	off=1:	ranged=0:
C	Warlock/Affliction	head=100,64,73,75s	neck=100,95,54,98,36	shoulder=100,81,95,82,0	back=100,66,96	chest=100,84,80	wrist=100,0,24,0,0	hands=100,98,78,52	waist=100,0,95	legs=100,74,55,0,69	feet=100,68,0,76,0	finger=100,68,83,69,65	main=100,37,50,50,38	off=100	ranged=71,70,100
N	Warlock/Demonology	20	20	0	head=19:22844,19	neck=20:1249057,20	shoulder=4:22597,3	back=11:20014,10	chest=20:1254770,20	wrist=20:1220624,20	hands=20:1254770,14;13948,5	legs=19:22844,14;1254770,3;1254767,2	feet=20:1328948,10;1254770,9	main=20:1248805,10;1219580,9	off=6:1219579,6	ranged=0:
C	Warlock/Demonology	head=100,69,96s3	neck=54,100	shoulder=100,76,79,99s3,75	back=100	chest=100,56,85s3	wrist=100,85,58,0,0	hands=100,73s,93s3,97,66	waist=100,96,61,81	legs=100,63,60,77,73	feet=86,71,79,64,100s2	finger=100,75,87,96,89	main=38,82,100,60,64	off=73,45,100,67	ranged=69,100,74,57
N	Warlock/Destruction	20	20	0	head=18:22844,18	neck=19:1249057,19	shoulder=5:22597,3	back=12:20014,9	chest=20:1254770,16;1254767,4	wrist=20:1220624,20	hands=20:1254770,11;1254767,5;13948,4	legs=20:1254770,9;22844,7;1254767,3	feet=20:1328948,11;1254770,6;1254767,2	main=20:1248805,10;1219580,7;22749,3	off=7:1219579,7	ranged=0:
C	Warlock/Destruction	head=95s3,74,100,88s3	neck=54,100,62,36,26	shoulder=100s2,92s3,82,72s3,78	back=100,88	chest=80s3,53,100,80,0	wrist=100,49s3,0,71,71,51	hands=97s3,77s3,100,76,95s2	waist=90,100,73,73,68s3,56	legs=100,89,75s3,83,99s3	feet=100s3,95s2,70,77s3,95s2	finger=100,65,83,69,45	main=100,34,91,62,90	off=100,79,73,63,53	ranged=95,100,88
N	Druid/Feral	20	20	0	head=20:15402,20	neck=20:1249059,20	shoulder=6:22599,4;22597,2	back=20:1219587,18;13882,2	chest=20:20025,14;13941,6	wrist=20:1217203,20	hands=20:1248640,4;20012,16	legs=20:15402,16;1254772,4	feet=20:20023,20	main=20:20030,20	off=0:	ranged=0:
C	Druid/Feral	head=100,91s4,74,4	neck=100,68,79s	shoulder=100,68s4,66,89,5	back=100,63,73,93	chest=100,83,71s4	wrist=92s4,100,76,91,5	hands=100,78,62s4,98,31	waist=100,81,88,66s4	legs=100,86,80,63s4	feet=100s2,74s4,79,94,69	finger=100,92,81,72,79	main=100,38,86,85,58
N	Druid/Guardian	20	20	0	head=19:15389,2;15400,5;15402,9	neck=19:1249059,13;1249019,3;1249060,3	shoulder=7:22597,7	back=20:20015,7;1219587,13	chest=19:20025,10;1306907,4;13941,3	wrist=20:1217203,11;1248665,4;20010,3	hands=20:20012,7;1306907,6;20013,4	legs=19:15402,6;1306907,6;1254772,4	feet=20:20023,8;1306907,5;1328948,5	main=20:20034,11;20030,8	off=0:	ranged=0:
C	Druid/Guardian	head=100,78s4,100s4,100s4,95	neck=100,70,77,62,71s	shoulder=84,61s4,96,100s4,97s3	back=100,85,51,92,91	chest=94s4,60,100s4,72s4,91s3	wrist=92,72s4,86s4,100,90	hands=88,60s4,100s3,85s4,84	waist=100,75,77s4,87,60	legs=100s4,68,94,90s4,99	feet=91s4,85s4,66s4,100s3,81	finger=100,58,64,50,72	main=100,18,69,56,52
N	Druid/Balance	20	20	0	head=19:22844,19	neck=20:1249057,20	shoulder=7:22597,4	back=13:20014,10;13746,3	chest=20:1254770,19	wrist=20:1220624,20	hands=20:1213626,8;13948,6;1254770,6	legs=20:22844,12;1254770,7	feet=20:1254770,15;1328948,3	main=20:1219580,13;1248805,7	off=6:1219579,6	ranged=0:
C	Druid/Balance	head=100s6,74,93,96	neck=73,56,100,78,28	shoulder=100,85s6,78,74,42	back=100,99	chest=100,89s6,51,90	wrist=100s6,95,0,88s6	hands=100,41s6	waist=66s6,100,53	legs=100,76	feet=100s6,76,68	finger=100,76,65,89,75	main=86,87,59,100,80	off=100,89,76,60
N	Druid/Restoration	20	20	0	head=14:22844,7;15406,7	neck=20:1249058,19	shoulder=3:	back=13:20014,8;13746,2	chest=19:13941,7;1254770,6;20025,2	wrist=19:23802,11;20009,6;1248498,2	hands=19:1254770,10;13948,5;1254767,4	legs=17:1254770,10;1254767,3;15406,2	feet=19:1328948,12;1254770,4	main=20:1248757,18;1248636,2	off=14:1219579,13	ranged=0:
C	Druid/Restoration	head=100,91,60s5,71s3,62s6	neck=100,88	shoulder=100,74s5,70,75s6	back=100,81,59,46,40	chest=100,76,90,81s5,83	wrist=100,91s5,81,75,75	hands=100,65s5,64,64s6,48s2	waist=100,59s5,84,54,68	legs=100,64s5,60,55s,48	feet=100s5,94s6,88,84,68s2	finger=100,80,87,84,73	main=100,69,99,67,65	off=70,100,68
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
