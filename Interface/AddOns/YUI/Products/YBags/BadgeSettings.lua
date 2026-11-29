local YUI = _G.YUI
local B = YUI and YUI.YBags
local G = YUI and YUI.GUI2
if not (B and G and G.FontStyle) then return end

local Font = G.FontStyle
local Badges = B.Badges
local L = YUI.Locale:Get("YBags")
local Core = YUI.Locale:Get("Core")
local PROVIDER = "ybags_badges"
local WIDTH, HEIGHT = 718, 502
local SAMPLE_WIDTH, SAMPLE_HEIGHT, SAMPLE_ROW = 78, 62, 64
local MODAL_STRATA = "FULLSCREEN_DIALOG"
local TEXT_FIELDS = { font = true, size = true, outline = true, shadow = true, monochrome = true, color = true }
local labels = { level = "badges.level", upgrade = "badges.upgrade", bind = "badges.bind",
    charges = "badges.charges", count = "badges.count", quest = "badges.quest",
    experienceFood = "badges.experience_food", slotLock = "badges.slot_lock" }
local cellArt = Badges.CellArt
local artwork = { upgrade = true, quest = true, experienceFood = true, slotLock = true }
local badgeIDs = {}
for _, id in ipairs(Badges.IDs) do
    if id ~= "experienceFood" or YUI.IsForever then badgeIDs[#badgeIDs + 1] = id end
end
local anchorKeys = { "top_left", "top", "top_right", "left", "center", "right", "bottom_left", "bottom", "bottom_right" }
local strata = { BACKGROUND=1, LOW=2, MEDIUM=3, HIGH=4, DIALOG=5, FULLSCREEN=6, FULLSCREEN_DIALOG=7, TOOLTIP=8 }

local WHITE = { 1, 1, 1, 1 }
local CHARGE_COLOR = { .68, .89, .92, 1 }
local defaultPoints = { level={"TOPLEFT",1,-1}, upgrade={"TOPRIGHT",-1,-1}, bind={"BOTTOMLEFT",2,2},
    charges={"TOPLEFT",1,-1}, count={"BOTTOMRIGHT",-2,1}, quest={"TOPRIGHT",0,0},
    experienceFood=cellArt.experienceFood.anchor, slotLock=cellArt.slotLock.anchor }
local equipmentChargesPoint = { "BOTTOMRIGHT", -2, 1 }
local samples = {
    { key="upgrade", icon=135280, quality=4, level=YUI.IsForever and 92 or 693, upgrade=true },
    { key="bind", icon=132627, quality=3, level=YUI.IsForever and 85 or 681, bind=true },
    { key="charged_gear", icon=135469, quality=4, level=YUI.IsForever and 92 or 693, upgrade=true, bind=true, charges=4 },
    { key="charges", icon=134939, quality=2, charges=5 },
    { key="charged_stack", icon=134868, quality=1, charges=3, count=2 },
    { key="quest", icon=134944, quality=1, quest=true },
    { key="locked_stack", icon=134565, quality=1, count=200, slotLock=true },
    YUI.IsForever and { key="experience_food", icon="Interface\\Icons\\INV_Misc_Food_12", quality=1, count=5, experienceFood=true }
        or { key="gear", icon=132536, quality=3, level=676 },
    { key="count", icon=134414, quality=1, count=200 },
    { key="locked_gear", icon=132536, quality=4, level=YUI.IsForever and 89 or 687, slotLock=true },
    { key="cooldown", icon=134856, quality=1, count=79, cooldown="1:32" },
    { key="plain", icon=133784, quality=0 },
}
local detailSample = { level=1, upgrade=1, bind=2, charges=5, count=9, quest=6, experienceFood=8, slotLock=7 }
local pointGeometry = {
    TOPLEFT={0,1}, TOP={.5,1}, TOPRIGHT={1,1}, LEFT={0,.5}, CENTER={.5,.5}, RIGHT={1,.5},
    BOTTOMLEFT={0,0}, BOTTOM={.5,0}, BOTTOMRIGHT={1,0},
}

local dialog, session
local ownerHooks = setmetatable({}, { __mode = "k" })

local function IsCurrent(edit)
    return edit and edit == session and B:GetConfig() == edit.config
end

local function DefaultColor(id)
    return id == "charges" and CHARGE_COLOR or WHITE
end

local function ColorArray(color)
    return { Font.ColorRGBA(color) }
end

local function ReadFont(config, id)
    local style = Badges:GetStyle(config, id)
    local value = Font.Decode(style.outlineMode, nil, style.monochrome)
    value.font = Font.FontPath(style.font, G:GetFont("font.family.body"))
    value.size = style.size
    value.color = style.color and ColorArray(style.color) or { mode = "state" }
    return value
end

local function FontSnapshot(draft, id)
    local raw = Badges:GetOverride(draft, id) or {}
    return { font=raw.font, size=raw.size, outlineMode=raw.outlineMode, monochrome=raw.monochrome,
        color=B:Copy(raw.color) }
end

local function SetDraft(id, field, value)
    if not IsCurrent(session) then return false end
    local draft = session.draft
    local raw = B:Copy(Badges:GetOverride(draft, id) or {})
    if field then raw[field] = value else raw = nil end
    return Badges:SetStyle(draft, id, raw)
end

local function QualityColor(quality)
    local colors = ITEM_QUALITY_COLORS
    return colors and colors[quality] or WHITE
end

local function CreateCell(parent, native)
    local cell
    if native then
        cell = B.Appearance:Item(parent, false)
        cell:EnableMouse(false)
        cell:Show()
    else
        cell = G:CreateFrame(parent, { mouse=false })
        cell.icon = G:CreateTexture(cell, { layer="ARTWORK" })
        cell.icon:SetAllPoints(cell)
        cell.icon:SetTexCoord(.07, .93, .07, .93)
        G:CreateBorder(cell, "color.border.default")
    end
    cell.nativePreview = native
    cell.regions, cell.styles = {}, {}
    for _, id in ipairs(badgeIDs) do
        local region
        if cellArt[id] then
            region = G:CreateTexture(cell, cellArt[id])
        elseif id == "upgrade" then
            region = G:CreateTexture(cell, { atlas="bags-greenarrow", layer="OVERLAY", subLevel=3 })
        elseif id == "quest" then
            if not native then
                local atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("QuestNormal") and "QuestNormal"
                region = G:CreateTexture(cell, { atlas=atlas, texture="Interface\\ContainerFrame\\UI-Icon-QuestBang",
                    layer="OVERLAY", subLevel=2 })
                region.ybagsAtlas = atlas == "QuestNormal"
            end
        elseif native and id == "count" then
            region = cell.Count
        else
            region = G:CreateText(cell, "", "font.size.sm", "color.text.primary")
            region.gui2ColorKey = nil
            region:SetWordWrap(false)
        end
        cell.regions[id] = region
        if region then region:Hide() end
    end
    return cell
end

local function PaintText(cell, id, style, value, color)
    local region, previous = cell.regions[id], cell.styles[id]
    if not previous or previous.font ~= style.font or previous.size ~= style.size
        or previous.outlineMode ~= style.outlineMode or previous.monochrome ~= style.monochrome then
        G:ApplyFontAppearance(region, { font=style.font, size=style.size, outline=style.outlineMode, monochrome=style.monochrome })
        cell.styles[id] = style
    end
    region:SetText(value)
    region:SetTextColor(Font.ColorRGBA(style.color, color))
end

local function PaintCell(cell, sample, styles, size, changed)
    if cell.sample ~= sample or cell.slotSize ~= size then
        if cell.nativePreview and cell.sample ~= sample then
            SetItemButtonTexture(cell, sample.icon)
            if SetItemButtonQuality then SetItemButtonQuality(cell, sample.quality) end
            SetItemButtonCount(cell, sample.count or 1)
        elseif not cell.nativePreview and cell.sample ~= sample then
            cell.icon:SetTexture(sample.icon)
        end
        cell.sample, cell.slotSize = sample, size
        cell:SetSize(size, size)
        changed = nil
    end
    local appearance = B.Appearance
    if cell.nativePreview then appearance:CellAppearance(cell, false, sample) end
    if sample.cooldown and (not changed or changed == "count") then
        if not cell.countdown then cell.countdown = G:CreateText(cell, sample.cooldown, 14) end
        local _, itemStyles = appearance:ItemTextStyle(size)
        local recipe = cell.nativePreview and appearance.iconRecipe
        local width, height = G:GetIconAppearanceSize(size, recipe and recipe.shape or "square")
        local countSize = styles.count.enabled and styles.count.size or nil
        local style, offset = appearance:ItemCountdownStyle(math.min(width,height), itemStyles, size, countSize)
        appearance:ApplyItemCountdownText(cell.countdown, cell, style, offset)
    end

    local level, upgrade = styles.level, styles.upgrade
    local arrow = sample.upgrade and upgrade.enabled
    local inline = arrow and level.enabled and not upgrade.point and upgrade.offsetX == 0 and upgrade.offsetY == 0
        and not upgrade.explicitSize and not upgrade.color
    local charges = sample.charges and Badges:ChargeText(sample.charges, sample.level and sample.bind and styles.bind.enabled)
    local values = { level=sample.level and tostring(sample.level), upgrade=arrow and not inline,
        bind=sample.bind and L["item.bind_on_equip"], charges=charges, count=sample.count and tostring(sample.count),
        quest=sample.quest, experienceFood=sample.experienceFood, slotLock=sample.slotLock }
    local quality = QualityColor(sample.quality)
    for _, id in ipairs(badgeIDs) do
        local paired = (changed == "bind" or changed == "charges") and (id == "bind" or id == "charges")
        local arrowPair = (changed == "upgrade" or changed == "level") and (id == "upgrade" or id == "level")
        local region = cell.regions[id]
        if region and (not changed or changed == id or paired or arrowPair) then
            local style = styles[id]
            local shown = style.enabled and not not values[id]
            if shown then
                local point = id == "charges" and sample.level and equipmentChargesPoint or defaultPoints[id]
                local x, y = point[2], point[3]
                if artwork[id] then
                    region:SetSize(style.size, style.size)
                    region:SetVertexColor(Font.ColorRGBA(style.color, WHITE))
                    if id == "quest" then
                        y = -math.max(1,math.floor(size*.06+.5))
                        x = y + (region.ybagsAtlas and math.floor(style.size*.30+.5) or 0)
                    end
                else
                    local color = (id == "level" or id == "bind") and quality or DefaultColor(id)
                    PaintText(cell, id, style, values[id], color)
                    if id == "level" and inline then
                        if YUI.IsForever then
                            local arrowSize = math.min(upgrade.size, math.floor(size-2-region:GetStringWidth()))
                            if arrowSize >= 6 then region:SetText(values.level .. ("|A:bags-greenarrow:%d:%d:0:1|a"):format(arrowSize, arrowSize)) end
                        else
                            region:SetText("|A:bags-greenarrow:0:0:2:2|a" .. values.level)
                        end
                    end
                end
                Badges:Place(region, cell, style, point[1], x, y)
            end
            region:SetShown(shown)
        end
    end
end

local function ReadPreviewStyle(config, id)
    local style = Badges:GetStyle(config, id)
    local override = Badges:GetOverride(config, id)
    style.explicitSize = override and override.size ~= nil
    return style
end

local function BadgeBounds(cell, id, style)
    local region = cell.regions[id]
    if not region:IsShown() or style.color and select(4, Font.ColorRGBA(style.color)) == 0 then return end
    local point, _, _, x, y = region:GetPoint()
    local position = pointGeometry[point]
    if not position then return end
    local scale = artwork[id] and 1 or region:GetScale()
    local width = (artwork[id] and region:GetWidth() or region:GetStringWidth()) * scale
    local height = (artwork[id] and region:GetHeight() or region:GetStringHeight()) * scale
    -- QuestNormal has transparent space at the sides and can overhang at its native anchor.
    local inset = id == "quest" and region.ybagsAtlas and width*.30 or 0
    local size = cell.slotSize
    local left, bottom = position[1]*(size-width)+(x or 0), position[2]*(size-height)+(y or 0)
    return left+inset, bottom, left+width-inset, bottom+height
end

local function PreviewWarning(id, styles)
    local overlap, size = false, session.draft.slotSize
    for _, cell in ipairs(dialog.samples) do
        local l, b, r, t = BadgeBounds(cell, id, styles[id])
        if l then
            if l < -1 or r > size+1 or b < -1 or t > size+1 then return L["badges.outside"] end
            for _, other in ipairs(badgeIDs) do
                if other ~= id then
                    local ol, ob, oright, ot = BadgeBounds(cell, other, styles[other])
                    if ol and math.min(r, oright)-math.max(l, ol)>1 and math.min(t, ot)-math.max(b, ob)>1 then overlap = true end
                end
            end
        end
    end
    return overlap and L["badges.overlap"] or ""
end

local function DragRegion()
    local id = session.selected
    local style = session.styles[id]
    if style.color and select(4, Font.ColorRGBA(style.color)) == 0 then return end
    local region = dialog.focus.regions[id]
    if region:IsShown() then return region, artwork[id] end
    local level = dialog.focus.regions.level
    if id == "upgrade" and dialog.focus.sample.upgrade and session.styles.upgrade.enabled
        and level:IsShown() and level:GetText():find("bags-greenarrow", 1, true) then
        return level, false
    end
end

local function PlaceDragHandle()
    local handle = dialog.dragHandle
    local region, isArt = DragRegion()
    dialog.dragHint:SetShown(region ~= nil)
    handle:SetShown(region ~= nil)
    if not region then return end
    local width = isArt and region:GetWidth() or region:GetStringWidth()*region:GetScale()
    local height = isArt and region:GetHeight() or region:GetStringHeight()*region:GetScale()
    handle:SetSize(math.max(12,width), math.max(12,height))
    handle:ClearAllPoints()
    handle:SetPoint("CENTER", region, "CENTER")
end

local function RefreshPreview(changed, selectionOnly)
    local draft, id = session.draft, session.selected
    local styles = session.styles
    for _, badge in ipairs(badgeIDs) do
        if not changed or changed == badge or not styles[badge] then
            styles[badge] = ReadPreviewStyle(draft, badge)
        end
    end
    if session.previewColor then styles[id].color = session.previewColor end
    local size = draft.slotSize
    if not selectionOnly then
        for index, sample in ipairs(samples) do PaintCell(dialog.samples[index], sample, styles, size, changed) end
    end
    local sampleIndex = detailSample[id]
    local sample = samples[sampleIndex]
    if not session.drag then
        PaintCell(dialog.focus, sample, styles, size, changed)
        PlaceDragHandle()
    end
    if session.previewSample ~= sampleIndex then
        local previous = session.previewSample and dialog.sampleLabels[session.previewSample]
        if previous then G:SetTextColorKey(previous, "color.text.secondary") end
        G:SetTextColorKey(dialog.sampleLabels[sampleIndex], "color.text.heading")
        dialog.focusLabel:SetText(L["badges.scene." .. sample.key])
        session.previewSample = sampleIndex
    end
    local raw = Badges:GetOverride(draft, id) or {}
    local customGeometry = raw.point or raw.offsetX or raw.offsetY or raw.size or raw.font or raw.outlineMode
    dialog.warning:SetText(customGeometry and PreviewWarning(id, styles) or "")
end

local function UpdateButtons()
    dialog.apply:SetDisabled(Font.Equal(session.draft.badges, session.before))
    dialog.reset:SetDisabled(Badges:GetOverride(session.draft, session.selected) == nil)
end

local function RefreshFields()
    local id = session.selected
    local style = Badges:GetStyle(session.draft, id)
    for _, key in ipairs(badgeIDs) do dialog.types[key]:SetSelected(key == id) end
    dialog.enabled:SetChecked(style.enabled, true)
    for point, button in pairs(dialog.points) do button:SetSelected(style.point == point) end
    dialog.auto:SetSelected(style.point == nil)
    dialog.x:SetValue(style.offsetX, true)
    dialog.y:SetValue(style.offsetY, true)
    dialog.graphic:SetShown(artwork[id] == true)
    dialog.font:SetShown(not artwork[id])
    dialog.fontLabel:SetShown(not artwork[id])
    for key, slider in pairs(dialog.sizes) do slider:SetShown(key == id) end
    if artwork[id] then
        dialog.sizes[id]:SetValue(style.size, true)
        dialog.color:SetValue(ColorArray(style.color or WHITE), true)
    else
        dialog.font:SetTarget(PROVIDER .. ":" .. id)
    end
    UpdateButtons()
end

local function DragOffset(base, delta)
    local pixels = delta < 0 and math.ceil(delta-.5) or math.floor(delta+.5)
    return math.max(-Badges.MaxOffset, math.min(Badges.MaxOffset, base+pixels))
end

local function DragOffsets(drag)
    local x, y = GetCursorPosition()
    return DragOffset(drag.offsetX, (x-drag.x)/drag.scale), DragOffset(drag.offsetY, (y-drag.y)/drag.scale)
end

local function StopDrag(redraw, x, y)
    local edit = session
    local drag = edit and edit.drag
    if not drag then return false end
    edit.drag = nil
    dialog.dragHandle:SetScript("OnUpdate", nil)
    if not redraw or not IsCurrent(edit) then return true end
    if x ~= nil then
        local raw = B:Copy(Badges:GetOverride(edit.draft, drag.id) or {})
        raw.offsetX, raw.offsetY = x, y
        if Badges:SetStyle(edit.draft, drag.id, raw) then RefreshFields() end
    end
    RefreshPreview(drag.id)
    return true
end

local function Change(field, value, refreshFields)
    StopDrag(true)
    local id = session and session.selected
    if not id or not SetDraft(id, field, value) then return end
    if refreshFields then RefreshFields() else UpdateButtons() end
    RefreshPreview(id)
end

local function FontPatch(edit, changes, snapshots, attributes)
    if not IsCurrent(edit) then return false, "stale" end
    for id in pairs(changes or snapshots) do
        if not labels[id] or artwork[id] then return false, "missing" end
    end
    -- Stage the complete group so a multi-target operation publishes one draft and one redraw.
    local staged = { badges=edit.draft.badges, slotSize=edit.draft.slotSize }
    local changed, multiple
    for _, id in ipairs(Badges.IDs) do
        local patch = changes and changes[id]
        local snapshot = snapshots and snapshots[id]
        if not artwork[id] and (patch or snapshot) then
            local raw = B:Copy(Badges:GetOverride(staged, id) or {})
            if patch then
                local values, reset = patch.values or {}, patch.reset or {}
                local font, defaults = ReadFont(staged, id), ReadFont(edit.defaults, id)
                for key in pairs(TEXT_FIELDS) do
                    if values[key] ~= nil then font[key] = values[key] end
                    if reset[key] then font[key] = defaults[key] end
                end
                for _, key in ipairs({ "font", "size", "monochrome", "color" }) do
                    if reset[key] then raw[key] = nil
                    elseif values[key] ~= nil then
                        if key == "color" and font.color.mode == "state" then raw.color = nil
                        else raw[key] = font[key] end
                    end
                end
                if reset.outline and reset.shadow then raw.outlineMode = nil
                elseif values.outline ~= nil or values.shadow ~= nil or reset.outline or reset.shadow then
                    local effect = Font.EncodeEffect(font, "camel")
                    raw.outlineMode = effect
                    if (reset.outline or reset.shadow) and effect == Font.EncodeEffect(defaults, "camel") then raw.outlineMode = nil end
                end
            else
                for _, key in ipairs({ "font", "size", "monochrome", "color" }) do
                    if not attributes or attributes[key] then raw[key] = snapshot[key] end
                end
                if not attributes or attributes.outline or attributes.shadow then raw.outlineMode = snapshot.outlineMode end
            end
            if not Badges:ValidateSettings({ [id]=raw }) then return false, "invalid" end
            if Badges:SetStyle(staged, id, raw) then
                multiple = changed ~= nil
                changed = id
            end
        end
    end
    if changed then
        edit.draft.badges = staged.badges
        UpdateButtons()
        if multiple then RefreshPreview() else RefreshPreview(changed) end
    end
    return true
end

Font:Register(PROVIDER, function()
    local edit = session
    if not IsCurrent(edit) then return end
    local group = { label=L["badges.title"], targets={}, targetsByKey={}, copyWithinGroup=true }
    group.current = function() return IsCurrent(edit) end
    group.snapshot = function(id) return FontSnapshot(edit.draft, id) end
    group.apply = function(changes) return FontPatch(edit, changes) end
    group.restore = function(snapshots, attributes) return FontPatch(edit, nil, snapshots, attributes) end
    for _, id in ipairs(Badges.IDs) do
        if not artwork[id] then
            local targetID = id
            local target = { id=id, label=L[labels[id]], capabilities=TEXT_FIELDS, minSize=8, maxSize=32, hasAlpha=true,
                colorModes={ state=true },
                read=function() return ReadFont(edit.draft, targetID) end,
                parent=function(key) return ReadFont(edit.defaults, targetID)[key] end,
                colorInfo=function(mode)
                    local style = Badges:GetStyle(edit.draft, targetID)
                    if mode ~= "state" and style.color then return { mode="custom", color=ColorArray(style.color) } end
                    local dynamic = targetID == "level" or targetID == "bind"
                    return { mode="state", label=L["badges.auto_color"], dynamic=dynamic,
                        color=not dynamic and DefaultColor(targetID) or nil }
                end }
            group.targets[#group.targets+1] = target
            group.targetsByKey[PROVIDER .. ":" .. id] = target
        end
    end
    return group
end)

local function ClosePickers()
    Font:CloseForProvider(PROVIDER)
    local picker = G.ColorPicker
    if picker and picker.owner == dialog.color then picker:Close("cancel") end
end

local function TrackDrag()
    if not IsCurrent(session) then
        B:CloseBadgeSettings()
        return
    end
    local drag = session.drag
    local style = drag.previewStyle
    if not IsMouseButtonDown("LeftButton") then
        -- A release outside the handle can miss OnMouseUp. Keep the last rendered offset.
        StopDrag(true, style.offsetX, style.offsetY)
        return
    end
    local x, y = DragOffsets(drag)
    if x == style.offsetX and y == style.offsetY then return end
    style.offsetX, style.offsetY = x, y

    -- Use the same anchor and badge layout as the final render, including paired badges.
    local detail, styles, id = dialog.focus, session.styles, drag.id
    local savedStyle = styles[id]
    styles[id] = style
    PaintCell(detail, detail.sample, styles, detail.slotSize, id)
    styles[id] = savedStyle
    if id == "upgrade" then PlaceDragHandle() end
end

local function StartDrag(handle, button)
    if button ~= "LeftButton" or not IsCurrent(session) or session.drag then return end
    local x, y = GetCursorPosition()
    ClosePickers()
    local id, detail = session.selected, dialog.focus
    local region = DragRegion()
    local scale = detail:GetEffectiveScale()
    if not region or scale <= 0 then return end
    local style = session.styles[id]
    session.drag = { id=id, x=x, y=y, scale=scale, offsetX=style.offsetX, offsetY=style.offsetY,
        previewStyle=B:Copy(style) }
    handle:SetScript("OnUpdate", TrackDrag)
end

local function ReleaseDrag(_, button)
    local drag = session and session.drag
    if button == "LeftButton" and drag then StopDrag(true, DragOffsets(drag)) end
end

function B:CloseBadgeSettings()
    if dialog then dialog:Hide() end
end

local function Apply()
    StopDrag(true)
    ClosePickers()
    local edit = session
    if not IsCurrent(edit) or not Font.Equal(edit.config.badges or {}, edit.before) then
        B:CloseBadgeSettings()
        return
    end
    local changed = not Font.Equal(edit.draft.badges, edit.before)
    local config, styles = edit.config, edit.draft.badges
    B:CloseBadgeSettings()
    if changed then B:ApplyBadgeStyles(config,styles) end
end

local function Button(parent, text, width, height, click, options)
    options = options or {}
    options.text, options.width, options.height, options.onClick = text, width, height, click
    options.animate = false
    return G.Form:CreateButton(parent, options)
end

local function FooterButton(parent, text, width, click, surface, border, hover, pressed)
    local button = Button(parent, text, width, 26, click, { relief="hairline" })
    button.gui2SurfaceToken, button.gui2HoverSurfaceToken, button.gui2PressedSurfaceToken = surface, hover, pressed
    button.gui2BorderToken, button.gui2HoverBorderToken, button.gui2PressedBorderToken = border, border, border
    button.gui2TextColorKey, button.gui2HoverTextColorKey, button.gui2PressedTextColorKey =
        "color.badge.text", "color.badge.text", "color.badge.text"
    button:RefreshTheme()
    return button
end

local function Label(parent, text, token)
    return G:CreateText(parent, text, "font.size.md", token or "color.text.primary")
end

local function LayoutSamples(grid, columns, width)
    local cellWidth = math.min(SAMPLE_WIDTH, width)
    if grid.columns == columns and grid.cellWidth == cellWidth then return end
    grid.columns, grid.cellWidth = columns, cellWidth
    local rows = math.ceil(#samples/columns)
    grid:SetSize(columns*cellWidth, (rows-1)*SAMPLE_ROW+SAMPLE_HEIGHT)
    for index, holder in ipairs(grid.holders) do
        local column, row = (index-1)%columns, math.floor((index-1)/columns)
        holder:SetWidth(cellWidth)
        holder:SetPoint("TOPLEFT", grid, "TOPLEFT", column*cellWidth, -row*SAMPLE_ROW)
        grid.labels[index]:SetWidth(cellWidth)
    end
end

local function CreateSampleGrid(parent, native)
    local grid = G:CreateFrame(parent, { mouse=false })
    grid.cells, grid.labels, grid.holders = {}, {}, {}
    for index, sample in ipairs(samples) do
        local holder = G:CreateFrame(grid, { width=SAMPLE_WIDTH, height=SAMPLE_HEIGHT, mouse=false })
        if holder.SetClipsChildren then holder:SetClipsChildren(true) end
        local cell = CreateCell(holder, native)
        cell:SetPoint("CENTER", holder, "TOP", 0, -24)
        local label = G:CreateText(holder, L["badges.scene." .. sample.key], "font.size.sm", "color.text.secondary")
        label:SetPoint("TOP", holder, "TOP", 0, -50)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(false)
        grid.cells[index], grid.labels[index], grid.holders[index] = cell, label, holder
    end
    return grid
end

function B:CreateBadgeSettingsPreview(parent)
    local grid = CreateSampleGrid(parent, true)
    function grid:Fit(width)
        width = tonumber(width) or 6*SAMPLE_WIDTH
        local columns = math.max(1, math.min(6, math.floor(width/SAMPLE_WIDTH)))
        LayoutSamples(self, columns, math.max(1, width))
    end
    function grid:RefreshText(size)
        local appearance = B.Appearance
        local textStyle = appearance:ItemTextStyle(size)
        appearance:RefreshIconStyle()
        local config = { badges=textStyle.badges, slotSize=size }
        local styles = {}
        for _, id in ipairs(badgeIDs) do styles[id] = ReadPreviewStyle(config, id) end
        for index, sample in ipairs(samples) do
            local cell = self.cells[index]
            PaintCell(cell, sample, styles, size)
            if sample.quest then appearance:CellQuest(cell, "starter", textStyle.badges.quest) end
        end
    end
    return grid
end

local function CreatePreview(frame)
    local panel = G:CreatePanel(frame, { width=344, height=392, surface="color.surface.sunken", border="color.border.subtle" })
    panel:SetPoint("TOPRIGHT", -18, -54)
    Label(panel, L["badges.preview"], "color.text.heading"):SetPoint("TOPLEFT", 14, -12)
    local stage = G:CreatePanel(panel, { width=316, height=114, surface="color.surface.base", border="color.border.subtle" })
    stage:SetPoint("TOP", panel, "TOP", 0, -34)
    if stage.SetClipsChildren then stage:SetClipsChildren(true) end
    frame.focus = CreateCell(stage)
    frame.focus:SetScale(2)
    -- Keep stage offsets on the unscaled parent; the item stays centered at any scale.
    frame.focus:SetPoint("CENTER", stage, "CENTER", 0, 0)
    frame.focusLabel = Label(panel, "", "color.text.secondary")
    frame.focusLabel:SetPoint("TOP", stage, "BOTTOM", 0, -5)
    frame.dragHint = G:CreateText(panel, L["badges.drag"], "font.size.sm", "color.text.secondary")
    frame.dragHint:SetPoint("TOPRIGHT", -14, -13)
    local drag = G:CreateButtonFrame(frame.focus, { hidden=true })
    frame.dragHandle = drag
    drag:EnableMouse(true)
    drag:SetScript("OnMouseDown", StartDrag)
    drag:SetScript("OnMouseUp", ReleaseDrag)
    local divider = G:CreateDivider(panel, { label=L["badges.actual_size"], width=316, height=20 })
    divider:SetPoint("TOP", frame.focusLabel, "BOTTOM", 0, -6)
    local grid = CreateSampleGrid(panel)
    grid:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 2, -2)
    LayoutSamples(grid, 4, 316)
    frame.samples, frame.sampleLabels = grid.cells, grid.labels
end

local function CreateEditor(frame)
    frame.types, frame.points = {}, {}
    for index, id in ipairs(badgeIDs) do
        local key = id
        local button = Button(frame, L[labels[id]], 75, 26, function()
            if not IsCurrent(session) or session.selected == key then return end
            StopDrag(true)
            ClosePickers()
            session.selected = key
            RefreshFields()
            RefreshPreview(nil, true)
        end)
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", 18+(index-1)%4*81, -54-math.floor((index-1)/4)*32)
        frame.types[id] = button
    end
    frame.enabled = G.Form:CreateCheckbox(frame, { label=L["badges.enabled"], width=184,
        set=function(value) Change("enabled", value) end })
    frame.enabled:SetPoint("TOPLEFT", 18, -126)
    Label(frame, L["badges.position"]):SetPoint("TOPLEFT", 18, -170)
    for index, point in ipairs(Badges.Points) do
        local anchor = point
        local button = Button(frame, "", 22, 22, function() Change("point", anchor, true) end,
            { tooltip=L["badges.anchor." .. anchorKeys[index]] })
        button:SetPoint("TOPLEFT", 18+(index-1)%3*26, -192-math.floor((index-1)/3)*26)
        local location = pointGeometry[point]
        local mark = G:CreateTexture(button, "color.text.secondary", "ARTWORK")
        mark:SetSize(4, 4)
        mark:SetPoint(point, button, point, (1-2*location[1])*4, (1-2*location[2])*4)
        frame.points[point] = button
    end
    frame.auto = Button(frame, L["badges.auto"], 74, 24, function() Change("point", nil, true) end,
        { tooltip=L["badges.auto_hint"] })
    frame.auto:SetPoint("TOPLEFT", 18, -272)
    local function Offset(label, field, y)
        local slider = G.Form:CreateSlider(frame, { label=label, min=-Badges.MaxOffset, max=Badges.MaxOffset, step=1,
            inline=true, labelWidth=62, width=220, inputWidth=44, set=function(value) Change(field, value) end })
        slider:SetPoint("TOPLEFT", 108, y)
        return slider
    end
    frame.x = Offset(L["badges.offset_x"], "offsetX", -186)
    frame.y = Offset(L["badges.offset_y"], "offsetY", -224)
    frame.fontLabel = Label(frame, Core["font_style.font"])
    frame.fontLabel:SetPoint("TOPLEFT", 18, -313)
    frame.font = G.Form:CreateFontStyle(frame, { key=PROVIDER .. ":level", width=312 })
    frame.font:SetPoint("TOPLEFT", 18, -334)
    frame.graphic = G:CreateFrame(frame, { width=312, height=70 })
    frame.graphic:SetPoint("TOPLEFT", 18, -310)
    frame.sizes = {}
    for _, id in ipairs(badgeIDs) do
        if artwork[id] then
            local slider = G.Form:CreateSlider(frame.graphic, { label=Core["font_style.size"], min=id == "upgrade" and 6 or 8,
                max=32, step=1, width=208, inputWidth=42, set=function(value) Change("size", value) end })
            slider:SetPoint("TOPLEFT")
            frame.sizes[id] = slider
        end
    end
    frame.color = G.Form:CreateColorPicker(frame.graphic, { label=Core["font_style.color"], width=80, hasAlpha=true,
        preview=function(value)
            if not IsCurrent(session) then return end
            session.previewColor = value
            RefreshPreview(session.selected)
        end,
        commit=function(value)
            if not IsCurrent(session) then return end
            session.previewColor = nil
            Change("color", value)
        end,
        cancel=function()
            if not IsCurrent(session) then return end
            session.previewColor = nil
            RefreshPreview(session.selected)
        end })
    frame.color:SetPoint("TOPRIGHT", 0, -18)
end

local function CreateDialog()
    local frame = G:CreatePanel(UIParent, { width=WIDTH, height=HEIGHT, shadow=true,
        surface="color.surface.popup", border="color.popup.border" })
    frame:Hide()
    frame:EnableMouse(true)
    frame:SetFrameStrata(MODAL_STRATA)
    frame:SetPoint("CENTER", UIParent, "CENTER")
    frame:SetClampedToScreen(true)
    local title = G:CreateText(frame, L["badges.title"], "font.size.title", "color.text.heading")
    title:SetPoint("TOPLEFT", 18, -15)
    local close = G:CreateCloseButton(frame, function() B:CloseBadgeSettings() end)
    close:SetPoint("TOPRIGHT", -18, -17)
    frame.reset = FooterButton(frame, L["badges.reset"], 138, function()
        StopDrag(true)
        ClosePickers()
        Change(nil, nil, true)
    end, "color.badge.orange", "color.badge.orange", "color.badge.orange.hover", "color.badge.orange.pressed")
    frame.reset:SetPoint("BOTTOMLEFT", 18, 16)
    frame.apply = FooterButton(frame, L["badges.apply"], 94, Apply, "color.interaction.primary", "color.border.accent",
        "color.interaction.primaryHover", "color.interaction.primaryPressed")
    frame.apply:SetPoint("BOTTOMRIGHT", -18, 16)
    local cancel = FooterButton(frame, Core["common.cancel"], 94, function() B:CloseBadgeSettings() end,
        "color.border.default", "color.border.strong", "color.border.strong", "color.surface.raised")
    cancel:SetPoint("RIGHT", frame.apply, "LEFT", -8, 0)
    frame.warning = G:CreateText(frame, "", "font.size.sm", "color.text.secondary")
    frame.warning:SetPoint("BOTTOMLEFT", 356, 46)
    CreateEditor(frame)
    CreatePreview(frame)
    G:EnableEscapeClose(frame, function() B:CloseBadgeSettings() end)
    frame:HookScript("OnHide", function()
        local edit = session
        if not edit then return end
        StopDrag(false)
        session = nil
        ClosePickers()
        local tooltipOwner = GameTooltip and GameTooltip:GetOwner()
        while tooltipOwner and tooltipOwner ~= frame do tooltipOwner = tooltipOwner:GetParent() end
        if tooltipOwner == frame then YUI.HideGameTooltip() end
        edit.config, edit.owner, edit.draft, edit.defaults, edit.before = nil, nil, nil, nil, nil
    end)
    return frame
end

function B:OpenBadgeSettings(owner)
    if not Badges or not owner or not owner:IsVisible() then return end
    local config = self:GetConfig()
    if not config then return end
    if IsCurrent(session) and session.owner == owner then return dialog end
    self:CloseBadgeSettings()
    dialog = dialog or CreateDialog()
    -- The settings root is top-level and can raise itself within DIALOG.
    local level, layer, parent = 0, MODAL_STRATA, owner
    while parent and parent ~= UIParent do
        local parentLayer = parent:GetFrameStrata()
        if (strata[parentLayer] or 0) > strata[layer] then layer = parentLayer end
        level = math.max(level, parent:GetFrameLevel())
        parent = parent:GetParent()
    end
    dialog:SetFrameStrata(layer)
    dialog:SetFrameLevel(level+20)
    local screenWidth, screenHeight = UIParent:GetSize()
    dialog:SetScale(math.min(1, math.max(1,screenWidth-16)/WIDTH, math.max(1,screenHeight-16)/HEIGHT))
    if not ownerHooks[owner] then
        ownerHooks[owner] = true
        owner:HookScript("OnHide", function(hidden)
            if session and session.owner == hidden then B:CloseBadgeSettings() end
        end)
    end
    local before = B:Copy(config.badges or {})
    local size = tonumber(config.slotSize) or 36
    session = { owner=owner, config=config, before=before, selected=Badges.IDs[1], styles={},
        draft={ badges=B:Copy(before), slotSize=size }, defaults={ slotSize=size } }
    RefreshFields()
    RefreshPreview()
    dialog:Show()
    G:ShowModalScrim(dialog)
    return dialog
end

local strings = {
    ["level"] = { "Item Level", "装等", "裝等" },
    ["upgrade"] = { "Upgrade", "升级箭头", "升級箭頭" },
    ["bind"] = { "BoE", "装绑", "裝綁" },
    ["charges"] = { "Charges", "次数", "次數" },
    ["count"] = { "Count", "件数", "件數" },
    ["quest"] = { "Quest Start", "可接任务", "可接任務" },
    ["experience_food"] = { "XP Food", "经验食物", "經驗食物" },
    ["slot_lock"] = { "Slot Lock", "格位锁定", "格位鎖定" },
    ["enabled"] = { "Show badge", "显示角标", "顯示角標" },
    ["position"] = { "Position", "位置", "位置" },
    ["auto"] = { "Auto", "自动", "自動" },
    ["auto_hint"] = { "Use the usual position for each item. Offsets still apply.", "沿用各类物品的默认位置，仍可微调偏移。", "沿用各類物品的預設位置，仍可微調偏移。" },
    ["offset_x"] = { "X Offset", "X 偏移", "X 偏移" },
    ["offset_y"] = { "Y Offset", "Y 偏移", "Y 偏移" },
    ["auto_color"] = { "Default Colors", "默认颜色", "預設顏色" },
    ["preview"] = { "Magnified Preview", "放大预览", "放大預覽" },
    ["actual_size"] = { "Actual Slot Size", "实际格子大小", "實際格子大小" },
    ["drag"] = { "Drag the selected badge", "拖动所选角标", "拖曳所選角標" },
    ["outside"] = { "This badge extends beyond an example slot.", "此角标超出了示例格子。", "此角標超出了範例格子。" },
    ["overlap"] = { "This badge overlaps another in the preview.", "此角标与另一个角标重叠。", "此角標與另一個角標重疊。" },
    ["reset"] = { "Reset This Badge", "还原本项", "還原此項" },
    ["apply"] = { "Apply", "应用", "套用" },
    ["anchor.top_left"] = { "Top left", "左上", "左上" },
    ["anchor.top"] = { "Top", "上", "上" },
    ["anchor.top_right"] = { "Top right", "右上", "右上" },
    ["anchor.left"] = { "Left", "左", "左" },
    ["anchor.center"] = { "Center", "居中", "置中" },
    ["anchor.right"] = { "Right", "右", "右" },
    ["anchor.bottom_left"] = { "Bottom left", "左下", "左下" },
    ["anchor.bottom"] = { "Bottom", "下", "下" },
    ["anchor.bottom_right"] = { "Bottom right", "右下", "右下" },
    ["scene.upgrade"] = { "Upgrade", "更高装等", "更高裝等" },
    ["scene.bind"] = { "BoE Gear", "装绑装备", "裝綁裝備" },
    ["scene.charged_gear"] = { "Charged Gear", "带次数装备", "帶次數裝備" },
    ["scene.charges"] = { "Charges", "剩余次数", "剩餘次數" },
    ["scene.charged_stack"] = { "Charged Stack", "次数与堆叠", "次數與堆疊" },
    ["scene.quest"] = { "Quest Starter", "可接任务", "可接任務" },
    ["scene.locked_stack"] = { "Locked Stack", "锁定的堆叠", "鎖定的堆疊" },
    ["scene.experience_food"] = { "XP Food", "经验食物", "經驗食物" },
    ["scene.gear"] = { "Item Level", "装备装等", "裝備裝等" },
    ["scene.count"] = { "Material Stack", "材料堆叠", "材料堆疊" },
    ["scene.locked_gear"] = { "Locked Gear", "锁定装备", "鎖定裝備" },
    ["scene.cooldown"] = { "CD & Stack", "冷却与堆叠", "冷卻與堆疊" },
    ["scene.plain"] = { "Plain Item", "普通物品", "一般物品" },
}
for index, locale in ipairs({ "enUS", "zhCN", "zhTW" }) do
    if YUI.Locale:ShouldLoad(locale) then
        local entries = {}
        for key, values in pairs(strings) do entries["badges." .. key] = values[index] end
        YUI.Locale:Register("YBags", locale, entries)
    end
end
