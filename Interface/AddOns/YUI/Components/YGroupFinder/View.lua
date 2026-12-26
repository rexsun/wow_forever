local _, YUI = ...
YUI = _G.YUI or YUI
local Finder = YUI.GroupFinder
local API = YUI.API.GroupFinder
local View = {}
Finder.View = View
View.favoriteStar = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"

local EMPTY = {}
local UNAVAILABLE = {}
local artAtlasRegions = {}
local SCOPES = { "all", "team", "player" }
local ROLES = { "TANK", "HEALER", "DAMAGER" }
local ROLE_ORDER = {}
for index, role in ipairs(ROLES) do ROLE_ORDER[role] = index end
local ROLE_DATA = {
    TANK = { "tank", "groupfinder-icon-role-micro-tank" },
    HEALER = { "healer", "groupfinder-icon-role-micro-heal" },
    DAMAGER = { "damage", "groupfinder-icon-role-micro-dps" },
}
local ROLE_ICON_SIZE = 16
local LEADER_ATLAS = "groupfinder-icon-leader"
local WITHDRAWN_TEXT = { .76, .76, .76, 1 }
local WITHDRAWN_BACKGROUND = { .16, .16, .16, 1 }
local SLOT_ALPHA = { occupied = 1, vacant = .14, unknown = .08 }
local SLOT_TINT = {
    { .58, .71, .88 },
    { .59, .81, .65 },
    { .87, .59, .57 },
}
local SLOT_SIZE, SLOT_STEP, SLOT_INSET, FORMATION_WIDTH = 29, 31, 2, 197
local CIRCLE_FILL = YUI.Assets and YUI.Assets.Core and YUI.Assets:Core("gui2\\shapes\\circle-mask.tga")
local CIRCLE_RIM = YUI.Assets and YUI.Assets.Core and YUI.Assets:Core("gui2\\shapes\\circle-border-4.tga")
local STYLE_COLOR = {
    FunSerious = { .96, .77, .43, 1 }, FunRelaxed = { .61, .85, .67, 1 },
    Learning = { .60, .81, 1, 1 }, Expert = { .84, .72, .97, 1 },
}
local DARK = {
    header = "color.surface.header", panel = "color.surface.panel", stripe = "color.surface.raised",
    well = "color.surface.sunken", content = "color.surface.sunken", empty = "color.surface.panel",
    border = "color.border.default", rule = "color.border.subtle",
    text = "color.text.primary", secondary = "color.text.secondary", muted = "color.text.muted",
    accent = "color.text.accent", selected = "color.control.active", indicator = "color.border.accent",
    control = "color.surface.raised", hover = "color.control.hover", primary = "color.accent.fill",
    gold = { .95, .81, .47, 1 }, pin = "color.surface.raised", pinAccent = "color.text.accent",
    filterSelected = "color.control.active", section = "color.surface.raised",
}
local NATIVE = {
    header = { .105, .085, .067, .96 }, panel = { .106, .098, .087, 1 }, stripe = { .124, .115, .103, 1 },
    well = { .055, .046, .036, 1 }, content = { .058, .050, .043, 1 }, empty = { .088, .074, .059, 1 },
    border = { .33, .27, .20, 1 }, rule = { .23, .20, .16, .72 },
    text = { .97, .93, .86, 1 }, secondary = { .84, .79, .70, 1 }, muted = { .72, .67, .58, 1 },
    accent = { 1, .86, .51, 1 }, selected = { .19, .157, .111, 1 }, indicator = { .81, .64, .36, 1 },
    control = { .146, .114, .078, 1 }, hover = { .21, .163, .108, 1 }, primary = { .48, .055, .035, 1 },
    gold = { .96, .81, .44, 1 }, pin = { .17, .132, .084, 1 }, pinAccent = { 1, .86, .51, 1 },
    filterSelected = { .37, .26, .10, 1 }, section = { .149, .137, .122, 1 },
}
local ART_TEXT = { 1, .96, .85, 1 }
local CLEAR = { 0, 0, 0, 0 }
local FONT_SIZE = 14
local PANEL_BUTTON_LABEL_INSET = 7
local TEAM_HEIGHT, PLAYER_HEIGHT, DUNGEON_HEIGHT = 46, 94, 75
local SECTION_HEIGHT, TEAM_HEADER_HEIGHT, GAP = 32, 22, 6
local ACTIVITY_HEIGHT, ACTIVITY_STEP = 24, 27
local FILTER_HEIGHT = 21
local COMPOSITION_FILTERS = {
    { key = "differentClass", label = "different_class" },
    { key = "differentArmor", label = "different_armor" },
}
local WINDOW_MARGIN = 16
local DUNGEON_DOCK_MIN_WIDTH, DUNGEON_PANE_MIN_WIDTH, DUNGEON_PANE_MAX_WIDTH = 1008, 190, 206
local SCROLL_STEP, SCROLL_DURATION, TOP_LINK_SPACE = 100, .12, 26
local PUBLISHER_WIDTH, PUBLISHER_HEIGHT = 620, 384
local PUBLISHER_ACTIVITY_COLUMNS, PUBLISHER_ACTIVITY_STEP = 3, 30
local PUBLISHER_ACTIVITY_HEIGHT = 3 * PUBLISHER_ACTIVITY_STEP
local PUBLISHER_SCRIM = { 0, 0, 0, .68 }
local SILENT_STYLE = { silent = true }
local REFRESH_STYLE = { silent = true, force = true }
local STYLE_ALL = "all"
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil
local unpack = unpack or table.unpack

local function L(key)
    local fullKey = "view." .. key
    local locale = Finder.L
    if not locale and YUI.Locale then locale = YUI.Locale:Get("GroupFinder") end
    return locale and locale[fullKey] or fullKey
end

local function Format(key, ...)
    local value = L(key)
    if value == "view." .. key then return value end
    return value:format(...)
end

local function Display(value)
    if value == nil then return "" end
    return (tostring(value):gsub("[%c]", " "):gsub("|", "||"))
end

local function GUI()
    return YUI.GUI2
end

local function Color(key)
    local color = (View.native and NATIVE or DARK)[key] or key
    if type(color) == "table" then return unpack(color) end
    return GUI():GetColor(color)
end

local function SingleLine(label)
    label:SetWordWrap(false)
    if label.SetMaxLines then label:SetMaxLines(1) end
    return label
end

local function Label(parent, size, justify)
    return SingleLine(GUI():CreateText(parent, "", size or FONT_SIZE, nil, justify or "LEFT"))
end

local function SetText(label, value, key)
    -- 仅更新颜色时不读取备注等受限文字。
    if value ~= nil and label:GetText() ~= value then label:SetText(value) end
    key = key or "text"
    local color = (View.native and NATIVE or DARK)[key] or key
    if type(color) == "table" then
        label.gui2ColorKey, label.gui2ColorFallback = nil, nil
        if color.r then label:SetTextColor(color.r, color.g, color.b, 1)
        else label:SetTextColor(unpack(color)) end
    elseif label.gui2ColorKey ~= color then
        GUI():SetTextColorKey(label, color)
    end
end

local function Texture(parent, layer, subLevel)
    return GUI():CreateTexture(parent, { layer = layer or "ARTWORK", subLevel = subLevel })
end

local function Paint(texture, color)
    texture:SetColorTexture(Color(color))
end

local function Shade(texture, color, left, right)
    if texture.finderShadeSkin == View.skin and texture.finderShadeColor == color
        and texture.finderShadeLeft == left and texture.finderShadeRight == right then return end
    texture.finderShadeSkin, texture.finderShadeColor = View.skin, color
    texture.finderShadeLeft, texture.finderShadeRight = left, right
    local r, g, b = Color(color)
    if texture.SetGradient and CreateColor then
        texture:SetColorTexture(1, 1, 1, 1)
        texture:SetGradient("HORIZONTAL", CreateColor(r, g, b, left), CreateColor(r, g, b, right))
    else
        texture:SetColorTexture(r, g, b, (left + right) * .5)
    end
end

local function Fill(parent, layer, subLevel)
    local texture = Texture(parent, layer or "BACKGROUND", subLevel)
    texture:SetAllPoints(parent)
    return texture
end

-- 窗口和可视行池共用这批控件。只在切换信标皮肤时更改半径覆盖值。
View.cornerSurfaces = {}
function View:BindCorners(frame, border, kind)
    local gui = GUI()
    if not gui.InitTextureCorners then return end
    gui:InitTextureCorners(frame, frame.fill, { border = border, radius = View.native and 0 or nil }, kind or "control")
    if frame.SetCornerRadius then self.cornerSurfaces[#self.cornerSurfaces + 1] = frame end
end

local function AddRule(parent)
    local rule = Texture(parent, "OVERLAY")
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    return rule
end

local function Place(object, parent, x, y, width, height)
    if x == object.finderX and y == object.finderY and width == object.finderWidth and height == object.finderHeight then return end
    object.finderX, object.finderY, object.finderWidth, object.finderHeight = x, y, width, height
    object:ClearAllPoints()
    object:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    object:SetSize(width, height)
end

local function Atlas(texture, source)
    if source ~= texture.finderArt then
        texture.finderArt = source
        texture:SetTexture(nil)
        local file = type(source) == "number" and source
            or type(source) == "string" and (source:find("[\\/]") and source or source:match("^%d+$") and tonumber(source))
        if file then
            texture:SetTexture(file)
            texture:SetTexCoord(0, 1, 0, 1)
        elseif type(source) == "string" and source ~= "" then
            texture:SetAtlas(source, false)
        end
    end
    texture:SetShown(source ~= nil and source ~= "")
end

local function DungeonAspect(source)
    local dungeons = Finder.Dungeons
    return dungeons and dungeons.GetArtAspect and dungeons:GetArtAspect(source)
        or source == "groupfinder-background-dungeons" and 333 / 96 or 2
end

local function IsArtFile(source)
    return type(source) == "number" or type(source) == "string" and source:find("\\", 1, true) ~= nil
end

local function ResolveDungeonArt(texture, source, fallback)
    if texture.finderDungeonRequest ~= source then
        texture.finderDungeonRequest = source
        local isFile = IsArtFile(source)
        texture.finderDungeonFailed = isFile and texture:SetTexture(source) == false
        if isFile then
            texture.finderArt = not texture.finderDungeonFailed and source or nil
            texture.finderCropSource = nil
        end
    end
    if texture.finderDungeonFailed then return fallback end
    return source
end

local function ArtAtlasRegion(source)
    local region = artAtlasRegions[source]
    if region == nil then
        local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(source)
        region = info and { info.leftTexCoord or 0, info.rightTexCoord or 1,
            info.topTexCoord or 0, info.bottomTexCoord or 1 } or false
        artAtlasRegions[source] = region
    end
    return region or nil
end

local function NativeDungeonPaneMinHeight()
    local getAtlasInfo = C_Texture and C_Texture.GetAtlasInfo
    local top = getAtlasInfo and getAtlasInfo("UI-Frame-Metal-CornerTopLeft")
    local bottom = getAtlasInfo and getAtlasInfo("UI-Frame-Metal-CornerBottomLeft")
    -- The native top and bottom corners extend 16 and 3 units outside the frame.
    -- Fall back to the larger Forever atlas dimensions and leave room for the vertical edge.
    return ceil((top and top.height or 95) + (bottom and bottom.height or 100) - 19) + GAP
end

local function DungeonArt(texture, source, width, height, aspect)
    local rebound = texture.finderArt ~= source
    Atlas(texture, source)
    if not source or source == "" then
        texture.finderCropSource = nil
        return
    end
    if not rebound and texture.finderCropSource == source and texture.finderCropWidth == width
        and texture.finderCropHeight == height then return end
    local region
    if IsArtFile(source) then
        local dungeons = Finder.Dungeons
        region = dungeons and dungeons.GetArtRegion and dungeons:GetArtRegion(source)
    else
        region = ArtAtlasRegion(source)
        if not region then return end
    end
    texture.finderCropSource, texture.finderCropWidth, texture.finderCropHeight = source, width, height
    local x = .5 * min(1, width / (height * aspect))
    local y = .5 * min(1, aspect * height / width)
    if region then
        local du, dv = region[2] - region[1], region[4] - region[3]
        texture:SetTexCoord(region[1] + (.5 - x) * du, region[1] + (.5 + x) * du,
            region[3] + (.5 - y) * dv, region[3] + (.5 + y) * dv)
    else
        texture:SetTexCoord(.5 - x, .5 + x, .5 - y, .5 + y)
    end
end

local function HideTooltip(owner)
    local tooltip = GUI().Tooltip
    if tooltip then tooltip:Hide(owner) end
    if View.tooltipOwner == owner then
        local row = owner.finderRow or owner
        if row.highlight then row.highlight:Hide() end
        View.tooltipOwner, View.tooltipEntry = nil, nil
    end
end

local function ShowTooltip(owner, title, content, singleLine)
    local tooltip = GUI().Tooltip
    if not tooltip or not title or title == "" then return end
    if View.tooltipOwner and View.tooltipOwner ~= owner then HideTooltip(View.tooltipOwner) end
    View.tooltipOwner, View.tooltipEntry = owner, nil
    tooltip:Show(owner, { title = title, content = content, singleLine = singleLine })
end

local function RecommendedLevelText(low, high)
    if low and high then return Format("dungeons.level_range", low, high) end
    if low then return Format("dungeons.level_min", low) end
    if high then return Format("dungeons.level_max", high) end
end

local function ShowButtonTooltip(button)
    local level = RecommendedLevelText(button.finderTooltipLow, button.finderTooltipHigh)
    ShowTooltip(button, button.finderTooltip, level and function(body) body:AddLine(level, "secondary") end)
end

local function ActivityText(entry)
    if entry.activityNames then return Format("activity.count", #entry.activityIDs) end
    return Display(entry.activity)
end

local function PlayerActivityText(entry)
    local names = entry.activityNames
    if names and #names > 1 then
        return Format("activity.preview", Display(names[1]), Display(names[2]), #entry.activityIDs)
    end
    return ActivityText(entry)
end

local function NoteText(entry)
    return entry.commentMarkup or Display(entry.comment)
end

local function BindListingDetails(owner, entry)
    owner.finderEntry = entry
    owner.comment:SetText(entry and NoteText(entry) or "")
    SetText(owner.comment, nil, "muted")
end

local ListingTooltip

local function LeaveListing(owner)
    HideTooltip(owner)
    local window = View.window
    local hold = window and window.resultHold
    local row = owner.finderRow or owner
    if hold and hold.row == row and not window.applying and not (row.IsMouseOver and row:IsMouseOver()) then
        window.resultHold = nil
        if View.state then View:Render(View.state) end
    end
end

local function PaintCheckMark(button, selected, hover)
    if View.native then
        Atlas(button.markBG, "Interface\\Buttons\\UI-CheckBox-Up")
        Atlas(button.mark, "Interface\\Buttons\\UI-CheckBox-Check")
    else
        button.markBG.finderArt = nil
        Paint(button.markBG, hover and "border" or "rule")
        Atlas(button.mark, "uitools-icon-checkmark")
    end
    button.mark:SetVertexColor(Color(View.native and "text" or "accent"))
    button.mark:SetShown(selected == true)
end

function View.RefreshButtonBorder(button)
    local kind = button.finderKind
    if button.finderRoleTint and button.finderSelected then
        local r, g, b = unpack(button.finderRoleTint)
        GUI():SetBorderColor(button, r, g, b, .80)
        return
    end
    local clear = button.finderFlat or (View.native and button.finderNative)
    local border = clear and CLEAR or (kind == "primary" or button.finderSelected or button.finderEmphasis)
        and "indicator" or "border"
    GUI():SetBorderColor(button, Color(border))
end

local function PaintButton(button)
    local selected, pressed, hover = button.finderSelected, button.finderDown, button.finderHover
    local kind = button.finderKind
    local filter = kind == "filter"
    local quiet = kind == "quiet"
    local primary, emphasis = kind == "primary", button.finderEmphasis
    local useNative = View.native and button.finderNative ~= nil
    local fill = pressed and "well" or (selected and (not button.mark or button.finderHighlightCheck)) and "selected" or hover and "hover"
        or primary and "primary" or quiet and "panel" or not button.finderFlat and "control" or CLEAR
    if filter and not pressed then fill = selected and "filterSelected" or hover and "hover" or "well" end
    Paint(button.fill, useNative and CLEAR or fill)
    View.RefreshButtonBorder(button)
    button:SetAlpha(button.finderDisabled and .45 or 1)
    if button.indicator then
        Paint(button.indicator, "indicator")
        button.indicator:SetShown(selected == true)
    end
    if button.finderNative then
        local native = button.finderNative
        native:SetShown(useNative)
        if useNative and native.SetButtonState then
            local enabled = not button.finderDisabled
            native:SetEnabled(enabled)
            if enabled then native:SetButtonState(pressed and "PUSHED" or "NORMAL") end
            local script = (primary or kind == "secondary")
                and native:GetScript(not enabled and "OnDisable" or pressed and "OnMouseDown" or "OnMouseUp")
            if script then script(native) end
            if native.LockHighlight then
                if hover and enabled then native:LockHighlight() else native:UnlockHighlight() end
            end
        end
    end
    if button.mark then PaintCheckMark(button, selected, hover) end
    if button.icon then
        button.icon:SetShown(button.icon.finderArt ~= nil and not (useNative and kind == "close"))
        if kind == "header" then button.icon:SetVertexColor(Color(hover and "accent" or "secondary")) end
    end
    local text = (selected or emphasis) and "accent" or primary and (View.native and "accent" or "color.accent.text")
        or quiet and hover and "accent" or (quiet or filter) and "secondary" or "text"
    SetText(button.text, nil, selected and button.finderRoleTint or text)
    if primary or kind == "secondary" then
        local offset = useNative and (pressed and -2 or -1) or 0
        if button.finderLabelOffset ~= offset then
            button.finderLabelOffset = offset
            button.text:ClearAllPoints()
            button.text:SetPoint("TOPLEFT", PANEL_BUTTON_LABEL_INSET, offset)
            button.text:SetPoint("BOTTOMRIGHT", -(button.finderLabelRightInset or PANEL_BUTTON_LABEL_INSET), offset)
        end
    end
    if button.finderRoleTint then
        local r, g, b = unpack(button.finderRoleTint)
        if button.roleIcon then button.roleIcon:SetAlpha(selected and 1 or .80) end
        if selected then
            button.fill:SetColorTexture(r * .19, g * .19, b * .19, 1)
        end
    end
end

local function ButtonTarget(button)
    local row = button.finderRow
    if row then return row.resultID, row.finderEntry and row.finderEntry.name end
    return button.finderID
end

local function MakeButton(parent, kind, callback, icon)
    local g = GUI()
    local button = g:CreateButtonFrame(parent, { clicks = "LeftButtonUp" })
    button.finderKind = kind
    button.fill = Fill(button, "BACKGROUND", -2)
    g:CreateBorder(button, "color.border.default")
    button.finderFlat = kind == "quiet" or kind == "header" or kind == "tab" or kind == "activity" or kind == "scope"
    if not button.finderFlat then View:BindCorners(button, true) end
    button.RefreshTheme = View.RefreshButtonBorder
    local template = (kind == "primary" or kind == "secondary") and "UIPanelButtonTemplate"
        or kind == "icon" and "UIPanelSquareButton"
        or kind == "close" and "UIPanelCloseButtonNoScripts" or nil
    if template then
        -- The template is decoration. The GUI2 button retains mouse input in both skins.
        local native = g:CreateButtonFrame(button, { template = template })
        button.finderNative = native
        if kind == "icon" and native.icon then native.icon:Hide() end
        if kind == "secondary" and native.Left and native.Middle and native.Right then
            for _, part in ipairs({ native.Left, native.Middle, native.Right }) do
                part:SetDesaturated(true)
                part:SetVertexColor(.87, .82, .74)
            end
            local highlight = native.GetHighlightTexture and native:GetHighlightTexture()
            if highlight then highlight:SetDesaturated(true) end
        end
        native:EnableMouse(false)
        native:SetAllPoints(button)
        button:SetFrameLevel(parent:GetFrameLevel() + 2)
        native:SetFrameLevel(button:GetFrameLevel() - 1)
        native:Hide()
    end
    button.text = Label(button, kind == "filter" and FONT_SIZE - 2 or FONT_SIZE, "CENTER")
    button.text:SetJustifyV("MIDDLE")
    button.text:SetPoint("LEFT", 3, 0)
    button.text:SetPoint("RIGHT", -3, 0)
    if icon then
        button.icon = Texture(button, "OVERLAY")
        local size = kind == "header" and 18 or 14
        button.icon:SetSize(size, size)
        button.icon:SetPoint("CENTER")
        Atlas(button.icon, icon)
    end
    if kind == "tab" or kind == "scope" then button.indicator = AddRule(button) end
    if kind == "tab" then button.indicator:SetHeight(2) end
    button:SetScript("OnClick", function(owner)
        local pressed, pressedName = owner.finderPressedID, owner.finderPressedName
        owner.finderPressedID, owner.finderPressedName = nil, nil
        local target, name = ButtonTarget(owner)
        if not owner.finderDisabled and (pressed == nil or (pressed == target and pressedName == name)) then callback(owner) end
    end)
    button:SetScript("OnEnter", function(owner)
        owner.finderHover = not owner.finderDisabled
        PaintButton(owner)
        if owner.finderRow then ListingTooltip(owner) else ShowButtonTooltip(owner) end
    end)
    button:SetScript("OnLeave", function(owner)
        owner.finderHover, owner.finderDown = nil, nil
        PaintButton(owner)
        if owner.finderRow then LeaveListing(owner) else HideTooltip(owner) end
    end)
    button:SetScript("OnMouseDown", function(owner)
        if not owner.finderDisabled then
            owner.finderPressedID, owner.finderPressedName = ButtonTarget(owner)
            owner.finderDown = true
            PaintButton(owner)
        end
    end)
    button:SetScript("OnMouseUp", function(owner)
        owner.finderDown = nil
        PaintButton(owner)
    end)
    return button
end

local function SetButton(button, label, enabled, selected, tooltip)
    if button.finderKind == "header" then
        if button.finderSkin == View.skin and button.finderDisabled == (not enabled)
            and button.finderTooltip == tooltip then return end
        button.finderSkin = View.skin
        if not enabled then button.finderHover, button.finderDown = nil, nil end
    end
    if button.finderDown and button.finderPressedID ~= nil then
        local target, name = ButtonTarget(button)
        if button.finderPressedID ~= target or button.finderPressedName ~= name then button.finderDown = nil end
    end
    local disabled = not enabled
    if button.finderDisabled ~= disabled then button:SetEnabled(enabled) end
    button.finderDisabled = disabled
    button.finderSelected = selected
    button.finderTooltip = tooltip
    if button.text:GetText() ~= label then button.text:SetText(label) end
    PaintButton(button)
end

local function MakeFilterChip(parent, onClick, compact, icon)
    local button = MakeButton(parent, "filter", onClick, icon)
    local padding = compact and 10 or 13
    button.filterPadding = 2 * padding
    button.text:ClearAllPoints()
    button.text:SetPoint("TOPLEFT", padding, 0)
    button.text:SetPoint("BOTTOMRIGHT", -padding, 0)
    button.remove = Texture(button, "OVERLAY")
    local removeSize = compact and 7 or 9
    button.remove:SetSize(removeSize, removeSize)
    if button.icon then
        button.remove:SetPoint("TOPRIGHT", -2, -2)
    else
        button.remove:SetPoint("RIGHT", compact and -2 or -4, 0)
    end
    Atlas(button.remove, GUI():GetSettingsIcon("x"))
    return button
end

local function PaintFilterChip(button, label, selected, tooltip)
    if button.filterText ~= label or button.finderSelected ~= selected
        or button.filterSkin ~= View.skin or button.finderTooltip ~= tooltip
    then
        SetButton(button, label, true, selected, tooltip)
        button.filterWidth = button.icon and 33 or ceil(button.text:GetStringWidth()) + button.filterPadding
        button.remove:SetShown(selected)
        button.remove:SetVertexColor(Color("accent"))
        button.filterText, button.filterSkin = label, View.skin
    end
    return button.filterWidth
end

local function MakePublishButton(parent, kind)
    local button = MakeButton(parent, kind, function() Finder:Publish() end)
    if button.SetMotionScriptsWhileDisabled then button:SetMotionScriptsWhileDisabled(true) end
    return button
end

local function SetPublishButton(button, label, state)
    local enabled = state.canPublish == true
    local tooltip = not enabled and L("publish_block." .. (state.publishBlock or "unavailable")) or nil
    local previous = button.finderTooltip
    SetButton(button, label, enabled, false, tooltip)
    if View.tooltipOwner == button and tooltip ~= previous then
        if tooltip then ShowTooltip(button, tooltip) else HideTooltip(button) end
    end
end

local function CreateCheckMark(button)
    local box = GUI():CreateFrame(button, { width = 17, height = 17, mouse = false })
    box.fill = Fill(box, "ARTWORK")
    View:BindCorners(box, false)
    button.markBox, button.markBG = box, box.fill
    button.mark = Texture(box, "OVERLAY")
    button.mark:SetAllPoints(button.markBG)
end

local function CheckMark(button)
    CreateCheckMark(button)
    button.markBox:SetPoint("LEFT", 5, 0)
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", 23, 0)
    button.text:SetPoint("RIGHT", -6, 0)
    button.text:SetJustifyH("LEFT")
end

local function CloseTeamMenu(window)
    local session = window.teamMenu
    if not session then return false end
    window.teamMenu = nil
    session.invalidated = true
    session.menu:Close()
    return true
end

local function CloseDropdown(window)
    local closed = CloseTeamMenu(window)
    local gui = GUI()
    local anchor = gui.DropdownFrame and gui.DropdownFrame.anchor
    local card = window.publisherCard
    if not anchor then return closed end
    if anchor == window.style or anchor == window.playerSort or anchor == window.playerArea or (card and anchor == card.style)
        or (window.favoriteList and anchor == window.favoriteList.filter)
    then
        gui:CloseDropdown(false)
        return true
    end
    return closed
end

local function HandleEscape(window)
    if not CloseDropdown(window) then
        local state = View.state
        if window.favoriteEditor and window.favoriteEditor:IsShown() then window.favoriteEditor:Hide()
        elseif window.favoriteList and window.favoriteList:IsShown() then window.favoriteList:Hide()
        elseif window.hiddenList and window.hiddenList:IsShown() then window.hiddenList:Hide()
        elseif state and state.publishing then Finder:ClosePublisher()
        elseif window.activitiesExpanded then window.setActivityPicker(false)
        elseif state and state.showDungeons and state.dungeonsFloating then Finder:DismissDungeons()
        else Finder:Close(); return end
    end
    -- GUI2 disables the keyboard handler on Escape. This window owns another step underneath.
    if window.root:IsShown() and window.root.EnableKeyboard then window.root:EnableKeyboard(true) end
end

local function MakeResultMenu(parent, optionsFor, onSelect)
    local g = GUI()
    local button = MakeButton(parent, "control", function(owner)
        local open = g.DropdownFrame
        if open and open.anchor == owner then g:CloseDropdown(false); return end
        local options = optionsFor(View.state)
        g:OpenDropdown(owner, options, onSelect, nil, 216, nil, View.native and "native" or nil)
    end)
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", 9, 0)
    button.text:SetPoint("RIGHT", -22, 0)
    button.text:SetJustifyH("LEFT")
    local arrow = g:CreateDropdownArrowGlyph(button)
    arrow:SetPoint("RIGHT", -9, 0)
    return button
end

local function PlayerSortOptions(state)
    local options = {}
    local locations = state.locations
    local current = locations and locations.sort or state.playerSort
    for index, sort in ipairs({ "native", "levelDesc", "levelAsc", "localZone", "dungeon" }) do
        if index <= 3 or locations then
            options[index] = { value = sort, text = L("sort." .. sort), checked = sort == current,
                disabled = index > 3 and not Finder.Locations.Available(locations, sort) }
        end
    end
    return options
end

function View.PlayerAreaOptions(state)
    local options = {}
    local current = state.locations.filter or "all"
    for index, mode in ipairs({ "all", "localZone", "localNear", "dungeon", "dungeonNear" }) do
        options[index] = { value = mode, text = L("area." .. mode), checked = mode == current,
            disabled = not Finder.Locations.Available(state.locations, mode) }
    end
    return options
end

local function PaintStyleField(style)
    if style.text then style.text:SetTextColor(Color(style.gui2Disabled and "muted" or "text")) end
end

local function PaintQueryField(query)
    local focused = query:HasFocus()
    query:SetTextColor(Color("text"))
    query.searchIcon:SetVertexColor(Color(focused and "accent" or "muted"))
    if query.placeholder then SetText(query.placeholder, nil, "muted") end
end

local function SetFieldFont(field)
    if field and field.SetFont then field:SetFont(GUI():GetFont("font.family.body"), FONT_SIZE, "") end
end

local function SyncLevelFields(range, state)
    local filters = state.resultFilters and state.resultFilters.player or EMPTY
    if not range.low:HasFocus() then range.low:SetValue(filters.minLevel or "", true) end
    if not range.high:HasFocus() then range.high:SetValue(filters.maxLevel or "", true) end
    local cap = tostring(state.playerLevelCap or 60)
    if range.high.placeholder and range.high.placeholder:GetText() ~= cap then range.high.placeholder:SetText(cap) end
end

local function SetStyleFont(style)
    if style.text then SingleLine(style.text); SetFieldFont(style.text) end
end

local function StyleQueryField(query, placeholderKey)
    local g = GUI()
    query.searchIcon = Texture(query, "ARTWORK")
    query.searchIcon:SetPoint("LEFT", 8, 0)
    query.searchIcon:SetSize(13, 13)
    Atlas(query.searchIcon, g:GetSettingsIcon("search"))
    SetFieldFont(query)
    if query.SetTextInsets then query:SetTextInsets(28, 8, 0, 0) end
    if query.placeholder then
        query.placeholder:SetText(L(placeholderKey))
        query.placeholder:ClearAllPoints()
        query.placeholder:SetPoint("LEFT", 28, 0)
        query.placeholder:SetPoint("RIGHT", -8, 0)
        SingleLine(query.placeholder)
        SetFieldFont(query.placeholder)
    end
    query:HookScript("OnEditFocusGained", PaintQueryField)
    query:HookScript("OnEditFocusLost", PaintQueryField)
end

local function StopViewportScroll(clip)
    local motion = clip.scrollAnimation
    clip.scrollAnimation, clip.wheelTarget = nil, nil
    if motion then motion:Stop() end
end

local function ScrollViewport(clip, value)
    local offset = max(0, min(clip.total - clip.extent, floor(value + .5)))
    if offset == clip.offset then return end
    clip.offset = offset
    clip.scrollbar:SetScrollState(offset + 1, clip.total, clip.extent, true)
    clip.render(clip)
end

local function AnimateViewport(clip, target, duration)
    StopViewportScroll(clip)
    if target == clip.offset then return end
    local motion = GUI():PlayControlMotion(clip, "group-finder-scroll", {
        owner = clip, from = clip.offset, to = target, duration = duration, easing = "sineOut",
        onUpdate = function(value) ScrollViewport(clip, value) end,
        onFinished = function(_, _, finished)
            if not finished then return end
            clip.scrollAnimation, clip.wheelTarget = nil, nil
            ScrollViewport(clip, target)
        end,
    })
    if motion and motion:IsPlaying() then
        clip.scrollAnimation, clip.wheelTarget = motion, target
    else
        ScrollViewport(clip, target)
    end
end

local function CreateViewport(parent, step, render, smooth)
    local clip = GUI():CreateFrame(parent, { mouseWheel = true })
    clip:SetClipsChildren(true)
    clip.step, clip.offset, clip.total, clip.extent, clip.render = step, 0, 0, 1, render
    clip.smooth, clip.browsing = smooth, smooth
    clip.scrollbar = GUI():CreateVirtualScrollBar(parent, {
        width = 10,
        onFirstIndexChanged = function(first)
            StopViewportScroll(clip)
            clip.offset = first - 1
            render(clip)
        end,
    })
    clip:SetScript("OnMouseWheel", function(owner, delta)
        if delta == 0 then return end
        local step = (owner.browsing and -delta or (delta > 0 and -1 or 1)) * owner.step
        local pending = owner.wheelTarget
        local base = pending and (pending - owner.offset) * step > 0 and pending or owner.offset
        local target = max(0, min(owner.total - owner.extent, base + step))
        if owner.smooth then
            if target ~= pending then AnimateViewport(owner, target, SCROLL_DURATION) end
        else
            ScrollViewport(owner, target)
        end
    end)
    clip.scrollbar:SetScript("OnMouseWheel", function(_, delta) clip:GetScript("OnMouseWheel")(clip, delta) end)
    return clip
end

function View:SetScrollOptions(options)
    local window = self.window
    if not window then return end
    local smooth = not options or options.smoothScroll ~= false
    local step = options and options.scrollStep or SCROLL_STEP
    local results, dungeons = window.results, window.dungeonList
    if not smooth then
        if results.smooth then StopViewportScroll(results) end
        if dungeons.smooth then StopViewportScroll(dungeons) end
    end
    results.smooth, results.step = smooth, step
    dungeons.smooth, dungeons.step = smooth, step
end

local function SetScroll(clip, total, extent, reset)
    clip.total, clip.extent = total, extent
    if reset or (clip.wheelTarget and clip.wheelTarget > max(0, total - extent)) then StopViewportScroll(clip) end
    clip.offset = reset and 0 or max(0, min(total - extent, clip.offset))
    clip.scrollbar:SetScrollState(clip.offset + 1, total, extent, true)
end

local function CreateRail(parent, category, select)
    local rail = GUI():CreateFrame(parent, { mouseWheel = category })
    rail.index, rail.buttons, rail.category = 1, {}, category
    rail.select = select
    return rail
end

local function MakeActivityFilter(parent, select)
    local button = MakeButton(parent, "activity", function(owner) select(owner.finderID) end)
    CheckMark(button)
    return button
end

local function SetRailButton(button, item, enabled, selected)
    local changed = button.finderID ~= item.id or button.finderTooltip ~= item.name
        or button.finderTooltipLow ~= item.low or button.finderTooltipHigh ~= item.high
    button.finderID = item.id
    button.finderTooltipLow, button.finderTooltipHigh = item.low, item.high
    SetButton(button, item.name, enabled, selected, item.name)
    button:Show()
    if changed and View.tooltipOwner == button then
        if button:IsMouseOver() then ShowButtonTooltip(button) else HideTooltip(button) end
    end
end

local function DrawRail(rail)
    local visible, x = 0, 0
    local items = rail.items
    local overflow = rail.contentWidth > rail.width
    local viewport = rail.width - (overflow and 48 or 0)
    rail.index = overflow and min(rail.index, max(1, #items)) or 1
    local enabled = View.state.searchEnabled == true
    for i = rail.index, #items do
        local item = items[i]
        local width = min(item.width, viewport)
        if x + width > viewport then break end
        visible = visible + 1
        local button = rail.buttons[visible]
        if not button then
            button = MakeButton(rail, "tab", function(owner) rail.select(owner.finderID) end)
            button.icon = Texture(button, "OVERLAY")
            button.icon:SetPoint("LEFT", 7, 0)
            button.icon:SetSize(17, 17)
            rail.buttons[visible] = button
        end
        Atlas(button.icon, item.atlas)
        button.text:ClearAllPoints()
        button.text:SetPoint("LEFT", item.atlas and 28 or 7, 0)
        button.text:SetPoint("RIGHT", -7, 0)
        Place(button, rail, x, 0, width, rail.height)
        SetRailButton(button, item, enabled, item.id == View.state.categoryID)
        x = x + width + 4
    end
    for i = visible + 1, #rail.buttons do
        local button = rail.buttons[i]
        if View.tooltipOwner == button then HideTooltip(button) end
        button.finderID = nil
        button:Hide()
    end
    rail.canMoveNext = rail.index + visible <= #items
    rail.prev:SetShown(overflow)
    rail.next:SetShown(overflow)
    Place(rail.prev, rail, viewport + 3, 0, 21, rail.height)
    Place(rail.next, rail, viewport + 26, 0, 21, rail.height)
    SetButton(rail.prev, "", rail.index > 1)
    SetButton(rail.next, "", rail.canMoveNext)
end

local function MoveRail(rail, amount)
    if amount < 0 and rail.index == 1 or amount > 0 and not rail.canMoveNext then return end
    rail.index = rail.index + amount
    DrawRail(rail)
end

local function AddRailControls(rail)
    rail.prev = MakeButton(rail, "icon", function() MoveRail(rail, -1) end, "uitools-icon-chevron-left")
    rail.next = MakeButton(rail, "icon", function() MoveRail(rail, 1) end, "uitools-icon-chevron-right")
    rail:SetScript("OnMouseWheel", function(owner, delta) MoveRail(owner, delta > 0 and -1 or 1) end)
end

local Lower = strlower or string.lower

local function MeasureRail(window, rail, source)
    if rail.source == source then return end
    -- A rail only retains buttons that have fit in a viewport. This list holds measured data, not widgets.
    rail.source, rail.items, rail.contentWidth, rail.maxItemWidth = source, {}, 0, 0
    if not rail.category then rail.byID = {} end
    local dungeons = not rail.category and View.state.canShowDungeons and Finder.Dungeons
    for i, entry in ipairs(source) do
        local name = Display(entry.name)
        window.measure:SetText(name)
        local width = max(48, ceil(window.measure:GetStringWidth()) + ((entry.atlas or not rail.category) and 34 or 16))
        local item = { id = entry.id, name = name, atlas = entry.atlas, width = width }
        if dungeons then item.low, item.high = dungeons:GetRecommendedLevels(entry) end
        rail.items[i] = item
        if rail.byID then
            item.searchName = Lower(tostring(entry.name or ""))
            rail.byID[item.id] = item
        end
        rail.contentWidth = rail.contentWidth + width + 4
        rail.maxItemWidth = max(rail.maxItemWidth, width)
    end
    if dungeons and #source > 1 then
        local player = View.state.player
        local ids = dungeons:GetOrderedActivityIDs(source, player and player.level)
        for index, id in ipairs(ids) do rail.items[index] = rail.byID[id] end
    end
    rail.contentWidth = max(0, rail.contentWidth - 4)
end

local function GetClassToken(value)
    if type(value) ~= "string" then return nil end
    local normalized = value:upper()
    if CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[normalized] then return normalized end
    for token, label in pairs(LOCALIZED_CLASS_NAMES_MALE or EMPTY) do
        if label == value or (LOCALIZED_CLASS_NAMES_FEMALE or EMPTY)[token] == value then return token end
    end
    return normalized
end

local function ClassColor(token)
    return token and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or EMPTY)[token]
end

local function ClassName(value)
    local token = GetClassToken(value)
    return Display((LOCALIZED_CLASS_NAMES_MALE or EMPTY)[token] or (LOCALIZED_CLASS_NAMES_FEMALE or EMPTY)[token] or value)
end

local function ClassText(label, name, class)
    local color = ClassColor(GetClassToken(class))
    SetText(label, Display(name), color)
end

local function TintText(text, r, g, b)
    if text == "" or not r then return text end
    return ("|cff%02x%02x%02x%s|r"):format(floor(r * 255 + .5), floor(g * 255 + .5), floor(b * 255 + .5), text)
end

local function TooltipName(name, class)
    local color = ClassColor(GetClassToken(class))
    if color then return TintText(name, color.r, color.g, color.b) end
    return name
end

local function TooltipLevel(level, color)
    local text = Display(level)
    return color and TintText(text, unpack(color)) or text
end

local function SpecText(spec, class)
    local name = Display(spec)
    return name ~= ClassName(class) and name or ""
end

local function AddAtlas(text, atlas, width, height)
    return text .. (" |A:%s:%d:%d|a"):format(atlas, height, width)
end

local function AddRoleIcons(text, member)
    local role = ROLE_DATA[member.role]
    if role then return AddAtlas(text, role[2], ROLE_ICON_SIZE, ROLE_ICON_SIZE) end
    for _, key in ipairs(ROLES) do
        local data = ROLE_DATA[key]
        if member.roles and member.roles[data[1]] then text = AddAtlas(text, data[2], ROLE_ICON_SIZE, ROLE_ICON_SIZE) end
    end
    return text
end

local function PlayerHeading(entry)
    local prefix = AddRoleIcons(TooltipLevel(entry.level, entry.levelColor), entry)
    local name = TooltipName(Display(entry.name), entry.class)
    return prefix ~= "" and prefix:gsub("^ ", "") .. "  " .. name or name
end

local FIGURE_SPACE = " "

local function TeamMemberHeading(name, level, class, levelColor, member)
    local prefix = FIGURE_SPACE:rep(max(0, 3 - #Display(level))) .. TooltipLevel(level, levelColor)
    local role = ROLE_DATA[member.role]
    if role then prefix = AddAtlas(prefix, role[2], ROLE_ICON_SIZE, ROLE_ICON_SIZE)
    else prefix = prefix .. " " .. FIGURE_SPACE:rep(2) end
    local heading = prefix .. "  " .. TooltipName(name, class)
    return member.isLeader and AddAtlas(heading, LEADER_ATLAS, 13, 9) or heading
end

local function RosterDisplayOrder(roster)
    local order = {}
    for index in ipairs(roster) do order[index] = index end
    table.sort(order, function(leftIndex, rightIndex)
        local left = roster[leftIndex] or EMPTY
        local right = roster[rightIndex] or EMPTY
        local leftRole, rightRole = ROLE_ORDER[left.role] or 4, ROLE_ORDER[right.role] or 4
        if leftRole ~= rightRole then return leftRole < rightRole end
        local leftLevel, rightLevel = left.level or 0, right.level or 0
        if leftLevel ~= rightLevel then return leftLevel > rightLevel end
        return leftIndex < rightIndex
    end)
    return order
end

local function ResultIDs(entries, previous)
    local ids = {}
    for index, entry in ipairs(entries) do
        ids[index] = entry.id or false
        if entry.id then previous[entry.id] = entry end
    end
    return ids
end

local function HoldResultOrder(row)
    local window, state = View.window, View.state
    if not window or not state or state.searchStatus ~= "ready" or state.resultsCached
        or row:GetParent() ~= window.results or not row.finderEntry.id
    then return end
    if window.resultHold and window.resultHold.row == row then return end
    local layout, list = window.results.layout, window.results
    if not layout or not list.extent then return end
    local selection, previous = {}, {}
    for id in pairs(state.selected or EMPTY) do selection[id] = true end
    window.resultHold = {
        row = row, teams = ResultIDs(layout.teams, previous), players = ResultIDs(layout.players, previous),
        previous = previous, withdrawnIDs = state.withdrawnIDs,
        hiddenLeaderRevision = state.hiddenLeaderRevision,
        favoriteRevision = state.favoriteRevision,
        category = state.categoryID, scope = state.scope, style = state.style, query = state.query, selection = selection,
        resultFilters = state.resultFilters, playerSort = state.playerSort,
        width = layout.width, top = list.finderY, extent = list.extent,
    }
end

local function ListingDetails(owner, entry)
    local title = ActivityText(entry)
    local note = NoteText(entry)
    ShowTooltip(owner, title ~= "" and title or L("column.activity"), function(body)
        local heading = Display(entry.name)
        if heading ~= "" then
            if entry.kind == "team" then
                local member = entry
                for _, candidate in ipairs(entry.roster or EMPTY) do
                    if candidate and candidate.isLeader then member = candidate; break end
                end
                heading = TeamMemberHeading(heading, entry.level, entry.class, entry.levelColor, member)
            else
                heading = PlayerHeading(entry)
            end
            body:AddLine(heading, "body")
            if entry.kind == "team" and View.state.favorites then
                View:AddFavoriteDetails(body, View.state.favorites[entry.name])
            end
        end
        body:AddLine(SpecText(entry.specName, entry.class), "secondary")
        local locations = View.state.locations
        if locations and (entry.id or View.state.resultsCached) then
            local line = Format(entry.kind == "team" and "area.team" or "area.player",
                entry.areaName and Display(entry.areaName) or L("area.unknown"))
            if entry.proximity == 0 or entry.proximity == 1 then
                local same = entry.proximity == 0
                local key = locations.byDungeon and (same and "area.atDungeon" or "area.nearDungeon")
                    or (same and "area.same" or "area.neighbor")
                line = line .. " · " .. L(key)
            end
            body:AddLine(line, "secondary")
            if entry.kind ~= "team" then
                if entry.hasFriend then body:AddLine(L("player.friend"), "secondary") end
                if entry.hasGuildMate then body:AddLine(L("player.guild"), "secondary") end
            end
        end
        body:AddLine(note)
        if owner.finderTooltip then body:AddLine(owner.finderTooltip, "secondary") end
        for _, name in ipairs(entry.activityNames or EMPTY) do body:AddLine(Display(name), "secondary") end
        if entry.kind ~= "team" then return end
        body:AddSpace()
        local count = Format("formation.member_count", entry.members)
        if entry.isFull then count = count .. " · " .. L("formation.full") end
        body:AddLine(count, "heading")
        local roster = entry.roster or EMPTY
        if #roster == 0 then
            local counts = ""
            for _, key in ipairs(ROLES) do
                local data = ROLE_DATA[key]
                local amount = entry.roleCounts and entry.roleCounts[data[1]]
                if amount then counts = AddAtlas(counts, data[2], ROLE_ICON_SIZE, ROLE_ICON_SIZE) .. " " .. amount .. "  " end
            end
            body:AddLine(counts, "secondary")
        end
        local order = #roster > 1 and RosterDisplayOrder(roster)
        for index = 1, #roster do
            local member = roster[order and order[index] or index]
            if member then
                local name = Display(member.name)
                local color = Finder.GetMemberLevelColor and Finder:GetMemberLevelColor(member.level)
                local label = TeamMemberHeading(name ~= "" and name or L("formation.member_unavailable"),
                    member.level, member.class, color, member)
                body:AddDoubleLine(label, SpecText(member.specName, member.class), "body", "secondary")
            else
                body:AddLine(TeamMemberHeading(L("formation.member_unavailable"), nil, nil, nil, EMPTY), "secondary")
            end
        end
    end)
end

ListingTooltip = function(owner)
    local row = owner.finderRow or owner
    local entry = row.finderEntry
    if not entry or entry == UNAVAILABLE or entry.withdrawn then return end
    if owner.finderPlayerAction then
        ShowTooltip(owner, owner.finderTooltip .. " " .. PlayerHeading(entry), nil, true)
    else
        ListingDetails(owner, entry)
    end
    if View.tooltipOwner == owner then
        View.tooltipEntry = entry
        if row.highlight then row.highlight:Show() end
        HoldResultOrder(row)
    end
end

local function MakeFormation(parent, withSlots, compactSummary)
    local formation = GUI():CreateFrame(parent)
    formation.slots, formation.summary = {}, {}
    formation.compactSummary = compactSummary
    for i = 1, withSlots and 5 or 0 do
        local slot = GUI():CreateFrame(formation, { mouse = true })
        slot:SetSize(SLOT_SIZE, SLOT_SIZE)
        slot:SetPoint("LEFT", SLOT_STEP * (i - 1) + SLOT_INSET, 0)
        slot.circle = Texture(slot, "ARTWORK")
        slot.circle:SetAllPoints(slot)
        slot.portrait = Texture(slot, "ARTWORK", 1)
        slot.portrait:SetPoint("TOPLEFT", 2, -2)
        slot.portrait:SetPoint("BOTTOMRIGHT", -2, 2)
        slot.rim = Fill(slot, "ARTWORK", 2)
        if CIRCLE_RIM then Atlas(slot.rim, CIRCLE_RIM) end
        slot.rim:Hide()
        slot.finderRow = parent
        slot.leader = Texture(slot, "OVERLAY", 3)
        slot.leader:SetSize(13, 9)
        Atlas(slot.leader, LEADER_ATLAS)
        slot.role = Texture(slot, "OVERLAY", 2)
        slot.role:SetSize(17, 17)
        slot.dash = Label(slot, 14, "CENTER")
        slot.dash:SetAllPoints(slot)
        slot:SetScript("OnEnter", ListingTooltip)
        slot:SetScript("OnLeave", LeaveListing)
        formation.slots[i] = slot
    end
    local roleWidth = compactSummary and 35 or 40
    local roleStart = compactSummary
        and (SLOT_INSET + (#formation.slots - 1) * SLOT_STEP + SLOT_SIZE - #ROLES * roleWidth)
    for i = 1, #ROLES do
        local item = GUI():CreateFrame(formation)
        item:SetSize(roleWidth, 20)
        if compactSummary then item:SetPoint("LEFT", roleStart + (i - 1) * roleWidth, 0) end
        item.icon = Texture(item, "OVERLAY")
        item.icon:SetSize(ROLE_ICON_SIZE, ROLE_ICON_SIZE)
        Atlas(item.icon, ROLE_DATA[ROLES[i]][2])
        item.count = Label(item, FONT_SIZE, compactSummary and "RIGHT" or "LEFT")
        if compactSummary then
            item.count:SetPoint("RIGHT")
            item.icon:SetPoint("RIGHT", item.count, "LEFT", 0, 0)
        else
            item.icon:SetPoint("LEFT")
            item.count:SetPoint("TOPLEFT", 19, 0)
            item.count:SetPoint("BOTTOMRIGHT")
        end
        item.count:SetJustifyV("MIDDLE")
        formation.summary[i] = item
    end
    if withSlots then
        local badge = GUI():CreateFrame(formation)
        badge:SetPoint("LEFT", 159, 0)
        badge:SetSize(36, 22)
        badge.fill = Fill(badge)
        badge.label = Label(badge, FONT_SIZE - 2, "CENTER")
        badge.label:SetAllPoints(badge)
        formation.full = badge
    end
    formation.members = Label(formation)
    if compactSummary then
        formation.members:SetPoint("LEFT", SLOT_INSET, 0)
        formation.capacity = Label(formation)
        formation.capacity:SetPoint("LEFT", formation.members, "RIGHT")
        formation.capacity:Hide()
    end
    return formation
end

local function SetSummary(formation, entry, showCount)
    local x = 0
    local roles = (not showCount and entry.roles or entry.roleCounts) or EMPTY
    for i, item in ipairs(formation.summary) do
        local available = roles[ROLE_DATA[ROLES[i]][1]]
        local show = showCount and type(available) == "number" or not showCount and available == true
        item:SetShown(show)
        if show then
            if not formation.compactSummary then
                item:ClearAllPoints()
                item:SetPoint("LEFT", x, 0)
                x = x + (showCount and 39 or 19)
            end
            if item.icon.SetDesaturated then item.icon:SetDesaturated(entry.withdrawn == true) end
            SetText(item.count, showCount and type(available) == "number" and tostring(available) or "",
                entry.withdrawn and WITHDRAWN_TEXT or "secondary")
        end
    end
    return x
end

local function SetTeamSize(formation, entry)
    local current, capacity = formation.members, formation.capacity
    local limit = entry.maxMembers
    local withdrawn = entry.withdrawn and WITHDRAWN_TEXT
    if limit then
        local remaining = limit - entry.members
        local tint = remaining == 0 and "muted" or remaining == 1 and "gold" or "text"
        SetText(current, tostring(entry.members), withdrawn or tint)
        SetText(capacity, "/" .. limit, withdrawn or "muted")
    else
        SetText(current, Format("formation.short_member_count", entry.members), withdrawn or "text")
    end
    current:Show()
    capacity:SetShown(limit ~= nil)
end

local function SetFormation(formation, entry, asTeam)
    local lineup = asTeam and entry.lineup
    local withdrawn = entry.withdrawn == true
    local showTotal = formation.compactSummary and not lineup and entry.members ~= nil
    for i, slot in ipairs(formation.slots) do
        slot:SetShown(lineup ~= nil and lineup ~= false)
        if lineup then
            local member = lineup[i] or EMPTY
            local status = SLOT_ALPHA[member.status] and member.status or "unknown"
            local role = member.role ~= "DAMAGER" and ROLE_DATA[member.role] or nil
            local occupied = status == "occupied"
            local class = occupied and GetClassToken(member.className)
            local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
            Atlas(slot.circle, not occupied and CIRCLE_FILL or "ui-hud-unitframe-target-portraiton-boss-iconring")
            if slot.circle.SetDesaturated then slot.circle:SetDesaturated(occupied) end
            local classColor = occupied and ClassColor(class)
            slot.rim:SetShown(not not (CIRCLE_RIM and classColor))
            if withdrawn then
                slot.circle:SetVertexColor(.72, .72, .72)
                slot.rim:SetVertexColor(.72, .72, .72)
            elseif classColor then
                slot.circle:SetVertexColor(classColor.r, classColor.g, classColor.b)
                slot.rim:SetVertexColor(classColor.r, classColor.g, classColor.b)
            elseif not occupied then
                slot.circle:SetVertexColor(unpack(SLOT_TINT[min(i, #SLOT_TINT)]))
            else
                slot.circle:SetVertexColor(1, 1, 1)
            end
            slot.circle:SetAlpha(SLOT_ALPHA[status])
            local leader = occupied and member.isLeader == true
            slot.leader:SetShown(leader)
            slot.portrait:SetShown(coords ~= nil and coords ~= false)
            if coords then
                slot.portrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
                slot.portrait:SetTexCoord(unpack(coords))
            else
                slot.portrait:SetTexture(nil)
            end
            if occupied and role then Atlas(slot.role, role[2]) else slot.role:Hide() end
            if occupied then
                local paired = leader and role ~= nil
                if slot.badgesPaired ~= paired then
                    slot.badgesPaired = paired
                    slot.role:ClearAllPoints()
                    slot.leader:ClearAllPoints()
                    slot.role:SetPoint("CENTER", slot, "TOP", paired and -7 or 0, -1)
                    slot.leader:SetPoint("CENTER", slot, "TOP", paired and 9 or 0, -1)
                end
            end
            if slot.portrait.SetDesaturated then slot.portrait:SetDesaturated(withdrawn) end
            if slot.role.SetDesaturated then slot.role:SetDesaturated(withdrawn) end
            if slot.leader.SetDesaturated then slot.leader:SetDesaturated(withdrawn) end
            slot.dash:SetShown(occupied and not coords)
            SetText(slot.dash, "?", withdrawn and WITHDRAWN_TEXT or "secondary")
        end
    end
    local badge = formation.full
    if badge then
        local showBadge = entry.isFull == true and not showTotal
        badge:SetShown(showBadge)
        if showBadge then
            SetText(badge.label, L("formation.full"), withdrawn and WITHDRAWN_TEXT or "accent")
            Paint(badge.fill, withdrawn and "well" or "selected")
        end
    end
    if showTotal then
        SetTeamSize(formation, entry)
        SetSummary(formation, entry, true)
        return
    end
    if formation.capacity then formation.capacity:Hide() end
    if lineup then
        for _, item in ipairs(formation.summary) do item:Hide() end
        formation.members:Hide()
    else
        local width = SetSummary(formation, entry, asTeam)
        local showTotal = asTeam and width == 0 and entry.members ~= nil
        formation.members:SetShown(showTotal)
        if showTotal then
            formation.members:ClearAllPoints()
            formation.members:SetPoint("LEFT", width + 3, 0)
            SetText(formation.members, Format("formation.member_count", entry.members), withdrawn and WITHDRAWN_TEXT or "secondary")
        end
        return width
    end
end

local function TeamMenuMatchesRow(session)
    local row = session.row
    local entry = row.finderEntry
    return row:IsVisible() and row.resultID == session.id and entry and entry.canWhisper == true
        and entry.name == session.name
end

local function OpenTeamMenu(row, button)
    local window, entry = View.window, row.finderEntry
    if not YUI.IsForever or button ~= "RightButton" or View.state.publishing or not row.resultID or not entry
        or not entry.name or entry.canWhisper ~= true or not (MenuUtil and MenuUtil.CreateContextMenu)
    then return end
    CloseDropdown(window)
    if View.tooltipOwner then HideTooltip(View.tooltipOwner) end
    local session = { row = row, id = row.resultID, name = entry.name }
    local function Run(action)
        if not session.invalidated and TeamMenuMatchesRow(session) then
            Finder:RunTeamAction(action, session.id, session.name)
        end
    end
    local menu = MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(session.name)
        local favorite = View.state.favorites and View.state.favorites[session.name]
        if favorite then
            root:CreateButton(L("favorite.edit"), function()
                if not session.invalidated and TeamMenuMatchesRow(session) and View.state.favorites
                    and View.state.favorites[session.name] == favorite then
                    View:EditFavorite(session.name, favorite, false)
                end
            end)
            root:CreateButton(L("favorite.remove"), function()
                if not session.invalidated and TeamMenuMatchesRow(session) and View.state.favorites
                    and View.state.favorites[session.name] == favorite then Finder:RemoveFavorite(session.name) end
            end)
        else
            root:CreateButton(L("favorite.add"), function() Run("favorite") end)
        end
        if API.CanUseTeamAction and API.CanUseTeamAction("report") then
            root:CreateButton(L("action.report_team"), function() Run("report") end)
        end
        root:CreateButton(L("action.hide_leader"), function() Run("hide") end)
    end)
    if not menu then return end
    session.menu, window.teamMenu = menu, session
    menu:SetClosedCallback(function()
        if window.teamMenu == session then window.teamMenu = nil end
    end)
end

local function MakeRow(parent, kind)
    local row
    if kind == "team" and YUI.IsForever then
        row = GUI():CreateButtonFrame(parent, { clicks = "RightButtonUp" })
        row:SetScript("OnClick", OpenTeamMenu)
    else
        row = GUI():CreateFrame(parent, { mouse = true })
    end
    row.fill = Fill(row, "BACKGROUND", -3)
    row.highlight = Fill(row, "BACKGROUND", 1)
    row.highlight:Hide()
    if kind == "team" then
        row.rule = AddRule(row)
    else
        GUI():CreateBorder(row, "color.border.subtle")
        View:BindCorners(row, true)
        if GUI().AddCornerLayer then GUI():AddCornerLayer(row, row.highlight) end
    end
    row.activity = Label(row)
    row.name = Label(row)
    row.level = Label(row)
    if kind == "team" and YUI.IsForever then
        row.star = Texture(row, "OVERLAY")
        Atlas(row.star, View.favoriteStar)
        row.star:Hide()
    end
    row.comment = Label(row, FONT_SIZE - 1)
    if Finder.Locations then row.area = Label(row, FONT_SIZE - 2) end
    row:SetScript("OnEnter", ListingTooltip)
    row:SetScript("OnLeave", LeaveListing)
    row.style = Label(row, FONT_SIZE, kind == "player" and "CENTER" or "LEFT")
    if kind == "player" and row.style.SetJustifyV then row.style:SetJustifyV("MIDDLE") end
    row.formation = MakeFormation(row, kind == "team", kind == "team" and YUI.IsForever)
    if kind == "team" then
        row.activity:SetWordWrap(true)
        if row.activity.SetMaxLines then row.activity:SetMaxLines(2) end
        row.art = Texture(row, "BACKGROUND", -2)
        row.artShade = Texture(row, "BACKGROUND", 0)
        row.artShade:SetAllPoints(row.art)
        row.artTail = Texture(row, "BACKGROUND", 0)
    end
    local whisperIcon = kind == "player" and "communities-icon-chat" or nil
    row.whisper = MakeButton(row, whisperIcon and "icon" or "secondary", function()
        if row.resultID ~= nil then Finder:Whisper(row.resultID, row.finderEntry.name) end
    end, whisperIcon)
    row.whisper.finderRow = row
    if kind == "player" then
        row.whisper.finderPlayerAction = true
        row.styleBG = Texture(row, "BACKGROUND", 2)
        row.social = Label(row, FONT_SIZE - 1)
        row.invite = MakeButton(row, "icon", function()
            if row.resultID ~= nil then Finder:Invite(row.resultID, row.finderEntry.name) end
        end, "friends-icon-addFriend")
        row.invite.finderRow = row
        row.invite.finderPlayerAction = true
    end
    return row
end

local function TeamColumns(width)
    local action = width - 80
    local style = action - 84
    local lineup = style - FORMATION_WIDTH - 12
    return min(216, floor(width * .22)), lineup, style, action
end

local function Style(entry)
    local style = View.window.stylesByID[entry.style]
    return style and Display(style.name) or "", style and STYLE_COLOR[style.tone] or "secondary"
end

local function StyleOptionText(style)
    local name = Display(style.name)
    local color = STYLE_COLOR[style.tone]
    if not color then return name end
    return TintText(name, unpack(color))
end

local function BindTeamArt(row, entry, width, tone, withdrawn)
    local source = ResolveDungeonArt(row.art, entry.art, entry.artFallback)
    local hasArt = source ~= nil and source ~= ""
    row.artShade:SetShown(hasArt)
    row.artTail:SetShown(hasArt)
    if not hasArt then
        DungeonArt(row.art, nil)
        return false
    end
    local height = TEAM_HEIGHT - 1
    local aspect = DungeonAspect(source)
    local artWidth = min(floor(width * .88), floor(height * 3.6))
    DungeonArt(row.art, source, artWidth, height, aspect)
    if row.art.SetDesaturated then row.art:SetDesaturated(withdrawn) end
    Place(row.art, row, 0, 0, artWidth, height)
    local multi = entry.activityIDs and #entry.activityIDs > 1
    local tailWidth = floor(artWidth * .46)
    Shade(row.artShade, tone, .48, multi and .38 or .32)
    Shade(row.artTail, tone, 0, 1)
    Place(row.artTail, row, artWidth - tailWidth, 0, tailWidth, height)
    return true
end

local function BindRow(row, entry, width, kind, striped)
    local isTeam = kind == "team"
    local unavailable = entry == UNAVAILABLE
    local withdrawn = entry.withdrawn == true
    local muted = withdrawn and WITHDRAWN_TEXT
    row.resultID = entry.id
    row:SetAlpha(withdrawn and .60 or 1)
    local tone = withdrawn and WITHDRAWN_BACKGROUND or striped and "stripe" or "panel"
    Paint(row.fill, tone)
    local r, g, b = Color("accent")
    row.highlight:SetColorTexture(r, g, b, View.native and .11 or .13)
    if row.rule then Paint(row.rule, "rule") else GUI():SetBorderColor(row, Color("rule")) end
    if withdrawn then SetText(row.name, Display(entry.name), muted) else ClassText(row.name, entry.name, entry.class) end
    SetText(row.level, Display(entry.level), muted or entry.levelColor or "secondary")
    BindListingDetails(row, entry)
    if withdrawn then SetText(row.comment, nil, muted) end
    local styleLabel, styleColor = Style(entry)
    SetText(row.style, styleLabel, muted or styleColor)
    local whisper = L("action.whisper")
    SetButton(row.whisper, isTeam and whisper or "", entry.id ~= nil and entry.canWhisper == true, false, not isTeam and whisper or nil)
    row.whisper:SetShown(not unavailable)
    if row.whisper.icon and row.whisper.icon.SetDesaturated then row.whisper.icon:SetDesaturated(withdrawn) end
    local roleWidth = SetFormation(row.formation, entry, isTeam)
    local showArea = row.area and View.state.locations and not unavailable and not withdrawn
    if row.area then
        row.area:SetShown(not not showArea)
        if showArea then
            local color = entry.proximity == 0 and "color.state.success" or entry.proximity == 1 and "gold"
                or entry.proximity == 2 and "secondary" or "muted"
            SetText(row.area, entry.areaName and Display(entry.areaName) or L("area.unknown"), color)
        end
    end
    if isTeam then
        local leader, lineup, style, action = TeamColumns(width)
        local hasArt = BindTeamArt(row, entry, leader - 1, tone, withdrawn)
        SetText(row.activity, ActivityText(entry), muted or hasArt and ART_TEXT or "text")
        Place(row.activity, row, 10, 2, leader - 15, TEAM_HEIGHT - 4)
        local nameStart = leader + (entry.level and 36 or 8)
        local hasNote = entry.commentMarkup or (entry.comment and entry.comment ~= "")
        local nameTop = (hasNote or showArea) and 4 or 13
        if row.star then
            local favorite = not withdrawn and View.state.favorites and View.state.favorites[entry.name]
            row.star:SetShown(not not favorite)
            if favorite then
                Place(row.star, row, nameStart, nameTop + 1, 16, 16)
                nameStart = nameStart + 19
            end
        end
        local nameWidth = lineup - nameStart - 8
        local noteWidth = lineup - leader - 16
        if showArea then
            if hasNote then
                local areaWidth = min(floor(nameWidth * .45), ceil(row.area:GetStringWidth()) + 2)
                if nameWidth - areaWidth - 6 >= 176 then
                    nameWidth = nameWidth - areaWidth - 6
                    Place(row.area, row, lineup - 8 - areaWidth, 4, areaWidth, 19)
                else
                    noteWidth = noteWidth - areaWidth - 6
                    Place(row.area, row, lineup - 8 - areaWidth, 24, areaWidth, 18)
                end
            else
                Place(row.area, row, leader + 8, 24, lineup - leader - 16, 18)
            end
        end
        Place(row.level, row, leader + 8, nameTop, 25, 19)
        Place(row.name, row, nameStart, nameTop, nameWidth, 19)
        Place(row.comment, row, leader + 8, 24, noteWidth, 18)
        Place(row.formation, row, lineup, 3, FORMATION_WIDTH, 40)
        Place(row.style, row, style, 0, 72, TEAM_HEIGHT)
        Place(row.whisper, row, action, 11, 70, 24)
    else
        local rolesStart = entry.level and 35 or 9
        local nameStart = rolesStart + (roleWidth > 0 and roleWidth + 4 or 0)
        local styleWidth = styleLabel ~= "" and min(84, ceil(row.style:GetStringWidth()) + 14) or 0
        local styleX = width - 9 - styleWidth
        local nameWidth = ceil(row.name:GetStringWidth())
        local nameEnd = styleX - (styleWidth > 0 and 7 or 0)
        local moveStyle = styleWidth > 0 and nameEnd - nameStart < min(nameWidth, 176)
        if moveStyle then nameEnd = width - 9 end
        SetText(row.activity, PlayerActivityText(entry), muted or "secondary")
        Place(row.level, row, 9, 5, 25, 19)
        Place(row.formation, row, rolesStart, 6, roleWidth, 18)
        Place(row.name, row, nameStart, 5, nameEnd - nameStart, 19)
        Place(row.activity, row, 9, 25, width - 18 - (moveStyle and styleWidth + 6 or 0), 18)
        local styleTop = moveStyle and 25 or 5
        Place(row.styleBG, row, styleX, styleTop, styleWidth, 19)
        Place(row.style, row, styleX, styleTop, styleWidth, 19)
        row.styleBG:SetColorTexture(1, 1, 1, .045)
        row.styleBG:SetShown(styleWidth > 0)
        Place(row.comment, row, 9, 45, width - 18, 17)
        local social = entry.hasFriend and L("player.friend") or ""
        if entry.hasGuildMate then
            social = social ~= "" and social .. " · " .. L("player.guild") or L("player.guild")
        end
        SetText(row.social, social, muted or "color.state.success")
        row.social:SetShown(social ~= "")
        local footer = width - 82
        local socialStart = 9
        if showArea then
            local areaWidth = social ~= "" and min(floor(footer * .48), ceil(row.area:GetStringWidth()) + 2) or footer
            Place(row.area, row, 9, 64, areaWidth, 20)
            if social ~= "" then socialStart = socialStart + areaWidth + 6 end
        end
        Place(row.social, row, socialStart, 64, width - 73 - socialStart, 20)
        Place(row.whisper, row, width - 65, 62, 24, 24)
        Place(row.invite, row, width - 35, 62, 24, 24)
        SetButton(row.invite, "", entry.id ~= nil and entry.canInvite == true, false, L("action.invite"))
        row.invite:SetShown(not unavailable)
        if row.invite.icon.SetDesaturated then row.invite.icon:SetDesaturated(withdrawn) end
    end
end

local function Release(pool, draw)
    for _, item in ipairs(pool) do
        if not draw or item.draw ~= draw then
            if View.tooltipOwner == item then HideTooltip(item) end
            if item.highlight then item.highlight:Hide() end
            if item:IsShown() then item:Hide() end
            if item.finderEntry then BindListingDetails(item) end
            item.boundIndex, item.resultID, item.finderID = nil, nil, nil
        end
    end
end

local function Reserve(pool, count, parent, create, kind)
    for index = #pool + 1, count do
        local widget = create(parent, kind)
        widget:Hide()
        pool[index] = widget
    end
end

local function VisibleRange(top, height, count, offset, extent)
    return max(1, floor((offset - top) / height) + 1), min(count, ceil((offset + extent - top) / height))
end

local function DrawActivityGrid(grid)
    local items, columns = grid.items, grid.columns
    if not items then return end
    local selected = grid.selected
    local firstRow, lastRow = VisibleRange(0, ACTIVITY_STEP, ceil(#items / columns), grid.offset, grid.extent)
    local first, last = (firstRow - 1) * columns + 1, min(lastRow * columns, #items)
    for index = first, last do
        local item, button = items[index], grid.buttons[index - first + 1]
        local column, row = (index - 1) % columns, floor((index - 1) / columns)
        Place(button, grid, column * (grid.cellWidth + GAP), row * ACTIVITY_STEP - grid.offset, grid.cellWidth, ACTIVITY_HEIGHT)
        SetRailButton(button, item, true, selected[item.id] == true)
    end
    for index = last - first + 2, #grid.buttons do
        local button = grid.buttons[index]
        if View.tooltipOwner == button then HideTooltip(button) end
        button.finderID = nil
        button:Hide()
    end
end

local function HideActivityGrid(grid)
    if not grid or not grid.items then return end
    grid.source, grid.items, grid.selected, grid.query, grid.offset = nil, nil, nil, nil, 0
    grid:Hide()
    grid.scrollbar:Hide()
    Release(grid.buttons)
end

local function UpdateActivityGrid(window, x, y, width, maxHeight, reset, selectionChanged)
    local rail, grid = window.activities, window.activityGrid
    if not grid then
        grid = CreateViewport(window.main, ACTIVITY_STEP, DrawActivityGrid)
        grid.buttons = {}
        window.activityGrid = grid
    end
    local query = Lower(window.activityQuery:GetText():match("^%s*(.-)%s*$"))
    local itemsChanged = grid.source ~= rail.items or grid.query ~= query
    if itemsChanged then
        local items = rail.items
        if query ~= "" then
            items = {}
            for _, item in ipairs(rail.items) do
                if item.searchName:find(query, 1, true) then items[#items + 1] = item end
            end
        end
        grid.source, grid.items, grid.query = rail.items, items, query
    end
    local items = grid.items
    window.activityEmpty:SetShown(#items == 0)
    if #items == 0 then
        Place(window.activityEmpty, window.main, x, y, width, ACTIVITY_HEIGHT)
        SetText(window.activityEmpty, L("filter.activities_empty"), "muted")
        grid:Hide()
        grid.scrollbar:Hide()
        Release(grid.buttons)
        return ACTIVITY_STEP
    end
    local targetWidth = max(176, min(236, rail.maxItemWidth))
    local columns = max(1, floor((width + GAP) / (targetWidth + GAP)))
    local total = ceil(#items / columns) * ACTIVITY_STEP
    if total > maxHeight then
        width = width - 14
        columns = max(1, floor((width + GAP) / (targetWidth + GAP)))
        total = ceil(#items / columns) * ACTIVITY_STEP
    end
    local extent = min(total, maxHeight)
    local cellWidth = floor((width - (columns - 1) * GAP) / columns)
    Place(grid, window.main, x, y, width, extent)
    Place(grid.scrollbar, window.main, x + width + 4, y, 10, extent)
    if reset or selectionChanged or itemsChanged or grid.skin ~= View.skin or grid.extent ~= extent
        or grid.columns ~= columns or grid.cellWidth ~= cellWidth
    then
        grid.selected, grid.columns, grid.cellWidth, grid.skin = rail.selected, columns, cellWidth, View.skin
        SetScroll(grid, total, extent, reset or itemsChanged)
        -- A scrollbar drag can leave a partial row visible at either edge.
        Reserve(grid.buttons, min(#items, columns * (ceil(extent / ACTIVITY_STEP) + 1)), grid, MakeActivityFilter, window.selectGridActivity)
        DrawActivityGrid(grid)
    end
    grid:Show()
    return extent
end

local function DrawResults(clip)
    local layout, window = clip.layout, View.window
    if not layout then return end
    local offset, extent = clip.offset, clip.extent
    local scrolled = clip.paintedOffset ~= nil and clip.paintedOffset ~= offset
    clip.paintedOffset = offset
    if scrolled then CloseTeamMenu(window) end
    local hover = View.tooltipOwner
    if scrolled and window.scope == "all" and hover then
        local parent = hover:GetParent()
        if parent == window.teamHeading or parent == window.playerHeading then HideTooltip(hover) end
    end
    if scrolled and window.resultHold and not window.applying then
        window.resultHold = nil
        if View.tooltipOwner then HideTooltip(View.tooltipOwner) end
        View:Render(View.state)
        return
    end
    local draw = (clip.draw or 0) + 1
    clip.draw = draw
    local teams, players, width = layout.teams, layout.players, layout.width
    local teamCount, playerCount = #teams, #players
    local hasTeams = teamCount > 0
    local teamHeadingHeight, playerHeadingHeight = layout.teamHeadingHeight, layout.playerHeadingHeight
    local teamTop, playerHeading = layout.teamTop, layout.playerTop
    if hasTeams then Place(window.teamColumns, clip, 0, teamHeadingHeight - offset, width, TEAM_HEADER_HEIGHT) end
    window.teamColumns:SetShown(hasTeams and offset < teamTop)
    if window.scope == "all" then
        if teamHeadingHeight > 0 then Place(window.teamHeading, clip, 0, -offset, width, teamHeadingHeight) end
        if playerHeadingHeight > 0 then Place(window.playerHeading, clip, 0, playerHeading - offset, width, playerHeadingHeight) end
        window.teamHeading:SetShown(teamHeadingHeight > 0 and offset < teamHeadingHeight)
        window.playerHeading:SetShown(playerHeadingHeight > 0 and playerHeading < offset + extent
            and playerHeading + playerHeadingHeight > offset)
    end

    local first, last = VisibleRange(teamTop, TEAM_HEIGHT, teamCount, offset, extent)
    for index = first, last do
        local row = window.teams[(index - 1) % #window.teams + 1]
        row.draw = draw
        if row.boundIndex ~= index or row.revision ~= layout.revision then
            BindRow(row, teams[index], width, "team", index % 2 == 0)
            row.boundIndex, row.revision = index, layout.revision
        end
        Place(row, clip, 0, teamTop + (index - 1) * TEAM_HEIGHT - offset, width, TEAM_HEIGHT)
        row:Show()
    end
    Release(window.teams, draw)
    local menu = window.teamMenu
    if menu and (View.state.publishing or not TeamMenuMatchesRow(menu)) then CloseTeamMenu(window) end

    local gridTop = playerHeading + playerHeadingHeight
    local columns, cardWidth = layout.columns, layout.cardWidth
    first, last = VisibleRange(gridTop, PLAYER_HEIGHT, ceil(playerCount / columns), offset, extent)
    for line = first, last do
        for index = (line - 1) * columns + 1, min(line * columns, playerCount) do
            local card = window.players[(index - 1) % #window.players + 1]
            card.draw = draw
            if card.boundIndex ~= index or card.revision ~= layout.revision then
                BindRow(card, players[index], cardWidth, "player")
                card.boundIndex, card.revision = index, layout.revision
            end
            Place(card, clip, ((index - 1) % columns) * (cardWidth + GAP), gridTop + (line - 1) * PLAYER_HEIGHT - offset,
                cardWidth, PLAYER_HEIGHT - GAP)
            card:Show()
        end
    end
    Release(window.players, draw)
    local owner, entry = View.tooltipOwner, View.tooltipEntry
    if owner and entry then
        local row = owner.finderRow or owner
        local current = row.finderEntry
        if GUI().Tooltip.owner ~= owner or not owner:IsVisible() or not current or current.id ~= entry.id
            or (current ~= entry and entry.id == nil and row ~= window.pin)
            or (scrolled and row:GetParent() == clip)
        then
            HideTooltip(owner)
        elseif current ~= entry then
            ListingTooltip(owner)
        end
    end
end

local function MakeDungeon(parent)
    local row = GUI():CreateButtonFrame(parent, { clicks = "LeftButtonUp" })
    row.fill = Fill(row, "BACKGROUND", -3)
    row.art = Fill(row, "BACKGROUND", -2)
    row.shade = Fill(row, "BACKGROUND", -1)
    row.marker = Texture(row, "OVERLAY")
    Place(row.marker, row, 0, 1, 2, DUNGEON_HEIGHT - GAP - 2)
    GUI():CreateBorder(row, "color.border.default")
    View:BindCorners(row, true)
    if GUI().AddCornerLayer then
        GUI():AddCornerLayer(row, row.art)
        GUI():AddCornerLayer(row, row.shade)
        GUI():AddCornerLayer(row, row.marker)
    end
    row.name = Label(row)
    row.level = Label(row, FONT_SIZE - 2)
    row.clears = Label(row, FONT_SIZE - 2)
    row.quests = Label(row, FONT_SIZE - 2)
    row.track = Texture(row, "ARTWORK")
    row.progress = Texture(row, "OVERLAY")
    CreateCheckMark(row)
    row.markBox:SetPoint("TOPRIGHT", -6, -6)
    row:SetScript("OnMouseDown", function(owner) owner.finderPressedID = owner.finderID end)
    row:SetScript("OnClick", function(owner)
        local pressed = owner.finderPressedID
        owner.finderPressedID = nil
        if owner.finderID ~= nil and (pressed == nil or pressed == owner.finderID) then
            Finder:ToggleDungeonActivity(owner.finderID, not View.window.activitiesExpanded)
        end
    end)
    row:SetScript("OnEnter", function(owner)
        GUI():SetBorderColor(owner, Color("border"))
        if owner.name.IsTruncated and owner.name:IsTruncated() then ShowTooltip(owner, owner.name:GetText()) end
    end)
    row:SetScript("OnLeave", function(owner)
        GUI():SetBorderColor(owner, Color("rule"))
        HideTooltip(owner)
    end)
    return row
end

local function BindDungeon(row, data, width, selected)
    row.finderID = data.id
    row.selected = selected[data.id] == true
    Paint(row.fill, "well")
    GUI():SetBorderColor(row, Color("rule"))
    Paint(row.marker, "indicator")
    row.marker:SetShown(row.selected)
    PaintCheckMark(row, row.selected)
    local height = DUNGEON_HEIGHT - GAP
    local source = ResolveDungeonArt(row.art, data.art, data.artFallback)
    DungeonArt(row.art, source, width, height, DungeonAspect(source))
    Shade(row.shade, "well", .96, .18)
    SetText(row.name, Display(data.name), ART_TEXT)
    local level = RecommendedLevelText(data.low, data.high) or ""
    SetText(row.level, level, "secondary")
    local progress = data.bossKills ~= nil and Format("dungeons.boss_kills", data.bossKills)
        or data.clears ~= nil and Format("dungeons.clears", data.clears) or ""
    SetText(row.clears, progress, "secondary")
    local hasQuests = data.quests ~= nil and data.totalQuests and data.totalQuests > 0
    SetText(row.quests, hasQuests and Format("dungeons.quests", data.quests, data.totalQuests) or "", "color.state.success")
    row.track:SetShown(not not hasQuests)
    row.progress:SetShown(not not hasQuests and data.quests > 0)
    if hasQuests then
        local barTop = progress ~= "" and 67 or 57
        Place(row.track, row, 9, barTop, width - 18, 2)
        Place(row.progress, row, 9, barTop, max(1, (width - 18) * min(1, data.quests / data.totalQuests)), 2)
        Paint(row.track, "border")
        Paint(row.progress, "color.state.success")
    end
    Place(row.name, row, 9, 5, width - 36, 19)
    Place(row.level, row, 9, 24, width - 18, 15)
    Place(row.clears, row, 9, 39, width - 18, 14)
    Place(row.quests, row, 9, progress ~= "" and 53 or 39, width - 18, 14)
end

local function HideDungeonTooltip(window)
    local owner = View.tooltipOwner
    if owner and (owner == window.sideHeader.close or owner:GetParent() == window.dungeonList) then
        HideTooltip(owner)
    end
end

local function DrawDungeons(clip)
    local window, layout = View.window, clip.layout
    if not layout then return end
    local owner = View.tooltipOwner
    if owner and owner:GetParent() == clip and clip.paintedOffset ~= clip.offset then HideTooltip(owner) end
    clip.paintedOffset = clip.offset
    local first, last = VisibleRange(0, DUNGEON_HEIGHT, #layout.cards, clip.offset, clip.extent)
    local draw = (clip.draw or 0) + 1
    clip.draw = draw
    for index = first, last do
        local row = window.dungeons[(index - 1) % #window.dungeons + 1]
        row.draw = draw
        if row.boundIndex ~= index or row.revision ~= layout.revision then
            local card = layout.cards[index]
            if View.tooltipOwner == row and (row.boundIndex ~= index or row.finderID ~= card.id
                or row.name:GetText() ~= Display(card.name)) then
                HideTooltip(row)
            end
            BindDungeon(row, card, layout.width, layout.selected)
            row.boundIndex, row.revision = index, layout.revision
        end
        Place(row, clip, 0, (index - 1) * DUNGEON_HEIGHT - clip.offset, layout.width, DUNGEON_HEIGHT - GAP)
        row:Show()
    end
    Release(window.dungeons, draw)
end

local function CreateHeader(parent, close)
    local header = GUI():CreateFrame(parent)
    header.fill = Fill(header)
    header.rule = AddRule(header)
    header.title = Label(header, FONT_SIZE + 1)
    header.close = MakeButton(header, "close", close, "Interface\\Buttons\\UI-StopButton")
    Atlas(header.close.icon, GUI():GetSettingsIcon("x"))
    return header
end

local function SetBeaconPulse(mark, active)
    if not mark then return end
    local group = mark.pulse
    if not active then
        if group and group:IsPlaying() then group:Stop(); mark:SetAlpha(1) end
        return
    end
    if not group then
        group = mark:CreateAnimationGroup()
        mark.pulse = group
        group:SetLooping("REPEAT")
        for order = 1, 2 do
            local fade = group:CreateAnimation("Alpha")
            fade:SetOrder(order)
            fade:SetDuration(.9)
            fade:SetFromAlpha(order == 1 and 1 or .78)
            fade:SetToAlpha(order == 1 and .78 or 1)
            fade:SetSmoothing("IN_OUT")
        end
    end
    if not group:IsPlaying() then group:Play() end
end

local function BuildBeaconHeader(window)
    local header, g = window.header, GUI()
    header.glow = Texture(header, "BACKGROUND", 1)
    header.glow:SetTexture(YUI.Assets:Component("YGroupFinder", "icons\\title-glow.png"))
    header.glow:SetVertexColor(.16, .92, .89, .15)
    header.mark = Texture(header)
    header.mark:SetTexture(YUI.Assets:Component("YGroupFinder", "icons\\minimap.png"))
    header.suffix = Label(header, FONT_SIZE + 1)
    header.title:SetJustifyH("RIGHT")
    local ornament = YUI.Assets:Component("YGroupFinder", "icons\\title-wing.png")
    header.wings = {}
    for i = 1, 2 do
        local wing = Texture(header)
        wing:SetTexture(ornament)
        header.wings[i] = wing
    end
    window.binding = g:CreateKeyBinding(header, {
        command = Finder.bindingCommand, title = L("action.toggle"), maxKeyWidth = 98,
        beforeOpen = function()
            CloseDropdown(window)
            window.query:ClearFocus()
            window.activityQuery:ClearFocus()
            if window.levelRange then
                window.levelRange.low:ClearFocus()
                window.levelRange.high:ClearFocus()
            end
        end,
    })
    window.binding:SetPoint("LEFT", header, "LEFT", 6, 0)
    window.hiddenListButton = MakeButton(header, "header", function() View:ToggleHiddenList(window) end, g:GetSettingsIcon("eye-off"))
    window.favoriteButton = MakeButton(header, "header", function() View:OpenFavorites(window) end, g:GetSettingsIcon("star"))
    window.settings = MakeButton(header, "header", function() Finder:OpenSettings() end, g:GetSettingsIcon("settings"))
    header.divider = Texture(header)
    header.divider:SetAlpha(.70)
end

local function DrawBeacon(header, width, height, inset)
    local brand, suffix = L("title.brand"), L("title.function")
    if header.brandWidth == width and header.brandInset == inset and header.brandSkin == View.skin
        and header.brandName == brand and header.brandSuffix == suffix then return end
    header.brandWidth, header.brandInset, header.brandSkin = width, inset, View.skin
    header.brandName, header.brandSuffix = brand, suffix
    local center = floor(width / 2)
    local left, right = header.title, header.suffix
    SetText(left, brand, "gold")
    SetText(right, suffix)
    -- The glow belongs to the mark, leaving both title words on a clean background.
    local markY = floor((height - 24) / 2) - 1
    Place(header.glow, header, center - 18, markY - 1, 36, 26)
    Place(header.mark, header, center - 12, markY, 24, 24)
    Place(header.divider, header, width - 55, floor(height / 2) - 7, 1, 14)
    Paint(header.divider, "border")
    local a = ceil(left.GetUnboundedStringWidth and left:GetUnboundedStringWidth() or left:GetStringWidth()) + 2
    local b = ceil(right.GetUnboundedStringWidth and right:GetUnboundedStringWidth() or right:GetStringWidth()) + 2
    local textOffset, wingGap, wingWidth = 20, 13, 112
    Place(left, header, center - textOffset - a, 0, a, height)
    Place(right, header, center + textOffset, 0, b, height)
    -- Keep the gap relative to each word. Crop only the fading tail on narrow windows.
    local offset = textOffset + wingGap
    local length = min(wingWidth, center - inset - offset - max(a, b))
    for i, wing in ipairs(header.wings) do
        wing:SetShown(length >= 40)
        if length >= 40 then
            local x = i == 1 and center - offset - a - length or center + offset + b
            local crop = 1 - length / wingWidth
            Place(wing, header, x, floor(height / 2) - 7, length, 14)
            wing:SetTexCoord(i == 1 and crop or 1, i == 1 and 1 or crop, 0, 1)
            wing:SetVertexColor(Color("indicator"))
        end
    end
end

local function DrawHeader(header, width, height, label, tooltip, rightInset, leftInset)
    Paint(header.fill, "header")
    Paint(header.rule, "rule")
    rightInset = rightInset or 34
    leftInset = leftInset or 8
    if View.native then
        rightInset = max(leftInset, rightInset)
        leftInset = rightInset
    end
    if header.mark then
        DrawBeacon(header, width, height, max(leftInset, rightInset))
    else
        Place(header.title, header, leftInset, 0, width - leftInset - rightInset, height)
        header.title:SetJustifyH(View.native and "CENTER" or "LEFT")
        SetText(header.title, label)
    end
    Place(header.close, header, width - 27, floor((height - 22) / 2), 22, 22)
    SetButton(header.close, "", true, false, tooltip)
end

local function ClampWindow(window, capture)
    local root = window.root
    local scale = window.layoutScale or 1
    local x, y = window.offsetX or 0, window.offsetY or 0
    if capture and root.GetCenter and UIParent.GetCenter then
        local cx, cy = root:GetCenter()
        local px, py = UIParent:GetCenter()
        if cx and cy and px and py then x, y = cx * scale - px, cy * scale - py end
    end
    local maxX = max(0, (UIParent:GetWidth() - root:GetWidth() * scale) / 2 - WINDOW_MARGIN)
    local maxY = max(0, (UIParent:GetHeight() - root:GetHeight() * scale) / 2 - WINDOW_MARGIN)
    window.offsetX, window.offsetY = max(-maxX, min(maxX, x)), max(-maxY, min(maxY, y))
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", window.offsetX / scale, window.offsetY / scale)
end

local function MakePublisherActivity(parent)
    local button = MakeButton(parent, "control", function(owner) Finder:SetPublisherActivity(owner.finderID) end)
    button.finderHighlightCheck = true
    CheckMark(button)
    button.level = Label(button, 11, "RIGHT")
    button.level:SetPoint("RIGHT", -6, 0)
    return button
end

local function DrawPublisherActivities(clip)
    local layout = clip.layout
    if not layout then return end
    local columns, step = PUBLISHER_ACTIVITY_COLUMNS, PUBLISHER_ACTIVITY_STEP
    local rows = layout.rows
    local count = rows and #rows or ceil(#layout.activities / columns)
    local first, last = VisibleRange(0, step, count, clip.offset, clip.extent)
    local visible, headers = 0, 0
    for index = first, last do
        local row = rows and rows[index]
        local y = (index - 1) * step - clip.offset + 2
        if row and row.title then
            headers = headers + 1
            local label = clip.headers[headers] or Label(clip)
            clip.headers[headers] = label
            Place(label, clip, 4, y, clip:GetWidth() - 8, step - 4)
            SetText(label, row.title, "accent")
            label:Show()
        else
            for col = 1, columns do
                local entry
                if row then entry = row[col] else entry = layout.activities[(index - 1) * columns + col] end
                if not entry then break end
                visible = visible + 1
                local button = clip.buttons[visible]
                if button.finderID ~= entry.id then HideTooltip(button) end
                button.finderID = entry.id
                Place(button, clip, (col - 1) * (layout.width + GAP), y, layout.width, step - 4)
                local name = Display(entry.name)
                local range = rows and entry.low and entry.high and (entry.low .. "–" .. entry.high) or ""
                if button.range ~= range then
                    button.range = range
                    button.text:SetPoint("RIGHT", range ~= "" and -48 or -6, 0)
                end
                SetText(button.level, range, "muted")
                SetButton(button, name, not layout.disabled, layout.selected[entry.id] == true, name)
                button:Show()
            end
        end
    end
    for index = headers + 1, #clip.headers do clip.headers[index]:Hide() end
    for index = visible + 1, #clip.buttons do
        local button = clip.buttons[index]
        HideTooltip(button)
        button.finderID = nil
        button:Hide()
    end
end

function View:PublisherRows(draft, all, query)
    local rows, suggested, nearby = {}, {}, {}
    local target, band, row
    local function append(entry, title)
        if title then
            rows[#rows + 1] = { title = title }
            row = nil
        end
        if not row or #row == PUBLISHER_ACTIVITY_COLUMNS then
            row = {}
            rows[#rows + 1] = row
        end
        row[#row + 1] = entry
    end
    for _, entry in ipairs(draft.choices) do
        if all then
            if entry.search:find(query, 1, true) then
                local group = entry.low and min(50, floor(entry.low / 10) * 10) or -1
                local title
                if band ~= group then
                    band = group
                    title = band < 0 and L("publisher.unknown") or Format("publisher.range", band, band == 50 and 60 or band + 9)
                    if draft.level and band == min(50, floor(draft.level / 10) * 10) then target = #rows end
                end
                append(entry, title)
            end
        elseif entry.distance == 0 then
            suggested[#suggested + 1] = entry
        elseif entry.distance and entry.distance <= 6 then
            nearby[#nearby + 1] = entry
        end
    end
    if not all then
        table.sort(nearby, function(a, b)
            if a.distance ~= b.distance then return a.distance < b.distance end
            return a.id < b.id
        end)
        for i, entry in ipairs(suggested) do append(entry, i == 1 and Format("publisher.suggested_count", #suggested)) end
        for i, entry in ipairs(nearby) do append(entry, i == 1 and Format("publisher.nearby", #nearby)) end
    end
    if #rows == 0 then rows[1] = { title = L(all and "publisher.no_matches" or "publisher.no_suggestions") } end
    return rows, query == "" and target or nil
end

function View:CreateListingSlot(parent, kind)
    local g = GUI()
    local slot = g:CreateFrame(parent, { mouse = false })
    if kind == "secondary" then slot.fallbackLabel = L("action.unlist") end
    local face = g:CreateFrame(slot, { allPoints = true, mouse = false, hidden = true })
    face.finderKind = kind
    face.fill = Fill(face)
    face.text = Label(face, FONT_SIZE, "CENTER")
    face.text:SetAllPoints(face)
    g:CreateBorder(face, "color.border.default")
    View:BindCorners(face, true)
    face.RefreshTheme = View.RefreshButtonBorder
    slot.face = face
    function slot:SetListingFace(label, enabled, hover, down)
        if enabled == nil then face:Hide(); return end
        face.finderDisabled, face.finderHover, face.finderDown = not enabled, hover, down
        face.text:SetText(label or self.fallbackLabel)
        PaintButton(face)
        face:Show()
    end
    return slot
end

function View:CreateCommentSlot(parent)
    local g = GUI()
    local slot = g:CreateFrame(parent, { mouse = true })
    slot.insetX, slot.insetY = 8, 5
    slot.fill = Fill(slot)
    g:CreateBorder(slot, "color.border.default")
    self:BindCorners(slot, true)
    function slot:SetCommentFocus(focused)
        self.focused = focused
        if View.native then g:SetBorderColor(self, Color(CLEAR))
        else g:SetBorderColor(self, focused and "color.border.focus" or "color.border.default") end
    end
    function slot:RefreshTheme()
        Paint(self.fill, View.native and "well" or "color.control.bg")
        self:SetCommentFocus(self.focused)
        if View.native then return end
        if self.input then
            SetFieldFont(self.input)
            self.input:SetTextColor(g:GetColor("color.text.primary"))
        end
        if self.hint then
            SetFieldFont(self.hint)
            self.hint:SetTextColor(g:GetColor("color.text.secondary"))
        end
    end
    function slot:SetCommentInput(input, hint, focused)
        self.input, self.hint, self.focused = input, hint, focused == true
        self:RefreshTheme()
    end
    slot:SetScript("OnMouseDown", function() Finder:FocusPublisherComment() end)
    return slot
end

local function BuildPublisherCard(window)
    local g = GUI()
    local blocker = g:CreateFrame(window.root, { allPoints = true, mouse = true, mouseWheel = true })
    blocker:SetFrameLevel(window.publisherSurface:GetFrameLevel() + 8)
    blocker.scrim = Fill(blocker)
    Paint(blocker.scrim, PUBLISHER_SCRIM)
    blocker:Hide()
    local card = g:CreateFrame(blocker)
    card:SetFrameLevel(blocker:GetFrameLevel() + 4)
    card.blocker = blocker
    g.WindowAppearance:Register(card, {
        themeProvider = function() return View.skin or "native" end,
        blizzardWindow = "lfg", noTopBar = true, nativeBorderOverflow = true,
    })
    card.header = CreateHeader(card, function() Finder:ClosePublisher() end)
    card.activityLabel = Label(card)
    card.category = Label(card, FONT_SIZE, "RIGHT")
    card.activityWell = g:CreateFrame(card, { mouse = false })
    card.activityWell.fill = Fill(card.activityWell)
    View:BindCorners(card.activityWell, false, "panel")
    card.activities = CreateViewport(card.activityWell, PUBLISHER_ACTIVITY_STEP, DrawPublisherActivities)
    card.activities.buttons, card.activities.headers = {}, {}
    local picker = g:CreateFrame(card)
    card.picker = picker
    local function refresh()
        picker.dirty = true
        if picker.draft then View:DrawPublisherGrid(card, picker.draft) end
    end
    local function switch(all)
        picker.all = all
        picker.query:ClearFocus()
        picker.query:SetValue("", true)
        refresh()
    end
    picker.suggested = MakeButton(picker, "control", function() switch(false) end)
    picker.allButton = MakeButton(picker, "control", function() switch(true) end)
    picker.bulk = MakeButton(picker, "secondary", function() Finder:SetPublisherRecommendations(false) end)
    picker.clear = MakeButton(picker, "quiet", function() Finder:SetPublisherRecommendations(true) end)
    picker.query = g.Form:CreateEditBox(picker, {
        height = 26, autoFocus = false, animate = false, placeholder = L("publisher.search"), searchPlaceholder = true,
    })
    StyleQueryField(picker.query, "publisher.search")
    picker.query:HookScript("OnTextChanged", function(edit, userInput)
        if userInput and not edit.gui2SettingText then refresh() end
    end)
    picker.query:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
    picker.query:SetScript("OnEscapePressed", function() switch(picker.all) end)
    picker.count, picker.tags = Label(picker), {}
    for i = 1, 3 do
        picker.tags[i] = MakeButton(picker, "control", function(owner) Finder:SetPublisherActivity(owner.finderID) end)
    end
    picker.prev = MakeButton(picker, "control", function() picker.page = picker.page - 1; refresh() end)
    picker.next = MakeButton(picker, "control", function() picker.page = picker.page + 1; refresh() end)
    card.styleLabel = Label(card)
    card.style = g.Form:CreateDropdown(card, {
        width = 172, height = 32, animate = false, placeholder = L("publisher.choose_style"),
        options = function() return card.styleOptions or EMPTY end,
        set = function(id) Finder:SetPublisherStyle(id) end,
    })
    card.styleFill = Fill(card.style.bg, "ARTWORK", -1)
    SetStyleFont(card.style)
    card.styleHint = Label(card, FONT_SIZE - 1)
    card.postedStyle = Label(card)
    card.rolesLabel = Label(card)
    card.roleHint = Label(card, FONT_SIZE - 1)
    card.roles = {}
    for i, role in ipairs(ROLES) do
        local key, atlas = unpack(ROLE_DATA[role])
        local button = MakeButton(card, "control", function() Finder:SetPublisherRole(key) end)
        card.roles[i] = button
        button.finderRoleTint = SLOT_TINT[i]
        CheckMark(button)
        button.roleIcon = Texture(button, "OVERLAY")
        button.roleIcon:SetSize(17, 17)
        button.roleIcon:SetPoint("LEFT", 24, 0)
        Atlas(button.roleIcon, atlas)
        button.text:SetPoint("LEFT", 47, 0)
    end
    card.commentLabel = Label(card)
    card.slots = {
        comment = View:CreateCommentSlot(card),
        post = View:CreateListingSlot(card, "primary"),
    }
    card.noteStatus = Label(card.slots.comment)
    card.unlist = View:CreateListingSlot(card, "secondary")
    card.footerRule = Texture(card, "ARTWORK")
    card.full = MakeButton(card, "secondary", function() Finder:UseFullPublisher() end)
    return card
end

function View:DrawPublisherGrid(card, draft)
    local picker, clip = card.picker, card.activities
    local width, extent = picker.width, picker.extent
    local activities = draft.activities or EMPTY
    local columns, step = PUBLISHER_ACTIVITY_COLUMNS, PUBLISHER_ACTIVITY_STEP
    local layout = clip.layout or {}
    local reset = layout.activities ~= activities
    local y, target = 66
    if draft.choices then
        -- 组队结果刷新不改变发布草稿。滚轮独立重绘可见行。
        if not picker.dirty and layout.choices == draft.choices and layout.revision == draft.selectionRevision
            and layout.disabled == draft.unavailable and layout.skin == View.skin
            and layout.contentWidth == width and clip.extent == extent then return end
        picker.dirty = nil
        layout.revision, layout.skin, layout.contentWidth = draft.selectionRevision, View.skin, width
        y = 98
        local query = Lower(picker.query:GetText():match("^%s*(.-)%s*$"))
        local all = picker.all or query ~= ""
        if reset or layout.all ~= all or layout.query ~= query or layout.choices ~= draft.choices then
            layout.rows, target = self:PublisherRows(draft, all, query)
            layout.all, layout.query, layout.choices = all, query, draft.choices
            reset = true
        end
        Place(picker.suggested, picker, 0, 0, 105, 26)
        Place(picker.allButton, picker, 111, 0, 105, 26)
        Place(picker.query, picker, 222, 0, width - 368, 26)
        Place(picker.bulk, picker, width - 140, 0, 140, 26)
        PaintQueryField(picker.query)
        SetButton(picker.suggested, L("publisher.suggested"), true, not all)
        SetButton(picker.allButton, L("publisher.all"), true, all)
        local count, canAdd = 0, false
        for _, entry in ipairs(draft.choices) do
            if draft.selected[entry.id] then count = count + 1
            elseif entry.distance == 0 then canAdd = true end
        end
        SetButton(picker.bulk, L("publisher.select"), canAdd and not draft.unavailable)
        local line = extent + 46
        Place(picker.count, picker, 0, line, 90, 26)
        SetText(picker.count, Format("publisher.count", count), "accent")
        Place(picker.clear, picker, width - 56, line, 56, 26)
        SetButton(picker.clear, L("publisher.clear"), count > 0 and not draft.unavailable)
        local pages = ceil(count / #picker.tags)
        picker.page = max(1, min(picker.page, pages))
        Place(picker.prev, picker, 92, line, 24, 26)
        Place(picker.next, picker, width - 84, line, 24, 26)
        SetButton(picker.prev, "<", picker.page > 1)
        SetButton(picker.next, ">", picker.page < pages)
        picker.prev:SetShown(pages > 1)
        picker.next:SetShown(pages > 1)
        local x = pages > 1 and 120 or 92
        local tagWidth = floor((width - x - (pages > 1 and 88 or 60) - 2 * GAP) / 3)
        local index = -(picker.page - 1) * #picker.tags
        for _, entry in ipairs(draft.choices) do
            if draft.selected[entry.id] then
                index = index + 1
                local tag = picker.tags[index]
                if tag then
                    tag.finderID = entry.id
                    Place(tag, picker, x + (index - 1) * (tagWidth + GAP), line, tagWidth, 26)
                    SetButton(tag, "×  " .. entry.name, not draft.unavailable, true, entry.name)
                    tag:Show()
                end
            end
        end
        for i = index + 1, #picker.tags do
            picker.tags[i].finderID = nil
            picker.tags[i]:Hide()
        end
    else
        layout.rows, layout.choices = nil, nil
    end
    local total = (layout.rows and #layout.rows or ceil(#activities / columns)) * step
    local clipWidth = width - (total > extent and 24 or 12)
    Place(card.activityWell, card, 20, y, width, extent + 8)
    Paint(card.activityWell.fill, "well")
    Place(clip, card, 26, y + 4, clipWidth, extent)
    Place(clip.scrollbar, card, width + 6, y + 4, 10, extent)
    layout.activities, layout.selected, layout.disabled = activities, draft.selected or EMPTY, draft.unavailable
    layout.width = floor((clipWidth - (columns - 1) * GAP) / columns)
    clip.layout = layout
    Reserve(clip.buttons, min(#activities, (ceil(extent / step) + 1) * columns), clip, MakePublisherActivity)
    SetScroll(clip, total, extent, reset)
    if target then
        clip.offset = target * step
        SetScroll(clip, total, extent, false)
    end
    DrawPublisherActivities(clip)
end

local function DrawPublisherCard(window, state, draft, width, height)
    local card = window.publisherCard or BuildPublisherCard(window)
    window.publisherCard = card
    local expanded = draft.choices ~= nil
    local cardWidth = expanded and min(width - 24, 744) or PUBLISHER_WIDTH
    local extent = expanded and min(240, height - 378) or PUBLISHER_ACTIVITY_HEIGHT
    local shift = expanded and extent - 26 or 0
    local cardHeight = PUBLISHER_HEIGHT + shift
    local inset, contentWidth = 20, cardWidth - 40
    Place(card, card.blocker, floor((width - cardWidth) / 2), floor((height - cardHeight) / 2),
        cardWidth, cardHeight)
    local action = draft.editing and "action.edit_listing" or state.inGroup and "action.list_team" or "action.list_self"
    Place(card.header, card, 8, 8, cardWidth - 16, 30)
    DrawHeader(card.header, cardWidth - 16, 30, L(action), L("action.back_to_results"))

    local categoryName = ""
    for _, category in ipairs(window.categories.items) do
        if category.id == draft.category then categoryName = category.name; break end
    end
    Place(card.category, card, 200, 45, cardWidth - 200 - inset, 20)
    SetText(card.category, draft.level and (categoryName .. "    " .. Format("publisher.level", draft.level)) or categoryName, "accent")
    Place(card.activityLabel, card, inset, 45, 176, 20)
    SetText(card.activityLabel, L("publisher.activities"), "text")
    local picker = card.picker
    picker.width, picker.extent = contentWidth, extent
    if expanded and picker.draft ~= draft then
        picker.draft, picker.all, picker.page = draft, not draft.level, 1
        picker.query:SetValue("", true)
    end
    Place(picker, card, inset, 66, contentWidth, extent + 72)
    picker:SetShown(expanded)
    View:DrawPublisherGrid(card, draft)

    local stylesChanged = card.styleSource ~= window.styleSource
    if stylesChanged then
        CloseDropdown(window)
        card.styleSource, card.styleOptions = window.styleSource, {}
        for i = 2, #window.styleOptions do card.styleOptions[i - 1] = window.styleOptions[i] end
    end
    local styleWidth = 172
    local roleX = draft.hasStyle ~= false and inset + styleWidth + 24 or inset
    Place(card.styleLabel, card, inset, 178 + shift, styleWidth, 20)
    SetText(card.styleLabel, L("filter.style"), "text")
    Place(card.style, card, inset, 201 + shift, styleWidth, 32)
    Place(card.styleHint, card, inset + 58, 178 + shift, styleWidth - 58, 20)
    SetText(card.styleHint, L("publisher.style_locked"), "muted")
    local postedStyle = draft.editing == true and draft.hasStyle ~= false
    card.styleHint:SetShown(postedStyle)
    card.styleLabel:SetShown(draft.hasStyle ~= false)
    card.style:SetShown(draft.hasStyle ~= false and not postedStyle)
    card.postedStyle:SetShown(postedStyle)
    if postedStyle then
        local name, color = Style(draft)
        Place(card.postedStyle, card, inset + 10, 201 + shift, styleWidth - 10, 32)
        SetText(card.postedStyle, name ~= "" and name or "—", color)
    end
    card.style:SetMenuAppearance(View.native and "native" or nil)
    card.style:SetDisabled(draft.unavailable or draft.editing or draft.hasStyle == false or #card.styleOptions == 0)
    card.style:SetValue(draft.style, stylesChanged and REFRESH_STYLE or SILENT_STYLE)
    PaintStyleField(card.style)
    card.styleFill:SetShown(View.native)
    if View.native then
        Paint(card.styleFill, "well")
        GUI():SetBorderColor(card.style.bg, Color("border"))
    end
    if card.style.arrow then
        if View.native then Paint(card.style.arrow, draft.editing and "muted" or "accent")
        else GUI():SetDropdownGlyphColor(card.style.arrow, card.style.gui2Disabled and "color.text.disabled" or "color.accent.primary") end
    end

    Place(card.rolesLabel, card, roleX, 178 + shift, 120, 20)
    SetText(card.rolesLabel, L("publisher.roles"), "text")
    local roles = draft.roles or EMPTY
    local right = inset + contentWidth
    local roleWidth = floor((right - roleX - 2 * GAP) / #ROLES)
    local solo = draft.canChooseRoles == true
    Place(card.roleHint, card, roleX, 201 + shift, right - roleX, 32)
    SetText(card.roleHint, L("publisher.role_group"), "secondary")
    card.roleHint:SetShown(not solo)
    for i, role in ipairs(ROLES) do
        local key = ROLE_DATA[role][1]
        local button = card.roles[i]
        if solo then
            Place(button, card, roleX + (i - 1) * (roleWidth + GAP), 201 + shift, roleWidth, 32)
            SetButton(button, L("role." .. key), not draft.unavailable, roles[key] == true)
        end
        button:SetShown(solo)
    end

    Place(card.commentLabel, card, inset, 244 + shift, contentWidth, 20)
    SetText(card.commentLabel, L(draft.noteLocked and "publisher.comment_locked" or "publisher.comment"), "text")
    local slots = card.slots
    slots.dark = not View.native
    Place(slots.comment, card, inset, 268 + shift, contentWidth, 53)
    if slots.comment.skin ~= View.skin then
        slots.comment.skin = View.skin
        slots.comment:RefreshTheme()
    end
    Place(card.noteStatus, slots.comment, 8, 0, contentWidth - 16, 53)
    SetText(card.noteStatus, L("publisher.compact_unavailable"), "secondary")
    card.noteStatus:SetShown(draft.unavailable == true)
    Place(card.footerRule, card, inset, 332 + shift, contentWidth, 1)
    Paint(card.footerRule, "rule")
    slots.post.fallbackLabel = L(action)
    Place(slots.post, card, right - 144, 342 + shift, 144, 29)
    Place(card.unlist, card, right - 270, 342 + shift, 118, 29)
    card.unlist:SetShown(draft.editing == true)
    slots.unlist = draft.editing == true and card.unlist or nil
    Place(card.full, card, inset, 342 + shift, 154, 29)
    SetButton(card.full, L("publisher.full"), true)
    card.blocker:Show()
end

local function HidePublisherCard(card)
    if not card or not card.blocker:IsShown() then return end
    card.blocker:Hide()
    card.picker.draft = nil
    card.picker.query:ClearFocus()
    card.picker.query:SetValue("", true)
    Release(card.picker.tags)
    card.styleSource, card.styleOptions = nil, nil
    card.activities.layout, card.activities.offset = nil, 0
    card.slots.unlist = nil
    Release(card.activities.buttons)
end

local function UpdatePublisher(window, state, mainWidth, height, gutter, head)
    local publisher = window.publisherSurface
    local bodyWidth = mainWidth - 2 * gutter
    Place(publisher, window.main, gutter, head + 7, bodyWidth, height - head - 15)
    Place(window.publisherHost, publisher, 8, 33, bodyWidth - 16, height - head - 56)
    local publishing = state.publishing == true
    local draft = publishing and YUI.IsForever and state.publishDraft
    local mode = publishing and (draft and "compact" or "full") or nil
    if window.publisherMode ~= mode then
        window.publisherMode = mode
        CloseDropdown(window)
        window.query:ClearFocus()
        if View.tooltipOwner then HideTooltip(View.tooltipOwner) end
    end
    publisher.fill:SetShown(mode == "full")
    window.publisherBack:SetShown(mode == "full")
    if draft then
        DrawPublisherCard(window, state, draft, mainWidth, height)
    else
        HidePublisherCard(window.publisherCard)
        if publishing then
            Paint(publisher.fill, "panel")
            Place(window.publisherBack, publisher, 7, 3, 142, 27)
            SetButton(window.publisherBack, L("action.back_to_results"), true)
        end
    end
    publisher:SetShown(publishing)
end

do
    local HIDDEN_LIST_WIDTH, HIDDEN_LIST_ROWS, HIDDEN_ROW_HEIGHT = 352, 6, 44
    local HIDDEN_LIST_INSET, HIDDEN_LIST_TOP, HIDDEN_HEADER_HEIGHT = 16, 48, 34
    local HIDDEN_ROW_INSET, HIDDEN_ACTION_WIDTH, HIDDEN_ACTION_HEIGHT = 12, 94, 26

    local function DrawHiddenLeaderRows(clip)
        local rowWidth = clip:GetWidth()
        local actionX = rowWidth - HIDDEN_ROW_INSET - HIDDEN_ACTION_WIDTH
        local textWidth = actionX - HIDDEN_ROW_INSET - 10
        for index, row in ipairs(clip.rows) do
            local entryIndex = clip.offset + index
            local entry = clip.entries[entryIndex]
            row.restore.finderID = entry and entry.name
            if entry then
                local hasClass = entry.class ~= nil
                Place(row, clip, 0, (index - 1) * HIDDEN_ROW_HEIGHT, rowWidth, HIDDEN_ROW_HEIGHT)
                Place(row.label, row, HIDDEN_ROW_INSET, hasClass and 4 or 0, textWidth, hasClass and 18 or HIDDEN_ROW_HEIGHT)
                Place(row.classLabel, row, HIDDEN_ROW_INSET, 23, textWidth, 16)
                Place(row.restore, row, actionX, (HIDDEN_ROW_HEIGHT - HIDDEN_ACTION_HEIGHT) / 2, HIDDEN_ACTION_WIDTH, HIDDEN_ACTION_HEIGHT)
                ClassText(row.label, entry.name, entry.class)
                if hasClass then SetText(row.classLabel, ClassName(entry.class), "muted") end
                row.classLabel:SetShown(hasClass)
                Paint(row.rule, "rule")
                row.rule:SetShown(index < HIDDEN_LIST_ROWS and entryIndex < #clip.entries)
                SetButton(row.restore, L("action.restore_hidden_leader"), true)
                row:Show()
            else
                row:Hide()
            end
        end
    end

    local function UpdateHiddenList(panel, state, reset)
        local clip = panel.list
        if reset or panel.revision ~= state.hiddenLeaderRevision then
            clip.entries = Finder:GetHiddenLeaders()
            panel.revision = state.hiddenLeaderRevision
        elseif panel.skin == View.skin then
            return
        end
        panel.skin = View.skin
        local count = #clip.entries
        local scrolls = count > HIDDEN_LIST_ROWS
        local height = max(1, min(count, HIDDEN_LIST_ROWS)) * HIDDEN_ROW_HEIGHT
        local panelHeight = HIDDEN_LIST_TOP + height + 16
        local inset, contentWidth = HIDDEN_LIST_INSET, HIDDEN_LIST_WIDTH - 2 * HIDDEN_LIST_INSET
        panel:SetSize(HIDDEN_LIST_WIDTH, panelHeight)
        GUI().WindowAppearance:Refresh(panel)
        Paint(panel.blocker.scrim, "color.overlay.shadow")
        local r, g, b = Color("panel")
        panel.surface:SetColorTexture(r, g, b, 1)
        Place(panel.surface, panel, 7, 7, HIDDEN_LIST_WIDTH - 14, panelHeight - 14)
        DrawHeader(panel.header, HIDDEN_LIST_WIDTH - 16, HIDDEN_HEADER_HEIGHT, L("action.hidden_list"), L("action.close"))
        Paint(panel.well, "content")
        Place(panel.well, panel, inset, HIDDEN_LIST_TOP, contentWidth, height)
        Place(clip, panel, inset, HIDDEN_LIST_TOP, contentWidth - (scrolls and 14 or 0), height)
        Place(clip.scrollbar, panel, HIDDEN_LIST_WIDTH - inset - 9, HIDDEN_LIST_TOP + 2, 8, height - 4)
        SetScroll(clip, count, HIDDEN_LIST_ROWS, reset)
        SetText(panel.empty, L("action.hidden_list_empty"), "muted")
        panel.empty:SetShown(count == 0)
        DrawHiddenLeaderRows(clip)
    end

    function View:CreateLeaderPanel(window, width, editor)
        local g = GUI()
        local blocker = g:CreateFrame(window.root, { allPoints = true, mouse = true, mouseWheel = true })
        blocker:SetFrameLevel(window.publisherSurface:GetFrameLevel() + (editor and 28 or 8))
        blocker.scrim = Fill(blocker)
        blocker:Hide()
        local panel = g:CreateFrame(blocker, { mouse = true })
        panel:Hide()
        panel:SetPoint("CENTER", window.main, "CENTER")
        panel:SetFrameLevel(blocker:GetFrameLevel() + 4)
        panel.blocker = blocker
        blocker:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then panel:Hide() end
        end)
        g.WindowAppearance:Register(panel, {
            themeProvider = function() return View.skin or "native" end,
            blizzardWindow = "lfg", noTopBar = true, nativeBorderOverflow = true,
        })
        panel.surface = Texture(panel, "BACKGROUND")
        panel.well = Texture(panel, "ARTWORK", -2)
        panel.header = CreateHeader(panel, function() panel:Hide() end)
        Place(panel.header, panel, 8, 8, width - 16, HIDDEN_HEADER_HEIGHT)
        return panel
    end

    local function BuildHiddenList(window)
        local g = GUI()
        local panel = View:CreateLeaderPanel(window, HIDDEN_LIST_WIDTH)
        local blocker = panel.blocker
        local clip = CreateViewport(panel, 1, DrawHiddenLeaderRows)
        panel.list = clip
        clip.rows = {}
        panel.empty = Label(panel, FONT_SIZE, "CENTER")
        panel.empty:SetAllPoints(panel.well)
        for index = 1, HIDDEN_LIST_ROWS do
            local row = g:CreateFrame(clip)
            row.rule = AddRule(row)
            row.label = Label(row)
            row.classLabel = Label(row, FONT_SIZE - 2)
            row.restore = MakeButton(row, "quiet", function(owner) Finder:RestoreHiddenLeader(owner.finderID) end)
            clip.rows[index] = row
        end
        panel:SetScript("OnHide", function()
            blocker:Hide()
            clip.entries = EMPTY
            DrawHiddenLeaderRows(clip)
        end)
        window.hiddenList = panel
        return panel
    end

    function View:ToggleHiddenList(window)
        local panel = window.hiddenList
        if panel and panel:IsShown() then panel:Hide(); return end
        CloseDropdown(window)
        if View.tooltipOwner then HideTooltip(View.tooltipOwner) end
        window.query:ClearFocus()
        window.activityQuery:ClearFocus()
        panel = panel or BuildHiddenList(window)
        UpdateHiddenList(panel, self.state, true)
        panel.blocker:Show()
        panel:Show()
    end

    function View:RefreshHiddenList(window, state)
        local panel = window.hiddenList
        if panel and panel:IsShown() then
            if state.publishing then panel:Hide() else UpdateHiddenList(panel, state) end
        end
    end
end

-- 收藏仅在打开浮层时生成控件。列表行只读名字索引，编辑草稿独立于结果行和保存表。
do
    local WIDTH, ROWS, ROW_HEIGHT = 504, 5, 68
    local COLORS = { STYLE_COLOR.FunRelaxed, STYLE_COLOR.Learning, STYLE_COLOR.FunSerious }

    local function TagText(tags, body)
        local labels = {}
        for index = 1, 18 do
            if tags and tags[index] then
                local color = COLORS[ceil(index / 6)]
                labels[#labels + 1] = TintText("[" .. L("favorite.tag" .. index) .. "]", unpack(color))
            end
            if body and #labels > 0 and (#labels == 3 or index % 6 == 0) then
                body:AddLine(table.concat(labels, "  "), "body")
                labels = {}
            end
        end
        if not body then return table.concat(labels, "  ") end
    end

    function View:AddFavoriteDetails(body, record)
        if not record then return end
        body:AddLine(L("favorite.title"), "heading")
        TagText(record.tags, body)
        if record.note and record.note ~= "" then body:AddLine(Format("favorite.noted", Display(record.note))) end
        if record.source then body:AddLine(Format("favorite.source", Display(record.source)), "secondary") end
        if record.date then body:AddLine(Format("favorite.date", Display(record.date)), "secondary") end
        body:AddSpace()
    end

    local function PaintPanel(panel, height, title)
        panel.skin = View.skin
        panel:SetSize(WIDTH, height)
        GUI().WindowAppearance:Refresh(panel)
        Paint(panel.blocker.scrim, "color.overlay.shadow")
        Paint(panel.surface, "panel")
        Place(panel.surface, panel, 7, 7, WIDTH - 14, height - 14)
        DrawHeader(panel.header, WIDTH - 16, 34, title, L("action.close"))
    end

    local function ShowPanel(panel)
        local window = View.window
        CloseDropdown(window)
        if View.tooltipOwner then HideTooltip(View.tooltipOwner) end
        window.query:ClearFocus()
        window.activityQuery:ClearFocus()
        panel.blocker:Show()
        panel:Show()
    end

    local function PaintEditor(panel)
        local draft = panel.draft
        local bottom = panel.expanded and 422 or 388
        PaintPanel(panel, bottom + 46, L(panel.isNew and "favorite.add" or "favorite.edit"))
        local token = GetClassToken(draft.class)
        local coords = token and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
        panel.icon:SetShown(not not coords)
        if coords then panel.icon:SetTexCoord(unpack(coords)) end
        local info = draft.level and Format("publisher.level", draft.level) or ""
        SetText(panel.leader, TooltipName(Display(panel.leaderName), draft.class) .. "    " .. info .. "  " .. ClassName(draft.class))
        SetText(panel.origin, draft.source and Format("favorite.source", Display(draft.source)) or "", "muted")
        for group = 1, 3 do SetText(panel.groups[group], L("favorite.group" .. group), COLORS[group]) end
        for i, button in ipairs(panel.tags) do
            SetButton(button, L("favorite.tag" .. i), true, draft.tags[i] == true)
        end
        SetButton(panel.toggle, (panel.expanded and "− " or "+ ") .. L("favorite.note"), true, panel.expanded)
        panel.note:SetShown(panel.expanded)
        panel.note:SetTextColor(Color("text"))
        Place(panel.cancel, panel, WIDTH - 252, bottom, 106, 28)
        Place(panel.confirm, panel, WIDTH - 138, bottom, 118, 28)
        SetButton(panel.cancel, L("favorite.cancel"), true)
        SetButton(panel.confirm, L(panel.isNew and "favorite.confirm" or "favorite.save"), true)
    end

    local function BuildEditor(window)
        local panel = View:CreateLeaderPanel(window, WIDTH, true)
        panel.icon = Texture(panel)
        panel.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        Place(panel.icon, panel, 20, 49, 32, 32)
        panel.leader, panel.origin = Label(panel, 15), Label(panel, 12)
        Place(panel.leader, panel, 60, 45, WIDTH - 80, 21)
        Place(panel.origin, panel, 60, 66, WIDTH - 80, 17)
        panel.tags, panel.groups = {}, {}
        for group = 1, 3 do
            local top = 87 + (group - 1) * 89
            local label = Label(panel, 13)
            panel.groups[group] = label
            Place(label, panel, 20, top, WIDTH - 40, 19)
            for slot = 0, 5 do
                local index = (group - 1) * 6 + slot + 1
                local button = MakeButton(panel, "control", function(owner)
                    local tags = panel.draft.tags
                    tags[index] = not tags[index] or nil
                    SetButton(owner, L("favorite.tag" .. index), true, tags[index] == true)
                end)
                CheckMark(button)
                button.finderHighlightCheck, button.finderRoleTint = true, COLORS[group]
                Place(button, panel, 20 + slot % 3 * 157, top + 21 + floor(slot / 3) * 31, 150, 27)
                panel.tags[index] = button
            end
        end
        panel.note = GUI().Form:CreateEditBox(panel, { width = WIDTH - 40, height = 26, autoFocus = false, animate = false })
        Place(panel.note, panel, 20, 384, WIDTH - 40, 26)
        SetFieldFont(panel.note)
        panel.note:SetMaxLetters(50)
        panel.note:SetScript("OnEscapePressed", function() HandleEscape(window) end)
        panel.note:SetScript("OnEnterPressed", function(owner) owner:ClearFocus() end)
        panel.toggle = MakeButton(panel, "quiet", function()
            panel.expanded = not panel.expanded
            PaintEditor(panel)
            if panel.expanded then panel.note:SetFocus() else panel.note:ClearFocus() end
        end)
        panel.toggle.text:SetJustifyH("LEFT")
        Place(panel.toggle, panel, 20, 353, WIDTH - 40, 26)
        panel.cancel = MakeButton(panel, "secondary", function() panel:Hide() end)
        panel.confirm = MakeButton(panel, "primary", function()
            if not panel.draft then return end
            panel.draft.note = panel.note:GetText()
            if Finder:SaveFavorite(panel.leaderName, panel.draft, panel.isNew) then
                panel:Hide()
            elseif panel:IsShown() then
                SetText(panel.origin, Finder.L["actionUnavailable"], "gold")
            end
        end)
        panel:SetScript("OnHide", function()
            if panel.isNew then Finder:CancelFavoriteDraft() end
            panel.note:ClearFocus()
            panel.note:SetValue("", true)
            panel.draft, panel.leaderName, panel.original = nil, nil, nil
            panel.blocker:Hide()
        end)
        window.favoriteEditor = panel
        return panel
    end

    function View:EditFavorite(name, record, isNew)
        local window = self.window
        if not self:IsShown() or not record or not self.state or self.state.publishing then return end
        if window.favoriteList then window.favoriteList.search:ClearFocus() end
        local panel = window.favoriteEditor or BuildEditor(window)
        panel.leaderName, panel.isNew, panel.original = name, isNew, record
        panel.draft = { class = record.class, level = record.level, date = record.date, source = record.source, tags = {} }
        for id in pairs(record.tags or EMPTY) do panel.draft.tags[id] = true end
        panel.expanded = record.note ~= nil and record.note ~= ""
        panel.note:SetValue(record.note or "", true)
        PaintEditor(panel)
        ShowPanel(panel)
    end

    local function DrawFavorites(clip)
        local width = clip:GetWidth()
        for i, row in ipairs(clip.rows) do
            local name = clip.names[clip.offset + i]
            local record = name and View.state and View.state.favorites and View.state.favorites[name]
            if View.tooltipOwner == row then HideTooltip(row) end
            row.edit.finderID, row.remove.finderID = name, name
            row:SetShown(record ~= nil)
            if record then
                Place(row, clip, 0, (i - 1) * ROW_HEIGHT, width, ROW_HEIGHT)
                Place(row.leader, row, 10, 4, width - 178, 20)
                Place(row.tags, row, 10, 26, width - 20, 18)
                Place(row.note, row, 10, 46, width - 20, 17)
                Place(row.edit, row, width - 164, 3, 84, 22)
                Place(row.remove, row, width - 78, 3, 74, 22)
                ClassText(row.leader, name, record.class)
                SetText(row.tags, TagText(record.tags), "secondary")
                local note = record.note and record.note ~= "" and Display(record.note) or ""
                local date = record.date and Display(record.date) or ""
                local source = record.source and Display(record.source) or ""
                SetText(row.note, note ~= "" and note or source .. "    " .. date, "muted")
                Paint(row.rule, "rule")
                SetButton(row.edit, L("favorite.edit"), true)
                SetButton(row.remove, L("favorite.remove"), true)
            end
        end
    end

    local function UpdateList(panel, reset)
        local clip, state = panel.list, View.state
        local names, count = {}, 0
        local query = panel.search:GetText():lower():match("^%s*(.-)%s*$")
        for name, record in pairs(state.favorites or EMPTY) do
            count = count + 1
            if (not panel.tag or record.tags and record.tags[panel.tag])
                and (query == "" or name:lower():find(query, 1, true) or (record.note or ""):lower():find(query, 1, true))
            then names[#names + 1] = name end
        end
        table.sort(names)
        clip.names, panel.revision = names, state.favoriteRevision
        PaintPanel(panel, 442, L("favorite.title") .. " (" .. #names .. ")")
        PaintQueryField(panel.search)
        SetButton(panel.filter, L(panel.tag and "favorite.tag" .. panel.tag or "favorite.all"), true, panel.tag ~= nil)
        SetText(panel.empty, L(count == 0 and "favorite.empty" or "favorite.none"), "muted")
        panel.empty:SetShown(#names == 0)
        Paint(panel.well, "content")
        SetScroll(clip, #names, ROWS, reset)
        DrawFavorites(clip)
    end

    local function BuildList(window)
        local panel = View:CreateLeaderPanel(window, WIDTH)
        local search = GUI().Form:CreateEditBox(panel, {
            width = 282, height = 26, autoFocus = false, animate = false, placeholder = L("favorite.search"), searchPlaceholder = true,
        })
        panel.search = search
        Place(search, panel, 18, 49, 282, 26)
        StyleQueryField(search, "favorite.search")
        search:SetScript("OnEscapePressed", function() HandleEscape(window) end)
        search:SetScript("OnEnterPressed", function(owner) owner:ClearFocus() end)
        search:HookScript("OnTextChanged", function(owner, user)
            if user and not owner.gui2SettingText and panel:IsVisible() then UpdateList(panel, true) end
        end)
        panel.filter = MakeResultMenu(panel, function()
            local options = { { text = L("favorite.all"), value = 0, checked = not panel.tag } }
            for i = 1, 18 do
                options[i + 1] = { text = L("favorite.tag" .. i), value = i, checked = panel.tag == i }
            end
            return options
        end, function(value)
            if not panel:IsVisible() then return end
            panel.tag = value ~= 0 and value or nil
            UpdateList(panel, true)
        end)
        Place(panel.filter, panel, 308, 49, 178, 26)
        local clip = CreateViewport(panel, 1, DrawFavorites)
        panel.list, clip.rows, clip.names = clip, {}, EMPTY
        Place(panel.well, panel, 18, 84, WIDTH - 36, ROWS * ROW_HEIGHT)
        Place(clip, panel, 18, 84, WIDTH - 48, ROWS * ROW_HEIGHT)
        Place(clip.scrollbar, panel, WIDTH - 26, 86, 8, ROWS * ROW_HEIGHT - 4)
        panel.empty = Label(panel, FONT_SIZE, "CENTER")
        panel.empty:SetAllPoints(panel.well)
        for i = 1, ROWS do
            local row = GUI():CreateFrame(clip, { mouse = true })
            clip.rows[i] = row
            row.leader, row.tags, row.note = Label(row), Label(row, 13), Label(row, 12)
            row.rule = AddRule(row)
            row.edit = MakeButton(row, "quiet", function(owner)
                local record = View.state.favorites and View.state.favorites[owner.finderID]
                if record then View:EditFavorite(owner.finderID, record, false) end
            end)
            row.remove = MakeButton(row, "quiet", function(owner) Finder:RemoveFavorite(owner.finderID) end)
            row:SetScript("OnEnter", function(owner)
                local name = owner.edit.finderID
                local record = View.state.favorites and View.state.favorites[name]
                if record then
                    ShowTooltip(owner, Display(name), function(body) View:AddFavoriteDetails(body, record) end)
                end
            end)
            row:SetScript("OnLeave", HideTooltip)
        end
        panel:SetScript("OnHide", function()
            CloseDropdown(window)
            search:ClearFocus()
            search:SetValue("", true)
            clip.names, panel.tag = EMPTY, nil
            DrawFavorites(clip)
            panel.blocker:Hide()
        end)
        window.favoriteList = panel
        return panel
    end

    function View:OpenFavorites(window)
        local panel = window.favoriteList or BuildList(window)
        UpdateList(panel, true)
        ShowPanel(panel)
    end

    function View:RefreshFavorites(window, state)
        local editor, panel = window.favoriteEditor, window.favoriteList
        local close = state.publishing or state.searchStatus == "restricted"
        if editor and editor:IsShown() then
            local current = state.favorites and state.favorites[editor.leaderName]
            if close or (editor.isNew and current) or (not editor.isNew and current ~= editor.original) then
                editor:Hide()
            elseif editor.skin ~= View.skin then PaintEditor(editor) end
        end
        if panel and panel:IsShown() then
            if close then panel:Hide()
            elseif panel.revision ~= state.favoriteRevision or panel.skin ~= View.skin then UpdateList(panel, false) end
        end
    end
end

local function Build()
    local g = GUI()
    local window = { teams = {}, players = {}, dungeons = {}, scopes = {}, stylesByID = {}, styleOptions = {}, revision = 0 }
    local root = g:CreateFrame(UIParent, { name = "YUIGroupFinderWindow", mouse = true })
    window.root = root
    root:Hide()
    root:SetPoint("CENTER")
    root:SetFrameStrata("DIALOG")
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    if UISpecialFrames then
        UISpecialFrames[#UISpecialFrames + 1] = "YUIGroupFinderWindow"
    end
    g:EnableEscapeClose(root, function() HandleEscape(window) end)
    window.main = g:CreateFrame(root, { mouse = true })
    window.side = g:CreateFrame(root, { mouse = true })
    -- The floating sidebar covers results while the publisher remains above it.
    window.side:SetFrameLevel(window.main:GetFrameLevel() + 8)
    window.toolbar = Texture(window.main, "BACKGROUND")
    window.categoryRule = Texture(window.main, "ARTWORK")
    window.toolbarRule = Texture(window.main, "ARTWORK")
    window.resultSurface = Texture(window.main, "BACKGROUND")
    window.sideBackdrop = Fill(window.side, "BACKGROUND", -3)
    window.sideSurface = Texture(window.side, "BACKGROUND")
    window.header = CreateHeader(window.main, function() Finder:Close() end)
    window.dungeonOpener = MakeButton(window.header, "control", function() Finder:ShowDungeons() end)
    window.sideHeader = CreateHeader(window.side, function() Finder:DismissDungeons() end)
    window.header:EnableMouse(true)
    window.header:RegisterForDrag("LeftButton")
    window.header:SetScript("OnDragStart", function()
        if View.state and View.state.publishing then return end
        window.dragging = true
        root:StartMoving()
    end)
    window.header:SetScript("OnDragStop", function()
        if not window.dragging then return end
        root:StopMovingOrSizing()
        window.dragging = nil
        ClampWindow(window, true)
    end)
    if YUI.IsForever then
        BuildBeaconHeader(window)
    else
        local settingsAtlas = "Warfronts-BaseMapIcons-Empty-Workshop-Minimap"
        local atlasInfo = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(settingsAtlas)
        window.settings = g:CreateBlizzardIconButton(window.header, {
            atlas = atlasInfo and settingsAtlas or nil, texture = g:GetSettingsIcon("settings"),
            size = 22, crop = false, clicks = "LeftButtonUp", tooltip = L("action.settings"),
            onClick = function() Finder:OpenSettings() end,
        })
        window.settings.icon:ClearAllPoints()
        window.settings.icon:SetSize(16, 16)
        window.settings.icon:SetPoint("CENTER", window.settings, "CENTER")
        window.settings:HookScript("OnHide", function(button)
            if GameTooltip and GameTooltip:IsOwned(button) then YUI.HideGameTooltip() end
        end)
    end
    window.publish = MakePublishButton(window.main, "primary")
    window.publisherSurface = g:CreateFrame(window.main, { mouse = true })
    window.publisherSurface:SetFrameLevel(window.main:GetFrameLevel() + 16)
    window.publisherSurface.fill = Fill(window.publisherSurface)
    window.publisherSurface:Hide()
    window.publisherBack = MakeButton(window.publisherSurface, "secondary", function() Finder:ClosePublisher() end)
    window.publisherHost = g:CreateFrame(window.publisherSurface)
    window.categories = CreateRail(window.main, true, function(id) Finder:SelectCategoryAndSearch(id) end)
    window.activities = CreateRail(window.main, false, function(id) Finder:ToggleSearchActivity(id, not window.activitiesExpanded) end)
    window.activities.recommended = {}
    window.selectGridActivity = function(id) Finder:ToggleSearchActivity(id, false) end
    AddRailControls(window.categories)
    window.measure = Label(root)
    window.measure:Hide()
    local function ClearActivityDraft() Finder:ToggleSearchActivity(nil, false) end
    window.allActivities = MakeButton(window.main, "activity", ClearActivityDraft)
    window.activityClear = MakeButton(window.main, "secondary", ClearActivityDraft)
    window.allLevels = MakeButton(window.main, "activity", function() Finder:SetSearchAllLevels(not View.state.showAll) end)
    CheckMark(window.allLevels)
    window.activityQuery = g.Form:CreateEditBox(window.main, {
        height = ACTIVITY_HEIGHT, autoFocus = false, animate = false,
        placeholder = L("filter.activities_query"), searchPlaceholder = true,
    })
    StyleQueryField(window.activityQuery, "filter.activities_query")
    window.activityQuery:HookScript("OnTextChanged", function(edit, userInput)
        if userInput and not edit.gui2SettingText and window.activitiesExpanded then View:Render(View.state) end
    end)
    window.activityQuery:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
    window.activityQuery:SetScript("OnEscapePressed", function() HandleEscape(window) end)
    window.activityEmpty = Label(window.main)
    window.setActivityPicker = function(open)
        if open == window.activitiesExpanded then return end
        CloseDropdown(window)
        window.activitiesExpanded = open
        local revision = window.revision
        if open then
            Finder:CancelActivityAutoSearch()
        else
            local start = window.activityPickerStart
            window.activityQuery:ClearFocus()
            if start and (start.selection ~= window.activities.selected or start.showAll ~= View.state.showAll) then
                Finder:QueueActivityPickerSearch(start.selection, start.showAll)
            end
        end
        if View.state and window.revision == revision then View:Render(View.state) end
    end
    local activityToggle = MakeButton(window.main, "secondary", function()
        window.setActivityPicker(not window.activitiesExpanded)
    end)
    activityToggle.finderLabelRightInset = 22
    activityToggle.arrow = Texture(activityToggle, "OVERLAY")
    activityToggle.arrow:SetSize(10, 10)
    activityToggle.arrow:SetPoint("RIGHT", -8, 0)
    Atlas(activityToggle.arrow, "uitools-icon-chevron-down")
    window.activityToggle = activityToggle
    window.activityOverflow = MakeButton(window.activities, "control", function() window.setActivityPicker(true) end)
    window.activitySearch = MakeButton(window.main, "primary", function()
        local wasExpanded = window.activitiesExpanded
        window.activitiesExpanded = false
        window.activityQuery:ClearFocus()
        local revision = window.revision
        Finder:Search()
        if wasExpanded and View.state and window.revision == revision then View:Render(View.state) end
    end)
    window.activitySearch.badge = Texture(window.activitySearch, "OVERLAY")
    window.activitySearch.badge:SetPoint("LEFT", 8, 0)
    if window.activitySearch.SetMotionScriptsWhileDisabled then window.activitySearch:SetMotionScriptsWhileDisabled(true) end
    window.scopeSurface = g:CreateFrame(window.main)
    window.scopeSurface.fill = Fill(window.scopeSurface)
    g:CreateBorder(window.scopeSurface, "color.border.subtle")
    for i, scope in ipairs(SCOPES) do
        window.scopes[i] = MakeButton(window.scopeSurface, "scope", function() Finder:SetScope(scope) end)
    end
    window.styleLabel = Label(window.main)
    SetText(window.styleLabel, L("filter.style"), "secondary")
    window.style = g.Form:CreateDropdown(window.main, {
        width = 104, menuWidth = 132, height = 26, animate = false,
        options = function() return window.styleOptions end,
        getLabel = function(value)
            local entry = window.stylesByID[value]
            return entry and StyleOptionText(entry) or L("filter.style_all")
        end,
        set = function(value) Finder:SetStyle(value ~= STYLE_ALL and value or nil) end,
    })
    window.query = g.Form:CreateEditBox(window.main, {
        width = 220, height = 26, autoFocus = false, animate = false, placeholder = L("filter.query"), searchPlaceholder = true,
    })
    SetStyleFont(window.style)
    StyleQueryField(window.query, "filter.query")
    window.query:HookScript("OnEnter", function(owner)
        ShowTooltip(owner, L("filter.query_hint"), function(tooltip)
            tooltip:AddLine(L("filter.query_limited"), "secondary")
        end)
    end)
    window.query:HookScript("OnLeave", HideTooltip)
    window.query:HookScript("OnTextChanged", function(edit, userInput)
        if userInput and not edit.gui2SettingText then Finder:SetQuery(edit:GetText()) end
    end)
    window.query:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
    window.query:SetScript("OnEscapePressed", function() HandleEscape(window) end)
    window.pin = g:CreateFrame(window.main, { mouse = true })
    window.pin.fill = Fill(window.pin)
    window.pin.shade = Fill(window.pin, "BACKGROUND", 1)
    window.pin.mark = Texture(window.pin, "ARTWORK")
    window.pin.portrait = g:CreateFrame(window.pin)
    window.pin.portrait:SetClipsChildren(true)
    window.pin.fallbackPortrait = Texture(window.pin.portrait, "ARTWORK")
    window.pin.fallbackPortrait:SetSize(44, 44)
    window.pin.fallbackPortrait:SetPoint("CENTER")
    window.pin.fallbackPortrait:SetAlpha(.54)
    if CIRCLE_FILL and window.pin.portrait.CreateMaskTexture and window.pin.fallbackPortrait.AddMaskTexture then
        local mask = window.pin.portrait:CreateMaskTexture()
        mask:SetAllPoints(window.pin.fallbackPortrait)
        mask:SetTexture(CIRCLE_FILL, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        window.pin.fallbackPortrait:AddMaskTexture(mask)
    end
    window.pin.divider = Texture(window.pin, "ARTWORK")
    window.pin.title = Label(window.pin)
    window.pin.meta = Label(window.pin)
    window.pin.comment = Label(window.pin)
    window.pin:SetScript("OnEnter", ListingTooltip)
    window.pin:SetScript("OnLeave", HideTooltip)
    window.pin.formation = MakeFormation(window.pin, true)
    window.pin.edit = MakePublishButton(window.pin, "secondary")
    if YUI.IsForever then
        window.pin.removeSlot = View:CreateListingSlot(window.pin, "secondary")
        window.pin.removeFallback = MakeButton(window.pin, "secondary", function() end)
        if window.pin.removeFallback.SetMotionScriptsWhileDisabled then
            window.pin.removeFallback:SetMotionScriptsWhileDisabled(true)
        end
    end
    g:CreateBorder(window.pin, "color.border.default")
    window.results = CreateViewport(window.main, SCROLL_STEP, DrawResults, true)
    window.backToTop = g.Form:CreateTextLink(window.root, {
        text = L("action.back_to_top"), height = 20,
        onClick = function()
            local results = window.results
            if results.smooth then AnimateViewport(results, 0, .16) else ScrollViewport(results, 0) end
        end,
    })
    window.backToTop:Hide()
    for _, scope in ipairs({ "team", "player" }) do
        local heading = g:CreateFrame(window.results)
        heading.text = Label(heading, FONT_SIZE - 1)
        heading.fill = Fill(heading)
        window[scope .. "Heading"] = heading
        if YUI.IsForever then
            heading.filters = {}
            local function AddFilter(key, label, tooltip, compositionOnly, icon)
                local button = MakeFilterChip(heading, function() Finder:ToggleResultFilter(scope, key) end,
                    scope == "player" or icon ~= nil, icon)
                button.filterKey, button.filterLabel, button.compositionOnly = key, label, compositionOnly
                button.filterTooltip = tooltip
                heading.filters[#heading.filters + 1] = button
            end
            if scope == "team" then
                AddFilter("favoritesOnly", "filter.favorites", "filter.favorites_hint")
                AddFilter("hideMultiActivity", "filter.short_hide_multi_activity", "filter.hide_multi_activity")
                heading.roleFilters = {}
                for index = 1, 2 do
                    local key, atlas = unpack(ROLE_DATA[ROLES[index]])
                    local group = g:CreateFrame(heading)
                    group.roleKey = key
                    group.icon = Texture(group, "OVERLAY")
                    group.icon:SetSize(15, 15)
                    group.icon:SetPoint("LEFT", 0, 0)
                    Atlas(group.icon, atlas)
                    group.present = MakeFilterChip(group, function() Finder:ToggleResultFilter("team", key, "present") end, true)
                    group.absent = MakeFilterChip(group, function() Finder:ToggleResultFilter("team", key, "absent") end, true)
                    heading.roleFilters[index] = group
                end
            end
            for _, item in ipairs(COMPOSITION_FILTERS) do
                AddFilter(item.key, "filter.short_" .. item.label, "filter." .. item.label, true)
            end
            if scope == "player" then
                for index = 1, 2 do
                    local key, atlas = unpack(ROLE_DATA[ROLES[index]])
                    AddFilter(key, nil, "role." .. key, false, atlas)
                end
            end
            heading.clearFilters = MakeButton(heading, "activity", function() Finder:ToggleResultFilter(scope, "clear") end)
        end
    end
    window.resultHeadings = { window.teamHeading, window.playerHeading }
    if YUI.IsForever then
        window.playerSort = MakeResultMenu(window.playerHeading, PlayerSortOptions, function(value) Finder:SetPlayerSort(value) end)
        if Finder.Locations then
            window.playerArea = MakeResultMenu(window.playerHeading, View.PlayerAreaOptions, function(value)
                Finder:ToggleResultFilter("player", "area", value)
            end)
        end
        local range = g:CreateFrame(window.playerHeading)
        range.label = Label(range, FONT_SIZE - 1)
        range.separator = Label(range, FONT_SIZE - 1, "CENTER")
        range.separator:SetText("–")
        local function MakeBound(placeholder)
            local input = g.Form:CreateEditBox(range, { width = 35, height = FILTER_HEIGHT, placeholder = placeholder, animate = false })
            input:SetNumeric(true)
            input:SetMaxLetters(3)
            input:SetJustifyH("CENTER")
            input:SetTextInsets(2, 2, 0, 0)
            if input.placeholder then
                input.placeholder:SetAllPoints(input)
                input.placeholder:SetJustifyH("CENTER")
                local function SyncPlaceholder(edit)
                    edit.placeholder:SetShown(not edit:HasFocus() and edit:GetText() == "")
                end
                input:HookScript("OnShow", SyncPlaceholder)
                input:HookScript("OnEditFocusGained", SyncPlaceholder)
                input:HookScript("OnEditFocusLost", SyncPlaceholder)
                input:HookScript("OnTextChanged", SyncPlaceholder)
            end
            input:SetScript("OnEnterPressed", function(edit) edit:ClearFocus() end)
            input:SetScript("OnEscapePressed", function(edit)
                range.cancelled = true
                edit:ClearFocus()
                range.cancelled = nil
                SyncLevelFields(range, View.state)
            end)
            input:HookScript("OnEditFocusLost", function()
                if window.applying or View.hiding or range.cancelled or not range:IsVisible() then return end
                if not Finder:SetPlayerLevelRange(range.low:GetText(), range.high:GetText()) then
                    SyncLevelFields(range, View.state)
                end
            end)
            return input
        end
        range.low, range.high = MakeBound("1"), MakeBound("60")
        window.levelRange = range
    end
    window.teamColumns = g:CreateFrame(window.results)
    window.teamColumns.fill = Fill(window.teamColumns)
    local separator = Texture(window.teamColumns, "ARTWORK")
    separator:SetPoint("TOPLEFT")
    separator:SetPoint("TOPRIGHT")
    g:ApplyTexturePixelPolicy(separator, { snapToPixelGrid = true })
    window.teamColumns.separator = separator
    window.columnLabels = {}
    for i = 1, 5 do window.columnLabels[i] = Label(window.teamColumns, FONT_SIZE - 1, i == 5 and "CENTER" or "LEFT") end
    window.empty = g:CreateFrame(window.results)
    window.empty.fill = Fill(window.empty)
    g:CreateBorder(window.empty, "color.border.subtle")
    window.empty.icon = Texture(window.empty, "ARTWORK")
    window.empty.text = Label(window.empty, FONT_SIZE, "CENTER")
    window.empty.text:SetWordWrap(true)
    if window.empty.text.SetMaxLines then window.empty.text:SetMaxLines(2) end
    window.empty.action = MakeButton(window.empty, "primary", function()
        if window.emptyScope then Finder:SetScope(window.emptyScope) else Finder:Search() end
    end)
    window.empty.clear = MakeButton(window.empty, "control", function() Finder:ClearFilters() end)
    window.footer = g:CreateFrame(window.main)
    window.footer.fill = Fill(window.footer)
    window.footer.text = Label(window.footer)
    window.footer.partial = Label(window.footer, FONT_SIZE, "RIGHT")
    window.dungeonList = CreateViewport(window.side, SCROLL_STEP, DrawDungeons, true)
    window.dungeonEmpty = Label(window.dungeonList, FONT_SIZE, "CENTER")

    root:SetScript("OnHide", function(frame)
        SetBeaconPulse(window.header.mark, false)
        if window.hiddenList then window.hiddenList:Hide() end
        if window.favoriteEditor then window.favoriteEditor:Hide() end
        if window.favoriteList then window.favoriteList:Hide() end
        if window.dragging then
            root:StopMovingOrSizing()
            window.dragging = nil
            ClampWindow(window, true)
        end
        window.query:ClearFocus()
        window.activityQuery:ClearFocus()
        CloseDropdown(window)
        if View.tooltipOwner then HideTooltip(View.tooltipOwner) end
        -- Blizzard hides UISpecialFrames directly when handling Escape.
        if not View.hiding and not frame:IsShown() then Finder:Close() end
    end)
    local function Skin() return View.skin or "native" end
    g.WindowAppearance:Register(window.main, {
        themeProvider = Skin, blizzardWindow = "lfg", noTopBar = true, nativeBorderOverflow = true,
        onRefresh = function()
            if View.window == window and not window.applying and View.state and root:IsShown() then
                View:Render(View.state)
            end
        end,
    })
    g.WindowAppearance:Register(window.side, {
        themeProvider = Skin, blizzardWindow = "lfg", noTopBar = true, nativeBorderOverflow = true,
    })
    if g.AddCornerLayer then g:AddCornerLayer(window.side, window.sideBackdrop) end
    return window
end

local function ResetPinPortrait(pin)
    if not pin.portraitBound then return end
    pin.portraitBound, pin.modelRequested, pin.modelReady, pin.modelAnimating = nil, nil, nil, nil
    pin.modelSize, pin.modelY, pin.modelHeight = nil, nil, nil
    local model = pin.model
    if model then
        model:Hide()
        if model.ClearModel then pcall(model.ClearModel, model) end
    end
end

local function IsPortraitModelReady(pin)
    local model = pin.model
    if not model or not pin.modelRequested then return false end
    if not API.IsPlayerModelReady() then return false, true end
    if not model.GetModelFileID then return true end
    local ok, file = pcall(model.GetModelFileID, model)
    return ok and not YUI.API.Security.IsSecretValue(file) and type(file) == "number" and file > 0
end

local function UpdatePortraitFraming(pin)
    if not pin.modelReady then return end
    local options = View.state.displayOptions or EMPTY
    local size, y = options.portraitSize or 120, options.portraitY or 7
    local height = pin.portrait.finderHeight
    if pin.modelSize == size and pin.modelY == y and pin.modelHeight == height then return end
    local model = pin.model
    model:SetCamera(0)
    model:SetPortraitZoom(1)
    model:SetPosition(0, 0, 0)
    model:SetCamDistanceScale(120 / size)
    if model.SetViewTranslation then pcall(model.SetViewTranslation, model, 0, -y) end
    pin.modelSize, pin.modelY, pin.modelHeight = size, y, height
end

function View:SetPortraitFraming()
    local pin = self.window and self.window.pin
    if pin and pin.portrait:IsVisible() then UpdatePortraitFraming(pin) end
end

local function PaintPortraitModel(pin)
    local ready, unitPending = IsPortraitModelReady(pin)
    local visibilityChanged = pin.modelReady ~= ready
    pin.modelReady = ready
    local model = pin.model
    if model then
        if ready and not pin.modelAnimating then
            pin.modelAnimating = true
            pcall(function()
                model:SetPaused(false)
                model:SetAnimation(0)
            end)
        end
        if ready then UpdatePortraitFraming(pin)
        else pin.modelSize = nil end
        if visibilityChanged then
            if model.SetModelAlpha then model:SetModelAlpha(ready and .55 or 0)
            else model:SetAlpha(ready and .55 or 0) end
        end
    end
    pin.fallbackPortrait:SetShown(not ready and pin.hasPortraitFallback == true)
    return ready or unitPending
end

local function UpdatePinPortrait(pin, class)
    if not pin.portraitBound then
        pin.portraitBound = true
        local fallback = pin.fallbackPortrait
        local unit = YUI.API and YUI.API.Unit
        if unit and unit.SetPortraitTexture then
            fallback:SetTexCoord(0, 1, 0, 1)
            pin.hasPortraitFallback = unit.SetPortraitTexture(fallback, "player") == true
        else
            pin.hasPortraitFallback = false
        end
        if not pin.hasPortraitFallback then
            local token = GetClassToken(class)
            local coords = token and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[token]
            if coords then
                fallback:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
                fallback:SetTexCoord(unpack(coords))
                pin.hasPortraitFallback = true
            end
        end
        if pin.portraitMode == "3d" and pin.model == nil then
            local ok, model = pcall(CreateFrame, "PlayerModel", nil, pin.portrait)
            pin.model = ok and model or false
            if pin.model then
                model:SetAllPoints(pin.portrait)
                model:EnableMouse(false)
                model:HookScript("OnModelLoaded", function()
                    if not pin.portraitBound then return end
                    -- The client may reset the camera after SetUnit reports a model file.
                    pin.modelSize = nil
                    PaintPortraitModel(pin)
                end)
                model:Hide()
            end
        end
        local model = pin.model
        if pin.portraitMode == "3d" and model then
            if model.SetModelAlpha then model:SetModelAlpha(0) else model:SetAlpha(0) end
            model:Show()
            local ok, bound = pcall(model.SetUnit, model, "player", false)
            pin.modelRequested = ok and not YUI.API.Security.IsSecretValue(bound) and bound == true
            model:SetShown(pin.modelRequested)
        end
        PaintPortraitModel(pin)
    end
end

function View:RefreshOwnPortrait(onlyMissing)
    local pin = self.window and self.window.pin
    if not pin or not pin.portrait:IsVisible() or not pin.finderEntry then return end
    if onlyMissing and pin.modelRequested and PaintPortraitModel(pin) then return end
    ResetPinPortrait(pin)
    UpdatePinPortrait(pin, pin.finderEntry.class)
end

local function DrawPin(window, own, width, y)
    local pin = window.pin
    pin:SetShown(own ~= nil)
    if not own then
        if pin.finderEntry then BindListingDetails(pin) end
        ResetPinPortrait(pin)
        return 0
    end
    local asTeam = own.kind == "team"
    BindListingDetails(pin, own)
    local hasNote = own.comment and own.comment:find("%S") ~= nil
    if not hasNote and own.commentMarkup then
        local ok, width = pcall(pin.comment.GetStringWidth, pin.comment)
        hasNote = not ok or YUI.API.Security.IsSecretValue(width) or type(width) ~= "number" or width > 0
    end
    local height = hasNote and 72 or 56
    local mode = View.state.displayOptions and View.state.displayOptions.portrait or "3d"
    if pin.portraitMode ~= mode then
        ResetPinPortrait(pin)
        pin.portraitMode = mode
    end
    local showPortrait = mode ~= "off"
    local padding, portraitWidth = 12, showPortrait and 88 or 0
    Place(pin, window.main, window.gutter + 3, y + 2, width, height)
    Paint(pin.fill, "panel")
    Shade(pin.shade, "pin", .85, .22)
    Paint(pin.mark, "pinAccent")
    Place(pin.mark, pin, 0, 6, 2, height - 12)
    pin.portrait:SetShown(showPortrait)
    if showPortrait then
        Place(pin.portrait, pin, 3, 1, portraitWidth, height - 2)
        if pin.portraitBound then UpdatePortraitFraming(pin)
        else UpdatePinPortrait(pin, own.class) end
    end
    GUI():SetBorderColor(pin, Color("border"))
    local title = asTeam and L("own.team") or L("own.title") .. "  ·  " .. L("own.player")
    SetText(pin.title, title, "pinAccent")
    local style = window.stylesByID[own.style]
    local meta = ActivityText(own)
    if style then meta = meta .. "  ·  " .. StyleOptionText(style) end
    SetText(pin.meta, meta, "text")
    local right, buttonHeight = width - padding, 26
    local buttonY = floor((height - buttonHeight) / 2)
    if pin.removeSlot then
        local label = L("action.unlist")
        window.measure:SetText(label)
        local buttonWidth = max(102, ceil(window.measure:GetStringWidth()) + 20)
        right = right - buttonWidth
        Place(pin.removeSlot, pin, right, buttonY, buttonWidth, buttonHeight)
        Place(pin.removeFallback, pin, right, buttonY, buttonWidth, buttonHeight)
        pin.removeSlot:SetShown(View.state.canPublish == true and not View.state.publishing)
        SetButton(pin.removeFallback, label, false, false, L("publish_block." .. (View.state.publishBlock or "unavailable")))
        right = right - 8
    end
    local editLabel = L("action.edit")
    window.measure:SetText(editLabel)
    local editWidth = max(86, ceil(window.measure:GetStringWidth()) + 20)
    right = right - editWidth
    Place(pin.edit, pin, right, buttonY, editWidth, buttonHeight)
    SetPublishButton(pin.edit, editLabel, View.state)
    local formationWidth = asTeam and FORMATION_WIDTH or 60
    local formationX = right - formationWidth - 12
    local left = portraitWidth + padding
    local textWidth = formationX - left - padding * 2
    local top = floor((height - (hasNote and 54 or 36)) / 2)
    Place(pin.title, pin, left, top, textWidth, 18)
    Place(pin.meta, pin, left, top + 18, textWidth, 18)
    Place(pin.comment, pin, left, top + 38, textWidth, 16)
    pin.comment:SetShown(hasNote)
    Place(pin.divider, pin, formationX - padding, padding, 1, height - 2 * padding)
    Paint(pin.divider, "rule")
    Place(pin.formation, pin, formationX, floor((height - 36) / 2), formationWidth, 36)
    SetFormation(pin.formation, own, asTeam)
    return height + 8
end

local function PaintSection(window, heading, scope, state, width, shown, empty)
    heading:SetShown(shown)
    local right = width - 12
    if scope == "player" and window.playerSort then
        local sort = window.playerSort
        local showSort = shown and state.scope == scope
        sort:SetShown(showSort)
        if showSort then
            local order = state.locations and state.locations.sort or state.playerSort or "native"
            local label = L(order == "native" and "sort.label" or "sort.short_" .. order)
            window.measure:SetText(label)
            local size = max(76, ceil(window.measure:GetStringWidth()) + 31)
            Place(sort, heading, right - size, 2, size, 26)
            SetButton(sort, label, true, order ~= "native")
            right = right - size - GAP
        else
            local dropdown = GUI().DropdownFrame
            if dropdown and dropdown.anchor == sort then CloseDropdown(window) end
        end
    end
    if heading.filters then
        local filters = state.resultFilters and state.resultFilters[scope] or EMPTY
        local canFilterComposition = (scope == "team" and state.canFilterTeamComposition)
            or (scope == "player" and state.canFilterPlayerComposition)
        local active = false
        local y = floor((SECTION_HEIGHT - FILTER_HEIGHT) / 2)
        local roleFilters = heading.roleFilters or EMPTY
        for index = #roleFilters, 1, -1 do
            local group = roleFilters[index]
            local available = shown and canFilterComposition == true
            group:SetShown(available)
            if available then
                local condition = filters[group.roleKey]
                local yes, no = L("filter.role_present"), L("filter.role_absent")
                local yesWidth = PaintFilterChip(group.present, yes, condition == "present", L("filter.has_" .. group.roleKey))
                local noWidth = PaintFilterChip(group.absent, no, condition == "absent", L("filter.no_" .. group.roleKey))
                local choiceWidth = max(yesWidth, noWidth)
                local width = 20 + 2 * choiceWidth
                Place(group, heading, right - width, y, width, FILTER_HEIGHT)
                Place(group.present, group, 19, 0, choiceWidth, FILTER_HEIGHT)
                Place(group.absent, group, 20 + choiceWidth, 0, choiceWidth, FILTER_HEIGHT)
                right = right - width - GAP
                active = active or condition ~= nil
            elseif View.tooltipOwner == group.present or View.tooltipOwner == group.absent then
                HideTooltip(View.tooltipOwner)
            end
        end
        for index = #heading.filters, 1, -1 do
            local button = heading.filters[index]
            local available = shown and (not button.compositionOnly or canFilterComposition == true)
            button:SetShown(available)
            if available then
                local key = button.filterKey
                local selected = filters[key] == true
                local width = PaintFilterChip(button, button.filterLabel and L(button.filterLabel) or "", selected, L(button.filterTooltip))
                Place(button, heading, right - width, y, width, FILTER_HEIGHT)
                right = right - width - GAP
                active = active or selected
            elseif View.tooltipOwner == button then
                HideTooltip(button)
            end
        end
        if scope == "player" then
            local range = window.levelRange
            range:SetShown(shown)
            if shown then
                SyncLevelFields(range, state)
                SetText(range.label, L("filter.level_range"), (filters.minLevel or filters.maxLevel) and "accent" or "secondary")
                local labelWidth = ceil(range.label:GetStringWidth()) + 6
                local size = labelWidth + 82
                Place(range, heading, right - size, 0, size, SECTION_HEIGHT)
                Place(range.label, range, 0, y, labelWidth, FILTER_HEIGHT)
                Place(range.low, range, labelWidth, y, 35, FILTER_HEIGHT)
                Place(range.separator, range, labelWidth + 35, y, 12, FILTER_HEIGHT)
                Place(range.high, range, labelWidth + 47, y, 35, FILTER_HEIGHT)
                right = right - size - GAP
                active = active or filters.minLevel ~= nil or filters.maxLevel ~= nil
            end
            local area = window.playerArea
            if area then
                local visible = shown and state.locations ~= nil
                area:SetShown(visible)
                if visible then
                    local mode = state.locations.filter
                    local label = L("area.short_" .. (mode or "all"))
                    window.measure:SetText(label)
                    local size = max(68, ceil(window.measure:GetStringWidth()) + 31)
                    Place(area, heading, right - size, 3, size, 26)
                    SetButton(area, label, true, mode ~= nil, L("area.hint"))
                    right = right - size - GAP
                    active = active or mode ~= nil
                elseif GUI().DropdownFrame and GUI().DropdownFrame.anchor == area then
                    CloseDropdown(window)
                end
            end
        end
        local clear = heading.clearFilters
        clear:SetShown(active)
        if active then
            local label = L("filter.clear_short")
            window.measure:SetText(label)
            local size = ceil(window.measure:GetStringWidth()) + 16
            Place(clear, heading, right - size, y, size, FILTER_HEIGHT)
            SetButton(clear, label, true, false, L("filter.clear_results"))
            right = right - size - GAP
        elseif View.tooltipOwner == clear then
            HideTooltip(clear)
        end
    end
    if shown then
        local label = L("scope." .. scope)
        if empty then
            local description = label .. " · " .. L("empty." .. scope)
            window.measure:SetText(description)
            label = window.measure:GetStringWidth() <= right - 10 and description or label .. " (0)"
        end
        Place(heading.text, heading, 10, 0, right - 10, SECTION_HEIGHT - 1)
        SetText(heading.text, label, "secondary")
        Paint(heading.fill, "section")
    end
end

local function SetSearchSpin(icon, animate)
    if animate then
        -- GUI2 control motions are one-shot. Use a client-side loop for search feedback.
        if not icon.spin then
            icon.spin = icon:CreateAnimationGroup()
            icon.spin:SetLooping("REPEAT")
            local rotation = icon.spin:CreateAnimation("Rotation")
            rotation:SetDegrees(-360)
            rotation:SetDuration(.7)
        end
        if not icon.spin:IsPlaying() then icon.spin:Play() end
    elseif icon.spin and icon.spin:IsPlaying() then
        icon.spin:Stop()
    end
end

local function SearchWaitText(state, seconds)
    local key = state.queuedSearchKind == "category" and "empty.search_category_seconds"
        or state.queuedSearchKind == "reopen" and "empty.search_reopen_seconds" or "empty.search_wait_seconds"
    return Format(key, seconds)
end

function View:UpdateSearchHint()
    local state, window = self.state, self.window
    if not window then return end
    local empty = window.empty
    local hint = empty.searchHint
    if not state or not state.slowSearch or state.searchStatus ~= "loading" or state.publishing
        or not empty:IsVisible() then
        if hint then hint:Hide() end
        return
    end
    if not hint then
        hint = Label(empty, 12, "CENTER")
        hint:SetPoint("TOP", empty, "BOTTOM", 0, -7)
        hint:SetJustifyV("TOP")
        hint:SetWordWrap(true)
        if hint.SetMaxLines then hint:SetMaxLines(3) end
        empty.searchHint = hint
    end
    hint:SetSize(min(460, window.results:GetWidth() - 16), 48)
    SetText(hint, L("empty.slow_search"), "muted")
    hint:Show()
end

local function DrawEmpty(window, status, scope, teams, players, width, height, filters, top, hasQuery)
    local empty = window.empty
    local show = #teams == 0 and #players == 0
    empty:SetShown(show)
    window.emptyScope = nil
    if not show then
        SetSearchSpin(empty.icon, false)
        return
    end
    local ready = status == "ready"
    local other = ready and (scope == "team" and #(View.state.players or EMPTY) > 0 and "player"
        or scope == "player" and #(View.state.teams or EMPTY) > 0 and "team")
    window.emptyScope = other or nil
    local key = ready and (scope == "all" and "ready" or scope) or status
    local waiting = status == "loading" or View.state.waitingForSearch
    local showAction = other or (not waiting and View.state.searchEnabled and (not ready or not filters))
    local showClear = ready and filters and Finder.ClearFilters ~= nil
    local cardWidth = min(width, 350)
    local cardHeight = (showAction or showClear) and 118 or 83
    Place(empty, window.results, floor((width - cardWidth) / 2), max(top, min(110, floor((height - cardHeight) / 3))), cardWidth, cardHeight)
    Paint(empty.fill, "empty")
    GUI():SetBorderColor(empty, Color("rule"))
    Atlas(empty.icon, waiting and "uitools-icon-refresh" or "uitools-icon-search")
    empty.icon:SetVertexColor(Color("muted"))
    Place(empty.icon, empty, floor((cardWidth - 22) / 2), 12, 22, 22)
    SetSearchSpin(empty.icon, status == "loading" and GUI():ShouldAnimateControl(empty))
    Place(empty.text, empty, 12, 37, cardWidth - 24, 36)
    local seconds = View.state.searchWaitSeconds
    local message = status == "idle" and waiting and (seconds and SearchWaitText(View.state, seconds) or L("empty.search_wait"))
        or status == "failed" and View.state.statusText
        or status == "idle" and View.state.coverageMissing and L("empty.coverage")
        or L("empty." .. key)
    if ready and hasQuery then
        message = L("empty.query")
        if View.state.queryMayMissNotes then message = message .. "\n" .. L("filter.query_limited") end
    end
    SetText(empty.text, message)
    View:UpdateSearchHint()
    if showAction then
        local label = other and L("scope." .. other) or L("action." .. ((status == "failed" or status == "restricted") and "retry"
            or status == "idle" and "search" or "refresh"))
        Place(empty.action, empty, floor(cardWidth / 2) - (showClear and 152 or 74), 80, 148, 27)
        SetButton(empty.action, label, true)
    end
    if showClear then
        Place(empty.clear, empty, floor(cardWidth / 2) + (showAction and 4 or -74), 80, 148, 27)
        SetButton(empty.clear, L("action.clear_filters"), true)
    end
    empty.action:SetShown(not not showAction)
    empty.clear:SetShown(showClear)
end

function View:UpdateSearchWait(seconds)
    local state = self.state
    if not state or state.publishing or not self:IsShown() then return end
    local window = self.window
    local message = SearchWaitText(state, seconds)
    if state.searchStatus == "idle" and window.empty:IsVisible() then
        SetText(window.empty.text, message)
    end
    local search = window.activitySearch
    if search:IsVisible() and state.activitySearchState ~= "queued" then
        search.finderTooltip = message
        if self.tooltipOwner == search then ShowButtonTooltip(search) end
    end
end

local function SameSelection(left, right)
    for id in pairs(left) do if not right[id] then return false end end
    for id in pairs(right) do if not left[id] then return false end end
    return true
end

local function WithdrawnRow(entry)
    if entry.withdrawn then return entry end
    -- Keep only normalized display fields. Engine-owned note markup may no longer be valid.
    return {
        withdrawn = true,
        activity = entry.activity, activityNames = entry.activityNames, activityIDs = entry.activityIDs,
        art = entry.art, artFallback = entry.artFallback,
        name = entry.name, level = entry.level, style = entry.style, comment = entry.comment,
        lineup = entry.lineup, roles = entry.roles, roleCounts = entry.roleCounts, members = entry.members,
        maxMembers = entry.maxMembers, isFull = entry.isFull, hasFriend = entry.hasFriend, hasGuildMate = entry.hasGuildMate,
    }
end

local function KeepPositions(ids, entries, hold)
    if #ids == 0 then return EMPTY end
    local unchanged = #ids == #entries
    if unchanged then
        for i, id in ipairs(ids) do if entries[i].id ~= id then unchanged = false; break end end
    end
    local previous = hold.previous
    if unchanged then
        for _, entry in ipairs(entries) do if entry.id then previous[entry.id] = entry end end
        return entries
    end
    local byID, visible = {}, {}
    for _, entry in ipairs(entries) do if entry.id then byID[entry.id] = entry end end
    for i, id in ipairs(ids) do
        local entry = byID[id]
        if not entry and previous[id] and hold.withdrawnIDs and hold.withdrawnIDs[id] then
            entry = WithdrawnRow(previous[id])
        end
        previous[id] = entry
        visible[i] = entry or UNAVAILABLE
    end
    return visible
end

local function ActivityControlWidth(window, label, minimum, padding)
    window.measure:SetText(label)
    return max(minimum, ceil(window.measure:GetStringWidth()) + padding)
end

local function PaintActivitySearchBadge(button, searchState)
    local badge = button.badge
    if searchState ~= "searching" and searchState ~= "queued" then searchState = nil end
    if badge.searchState ~= searchState then
        badge.searchState = searchState
        if searchState == "searching" then
            Atlas(badge, "uitools-icon-refresh")
            badge:SetSize(12, 12)
        elseif searchState == "queued" then
            Atlas(badge, CIRCLE_FILL)
            badge:SetSize(6, 6)
        end
    end
    badge:SetShown(searchState ~= nil)
    if searchState then badge:SetVertexColor(Color("gold")) end
    SetSearchSpin(badge, searchState == "searching" and GUI():ShouldAnimateControl(button))
end

local function DrawActivityRail(window, rail, recommended, width)
    local selected = rail.selected
    local items = recommended.items
    for id in pairs(selected) do
        if not recommended.byID[id] then items = rail.items; break end
    end
    local count, selectedWidth = 0, 0
    for _, item in ipairs(items) do
        if selected[item.id] then
            count = count + 1
            selectedWidth = selectedWidth + min(item.width, width) + 4
        end
    end
    local room, hidden = width + 4, 0
    local fits = {}
    if selectedWidth > room then
        room = room - ActivityControlWidth(window, "+" .. count, 35, 12) - 4
    end
    for i, item in ipairs(items) do
        if selected[item.id] then
            local occupied = min(item.width, width) + 4
            if occupied <= room then
                fits[i], room = true, room - occupied
            else
                hidden = hidden + 1
            end
        end
    end
    local visible, x = 0, 0
    for i, item in ipairs(items) do
        local checked = selected[item.id] == true
        local itemWidth = min(item.width, width)
        if fits[i] or (not checked and items == recommended.items and hidden == 0 and itemWidth + 4 <= room) then
            if not checked then room = room - itemWidth - 4 end
            visible = visible + 1
            Reserve(rail.buttons, visible, rail, MakeActivityFilter, rail.select)
            local button = rail.buttons[visible]
            Place(button, rail, x, 0, itemWidth, ACTIVITY_HEIGHT)
            SetRailButton(button, item, true, checked)
            x = x + itemWidth + 4
        end
    end
    for i = visible + 1, #rail.buttons do
        local button = rail.buttons[i]
        if View.tooltipOwner == button then HideTooltip(button) end
        button.finderID = nil
        button:Hide()
    end
    local overflow = window.activityOverflow
    overflow:SetShown(hidden > 0)
    if hidden > 0 then
        local label = "+" .. hidden
        Place(overflow, rail, x, 0, ActivityControlWidth(window, label, 35, 12), ACTIVITY_HEIGHT)
        SetButton(overflow, label, true, false, Format("filter.activities_overflow", hidden))
    elseif View.tooltipOwner == overflow then
        HideTooltip(overflow)
    end
end

local function DrawActivityFilters(window, state, inset, y, width, maxHeight, reset)
    local rail = window.activities
    local activities, draft = state.activities or EMPTY, state.activityDraft or state.selected or EMPTY
    local selectionChanged = not rail.selected or not SameSelection(rail.selected, draft)
    if selectionChanged then
        rail.selected = {}
        for id in pairs(draft) do rail.selected[id] = true end
    end
    MeasureRail(window, rail, activities)
    local recommended = rail.recommended
    local recommendations = state.recommendedActivities or activities
    if recommended.source ~= recommendations or recommended.catalog ~= rail.items then
        recommended.source, recommended.catalog = recommendations, rail.items
        recommended.items, recommended.byID = {}, {}
        for _, activity in ipairs(recommendations) do recommended.byID[activity.id] = true end
        for _, item in ipairs(rail.items) do
            if recommended.byID[item.id] then recommended.items[#recommended.items + 1] = item end
        end
    end

    local showPicker = #activities > 0 or (state.categoryID ~= nil and state.browseSupported ~= false)
    local hasSelection = next(draft) ~= nil
    local expanded = showPicker and window.activitiesExpanded == true
    window.activitiesExpanded = expanded
    if expanded then
        if reset or not window.activityPickerStart then
            window.activityPickerStart = { selection = rail.selected, showAll = state.showAll }
        end
    else
        window.activityPickerStart = nil
    end
    local search = window.activitySearch
    local searchState, searchEnabled = state.activitySearchState, state.activitySearchEnabled
    if searchEnabled == nil then
        if state.searchStatus == "loading" then searchState = "searching"
        elseif state.waitingForSearch then searchState = "waiting" end
        searchEnabled = state.searchEnabled == true and searchState == nil
    end
    local showSearch = state.browseSupported ~= false and (state.searchStatus ~= "restricted" or searchEnabled)
    local right = inset + width
    if showSearch then
        local label = L(state.searchFailed and "action.retry" or "action.search_label")
        local searchWidth = ActivityControlWidth(window, label, 76, 44)
        right = right - searchWidth
        Place(search, window.main, right, y, searchWidth, ACTIVITY_HEIGHT)
        local tooltip = searchState == "queued" and L("action.search_queued")
            or state.searchWaitSeconds and SearchWaitText(state, state.searchWaitSeconds)
            or searchState == "manual" and L("action.search_apply")
            or searchState == "waiting" and L("action.wait_search")
            or searchState == "searching" and L("empty.loading") or nil
        local tooltipChanged = search.finderTooltip ~= tooltip
        SetButton(search, label, searchEnabled, false, tooltip)
        if tooltipChanged and View.tooltipOwner == search then
            if tooltip then ShowButtonTooltip(search) else HideTooltip(search) end
        end
        right = right - 8
    end
    search:SetShown(showSearch)
    PaintActivitySearchBadge(search, showSearch and searchState or nil)

    local toggle = window.activityToggle
    toggle:SetShown(showPicker)
    window.allActivities:SetShown(showPicker)
    window.activityClear:SetShown(showPicker and hasSelection)
    rail:SetShown(showPicker)
    if showPicker then
        local more, collapse = L("filter.activities_more"), L("filter.activities_collapse")
        local padding = PANEL_BUTTON_LABEL_INSET + toggle.finderLabelRightInset + 2
        local toggleWidth = max(ActivityControlWidth(window, more, 56, padding), ActivityControlWidth(window, collapse, 56, padding))
        right = right - toggleWidth
        Place(toggle, window.main, right, y, toggleWidth, ACTIVITY_HEIGHT)
        if toggle.finderSelected ~= expanded then toggle.arrow:SetRotation(expanded and math.pi or 0) end
        toggle.arrow:SetVertexColor(Color(expanded and "accent" or "text"))
        SetButton(toggle, expanded and collapse or more, true, expanded)
        right = right - 4
        if hasSelection then
            local clear = L("filter.activities_clear")
            local clearWidth = ActivityControlWidth(window, clear, 52, 16)
            right = right - clearWidth
            Place(window.activityClear, window.main, right, y, clearWidth, ACTIVITY_HEIGHT)
            SetButton(window.activityClear, clear, true)
            right = right - 4
        end
        local all = L("filter.all_activities")
        local allWidth = ActivityControlWidth(window, all, 52, 16)
        Place(window.allActivities, window.main, inset, y, allWidth, ACTIVITY_HEIGHT)
        SetButton(window.allActivities, all, true, not hasSelection)
        local railX = inset + allWidth + 4
        local railWidth = max(0, right - railX)
        local railChanged = rail.paintedItems ~= rail.items or rail.paintedRecommended ~= recommended.items or rail.skin ~= View.skin
            or rail.finderWidth ~= railWidth or selectionChanged
        Place(rail, window.main, railX, y, railWidth, ACTIVITY_HEIGHT)
        if railChanged then
            rail.paintedItems, rail.paintedRecommended, rail.skin = rail.items, recommended.items, View.skin
            DrawActivityRail(window, rail, recommended, railWidth)
        end
    end

    window.activityQuery:SetShown(expanded)
    window.allLevels:SetShown(expanded)
    if not expanded then
        if window.activityQuery:HasFocus() then window.activityQuery:ClearFocus() end
        if window.activityQuery:GetText() ~= "" then window.activityQuery:SetValue("", true) end
        window.activityEmpty:Hide()
        HideActivityGrid(window.activityGrid)
        return 0
    end
    local pickerY = y + ACTIVITY_STEP - 1
    local levelsLabel = L("filter.all_levels")
    local levelsWidth = ActivityControlWidth(window, levelsLabel, 0, 34)
    Place(window.allLevels, window.main, inset + width - levelsWidth, pickerY, levelsWidth, ACTIVITY_HEIGHT)
    SetButton(window.allLevels, levelsLabel, true, state.showAll == true)
    Place(window.activityQuery, window.main, inset, pickerY, width - levelsWidth - GAP, ACTIVITY_HEIGHT)
    window.activityQuery.placeholder:SetText(L("filter.activities_query"))
    PaintQueryField(window.activityQuery)
    if reset then window.activityQuery:SetValue("", true) end
    return ACTIVITY_STEP + UpdateActivityGrid(window, inset, pickerY + ACTIVITY_STEP, width, maxHeight, reset, selectionChanged)
end

function View:CanDockDungeons()
    return UIParent:GetWidth() - 2 * WINDOW_MARGIN >= DUNGEON_DOCK_MIN_WIDTH
end

local function LayoutWindow(window, floatingDungeons, dockedDungeons)
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    local minWidth = dockedDungeons and DUNGEON_DOCK_MIN_WIDTH or 802
    local availableWidth, availableHeight = max(1, screenWidth - 2 * WINDOW_MARGIN), max(1, screenHeight - 2 * WINDOW_MARGIN)
    local scale = min(1, availableWidth / minWidth, availableHeight / (460 + TOP_LINK_SPACE))
    local total = floor(min(dockedDungeons and 1200 or 1040, max(minWidth, availableWidth / scale)))
    local sideWidth = floatingDungeons and DUNGEON_PANE_MAX_WIDTH
        or min(DUNGEON_PANE_MAX_WIDTH, max(DUNGEON_PANE_MIN_WIDTH, floor(total * .172)))
    local mainWidth = total - (dockedDungeons and sideWidth + 8 or 0)
    local height = floor(min(620, max(460, availableHeight / scale - TOP_LINK_SPACE)))
    if window.layoutScale ~= scale or window.screenWidth ~= screenWidth or window.screenHeight ~= screenHeight
        or window.layoutWidth ~= total or window.layoutHeight ~= height
    then
        if floatingDungeons or dockedDungeons then HideDungeonTooltip(window) end
        window.layoutScale, window.screenWidth, window.screenHeight = scale, screenWidth, screenHeight
        window.layoutWidth, window.layoutHeight = total, height
        if window.root.SetScale then window.root:SetScale(scale) end
        window.root:SetSize(total, height + TOP_LINK_SPACE)
        if window.root.SetClampRectInsets then
            local inset = WINDOW_MARGIN / scale
            window.root:SetClampRectInsets(-inset, inset, inset, -inset)
        end
        if not window.dragging then ClampWindow(window) end
    end
    return mainWidth, height, sideWidth
end

local function Apply(window, state)
    local g = GUI()
    View:SetScrollOptions(state.displayOptions)
    local skin = state.skin == "dark" and "dark" or "native"
    View.native = skin == "native"
    if skin ~= View.skin then
        View.skin = skin
        for _, frame in ipairs(View.cornerSurfaces) do frame:SetCornerRadius(View.native and 0 or nil) end
        CloseDropdown(window)
        g.WindowAppearance:Refresh(window.main)
        g.WindowAppearance:Refresh(window.side)
        if window.publisherCard then g.WindowAppearance:Refresh(window.publisherCard) end
    end
    window.style:SetMenuAppearance(View.native and "native" or nil)
    PaintStyleField(window.style)
    PaintQueryField(window.query)
    window.revision = window.revision + 1
    local showDungeons = state.showDungeons == true
    local floatingDungeons = showDungeons and state.dungeonsFloating == true
    local dockedDungeons = showDungeons and not floatingDungeons
    local mainWidth, height, sideWidth = LayoutWindow(window, floatingDungeons, dockedDungeons)
    local gutter = View.native and 9 or 8
    local head = 28
    window.gutter = gutter
    Place(window.main, window.root, 0, 0, mainWidth, height)
    local bodyWidth = mainWidth - 2 * gutter
    Place(window.header, window.main, gutter, 4, mainWidth - 2 * gutter, head)
    local settingsX = bodyWidth - 51
    local rightTitleInset = bodyWidth - settingsX + 8
    if window.hiddenListButton then
        window.binding:SetNative(View.native)
        local enabled = not state.publishing
        if window.binding:IsEnabled() ~= enabled then window.binding:SetEnabled(enabled) end
        local width = 24
        local x = settingsX - width - 8
        Place(window.hiddenListButton, window.header, x, floor((head - 22) / 2), width, 22)
        SetButton(window.hiddenListButton, "", not state.publishing, false, L("action.hidden_list"))
        x = x - width - 8
        Place(window.favoriteButton, window.header, x, floor((head - 22) / 2), width, 22)
        SetButton(window.favoriteButton, "", not state.publishing and state.searchStatus ~= "restricted", false, L("favorite.title"))
        SetButton(window.settings, "", true, false, L("action.settings"))
        rightTitleInset = bodyWidth - x + 8
    end
    local dungeonTitle = L("dungeons.title")
    local showOpener = state.canShowDungeons == true and not showDungeons
    local titleInset = window.binding and (window.binding.prefixWidth + window.binding.maxKeyWidth + 32) or 8
    if showOpener then
        local width = ActivityControlWidth(window, dungeonTitle, 0, 16)
        local x = window.binding and bodyWidth - rightTitleInset - width or 4
        Place(window.dungeonOpener, window.header, x, floor((head - 22) / 2), width, 22)
        SetButton(window.dungeonOpener, dungeonTitle, true)
        if window.binding then rightTitleInset = bodyWidth - x + 8 else titleInset = 4 + width + 8 end
    end
    window.dungeonOpener:SetShown(showOpener)
    DrawHeader(window.header, bodyWidth, head, Finder.title, L("action.close"), rightTitleInset, titleInset)
    SetBeaconPulse(window.header.mark, state.activitySearchState == "searching" and g:ShouldAnimateControl(window.header))
    Place(window.settings, window.header, settingsX, floor((head - 22) / 2), 22, 22)

    local resetCategory = window.categoryID ~= state.categoryID
    local scope = state.scope or "all"
    local resetScope = window.scope ~= scope
    local list = window.results
    local oldLayout = list.layout
    local previousFilters = window.resultFilters
    local playerFilterChanged = previousFilters and state.resultFilters and previousFilters.player ~= state.resultFilters.player
    local reset = resetCategory or resetScope or window.sortOrder ~= state.playerSort
        or window.scrollBatch ~= state.withdrawnIDs or window.scrollStyle ~= state.style or window.scrollQuery ~= state.query
    if resetCategory or resetScope then CloseDropdown(window) end
    window.categoryID, window.scope = state.categoryID, scope
    window.resultFilters, window.sortOrder = state.resultFilters, state.playerSort
    window.scrollBatch, window.scrollStyle, window.scrollQuery = state.withdrawnIDs, state.style, state.query
    local rowY = head + 8
    local inset = gutter + 5
    local toolbarWidth = bodyWidth - 10
    local publishWidth = 144
    local categories = state.categories or EMPTY
    window.categories.width, window.categories.height = toolbarWidth - publishWidth - 8, 28
    Place(window.categories, window.main, inset, rowY, window.categories.width, 28)
    if resetCategory and #categories > 0 then
        for i, item in ipairs(categories) do if item.id == state.categoryID then window.categories.index = i; break end end
    end
    MeasureRail(window, window.categories, categories)
    DrawRail(window.categories)
    Place(window.publish, window.main, mainWidth - inset - publishWidth, rowY, publishWidth, 28)
    SetPublishButton(window.publish, L(state.own and "action.manage" or state.inGroup and "action.list_team" or "action.list_self"), state)
    Place(window.categoryRule, window.main, inset, rowY + 29, toolbarWidth, 1)
    Paint(window.categoryRule, "border")

    rowY = rowY + 30
    local selected = state.selected or EMPTY
    local selectionChanged = not SameSelection(window.scrollSelection or EMPTY, selected)
    if selectionChanged then
        window.scrollSelection = {}
        for id in pairs(selected) do window.scrollSelection[id] = true end
        reset = true
    end
    local hasActivity = next(selected) ~= nil
    -- Reserve room for wrapped search controls, the footer, and the empty-results card with section headings.
    local resultsSpace = 61 + 30 + 118 + SECTION_HEIGHT * (scope == "all" and 2 or 1) + (state.own and 80 or 0)
    local maxGridHeight = max(1, floor((height - rowY - (2 * ACTIVITY_STEP - 1) - resultsSpace) / ACTIVITY_STEP)) * ACTIVITY_STEP
    local activityHeight = DrawActivityFilters(window, state, inset, rowY, toolbarWidth, maxGridHeight, resetCategory)

    local status = state.searchStatus or "idle"
    local ready = status == "ready"
    local teams, players = state.teams or EMPTY, state.players or EMPTY
    local allCounts = { #teams + #players, #teams, #players }
    rowY = rowY + ACTIVITY_STEP - 1 + activityHeight
    local scopeWidth = 0
    for i, token in ipairs(SCOPES) do
        local label = L("scope." .. token) .. (ready and " (" .. allCounts[i] .. ")" or "")
        window.measure:SetText(label)
        local width = min(122, max(66, ceil(window.measure:GetStringWidth()) + 15))
        Place(window.scopes[i], window.scopeSurface, scopeWidth, 0, width, 26)
        SetButton(window.scopes[i], label, true, token == scope)
        scopeWidth = scopeWidth + width + 1
    end
    local styles = state.styles or EMPTY
    local stylesChanged = window.styleSource ~= styles
    if stylesChanged then
        window.styleSource = styles
        window.stylesByID = {}
        window.styleOptions = { { value = STYLE_ALL, text = L("filter.style_all") } }
        for _, style in ipairs(styles) do
            window.stylesByID[style.id] = style
            window.styleOptions[#window.styleOptions + 1] = { value = style.id, text = StyleOptionText(style) }
        end
    end
    local style = state.style or STYLE_ALL
    Place(window.scopeSurface, window.main, inset, rowY, scopeWidth - 1, 26)
    Paint(window.scopeSurface.fill, "well")
    g:SetBorderColor(window.scopeSurface, Color("rule"))
    local right = mainWidth - inset
    local styleWidth = 104
    SetText(window.styleLabel, L("filter.style"), "secondary")
    local styleLabelWidth = ceil(window.styleLabel:GetStringWidth()) + 8
    local styleGroupWidth = styleWidth + styleLabelWidth
    local queryRoom = right - inset - scopeWidth - 22 - styleGroupWidth
    if queryRoom < 180 then
        rowY = rowY + 30
        queryRoom = right - inset - 14 - styleGroupWidth
    end
    local queryWidth = min(430, queryRoom)
    local queryX = right - queryWidth
    local styleRight = queryX - 8
    Place(window.style, window.main, styleRight - styleWidth, rowY, styleWidth, 26)
    Place(window.styleLabel, window.main, styleRight - styleGroupWidth, rowY, styleLabelWidth - 4, 26)
    window.style:SetValue(style, stylesChanged and REFRESH_STYLE or SILENT_STYLE)
    Place(window.query, window.main, queryX, rowY, queryWidth, 26)
    local query = state.query or ""
    if window.query:GetText() ~= query then window.query:SetValue(query, true) end
    Place(window.toolbar, window.main, gutter, head + 4, bodyWidth, rowY + 30 - (head + 4))
    Paint(window.toolbar, "panel")
    Place(window.toolbarRule, window.main, inset, rowY + 29, toolbarWidth, 1)
    Paint(window.toolbarRule, "rule")

    teams = ready and scope ~= "player" and teams or EMPTY
    players = ready and scope ~= "team" and players or EMPTY
    local statusText = status ~= "failed" and state.statusText or nil
    local footer = state.resultsCached and L("results.cached") or (not state.searchDeferred and statusText) or ""
    if state.searchFailed and state.resultsCached then
        footer = Format("results.cached_after_failure", statusText or L("empty.failed"))
    end
    local partial = ready and state.partialResults and L("results.partial") or ""
    local hasQuery = query:find("%S") ~= nil
    if ready and hasQuery and state.queryMayMissNotes and (#teams > 0 or #players > 0) then
        if footer == "" then footer = L("filter.query_limited")
        elseif partial == "" then partial = L("filter.query_limited") end
    end
    local showFooter = footer ~= "" or partial ~= ""
    local width = bodyWidth - 16
    rowY = rowY + 31
    rowY = rowY + DrawPin(window, state.own, width, rowY)
    local combined = scope == "all"
    local showHeading = ready and (YUI.IsForever or combined and #teams > 0 and #players > 0)
    local showTeam = showHeading and scope ~= "player"
    local showPlayer = showHeading and scope ~= "team"
    local parent = combined and list or window.main
    for _, heading in ipairs(window.resultHeadings) do
        if heading:GetParent() ~= parent then
            heading:SetParent(parent)
            heading.finderY = nil
        end
    end
    PaintSection(window, window.teamHeading, "team", state, width, showTeam, combined and #teams == 0 and #players > 0)
    PaintSection(window, window.playerHeading, "player", state, width, showPlayer, combined and #players == 0 and #teams > 0)
    local resultsTop = rowY
    if showHeading and not combined then
        Place(showTeam and window.teamHeading or window.playerHeading, parent, gutter + 3, rowY, width, SECTION_HEIGHT)
        rowY = rowY + SECTION_HEIGHT
    end
    local extent = height - rowY - (showFooter and 30 or 8)
    local hold = window.resultHold
    if hold then
        if state.publishing or not ready or state.resultsCached or hold.category ~= state.categoryID or hold.scope ~= state.scope
            or hold.style ~= state.style or hold.query ~= state.query or not SameSelection(hold.selection, selected)
            or hold.resultFilters ~= state.resultFilters or hold.playerSort ~= state.playerSort
            or hold.width ~= width or hold.top ~= rowY or hold.extent ~= extent
            or hold.withdrawnIDs ~= state.withdrawnIDs or hold.hiddenLeaderRevision ~= state.hiddenLeaderRevision
            or hold.favoriteRevision ~= state.favoriteRevision
        then
            window.resultHold = nil
        else
            teams, players = KeepPositions(hold.teams, teams, hold), KeepPositions(hold.players, players, hold)
        end
    end
    Place(window.resultSurface, window.main, gutter, resultsTop - 2, bodyWidth, rowY - resultsTop + extent + 4)
    Paint(window.resultSurface, "content")
    Place(list, window.main, gutter + 3, rowY, width, extent)
    Place(list.scrollbar, window.main, gutter + width + 4, rowY, 10, extent)
    local columns = width >= 918 and 3 or 2
    local teamHeadingHeight = combined and showTeam and SECTION_HEIGHT or 0
    local playerHeadingHeight = combined and showPlayer and SECTION_HEIGHT or 0
    local teamTop = teamHeadingHeight + (#teams > 0 and TEAM_HEADER_HEIGHT or 0)
    local playerTop = teamTop + #teams * TEAM_HEIGHT + (teamHeadingHeight > 0 and #teams > 0 and GAP or 0)
    list.layout = { teams = teams, players = players, width = width, columns = columns, revision = window.revision,
        cardWidth = floor((width - GAP * (columns - 1)) / columns), teamTop = teamTop, playerTop = playerTop,
        teamHeadingHeight = teamHeadingHeight, playerHeadingHeight = playerHeadingHeight }
    local leader, lineup, styleX, actions = TeamColumns(width)
    local positions = { 10, leader + 8, lineup, styleX, actions }
    local widths = { leader - 15, lineup - leader - 16, FORMATION_WIDTH, 72, 70 }
    for i, key in ipairs({ "activity", "leader", "lineup", "style", "action" }) do
        Place(window.columnLabels[i], window.teamColumns, positions[i], 0, widths[i], TEAM_HEADER_HEIGHT)
        SetText(window.columnLabels[i], L("column." .. key), "muted")
    end
    Paint(window.teamColumns.fill, "section")
    if #teams > 0 then
        window.teamColumns.separator:SetHeight(GUI():GetPixelSize(window.teamColumns, 1, 1))
        Paint(window.teamColumns.separator, "content")
    end
    local contentHeight = playerTop + playerHeadingHeight + (#players > 0 and ceil(#players / columns) * PLAYER_HEIGHT - GAP or 0)
    if not reset and combined and playerFilterChanged and oldLayout and oldLayout.playerHeadingHeight > 0
        and oldLayout.playerTop + oldLayout.playerHeadingHeight > list.offset and oldLayout.playerTop < list.offset + list.extent
    then
        list.offset = playerTop + list.offset - oldLayout.playerTop
    elseif previousFilters ~= state.resultFilters then
        reset = true
    elseif not reset and oldLayout and oldLayout.columns ~= columns then
        local oldPlayerStart = oldLayout.playerTop + oldLayout.playerHeadingHeight
        if list.offset >= oldPlayerStart and #oldLayout.players > 0 and #players > 0 then
            -- Keep the previous top player row in view when docking changes the column count.
            local playerOffset = list.offset - oldPlayerStart
            local firstIndex = floor(playerOffset / PLAYER_HEIGHT) * oldLayout.columns
            StopViewportScroll(list)
            list.offset = playerTop + playerHeadingHeight
                + floor(firstIndex / columns) * PLAYER_HEIGHT + playerOffset % PLAYER_HEIGHT
        end
    end
    SetScroll(list, contentHeight, extent, reset)
    local topLink = window.backToTop
    local topLinkWidth = ceil(topLink.text:GetStringWidth()) + 12
    Place(topLink, window.root, mainWidth - gutter - topLinkWidth, height + 4, topLinkWidth, 20)
    topLink:SetShown(contentHeight > extent and not state.publishing)
    -- Reserve for a row clipped at each edge so wheel and thumb movement only rebind existing rows.
    Reserve(window.teams, min(#teams, ceil(extent / TEAM_HEIGHT) + 1), list, MakeRow, "team")
    Reserve(window.players, min(#players, columns * (ceil(extent / PLAYER_HEIGHT) + 1)), list, MakeRow, "player")
    DrawResults(list)
    DrawEmpty(window, status, scope, teams, players, width, extent,
        state.hasLocalFilters or hasActivity or state.style ~= nil or hasQuery, teamHeadingHeight + playerHeadingHeight, hasQuery)
    window.footer:SetShown(showFooter)
    if showFooter then
        Place(window.footer, window.main, gutter, height - 27, bodyWidth, 22)
        Paint(window.footer.fill, "header")
        local partialWidth = 0
        if partial ~= "" then
            window.measure:SetText(partial)
            partialWidth = min(floor(bodyWidth * .43), ceil(window.measure:GetStringWidth()) + 12)
            Place(window.footer.partial, window.footer, bodyWidth - partialWidth, 0, partialWidth - 6, 22)
            SetText(window.footer.partial, partial, "gold")
        end
        Place(window.footer.text, window.footer, 6, 0, bodyWidth - partialWidth - 12, 22)
        SetText(window.footer.text, footer, "muted")
        window.footer.partial:SetShown(partialWidth > 0)
    end

    if state.publishing then
        StopViewportScroll(list)
        StopViewportScroll(window.dungeonList)
    end

    window.side:SetShown(showDungeons)
    if showDungeons then
        local cards = state.dungeons or EMPTY
        local minimumSideHeight = 0
        if View.native then
            window.nativeSideMinHeight = window.nativeSideMinHeight or NativeDungeonPaneMinHeight()
            minimumSideHeight = window.nativeSideMinHeight
        end
        local sideX = floatingDungeons and (mainWidth - gutter - sideWidth) or mainWidth + 8
        local sideY = floatingDungeons and min(resultsTop, max(0, height - gutter - minimumSideHeight)) or 0
        local availableSideHeight = floatingDungeons and height - sideY - gutter or height
        local sideHeight = min(availableSideHeight, max(minimumSideHeight, head + 16 + max(42, #cards * DUNGEON_HEIGHT - GAP)))
        local sideExtent = sideHeight - head - 16
        local cardWidth = sideWidth - 2 * (gutter + 6)
        local side = window.side
        local resetDungeonScroll = resetCategory or window.dungeonAllLevels ~= state.showAll
        if resetDungeonScroll or side.finderX ~= sideX or side.finderY ~= sideY
            or side.finderWidth ~= sideWidth or side.finderHeight ~= sideHeight then
            HideDungeonTooltip(window)
        end
        Place(side, window.root, sideX, sideY, sideWidth, sideHeight)
        window.sideBackdrop:SetShown(floatingDungeons)
        if floatingDungeons then
            local r, g, b = Color("panel")
            window.sideBackdrop:SetColorTexture(r, g, b, 1)
        end
        Place(window.sideHeader, window.side, gutter, 4, sideWidth - 2 * gutter, head)
        DrawHeader(window.sideHeader, sideWidth - 2 * gutter, head, dungeonTitle, L("action.close"))
        Place(window.sideSurface, window.side, gutter, head + 5, sideWidth - 2 * gutter, sideExtent + 4)
        Paint(window.sideSurface, "content")
        Place(window.dungeonList, window.side, gutter + 6, head + 7, cardWidth, sideExtent)
        Place(window.dungeonList.scrollbar, window.side, sideWidth - gutter - 4, head + 7, 8, sideExtent)
        window.dungeonList.layout = { cards = cards, width = cardWidth, revision = window.revision,
            selected = state.activityDraft or selected }
        SetScroll(window.dungeonList, max(0, #cards * DUNGEON_HEIGHT - GAP), sideExtent, resetDungeonScroll)
        window.dungeonAllLevels = state.showAll
        Reserve(window.dungeons, min(#cards, ceil(sideExtent / DUNGEON_HEIGHT) + 1), window.dungeonList, MakeDungeon)
        DrawDungeons(window.dungeonList)
        local emptyY = View.native and floor((sideExtent - 30) / 2) or 3
        Place(window.dungeonEmpty, window.dungeonList, 0, emptyY, cardWidth, 30)
        SetText(window.dungeonEmpty, L("dungeons.empty"), "muted")
        window.dungeonEmpty:SetShown(#cards == 0)
    elseif window.dungeonList.layout then
        HideDungeonTooltip(window)
        StopViewportScroll(window.dungeonList)
        window.dungeonList.layout, window.dungeonList.offset, window.dungeonList.paintedOffset = nil, 0, nil
        Release(window.dungeons)
    end

    UpdatePublisher(window, state, mainWidth, height, gutter, head)
end

function View:Show()
    if not self.window then self.window = Build() end
    local window = self.window
    self.state = self.state or EMPTY
    window.applying = true
    window.root:Show()
    Apply(window, self.state)
    window.applying = nil
end

function View:Hide()
    self.state = nil
    local window = self.window
    if not window then return end
    self.hiding = true
    if window.levelRange then
        window.levelRange.low:ClearFocus()
        window.levelRange.high:ClearFocus()
    end
    window.root:Hide()
    self.hiding = nil
    StopViewportScroll(window.results)
    StopViewportScroll(window.dungeonList)
    window.backToTop:Hide()
    window.results.layout, window.results.offset, window.results.paintedOffset = nil, 0, nil
    window.scrollBatch, window.scrollStyle, window.scrollQuery, window.scrollSelection = nil, nil, nil, nil
    window.resultHold = nil
    window.dungeonList.layout, window.dungeonList.offset, window.dungeonList.paintedOffset = nil, 0, nil
    window.categories.source, window.categories.items, window.categories.index = nil, nil, 1
    local rail = window.activities
    rail.source, rail.items, rail.byID, rail.selected = nil, nil, nil, nil
    rail.paintedItems, rail.paintedRecommended = nil, nil
    rail.recommended.source, rail.recommended.catalog, rail.recommended.items, rail.recommended.byID = nil, nil, nil, nil
    window.activitiesExpanded = nil
    window.activityPickerStart = nil
    window.activityQuery:SetValue("", true)
    window.activityOverflow:Hide()
    PaintActivitySearchBadge(window.activitySearch, nil)
    SetSearchSpin(window.empty.icon, false)
    HideActivityGrid(window.activityGrid)
    window.styleSource, window.stylesByID, window.styleOptions = nil, {}, {}
    Release(window.teams)
    Release(window.players)
    Release(window.dungeons)
    Release(window.categories.buttons)
    Release(window.activities.buttons)
    if window.pin.finderEntry then BindListingDetails(window.pin) end
    ResetPinPortrait(window.pin)
    window.pin:Hide()
    window.publisherSurface:Hide()
    window.publisherMode = nil
    HidePublisherCard(window.publisherCard)
    window.teamHeading:Hide()
    window.teamColumns:Hide()
    window.playerHeading:Hide()
    window.empty:Hide()
end

function View:IsShown()
    return self.window ~= nil and self.window.root:IsShown()
end

function View:GetPublisherHost()
    return self.window and self.window.publisherHost
end

function View:GetOwnRemoveSlot()
    local pin = self.window and self.window.pin
    return pin and pin.removeSlot and pin.removeSlot:IsVisible() and pin.removeSlot or nil
end

function View:SetOwnRemoveAvailable(available)
    local pin = self.window and self.window.pin
    if not pin or not pin.removeSlot then return end
    pin.removeSlot:SetShown(available == true)
    pin.removeFallback:SetShown(not available)
end

function View:GetPublisherSlots()
    local card = self.window and self.window.publisherCard
    if card and card:IsVisible() then return card.slots end
end

function View:Render(state)
    self.state = state
    if not self:IsShown() then return end
    local window = self.window
    window.applying = true
    Apply(window, state)
    self:RefreshHiddenList(window, state)
    self:RefreshFavorites(window, state)
    window.applying = nil
end
