local _, YUI = ...
if not YUI.IsForever then return end

local Modules = {}
YUI.InstallerStyleModules = Modules

-- 与图标设置页使用同一套配方。仅在同宽高比的内置造型间切换。
local toRound = {
    ["minimal-square"] = "minimal-rounded",
    ["minimal-flat"] = "minimal-flat-rounded",
    ["minimal-wide-square"] = "minimal-wide",
}
local toSquare, actionBorders = {}, {}
for square, round in pairs(toRound) do
    toSquare[round] = square
    actionBorders[square], actionBorders[round] = "thin", "medium"
end

local function SelectSkin(style, product, variants)
    if type(style) ~= "table" or style.enabled == false then return end
    local skins = YUI.GUI2.IconSkins
    local id = style.skinId
    if (not id or id == "legacy") and (product == "Flare" or product == "Halo") then
        local shape = product == "Flare" and style.skin or style.iconShape
        if shape == "rounded" then shape = "roundedSquare" end
        for key in pairs(actionBorders) do
            if skins.definitions[key].shape == shape then id = key; break end
        end
    end
    local target = variants[id]
    if product == "Flare" and actionBorders[id] then
        -- 同形状也要应用边框；已符合时不重复写入个人方案。
        local border = actionBorders[target or id]
        if not target and skins:Resolve(style, product).border == border then return end
        local patch = skins:WithSelection(style, product, target or id)
        if not patch then return end
        local options = skins:WithParameter(patch, product, "border", border)
        if options then return { skinId = patch.skinId, skinOptions = options } end
        return
    end
    if target then return skins:WithSelection(style, product, target) end
end

local function Enabled(product, id, db)
    return product and type(db) == "table" and db.enabled ~= false
        and YUI.Module and YUI.Module:IsEnabled(id)
end

local function ActiveSet(product)
    local sets = product.ConfigSets
    if not sets then return end
    local service = YUI.Settings and YUI.Settings.ConfigSets
    if not service then return false end
    -- 无个人方案时只改当前配置；读取失败时不能绕过方案持久化。
    local ref, code = service:GetActiveReference(sets.PROVIDER_ID)
    if code then return false end
    if ref and ref.kind == "user" then return sets, service end
end

local function ApplyActions(db, variants)
    local actions = YUI.YActionBar
    if not Enabled(actions, "yactionbar", db) or db.nativeMode
        or (db.appearance and db.appearance.nativeMode) then return true end
    local sets = ActiveSet(actions)
    if sets == false then return false end
    local ok = true
    local function ApplyBar(id, bar)
        local patch = SelectSkin(bar, "Flare", variants)
        if not patch then return end
        local oldId, oldOptions = bar.skinId, bar.skinOptions
        bar.skinId, bar.skinOptions = patch.skinId, patch.skinOptions
        if sets and not sets:SaveActiveSettings(id, {
            { field = "skinId", value = patch.skinId },
            { field = "skinOptions", value = patch.skinOptions },
        }, "installer-style", Modules) then
            bar.skinId, bar.skinOptions = oldId, oldOptions
            ok = false
        end
    end
    for _, id in ipairs(actions.BAR_ORDER) do
        ApplyBar(id, db.bars and db.bars[id])
    end
    -- 装备、消耗品等使用特殊动作条配置。合组时只改生效的组皮肤。
    local mode = actions:GetSpecialGroupingMode(db)
    for _, id in ipairs(actions.SPECIAL_BAR_ORDER) do
        if not actions:IsSpecialBarGrouped(id, mode) then
            ApplyBar(id, db.specialBars and db.specialBars[id])
        end
    end
    if mode ~= "independent" then
        ApplyBar(actions.SPECIAL_GROUP_ID, actions:GetSpecialGroupConfig(db))
    end
    return ok
end

local function ApplyHalo(db, variants)
    local hud = YUI.YHUD
    if not Enabled(hud, "yhud", db) then return true end
    local profile = db.profile
    local groups = profile and profile.groups and profile.groups.items
    local styles = profile and profile.style and profile.style.groups
    if not groups or not styles then return true end
    local sets, service = ActiveSet(hud)
    if sets == false then return false end
    local changes, previous = {}, {}
    for id, group in pairs(groups) do
        if group.enabled ~= false and group.layout == "icons" then
            local style = styles[id]
            local patch = SelectSkin(style, "Halo", variants)
            if patch then
                previous[id] = { skinId = style.skinId, skinOptions = style.skinOptions }
                for _, key in ipairs({ "skinId", "skinOptions" }) do
                    style[key] = patch[key]
                    changes[#changes + 1] = {
                        path = { "profile", "style", "groups", id, key }, value = patch[key],
                    }
                end
            end
        end
    end
    if #changes == 0 then return true end
    -- 只更新共享样式，不重新打包专精内容，也不采集当前位置。
    hud:InvalidateRuntimeProfile()
    if not sets then return true end
    -- ConfigSets 单批最多 64 个字段。超出时只提交一次共享样式表。
    if #changes > 64 then
        changes = { { path = { "profile", "style", "groups" }, value = styles } }
    end
    if not service:PatchActiveUserSet(sets.PROVIDER_ID, changes,
        { reason = "installer-style", owner = Modules }) then
        for id, old in pairs(previous) do
            styles[id].skinId, styles[id].skinOptions = old.skinId, old.skinOptions
        end
        hud:InvalidateRuntimeProfile()
        return false
    end
    return true
end

local function ApplyBags(db, variants)
    local bags = YUI.YBags
    if not Enabled(bags, "ybags", db) or bags.conflict or bags:GetConfig() ~= db then return end
    -- GetIconSkin 也可能返回共享默认配方，始终只向当前窗口皮肤写入新表。
    local patch = SelectSkin(bags:GetIconSkin(), bags.PRODUCT_ID, variants)
    if patch then db.iconSkins[db.skin] = patch end
end

local function ApplyAuras(config, variants)
    local native = YUI.NativeInterface
    if not (native and native.PlayerAuras and config and config.enabled == true
        and Enabled(native, native.MODULE_ID, config)) then return end
    for _, kind in ipairs({ "buffs", "debuffs" }) do
        local bar = config[kind]
        -- 跟随主题的条由渲染层选择形状，保留它原来保存的参数来源。
        if bar and bar.followTheme == false then
            local patch = SelectSkin(bar, "NativeInterface", variants)
            if patch then bar.skinId, bar.skinOptions = patch.skinId, patch.skinOptions end
        end
    end
end

local function ApplyBars(db, rounded)
    if not Enabled(YUI.YBar, "ybar", db) or db.enable == false
        or (db.legacyRemainder and db.legacyRemainder.enable == false) then return end
    for _, bar in pairs(db.bars or {}) do
        local surface = bar.surface
        if bar.enabled ~= false and surface and (surface.preset == "solid" or surface.preset == "rounded") then
            surface.preset = rounded and "rounded" or "solid"
        end
    end
end

function Modules:Apply(profile, rounded)
    if type(profile) ~= "table" or type(rounded) ~= "boolean"
        or profile ~= YUI.DB:GetProfile(YUI.ProductId or "suite") then return false end
    local variants = rounded and toRound or toSquare
    local actionsOK = ApplyActions(profile.YActionBar, variants)
    local haloOK = ApplyHalo(profile.YHUD, variants)
    ApplyBags(profile.YBags, variants)
    ApplyAuras(profile.Components and profile.Components.PlayerAuras_Config, variants)
    ApplyBars(profile.YBar, rounded)
    if YUI.Components and YUI.Components:IsEnabled("CharacterEquipmentInfo") then
        local gear = YUI.Components:EnsureConfig("CharacterEquipmentInfo_Config", nil, "suite")
        if gear then gear.squareGearIcons = not rounded or nil end
    end
    return actionsOK and haloOK
end
