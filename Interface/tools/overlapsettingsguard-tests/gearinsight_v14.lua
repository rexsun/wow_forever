return function(test, eq, ok, Stubs, CurrentLoaded, StatusOf, ChatContains)
  -- GearInsight 1.4.x features that act without a click. Paths are sections of GearInsightForeverDB;
  -- "" is the saved table's root.
  local RULES = {
    -- 1.14.13 moved it to tradeReceipt2 (true = on, nil = off).
    { id = "gi.tradereceipt", values = { ui = { tradeReceipt2 = false } }, owner = "YUI" },
    { id = "gi.mounttrinket", values = { [""] = { mountTrinket = false }, mtBtn = { hide = true } }, owner = "YUI" },
    { id = "gi.auraremind", values = { auraRemind = { on = false } }, owner = "YUI" },
    { id = "gi.ammoremind", values = { ammoRemind = { on = false } }, owner = "YUI" },
    { id = "gi.xpprep", values = { xpcheck = { prep = false } }, owner = "YUI" },
    { id = "gi.selljunk", values = { sellJunk = { panel = false, auto = false } }, owner = "YUI" },
    { id = "gi.dungeonnav", values = { dnav = { on = false } }, owner = "MapUtils" },
    -- 1.14.15 moved it to ahTip2 (true = on, nil = off) and no longer reads ahTip.
    { id = "gi.auctionpricetip", values = { sellJunk = { ahTip2 = false } }, owner = "Auctionator" },
    { id = "gi.profshopping", values = { prof = { quick = false, btn = false } }, owner = "Auctionator" },
    { id = "gi.bagbuttons", values = { bagButtons = { show = false } }, owner = "YUI" },
    -- 1.6.x
    { id = "gi.aspecttrinket", values = { aspTr = { on = false } }, owner = "YUI" },
    { id = "gi.commissiontrinket", values = { [""] = { mtComm = false } }, owner = "YUI" },
    -- 1.15.10 adds a Lone Wolf "dismiss your pet" icon with a message and sound in raids (lwRemind, nil = on).
    { id = "gi.hunterremind", values = { tsRemind = { on = false }, aspRemind = { on = false }, lwRemind = { on = false } }, owner = "YUI" },
    { id = "gi.slotdurability", values = { ui = { dura = false } }, owner = "YUI" },
    -- 1.9.x: posts to party/raid chat when a quest-mate invitee joins and when the shared quest is done.
    -- 1.14.13 reads welcomeOn (true = on, nil = off) instead of welcomeOff.
    { id = "gi.groupwelcome", values = { qm = { welcomeOn = false } }, owner = "YUI" },
    -- 1.13.x: a trinket window shown whenever a trinket is worn, beside YUI's HUD trinket icons.
    -- 1.15.0: also a click-to-equip trinket bar with a chat line in Hyjal (trinketHyjal, nil = on).
    { id = "gi.trinketwin", values = { ui = { trinketWin = false, trinketHyjal = false } }, owner = "YUI" },
    -- 1.14.6: a raid-supplies shopping window that opens with the auction house; nil reads as on.
    { id = "gi.raidsupply", values = { supply = { auto = false } }, owner = "Auctionator" },
    -- 1.14.13 raid modules, loaded on raid entry: the CVar and combat logging, raid marks, boss alerts and a death log.
    { id = "gi.combatlog", values = { raidCLog = { on = false, rec = false } }, owner = "Details" },
    { id = "gi.fungalmark", values = { raidFungal = { mark = false, say = false } }, owner = "YUI" },
    { id = "gi.bosswarn", values = { raidWarn = { on = false } }, owner = "DBM-Core" },
    -- 1.15.1: also a boss tips card that opens at the pull of a boss with written tips (bosstip, nil = on).
    { id = "gi.raidcmd", values = { raidCmd = { alert = false, panel = false, tip = false, recap = false, bosstip = false } }, owner = "DBM-Core" },
    { id = "gi.deathlog", values = { raidDeath = { on = false } }, owner = "Details" },
    -- 1.15.0 adds roster detection (raidBuild.listDetect, off by default), which invites and converts to raid.
    -- 1.15.5 adds an open mode (raidScan.aiOpen, off by default) that invites anyone who whispers the keyword.
    { id = "gi.raidautoinv", values = { raidScan = { ai = false, aiOpen = false, aiReply = false, grpAuto = false },
      raidBuild = { listDetect = false } }, owner = "YUI" },
    -- 1.14.13: on by default once the Group module loads, or for Hunters at login.
    { id = "gi.lockout", values = { lockout = { on = false } }, owner = "YUI" },
    { id = "gi.wheel", values = { wheel = { on = false, v = 2 } }, owner = "YUI" },
    { id = "gi.trackremind", values = { trkRemind = { on = false } }, owner = "YUI" },
    -- 1.14.16-1.14.18: a boss timer with alert and sound that loads the Raid module at every raid
    -- entry, and a Warlock soulstone reminder with centre text, chat line and sound in group instances.
    { id = "gi.wostears", values = { raidTears = { on = false, sound = false } }, owner = "DBM-Core" },
    { id = "gi.soulstone", values = { soulstone = { on = false, sound = false } }, owner = "YUI" },
    -- 1.14.20: Alterac Valley quest turn-ins at every gossip and quest page, without a click.
    { id = "gi.avturnin", values = { pvpbg = { avTurnIn = false } }, owner = "YUI" },
    -- 1.15.0: a consumables strip at every bank visit (beside YUI Bags) and a login banner in rested areas.
    { id = "gi.raidprep", values = { raidPrep = { remind = false, bankAlert = false } }, owner = "YUI" },
    -- 1.15.5: a curse monitor with a warning sound that opens in raids, and raid bars that open in Hyjal Summit.
    { id = "gi.raidtools", values = { raidCurse = { on = false }, raidTools = { hyjalAuto = false } }, owner = "YUI" },
    -- 1.15.5: records every trade and mail and shows trade alerts; guard is read even while on is false.
    { id = "gi.tradelog", values = { tradeLog = { on = false, guard = false } }, owner = "YUI" },
    -- 1.15.10: equips other ammo by itself, docks a gear panel to the character and inspect windows, and lists
    -- the dungeon in the group finder when a recruit message is sent; nil reads as on for all three.
    { id = "gi.ammoswap", values = { ammoSwap = { on = false } }, owner = "YUI" },
    { id = "gi.gearside", values = { ui = { gearSide = false } }, owner = "YUI" },
    { id = "gi.lfglist", values = { ["dchat.rec"] = { lfgList = false } }, owner = "YUI" },
    -- 1.15.16: invites anyone who whispers a keyword, converts to a raid and can whisper replies; off by default.
    { id = "gi.whisperinv", values = { autoInv = { on = false, reply = false } }, owner = "YUI" },
  }
  local BUFFASK = { buffAsk = { auto = false, field = false, dmode = "off", ss = false } }

  local function Loaded()
    local loaded = CurrentLoaded()
    loaded.MapUtils, loaded.Auctionator, loaded.Details, loaded["DBM-Core"] = true, true, true, true
    return loaded
  end

  local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end

  local function Section(db, path)
    for part in path:gmatch("[^.]+") do db = db and db[part] end
    return db
  end

  local function AssertValues(db, values, label)
    for path, fields in pairs(values) do
      local section = Section(db, path)
      for field, value in pairs(fields) do
        eq(section and section[field], value, label .. " " .. path .. "." .. field)
      end
    end
  end

  local function UserData()
    return { mtSwaps = { ["Ann-Realm"] = 13 }, mtBtn = { x = 10 }, auraRemind = { last = "devotion" },
      ammoRemind = { nav = false }, xpcheck = { on = true, thank = true }, sellJunk = { white = true, sort = "name" },
      dnav = { run = { id = 1 } }, prof = { route = "lw" }, bagButtons = { pos = 2 },
      ui = { tradeReceiptGot = false, page = "tier" }, buffAsk = { whisper = true, dmode = "auto" },
      supply = { tier = 3, spec = { ["Ann-Realm"] = "fire" } }, raidCLog = { stop = true },
      raidCmd = { boss = "chillhowl", strip = true }, lockout = { shown = true }, wheel = { dockPos = { 1, 2 } },
      raidScan = { aiWords = "zu" }, trkRemind = { snd = false },
      raidTears = { pos = 4 }, soulstone = { tell = false }, pvpbg = { avMap = false, lock = true },
      raidPrep = { sched = { day = 3 } }, raidBuild = { recNote = "LF tank" },
      raidCurse = { sound = false }, raidTools = { hyjalCM = true }, tradeLog = { bigGold = 50 },
      ammoSwap = { white = true }, lwRemind = { snd = false }, dchat = { rec = { noTag = true } },
      autoInv = { words = "zu", radar = { on = true } } }
  end

  local function Saved(db)
    return function() GearInsightForeverDB = db end
  end

  -- Mirrors the 1.4.20 runtime pieces the guard calls or hooks.
  local function BuildGI(db)
    local calls = {}
    local function count(name) return function() calls[name] = (calls[name] or 0) + 1 end end
    local function onSwitch(path, field)
      return function(v)
        local section = db
        for part in path:gmatch("[^.]+") do section[part] = section[part] or {}; section = section[part] end
        if v then section[field] = nil else section[field] = false end
      end
    end
    local gi = { db = db, Keys = {}, KeysHud = { Toggle = function() end }, calls = calls }
    gi.TradeReceipt = { SetOn = function(v) db.ui = db.ui or {}; db.ui.tradeReceipt2 = v and true or nil end }
    gi.Lockout = { Disable = count("lockout") }
    gi.Wheel = { Disable = count("wheel") }
    gi.Soulstone = { Refresh = count("soulstone") }
    gi.Raid = { WT = { Zone = count("tears") }, Prep = { UI = { HideBankStrip = count("bankStrip") } },
      CM = { Hide = count("curses") } }
    gi.TradeLog = { UI = { HideAlert = count("tradeAlert") } }
    gi.MountTrinket = { Sync = count("mtSync"), BtnUpdate = count("mtBtn") }
    gi.AuraRemind = { SetOn = onSwitch("auraRemind", "on"), Refresh = count("aura") }
    gi.AmmoRemind = { SetOn = onSwitch("ammoRemind", "on"), Update = count("ammo") }
    gi.XpCheck = { Prep = { Hide = count("prep") } }
    gi.DungeonNav = { SetEnabled = onSwitch("dnav", "on"), frame = { Hide = count("dnav") } }
    gi.SellCfg = { SetOpt = function(k, v) onSwitch("sellJunk", k)(v) end }
    gi.BagButtons = { SetOpt = function(k, v) onSwitch("bagButtons", k)(v) end, ApplyAll = count("bags") }
    gi.BuffAsk = {
      SetOpt = function(k, v) onSwitch("buffAsk", k)(v) end,
      SetDMode = function(m) db.buffAsk.dmode = m end,
      SyncEvents = count("sync"),
    }
    gi.AutoInv = { Toggle = function(v) db.autoInv.on = v and true or false end, NotifyUI = count("autoInv") }
    gi.AmmoSwap = { SetOn = onSwitch("ammoSwap", "on") }
    gi.LoneWolfRemind = { SetOn = onSwitch("lwRemind", "on"), Check = count("loneWolf") }
    gi.TrinketWin = { SetOn = onSwitch("ui", "trinketWin"), Apply = count("trinketWin"), HyjalCheck = count("hyjal") }
    gi.Supply = { SetOpt = function(k, v) onSwitch("supply", k)(v) end }
    gi.SetFeature = function(key, v) if key == "mounttrinket" then db.mountTrinket = (not v) and false or nil end end
    GearInsightForever = gi
    return gi
  end

  test("GearInsight 1.4 rules pair with their owners and are written before login", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    local ids = {}
    for _, rule in ipairs(w.ns.policy) do ids[rule.id] = rule end
    for _, spec in ipairs(RULES) do
      local rule = ids[spec.id]
      ok(rule, spec.id)
      if rule then
        eq(rule.adapter, "GearInsight", spec.id)
        eq(rule.when[1], "GearInsight_Forever", spec.id)
        eq(rule.when[2], spec.owner, spec.id)
        eq(rule.early, true, spec.id .. " runs before login")
      end
    end
  end)

  test("GearInsight 1.4 switches are written when the guard loads and other settings are kept", function()
    local db = UserData()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(db) })
    for _, rule in ipairs(RULES) do AssertValues(db, rule.values, rule.id) end
    AssertValues(db, BUFFASK, "gi.buffask")
    eq(db.mtSwaps["Ann-Realm"], 13, "a pending trinket swap-back is kept")
    eq(db.mtBtn.x, 10, "carrot icon position kept")
    eq(db.auraRemind.last, "devotion", "last aura kept")
    eq(db.ammoRemind.nav, false, "ammo vendor button choice kept")
    eq(db.xpcheck.on, true, "departure check itself kept")
    eq(db.sellJunk.white, true, "sell-junk white-item choice kept")
    eq(db.sellJunk.sort, "name", "sell-junk sort kept")
    eq(db.dnav.run.id, 1, "dungeon run progress kept")
    eq(db.prof.route, "lw", "profession route kept")
    eq(db.bagButtons.pos, 2, "bag button position kept")
    eq(db.ui.tradeReceiptGot, false, "trade receipt detail choice kept")
    eq(db.ui.page, "tier", "other UI settings kept")
    eq(db.buffAsk.whisper, true, "buff request whisper choice kept")
    eq(db.supply.tier, 3, "raid supplies tier kept")
    eq(db.supply.spec["Ann-Realm"], "fire", "raid supplies spec choice kept")
    eq(db.raidCLog.stop, true, "combat log stop-on-leave choice kept")
    eq(db.raidCmd.boss, "chillhowl", "raid command boss choice kept")
    eq(db.raidCmd.strip, true, "raid leader call strip kept")
    eq(db.lockout.shown, true, "instance cap panel state kept")
    eq(db.wheel.dockPos[2], 2, "wheel dock position kept")
    eq(db.raidScan.aiWords, "zu", "raid invite keywords kept")
    eq(db.trkRemind.snd, false, "tracking reminder sound choice kept")
    eq(db.raidTears.pos, 4, "tears timer bar position kept")
    eq(db.soulstone.tell, false, "soulstone whisper button choice kept")
    eq(db.pvpbg.avMap, false, "AV map choice kept")
    eq(db.pvpbg.lock, true, "battleground frame lock kept")
    eq(db.raidPrep.sched.day, 3, "raid day kept")
    eq(db.raidBuild.recNote, "LF tank", "recruit note kept")
    eq(db.raidCurse.sound, false, "curse monitor sound choice kept")
    eq(db.raidTools.hyjalCM, true, "Hyjal tool choice kept")
    eq(db.tradeLog.bigGold, 50, "trade alert gold threshold kept")
    eq(db.ammoSwap.white, true, "vendor ammo choice kept")
    eq(db.lwRemind.snd, false, "Lone Wolf reminder sound choice kept")
    eq(db.dchat.rec.noTag, true, "recruit message tag choice kept")
    eq(db.autoInv.words, "zu", "whisper invite keywords kept")
    eq(db.autoInv.radar.on, true, "group-search radar choice kept")
    local gi = BuildGI(db)
    w.Login()
    for _, rule in ipairs(RULES) do eq(StatusOf(w.ns.Check(), rule.id), "off", rule.id) end
    eq(StatusOf(w.ns.Check(), "gi.buffask"), "off")
  end)

  test("GearInsight 1.4 first run: the new switches start off", function()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded() })
    for _, rule in ipairs(RULES) do AssertValues(GearInsightForeverDB, rule.values, rule.id) end
    AssertValues(GearInsightForeverDB, BUFFASK, "gi.buffask")
  end)

  test("GearInsight 1.4 switches turned back on are reverted and live displays refresh", function()
    local db = UserData()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = Loaded(), beforeGuard = Saved(db) })
    local gi = BuildGI(db)
    w.Login()
    local calls = gi.calls
    local before = { mtSync = calls.mtSync or 0, mtBtn = calls.mtBtn or 0, aura = calls.aura or 0, ammo = calls.ammo or 0,
      prep = calls.prep or 0, dnav = calls.dnav or 0, bags = calls.bags or 0, sync = calls.sync or 0,
      trinketWin = calls.trinketWin or 0, lockout = calls.lockout or 0, wheel = calls.wheel or 0,
      soulstone = calls.soulstone or 0, tears = calls.tears or 0, hyjal = calls.hyjal or 0,
      bankStrip = calls.bankStrip or 0, curses = calls.curses or 0, tradeAlert = calls.tradeAlert or 0,
      loneWolf = calls.loneWolf or 0, autoInv = calls.autoInv or 0 }
    gi.TradeReceipt.SetOn(true)
    w.RunTimers()
    eq(db.ui.tradeReceipt2, false, "trade receipt whisper is reverted")
    gi.SetFeature("mounttrinket", true)
    w.RunTimers()
    eq(db.mountTrinket, false, "mount trinket swap is reverted")
    ok((calls.mtSync or 0) > before.mtSync, "a swapped trinket is put back at once")
    ok((calls.mtBtn or 0) > before.mtBtn, "the carrot icon is hidden at once")
    gi.AuraRemind.SetOn(true)
    w.RunTimers()
    eq(db.auraRemind.on, false, "aura reminder is reverted")
    ok((calls.aura or 0) > before.aura, "the aura bar is hidden at once")
    gi.AmmoRemind.SetOn(true)
    w.RunTimers()
    eq(db.ammoRemind.on, false, "ammo reminder is reverted")
    ok((calls.ammo or 0) > before.ammo, "the ammo icon is hidden at once")
    gi.DungeonNav.SetEnabled(true)
    w.RunTimers()
    eq(db.dnav.on, false, "dungeon guide pop-up is reverted")
    ok((calls.dnav or 0) > before.dnav, "an open dungeon guide is closed")
    gi.SellCfg.SetOpt("panel", true)
    gi.SellCfg.SetOpt("ahTip2", true)
    w.RunTimers()
    eq(db.sellJunk.panel, false, "sell-junk panel is reverted")
    eq(db.sellJunk.ahTip2, false, "auction price tooltip line is reverted")
    gi.BagButtons.SetOpt("show", true)
    w.RunTimers()
    eq(db.bagButtons.show, false, "bag window buttons are reverted")
    ok((calls.bags or 0) > before.bags, "bag window buttons are removed at once")
    gi.BuffAsk.SetDMode("auto")
    w.RunTimers()
    eq(db.buffAsk.dmode, "off", "dungeon buff request mode is reverted")
    ok((calls.sync or 0) > before.sync, "buff request events are resynced at once")
    gi.TrinketWin.SetOn(true)
    w.RunTimers()
    eq(db.ui.trinketWin, false, "trinket window is reverted")
    ok((calls.trinketWin or 0) > before.trinketWin, "an open trinket window is hidden at once")
    gi.Supply.SetOpt("auto", true)
    w.RunTimers()
    eq(db.supply.auto, false, "raid supplies auto-open is reverted")
    gi.AmmoSwap.SetOn(true)
    w.RunTimers()
    eq(db.ammoSwap.on, false, "ammo swap is reverted")
    gi.LoneWolfRemind.SetOn(true)
    w.RunTimers()
    eq(db.lwRemind.on, false, "Lone Wolf reminder is reverted")
    ok((calls.loneWolf or 0) > before.loneWolf, "a shown Lone Wolf icon is hidden at once")
    gi.AutoInv.Toggle(true)
    w.RunTimers()
    eq(db.autoInv.on, false, "whisper auto-invite is reverted")
    ok((calls.autoInv or 0) > before.autoInv, "its open panel and status bar are redrawn at once")
    db.xpcheck.prep, db.prof.quick, db.prof.btn, db.buffAsk.ss = nil, nil, nil, nil
    db.aspTr.on, db.tsRemind.on, db.aspRemind.on, db.mtComm, db.ui.dura = true, nil, nil, nil, nil
    db.qm.welcomeOn = true
    db.supply.auto = nil
    db.raidCLog.on, db.raidFungal.mark, db.raidWarn.on, db.raidCmd.alert, db.raidDeath.on = nil, true, true, true, nil
    db.raidScan.ai, db.lockout.on, db.wheel.on, db.trkRemind.on = true, nil, true, true
    db.raidTears.on, db.raidTears.sound, db.soulstone.on = nil, true, nil
    db.pvpbg.avTurnIn = true
    db.ui.trinketHyjal = nil
    db.raidCmd.bosstip = true
    db.raidPrep.remind, db.raidPrep.bankAlert, db.raidBuild.listDetect = true, true, true
    db.raidScan.aiOpen, db.raidCurse.on, db.raidTools.hyjalAuto = true, true, nil
    db.tradeLog.on, db.tradeLog.guard = true, true
    db.autoInv.on, db.autoInv.reply = true, true
    db.ammoSwap.on, db.lwRemind.on, db.ui.gearSide, db.dchat.rec.lfgList = nil, nil, nil, nil
    w.Tick()
    for _, rule in ipairs(RULES) do AssertValues(db, rule.values, rule.id .. " after settings-page edits") end
    AssertValues(db, BUFFASK, "gi.buffask after settings-page edits")
    ok((calls.prep or 0) > before.prep, "an open departure checklist is closed")
    ok((calls.lockout or 0) > before.lockout, "a loaded instance cap tracker is stopped")
    ok((calls.wheel or 0) > before.wheel, "a shown consumable wheel is put away")
    ok((calls.soulstone or 0) > before.soulstone, "a shown soulstone reminder is refreshed away")
    ok((calls.tears or 0) > before.tears, "a running tears timer is stopped")
    ok((calls.hyjal or 0) > before.hyjal, "a shown Hyjal trinket bar is hidden")
    ok((calls.bankStrip or 0) > before.bankStrip, "a shown bank consumables strip is hidden")
    ok((calls.curses or 0) > before.curses, "a shown curse monitor is hidden")
    ok((calls.tradeAlert or 0) > before.tradeAlert, "a shown trade alert is hidden")
  end)

  test("GearInsight 1.4 rules are inactive without their owners", function()
    local loaded = Loaded()
    loaded.YUI, loaded.MapUtils, loaded.Auctionator, loaded.Details, loaded["DBM-Core"] = nil, nil, nil, nil, nil
    local db = UserData()
    local w = Stubs.Fresh(ADDON_ROOT, { loaded = loaded, beforeGuard = Saved(db) })
    BuildGI(db)
    w.Login()
    eq(db.ui.tradeReceipt2, nil)
    eq(db.raidCLog.on, nil)
    eq(db.wheel.on, nil)
    eq(db.mountTrinket, nil)
    eq(db.dnav.on, nil)
    eq(db.sellJunk.ahTip2, nil)
    eq(db.bagButtons.show, nil)
    eq(db.supply.auto, nil)
    eq(db.pvpbg.avTurnIn, nil)
    eq(db.raidPrep.remind, nil)
    eq(db.raidBuild.listDetect, nil)
    eq(db.raidCurse.on, nil)
    eq(db.raidTools.hyjalAuto, nil)
    eq(db.tradeLog.on, nil)
    eq(db.ammoSwap.on, nil)
    eq(db.lwRemind.on, nil)
    eq(db.ui.gearSide, nil)
    eq(db.dchat.rec.lfgList, nil)
    eq(db.autoInv.on, nil)
    for _, rule in ipairs(RULES) do eq(StatusOf(w.ns.Check(), rule.id), "inactive", rule.id) end
  end)

  test("guarded GearInsight 1.4 switches exist in the installed source", function()
    local root = ADDON_ROOT .. "../GearInsight_Forever/"
    local function has(file, needles)
      local text = ReadFile(root .. file):gsub("\r\n", "\n")
      for _, needle in ipairs(needles) do ok(text:find(needle, 1, true), file .. ": " .. needle) end
    end
    has("TradeReceipt.lua", { "ns.TradeReceipt = TR",
      "function TR.On() local u = ui(); return u ~= nil and u.tradeReceipt2 == true end", "function TR.SetOn(v)" })
    has("MountStub.lua", { "local function mtGet() return ns.db.mountTrinket ~= false end",
      "MT.wait = true; pcall(MT.Sync); pcall(MT.BtnUpdate);" })
    -- 1.6.x moved the mount swap into the Mount module.
    has("../GearInsight_Forever_Mount/MountTrinket.lua", { "ns.MountTrinket = MT",
      "function MT.BtnDB() ns.db.mtBtn = ns.db.mtBtn or {}; return ns.db.mtBtn end",
      "function MT.Off() return ns.db ~= nil and ns.db.mountTrinket == false end" })
    -- 1.11.x: the swim swap (Hyjal Postal Buckle, on by default) runs only while mountTrinket is not false.
    has("MountSwimStub.lua", { "and ns.db.mountTrinket ~= false and f() and n and (n(260308) or 0) > 0 then" })
    has("../GearInsight_Forever_Mount/MountSwim.lua", { 'local function on() return MT.Opt("sw") and not MT.Off() end',
      "local want = S.on and on()" })
    has("AuraRemind.lua", { "ns.AuraRemind = AR",
      "function AR.On() return not (ns.db and type(ns.db.auraRemind) == \"table\" and ns.db.auraRemind.on == false) end" })
    has("AmmoRemind.lua", { "ns.AmmoRemind = R", "function R.On() return ns.db ~= nil and R.DB().on ~= false end",
      "function R.Update()" })
    has("XpCheck.lua", { "ns.XpCheck = XC", 'if not (XC.Enabled() and opt("prep", true))' })
    has("DungeonNav.lua", { "ns.DungeonNav = DN",
      "function DN.Enabled() return not (ns.db and ns.db.dnav and ns.db.dnav.on == false) end" })
    has("BagStub.lua", { 'ns.SellCfg = cfg("sellJunk", { panel = true, auto = false, white = false, sort = "value", ahTip2 = false }',
      'if loaded("SellJunk") or ns.SellCfg.Opt("panel") or ns.SellCfg.Opt("auto") then',
      'not ns.SellCfg.Opt("ahTip2") then return end' })
    has("ProfStub.lua", { "if not ns.db or (ns.db.prof and ns.db.prof.quick == false) then return false end",
      "if ns.db.prof and ns.db.prof.btn == false then b:Hide() end" })
    has("BagButtons.lua", { "ns.BagButtons = BB", "BB.DEFAULTS = { show = true }", "function BB.ApplyAll()" })
    has("Features.lua", { "function ns.SetFeature(key, v)" })
    has("../GearInsight_Forever_Group/BuffAsk.lua", {
      "if BA.DMODES[d.dmode] then return d.dmode end", 'if d.auto == false then return "off" end',
      'function BA.AutoOn() return BA.DMode() ~= "off" end', "function BA.SetDMode(m)",
      'local function ssWant() return ns.db and BA.Opt("on") and BA.DB().ss ~= false and myClass() ~= "WARLOCK" end' })
    -- YUI's HUD shows the equipped ammo count on Forever, which the ammo reminder duplicates.
    local hud = ReadFile(root .. "../YUI/Products/YHUD/Catalog/Forever/DefaultProfile.lua")
    ok(hud:find('["sourceType"] = "yhud.ammo-count"', 1, true), "YUI's Forever HUD shows ammo")
    -- 1.6.x: nil reads as on and false as off, each time the feature runs.
    has("../GearInsight_Forever_ClassHunter/HunterAspect.lua", { "ns.HunterAspect = A",
      "if type(ns.db.aspTr) ~= \"table\" then ns.db.aspTr = {} end", "function A.On() return ns.db ~= nil and A.DB().on ~= false end" })
    has("../GearInsight_Forever_ClassHunter/TrueshotRemind.lua", { "ns.TrueshotRemind = T",
      "if type(ns.db.tsRemind) ~= \"table\" then ns.db.tsRemind = {} end", "function T.On() return ns.db ~= nil and T.DB().on ~= false end" })
    has("../GearInsight_Forever_ClassHunter/AspectRemind.lua", { "ns.AspectRemind = A",
      "if type(ns.db.aspRemind) ~= \"table\" then ns.db.aspRemind = {} end", "function A.On() return ns.db ~= nil and A.DB().on ~= false end" })
    has("../GearInsight_Forever_Mount/MountCommission.lua", { "function On() return ns.db ~= nil and ns.db.mtComm ~= false end" })
    has("MountCommStub.lua", { "if v == nil then return ns.db.mtComm ~= false end" })
    has("../GearInsight_Forever_Dura/Dura.lua", { "ns.Dura = D",
      "function D.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.dura == false) end" })
    -- The YUI features these duplicate.
    local tools = ReadFile(root .. "../YUI/Products/YActionBar/ClassToolData_Forever.lua")
    ok(tools:find("trueshotAura = {", 1, true), "YUI's class tools track Trueshot Aura")
    ok(tools:find("aspects = { aspect1=", 1, true), "YUI's class tools carry Hunter aspects")
    local slots = ReadFile(root .. "../YUI/Components/CharacterEquipmentInfo/CharacterEquipmentInfo.lua")
    ok(slots:find("slotDurability = true,", 1, true), "YUI shows durability on character slots by default")
    -- 1.9.x: both group-chat posts run without a click; since 1.14.13 they read welcomeOn each time (nil = off).
    has("../GearInsight_Forever_GroupUI/QuestMatesUI.lua", {
      "function QM.WelcomeOn() return dbq().welcomeOn == true end",
      "function QM.SetWelcome(on) dbq().welcomeOn, dbq().welcomeOff = on and true or nil, nil end",
      "if not QM.WelcomeOn() then return end" })
    -- 1.11.x moved the "time saved" post into the Group module, for a group joined any way.
    has("../GearInsight_Forever_Group/QuestMates.lua", { "ns.db.qm = ns.db.qm or {}",
      "if QM.OnJoined then pcall(QM.OnJoined, sn) end",
      "if pct and inGroup and dbq().welcomeOn then",
      "pcall(QM.TryAutoFFA); pcall(QM.SnapGroup)",
      'e == "QUEST_LOG_UPDATE" and next(QM.gq) then pcall(QM.CheckGroupDone) end' })
    -- 1.13.x: the Group module loads the trinket window, which nil reads as on and Apply shows or hides.
    has("../GearInsight_Forever_Group/TrinketWinHook.lua", { 'pcall((C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn, "GearInsight_Forever_TrinketWin")' })
    has("../GearInsight_Forever_TrinketWin/TrinketWin.lua", { "ns.TrinketWin = TW",
      "function TW.On() return not (ns.db and ns.db.ui and ns.db.ui.trinketWin == false) end",
      "function TW.Want() return TW.On() and (inv(13) ~= nil or inv(14) ~= nil) end", "function TW.Apply()",
      "if v then ui().trinketWin = nil else ui().trinketWin = false end" })
    -- 1.14.6: loads with the auction house UI and opens its window there whenever supply.auto is not false.
    has("../GearInsight_Forever_Supply/Supply.lua", { "ns.Supply = SP",
      'SP.DEF = { auto = true, tier = 2, raid = "hyjal", listAll = true,',
      "local d = ns.db and ns.db.supply", "if v == nil then return SP.DEF[k] end",
      'if ns.db and SP.Opt("auto") then SP.Show() end',
      "if v == SP.DEF[k] then db()[k] = nil else db()[k] = v end" })
    local supplyToc = ReadFile(root .. "../GearInsight_Forever_Supply/GearInsight_Forever_Supply.toc")
    ok(supplyToc:find("## LoadWith: Blizzard_AuctionHouseUI, Blizzard_AuctionUI", 1, true), "raid supplies load with the auction house")
    -- 1.14.13 raid modules: raid entry loads _Raid unless all of its switches are off; nil reads as on.
    has("RaidStub.lua", { "if rd and not (cl and cl.on == false and cl.rec == false) then" })
    has("../GearInsight_Forever_Raid/CombatLog.lua", { "local d = ns.db.raidCLog",
      "function CL.Enabled() return CL.DB().on ~= false end", "function CL.RecOn() return CL.DB().rec ~= false end",
      "pcall(f, CL.CVAR, \"1\")" })
    has("../GearInsight_Forever_Raid/FungalMark.lua", { "local d = ns.db.raidFungal",
      "local function opt(k) local v = FM.DB()[k]; if v == nil then return k ~= \"say\" end; return v and true or false end",
      "if not (opt(\"mark\") and FM.CanMark() and SetRaidTarget) then return nil end", "if not opt(\"say\") then return end" })
    has("../GearInsight_Forever_Raid/BossWarn.lua", { "local d = ns.db.raidWarn",
      "local function opt(k) local v = BW.DB()[k]; if v == nil then return true end; return v and true or false end" })
    has("../GearInsight_Forever_Raid/DeathLog.lua", { "local d = ns.db.raidDeath",
      "function DL.On() return DL.DB().on ~= false end" })
    has("../GearInsight_Forever_Raid/RaidCmdStub.lua", { "db.raidCmd = type(db.raidCmd) == \"table\" and db.raidCmd or {}",
      "for k, v in pairs(DEF) do if d[k] == nil then d[k] = v end end", "tip = true, bosstip = true," })
    -- 1.15.1: both the encounter start and the combat fallback open the tips card through this check.
    has("../GearInsight_Forever_RaidCmd/RaidCmdFight.lua", {
      "if not (b and b.tips and M.DB().bosstip and RC.UI and RC.UI.TipCard) then return false end" })
    has("../GearInsight_Forever_Raid/RaidAutoInv.lua", {
      "local DEF = { ai = false, aiOpen = false, aiWords = \"zu\", aiAny = false, aiBench = false, aiReply = false, aiWait = \"\", aiFull = \"\", grpAuto = false }" })
    has("../GearInsight_Forever_Group/LockoutHook.lua", {
      "local function on() local d = ns.db and ns.db.lockout; return d == nil or d.on ~= false end" })
    has("../GearInsight_Forever_Lockout/Lockout.lua", { "ns.Lockout = Lk", "function Lk.Disable()" })
    -- 1.14.16 moved the wheel switch and its login load into the main addon; WheelHook.lua now returns at once.
    has("GroupHookStub.lua", {
      "if type(w) ~= \"table\" then db.wheel = { on = true, v = 2 }; return end", "if w.v == 2 then return end",
      "local function wheelOn() ns.WheelMigrate(); local w = ns.db and ns.db.wheel; return w ~= nil and w.on == true end" })
    has("../GearInsight_Forever_Group/WheelHook.lua", { "if ns._wheelStub then return end" })
    has("../GearInsight_Forever_Wheel/Wheel.lua", { "ns.Wheel = W", "function W.Disable()" })
    -- 1.14.16: loads the Raid module at every raid entry unless raidTears.on is false, without RaidStub's checks.
    has("WosTearsStub.lua", { "local t = ns.db.raidTears", "if t and t.on == false then return end",
      'if v == nil then if t[k] == nil then return true end; return t[k] and true or false end',
      'c("raid.wtsnd", "sound",' })
    has("../GearInsight_Forever_Raid/WosTears.lua", { "R.WT = WT", "function WT.Sound()" })
    -- 1.14.18: a grouped Warlock's instance entry loads it unless soulstone.on is false; sound is separate.
    has("Soulstone.lua", { "ns.Soulstone = SS",
      'function SS.On() return not (ns.db and type(ns.db.soulstone) == "table" and ns.db.soulstone.on == false) end',
      'function SS.SoundOn() return not (ns.db and type(ns.db.soulstone) == "table" and ns.db.soulstone.sound == false) end' })
    has("ClassStub.lua", { 'and not (type(db.soulstone) == "table" and db.soulstone.on == false)' })
    local warlock = ReadFile(root .. "../YUI/Products/YActionBar/ClassToolData_Forever.lua")
    ok(warlock:find("soulstone=693", 1, true), "YUI's Warlock class tools carry the soulstone")
    has("../GearInsight_Forever_ClassHunter/TrackRemind.lua", { "ns.TrackRemind = K",
      "function K.On() return ns.db ~= nil and K.DB().on ~= false end" })
    -- 1.14.20: the turn-in handlers read pvpbg.avTurnIn (nil = on) through the hook's getter at each page.
    has("../GearInsight_Forever_Group/PvPBGHook.lua", { "avTurnIn = true,",
      "local function get(k) local t = ns.db and ns.db.pvpbg; local v = t and t[k]; if v == nil then return DEF[k] end; return v end",
      "ns.PvPBGGet = get" })
    has("../GearInsight_Forever_PvPBG/PvPBG.lua", { "function M.Get(k) if ns.PvPBGGet then return ns.PvPBGGet(k) end" })
    local turnIn = ReadFile(root .. "../GearInsight_Forever_PvPAV/PvPAVTurnIn.lua")
    local _, gates = turnIn:gsub('if not get%("av"%) or not get%("avTurnIn"%) or skipShift%(%) then return end', "")
    eq(gates, 3, "every AV turn-in handler checks avTurnIn")
    ok(turnIn:find('pcall(G("GetQuestReward"), 1)', 1, true), "AV turn-in takes the quest reward without a click")
    local gossip = ReadFile(root .. "../YUI/Components/AutoGossip/AutoGossip.lua")
    ok(gossip:find('elseif page == "QUEST_COMPLETE" and db.autoTurnIn then action = Quest.Reward end', 1, true),
      "YUI's AutoGossip owns quest turn-ins")
    -- 1.15.0: the main addon loads the trinket module at every login; its Hyjal bar reads trinketHyjal (nil = on).
    has("GroupHookStub.lua", { "local function login()\n    trinketLoad()" })
    has("../GearInsight_Forever_TrinketWin/TrinketWin.lua", {
      "function TW.HyjalOn() return not (ns.db and ns.db.ui and ns.db.ui.trinketHyjal == false) end",
      "function TW.HyjalCheck()\n    if not ns.db or not TW.HyjalOn() then" })
    -- 1.15.0 raid prep: the bank strip loads the Raid module unless bankAlert is false; the banner reads remind.
    has("RaidStub.lua", { 'if ns.Raid == nil and type(pr) == "table" and pr.bankAlert ~= false then',
      'and pr.remind ~= false and type(pr.sched) == "table"' })
    has("../GearInsight_Forever_Raid/RaidPrep.lua", { "R.Prep = P",
      'if type(d.remind) ~= "boolean" then d.remind = true end',
      'if type(d.bankAlert) ~= "boolean" then d.bankAlert = true end', "if not d.remind then return false" })
    has("../GearInsight_Forever_Raid/RaidPrepUI.lua", { "P.UI = U", "if not P.DB().bankAlert then U.HideBankStrip(); return end",
      "function U.HideBankStrip()" })
    has("../GearInsight_Forever_Raid/RaidBuildRecruit.lua", {
      'if type(d.listDetect) ~= "boolean" then d.listDetect = false end',
      "function Rec.ListDetectOn() return Rec.DB().listDetect and true or false end" })
    -- 1.15.5: RaidStub loads the Raid module in Hyjal unless hyjalAuto is false; the monitor opens in other raids
    -- unless raidCurse.on is false. nil reads as on for both.
    has("RaidStub.lua", { "or (hyjal and not (rt and rt.hyjalAuto == false)) then load() end" })
    has("../GearInsight_Forever_Raid/RaidTools.lua", { "R.Tools = T", "local d = ns.db and ns.db.raidTools",
      "if d.hyjalAuto == false then return false end", "if hyjal and T.HyjalAuto() then" })
    has("../GearInsight_Forever_Raid/CurseMon.lua", { "R.CM = CM", "local d = ns.db and ns.db.raidCurse",
      "function CM.On() return CM.DB().on ~= false end", "if CM.On() and want then", "function CM.Hide()" })
    has("../GearInsight_Forever_Raid/RaidAutoInv.lua", { "if not d.ai or flag == \"GM\" then return \"ignore\" end",
      "local list, open = AI.List(), d.aiOpen and true or false" })
    -- 1.15.5: BagStub loads the Bag module at every trade and mailbox unless tradeLog.on is false.
    has("BagStub.lua", { "local d = ns.db and ns.db.tradeLog",
      'if type(d) == "table" and d.on == false then return end' })
    has("../GearInsight_Forever_Bag/TradeLog.lua", { "ns.TradeLog = TL",
      "function TL.On() return TL.DB().on ~= false end", "function TL.GuardOn() return TL.DB().guard ~= false end",
      "if not TL.GuardOn() or not sstr(msg) then return false end", "if not (TL.On() and TL.MailOn()) then return nil end",
      "    if not TL.On() then return false end\n" })
    has("../GearInsight_Forever_Bag/TradeLogUI.lua", { "TL.UI = U", "function U.HideAlert()" })
    local trades = ReadFile(root .. "../YUI/Components/TradeEnhancement/TradeEnhancement.lua")
    ok(trades:find("self:Configure(enabled and db.tradeHistory == true, enabled and db.tradeWhisper == true)", 1, true),
      "YUI's Trade History owns the trade log")
    -- 1.15.10: the Hunter module loads at login; both read their switch each time and nil reads as on.
    has("../GearInsight_Forever_ClassHunter/AmmoSwap.lua", { "ns.AmmoSwap = S",
      "if type(ns.db.ammoSwap) ~= \"table\" then ns.db.ammoSwap = {} end", "function S.On() return ns.db ~= nil and S.DB().on ~= false end",
      "    if not S.On() then return \"off\" end\n    local mode = S.DesiredMode(why)" })
    has("../GearInsight_Forever_ClassHunter/LoneWolfRemind.lua", { "ns.LoneWolfRemind = W",
      "if type(ns.db.lwRemind) ~= \"table\" then ns.db.lwRemind = {} end", "function W.On() return ns.db ~= nil and W.DB().on ~= false end",
      "function W.Check(why)" })
    local petMenu = ReadFile(root .. "../YUI/Products/YActionBar/ClassBars_Forever.lua")
    ok(petMenu:find("{ 2641 }", 1, true), "YUI's Hunter pet menu carries Dismiss Pet")
    -- 1.15.10: the first character or inspect window loads the panel, which stays hidden while gearSide is false.
    has("GearSideHook.lua", { "if v == nil then return not (u and u.gearSide == false) end" })
    has("../GearInsight_Forever_GearSide/GearSide.lua", {
      "function GS.Enabled() return not (ns.db and ns.db.ui and ns.db.ui.gearSide == false) end",
      "    if not GS.Enabled() and not forceShow then\n        if panels[kind] then panels[kind]:Hide() end\n        return\n    end",
      'p:SetPoint("TOPLEFT", host, "TOPRIGHT", xOff, 0)' })
    local gearCard = ReadFile(root .. "../YUI/Components/CharacterEquipmentInfo/CharacterEquipmentInfo.lua")
    ok(gearCard:find("    showSummary = true,", 1, true), "YUI shows its gear summary card by default")
    ok(gearCard:find('playerCard:SetPoint("TOPLEFT", host, "TOPRIGHT", CARD_GAP, 0)', 1, true), "YUI's gear card uses the same edge")
    -- 1.15.10: sending a recruit message also lists the dungeon unless dchat.rec.lfgList is false.
    has("../GearInsight_Forever_Group/DungeonChatCore.lua", { "    ns.db.dchat = ns.db.dchat or {}\n    local d = ns.db.dchat\n    d.rec = d.rec or {}" })
    has("../GearInsight_Forever_GroupUI/LfgListAuto.lua", {
      "function A.On() return DC.DB().rec.lfgList ~= false end",
      "function A.OnSend(n)\n    if not A.On() then return false end" })
    has("../GearInsight_Forever_GroupUI/DungeonChat.lua", { "local lfg = ns.LfgListAuto and ns.LfgListAuto.OnSend(n)" })
    -- 1.15.16: a module of its own beside the raid auto-invite, which reads its own switches.
    has("../GearInsight_Forever_AutoInv/AutoInvCore.lua", { "ns.AutoInv = AI",
      'if type(root.autoInv) ~= "table" then root.autoInv = {} end',
      'local DEF = {\n    on = false,', "    reply = false,",
      'if not d.on or flag == "GM" then return "ignore" end', 'if not d.reply then return false, "off" end',
      "function AI.Toggle(on)", "function AI.NotifyUI()" })
    has("../GearInsight_Forever_AutoInv/AutoInvRadar.lua", { "local RDEF = {\n    on = false,",
      "if not r.on then return false end" })
    has("../GearInsight_Forever_Group/GroupParts.lua", { "if ai and (ai.on or ai.bar or (ai.radar and ai.radar.on)) then" })
    local chatInvite = ReadFile(root .. "../YUI/Products/YChat/Defaults.lua")
    ok(chatInvite:find("autoInvite", 1, true), "YUI has its own keyword auto-invite")
    local hudDefaults = ReadFile(root .. "../YUI/Products/YHUD/Product/Defaults.lua")
    ok(hudDefaults:find("trinkets.enabled = NormalizeBoolean(trinkets.enabled, true)", 1, true), "YUI's HUD shows trinkets by default")
  end)
end
