local ADDON_NAME, addonTable = ...
local state = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if state and not state.productEnabled then return end
local YUI = _G.YUI or addonTable
local A = YUI and YUI.AddonAssistant
if not A then return end

A.Catalog = {
    Details = { "combat", "instance" }, DBM = { "instance" }, BigWigs = { "instance" }, LittleWigs = { "instance" },
    WeakAuras = { "combat", "interface" }, Cell = { "healing", "frames" }, Grid2 = { "healing", "frames" },
    Plater = { "nameplates" }, Platynator = { "nameplates" }, ThreatPlates = { "nameplates" },
    ElvUI = { "interface", "frames" }, NDui = { "interface" }, Bagnon = { "bags" }, Baganator = { "bags" },
    AdiBags = { "bags" }, BetterBags = { "bags" }, Auctionator = { "trade" }, TradeSkillMaster = { "trade" },
    TomTom = { "map" }, HandyNotes = { "map" }, Leatrix_Maps = { "map" }, WorldQuestTracker = { "quest", "map" },
    Questie = { "quest", "map" }, MythicDungeonTools = { "instance" }, RaiderIO = { "instance" },
    Pawn = { "equipment" }, Simulationcraft = { "equipment" }, Masque = { "interface" },
    Polestar = { "questProfessionGuide", "navigation" }, SpellActivationOverlay = { "spellAlert" }, Blinkiis_Portraits = { "portrait" },
    DialogueUI = { "npcDialogueSkin" }, OpenMapLiteCN = { "map" }, WaypointUI = { "lightBeam", "map" },
    DungeonsForever = { "database", "strategy" },
    FlightBreak = { "miniGames" }, SaltedEggSCT = { "combatFontSkin" },
    BGNext = { "auction" }, Decursive = { "oneClickDispel" },

    YUI = { "interface", "utility" },
    ["!YUI_Error"] = { "errorCollection" },
    YUI_NovaToolbox = { "toolbox" },
    YUI_OrbitInfoBar = { "infoBars" },
    YUI_YActionBar = { "actionBars" },
    YUI_Halo = { "cooldownTracking" },
    YUI_YHUD = { "cooldownTracking" },
    YUI_AuctionHelper = { "auctionHouse" },
    YUI_AddonAssistant = { "addonManagement" },
    YUI_VoicePack_TTNX = { "voicePack" },
    YUI_VoicePack_Ring = { "voicePack" },

    EllesmereUI = { "interface", "utility" },
    EllesmereUIActionBars = { "actionBars" },
    EllesmereUIAuraBuffReminders = { "buffReminders" },
    EllesmereUIBags = { "bags" },
    EllesmereUIBlizzardSkin = { "uiSkins" },
    EllesmereUIChat = { "chat" },
    EllesmereUICooldownManager = { "cooldownTracking" },
    EllesmereUIDamageMeters = { "damageMeters" },
    EllesmereUIDataBars = { "infoBars" },
    EllesmereUIForeverEssentials = { "utility" },
    EllesmereUIFriends = { "friends" },
    EllesmereUIGroupFinder = { "groupFinder" },
    EllesmereUILocales = { "languagePack" },
    EllesmereUIMinimap = { "minimap" },
    EllesmereUIMythicTimer = { "mythicTimer" },
    EllesmereUINameplates = { "nameplates" },
    EllesmereUIOptions = { "settings" },
    EllesmereUIQoL = { "utility" },
    EllesmereUIQuestTracker = { "questTracker" },
    EllesmereUIQuickdraw = { "quickMenu" },
    EllesmereUIRaidFrames = { "raidPartyFrames" },
    EllesmereUIResourceBars = { "resourceBars" },
    EllesmereUIUnitFrames = { "unitFrames" },
}
A.TagOrder = { "combat", "combatFontSkin", "spellAlert", "buffReminders", "cooldownTracking", "damageMeters", "resourceBars",
    "instance", "mythicTimer", "healing", "oneClickDispel", "frames", "raidPartyFrames", "unitFrames", "portrait", "nameplates", "interface", "uiSkins", "npcDialogueSkin",
    "actionBars", "infoBars", "chat", "friends", "groupFinder", "bags", "trade", "auction", "auctionHouse", "lightBeam", "map", "minimap",
    "quest", "questTracker", "questProfessionGuide", "navigation", "equipment", "utility", "miniGames", "toolbox", "quickMenu",
    "settings", "addonManagement", "errorCollection", "languagePack", "voicePack", "database", "strategy" }
A.TagColors = { combat = "color.state.error", instance = "color.accent.primary", healing = "color.state.success",
    frames = "color.text.accent", nameplates = "color.state.warning", interface = "color.text.secondary",
    bags = "color.state.warning", trade = "color.text.heading", map = "color.state.success", quest = "color.text.accent",
    equipment = "color.accent.primary", utility = { .72, .88, .68 },
    miniGames = { .78, .76, 1 }, combatFontSkin = { 1, .73, .58 }, auction = { 1, .83, .50 }, oneClickDispel = { .58, .92, .86 },
    questProfessionGuide = { .98, .84, .55 }, spellAlert = { 1, .66, .61 }, portrait = { .87, .74, 1 },
    npcDialogueSkin = { 1, .73, .88 }, lightBeam = { .55, .90, .97 }, database = { .74, .82, .93 }, strategy = { .76, .90, .63 },
    navigation = { .59, .91, .82 }, minimap = { .61, .88, .74 }, actionBars = { .68, .81, 1 }, infoBars = { .67, .88, .98 },
    buffReminders = { .98, .83, .64 }, cooldownTracking = { .95, .75, .58 }, damageMeters = { .99, .69, .64 },
    resourceBars = { .65, .86, 1 }, mythicTimer = { .85, .76, .99 }, uiSkins = { .92, .76, .95 }, quickMenu = { .74, .87, .98 },
    chat = { .78, .80, 1 }, friends = { .84, .78, .98 }, groupFinder = { .88, .76, .96 },
    settings = { .80, .85, .92 }, languagePack = { .77, .86, .92 },
    errorCollection = { 1, .74, .69 }, toolbox = { .78, .89, .67 }, auctionHouse = { 1, .87, .58 },
    addonManagement = { .72, .86, .98 }, voicePack = { .84, .78, 1 }, questTracker = { .98, .85, .61 },
    raidPartyFrames = { .74, .84, 1 }, unitFrames = { .67, .90, .94 } }
A.SceneOrder = { "default", "dungeon", "raid", "battleground", "arena" }
A.SceneAtlas = {default="QuestBonusObjective",world="QuestBonusObjective",dungeon="delves-regular",raid="vignettekillboss",
    battleground="Warfronts-FieldMapIcons-Neutral-Banner-Minimap",arena="VignetteEventElite"}

function A.Classify(name, dependencies, metadata)
    local tags = A.Catalog[name]
    local prefix = name:match("^([^-_]+)[-_]")
    tags = tags or A.Catalog[prefix]
    local group = type(metadata) == "string" and metadata:match("^%s*([%w_!%-]+)%s*$") or nil
    if group == name then group = nil end
    if name:match("^DBM%-") and name ~= "DBM-Core" then group = "DBM-Core"
    elseif name:match("^BigWigs_") then group = "BigWigs" end
    -- Managed diagnostic slots are one visual family, independent of their own Group metadata.
    if name:match("^Lychee Dev ") then group = "Lychee Dev"; tags = {"utility"} end
    tags = tags or A.Catalog[group]
    return A.Model.Copy(tags or {}), group
end
