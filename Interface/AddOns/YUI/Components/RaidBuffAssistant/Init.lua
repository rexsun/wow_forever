local ADDON, ns = ...
local YUI = _G.YUI or ns
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON]
if bootstrap and bootstrap.productEnabled == false then return end
if not YUI or not YUI.IsForever or not YUI.Components or not YUI.GUI2 or YUI.RaidBuffAssistant then return end

local KEY = "RaidBuffAssistant"
local L = YUI.Locale:Get(KEY)
local A = {
    key = KEY, L = L, product = YUI:GetAddonProductId(ADDON, "suite") or "suite",
    keys = { "fort", "int", "mark", "spirit", "shadow", "kings", "might", "wisdom" },
    classes = { "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "PALADIN", "SHAMAN", "DRUID" },
    members = {}, byId = {}, byUnit = {}, state = {}, visibleKeys = {}, unavailableKeys = {}, enabled = {},
    buffs = {}, auraKeys = {}, active = false, preview = false, now = 0,
    stats = { events = 0, scans = 0, fullReads = 0, singleReads = 0, retimes = 0, refreshes = 0, passes = 0,
        clockUpdates = 0, rosterChecks = 0, readyChecks = 0 },
}
YUI.RaidBuffAssistant = A

-- 无限服各等级的单体和群体法术共用检查项。额外光环只用于识别，不参与施法能力上报。
local function Define(key, class, icon, single, group, talents, extra)
    local ranks = {}
    local buff = {
        class = class, icon = icon, name = L["buff." .. key], label = L["label." .. key],
        blessing = class == "PALADIN", spell = group[#group], ranks = ranks, groupRanks = group,
        singleRanks = single, talents = talents, valid = {},
    }
    for _, set in ipairs({ single, group }) do
        for _, id in ipairs(set) do
            ranks[#ranks + 1], buff.valid[id], A.auraKeys[id] = id, true, key
        end
    end
    if extra then for _, id in ipairs(extra) do A.auraKeys[id] = key end end
    A.buffs[key] = buff
    A.state[key] = { missing = {}, soon = {}, unknown = {}, owners = {}, targets = 0 }
end

Define("fort", "PRIEST", 135941, {1243,1244,1245,2791,10937,10938}, {21562,21564}, {14749,14767}, {450086})
Define("int", "MAGE", 135869, {1459,1460,1461,10156,10157}, {23028}, nil, {364161})
Define("mark", "DRUID", 136078, {1126,5232,6756,5234,8907,9884,9885}, {21849,21850},
    {17050,17051,17053,17054,17055}, {364163,1291335,1310503})
Define("spirit", "PRIEST", 135946, {14752,14818,14819,27841}, {27681})
Define("shadow", "PRIEST", 135945, {976,10957,10958}, {27683})
Define("kings", "PALADIN", 135993, {20217}, {25898})
Define("might", "PALADIN", 135908, {19740,19834,19835,19836,19837,19838,25291}, {25782,25916}, {20042,20045,20046,20047,20048})
Define("wisdom", "PALADIN", 135912, {19742,19850,19852,19853,19854,25290}, {25894,25918}, {20244,20245})

local defaults = { visibility = "raid", iconSize = 32, iconGap = 5, blessingGap = 6,
    countSize = 16, skinId = "theme", threshold = 8, readyCheck = true }
for _, key in ipairs(A.keys) do defaults[key] = key ~= "shadow" end

function A:Config()
    local cfg = YUI.Components:EnsureConfig(KEY .. "_Config", defaults, self.product) or CopyTable(defaults)
    cfg.iconSize = math.max(20, math.min(44, tonumber(cfg.iconSize) or 32))
    cfg.iconGap = math.max(0, math.min(16, tonumber(cfg.iconGap) or 5))
    cfg.blessingGap = math.max(0, math.min(20, tonumber(cfg.blessingGap) or 6))
    cfg.countSize = math.max(10, math.min(22, tonumber(cfg.countSize) or 16))
    local skins = YUI.GUI2.IconSkins
    if not skins or not skins.definitions[cfg.skinId] then cfg.skinId = "theme" end
    if self.skinId ~= cfg.skinId then
        self.skinId = cfg.skinId
        -- 仅在切换皮肤时解析。theme 由 GUI2 槽位随全局圆角设置更新。
        self.stripSkin = cfg.skinId == "theme" and { shape = "theme", border = "thin", zoom = 0.08 }
            or skins:Resolve({ skinId = cfg.skinId, skinOptions = {} }, KEY)
    end
    cfg.threshold = 8
    self.cfg = cfg
    for _, key in ipairs(self.keys) do self.enabled[key] = cfg[key] == true end
    return cfg
end

function A:ValidSkill(key, spell)
    return self.buffs[key] ~= nil and self.buffs[key].valid[spell] == true
end

function A:ClassName(class)
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
end

local core = YUI.Locale:Get("Core")
function A:SpecName(m)
    local talent = YUI.API.Talent
    local info = talent and talent.ConfigurationCatalog and talent.ConfigurationCatalog[m.class]
    local tree = info and info.trees[m.spec]
    return tree and core[tree.nameKey] or ""
end

function A:Settings()
    if YUI.Settings and YUI.Settings.OpenComponentFeature then YUI.Settings:OpenComponentFeature(KEY) end
end

function A:Notify(message)
    if message and message ~= "" then YUI:Print(L.name .. "  " .. message) end
end
