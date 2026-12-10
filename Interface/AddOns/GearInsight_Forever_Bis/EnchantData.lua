-- 自动生成：scripts/gi_forever_bis_wcl.py，⛔别手改
-- 无限 60 级 BiS 附魔（11-25 用户「60 的 BIS 界面换成正式服的那种，有附魔各种的，展示」）：WCL 60 级地下城日志里每专精每格 ≥3 人在用的前 3 个附魔（只统计装等 ≥58 的角色）。
-- 名字 / 效果 / 怎么获得全部来自《无限》客户端 DB2（SpellItemEnchantment / SpellEffect / SpellName / ItemEffect），⛔ 不用 WCL 给的附魔名（那是正式服名字表）。
-- 插件 GearInsight_Forever_Bis/BisPage.lua 第一次看某专精才按行拆；网站 / 小程序读 gear_<职业>.json 的 ench60 / enchDict（同一次生成）。
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.EnchantData = { minN = 3, top = 3, hiIlvl = 58, hiMin = 30, chars = 57686, charsAll = 72518, reports = 13252, from = "2026-12-02", to = "2026-12-09",
  d = [==[

N	Warrior/Arms	25	25	0	head=8:15397,4;22840,4	neck=9:1249019,8	shoulder=1:	back=13:1219587,9;13882,4	chest=17:13941,7;20026,3	wrist=19:20010,3;13939,11;13661,3	hands=21:20013,8;13887,8	legs=16:1254772,5;22840,4;1254768,3	feet=20:1328948,7;9783,4;13935,3	main=21:20034,18	off=0:	ranged=3:
C	Warrior/Arms	head=100,65,72,70s,60	neck=100,80,80,64,46	shoulder=100,92,99s4,71,103s	back=100,65,65,60,54	chest=100,74,115s,98s,78	wrist=100,90,83s3,85,83	hands=100s2,96s4,94s,83,65	waist=100,85,83s3,101,76	legs=100s2,95s4,83,94s3,72	feet=100s4,67s3,100s,72s,66	finger=100,73,59,61,71,55	main=81,100,78,95,67	off=100,83,79,74,74	ranged=78,89,100,97,67
N	Warrior/Fury	25	25	0	head=21:22840,16;15397,5	neck=23:1249019,23	shoulder=2:	back=23:1219587,22	chest=24:20025,15;13941,8	wrist=24:20010,19;13939,5	hands=24:20013,14;13948,6;13887,3	legs=22:22840,18;15397,3	feet=23:1328948,12;20023,9	main=24:20034,24	off=23:20034,23	ranged=0:
C	Warrior/Fury	head=100,72,70s,60,62	neck=100,80,64,46,42	shoulder=87,61,100s2,100s2,85s2	back=100,65,65,60,54	chest=100,115s,98s,78,77s	wrist=100,90,85,83,80	hands=100s2,94s,83,65,73	waist=100,101,76,74,72s	legs=100s2,83,85s,72,75	feet=100s2,49,81s2,81s2,100s	finger=100,73,59,61,71,55	main=100,92s2,88,131,93	off=78,100s2,109s2,100,99	ranged=81,100,92,69,63
N	Warrior/Protection	25	25	0	head=10:15397,4;22840,4	neck=9:1249019,6	shoulder=1:	back=14:1219587,9	chest=18:20026,3;20025,3;19057,4	wrist=15:20011,5;13939,3	hands=18:20012,5;20013,5	legs=15:19057,9	feet=19:1328948,6;20020,5	main=24:20034,24	off=18:16623,11;20017,5	ranged=0:
C	Warrior/Protection	head=100,90,109s,102s4,91	neck=100,87,48,104,80	shoulder=94s4,100s3,70,91,86s	back=82,100,90,87,99	chest=84s4,100,96s,89,79	wrist=100s3,67,90,93,91s4	hands=100s3,81s3,80s4,84,89	waist=95,100s3,91,95,90s4	legs=76,94s4,100,90,100	feet=85s4,100s3,95s3,84,79	finger=100,95,72,68,102	main=83,100,91s,144,157	off=41,100,93,97,97	ranged=71,100,61,63,104
N	Paladin/Retribution	25	25	0	head=13:22840,11	neck=19:1249057,15;1249019,3	shoulder=5:	back=20:1219587,17	chest=22:20025,8;13941,10	wrist=20:1220624,17	hands=21:20013,8;13948,4;1213622,3	legs=19:22840,12;1254770,3	feet=21:20023,7;1254767,4;1254770,3	main=24:20034,19	off=3:16623,3	ranged=0:
C	Paladin/Retribution	head=100s6,94,91,80s4,80	neck=86,100,83,69,48	shoulder=100s6,131s4,111,102s,103	back=100,93,101,100,105	chest=100s6,93s,80s4,77s,77	wrist=100s6,74s6,107,95,100	hands=100s6,92,86s,79s,79s	waist=100s6,98,82s4,75,74s	legs=90,100s6,61,103,105s4	feet=100s6,94s,81,82,78	finger=51,100,54,71,33	main=82,88,75,100,95	off=100,86,99,82,79
N	Paladin/Protection	25	25	0	head=12:22844,8	neck=18:1249057,16	shoulder=5:22599,3	back=15:1219587,8	chest=23:20026,7;1254770,6;1254767,4	wrist=22:1220624,14;1248665,7	hands=24:1254770,8;1254767,7	legs=21:1254770,9;1254767,5	feet=23:1254770,9;1254767,5;20020,4	main=22:20034,11;13898,4;1248760,4	off=24:16623,19	ranged=0:
C	Paladin/Protection	head=100s7,80,89s,76s,77	neck=100,96,95,73,86	shoulder=100s7,100,85s7,86s,86s	back=87,100,105,106,91	chest=100s7,93s,84,78,78s	wrist=100s7,91s7,84,78,77s	hands=100s7,82s7,80,85s,82	waist=100s7,91s7,64,83,85	legs=100s7,78,72s,79s3,74	feet=100s7,86s7,88s,76s,73	finger=100,92,100,87,50	main=82,100,98,115,117	off=98,100,92,100,99
N	Paladin/Holy	25	25	0	head=7:22844,4;15404,3	neck=13:1249058,13	shoulder=2:	back=6:20014,5	chest=18:20028,8;13917,7	wrist=17:23802,13	hands=15:1254770,9;1254767,4	legs=13:22844,4;1254767,4	feet=14:1254767,4;1254770,4	main=22:1248805,11;1248757,8	off=8:1219579,4	ranged=0:
C	Paladin/Holy	head=61,100,47,58s,54	neck=100,88,99,73,49	shoulder=94s2,100,99s4,94s2,91s2	back=100,78,65,43,17	chest=85,100,99s,84,82s	wrist=100,83s4,72,81,63	hands=86s2,100s4,86s2,100,104	waist=83s4,100,100,102,70	legs=76,60,100,65s4,66	feet=98,100s4,59,101s,79	finger=100,82,83,94,69	main=80,100,85,59,47	off=69,100,55,66,65
N	Hunter/BeastMastery	25	25	0	head=6:15402,4	neck=12:1249059,12	shoulder=0:	back=13:1219587,9;13882,4	chest=12:13941,7;1254768,3	wrist=15:1217203,9	hands=20:20012,14;13815,4	legs=13:1254768,4;1254772,4;15402,3	feet=18:13935,7;20023,5;1254768,3	main=15:27837,10;1248510,4	off=1:	ranged=26:12460,26
C	Hunter/BeastMastery	head=100,91,106s,90,85	neck=100,81,66,66,35	shoulder=91,100,88s3,86s4,93	back=100,86,69,68,68	chest=100,70s4,88s,74s,75	wrist=100s3,100s4,75,106,105	hands=100s2,66s3,92,78,75	waist=100,96,82s3,89,72	legs=100s2,87s3,82s4,94,88	feet=100,100s3,91s4,87s,88s	finger=87,100,48,61,64	main=100,84,86,78,74	off=100,92,74,83s,83	ranged=98,100,97,96,96
N	Hunter/Marksmanship	25	25	0	head=15:15402,13	neck=19:1249059,19	shoulder=2:	back=19:1219587,17	chest=20:20025,7;13941,10	wrist=20:1217203,16;7779,3	hands=21:20012,17	legs=15:15402,11	feet=19:20023,9;1328948,7;13935,3	main=20:27837,13	off=3:	ranged=25:12460,25
C	Hunter/Marksmanship	head=100,91,104s,90,86	neck=100,78,68,63,34	shoulder=98,94s2,100,107,93s2	back=84,100,72,59,57	chest=100,88s2,88s,75s,75	wrist=95s2,100,101,83s2,76	hands=100s2,65s2,76,73,76	waist=100,96,82s2,92,72	legs=100s2,92,89,75s2,68s2	feet=100,100s2,82s2,87s,88s	finger=85,100,62,68,50	main=100,86,87,81,74	off=76,70,57,100s2,63	ranged=98,100,97,95,96
N	Hunter/Survival	25	25	0	head=13:15402,7;22840,6	neck=15:1249059,15	shoulder=1:	back=15:1219587,12	chest=21:13941,8;20025,7;1254768,3	wrist=15:1217203,12	hands=23:20012,16;13948,4	legs=18:15402,7;22840,4;1254772,4	feet=23:1328948,8;20023,6;13890,4	main=23:20034,10;27837,8	off=11:23800,5;13898,3	ranged=20:12460,20
C	Hunter/Survival	head=100,110s,91,90s4,84	neck=100,85,73,70,39	shoulder=100s2,76,100s2,72,79	back=100,63,91,72,73	chest=100,90s,74s,75,75s2	wrist=96s,100,96s4,97,77s2	hands=100s2,83,81,80,71s	waist=100,93,87,73,66	legs=100s2,99,93,86s4,75s2	feet=87,100s2,81s4,100s2,75	finger=91,100,70,62,52	main=43s,100,34,46,81	off=100,203,175,141,181	ranged=98,100,92,96,96
N	Rogue/Assassination	25	25	0	head=11:15402,6;22840,5	neck=19:1249059,19	shoulder=3:	back=21:1219587,17;13882,3	chest=21:20025,9;13941,7;1254772,4	wrist=21:1217203,15;1248500,6	hands=25:20012,21	legs=18:1254772,5;15402,4;22840,4	feet=21:1328948,12;20023,6	main=29:20034,25;13898,3	off=28:20034,23;13898,4	ranged=0:
C	Rogue/Assassination	head=100s5,80s3,103,88,77	neck=84,100,94,84,79	shoulder=100s5,50s3,121,116s,106	back=100,78,83,54,64	chest=40s3,93s5,100,76s3,57	wrist=76s5,100,108,76,74	hands=63s3,100s2,69s5,88,83s,65	waist=100,61s,52,60,51s5,48	legs=73s5,100s2,89,96,73	feet=100s5,85s3,70,67,67	finger=85,100,57,72,66	main=97,100,96s2,108,100,88	off=90,100,98,99,77	ranged=76,100,97,65,108,65
N	Rogue/Combat	25	25	0	head=13:15402,10;22840,3	neck=19:1249059,19	shoulder=1:	back=20:1219587,19	chest=21:13941,7;20025,6;1254772,5	wrist=22:1217203,19;1248500,3	hands=23:20012,22	legs=22:1254772,7;15402,6;1254768,5	feet=22:1328948,16	main=23:20034,22	off=23:20034,19	ranged=2:
C	Rogue/Combat	head=100s5,78,103,87,79	neck=81,100,94,84,79	shoulder=100s5,88s5,118,116s,106	back=100,78,83,54,64	chest=100,95s5,74s5,54,58	wrist=100s5,143,132,100,97	hands=100s2,71s5,90,83s,62s3,66	waist=100,51s5,59s,52,60,48	legs=100s2,75s5,91,96,72	feet=100s5,80s5,67,67,67	finger=87,100,74,56,68	main=100s2,113,105,92,92,92	off=100s2,78,119,91,99,100	ranged=97,74,65,100,108,97
N	Rogue/Subtlety	25	25	0	head=17:15402,13;22840,4	neck=18:1249059,18	shoulder=1:	back=20:1219587,17	chest=21:20025,6;13941,11	wrist=21:1217203,19	hands=22:20012,20	legs=23:15402,10;22840,5;1254772,3	feet=23:1328948,14;20023,6	main=24:20034,24	off=26:20034,24	ranged=0:
C	Rogue/Subtlety	head=100s5,79s4,98,82,75	neck=81,100,100,87,79	shoulder=100s5,90s4,118,114s,100	back=100,83,84,58,69	chest=94s5,100,75s4,52,55	wrist=90s5,100s4,128,115,86	hands=100s2,75s5,96,83s,62s3,70	waist=100,57s,53,61,52s5,50	legs=100s2,79s5,96,101,72	feet=100s5,82s4,66,68,69	finger=91,100,74,70,56	main=92,91s2,100,96,103,96	off=92,100s2,78,119,99,100	ranged=100,69,99,78,65
N	Priest/Shadow	25	25	0	head=11:22844,11	neck=17:1249057,15	shoulder=4:22597,3	back=9:20014,5	chest=24:1254770,16;1254767,6	wrist=21:1220624,19	hands=23:1254770,15;1254767,5	legs=23:1254770,12;1254767,6;22844,4	feet=24:1328948,15;1254767,5;1254770,4	main=26:1219580,11;1248805,11;1248757,3	off=5:1219579,5	ranged=0:
C	Priest/Shadow	head=77,100s6,83,78s,71s	neck=57,100,36,38,67	shoulder=100s6,82,90,75,80	back=100,117,122,81,73	chest=78,49,100s6,72,81s	wrist=100s6,34,82,63s,61s	hands=89,100s6,75,74s,69	waist=100s6,60,82,71s,64	legs=97,100s6,81,84,76s	feet=100s6,60,83s,69,64	finger=89,44,68,100,70	main=77,100,78,82,80	off=100,66,51,85,37	ranged=98,95,100,96,79
N	Priest/Discipline	25	25	0	head=2:	neck=5:1249058,5	shoulder=0:	back=9:13746,4	chest=11:13917,5;13941,3	wrist=12:23802,4;20009,3	hands=13:13948,3;13815,3	legs=5:	feet=14:9783,3;13890,3;1328948,3	main=14:1248757,13	off=3:1219579,3	ranged=0:
C	Priest/Discipline	head=94,100s4,88s3,74,74s	neck=100,88,72,63,40	shoulder=100s4,86,92,83s3,68	back=100,61,50,40,45,46	chest=94,100s4,79s,64,84s3	wrist=100s4,84s3,66,49s,52s	hands=100s4,83s3,123,97,70	waist=100s4,92,79s3,98,65	legs=95s3,100s4,102,92,74	feet=100s4,84,73s3,60,88	finger=100,92,80,71,97,69	main=100,93,93,68,56	off=72,70,100,69,51	ranged=93,100,100,99,80
N	Priest/Holy	25	25	0	head=3:22844,3	neck=13:1249058,13	shoulder=2:	back=8:13746,3;20014,3	chest=19:13917,7;13941,6	wrist=19:23802,9;1248498,3	hands=18:13948,11;1254767,3	legs=10:1254767,6	feet=17:20024,4;1254767,4;1328948,4	main=23:1248757,22	off=7:1219579,7	ranged=0:
C	Priest/Holy	head=95,100s5,86s4,75s,74	neck=100,63,40,36,72	shoulder=100s5,87,94,80s4,69	back=100,79,38,61,45	chest=62,65s5,100,52s,43	wrist=100s5,81s4,67,50s,53s	hands=100s5,81s4,125,98,71	waist=100s5,94,77s4,99,66	legs=97s5,100,91s4,90,73	feet=100s5,85,70s4,89,86s	finger=100,92,80,64,53	main=100,93,68,56,55	off=100,96,97,71,71	ranged=100,93,100,99,80
N	Shaman/Enhancement	25	25	0	head=15:22840,15	neck=15:1249019,14	shoulder=5:	back=21:1219587,17;13882,3	chest=25:20025,6;13941,13	wrist=22:20010,8;13939,7;1220624,5	hands=23:20013,12;13948,8	legs=22:22840,15	feet=23:20023,10;1328948,7	main=24:20034,23	off=0:	ranged=0:
C	Shaman/Enhancement	head=91s5,77,100,92,82	neck=87,70,100,58,73	shoulder=87s5,100s5,127,87,91	back=100,112,112,117,101	chest=87s5,100,74,98s,81	wrist=100s5,117,112,107,100	hands=100s5,84s5,102s,86,86s	waist=100s5,87s,82,80,80	legs=62,100,100s,99,94s	feet=100s,76s5,75s,76,75s	finger=46,100,50,71,61	main=100,84,95,70,84	off=100,86,98,80,79
N	Shaman/Elemental	25	25	0	head=7:22844,7	neck=9:1249057,9	shoulder=3:	back=5:	chest=22:1254770,11;1254767,10	wrist=17:1220624,16	hands=20:1254770,9;13948,4;1254767,3	legs=22:1254770,11;1254767,7;22844,3	feet=22:1254767,9;1254770,9;1328948,4	main=21:1248805,18;1219580,3	off=7:1219579,3	ranged=0:
C	Shaman/Elemental	head=100s5,89,95,90s,89s4	neck=59,81,100,34,30	shoulder=85s5,100s2,80,71,66	back=100,103,93,25,75	chest=62,92s5,100s4,90,68	wrist=100s5,90,99s4,110,32	hands=100s5,67,102s,110,86	waist=100s5,133,110,76,78s	legs=100,78s5,79,76,75	feet=100s5,52,79s,73,47	finger=41,100,73,97,69	main=77,100,55,53,49	off=72,72,85,100,42
N	Shaman/Restoration	25	25	0	head=8:22844,5;15404,3	neck=14:1249058,14	shoulder=3:	back=10:20014,5;7771,3	chest=17:13917,6;20028,4;1254770,4	wrist=12:23802,11	hands=17:13948,6;1254767,5;1254770,5	legs=15:1254767,7;1254770,4	feet=18:1254767,7;1254770,5;1328948,3	main=18:1248757,18	off=6:1219579,6	ranged=0:
C	Shaman/Restoration	head=100,60,46,53,46	neck=100,86,71,47,36	shoulder=81,95s5,100,83s2,88s	back=100,79,64,42,35	chest=86,73,100s5,71,70s	wrist=100,79s5,79,61,50s	hands=94s5,100,91,95,96	waist=73s5,100,92,63,57s	legs=100,84s5,78,88,64s	feet=100s5,94s2,86,105,80	finger=100,83,93,83,66	main=100,66,52,53,108	off=66,100,55,66,62
N	Mage/Arcane	25	25	0	head=14:22844,14	neck=15:1249057,15	shoulder=3:	back=7:20014,4	chest=23:1254770,13;13917,3;20028,3	wrist=20:1220624,17	hands=23:1254770,14;13948,7	legs=18:22844,12;1254770,4	feet=24:1254770,11;1328948,10	main=26:1248805,21;1219580,4	off=7:1219579,7	ranged=0:
C	Mage/Arcane	head=100s6,81,93,85s2,84s	neck=73,100,44,74,34	shoulder=86s6,100,101,86s2,87	back=100,108,99,29,82	chest=99,100s6,95,88,88s	wrist=100s6,107,85s2,83,75s	hands=100s6,116s,97,91,86	waist=80s6,100,88,58,74	legs=100s6,96,93,82s2,82	feet=100s6,91s,68,66,66s	finger=97,50,72,100,70	main=28,68,84,100,57	off=90,100,70,59,51	ranged=99,100,94,96,98
N	Mage/Fire	25	25	0	head=10:22844,9	neck=10:1249057,10	shoulder=1:	back=5:13746,3	chest=19:1254770,8;13917,4;1254767,4	wrist=16:1220624,12	hands=20:13948,8;1254770,6;1254767,5	legs=18:1254767,8;22844,6;1254770,4	feet=22:1254770,10;1328948,6;1254767,4	main=23:1248805,19;1219580,4	off=5:1219579,5	ranged=0:
C	Mage/Fire	head=96s5,89,100,98s4,86s	neck=73,84,100,44,33	shoulder=74s5,62,100,102,102s4	back=100,110,103,25,78	chest=100,82,61,95,89	wrist=100s5,91s5,130,128s4,90s	hands=100s5,91s5,131s,112,103	waist=100,72s5,65s5,59,76	legs=94s5,100,78s5,96,95s4	feet=100s5,76,98s,74,70	finger=90,42,92,100,69	main=68,100,68,82,48	off=100,61,57,55,44	ranged=98,100,97,86,79
N	Mage/Frost	25	25	0	head=7:22844,7	neck=10:1249057,10	shoulder=0:	back=6:13746,3	chest=18:13917,5;1254767,3;1254770,3	wrist=17:1220624,9;13822,6	hands=16:1254770,8;1254767,4	legs=17:1254767,7;22844,4;1254770,3	feet=20:1328948,9;1254770,4;1254767,3	main=22:1248805,16;1219580,3;1248757,3	off=4:1219579,4	ranged=0:
C	Mage/Frost	head=89,100,96s5,98s4,86s	neck=87,100,52,75,39	shoulder=65s5,100,76s5,63,90	back=100,110,103,25,78	chest=100,61,86,95,89	wrist=100s5,130,128s4,90s,111s	hands=100s5,91s5,131s,112,109	waist=72s5,100,65s5,59,75	legs=94s5,100,96,95s4,83	feet=100s5,74,71s5,98s,70	finger=93,44,69,100,94	main=67,82,100,99,48	off=100,71,88,53,50	ranged=95,100,97,94,76
N	Warlock/Affliction	25	25	0	head=16:22844,16	neck=20:1249057,20	shoulder=3:22597,3	back=8:20014,5	chest=25:1254770,23	wrist=21:1220624,20	hands=24:1254770,21;1254767,3	legs=22:1254770,12;22844,8	feet=24:1254770,14;1328948,8	main=24:1219580,14;1248805,10	off=3:1219579,3	ranged=0:
C	Warlock/Affliction	head=89,100,119s,101s3,81s	neck=51,88,100,65,31	shoulder=100,89,120,113s3,102	back=100,117,110,63,100	chest=100,79,79,73,71	wrist=42,100,108s3,71s,90s2	hands=100,99s,87,75,74	waist=100,91,63,79,70	legs=100,82,79,82s3,67	feet=100,91,0,115,113s	finger=83,95,37,100,83	main=100,77,83,78,63	off=70,100,69,60,118	ranged=96,100,94,94,78
N	Warlock/Demonology	25	25	0	head=8:22844,8	neck=12:1249057,12	shoulder=0:	back=9:13746,4	chest=21:1254770,15;1254767,5	wrist=18:1220624,15	hands=24:1254767,10;1254770,5;13948,4	legs=21:1254767,11;1254770,8	feet=26:1328948,9;1254767,8;13890,3	main=22:1248805,15;1219580,7	off=3:1219579,3	ranged=0:
C	Warlock/Demonology	head=87,100,122s,102s3,81s	neck=100,82,71,172,132,62	shoulder=96,100,52,120,111s3	back=100,120,110,72,74	chest=100,56,81,74,73	wrist=91,91s3,100s3,58,0	hands=73,79s3,100,100s,87	waist=100,85s3,91,64,80	legs=82,100,83,79,83s3	feet=100,99,89,116,116s	finger=86,79,34,100,78	main=100,62,78,56,47	off=67,100,45,39,39	ranged=96,100,94,94,85
N	Warlock/Destruction	25	25	0	head=10:22844,9	neck=8:1249057,8	shoulder=0:	back=7:13746,4	chest=24:1254770,11;1254767,8	wrist=15:1220624,11	hands=21:1254767,9;1254770,7;13948,4	legs=21:1254770,9;1254767,7;22844,3	feet=22:1254767,9;1328948,5;1254770,4	main=19:1248805,16;1219580,3	off=2:	ranged=0:
C	Warlock/Destruction	head=76,100,85,101s,83s4	neck=100,69,61,174,129	shoulder=95,100s4,93,52,112	back=85,88,100,94,54,85	chest=100,55,66,79,73	wrist=95s3,65,100s4,0,99	hands=100s3,97,74s4,128s,113	waist=100,86s3,81s4,63,80	legs=100,96,96s4,81,78	feet=100,91,60,115,113s	finger=86,75,34,100,75	main=80,100,73,35,59	off=81,100,69,60,60	ranged=96,100,94,94,85
N	Druid/Feral	25	25	0	head=9:15402,5	neck=17:1249059,13;1249019,3	shoulder=2:	back=16:1219587,12	chest=25:13941,9;20025,6;1254772,4	wrist=22:1217203,15;20011,3	hands=24:20012,14;13815,3	legs=22:1254772,8;15402,5;19057,4	feet=22:20023,7;13935,5;19057,3	main=21:20030,12;20034,7	off=1:	ranged=0:
C	Druid/Feral	head=100s4,82,84s4,71,72	neck=68,100,78,59,44	shoulder=100s4,96,92s4,102,86	back=87,100,80,72,69	chest=100,86s4,78s4,59s,69s	wrist=100s4,87s4,108,98,93	hands=79s4,100,66s4,67,72s	waist=100,69,66s,65,60	legs=100,80s4,89,69s,64s	feet=100s4,94,100s4,90s,88s	finger=88,100,64,64,73,68	main=100,95,75,75,69	off=100,32,29,22,25
N	Druid/Guardian	25	25	0	head=8:15400,3	neck=11:1249059,4;1249019,3;1249060,4	shoulder=3:	back=15:20015,6;13746,5;1219587,3	chest=23:19057,17;1254772,3	wrist=16:20011,7;1248665,5	hands=23:19057,16	legs=23:19057,17;1254768,3;1254772,3	feet=22:19057,16	main=21:20034,11;1248760,6;20030,3	off=0:	ranged=0:
C	Druid/Guardian	head=100s6,62,62,75,71s	neck=100,88,109,101,84	shoulder=100s6,67,75,73s,69	back=99,100,86,81,79	chest=100s6,59,66s,62s,60	wrist=100s6,83,84,82,81	hands=100s6,21,79,66s,72	waist=100s6,96,80,80,71s	legs=100s6,73,87,74,68s	feet=100s6,87,70s,78s,70s	finger=100,81,78,95,95,88	main=63,58,100,63,39	off=100,62,54,43,25
N	Druid/Balance	25	25	0	head=6:22844,6	neck=10:1249057,9	shoulder=0:	back=4:	chest=21:1254770,12;1254767,5	wrist=19:1220624,13	hands=22:1254770,11;1254767,4	legs=22:1254770,10;22844,5;1254767,4	feet=23:1254770,11;1254767,6	main=22:1248805,14;1219580,6	off=1:	ranged=0:
C	Druid/Balance	head=80,100s5,85,79s,69s3	neck=72,100,123,42,34	shoulder=82s5,100s2,72,75s3,47	back=100,107,103,25,33	chest=92s5,100s2,64,55,82	wrist=100s5,27,73s3,76,67	hands=100s5,84,70,68s,66	waist=100s5,88,114,109s3,59	legs=100,95s5,86,82,79	feet=100s5,69,73,73,71s	finger=93,44,64,100,71	main=65,69,100,56,49	off=100,85,60,57,43
N	Druid/Restoration	25	25	0	head=8:22844,4;15406,4	neck=15:1249058,15	shoulder=5:22596,3	back=6:20014,4	chest=17:13941,5;20025,3;1254767,3	wrist=17:23802,9;20009,5	hands=21:1254770,10;13948,5;1254767,4	legs=14:15406,5;22844,3;1254767,3	feet=20:1328948,12;20024,4	main=20:1248757,20	off=9:1219579,9	ranged=0:
C	Druid/Restoration	head=100,69s6,50s4,46,49	neck=100,63,73,40,36	shoulder=100s6,91s4,63,38,19	back=100,40,61,45,46	chest=90,100s6,64s,62,50	wrist=100s6,75,86,58s4,12	hands=100s6,66s4,83,73,68	waist=75s6,65,100,69,53s4	legs=100s6,97,81s,80s4,66	feet=100s6,64s4,89,63,61	finger=92,100,97,67,69	main=100,93,68,56,55	off=100,97,96,71,71
P7771	783		护甲 +10	附魔披风 - 初级防护	6345	273468			1
P7779	247	t	敏捷 +3	附魔护腕 - 初级敏捷		273470			2
P9783	464	f	秘银马刺	秘银马刺			7969	blacksmithing	3
P12460	664		瞄准镜（+7 伤害）	狙击瞄准镜			10548	engineering	4
P13661	856	t	力量 +5	附魔护腕 - 力量		273510			2
P13746	884	t	护甲 +60	附魔披风 - 强效防御		273518			2
P13815	1887	t	敏捷 +7	附魔手套 - 敏捷		273520			2
P13822	905	t	智力 +5	附魔护腕 - 智力		273522			2
P13882	849		敏捷 +3	附魔披风 - 次级敏捷	11206	273528			5
P13887	927	t	力量 +7	附魔手套 - 力量		273529			2
P13890	911	ft	移动速度略微提升	附魔靴子 - 初级速度		273530			2
P13898	803		灼热武器	附魔武器 - 烈焰	11207	273531			6
P13917	913	t	智力 +8	附魔胸甲 - 超强智力		273534			2
P13935	904	t	敏捷 +5	附魔靴子 - 敏捷		273537			2
P13939	927	t	力量 +7	附魔护腕 - 强效力量		273539			2
P13941	928	t	所有属性 +3	附魔胸甲 - 状态		273540			2
P13948	931	t	急速 +1%	附魔手套 - 初级加速		273544			2
P15397	1506		力量 +8	次级奥术融合			11645		7	1428,65.0,23.6,AH
P15400	1507		耐力 +8	次级奥术融合			11646		7	1428,65.0,23.6,AH
P15402	1508		敏捷 +8	次级奥术融合			11647		7	1428,65.0,23.6,AH
G15402	b	任务「贪婪圣典」· 玛瑟迪斯·火芒（燃烧平原）	Quest "Libram of Voracity" · Mathredis Firestar (Burning Steppes)	材料：贪婪圣典 1、黑钻石 1、鞭根块茎 4、精神水晶 4，外加 30 金；不用学任何专业	Mats: Libram of Voracity, Black Diamond, 4 Whipper Root Tuber, 4 Crystal Force, plus 30 gold; no profession needed	贪婪圣典（黑石深渊 / 西瘟疫之地 / 费伍德等地怪物掉）、黑钻石（黑石深渊的怪掉）都不绑定，拍卖行能买	The libram (drops in BRD, Western Plaguelands, Felwood...) and the Black Diamond (BRD mobs) are not bound, buy them on the AH	精神水晶（拾取绑定）先做前置：安戈洛马绍尔营地科琳 (41.8, 2.5) 交「能量水晶」四色各 7 块，再看北 / 东 / 西三座水晶塔，回她交「分析水晶塔」	Crystal Force (BoP) prereqs: J.D. Collie at Marshal's Refuge, Un'Goro (41.8, 2.5): "Crystals of Power" (7 of each color), visit the N / E / W pylons, then "Making Sense of It"	东部水晶塔 (77.3, 50.0) 交 10 绿 + 10 蓝能量水晶（安戈洛地上捡 / 怪掉），一次得 6 个精神水晶，够用	At the Eastern Crystal Pylon (77.3, 50.0) turn in 10 green + 10 blue Power Crystals (ground pickups / mob drops in Un'Goro): 6 Crystal Force, enough	鞭根块茎（拾取绑定）在费伍德翡翠圣地：联盟找阿拉珊蒂丝·银空 (54.2, 86.8)、部落找梅贝丝·河风 (46.8, 83.0)，先交「净化费伍德」15 颗血琥珀（北边铁木山洞约 57, 19 的曲木元素掉）	Whipper Root Tuber (BoP), Emerald Sanctuary, Felwood: Arathandris Silversky (54.2, 86.8, Alliance) / Maybess Riverbreeze (46.8, 83.0, Horde); first "Cleansing Felwood": 15 Blood Amber (Warpwood elementals, Irontree Cavern ~57, 19)	再跟她对话要塞纳里奥信标，带着它杀费伍德被腐化的怪掉被污染的灵魂碎片，6 个交「狩猎换药膏」换 2 瓶塞纳里奥植物药膏（可重复）	Then ask her for a Cenarion Beacon; with it, tainted Felwood mobs drop Corrupted Soul Shards: 6 shards = 2 Cenarion Plant Salve ("Salve via Hunting", repeatable)	被腐化的鞭根草（费伍德 40.2,85.2 / 34.1,60.3 / 43.0,46.9 / 40.7,19.2 / 50.6,18.2 / 49.4,12.2）：交 3 瓶药膏净化，再点它采块茎，一次随机几个，不够换下一株	Corrupted Whipper Root (Felwood 40.2,85.2 / 34.1,60.3 / 43.0,46.9 / 40.7,19.2 / 50.6,18.2 / 49.4,12.2): hand in 3 salves to cleanse it, then click it for a random handful of tubers; repeat at the next root	到燃烧平原找玛瑟迪斯·火芒 (65.0, 23.6) 交任务，奖励 5 选 1（力量 / 敏捷 / 耐力 / 智力 / 精神 +8），这里推荐敏捷；右键附到头部或腿部	Turn in to Mathredis Firestar in Burning Steppes (65.0, 23.6); pick 1 of 5 (+8 Str / Agi / Sta / Int / Spi), Agility here; use it on your head or legs
J15402	i:11737,11754	i:11737,11754	m:1449,41.8,2.5	m:1449,77.3,50.0	m:1448,54.2,86.8,A;1448,46.8,83.0,H	m:1448,54.2,86.8,A;1448,46.8,83.0,H	m:1448,40.2,85.2;1448,34.1,60.3;1448,43.0,46.9;1448,40.7,19.2;1448,50.6,18.2;1448,49.4,12.2	m:1428,65.0,23.6
K15402	30	11737,1,1;11754,1,1;11951,4,0;11563,4,0
P15404	1509		智力 +8	次级奥术融合			11648		7	1428,65.0,23.6,AH
P15406	1510		精神 +8	次级奥术融合			11649		7	1428,65.0,23.6,AH
P16623	1704		瑟银盾刺（20-30）	瑟银盾刺			12645	blacksmithing	3
P19057	8490		耐力 +5，护甲 +40	毛皮护甲片			15564	leatherworking	8
P20009	1884		精神 +9	附魔护腕 - 超强精神	16218	273546			9
P20010	1885		力量 +9	附魔护腕 - 超强力量	16246	273547			10
P20011	1886		耐力 +9	附魔护腕 - 超强耐力	16251	273548			9
P20012	8206		敏捷 +10	附魔手套 - 强效敏捷	16219	273549			11
P20013	8207		力量 +10	附魔手套 - 强效力量	16244	273550			12
P20014	1888		所有抗性 +5	附魔披风 - 强效抗性	16216	273551			13
P20015	1889		护甲 +70	附魔披风 - 超级防御	16224	273552			14	1450,48.2,40.1,AH
P20017	1886		耐力 +9	附魔盾牌 - 强效耐力	16217	273554			15	1457,61.0,17.7,A
P20020	929		耐力 +7	附魔靴子 - 强效耐力	16215	273555			9
P20023	1887		敏捷 +7	附魔靴子 - 强效敏捷	16245	273556			9
P20024	851		精神 +5	附魔靴子 - 精神	16220	273557			9
P20025	1891		所有属性 +4	附魔胸甲 - 强效属性	16253	273558			16
P20026	1892		+10 耐力	附魔胸甲 - 极效耐力	16221	273559			17	1452,61.2,37.2,AH
P20028	1893		智力 +10	附魔胸甲 - 极效智力	16242	273560			18
P20030	1896		武器伤害 +9	附魔双手武器 - 超强冲击	16247	273562			19
P20034	1900		十字军	附魔武器 - 十字军	16252	273566			20
P22596	2487		+5 暗影抗性	暗影黎明衬肩			18173		21	1420,83.3,68.1,AH
P22597	2486		+5 自然抗性	自然黎明衬肩			18172		21	1420,83.3,68.1,AH
P22599	2488		所有抗性 +5	多彩黎明衬肩			18182		22	1423,62.9,41.5,AH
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
P1213622	7646		神圣伤害 +20	附魔手套 - 神圣能量	233998	273594			1
P1217203	7656		+9 敏捷	附魔护腕 - 敏捷	235528	273597			1
P1219579	7661		+6 智力，+5 精神	附魔副手 - 智慧	274393	273600			1
P1219580	7662		+65 法术强度	附魔双手武器 - 法术冲击	274394	273601			1
P1219587	7667		+5 敏捷	附魔披风 - 敏捷	274399	273604			1
P1220624	7665		+16 法术强度	附魔护腕 - 强效法术能量	274401	273606			1
P1248498	8209		治疗法术 +16，伤害法术 +6	附魔护腕 - 次级治疗强度	249489	273615			1
P1248500	1887		敏捷 +7	附魔护腕 - 强效敏捷	249514	273616			1
P1248510	2618		敏捷 +15	附魔双手武器 - 次级敏捷	249511	273617			1
P1248665	8214		防御 +9	附魔护腕 - 超强偏斜	249539	273626			1
P1248757	8216		洞察	附魔武器 - 洞察	249479	273627			1
P1248760	8721		恢复	附魔武器 - 恢复	249480	273628			1
P1248805	8217		启示	附魔武器 - 启示	249481	273629			1
P1249019	856		力量 +5	附魔项链 - 力量	249496	273630			1
P1249057	8218		+6 法术强度	附魔项链 - 法术强度	249502	273631			1
P1249058	8219		治疗法术 +11，伤害法术 +4	附魔项链 - 治疗强度	249503	273632			1
P1249059	904		敏捷 +5	附魔项链 - 敏捷	249504	273633			1
P1249060	925		防御 +5	附魔项链 - 偏斜	249505	273634			1
P1254767	8489		法术强度 +5，护甲 +32	秘法厚重护甲片			252462	leatherworking	8
P1254768	8488		攻击强度 +8，护甲 +32	力效厚重护甲片			252463	leatherworking	8
P1254770	8492		法术强度 +6，护甲 +40	秘法毛皮护甲片			252487	leatherworking	8
P1254772	8491		攻击强度 +10，护甲 +40	力效毛皮护甲片			252488	leatherworking	8
P1328948	8737	f	移动速度提升	附魔靴子 - 速度	289560	289559			1
R1	world	配方来源待补（无限新配方）	Recipe source TBD (Forever new)
R2	trainer	附魔训练师	Enchanting trainer
R3	craft	制造：锻造	Crafted: Blacksmithing
R4	craft	制造：工程学	Crafted: Engineering
R5	world	野外 · 辛迪加刺客	World · Syndicate Assassin
R6	drop	黑石深渊 · 控火师罗格雷恩	Blackrock Depths · Pyromancer Loregrain
R7	quest	任务：贪婪圣典 · 玛瑟迪斯·火芒（燃烧平原）	Quest: Libram of Voracity · Mathredis Firestar (Burning Steppes)
R8	craft	制造：制皮	Crafted: Leatherworking
R9	world	世界掉落	World drop
R10	world	野外 · 逆风术士	World · Deadwind Warlock
R11	world	野外 · 雷加斯潜行者	World · Legashi Rogue
R12	drop	黑石塔下层 · 小怪	Lower Blackrock Spire · Trash mobs
R13	drop	沉没的神庙 · 小怪	Sunken Temple · Trash mobs
R14	vendor	商人 · 罗莱尔·冬歌	Vendor · Lorelae Wintersong
R15	vendor	商人 · 迈斯林迪尔	Vendor · Mythrin'dir
R16	drop	黑石塔 · 小怪	Blackrock Spire · Trash
R17	vendor	商人 · 琦亚	Vendor · Qia
R18	world	野外 · 血色巫术师	World · Scarlet Enchanter
R19	drop	黑石塔上层 · 小怪	Upper Blackrock Spire · Trash mobs
R20	world	野外 · 血色缚法者	World · Scarlet Spellbinder
R21	vendor	商人 · 银色黎明军需官哈萨娜	Vendor · Argent Quartermaster Hasana
R22	quest	任务：多彩黎明衬肩 · 军需官米兰达·布利洛克（东瘟疫之地）	Quest: Chromatic Mantle of the Dawn · Quartermaster Miranda Breechlock (Eastern Plaguelands)
R23	quest	任务：急速圣典 · 博学者莱德罗斯（厄运之槌）	Quest: Libram of Rapidity · Lorekeeper Lydros (Dire Maul)
R24	quest	任务：专注圣典 · 博学者莱德罗斯（厄运之槌）	Quest: Libram of Focus · Lorekeeper Lydros (Dire Maul)
R25	rep	声望：木喉要塞 尊敬 · 梅罗什（费伍德森林）	Reputation: Timbermaw Hold - Honored · Meilosh (Felwood)
R26	rep	声望：银色黎明 崇敬 · 银色黎明军需官哈萨娜（提瑞斯法林地）等 3 人	Reputation: Argent Dawn - Revered · Argent Quartermaster Hasana (Tirisfal Glades) +2
R27	rep	声望：木喉要塞 友善 · 梅罗什（费伍德森林）	Reputation: Timbermaw Hold - Friendly · Meilosh (Felwood)
]==],
}
