local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not YAB then return end
local TextStyle = { prefixes = { "hotkey", "count", "macroName", "cooldownText" }, fields = {}, fieldOrder = {} }
YAB.TextStyle = TextStyle
local specialTexts, specialBuiltins = {}, {}
local emptyText = {}
local builtinKeys = { hotkey = "showHotkeys", count = "showCounts", cooldown = "cooldownTextSize" }
local disabledBuiltin = { hotkey = false, count = false, cooldown = 0 }
local fontEffects = {
    NONE = { [true] = "shadow", [false] = "none" },
    OUTLINE = { [true] = "outlineShadow", [false] = "outline" },
    THICKOUTLINE = { [true] = "thickShadow", [false] = "thick" },
}

local function IsSpecialTextBarId(barId)
    local bars = YAB.Defaults and YAB.Defaults.bars
    return type(barId) == "string" and barId ~= "" and not (bars and bars[barId])
end

function TextStyle:RegisterSpecialText(barId, spec)
    if not IsSpecialTextBarId(barId) or type(spec) ~= "table" or type(spec.id) ~= "string"
        or not spec.id:match("^[%a][%w_]*$") or builtinKeys[spec.id] or spec.id == "macro" or spec.id == "professionQuality"
        or type(spec.labelKey) ~= "string" or spec.labelKey == "" then return end
    local registered = specialTexts[barId]
    if not registered then
        registered = { byId = {}, ordered = {} }
        specialTexts[barId] = registered
    end
    if registered.byId[spec.id] then return end
    registered.byId[spec.id] = spec
    registered.ordered[#registered.ordered + 1] = spec
    return spec
end

function TextStyle:GetSpecialTexts(barId)
    local registered = specialTexts[barId]
    return registered and registered.ordered
end

function TextStyle:GetSpecialText(barId, id)
    local registered = specialTexts[barId]
    return registered and registered.byId[id]
end

function TextStyle:SetSpecialBarBuiltins(barId, flags)
    if not IsSpecialTextBarId(barId) or type(flags) ~= "table" then return false end
    local values = specialBuiltins[barId] or {}
    for id in pairs(builtinKeys) do
        if type(flags[id]) == "boolean" then values[id] = flags[id] end
    end
    specialBuiltins[barId] = values
    return true
end

function TextStyle:IsSpecialBuiltinEnabled(barId, id)
    local values = specialBuiltins[barId]
    return not values or values[id] ~= false
end

function TextStyle:ApplySpecialBarBuiltins(barId, snapshot)
    local values = specialBuiltins[barId]
    if not values then return end
    for id, key in pairs(builtinKeys) do
        if values[id] == false then snapshot[key] = disabledBuiltin[id] end
    end
end

function TextStyle:ReadSpecialText(config, spec)
    local styles = config and config.specialText
    local saved = type(styles) == "table" and styles[spec.id]
    return type(saved) == "table" and saved or emptyText
end

local function Bounded(value, low, high, default)
    if type(value) ~= "number" or value ~= value then return default end
    return math.max(low, math.min(high, value))
end

function TextStyle:GetSpecialTextDefaults(spec)
    local gui = YUI.GUI2
    local model = gui.FontStyle
    local themeFont = gui:GetFont("font.family.body")
    return {
        font = model and spec.font and model.FontPath(spec.font, themeFont) or themeFont,
        size = spec.size or 11, outline = spec.outline or "OUTLINE",
        shadow = spec.shadow ~= false, monochrome = spec.monochrome == true,
        color = spec.color or { mode = "state" },
    }
end

-- Resolve text appearance on a settings or layout refresh. Content stays with the owning bar.
function TextStyle:ResolveSpecialText(config, spec)
    local saved = self:ReadSpecialText(config, spec)
    local defaults = self:GetSpecialTextDefaults(spec)
    local model = YUI.GUI2.FontStyle
    local color, selectedColor = nil, saved.color or defaults.color
    if model and type(selectedColor) == "table" and selectedColor.mode ~= "state" then
        color = { model.ColorRGBA(selectedColor) }
    end
    local effects = fontEffects[saved.outline] or fontEffects[defaults.outline] or fontEffects.OUTLINE
    local enabled = saved.enabled
    if type(enabled) ~= "boolean" then enabled = spec.enabledByDefault ~= false end
    local shadow, monochrome = saved.shadow, saved.monochrome
    if type(shadow) ~= "boolean" then shadow = defaults.shadow end
    if type(monochrome) ~= "boolean" then monochrome = defaults.monochrome end
    return {
        enabled = enabled,
        font = model and type(saved.font) == "string" and model.FontPath(saved.font, defaults.font) or defaults.font,
        size = Bounded(saved.size, spec.minSize or 8, spec.maxSize or 24, defaults.size),
        maxSize = spec.maxSize or 24,
        outline = effects[shadow], monochrome = monochrome,
        color = color, x = Bounded(saved.x, -64, 64, spec.x or 0), y = Bounded(saved.y, -64, 64, spec.y or 0),
    }
end

function TextStyle:ApplySpecialText(label, parent, spec, appearance)
    local gui = YUI.GUI2
    gui:ApplyFontAppearance(label, appearance)
    label:ClearAllPoints()
    label:SetPoint(spec.point or "CENTER", parent, spec.relativePoint or spec.point or "CENTER", appearance.x, appearance.y)
    if appearance.color or spec.qualityColor then
        label.gui2ColorKey = nil
    else
        label.gui2ColorKey = "color.text.primary"
        label:SetTextColor(gui:GetColor(label.gui2ColorKey))
    end
end

function TextStyle:CreateSpecialTextLabel(parent, spec)
    local gui = YUI.GUI2
    local label = gui:CreateText(parent, "", "font.size.sm", "color.text.primary", spec.justify or "CENTER")
    label:SetWordWrap(false)
    return label
end

if YAB.Client and YAB.Client.itemBars then
    TextStyle:RegisterSpecialText("equipmentTools", {
        id = "equipmentSetName", labelKey = "item_bars.text.set_name", size = 11,
        sample = "item_bars.equipment_set_sample",
        point = "CENTER", relativePoint = "TOP",
    })
    TextStyle:RegisterSpecialText("equipmentTools", {
        id = "trinketItemLevel", labelKey = "item_bars.text.trinket_level", size = 11, sample = "47",
        point = "TOPLEFT", justify = "LEFT", x = 2, y = -1, qualityColor = true,
    })
    TextStyle:SetSpecialBarBuiltins("equipmentTools", { count = false })
end

local function ClassText(barId)
    return YAB.ClassTools and (barId == "classTools" or YAB.ClassTools:IsClassBar(barId))
end
for _, prefix in ipairs(TextStyle.prefixes) do
    for _, attribute in ipairs({"Font", "Outline", "Shadow", "Monochrome"}) do
        TextStyle.fields[prefix .. attribute] = { prefix = prefix, attribute = attribute, capability = prefix .. "Size" }
        TextStyle.fieldOrder[#TextStyle.fieldOrder+1] = prefix .. attribute
    end
end

function TextStyle:Normalize(field, value)
    local spec = self.fields[field]
    if not spec then return nil, "unsupported" end
    if spec.attribute == "Font" then
        if type(value) == "string" and value ~= "" and #value <= 512 then return value end
    elseif spec.attribute == "Outline" then
        if value == "NONE" or value == "OUTLINE" or value == "THICKOUTLINE" then return value end
    elseif type(value) == "boolean" then return value end
    return nil, "invalid"
end

-- Resolve once on the existing config/appearance path, never in an action update.
function TextStyle:Snapshot(config, snapshot)
    local style = YUI.GUI2 and YUI.GUI2.FontStyle
    for _, prefix in ipairs(self.prefixes) do
        local font = config[prefix .. "Font"]
        snapshot[prefix .. "Font"] = font and style and style.FontPath(font) or nil
        snapshot[prefix .. "Outline"] = config[prefix .. "Outline"]
        snapshot[prefix .. "Shadow"] = config[prefix .. "Shadow"]
        snapshot[prefix .. "Monochrome"] = config[prefix .. "Monochrome"]
        local color = config[prefix .. "Color"]
        if type(color) == "table" and color.mode == "class" and style then
            local r, g, b, a = style.ColorRGBA(color)
            local resolved = snapshot[prefix .. "Color"] or {}
            resolved[1], resolved[2], resolved[3], resolved[4] = r, g, b, a
            snapshot[prefix .. "Color"] = resolved
        end
    end
end

function TextStyle:RegisterEditor(context)
    local gui = YUI.GUI2
    local style = gui and gui.FontStyle
    if not style then return end
    local core = YUI.Locale:Get("Core")
    local labels = YUI.Locale:Get("YActionBar")
    local roles = {hotkey="hotkey",count="count",macroName="macro",cooldownText="cooldown"}
    style:Register("yactionbar", function()
        local db = context.getDB()
        if not db then return end
        local group = { label = labels["settings.title"], targets = {} }
        group.current = function() return context.getDB() == db end
        local owned = {}
        local function Current(entry)
            return group.current() and context.getConfig(db, entry.barId) == entry.config
        end
        local function Read(entry)
            local cfg, prefix = entry.config, entry.prefix
            local classText = ClassText(entry.barId)
            local value = style.Decode(classText and "OUTLINE" or cfg[prefix.."Outline"] or "OUTLINE",
                classText or cfg[prefix.."Shadow"] ~= false, cfg[prefix.."Monochrome"])
            value.font = cfg[prefix.."Font"] and style.FontPath(cfg[prefix.."Font"]) or gui:GetFont("font.family.body")
            value.size = cfg[prefix.."Size"]
            if value.size == nil then value.size = entry.defaults[prefix.."Size"] or (prefix=="macroName" and 10 or 12) end
            value.color = style.Copy(cfg[prefix.."Color"] or {mode="state"})
            return value
        end
        local function Fields(entry)
            return {font=entry.prefix.."Font",size=entry.prefix.."Size",outline=entry.prefix.."Outline",
                shadow=entry.prefix.."Shadow",monochrome=entry.prefix.."Monochrome",color=entry.prefix.."Color"}
        end
        local function Snapshot(entry)
            local values = {}
            for _, field in pairs(entry.fields) do values[field] = style.Copy(entry.config[field]) end
            return values
        end
        local function Save(entry, fields, positionOnly)
            local changes = {}
            for field in pairs(fields) do changes[#changes+1] = {field=field,value=style.Copy(entry.config[field])} end
            if #changes==0 then return true end
            local ok = context.save(entry.barId, changes)
            if ok == false then return false end
            context.refresh(entry.barId, positionOnly)
            return true
        end
        local function Add(barId)
            local cfg = context.getConfig(db, barId)
            if type(cfg) ~= "table" then return end
            for _, prefix in ipairs(TextStyle.prefixes) do
                if context.supported(barId, roles[prefix]) then
                    local id = barId .. "/" .. prefix
                    local entry = {barId=barId,prefix=prefix,config=cfg,defaults=context.defaults(barId) or {}}
                    entry.fields = Fields(entry); owned[id] = entry
                    local target = {id=id,label=context.label(barId).." · "..labels["settings.preview.text_"..roles[prefix]],
                        capabilities={font=true,size=true,outline=not ClassText(barId),shadow=not ClassText(barId),monochrome=true,color=true},
                        minSize=prefix=="cooldownText" and 0 or 8,maxSize=prefix=="cooldownText" and 32 or 24,
                        fontOptions=function() return {{value="__theme",text=core["font_style.follow_theme"],
                            fontPath=gui:GetFont("font.family.body")}} end,fontOptionsPosition="last",
                        readStoredFont=function() return cfg[entry.fields.font] end,
                        colorModes={state=true,class=true}}
                    target.read = function() return Read(entry) end
                    target.parent = function(attribute)
                        if attribute=="size" then return entry.defaults[prefix.."Size"] or (prefix=="macroName" and 10 or 12) end
                        return ({font=gui:GetFont("font.family.body"),outline="OUTLINE",shadow=true,monochrome=false,color={mode="state"}})[attribute]
                    end
                    target.colorInfo = function(mode)
                        local color = cfg[prefix.."Color"]
                        mode = mode or (color and (color.mode or "custom") or "state")
                        if mode=="class" then
                            return {mode=mode,color={style.ColorRGBA(color and color.mode=="class" and color or {mode="class",alpha=1})}}
                        end
                        if mode=="custom" then return {mode=mode,color=color} end
                        return {mode="state",color=prefix~="cooldownText" and {gui:GetColor("color.text.primary")} or nil,
                            label=core[prefix=="cooldownText" and "font_style.color_native" or "font_style.follow_theme"]}
                    end
                    local function Position()
                        return {x=cfg[prefix.."OffsetX"] or 0,y=cfg[prefix.."OffsetY"] or 0}
                    end
                    local pending, pendingBefore = {}, nil
                    target.position = {x={min=-64,max=64},y={min=-64,max=64},read=Position,
                        apply=function(values)
                            if not Current(entry) then return false end
                            for axis, value in pairs(values) do
                                if (axis~="x" and axis~="y") or type(value)~="number" or value~=value or value < -64 or value > 64 then return false end
                            end
                            if not pendingBefore then
                                pendingBefore = {[prefix.."OffsetX"]=cfg[prefix.."OffsetX"],[prefix.."OffsetY"]=cfg[prefix.."OffsetY"]}
                            end
                            for axis, value in pairs(values) do
                                local field=prefix.."Offset"..axis:upper()
                                if value==(pendingBefore[field] or 0) then
                                    cfg[field]=pendingBefore[field];pending[field]=nil
                                else cfg[field]=value;pending[field]=true end
                            end
                            if not next(pending) then pendingBefore=nil end
                            context.refresh(barId, true)
                            return true
                        end,
                        commit=function()
                            if not Current(entry) then return false end
                            local result=Save(entry,pending,true)
                            if result==false and pendingBefore then
                                for field in pairs(pending) do cfg[field]=pendingBefore[field] end
                                context.refresh(barId,true)
                            end
                            pending,pendingBefore={},nil
                            return result
                        end,
                        reset=function()
                            if not Current(entry) then return false end
                            local fields={}
                            local before = {[prefix.."OffsetX"]=cfg[prefix.."OffsetX"],[prefix.."OffsetY"]=cfg[prefix.."OffsetY"]}
                            for _, axis in ipairs({"X","Y"}) do
                                local field=prefix.."Offset"..axis
                                cfg[field]=entry.defaults[field] or 0; fields[field]=true
                            end
                            pending,pendingBefore={},nil
                            local result=Save(entry,fields,true)
                            if result==false then
                                cfg[prefix.."OffsetX"],cfg[prefix.."OffsetY"]=before[prefix.."OffsetX"],before[prefix.."OffsetY"]
                                context.refresh(barId,true)
                            end
                            return result
                        end}
                    if cfg.skinId == "masque" and prefix ~= "cooldownText" then target.position = nil end
                    entry.target=target; group.targets[#group.targets+1]=target
                end
            end
        end
        for _, barId in ipairs(YAB.BAR_ORDER or {}) do Add(barId) end
        for _, barId in ipairs(YAB.SPECIAL_BAR_ORDER or {}) do Add(barId) end
        Add(YAB.SPECIAL_GROUP_ID or "specialActionsGroup")
        group.snapshot=function(id) return owned[id] and Snapshot(owned[id]) end
        group.apply=function(changes)
            local batches={}
            for id, patch in pairs(changes) do
                local entry=owned[id]
                if not entry or not Current(entry) then return false end
                local attributes={}
                for key in pairs(patch.values or {}) do attributes[key]=true end
                local valid=style.Validate(entry.target,patch.values or {},attributes)
                if not valid then return false end
            end
            for id, patch in pairs(changes) do
                local entry=owned[id]; local touched={}
                for attribute, field in pairs(entry.fields) do
                    if patch.reset and patch.reset[attribute] then
                        entry.config[field]=nil
                        if attribute=="size" then entry.config[field]=entry.target.parent("size") end
                        touched[field]=true
                    elseif patch.values[attribute]~=nil then
                        local value=patch.values[attribute]
                        if attribute=="font" and value=="__theme" or attribute=="color" and value.mode=="state" then value=nil end
                        entry.config[field]=style.Copy(value); touched[field]=true
                    end
                end
                local batch=batches[entry.barId] or {entry=entry,fields={}}
                batches[entry.barId]=batch
                for field in pairs(touched) do batch.fields[field]=true end
            end
            for _, batch in pairs(batches) do if not Save(batch.entry,batch.fields) then return false end end
            return true
        end
        group.restore=function(snapshots,attributes)
            for id in pairs(snapshots) do if not owned[id] or not Current(owned[id]) then return false end end
            local batches={}
            for id, snapshot in pairs(snapshots) do
                local entry=owned[id]; local touched={}
                for attribute,field in pairs(entry.fields) do
                    if not attributes or attributes[attribute] then entry.config[field]=style.Copy(snapshot[field]);touched[field]=true end
                end
                local batch=batches[entry.barId] or {entry=entry,fields={}}
                batches[entry.barId]=batch
                for field in pairs(touched) do batch.fields[field]=true end
            end
            for _, batch in pairs(batches) do if not Save(batch.entry,batch.fields) then return false end end
            return true
        end
        return group
    end)
end

-- Complete the settings binding when the suite loads the product afterwards.
-- The settings entry also calls this when it is the later side to load.
local settings = YUI.Settings and YUI.Settings.YActionBarModule
if settings and settings.RegisterTextStyle then settings:RegisterTextStyle() end
