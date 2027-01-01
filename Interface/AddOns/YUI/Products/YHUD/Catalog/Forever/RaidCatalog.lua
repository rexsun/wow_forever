local YUI = _G.YUI
local YHUD = YUI and YUI.YHUD
if not YHUD or YUI.IsForever ~= true or YHUD.RaidCatalog then return end

-- Target wowf 1.60.1.71346. IDs in related/effect fields are evidence only.
-- A spell with multiple audiences retains one setting per audience and edge.
-- 深穴只展示部分首领，最终首领必须显式标记，不能按列表末位推断。
-- first/times 按预计生效时间计。intervals 按轮次循环，observedPeriod
-- 只在确认本次事件后外推一次。阶段信号可以替换开场估计。
local raids = {
    { map = 3052, players = 10, bosses = {
        -- 仅在已覆盖本人减益的实战日志均指向怪物来源时采用来源过滤。
        -- 新增本人减益要一起复核。日志来源不保证与原生光环标记一致。
        { boss = 3489, externalDebuffs = true, items = {
            { key = "blight", category = "debuff", id = 1292328, icon = 5764924, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "guide", throttle = 2 },
            { key = "fixate", category = "fixate", id = 1308207, icon = 841383, kind = "aura", source = "aura", who = "ALL", castTarget = true, targetIcon = true,
              audio = true, visual = true, status = "base", level = "guide", throttle = 0 },
            { key = "cocoon", category = "rescue", id = 1308194, icon = 237430, kind = "alert", source = "cast", who = "D", castTarget = true,
              audio = true, visual = true, status = "add", level = "log", edge = "success" },
            { key = "pierce", category = "tankBuster", id = 1292327, icon = 2027944, kind = "cast", source = "cast", who = "TH", castTarget = true,
              audio = true, visual = true, status = "add", level = "log", duration = 2 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
        }, timers = {
            { key = "pierce", id = 1292327, icon = 2027944, itemKey = "pierce",
              first = 12.8, duration = 2, offset = 2, observeEdge = "start",
              observedPeriod = 15, tolerance = 3.5, window = 3, repeatEarly = 2, repeatLate = 3, repeatDigit = .85, afterBlightDigit = 2.2 },
            { key = "fixate", id = 1308207, icon = 841383, itemKey = "fixate",
              first = 1, duration = 1, offset = 1, observeEdge = "start",
              period = 21, cancelIDs = { 1308194 } },
            { key = "blight", id = 1292328, icon = 5764924, itemKey = "blight",
              first = 20.6, duration = 0, observeEdge = "success",
              period = 25.6 },
        } },
        { boss = 3486, items = {
            { key = "rescue", category = "rescue", id = 1301177, icon = 132852, kind = "alert", source = "derived", who = "D",
              audio = true, visual = true, status = "add", level = "log", edge = "otherAuraAdded", peerAuraIDs = { 1301177 } },
            { key = "totems", category = "adds", id = 1298801, icon = 135825, kind = "alert", source = "cast", who = "D",
              audio = true, visual = true, status = "add", level = "log", edge = "success",
              castIDs = { 1298801, 1302496 }, smallText = true, duration = 2.5, dedupe = 4 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
        }, timers = {
            { key = "totems", id = 1298801, icon = 135825, itemKey = "totems",
              first = 13.8, duration = 0, observeEdge = "success", openingDelay = 5.5,
              totemLead = 3, totemTail = 8, period = 45.4, anchorIDs = { 1302496 }, anchorDelay = 61.5, waveTolerance = 10 },
            { key = "chain", id = 1302131, icon = 136015, category = "spread", resolveIcon = true,
              first = 5.5, firstWindow = 1.1, duration = 0, observeEdge = "start", observedPeriod = 13.5, window = 2,
              repeatEarly = 1.5, repeatLate = 2.5, roundPreview = { midpoint = true } },
        } },
        { boss = 3491, externalDebuffs = true, items = {
            { key = "snowdrift", category = "ground", id = 1305338, icon = 135857, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 3 },
            { key = "squall", category = "avoid", id = 1302882, icon = 136213, kind = "ring", source = "cast", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", edge = "channel", duration = 10, impactDelay = 1 },
            { key = "snowball", category = "target", id = 1302770, icon = 135842, kind = "alert", source = "cast", who = "ALL", castTarget = true, targetIcon = true,
              audio = true, visual = true, status = "add", level = "log", personal = true, smallText = true, duration = 1.5, dedupe = 3,
              relatedCastIDs = { 1302766 } },
            { key = "cold", category = "debuff", id = 1302609, icon = 135834, kind = "aura", source = "aura", who = "T",
              audio = false, visual = true, visualOnly = true, status = "add", level = "log", throttle = 0 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
            { key = "slam", category = "tankBuster", id = 1302623, icon = 135853, kind = "timeline", source = "timeline", who = "TH", castTarget = true,
              audio = false, visual = false, visualOnly = true, status = "add", level = "log" },
            { key = "cue1302623", category = "tankBuster", id = 1302623, icon = 135853, kind = "alert", source = "cast", who = "TH",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "squall", id = 1302882, icon = 136213, itemKey = "squall",
              first = 38.5, firstWindow = 5.5, window = 5.5, calibratedWindow = 1, duration = 0, observeEdge = "channel",
              observedPeriod = 51, forecastLimit = 5, tolerance = 12,
              firstEarly = 6.5, firstLate = 5.5, refinedEarly = 2, refinedLate = 2 },
            { key = "snowball", id = 1302770, icon = 135842, itemKey = "snowball",
              first = 15.5, duration = 0, observeEdge = "start", snowRepeat = 22.25, anchorIDs = { 1302882 }, anchorEdge = "channel", anchorDelay = 18.2 },
            -- 单独开关和职责统一由上方 slam 设置决定，时间轴总开关仍然生效。
            { key = "slam", id = 1302623, icon = 135853, itemKey = "slam",
              first = 8, duration = 0, observeEdge = "start", observedPeriod = 9.7,
              slamTail = 2.5,
              anchorIDs = { 1302882 }, anchorEdge = "channel", anchorDelay = 12.1 },
        } },
        { boss = 3483, items = {
            { key = "power", category = "buff", id = 1293537, icon = 136115, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", relatedCastIDs = { 1311134 }, throttle = 0 }, -- 强化效果，实际光环为 DEBUFF。
            { key = "tears", category = "summon", id = 1293400, icon = 136018, kind = "alert", source = "cast", who = "T",
              audio = true, visual = false, audioWho = "T", tankOnly = true, status = "add", level = "log", edge = "success", effectIDs = { 1293401 } },
            { key = "flood", category = "aoe", id = 1293569, icon = 135848, kind = "cast", source = "cast", who = "H",
              audio = true, visual = true, status = "add", level = "guide", duration = 2 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "guide" },
        }, timers = {
            { key = "power", id = 1311134, icon = 136115, itemKey = "power",
              first = 10.5, duration = 0, observeEdge = "start", observedPeriod = 30.3, forecastLimit = 10, stopAt = 300 },
            { key = "tears", id = 1293400, icon = 136018, itemKey = "tears",
              first = 30, duration = 0, observeEdge = "success", observedPeriod = 40,
              roundPreview = { digitShift = .6, tail = 2 } },
            { key = "enrage", icon = 134376, category = "enrage",
              first = 300, duration = 0, observeEdge = "success" },
            { key = "flood", id = 1293569, itemKey = "flood",
              first = 23, firstWindow = 2.5, duration = 0, observeEdge = "start", observedPeriod = 26.8, window = 4,
              firstEarly = 2.5, firstLate = 2.5, repeatEarly = 3, repeatLate = 5, refinedEarly = 1.5, refinedLate = 1.5, floodClock = true },
        } },
        { boss = 3484, items = {
            { key = "wounds", category = "debuff", id = 1303673, icon = 132093, kind = "aura", source = "aura", who = "T",
              audio = true, visual = true, status = "base", level = "guide", throttle = 0 },
            { key = "swap", category = "tankSwap", id = 1303673, icon = 132093, kind = "aura", source = "otherTank", who = "T",
              audio = true, visual = true, status = "add", level = "guide", throttle = 0 },
            { key = "unstable", category = "ground", id = 1306262, icon = 5927652, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 5 },
            { key = "expulsion", category = "move", id = 1305127, icon = 134567, kind = "alert", source = "timer", who = "ALL",
              audio = true, visual = true, status = "base", level = "guide", lead = 6, castIDs = { 1305127 } },
            { key = "pulse", category = "aoe", id = 1305867, icon = 132781, kind = "cast", source = "cast", who = "H",
              audio = true, visual = true, status = "add", level = "log", duration = 1.9 },
            { key = "breaker", category = "tankBuster", id = 1322304, icon = 135599, kind = "cast", source = "cast", who = "TH",
              audio = true, visual = true, status = "add", level = "log", duration = 1 },
            { key = "attunement", category = "avoid", id = 1304518, icon = 133255, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, audioWho = "T", status = "add", level = "guide", duration = 3 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
        }, timers = {
            { key = "pulse", id = 1305867, icon = 132781, itemKey = "pulse",
              first = 7.8, duration = 1.9, offset = 1.9, observeEdge = "start",
              intervals = { 12.15, 48.55 }, anchorIDs = { 1305127 }, anchorDelay = 8 },
            { key = "attunement", id = 1304518, icon = 133255, itemKey = "attunement",
              first = 33.2, duration = 3, offset = 3, observeEdge = "start",
              period = 60.7, anchorIDs = { 1305127 }, anchorDelay = 29.5 },
            { key = "breaker", id = 1322304, icon = 135599, itemKey = "breaker",
              first = 40.7, duration = 1, offset = 1, observeEdge = "start", earlyLead = 2,
              intervals = { 9.7, 9.7, 41.3 }, anchorIDs = { 1304518 }, anchorDelay = 7.6 },
            { key = "expulsion", id = 1305127, icon = 134567, itemKey = "expulsion", alertKey = "expulsion",
              first = 63.5, duration = 3, offset = 3, observeEdge = "start",
              period = 60.7 },
        } },
        { boss = 3487, externalDebuffs = true, items = {
            { key = "storm", category = "target", id = 1295651, icon = 135730, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", throttle = 2, relatedCastIDs = { 1296873 } },
            { key = "orb", category = "share", id = 1295752, icon = 135728, kind = "cast", source = "cast", who = "ALL", castTarget = true,
              audio = true, visual = true, status = "add", level = "log", duration = 3.5 },
            { key = "vulnerability", category = "debuff", id = 1298674, icon = 135736, kind = "aura", source = "aura", who = "ALL",
              audio = false, visual = true, visualOnly = true, status = "add", level = "log", throttle = 0 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1296945", category = "move", id = 1296945, icon = 1387356, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            -- 开场两颗和首次推进。实际放球按组续排，受限配对只接一格，镜像冲击不重排。
            { key = "orb", id = 1295752, icon = 135728, itemKey = "orb",
              first = 22.25, times = { 22.25, 43.6 }, window = 1.2, duration = 3.5, offset = 3.5, observeEdge = "start" },
            { key = "advance", id = 1296945, icon = 1387356, category = "move",
              first = 47, firstWindow = 4, duration = 0, observeEdge = "success" },
        } },
        { boss = 3485, items = {
            { key = "finale", category = "target", id = 1292397, ids = { 1292397, 1292407 }, icon = 1391776,
              kind = "aura", source = "aura", who = "ALL", audio = true, visual = true, status = "add", level = "log", throttle = 2 },
            { key = "attraction", category = "control", id = 1292375, ids = { 1292375, 1292376 }, icon = 135455,
              kind = "aura", source = "aura", who = "ALL", audio = true, visual = true, status = "add", level = "log", throttle = 2 },
            { key = "passion", category = "aoe", id = 1293180, icon = 136197, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", duration = 2 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1292375", category = "rescue", id = 1292375, icon = 135455, kind = "alert", source = "cast", who = "D",
              audio = true, visual = false, raidCue = true, peerAuraIDs = { 1292375, 1292376 }, status = "add", level = "log" },
        }, timers = {
            -- 按每波首个施放校验。另一个首领可晚数秒，不重置周期。
            { key = "finale", id = 1292397, icon = 1391776, itemKey = "finale",
              first = 16, period = 30.2, duration = 0, observeEdge = "success" },
            { key = "attraction", id = 1292375, icon = 135455, itemKey = "attraction",
              first = 25.4, period = 40.95, confirmedGap = 40.8, duration = 0, observeEdge = "success" },
        } },
        { boss = 3490, isFinal = true, items = {
            { key = "pool", category = "ground", id = 1305343, icon = 136163, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", throttle = 2 },
            { key = "strike", category = "debuff", id = 1292387, icon = 136168, kind = "aura", source = "aura", who = "ALL", castTarget = true, targetIcon = true,
              audio = false, visual = true, visualOnly = true, status = "add", level = "log", throttle = 0 },
            { key = "raven", category = "debuff", id = 1310753, ids = {1310753, 1308908}, icon = 136203, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", throttle = 3, lockThrottle = 5 },
            { key = "veil", category = "aoe", id = 1292989, icon = 136163, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", duration = 3, dedupe = 5 },
            { key = "barrage", category = "avoid", id = 1305053, icon = 136197, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", duration = 3 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1292753", category = "knockback", id = 1292753, icon = 132219, kind = "alert", source = "cast", who = "T",
              audio = true, visual = false, raidCue = true, prepareOnly = true, status = "add", level = "log" },
            { key = "cue1292836", category = "adds", id = 1292836, icon = 136116, kind = "alert", source = "cast", who = "D",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            -- 开场只预排一组。后续以当场笼罩或同一首领的连续读条校时，雕像不续排。
            { key = "kick", id = 1292753, icon = 132219, category = "tankBuster", resolveIcon = true,
              first = 15.7, duration = 0, observeEdge = "start", afterKick = 15.3, afterVeil = 37.5, laterKick = 20.5 },
            { key = "avatar", id = 1292836, icon = 136116, category = "adds", resolveIcon = true,
              first = 27.5, duration = 0, observeEdge = "success", onEvidence = true },
            { key = "fan", id = 1292396, icon = 236273, category = "aoe",
              first = 21.4, times = { 21.4, 46.7 }, firstWindow = 1, window = 1, duration = .5, offset = .5, observeEdge = "start",
              openingPair = 25.4, afterStrike = 44, nextFan = 30.6, fanPreview = 6 },
            { key = "veil", id = 1292989, icon = 136163, itemKey = "veil",
              first = 56, firstWindow = 9, duration = 3, offset = 3, observeEdge = "start", confirmedOpener = true, phaseOnly = true },
            { key = "barrage", id = 1305053, icon = 136197, itemKey = "barrage",
              first = 63.3, times = { 63.3, 69.4, 75.5 }, firstWindow = 9, window = 9, calibratedWindow = 1.5, duration = 3, offset = 3, observeEdge = "start" },
            { key = "raven", id = 1308908, icon = 136203, category = "avoid", resolveIcon = true,
              first = 33.7, times = {33.7, 59}, finalTimes = {34.4, 60.4, 87.2}, duration = 0, observeEdge = "success", onEvidence = true },
            { key = "weakness", id = 1292832, icon = 136116, category = "debuff", resolveIcon = true,
              first = 10, duration = 0, observeEdge = "success", onEvidence = true },
        } },
        { boss = 3488, items = {
            -- 两个印记可能同时落在一个人身上。1295809 是残火，不能作为本人点名。
            { key = "doom", category = "debuff", id = 1295704, icon = 136122, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", throttle = 2 },
            { key = "chaos", category = "debuff", id = 1295767, icon = 136203, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", throttle = 2 },
            { key = "slash", category = "aoe", id = 1295903, icon = 132338, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", duration = 1.5, dedupe = 3 },
            { key = "rain", category = "aoe", id = 1295719, icon = 136186, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", duration = 6, dedupe = 8 },
            { key = "portal", category = "summon", id = 1295984, icon = 136192, kind = "cast", source = "cast", who = "ALL",
              castIDs = { 1295984, 1296468, 1296469, 1301741, 1304890, 1304892 },
              audio = true, visual = true, audioWho = "TD", status = "add", level = "log", duration = 3, dedupe = 5 },
            { key = "cave", category = "control", id = 1295983, icon = 136025, kind = "cast", source = "cast", who = "ALL",
              audio = false, visual = true, visualOnly = true, status = "add", level = "log", duration = 4, dedupe = 5 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "enrage", category = "enrage", icon = 136224, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = false, visualOnly = true, status = "add", level = "guide" },
            { key = "cue1296016", category = "target", id = 1296016, icon = 136203, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, prepareOnly = true, status = "add", level = "log" },
            { key = "cue1296695", category = "interrupt", id = 1296695, icon = 136192, kind = "alert", source = "cast", who = "TD",
              audio = true, visual = false, raidCue = true, status = "add", level = "guide" },
        }, timers = {
            -- 挥砍只排到下一次可能命中。印记按两场击杀各轮的落点估计，雨按引导起点校准。
            { key = "slash", id = 1295903, itemKey = "slash", first = 12.35, firstWindow = .3,
              duration = 1.5, offset = 1.5, observeEdge = "start", observedPeriod = 17, window = 11.5, tolerance = 12,
              resumeBlocked = true, repeatEarly = 0, repeatLate = 5, estimateRange = true, slashDelay = .5, repeatDigit = .4, rainDigit = 1.1, blockedDigit = 1.1, betweenRainDigit = 1.15 },
            { key = "marks", id = 1296016, category = "target", icon = 136203, duration = 0, observeEdge = "success",
              afterRain = 6.75, shortGap = 40.1, shortLate = 1.5,
              first = 15.65, times = { 15.65, 55.85, 101, 141.1, 181.2, 227.9, 268.55, 309.1, 354.65, 396.55, 436.6, 480.3 },
              firstWindow = .4, window = 4, tolerance = 9 },
            { key = "rain", id = 1295719, itemKey = "rain", first = 30.85, firstWindow = 1,
              duration = .5, offset = .5, observeEdge = "start", period = 31.55, window = 2, tolerance = 4 },
            { key = "enrage", itemKey = "enrage", first = 510, duration = 0, observeEdge = "success" },
        } },
    } },
    { map = 2981, players = 20, bosses = {
        { boss = 3337, items = {
            { key = "wrath", category = "target", id = 1250387, icon = 252174, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "roots", category = "control", id = 1250381, icon = 136100, kind = "aura", source = "aura", who = "ALL",
              audio = false, visual = true, visualOnly = true, status = "base", level = "log", throttle = 2 },
            { key = "treants", category = "adds", id = 1250316, icon = 136062, kind = "cast", source = "cast", who = "D",
              audio = true, visual = true, status = "add", level = "log", edge = "channel", duration = 10 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
        }, timers = {
            { key = "treants", id = 1250316, itemKey = "treants",
              first = 20.5, duration = 0, observeEdge = "channel", period = 60.7, tolerance = 10 },
            { key = "roots", id = 1250381, itemKey = "roots",
              first = 48.9, duration = 0, observeEdge = "success", period = 60.7,
              anchorIDs = { 1250316 }, anchorEdge = "channel", anchorDelay = 28.5, tolerance = 10 },
            { key = "wrath", id = 1250387, itemKey = "wrath",
              first = 51.5, duration = 0, observeEdge = "success", period = 60.7,
              anchorIDs = { 1250316 }, anchorEdge = "channel", anchorDelay = 31.1, tolerance = 10 },
        } },
        { boss = 3338, items = {
            { key = "mist", category = "adds", id = 1315307, icon = 132331, kind = "alert", source = "timer", who = "D",
              audio = true, visual = true, status = "add", level = "log", lead = 5, smallText = true },
            { key = "blow", category = "knockback", id = 1306438, icon = 132219, kind = "alert", source = "timer", who = "T",
              audio = true, visual = true, status = "add", level = "log", lead = 5 },
            { key = "wail", category = "aoe", id = 1271848, icon = 136147, kind = "alert", source = "timer", who = "H",
              audio = true, visual = false, status = "add", level = "log", lead = 5 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
        }, timers = {
            { key = "mist", id = 1315307, icon = 132331, itemKey = "mist", alertKey = "mist",
              first = 33.3, period = 43.9, confirmedGap = 43.7, lead = 5, duration = 0, observeEdge = "success" },
            { key = "blow", id = 1306438, icon = 132219, itemKey = "blow", alertKey = "blow",
              first = 35, observedPeriod = 35, estimateNext = true, lead = 5, duration = 0, observeEdge = "success" },
            { key = "wail", id = 1271848, icon = 136147, itemKey = "wail", alertKey = "wail",
              first = 17, lead = 5, duration = 0, observeEdge = "success", firstEarly = 2, firstLate = 4,
              roundPreview = { opening = true, after = 17.5, low = 15.5, high = 21 } },
        } },
        { boss = 3345, items = {
            { key = "miasma", category = "debuff", id = 1298627, icon = 132103, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "scream", category = "aoe", id = 1263086, icon = 1035041, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", duration = 2 },
            { key = "screamPrep", category = "aoe", id = 1263086, icon = 1035041, kind = "alert", source = "timer", who = "H",
              audio = true, visual = true, status = "base", level = "log", lead = 6, soundLead = 5 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
            { key = "cue1287664", category = "burst", id = 1287664, icon = 136118, kind = "alert", source = "cast", who = "D",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "scream", id = 1263086, icon = 1035041, itemKey = "scream", alertKey = "screamPrep",
              first = 14, duration = 2, offset = 2, observeEdge = "start" },
            { key = "spit", id = 1263726, icon = 136016, category = "avoid", resolveIcon = true,
              first = 8.1, duration = 0, observeEdge = "start", observedPeriod = 17.5, window = 2.5, tolerance = 3.5,
              repeatEarly = 1.7, repeatLate = 1.9 },
            { key = "miasma", id = 1298627, itemKey = "miasma",
              first = 14.2, firstWindow = 2, duration = 0, observeEdge = "success" },
            { key = "returning", icon = 1035041, category = "timeline",
              first = 32.5, duration = 0, onEvidence = true },
        } },
        { boss = 3346, externalDebuffs = true, items = {
            { key = "soul", category = "target", id = 1269555, icon = 136163, kind = "ring", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", ids = { 1269555, 1286298, 1286299 }, duration = 5, throttle = 0 },
            { key = "mind", category = "debuff", id = 1289435, icon = 136183, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 2 },
            { key = "shriek", category = "interrupt", id = 1269546, icon = 237557, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", duration = 2 },
            { key = "souls", category = "adds", id = 1270498, icon = 4914679, kind = "alert", source = "derived", who = "D",
              audio = true, visual = true, status = "add", level = "log", edge = "addPresent", relatedCastIDs = { 1270498 },
              npcIDs = { 256819 }, npcNames = { "Fragmented Soul" } },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              targetIcon = true, targetDebuffs = { [1269404] = true },
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1269872", category = "aoe", id = 1269872, icon = 136163, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
            { key = "cue1269404", category = "tankBuster", id = 1269404, icon = 136197, kind = "alert", source = "cast", who = "TH",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "shriek", id = 1269546, itemKey = "shriek",
              first = 6.7, firstWindow = 1, duration = 0, observeEdge = "start",
              observedPeriod = 11.5, window = 4.5,
              roundPreview = { after = 8, low = 6.5, high = 10.5 } },
            { key = "haunt", id = 1269872, icon = 136163, category = "target", resolveIcon = true,
              first = 20.5, firstWindow = 2, duration = 0, observeEdge = "start", tetherReturn = 31.5 },
            { key = "souls", icon = 4914679, category = "adds",
              first = 5, duration = 0, onEvidence = true },
            { key = "tetherEnd", icon = 136163, category = "timeline",
              first = 30, duration = 0, onEvidence = true },
        } },
        { boss = 3344, items = {
            { key = "mycosis", category = "debuff", id = 1258971, icon = 134530, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "local", relatedCastIDs = { 1258747 }, throttle = 0 },
            { key = "breath", category = "debuff", id = 1258572, icon = 132098, kind = "aura", source = "aura", who = "T",
              audio = true, visual = true, status = "base", level = "local", mixedDebuffs = true, throttle = 0 },
            { key = "swap", category = "tankSwap", id = 1258572, icon = 132098, kind = "aura", source = "otherTank", who = "T",
              audio = true, visual = true, status = "base", level = "local", throttle = 0 },
            { key = "putrefaction", category = "move", id = 1258974, icon = 132108, kind = "ring", source = "bossAura", who = "ALL",
              audio = true, visual = true, status = "base", level = "local", unit = "boss1", duration = 8, helpful = true, castIDs = { 1258974 }, edge = "auraAdded" },
            { key = "scar", category = "debuff", id = 1258753, icon = 136182, kind = "aura", source = "aura", who = "ALL",
              audio = false, visual = false, visualOnly = true, status = "add", level = "local", mixedDebuffs = true, throttle = 3 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1258747", category = "dispel", id = 1258747, icon = 134530, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "putrefaction", id = 1258974, itemKey = "putrefaction",
              first = 26, firstWindow = 3, duration = 0, observeEdge = "channel", alsoAura = true,
              observedPeriod = 51.5, forecastLimit = 4, tolerance = 8, window = 3,
              firstEarly = 2, firstLate = 3, repeatEarly = 3.5, repeatLate = 2.5, rotClock = true },
            { key = "breath", id = 1258572, itemKey = "breath",
              rotEnd = true, confirmedGap = 18.2, cueLead = 2, breathTail = 3,
              first = 15.7, duration = 0, observeEdge = "success", observedPeriod = 18.5, window = 2.5,
              times = { 15.7, 34.7, 53, 71, 89, 107.5 } },
            { key = "fungus", id = 1258747, icon = 134530, category = "spread", resolveIcon = true,
              first = 10.8, firstWindow = 1, duration = 0, observeEdge = "success",
              fungusGap = 11.5, afterRot = 9, fungusMargin = 2, anchorIDs = { 1258974 }, anchorEdge = "channel", anchorDelay = 8.3, tolerance = 8 },
        } },
        { boss = 3339, items = {
            { key = "kindling", category = "debuff", id = 1290729, icon = 135802, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "felfire", category = "ground", id = 1313148, icon = 132107, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "guide", throttle = 3 },
            { key = "brand", category = "target", id = 1290793, icon = 135824, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "poison", category = "debuff", id = 1294208, icon = 136093, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 2 },
            { key = "curse", category = "debuff", id = 1313152, icon = 132098, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "guide", ids = { 1313152, 1313153 }, throttle = 1 },
            { key = "bloom", category = "debuff", id = 1313330, icon = 135939, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "guide", unverifiedIDs = { 1291383 }, throttle = 0 },
            { key = "avalanche", category = "knockback", id = 1291107, icon = 451165, kind = "cast", source = "cast", who = "ALL",
              audio = false, visual = false, status = "base", level = "guide" },
            { key = "boulder", category = "avoid", id = 1291080, icon = 135240, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", edge = "start", duration = 2, groupFirstOnly = true },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
        }, timers = {
            { key = "reinforcements", icon = 135825, category = "summon",
              first = 20, duration = 0, period = 60 },
            { key = "kindling", id = 1290729, itemKey = "kindling",
              first = 16.7, firstWindow = 5.2, duration = 0, observeEdge = "success" },
            { key = "boulder", id = 1291080, itemKey = "boulder",
              first = 17.5, duration = 0, observeEdge = "start", onEvidence = true, observedPeriod = 17.5, window = 3 },
            { key = "avalanche", id = 1291107, itemKey = "avalanche",
              first = 25.1, duration = 0, observeEdge = "start", onEvidence = true, observedPeriod = 25.1, tolerance = 4.5 },
        } },
        { boss = 3340, externalDebuffs = true, items = {
            { key = "ruin", category = "debuff", id = 1272973, icon = 132095, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "arrows", category = "ground", id = 1272606, icon = 132381, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", throttle = 3 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1272758", category = "target", id = 1272758, icon = 132381, kind = "alert", source = "cast", who = "ALL",
              audio = false, visual = false, raidCue = true, status = "add", level = "log" },
            { key = "cue1272771", category = "tankBuster", id = 1272771, icon = 132222, kind = "alert", source = "cast", who = "TH",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "ricochet", id = 1272758, icon = 132381, category = "spread", resolveIcon = true,
              first = 10.4, firstWindow = 2, duration = 0, observeEdge = "start", observedPeriod = 8.5, window = 2.5,
              cancelIDs = { 1272794 }, resumedPeriod = 10.7 },
            { key = "charged", id = 1272771, icon = 132222, category = "avoid", resolveIcon = true,
              first = 12.5, firstWindow = 2, duration = 0, observeEdge = "start", observedPeriod = 15.8, tolerance = 4.5, window = 3,
              cancelIDs = { 1272794 }, resumedPeriod = 16.5 },
            { key = "ruin", id = 1272973, itemKey = "ruin",
              first = 30, duration = 0, observeEdge = "success", onEvidence = true, observedPeriod = 30, window = 6,
              repeatEarly = 0, repeatLate = 5, ruinOpening = 13 },
        } },
        { boss = 3341, externalDebuffs = true, items = {
            { key = "moon", category = "debuff", id = 1271351, icon = 136057, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "guide", throttle = 0 },
            { key = "shadow", category = "debuff", id = 1271352, icon = 1392545, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "dispel", category = "dispel", id = 1271351, icon = 136057, kind = "alert", source = "timer", who = "H",
              audio = true, visual = true, status = "base", level = "log", lead = 8, soundLead = 5 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              targetIcon = true, targetDebuffs = { [1270650] = true, [1270651] = true },
              audio = false, visual = true, status = "base", level = "log" },
            { key = "starfall", category = "avoid", id = 1286114, icon = 236168, kind = "ring", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", duration = 2.5 },
            { key = "cue1288388", category = "knockback", id = 1288388, icon = 135753, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
            { key = "cue1293989", category = "move", id = 1293989, icon = 631503, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "moon", id = 1271351, icon = 136057, itemKey = "moon", alertKey = "dispel",
              first = 13.9, firstWindow = 1, duration = 1.5, offset = 1.5, observeEdge = "start",
              times = { 13.9, 35.3 }, cancelIDs = { 1271632, 1288388 } },
            { key = "moonfire", category = "debuff", id = 1270650, icon = 136096,
              first = 9.9, firstWindow = 1, duration = 1.5, offset = 1.5, observeEdge = "start",
              times = { 9.9, 42 }, cancelIDs = { 1271632, 1288388 } },
            { key = "starfall", id = 1286114, icon = 236168, itemKey = "starfall",
              first = 20.3, duration = 2.5, offset = 2.5, observeEdge = "start",
              times = { 20.3, 38.5, 56.7 }, cancelIDs = { 1271632, 1288388 } },
            { key = "barrier", category = "buff", id = 1271632, icon = 135733,
              first = 62.6, duration = 2, offset = 2, observeEdge = "start" },
            { key = "cascade", category = "knockback", id = 1288388, icon = 135753,
              first = 65.3, duration = 1, offset = 1, observeEdge = "start",
              anchorIDs = { 1271632 }, anchorDelay = 2.65 },
            { key = "shadow", id = 1271352, icon = 1392545, itemKey = "shadow", alertKey = "dispel",
              first = 82.8, duration = 1.5, offset = 1.5, observeEdge = "start",
              times = { 82.8, 114.3 }, anchorIDs = { 1288388 }, anchorDelay = 17.5 },
            { key = "shadowfire", category = "debuff", id = 1270651, icon = 136096,
              first = 92.5, duration = 1.5, offset = 1.5, observeEdge = "start",
              times = { 92.5, 124 }, anchorIDs = { 1288388 }, anchorDelay = 27.2 },
            -- 仅保留开场粗估。尚无完成样本能确定与瀑流的间隔。
            { key = "singularity", category = "avoid", id = 1293989, icon = 631503,
              first = 141, duration = 2, offset = 2, observeEdge = "start" },
        } },
        { boss = 3342, items = {
            { key = "moonfire", category = "debuff", id = 1331079, icon = 136096, kind = "aura", source = "aura", who = "ALL",
              audio = false, visual = false, visualOnly = true, status = "base", level = "log", throttle = 3 },
            { key = "crystalPrep", category = "burst", id = 1293889, icon = 429385, kind = "alert", source = "timer", who = "D",
              audio = true, visual = true, status = "add", level = "log", lead = 3 },
            { key = "crystal", category = "burst", id = 1293889, icon = 429385, kind = "alert", source = "bossAura", who = "D",
              audio = false, visual = true, visualOnly = true, status = "base", level = "log", edge = "auraAdded", duration = 10 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
            { key = "moonWrath", category = "avoid", id = 1306794, icon = 5927624, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", duration = 5 },
            { key = "cue1331089", category = "adds", id = 1331089, icon = 132276, kind = "alert", source = "cast", who = "TD",
              audio = true, visual = false, raidCue = true, npcIDs = { 270765 }, status = "add", level = "log" },
        }, timers = {
            { key = "crystal", id = 1293889, icon = 429385, itemKey = "crystal", alertKey = "crystalPrep",
              first = 3.6, duration = 0, observeEdge = "success",
              requiresAnchor = true, anchorIDs = { 1288548 }, anchorEdge = "auraRemoved", times = { 3.6, 45 }, period = 45, alsoAura = true },
            { key = "adds", icon = 135825, category = "summon",
              first = 20, duration = 0, period = 20, openingPhase = true },
            { key = "weaken", icon = 136118, category = "debuff",
              first = 35.5, duration = 0, period = 30, openingPhase = true },
            { key = "bear", icon = 132276, category = "summon",
              first = 63.4, firstWindow = 2, duration = 0, period = 60.7, window = 3, openingPhase = true },
        } },
        { boss = 3343, items = {
            { key = "barb", category = "debuff", id = 1287976, icon = 132204, kind = "aura", source = "aura", who = "ALL",
              audio = false, visual = true, status = "base", level = "log", externalDebuff = true, throttle = 2 },
            { key = "armor", category = "debuff", id = 1288908, icon = 132354, kind = "aura", source = "aura", who = "T",
              audio = true, visual = true, status = "base", level = "log", externalDebuff = true, throttle = 0 },
            { key = "wind", category = "knockback", id = 1285990, icon = 136018, kind = "ring", source = "cast", who = "ALL",
              audio = false, visual = true, visualOnly = true, status = "base", level = "log", duration = 3 },
            { key = "windPrep", category = "knockback", id = 1285990, icon = 136018, kind = "ring", source = "timer", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", lead = 7 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
            { key = "swap", category = "tankSwap", id = 1288908, icon = 132354, kind = "aura", source = "otherTank", who = "T",
              audio = true, visual = true, status = "add", level = "log", throttle = 0 },
            { key = "cue1288961", category = "avoid", id = 1288961, icon = 132222, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "frost", category = "buff", id = 1294274, icon = 462327,
              first = 45.6, duration = 0, observeEdge = "success",
              period = 92.1, anchorIDs = { 1294270 }, anchorDelay = 45.7 },
            { key = "fire", category = "buff", id = 1294270, icon = 462326,
              first = 92.1, duration = 0, observeEdge = "success",
              period = 92.1, anchorIDs = { 1294274 }, anchorDelay = 46 },
            { key = "wind", id = 1285990, icon = 136018, itemKey = "wind", alertKey = "windPrep",
              first = 59.6, duration = 3, offset = 3, observeEdge = "start",
              intervals = { 29, 63.1 }, unconfirmedGaps = { [2] = 62.1, [4] = 64.1 },
              anchorIDs = { 1294274, 1294270 }, anchorDelay = 14, alternateDelay = 59.7 },
        } },
        { boss = 3347, items = {
            { key = "hurricane", category = "ground", id = 1289130, icon = 136018, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 3 },
            { key = "swarm", category = "debuff", id = 1289133, icon = 136045, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 2 },
            { key = "windPrep", category = "ground", id = 1289129, icon = 136018, kind = "alert", source = "timer", who = "ALL",
              audio = false, visual = false, status = "base", level = "log", lead = 6 },
            { key = "roarPrep", category = "buff", id = 1289145, icon = 463283, kind = "alert", source = "timer", who = "TH",
              audio = false, visual = true, visualOnly = true, status = "base", level = "log", lead = 6 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
            { key = "cue1280634", category = "interrupt", id = 1280634, icon = 136107, kind = "alert", source = "cast", who = "TD",
              audio = true, visual = false, raidCue = true, npcIDs = { 250085 }, status = "add", level = "log" },
            { key = "cue1289143", category = "burst", id = 1289143, icon = 132276, kind = "alert", source = "cast", who = "D",
              audio = true, visual = false, raidCue = true, npcIDs = { 250084 }, status = "add", level = "log" },
        }, timers = {
            { key = "hurricane", id = 1289129, icon = 136018, itemKey = "windPrep", alertKey = "windPrep",
              first = 33.1, duration = 3, offset = 3, observeEdge = "start",
              period = 48.95 },
            { key = "roar", id = 1289145, icon = 463283, itemKey = "roarPrep", alertKey = "roarPrep",
              first = 61.6, duration = 0, observeEdge = "success",
              period = 70.3, anchorIDs = { 1289137 }, anchorDelay = 25.75, learnDelay = .35 },
            { key = "bear", category = "buff", id = 1289137, icon = 132276,
              first = 35.8, duration = 0, observeEdge = "success",
              period = 70.3, anchorIDs = { 1289136 }, anchorDelay = 30 },
        } },
        { boss = 3348, externalDebuffs = true, items = {
            { key = "breath", category = "debuff", id = 1315237, icon = 1029009, kind = "aura", source = "aura", who = "T",
              audio = false, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "swap", category = "tankSwap", id = 1315237, icon = 1029009, kind = "aura", source = "otherTank", who = "T",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "dream", category = "buff", id = 1270810, icon = 840198, kind = "aura", source = "aura", who = "ALL",
              audio = false, visual = false, status = "base", level = "log", personalDebuff = true, relatedCastIDs = { 1270643 }, throttle = 0 },
            { key = "brambles", category = "control", id = 1271000, icon = 136100, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "wakePrep", category = "burst", id = 1270648, icon = 1394953, kind = "alert", source = "timer", who = "D",
              audio = true, visual = true, status = "add", level = "log", lead = 3 },
            { key = "wake", category = "burst", id = 1270648, icon = 1394953, kind = "alert", source = "bossAura", who = "D",
              audio = true, visual = true, status = "base", level = "log", duration = 10, dedupe = 10, edge = "success", castIDs = { 1270648 } },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "base", level = "log" },
            { key = "rescue", category = "rescue", id = 1271000, icon = 136100, kind = "alert", source = "derived", who = "D",
              audio = true, visual = true, status = "add", level = "log", edge = "otherAuraAdded", dedupe = 5, peerAuraIDs = { 1271000 } },
            { key = "cue1270643", category = "buff", id = 1270643, icon = 840198, kind = "alert", source = "cast", who = "ALL",
              audio = false, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "breath", id = 1315237, icon = 1029009, itemKey = "breath",
              first = 17, duration = 3, offset = 3, observeEdge = "start",
              observedPeriod = 18, tolerance = 4, anchorIDs = { 1270643 }, anchorDelay = 12, wakeRange = true },
            { key = "dream", id = 1270643, icon = 840198, itemKey = "dream",
              first = 55, duration = 5, offset = 5, observeEdge = "start" },
            { key = "wake", id = 1270648, icon = 1394953, itemKey = "wake", alertKey = "wakePrep",
              first = 30, duration = 0, observeEdge = "success",
              requiresAnchor = true, anchorIDs = { 1270643 }, anchorEdge = "success", anchorDelay = 30,
              fallbackAt = 85, fallbackWindow = 3 },
        } },
        { boss = 3349, isFinal = true, externalDebuffs = true, items = {
            { key = "fixate", category = "fixate", id = 1327369, icon = 841379, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "laceration", category = "debuff", id = 1269603, icon = 1035041, kind = "aura", source = "aura", who = "T",
              audio = true, visual = true, status = "base", level = "log", throttle = 0 },
            { key = "poison", category = "debuff", id = 1269624, icon = 132108, kind = "aura", source = "aura", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", throttle = 1 },
            { key = "swap", category = "tankSwap", id = 1269603, icon = 1035041, kind = "aura", source = "otherTank", who = "T",
              audio = true, visual = true, status = "add", level = "log", throttle = 0 },
            { key = "chain", category = "spread", id = 1269904, icon = 136015, kind = "cast", source = "cast", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1269585", category = "control", id = 1269585, icon = 136122, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, prepareOnly = true, status = "add", level = "log" },
            { key = "cue1268815", category = "move", id = 1268815, icon = 132115, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            -- 第五次可能已进入野性形态。只给通用窗口，绝不按时间推断具体形态。
            { key = "forms", icon = 132115, category = "timeline", formCast = 3,
              first = 24, times = { 24, 60, 105, 142, 187 }, firstWindow = 2, window = 3, duration = 0 },
            { key = "poison", id = 1269624, itemKey = "poison",
              wildGap = 20.65, wildReady = 18, wildCountdown = 19, wildOpeningDigit = 19.8, formClose = 12.5, lastPoison = 9.7,
              first = 10.2, onEvidence = true, firstWindow = 2, duration = 0, observeEdge = "success", window = 3 },
            { key = "chain", id = 1269904, itemKey = "chain", wildReady = 10, wildCountdown = 11.25, wildGrace = .2, blockCast = 1269868, blockSpan = 3,
              formClose = 12, wildFirstLate = 2, blockRecovery = .2,
              first = 7.5, onEvidence = true, firstWindow = 3, duration = 0, observeEdge = "success", window = 2 },
            { key = "fixate", id = 1327369, itemKey = "fixate",
              spiritLead = 11.2, catchUp = .4, spiritLate = 1, spiritDrift = .2, spiritBackup = true,
              first = 8, duration = 0, observeEdge = "success", onEvidence = true, observedPeriod = 8, tolerance = 3, window = 1 },
            { key = "laceration", id = 1269603, itemKey = "laceration",
              wildGap = 18.2, wildReady = 15, wildCountdown = 16.6, formClose = 15,
              first = 18.5, duration = 0, observeEdge = "success", onEvidence = true, observedPeriod = 18.5, window = 2.5 },
            { key = "screech", id = 1269585, icon = 136122, category = "aoe", resolveIcon = true,
              first = 15.5, duration = 0, observeEdge = "success", onEvidence = true },
            { key = "wild", id = 1269150, icon = 132115, category = "buff", resolveIcon = true,
              first = 15, duration = 0, observeEdge = "start", onEvidence = true },
        } },
    } },
    { map = 249, players = 40, bosses = {
        { boss = 1084, isFinal = true, items = {
            { key = "breath", category = "avoid", id = 1297517, icon = 135805, kind = "ring", source = "phase", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", castIDs = { 1297517 }, edge = "emoteOrCast", duration = 5 },
            { key = "nova", category = "aoe", id = 1298428, icon = 135826, kind = "cast", source = "cast", who = "ALL",
              audio = true, visual = true, status = "base", level = "log", duration = 5 },
            { key = "guard", category = "summon", icon = 135824, kind = "alert", source = "derived", who = "TD",
              audioWho = "T", smallText = true,
              audio = true, visual = true, status = "add", level = "log", edge = "addPresent",
              npcIDs = { 267197 }, npcNames = { "奥妮克希亚巢穴守卫", "Onyxian Lair Guard" },
              relatedCastIDs = { 1298427 } },
            { key = "fireball", category = "target", id = 18392, icon = 135812, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = true, status = "add", level = "log", personal = true, castTarget = true, smallText = true, targetIcon = true,
              edge = "start", duration = 3, dedupe = 1.5 },
            { key = "timeline", category = "timeline", icon = 134376, kind = "timeline", source = "timeline", who = "ALL",
              audio = false, visual = true, status = "add", level = "log" },
            { key = "cue1298437", category = "tankBuster", id = 1298437, icon = 135824, kind = "alert", source = "cast", who = "TH",
              audio = true, visual = false, raidCue = true, npcIDs = { 267197 }, status = "add", level = "log" },
            { key = "cue22686", category = "control", id = 22686, icon = 136122, kind = "alert", source = "cast", who = "ALL",
              audio = true, visual = false, raidCue = true, status = "add", level = "log" },
        }, timers = {
            { key = "flame", id = 18435, icon = 135805, category = "avoid", resolveIcon = true, retireSpent = true, cueLead = 4,
              first = 15.7, firstWindow = 5, duration = 0, observeEdge = "start", observedPeriod = 17, window = 6, tolerance = 3,
              firstEarly = 5, firstLate = 5, repeatEarly = 4.9, repeatLate = 6, holdAfterDue = true },
            { key = "nova", id = 1298428, itemKey = "nova",
              first = 19.4, duration = 0, observeEdge = "start", onEvidence = true, observedPeriod = 41.3, tolerance = 5.5 },
        } },
    } },
}

local catalog = { raids = raids }
YHUD.RaidCatalog = catalog
-- One positive identity per achievement kill criterion. Group encounters can
-- expose other members, so a missing match alone never ends an encounter.
local encounterNPCs = {
    [3491]=259867, [3486]=259904, [3489]=259902, [3483]=259866, [3484]=259907,
    [3487]=259911, [3485]=259905, [3490]=259912, [3488]=259913,
    [3337]=249790, [3344]=250076, [3340]=257638, [3338]=250070, [3345]=250075,
    [3346]=250077, [3341]=249787, [3342]=253861, [3343]=250074, [3347]=250082,
    [3348]=250078, [3349]=250079, [1084]=10184,
}
local byRaid, byBoss, byUID = {}, {}, {}
-- 没有独立提醒的读条跟随本首领的时间轴设置。秒数只用于缺少结束时间时收字。
local timelineTargets = {
    [3340] = { [1272758]=2, [1272771]=4 },
    [3341] = { [1270650]=1.5, [1270651]=1.5 },
    [3346] = { [1269404]=1.5 },
    [3347] = { [1280472]=3 },
    [3486] = { [1302131]=3 },
}
local ready = false

-- The Forever XML loads the data before Product/Defaults defines YHUD:T.
function catalog:Ensure()
    if ready or not YHUD.T then return self end
    -- 仅用于展示。按本版本静态法术 ID 核验，不读取战斗光环，也不表示一定能驱散。
    local dispelByID = {
        [1292328] = "Poison", [1289133] = "Poison", [1294208] = "Poison", [1269624] = "Poison",
        [1258971] = "Disease", [1295704] = "Curse", [1295767] = "Magic",
        [1272973] = "Curse", [1289435] = "Curse",
        [1271351] = "Magic", [1271352] = "Magic", [1270650] = "Magic", [1270651] = "Magic",
        [1287976] = "Bleed", [1269603] = "Bleed",
    }
    local categoryNames = {}
    local function SetCategory(entry)
        entry.dispel = dispelByID[entry.id]
        local key = entry.category
        if key == "debuff" and entry.dispel then key = entry.dispel:lower() end
        categoryNames[key] = categoryNames[key] or YHUD:T("raid.catalog.category." .. key)
        entry.categoryName = categoryNames[key]
    end
    for _, raid in ipairs(raids) do
        byRaid[raid.map] = raid
        raid.name = YHUD:T("raid.catalog.map." .. raid.map)
        for _, boss in ipairs(raid.bosses) do
            byBoss[boss.boss] = boss
            boss.map = raid.map
            boss.npc = encounterNPCs[boss.boss]
            boss.name = YHUD:T("raid.catalog.boss." .. boss.boss)
            if boss.boss == 3490 then boss.avatarYell = YHUD:T("raid.catalog.3052.3490.avatarYell") end
            if boss.isFinal then boss.finalLabel = YHUD:T("raid.catalog.finalBoss") end
            local bossPrefix = raid.map .. "." .. boss.boss .. "."
            local spell = YUI.API and YUI.API.Spell
            local resolveItems = boss.boss == 3487 or boss.boss == 3485 or boss.boss == 3490 or boss.boss == 3488
            local function ResolveIcon(entry)
                if not (spell and spell.GetTexture and entry.id) then return end
                local ok, icon = pcall(spell.GetTexture, entry.id)
                if ok and not (_G.issecretvalue and _G.issecretvalue(icon)) and type(icon) == "number" and icon > 0 then
                    entry.icon = icon
                end
            end
            for _, item in ipairs(boss.items) do
                if resolveItems or item.raidCue then ResolveIcon(item) end
                item.map, item.boss = raid.map, boss.boss
                item.uid = bossPrefix .. item.key
                -- 倒地后仍可旁观全团的读条和阶段。个人、指派和指定职责不随之开放。
                item.raidWide = item.who == "ALL" and not (boss.practice or item.personal
                    or item.requiresAssignment or item.castTarget or item.edge == "firstOrPersonal")
                    and (item.source == "cast" or item.source == "timer" or item.source == "phase")
                byUID[item.uid] = item
                item.ids = item.ids or (item.id and { item.id } or {})
                SetCategory(item)
                local prefix = "raid.catalog." .. item.uid .. "."
                item.name = YHUD:T(prefix .. "name")
                item.action = YHUD:T(prefix .. "action")
                item.why = YHUD:T(prefix .. "why")
                item.trigger = YHUD:T(prefix .. "trigger")
                if item.key == "timeline" and timelineTargets[boss.boss] then
                    item.castTarget, item.targetSpans = true, timelineTargets[boss.boss]
                end
                item.voice = item.kind ~= "timeline" and not item.visualOnly and YHUD:T(prefix .. "voice") or ""
            end
            for _, timer in ipairs(boss.timers) do
                timer.name = YHUD:T("raid.catalog.timer." .. boss.boss .. "." .. timer.key)
                if timer.alertKey then timer.lead = byUID[bossPrefix .. timer.alertKey].lead end
                if timer.itemKey then
                    local item = byUID[bossPrefix .. timer.itemKey]
                    if not timer.icon or resolveItems and spell then timer.icon = item.icon end
                    timer.category, timer.categoryName, timer.dispel = item.category, item.categoryName, item.dispel
                else
                    if resolveItems or timer.resolveIcon then ResolveIcon(timer) end
                    SetCategory(timer)
                end
            end
        end
    end
    ready = true
    return self
end

-- 浮动段只决定横条、竖轴和预览的显示。已有 window、tolerance 用于识别，不扩大判定。
function catalog:ForecastRange(spec, due, first, refined)
    local early, late
    if refined then early, late = spec.refinedEarly, spec.refinedLate
    elseif first then early, late = spec.firstEarly, spec.firstLate
    else early, late = spec.repeatEarly, spec.repeatLate end
    if early and late then return due - early, due + late end
end

function catalog:GetRaid(instanceID)
    self:Ensure()
    return byRaid[instanceID]
end

function catalog:GetBoss(encounterID)
    self:Ensure()
    return byBoss[encounterID]
end

-- 仅供设置入口选初始行。副本内保留同本选择，副本外沿用各入口原来的默认值。
function catalog:DefaultBoss(previous)
    local api = YHUD.RaidAPI
    local map = api and api.Map and api.Map()
    local raid = map and self:GetRaid(map)
    if raid and (not previous or previous.map ~= map) then return raid.bosses[1] end
    return previous
end

function catalog:Get(uid)
    self:Ensure()
    return byUID[uid]
end

-- The shipping catalog cannot activate a test from a saved preference or map event.
-- Offline replay fixtures override this method on their own catalog only.
function catalog:StockadeEnabled()
    return false
end

-- Private, opt-in diagnostic fixture. Never enumerate it as a fourth raid.
-- The negative key is a session marker, not a Blizzard encounter ID.
function catalog:Stockade(probe)
    if not self:StockadeEnabled() then return end
    if byRaid[34] and byRaid[34].probe == probe then return byRaid[34] end
    local function Text(key) return YHUD:T("raid.panel.feedback." .. key) end
    local boss = {boss=-34, map=34, name=Text("stockade"), items={}, timers={},
        practice=true, creatures={[1696]=2756, [1717]=2758}}
    if probe then
        -- 只在开发插件手动传入实测清单时建立。与模拟首领分开，不能混入演示图标。
        boss.probe, boss.creatures, boss.externalDebuffs = probe.mode, {}, true
        boss.items = probe.items
        byBoss[-34] = boss
        byRaid[34] = {map=34, name=boss.name, players=5, practice=true, bosses={boss}, probe=probe}
        return byRaid[34]
    end
    local function Add(key, kind, icon, source, sound, id, npc)
        local uid = "34.test." .. key
        local name = Text(key)
        local item = {uid=uid, key=key, boss=-34, map=34, name=name, action=name, icon=icon,
            id=id, npc=npc, source=source, kind=kind, who="ALL", visual=true, audio=sound,
            visualOnly=not sound, voice=sound and name or "", throttle=2}
        if source=="cast" and kind=="alert" then item.edge="success" end
        boss.items[#boss.items+1], byUID[uid] = item, item
        return item
    end
    Add("testStart","alert",136358,"derived",true)
    Add("testAura","aura",136224,"derived",false)
    Add("timeline","timeline",134376,"timeline",false)
    local function Sample(key, kind, icon, due, lead)
        local item=Add(key,kind,icon,"timer",false)
        item.lead=lead
        boss.timers[#boss.timers+1]={key=key, name=item.name, icon=icon,
            first=due, lead=lead, alertKey=key, duration=0}
    end
    Sample("testRing","ring",134376,6,6)
    Sample("testCast","cast",136015,9,3)
    -- Arm both target sounds before combat. Only probe the active encounter.
    boss.practiceBuffs = {}
    local function TargetBuff(key, icon, id, npc)
        local item = Add(key,"alert",icon,"cast",true,id,npc)
        item.ids, item.testTargetAura = {id}, true
        boss.practiceBuffs[boss.creatures[npc]] = item
    end
    Add("thrash","alert",132152,"cast",true,3391,1696)
    TargetBuff("enrage",136224,8599,1696)
    TargetBuff("bloodlust",136012,6742,1717)
    local chain=Add("chain","cast",136015,"cast",true,421,1717)
    chain.duration=2.5
    byBoss[boss.boss]=boss
    byRaid[34]={map=34, name=boss.name, players=5, practice=true, bosses={boss}}
    return byRaid[34]
end
