-- 自动生成：scripts/gi_forever_dungeon_guide.py ← static/data/forever/dungeon_guides.json（bis_wow tools/build_forever_dungeon_guides.py）⛔ 别手改
-- 客户端 1.60.1.70532 · 生成 2026-10-29
local _, ns = ...; ns = _G.GearInsightForever or ns
ns.DungeonGuideData = {
  ["City of Dalaran"] = {
    slug = "city-of-dalaran",
    n = "达拉然城",
    nEn = "City of Dalaran",
    lv = "28–33",
    status = {
      cn = "以上为测试服数据，开服可能调整。",
      en = "Beta data: things may change at launch.",
    },
    intro = {
      cn = "《无限》新地下城，五人本，28–33 级，在奥特兰克山脉的达拉然，入口是城外西北的下水道。先走下水道（墓穴骑士、隐藏首领琳），再进城里打五个首领，最后经传送门去紫罗兰城堡打大法师之影。测试服录像里墓穴骑士 → 奥术畸体顺序固定，之后城里四个先打谁都行。城里多数怪免疫奥术，构造体和元素免疫流血和中毒。",
      en = "A new five-player Forever dungeon for levels 28–33 in Dalaran, Alterac Mountains; the entrance is the sewer north-west of the city. First the sewers (the Grave Knight and the hidden boss Lyn), then five bosses in the city, then a portal to the Violet Citadel for the Shade of the Archmage. In beta footage the Grave Knight and the Arcane Anomaly come first; the next four city bosses can be done in any order. Many city monsters are immune to Arcane; constructs and elementals take no bleed or poison.",
    },
    key = {
      id = 277507,
      n = "达拉然下水道钥匙",
      nEn = "Dalaran Sewer Key",
      note = {
        cn = "钥匙是任务给的，不是掉落：两个阵营的钥匙任务都在城外湖边「大法师莫德拉的影像」处结束，她交「扰乱之心」时一起给「达拉然下水道钥匙」。队里有一个人带钥匙，全队都能进。",
        en = "The key comes from quests, not a drop: both factions' key quests end at the Image of Archmage Modera by the lake outside the city, who hands out the Dalaran Sewer Key with Heart of Disruption. One player with the key lets the whole group in.",
      },
    },
    entry = {
      {
        side = "A",
        quests = {
          {
            id = 92432,
            n = "令人担忧的请求",
            nEn = "An Alarming Request",
            tr = true,
          },
          {
            id = 92458,
            n = "扰乱之心",
            nEn = "Heart of Disruption",
            tr = true,
          },
          {
            id = 92459,
            n = "肯瑞托之友",
            nEn = "Friend of the Kirin Tor",
            tr = true,
          },
        },
        steps = {
          {
            cn = "南海镇「使者雅克」接「令人担忧的请求」，去达拉然城外洛丹米尔湖边找大法师莫德拉的影像。",
            en = "Emissary Jacques in Southshore gives An Alarming Request: go to the Image of Archmage Modera by Lordamere Lake outside Dalaran.",
          },
          {
            cn = "莫德拉的影像给「扰乱之心」（副本任务，打大法师之影拿奥术微粒）+ 下水道钥匙。",
            en = "She gives Heart of Disruption (a dungeon quest: the Arcane Mote from the Shade of the Archmage) and the sewer key.",
          },
          {
            cn = "交完「扰乱之心」接「肯瑞托之友」，把微粒交给紫罗兰城堡里的大法师塞林德拉。",
            en = "Then Friend of the Kirin Tor takes the mote to Archmage Celindra in the Violet Citadel.",
          },
        },
      },
      {
        side = "H",
        quests = {
          {
            id = 544,
            n = "入室偷窃",
            nEn = "Prison Break In",
            tr = true,
          },
          {
            id = 93680,
            n = "城市的钥匙",
            nEn = "Key to the City",
            tr = true,
          },
          {
            id = 545,
            n = "达拉然巡逻队",
            nEn = "Dalaran Patrols",
            tr = true,
          },
          {
            id = 92434,
            n = "血染街头",
            nEn = "Blood in the Streets",
            tr = true,
          },
          {
            id = 96984,
            n = "扰乱之心",
            nEn = "Heart of Disruption",
            tr = true,
          },
          {
            id = 97287,
            n = "精明的谈判",
            nEn = "Shrewd Negotiations",
            tr = true,
          },
        },
        steps = {
          {
            cn = "塔伦米尔「大法师沃迪恩·伍德格莱尔」接「入室偷窃」和「城市的钥匙」，都去洛丹米尔收容所：杀四个叛徒拿神器，两层楼的楼上「典狱官的箱子」里拿「肮脏的钥匙」。叛徒 5–10 分钟刷新，常有几队人排着等。",
            en = "Magus Wordeen Voidglare in Tarren Mill gives Prison Break In and Key to the City, both at the Lordamere Internment Camp: kill four traitors for their artifacts and take the Grimy Key from the Warden's Footlocker upstairs. The traitors respawn in 5–10 minutes and groups often queue for them.",
          },
          {
            cn = "接着「达拉然巡逻队」，再由「血染街头」带你从城北下水道走到莫德拉的影像。",
            en = "Then Dalaran Patrols, and Blood in the Streets leads you through the north sewers to the Image of Archmage Modera.",
          },
          {
            cn = "莫德拉的影像给「扰乱之心」+ 下水道钥匙；交完接「精明的谈判」，到大法师塞林德拉处结束。看守者贝瓦里尔的「石雕」不是钥匙前置。",
            en = "She gives Heart of Disruption and the sewer key; Shrewd Negotiations ends with Archmage Celindra. Keeper Bel'varil's Stone Tokens are not needed.",
          },
        },
      },
    },
    entryNote = {
      cn = "钥匙任务链按国际服测试服记录要 30 级接，副本自己的任务 24 级就能接。10-15 更新后部落仍能用钥匙进本，但这条链不再让部落在城里自由走动；肯瑞托声望只有联盟能涨（军需官卖 175 锻造 / 制皮 / 裁缝图纸，战袍要崇拜）。",
      en = "The key chain is level 30 in the international beta records; the dungeon's own quests start at 24. Since the 10-15 update the Horde can still enter with the key but no longer roam the city, and only the Alliance earns Kirin Tor reputation (quartermaster sells skill-175 smithing / leatherworking / tailoring patterns; tabard at Exalted).",
    },
    hidden = {
      boss = "lyn-the-ignored",
      n = "被无视的琳恩",
      nEn = "Lyn the Ignored",
      items = {
        {
          id = 276561,
          n = "黑色圣典",
          nEn = "Black Tome",
        },
        {
          id = 275989,
          n = "达拉然巨著",
          nEn = "Tome of Dalaran",
        },
      },
      steps = {
        {
          cn = "先打影牙城堡：大法师阿鲁高死后，拾取他房间桌上的「黑色圣典」。",
          en = "In Shadowfang Keep, after Archmage Arugal dies, loot the Black Tome on the table in his room.",
        },
        {
          cn = "拿到银松森林安伯米尔，后屋里的蓝色水晶「魔网节点」上使用，变成「达拉然巨著」（拾取后绑定、唯一）。",
          en = "Use it at the Leyline Focus, a blue crystal in a back room at Ambermill in Silverpine Forest: it becomes the Tome of Dalaran (soulbound, unique).",
        },
        {
          cn = "进达拉然城下水道，过了墓穴骑士，清掉东北边有摊位和一个粉色小召唤法阵的房间（不是墓穴骑士那个大法阵）。",
          en = "In the sewers past Atrexis, clear the north-east room with market stalls and a small pink summoning circle (not Atrexis's large one).",
        },
        {
          cn = "带着巨著的人点粉色法阵，琳从大圆形铁栅门里出来。",
          en = "The player carrying the tome clicks the circle and Lyn comes out of the large round grated door.",
        },
      },
      note = {
        cn = "有的攻略叫它「达拉然之书」，客户端官方名是「达拉然巨著」（物品 275989），黑色圣典（276561）也是客户端名；安伯米尔的「魔网节点」是暂译。⚠ 10-18 国服测试服服务器上查不到琳的三件掉落，国服是否开放、掉什么待确认。",
        en = "Some guides call it the Book of Dalaran; the client name is Tome of Dalaran (item 275989). ⚠ On 10-18 the CN beta server didn't know Lyn's three drops, so whether she and her loot are live there is unconfirmed.",
      },
    },
    bosses = {
      {
        key = "atrexis-the-grave-knight",
        n = "墓穴骑士阿特雷克斯",
        nEn = "Atrexis the Grave Knight",
        tr = true,
        hidden = false,
        where = {
          cn = "下水道 · 仪式法阵",
          en = "Sewers, ritual circle",
        },
        tips = {
          {
            cn = "他站在下水道的仪式法阵上，身边有肯瑞托死灵法师，先清掉。",
            en = "He stands at a ritual circle in the sewers with Kirin Tor Necromancers around him: clear them first.",
          },
        },
        ab = {
          {
            spell = 1303264,
            n = "邪恶狂怒",
            nEn = "Unholy Frenzy",
            icon = "spell_shadow_unholyfrenzy",
            cast = 0,
            flags = { "坦克", "魔法" },
            flagsEn = { "tank", "magic" },
            tip = {
              cn = "攻速提高 75%，持续 20 秒，是魔法效果：萨满净化术、牧师驱散魔法能驱掉。",
              en = "Attack speed +75% for 20 sec. Magic: Purge or Dispel Magic removes it.",
            },
          },
          {
            spell = 3391,
            n = "痛击",
            nEn = "Thrash",
            icon = "ability_ghoulfrenzy",
            cast = 0,
            flags = { "坦克" },
            flagsEn = { "tank" },
            tip = {
              cn = "不时多砍两下，坦克压力大，治疗盯紧。",
              en = "Now and then two extra swings: heavy hits on the tank.",
            },
          },
          {
            spell = 1303266,
            n = "亡者复生",
            nEn = "Raise Dead",
            icon = "spell_shadow_raisedead",
            cast = 0,
            flags = { "输出" },
            flagsEn = { "damage" },
            tip = {
              cn = "战斗中法阵周围不停起骷髅，血很薄，出来就清。",
              en = "Skeletons keep rising around the circle. They're weak: kill them as they come.",
            },
          },
          {
            spell = 0,
            n = "缴械",
            nEn = "Disarm",
            icon = "ability_warrior_disarm",
            cast = 0,
            flags = { "坦克" },
            flagsEn = { "tank" },
            tip = {
              cn = "坦克武器被下约 6 秒（测试服实测，客户端没有这个技能条目）。",
              en = "The tank loses the weapon for about 6 sec (beta observation).",
            },
          },
        },
        drops = {
          {
            id = 273036,
            n = "墓织护腕",
            nEn = "Graveweave Bindings",
            p = 35.3,
          },
          {
            id = 273032,
            n = "缚骨者的印记",
            nEn = "Bonebinder's Signet",
            p = 36,
          },
          {
            id = 273033,
            n = "墓刺连弩",
            nEn = "Gravespike Repeater",
            p = 28.8,
          },
        },
      },
      {
        key = "lyn-the-ignored",
        n = "被无视的琳恩",
        nEn = "Lyn the Ignored",
        tr = true,
        hidden = true,
        where = {
          cn = "下水道 · 东北房间（召唤）",
          en = "Sewers, north-east room (summoned)",
        },
        tips = {},
        ab = {
          {
            spell = 17228,
            n = "暗影箭雨",
            nEn = "Shadow Bolt Volley",
            icon = "spell_shadow_shadowbolt",
            cast = 0,
            flags = { "输出", "治疗" },
            flagsEn = { "damage", "healer" },
            tip = {
              cn = "对 30 码内所有人射暗影箭，全团掉血，治疗预读。",
              en = "Shadow bolts at everyone within 30 yards: group-wide damage.",
            },
          },
          {
            spell = 1304473,
            n = "荆棘诅咒",
            nEn = "Curse of Thorns",
            icon = "spell_shadow_antishadow",
            cast = 1.5,
            flags = { "诅咒" },
            flagsEn = { "curse" },
            tip = {
              cn = "施法 1.5 秒，诅咒 3 分钟：被诅咒的人攻击时会反伤自己，能解诅咒的马上解。",
              en = "1.5-sec cast, 3-min curse that hurts the victim when they attack. Decurse it.",
            },
          },
          {
            spell = 0,
            n = "骷髅",
            nEn = "Skeletons",
            icon = "spell_shadow_raisedead",
            cast = 0,
            flags = { "输出" },
            flagsEn = { "damage" },
            tip = {
              cn = "会起骷髅跟着打，出来就清。",
              en = "Skeletons rise beside her. Kill them.",
            },
          },
        },
        drops = {
          {
            id = 273054,
            n = "Cartilage Shapers",
            nEn = "Cartilage Shapers",
            p = 38.9,
          },
          {
            id = 273053,
            n = "Tendonscraper Dagger",
            nEn = "Tendonscraper Dagger",
            p = 18.5,
          },
          {
            id = 273055,
            n = "Bonepile Gaze",
            nEn = "Bonepile Gaze",
            p = 42.6,
          },
        },
      },
      {
        key = "arcane-anomaly",
        n = "奥术畸体",
        nEn = "Arcane Anomaly",
        tr = true,
        hidden = false,
        where = {
          cn = "城内 · 克拉苏斯平台",
          en = "The city, Krasus' Landing",
        },
        tips = {
          {
            cn = "近战是物理伤害，防战 / 防骑能格挡（测试服录像）。",
            en = "Its melee is physical, so shields block it (beta footage).",
          },
        },
        ab = {
          {
            spell = 1241501,
            n = "聚焦冲击",
            nEn = "Focal Blast",
            icon = "ability_mage_arcanesurge",
            cast = 3,
            flags = { "致命", "重点" },
            flagsEn = { "deadly", "important" },
            tip = {
              cn = "读条 3 秒后朝正前方放光束，持续 6 秒（每秒打 4 下）。一看到读条就离开它面前。",
              en = "After a 3-sec cast, a beam in front of it for 6 sec, four hits a second. Get out of its path as soon as the cast starts.",
            },
          },
          {
            spell = 1241506,
            n = "奥术箭",
            nEn = "Arcane Bolt",
            icon = "spell_nature_starfall",
            cast = 1.5,
            flags = { "坦克" },
            flagsEn = { "tank" },
            tip = {
              cn = "光束间隙对坦克读 1.5 秒的奥术箭。",
              en = "1.5-sec Arcane Bolt on the tank between beams.",
            },
          },
        },
        drops = {
          {
            id = 273031,
            n = "符文修补者的印戒",
            nEn = "Runemender's Seal",
            p = 29.7,
          },
          {
            id = 273034,
            n = "短暂护手",
            nEn = "Ephemeral Grips",
            p = 39.4,
          },
          {
            id = 273035,
            n = "扭曲法力链甲衫",
            nEn = "Mana-Warped Chain Shirt",
            p = 30.9,
          },
        },
      },
      {
        key = "arcanic-enigma",
        n = "奥术之谜",
        nEn = "Arcanic Enigma",
        tr = true,
        hidden = false,
        where = {
          cn = "城内",
          en = "The city",
        },
        tips = {
          {
            cn = "身边带两只「法力幻影」，先杀掉免得烧蓝（测试服录像）。",
            en = "Two Mana Phantoms come with it: kill them first so they don't burn mana (beta footage).",
          },
          {
            cn = "联盟任务「力量压倒一切」（暴风城 高阶巫师安德罗麦斯）要杀它。",
            en = "The Alliance quest Power Overwhelming (High Sorcerer Andromath, Stormwind) asks for its kill.",
          },
        },
        ab = {
          {
            spell = 1240869,
            n = "法力变形者",
            nEn = "Manamorph",
            icon = "spell_nature_wispsplode",
            cast = 1.5,
            flags = { "魔法", "重点" },
            flagsEn = { "magic", "important" },
            tip = {
              cn = "把一名玩家变成小动物 8 秒，是魔法效果，驱散掉。",
              en = "Turns a player into a critter for 8 sec. Magic: dispel it.",
            },
          },
          {
            spell = 1224125,
            n = "沉默",
            nEn = "Silence",
            icon = "spell_holy_silence",
            cast = 0,
            flags = { "治疗" },
            flagsEn = { "healer" },
            tip = {
              cn = "沉默 10 秒，治疗离它远点。",
              en = "Silence for 10 sec. Healers, keep your distance.",
            },
          },
          {
            spell = 0,
            n = "奥术法力怪",
            nEn = "Arcane Manalings",
            icon = "spell_arcane_arcane01",
            cast = 0,
            flags = { "输出" },
            flagsEn = { "damage" },
            tip = {
              cn = "不停召唤小奥术法力怪，用范围伤害清。",
              en = "Keeps calling small Arcane Manalings: use area damage.",
            },
          },
        },
        drops = {
          {
            id = 273045,
            n = "移形能量披风",
            nEn = "Drape of Shifting Energy",
            p = 31.4,
          },
          {
            id = 273044,
            n = "紫罗兰巫师的长袍",
            nEn = "Violet Sorcerer's Robes",
            p = 38.7,
          },
          {
            id = 273043,
            n = "法力集中魔杖",
            nEn = "Wand of Mana Concentration",
            p = 29.9,
          },
        },
      },
      {
        key = "unstable-sentinel",
        n = "不稳定的哨兵",
        nEn = "Unstable Sentinel",
        tr = true,
        hidden = false,
        where = {
          cn = "城内 · 商业区",
          en = "The city, Magus Commerce Exchange",
        },
        tips = {
          {
            cn = "坦克把它转向背对队伍，打坦克很疼，治疗盯紧（测试服录像）。",
            en = "Tank it facing away from the group; it hits the tank hard (beta footage).",
          },
        },
        ab = {
          {
            spell = 1241329,
            n = "故障",
            nEn = "Malfunction",
            icon = "spell_arcane_blast",
            cast = 2,
            flags = { "致命" },
            flagsEn = { "deadly" },
            tip = {
              cn = "读条 2 秒，然后 6 秒内每 2 秒对 25 码内所有人打奥术伤害。远程站 25 码外，近战读条时退出去。",
              en = "2-sec cast, then for 6 sec arcane damage to everyone within 25 yards every 2 sec. Ranged stay beyond 25 yards; melee step out during the cast.",
            },
          },
          {
            spell = 0,
            n = "愤怒的魔典",
            nEn = "Angry Tomes",
            icon = "inv_misc_book_06",
            cast = 0,
            flags = { "输出" },
            flagsEn = { "damage" },
            tip = {
              cn = "路上会有「愤怒的魔典」扑过来，开怪前先清干净。",
              en = "Angry Tomes come at you on the way: kill them before the pull.",
            },
          },
        },
        drops = {
          {
            id = 273046,
            n = "守护者双刃",
            nEn = "Guardian's Dualblade",
            p = 34.9,
          },
          {
            id = 273048,
            n = "折射鳞片护手",
            nEn = "Refractory Scaleguards",
            p = 31.9,
          },
          {
            id = 273047,
            n = "不稳定的结晶肩垫",
            nEn = "Unstable Crystalline Shoulderpads",
            p = 33.1,
          },
          {
            id = 273099,
            n = "蓝图：纺车",
            nEn = "Blueprint: Spinning Wheel",
            p = 8.4,
          },
        },
      },
      {
        key = "mana-devourer",
        n = "法力吞噬者",
        nEn = "Mana Devourer",
        tr = true,
        hidden = false,
        where = {
          cn = "城内 · 紫罗兰监狱门口",
          en = "The city, Violet Hold entrance",
        },
        tips = {
          {
            cn = "这一仗拼的是蓝量：全队被抽蓝、坦克身上还有持续伤害，蓝职业多带水。",
            en = "A race against your mana bar: bring water.",
          },
        },
        ab = {
          {
            spell = 1240750,
            n = "衰弱",
            nEn = "Debilitate",
            icon = "spell_shadow_chilltouch",
            cast = 2,
            flags = { "治疗" },
            flagsEn = { "healer" },
            tip = {
              cn = "读条 2 秒，抽 45 码内每人最多 200 点法力，蓝职业注意蓝量。",
              en = "2-sec cast: drains up to 200 mana from everyone within 45 yards.",
            },
          },
          {
            spell = 1240738,
            n = "吸取活力",
            nEn = "Drain Vitality",
            icon = "ability_druid_twilightswrath",
            cast = 0,
            flags = { "坦克", "魔法" },
            flagsEn = { "tank", "magic" },
            tip = {
              cn = "坦克身上的魔法减益，10 秒内每 2 秒奥术伤害，驱散掉。",
              en = "Magic debuff on the tank: arcane damage every 2 sec for 10 sec. Dispel it.",
            },
          },
          {
            spell = 0,
            n = "房间里的怪",
            nEn = "His room",
            icon = "ability_warrior_rallyingcry",
            cast = 0,
            flags = { "重点" },
            flagsEn = { "important" },
            tip = {
              cn = "开它时房间里还活着的怪会一起上（外服测试服录像里是半血时整屋冲上来），先把房间清干净。",
              en = "Everything still alive in his room joins the fight (in beta footage, at half health): clear the room first.",
            },
          },
        },
        drops = {
          {
            id = 273040,
            n = "吞噬者之脊",
            nEn = "Spine of the Devourer",
            p = 33.3,
          },
          {
            id = 273042,
            n = "法力鳞片便鞋",
            nEn = "Manascale Treads",
            p = 30.7,
          },
          {
            id = 273041,
            n = "滑行腰带",
            nEn = "Slitherwrap Girdle",
            p = 35.9,
          },
        },
      },
      {
        key = "fel-ancient",
        n = "邪能古树",
        nEn = "Fel Ancient",
        tr = true,
        hidden = false,
        where = {
          cn = "城中心 · 魔法屏障后",
          en = "City centre, behind a magic barrier",
        },
        tips = {
          {
            cn = "它在城中心的魔法屏障后面，屏障前有一群「充能树人」：先杀树人，再找屏障南边的「魔导师范西·古德布林格」对话撤掉屏障。",
            en = "He waits behind a magic barrier in the city centre with Suffused Treants in front: kill the treants, then talk to Magus Fansy Goodbringer just south of the barrier to bring it down.",
          },
          {
            cn = "树人能流血，但免疫自然伤害。",
            en = "The treants can bleed but take no Nature damage.",
          },
          {
            cn = "联盟任务「绿色样本」的花在这片广场的角落里。",
            en = "The Alliance quest A Green Sample's blossom is in the corners of this plaza.",
          },
        },
        ab = {
          {
            spell = 1240692,
            n = "邪能原木",
            nEn = "Fel Timbers",
            icon = "ability_smash",
            cast = 0,
            flags = { "中毒", "重点" },
            flagsEn = { "poison", "important" },
            tip = {
              cn = "藤蔓冲向一名玩家，打他身边 5 码内所有人，原地留毒雾 10 秒，马上走出毒雾。",
              en = "Vines run to a player, hit everyone within 5 yards, and leave poison fumes for 10 sec. Move out.",
            },
          },
          {
            spell = 1240687,
            n = "践踏",
            nEn = "Trample",
            icon = "spell_nature_natureswrath",
            cast = 0,
            flags = { "坦克", "输出" },
            flagsEn = { "tank", "damage" },
            tip = {
              cn = "践踏身边的人，近战别扎堆。",
              en = "Tramples players next to him: melee, don't bunch up.",
            },
          },
          {
            spell = 1240688,
            n = "纠缠",
            nEn = "Entangle",
            icon = "spell_nature_stranglevines",
            cast = 0,
            flags = { "魔法" },
            flagsEn = { "magic" },
            tip = {
              cn = "缠绕身边最多两名玩家 6 秒（客户端数值）并持续伤害，是魔法效果，驱散掉；圣骑士自由祝福也能解。",
              en = "Roots up to two nearby players for 6 sec (client value) with damage over time. Magic: dispel it, or Blessing of Freedom.",
            },
          },
        },
        drops = {
          {
            id = 273039,
            n = "枯叶草绳索",
            nEn = "Blightleaf Rope",
            p = 33.1,
          },
          {
            id = 273038,
            n = "堕落邪皮长袍",
            nEn = "Garb of Fallen Felbark",
            p = 31.3,
          },
          {
            id = 273037,
            n = "邪能树枝手臂",
            nEn = "Felbough Arm",
            p = 35.5,
          },
        },
      },
      {
        key = "shade-of-the-archmage",
        n = "大法师之影",
        nEn = "Shade of the Archmage",
        tr = true,
        hidden = false,
        where = {
          cn = "紫罗兰城堡（传送门）",
          en = "Violet Citadel (portal)",
        },
        tips = {
          {
            cn = "先在紫罗兰城堡脚下找大法师莫德拉对话，她为队伍打开「紫罗兰密室」传送门，进去就是他。",
            en = "Talk to Archmage Modera at the foot of the Violet Citadel: she opens the Portal to the Violet Chamber for the group.",
          },
          {
            cn = "两个阵营的「扰乱之心」都要他身上的奥术微粒。",
            en = "Both factions' Heart of Disruption need the Arcane Mote from him.",
          },
          {
            cn = "测试服录像里宝珠飞回时会在他身边 20 码炸一次，客户端技能说明里没有，待确认。",
            en = "Beta footage shows a 20-yard arcane burst when the orb returns; the client tooltip doesn't mention it, unconfirmed.",
          },
        },
        ab = {
          {
            spell = 1241523,
            n = "弹跳法力",
            nEn = "Bounding Mana",
            icon = "ability_mage_netherwindpresence",
            cast = 0,
            flags = { "重点", "魔法" },
            flagsEn = { "important", "magic" },
            tip = {
              cn = "宝珠飞向随机一名玩家再飞回来，路径上的人吃奥术伤害并沉默 6 秒：别站在他和被点的人中间。",
              en = "An orb flies to a random player and back; anyone in its path takes arcane damage and is silenced for 6 sec. Don't stand between him and that player.",
            },
          },
          {
            spell = 1303598,
            n = "群体变形",
            nEn = "Mass Polymorph",
            icon = "spell_nature_doublepolymorph2",
            cast = 1.5,
            flags = { "重点" },
            flagsEn = { "important" },
            tip = {
              cn = "蓝打空时全队变形 8 秒，然后引导唤醒回蓝，趁这时候爆发。",
              en = "When his mana runs out he polymorphs the whole group for 8 sec, then channels Evocation: burst him then.",
            },
          },
          {
            spell = 1303350,
            n = "减速",
            nEn = "Slow",
            icon = "spell_nature_slow",
            cast = 0,
            flags = { "重点" },
            flagsEn = { "important" },
            tip = {
              cn = "身边所有人 3 秒内攻击和施法慢 30%，移动慢 70%。",
              en = "Slows everyone near him for 3 sec: attacks and casts 30% slower, movement 70% slower.",
            },
          },
          {
            spell = 0,
            n = "别出房间",
            nEn = "Stay in the room",
            icon = "spell_arcane_blink",
            cast = 0,
            flags = { "致命" },
            flagsEn = { "deadly" },
            tip = {
              cn = "战斗中有人离开房间，他会回满血重置。",
              en = "If anyone leaves the room mid-fight, he resets to full health.",
            },
          },
        },
        drops = {
          {
            id = 273052,
            n = "沉重宝珠",
            nEn = "Ponderous Orb",
            p = 26.4,
          },
          {
            id = 273051,
            n = "紫罗兰巫师的衬肩",
            nEn = "Violet Sorcerer's Mantle",
            p = 35.1,
          },
          {
            id = 273049,
            n = "大法师的多面坠饰",
            nEn = "Archmagister's Faceted Pendant",
            p = 37.9,
          },
          {
            id = 273103,
            n = "蓝图：奥术回收器",
            nEn = "Blueprint: Arcane Salvager",
            p = 7.5,
          },
        },
      },
    },
    sets = {
      {
        id = 2134,
        n = "紫罗兰巫师的法衣",
        nEn = "Violet Sorcerer's Vestments",
        pieces = {
          {
            id = 273051,
            n = "紫罗兰巫师的衬肩",
            nEn = "Violet Sorcerer's Mantle",
            from = "大法师之影",
            fromEn = "Shade of the Archmage",
          },
          {
            id = 286988,
            n = "紫罗兰巫师的护腿",
            nEn = "Violet Sorcerer's Leggings",
            from = "副本内任意怪",
            fromEn = "Any enemy in the dungeon",
          },
          {
            id = 286987,
            n = "紫罗兰巫师的凉鞋",
            nEn = "Violet Sorcerer's Sandals",
            from = "副本内任意怪",
            fromEn = "Any enemy in the dungeon",
          },
          {
            id = 286989,
            n = "紫罗兰巫师的裹手",
            nEn = "Violet Sorcerer's Wraps",
            from = "副本内任意怪",
            fromEn = "Any enemy in the dungeon",
          },
          {
            id = 273044,
            n = "紫罗兰巫师的长袍",
            nEn = "Violet Sorcerer's Robes",
            from = "奥术之谜",
            fromEn = "Arcanic Enigma",
          },
        },
        bonus = {
          {
            k = 2,
            t = "+5 奥术抗性。",
            tEn = "+5 Arcane Resistance.",
          },
          {
            k = 3,
            t = "+10 精神。",
            tEn = "+10 Spirit.",
          },
          {
            k = 4,
            t = "伤害性法术有几率使你在施法时仍保持15%的法力值恢复速度，持续15秒。在据点或城市区域时，该效果提供的法力值恢复量加倍。",
            tEn = "Chance on damaging spell to allow 15% of your Mana regeneration to continue while casting for 15 sec. This Mana Regeneration is doubled in Strongholds and Cities.",
          },
          {
            k = 5,
            t = "伤害性法术有几率召唤一个奥术元素助你作战。",
            tEn = "Chance on damaging spell to summon an Arcane elemental to aid you in combat.",
          },
        },
      },
    },
    bp = {
      {
        id = 273099,
        n = "蓝图：纺车",
        nEn = "Blueprint: Spinning Wheel",
        from = "不稳定的哨兵",
        fromEn = "Unstable Sentinel",
        p = 8.4,
      },
      {
        id = 273103,
        n = "蓝图：奥术回收器",
        nEn = "Blueprint: Arcane Salvager",
        from = "大法师之影",
        fromEn = "Shade of the Archmage",
        p = 7.5,
      },
    },
    notes = {
      {
        cn = "下水道小怪（测试服录像）：堕落战士会断筋，堕落守卫盾击晕 2 秒，堕落法师放寒冰箭；怪很密，拉到拐角打，别一次拉太多。",
        en = "Sewer trash (beta footage): fallen warriors Hamstring, fallen guards stun for 2 sec with Shield Bash, fallen mages cast Frostbolt. Packs are dense: pull them around corners.",
      },
      {
        cn = "城内小怪（测试服录像）：多数近战打奥术伤害，防战 / 防骑格挡不了、回怒回蓝也变差，多带水；幻象会开反射护盾，把怪拉出护盾再打；法力幻影烧蓝，先打断、先控。",
        en = "City trash (beta footage): most melee hits are arcane, so shields can't block them; bring water. Illusions put up a reflecting shield: pull mobs out of it. Mana Phantoms burn mana: interrupt and control them first.",
      },
      {
        cn = "首领位置名（克拉苏斯平台 / 商业区 / 紫罗兰监狱）取自测试服录像小地图，NPC 和物件名多为暂译，以游戏内为准。",
        en = "Boss locations are read from the minimap in beta footage.",
      },
      {
        cn = "免疫：城里很多怪免疫奥术；构造体和元素免疫流血和中毒（扫击、撕扯、撕裂、盗贼毒药、毒蛇钉刺都没用）。暴雪开发者 10-08 官方播客说奥术免疫是故意的。",
        en = "Immunities: many city monsters take no Arcane; constructs and elementals take no bleed or poison (Rake, Rip, Rend, rogue poisons, Serpent Sting). A Blizzard developer said on the 10-08 official podcast that the arcane immunity is intended.",
      },
      {
        cn = "部落「力量之源」要 6 个开裂的哨兵核心，不共享，一趟只有 12–15 个碎裂的哨兵，五人队要刷两三趟。",
        en = "The Horde quest Source of Power needs 6 Cracked Sentry Cores each, not shared; a run has only 12–15 Fragmented Sentries, so a group of five needs two or three runs.",
      },
    },
  },
}
