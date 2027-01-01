local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local GUI = YUI and YUI.GUI2
if not (HUD and YUI.IsForever and GUI and GUI.CreateFrame and GUI.CreateText)
    or HUD.BattlegroundView then return end

local Settings = HUD.BattlegroundSettings
local Security = YUI.API and YUI.API.Security
local Secret = Security and Security.IsSecretValue or _G.issecretvalue
-- 只消费模型已公开的状态。预览和实战共用两组控件，时钟由调用方推进。
local View = { nodes = {}, rows = {}, upcoming = {}, offsets = {} }
HUD.BattlegroundView = View
local min, max, ceil, floor = math.min, math.max, math.ceil, math.floor
local format = string.format
local WHITE, GOLD, RED = { 1, 1, 1 }, { 1, .87, .49 }, { 1, .41, .35 }
local WIN, LOSS = { .52, .94, .75 }, { 1, .58, .52 }
local teamColor = { A = "a2dbff", H = "ff9787", N = "ffe39f" }
local objectiveOrder = {
    ab = { 1, 2, 3, 4, 5 }, ds = { 1, 2, 5, 3, 4 },
    av = { 1, 2, 4, 6, 8, 10, 12, 13 }, ws = { 1, 2 },
}
local crest = { A = "objectivewidget-icon-left", H = "objectivewidget-icon-right" }
-- 无限服 1.60.1.71619。计分栏用 UiTextureAtlas 1448，地图中立点和奥山用 AreaPOI.Icon。
-- 提前按模型编号整理左右队列。两端及两种状态的原画都单独保留。
local function Widget(x, y, size)
    size = size or 18
    return { 2829779, x / 256, (x + size) / 256, y / 256, (y + size) / 256 }
end
local function POI(id)
    local x, y = id % 14 * 18, floor(id / 14) * 18
    return { 136441, x / 256, (x + 18) / 256, y / 512, (y + 18) / 512 }
end
local function Base(neutral, ax, ay, bx, by, hx, hy, rx, ry)
    return { N = POI(neutral), A = Widget(ax, ay), H = Widget(hx, hy),
        assault = { A = Widget(bx, by), H = Widget(rx, ry) } }
end
local bases = {
    ab = {
        Base(36, 35,143, 35,123, 35,183, 35,163),  -- 兽栏
        Base(16, 35,103, 35,83, 35,223, 35,203),   -- 金矿
        Base(26, 35,63, 227,35, 55,83, 55,63),     -- 铁匠铺
        Base(21, 207,35, 187,35, 55,123, 55,103),  -- 伐木场
        Base(31, 167,35, 147,35, 55,163, 55,143),  -- 农场
    },
    ds = {
        Base(31, 155,223, 155,203, 195,203, 235,183),  -- 营地
        Base(217, 155,183, 155,163, 215,203, 195,223), -- 废墟
        Base(150, 195,163, 175,163, 215,183, 195,183), -- 废弃哨塔
        Base(145, 235,163, 215,163, 175,223, 175,203), -- 沉船湾
    },
}
local towers = { A = POI(11), H = POI(10), N = POI(6), assault = { A = POI(9), H = POI(12) } }
local graves = { A = POI(15), H = POI(13), N = POI(8), assault = { A = POI(4), H = POI(14) } }
local burnt = POI(55)
local flags = { A = Widget(174, 5, 26), H = Widget(4, 4, 26), N = POI(45) }
-- 原生图集的前缀是持旗方，战歌的图标按旗帜所属方排列。
flags.A.kit = "horde_icon_alliance_flag"
flags.H.kit = "alliance_icon_horde_flag"
local central = { A = POI(43), H = POI(44), N = flags.N }
-- 图集为透明灰度底稿，坐标取各剪影中心并保留约 5% 空白。
-- 争夺时左半使用进攻方颜色，右半保留灰色底稿。计时与据点共用图块。
local atlas = YUI.Assets and YUI.Assets.Product and YUI.Assets:Product("yhud", "gui\\battleground-objectives.png")
local tint = { A = { .39, .71, 1 }, H = { 1, .43, .21 }, N = WHITE }
local function Sprite(x, y, radius, rotate180)
    if rotate180 then radius = -radius end
    return { (x - radius) / 512, (x + radius) / 512, (y - radius) / 512, (y + radius) / 512 }
end
local function Assign(variants, sprite, split)
    for side, color in pairs(tint) do
        local tile = variants[side]
        tile.sprite, tile.tint = sprite, color
        if variants.assault and variants.assault[side] then
            tile = variants.assault[side]
            tile.sprite, tile.tint, tile.split = sprite, color, split or .5
        end
    end
end
-- 马头偏亮、铁砧右侧偏厚。按图集像素微调争夺分界，保留整幅剪影。
Assign(bases.ab[1], Sprite(66, 66, 58), 53/116)
Assign(bases.ab[2], Sprite(193, 66, 57))
Assign(bases.ab[3], Sprite(316, 71, 55), 61/110)
-- 伐木场沿用原生斜向，切面朝左下，争夺时切面随进攻方染色。
Assign(bases.ab[4], Sprite(447, 67, 54, true))
Assign(bases.ab[5], Sprite(65, 198, 58))
Assign(bases.ds[1], bases.ab[5].N.sprite)
Assign(bases.ds[2], Sprite(192, 192, 57))
Assign(bases.ds[3], Sprite(320, 194, 57))
Assign(bases.ds[4], Sprite(448, 196, 59))
Assign(towers, Sprite(64, 324, 56))
Assign(graves, Sprite(192, 327, 51))
burnt.sprite, burnt.tint = Sprite(321, 326, 56), WHITE
Assign(central, Sprite(449, 324, 54))
flags.A.sprite, flags.A.tint = Sprite(66, 451, 54), tint.A
flags.H.sprite, flags.H.tint = Sprite(193, 451, 54), tint.H
local function T(key) return HUD:T("bg.view." .. key) end
local function Team(t) return HUD:T("bg.model.team." .. (t or "N")) end
local function Clock(n)
    n = ceil(n)
    return format("%d:%02d", floor(n / 60), n % 60)
end

local function Box(parent, w, h)
    return GUI:CreateFrame(parent, { mouse = false, width = w, height = h })
end
local function Ink(label, color)
    if label.battleInk == color then return end
    label.battleInk = color
    label:SetTextColor(color[1], color[2], color[3])
end
local fonts = {}
for size = 9, 20 do fonts[size] = { size = size, outline = "outlineShadow" } end
local function Font(label, size)
    if label.battleSize == size then return end
    label.battleSize = size
    GUI:ApplyFontAppearance(label, fonts[size])
end
local function Label(parent, size, align, color)
    local text = GUI:CreateText(parent, "", size, nil, align or "CENTER")
    text:SetWordWrap(false)
    text.battleSize, text.battleInk = size, color or WHITE
    GUI:ApplyFontAppearance(text, { size = size, outline = "outlineShadow", color = text.battleInk })
    return text
end
local function Write(label, value)
    if label.battleText == value then return end
    label.battleText = value
    label:SetText(value)
end
local function Visible(region, on)
    if region:IsShown() ~= on then region:SetShown(on) end
end
local function Solid(parent, layer, r, g, b, a)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetColorTexture(r, g, b, a or 1)
    return tex
end
local function Border(parent, pad, r, g, b)
    local box = Box(parent)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", -pad, pad)
    box:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", pad, -pad)
    GUI:CreateBorder(box, r, g, b, 1)
    box:Hide()
    return box
end

local function ObjectiveIcon(parent, size)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon.symbolSize = size
    icon:SetAllPoints(parent)
    icon.hd = atlas and icon:SetTexture(atlas)
    if icon.hd then
        local right = parent:CreateTexture(nil, "ARTWORK")
        right:Hide()
        icon.right = right
        -- 任一半不可用时都回退到客户端完整图块，原生争夺图块已经自带半色。
        icon.hd = right:SetTexture(atlas)
    end
    return icon
end
local function AnchorSymbol(icon, split)
    local parent = icon:GetParent()
    icon:ClearAllPoints()
    if not split then
        icon:SetAllPoints(parent)
        return
    end
    -- 屏幕和图集使用相同比例，左右片共用一个偏移，不各自取整。
    local dx = (split - .5) * icon.symbolSize
    icon:SetPoint("TOPLEFT", parent, "TOPLEFT")
    icon:SetPoint("BOTTOMRIGHT", parent, "BOTTOM", dx, 0)
    icon.right:ClearAllPoints()
    icon.right:SetPoint("TOPLEFT", parent, "TOP", dx, 0)
    icon.right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT")
end
local function SizeFlag(icon)
    -- 原生 32 × 32 图块内光边主体约 22 像素，两层始终共用同一个正方形。
    local side = icon.symbolSize * 32 / 22
    icon.flagFace:SetSize(side, side)
end
local function ResizeSymbol(icon, size)
    if icon.symbolSize == size then return end
    icon.symbolSize = size
    icon:GetParent():SetSize(size, size)
    if icon.flagFace then SizeFlag(icon) end
    local split = icon.hd and icon.art and icon.art.split
    if split and split ~= .5 then AnchorSymbol(icon, split) end
end
local function DimSymbol(icon, dim)
    dim = dim == true
    if icon.dim ~= dim then
        icon.dim = dim
        icon:SetDesaturated(dim)
        icon:SetAlpha(dim and .82 or 1)
    end
end
local function Symbol(icon, art, dim)
    if icon.art ~= art then
        if icon.hd then
            local uv, rgb = art.sprite, art.tint
            local split = art.split
            local changed = (icon.art and icon.art.split) ~= split
            if changed then
                AnchorSymbol(icon, split)
                Visible(icon.right, split ~= nil)
            end
            if changed or not icon.art or icon.art.sprite ~= uv then
                local edge = split and (uv[1] + (uv[2] - uv[1]) * split) or uv[2]
                icon:SetTexCoord(uv[1], edge, uv[3], uv[4])
                if split then icon.right:SetTexCoord(edge, uv[2], uv[3], uv[4]) end
            end
            if not icon.art or icon.art.tint ~= rgb then
                icon:SetVertexColor(rgb[1], rgb[2], rgb[3])
            end
        else
            if not icon.art or icon.art[1] ~= art[1] then icon:SetTexture(art[1]) end
            icon:SetTexCoord(art[2], art[3], art[4], art[5])
        end
        icon.art = art
    end
    DimSymbol(icon, dim)
end
local function Art(s, p)
    if p.kind == "flag" then
        if s.map == "ws" then return flags[p.owner] or flags.N end
        return central[p.carrier] or central.N
    end
    if p.burnt then return burnt end
    local icons = s.map == "av" and (p.kind == "grave" and graves or towers) or bases[s.map][p.id]
    if p.attack then return icons.assault[p.attack] end
    return p.known ~= false and icons[p.owner] or icons.N
end

local function CloseHint(frame)
    if not frame or View.hover ~= frame then return end
    View.hover = nil
    local tip = _G.GameTooltip
    if tip and tip:IsOwned(frame) then tip:Hide() end
    if frame.highlight then frame.highlight:Hide() end
end
local function Outline(f)
    Visible(f.outline, f.interactive and (f.over or f.selected or View.drag == f) or false)
end
local function SelectGroup(f, button)
    local cb = View.callbacks
    if button ~= "LeftButton" or not f.interactive or not cb then return end
    if cb.select then cb.select(f.key) end
end
local function StartDrag(f)
    if not f.interactive or not View.callbacks or not View.callbacks.move or View.drag then return end
    CloseHint(View.hover)
    View.drag = f
    f:StartMoving()
    Outline(f)
end
local function StopDrag(f, cancel)
    if View.drag ~= f then return end
    View.drag = nil
    f:StopMovingOrSizing()
    if f.SetUserPlaced then f:SetUserPlaced(false) end
    -- StartMoving 会脱离相对框体。拖动后即使仍复用同一外框也要重新挂接。
    f.x, f.outer, f.point, f.shift = nil, nil, nil, nil
    Outline(f)
    if cancel or not f.interactive or not View.callbacks or not View.callbacks.move then return end
    local ui = _G.UIParent
    local cx, cy = f:GetCenter()
    if not cx then return end
    local scale = f:GetEffectiveScale() / ui:GetEffectiveScale()
    local sx, sy = ui:GetCenter()
    local x = cx * scale - sx
    local y = f.key == "info" and (f:GetTop() * scale - ui:GetTop())
        or ((cy - f.queueHeight / 2) * scale - sy)
    if not (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) then
        if math.abs(x) < 8 then x = 0 end
        if f.key == "timers" and math.abs(y) < 8 then y = 0 end
    end
    View.callbacks.move(f.key, floor(x + .5), floor(y + .5))
end
local function OnDragStop(f)
    -- OnDragStop 可能附带按键名，不能把它当作取消标记。
    StopDrag(f, false)
end
local function StopTimerArt(row)
    local slot = row.barArt
    if not slot then return end
    HUD.TimerBarArt.Stop(slot)
    slot.ready, slot.timelineCfg = nil, nil
end
-- 战歌的两个目标位固定为联盟旗和部落旗。单独保留原生彩色旗面，切图时复用原有据点纹理。
local function NodeSymbol(icon, s, p, dim)
    local art = Art(s, p)
    if s.map == "ws" and art.kit then
        if not icon.flagFace then
            local parent = icon:GetParent()
            local face = parent:CreateTexture(nil, "ARTWORK")
            face:SetAtlas(art.kit .. "-dynamicicon", false)
            face:SetPoint("CENTER", parent, "CENTER")
            icon.flagFace = face
            SizeFlag(icon)
        end
        Visible(icon, false)
        if icon.right then Visible(icon.right, false) end
        Visible(icon.flagFace, true)
        DimSymbol(icon.flagFace, dim)
        return
    end
    if icon.flagFace and icon.flagFace:IsShown() then
        icon.flagFace:Hide()
        icon:Show()
        if icon.hd and icon.art and icon.art.split then icon.right:Show() end
    end
    Symbol(icon, art, dim)
end
-- 只有光边做原生往返动画，底图和文字保持常亮。
local function FlashFlag(node, active)
    if not node or node.flashing == active then return end
    local icon = node.icon
    if not active then
        if node.flashing then
            node.flagFlash:Stop()
            icon.flagGlow:Hide()
        end
        node.flashing = false
        return
    end
    if not node.flagFlash then
        local glow = node:CreateTexture(nil, "OVERLAY")
        glow:SetAtlas(flags[node.objective.owner].kit .. "-flash", false)
        glow:SetBlendMode("ADD")
        glow:SetAllPoints(icon.flagFace)
        icon.flagGlow = glow
        local group = glow:CreateAnimationGroup()
        group:SetLooping("BOUNCE")
        local fade = group:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        fade:SetDuration(.5)
        fade:SetSmoothing("NONE")
        node.flagFlash = group
    end
    node.flashing = true
    icon.flagGlow:Show()
    node.flagFlash:Play()
end
local function OnGroupHide(f)
    if f.key == "timers" then
        for i = 1, #View.rows do StopTimerArt(View.rows[i]) end
    end
    if f.key == "info" then
        CloseHint(View.hover)
        FlashFlag(View.nodes[1], false)
        FlashFlag(View.nodes[2], false)
    end
    f.over = false
    StopDrag(f, true)
end
local function Group(key)
    local f = GUI:CreateFrame(_G.UIParent, { hidden = true, mouse = false, clamped = true,
        movable = true, drag = "LeftButton", onDragStart = StartDrag, onDragStop = OnDragStop })
    f.key = key
    f.outline = Border(f, 4, .37, .77, 1)
    local caption = Label(f.outline, 13, "LEFT", { .5, .87, 1 })
    caption:SetPoint("BOTTOMLEFT", f.outline, "TOPLEFT", 1, 2)
    Write(caption, T(key))
    f:SetScript("OnMouseDown", SelectGroup)
    f:SetScript("OnEnter", function() f.over = true; Outline(f) end)
    f:SetScript("OnLeave", function() f.over = false; Outline(f) end)
    f:SetScript("OnHide", OnGroupHide)
    return f
end
local function Place(f, cfg, w, h, y, queueHeight)
    local edit = View.callbacks ~= nil
    if f.interactive ~= edit then
        if not edit then StopDrag(f, true) end
        f.interactive, f.over = edit, false
        f:SetFrameStrata(edit and "FULLSCREEN_DIALOG" or "HIGH")
        f:SetFrameLevel(edit and 286 or 18)
        f:EnableMouse(edit)
    end
    f.selected = edit and View.callbacks.selected == f.key
    Outline(f)
    if View.drag == f then return end
    local scale, x = cfg.scale or 1, cfg.x or 0
    -- 候场位从时间轴上方展开，增减时保持轴心和拖动回写的坐标不变。
    f.queueHeight = queueHeight or 0
    y = y + f.queueHeight * scale / 2
    local alpha = (cfg.alpha or 1) * (cfg.enabled == false and .6 or 1)
    if f.opacity ~= alpha then f.opacity = alpha; f:SetAlpha(alpha) end
    if f.w ~= w or f.h ~= h then f.w, f.h = w, h; f:SetSize(w, h) end
    if f.zoom ~= scale then f.zoom = scale; f:SetScale(scale) end
    local bridge = HUD.LayoutBridge
    local outer, point
    if not View.movingLayout and bridge and bridge.battlegroundRuntime then
        outer, point = bridge:GetBattlegroundAnchor(f.key, cfg, f, y)
    end
    if outer then
        local shift = f.queueHeight / 2
        if f.outer ~= outer or f.point ~= point or f.shift ~= shift then
            f.x, f.outer, f.point, f.shift = nil, outer, point, shift
            f:ClearAllPoints()
            f:SetPoint(point, outer, point, 0, shift)
        end
    elseif f.x ~= x or f.y ~= y or f.positionScale ~= scale then
        f.outer, f.point, f.shift = nil, nil, nil
        f.x, f.y, f.positionScale = x, y, scale
        local anchor = f.key == "info" and "TOP" or "CENTER"
        f:ClearAllPoints()
        f:SetPoint(anchor, _G.UIParent, anchor, x / scale, y / scale)
    end
end
local function Enabled(cfg, key)
    return cfg and (cfg.enabled ~= false or View.movingLayout or View.callbacks and View.callbacks.selected == key)
        and (cfg.alpha or 1) > 0
end
local function Dismiss(frame)
    -- YMove 退出时可能先隐藏了样例，仍须清掉节点和计时队列对旧状态的引用。
    if frame and (frame:IsShown() or frame.infoState or frame.key == "timers" and View.upcoming[1]) then
        OnGroupHide(frame)
        Visible(frame, false)
        if frame.outer then
            frame:ClearAllPoints()
            frame.outer, frame.point, frame.shift = nil, nil, nil
        end
        if frame.key == "info" then
            frame.infoState = nil
            for i = 1, #View.nodes do View.nodes[i].objective = nil end
            View.winner, View.seconds, View.reason = nil, nil, nil
        else
            for i = 1, #View.rows do View.rows[i].state = nil end
            for i = 1, #View.upcoming do View.upcoming[i] = nil end
        end
    end
end

local function Count(s, team, kind)
    local count = 0
    for i = 1, #s.points do
        local p = s.points[i]
        if p.kind == kind and not p.burnt and (kind == "tower" or not p.attack) then
            -- 固定阵营只代表塔的归属，尚未观测时不能计作存活。
            local owner = p.original or p.owner
            if p.known == false and (owner == team or owner == "N") then return nil end
            if p.owner == team then count = count + 1 end
        end
    end
    return count
end
local function FlagState(s, p)
    if p.unknown or p.known == false then return "unknown" end
    if p.dropped then return "dropped" end
    if p.carrier then return "taken" end
    if p.ends or s.resetAt then return "reset" end
    return s.map == "ws" and "home" or "available"
end
local function Remaining(s, p)
    if not p.ends or p.ends <= s.now then return "?" end
    local n = ceil(p.ends - s.now)
    return n >= 60 and Clock(n) or tostring(n)
end
local function PointStatus(s, p)
    if p.kind == "flag" then
        if p.carrier then return format(T("carrier"), Team(p.carrier)) end
        return T(FlagState(s, p))
    end
    if p.burnt then return T("burnt") end
    if p.attack then
        local time = p.ends and p.ends > s.now and Clock(p.ends - s.now) or T("unknownTime")
        return format(T("assault"), Team(p.attack), time)
    end
    if p.known == false then return T("unknown") end
    return p.owner == "N" and Team("N") or format(T("controlled"), Team(p.owner))
end

local function Summary(s, team)
    if s.map == "av" then
        return format(T("standing"), Count(s, team, "tower") or "?", Count(s, team, "grave") or "?")
    elseif s.map == "ws" then
        local p = s.points[team == "A" and 1 or 2]
        return p and PointStatus(s, p) or T("unknown")
    end
    local bases = Count(s, team, "base")
    return bases and format(T("bases"), bases) or T("unknown")
end
local function HintText(f, s)
    if s.phase == "result" then
        return HUD:T("bg.model.scene.end"), Team("A") .. "   " .. s.scoreA, Team("H") .. "   " .. s.scoreH
    end
    local p = f.objective
    if p then
        local note
        if p.unknown or p.known == false then note = T("waiting")
        elseif p.attack then note = format(T("original"), p.ownerUnknown and T("unknown") or Team(p.owner))
        elseif p.carrier and s.map == "ds" then
            note = format(T("delivery"), HUD.BattlegroundModel:FlagValue(s, p.id))
        elseif p.ends and p.ends > s.now then note = Clock(p.ends - s.now) end
        return p.name, PointStatus(s, p), nil, note
    end
    local title, note
    if s.map == "ws" then
        title, note = T("wsGoal"), T("homeRule")
    elseif s.map == "av" then
        title, note = T("avGoal"), T("graveRule")
    else
        title = format(T("target"), s.max)
        if View.reason then note = HUD:T(View.reason)
        elseif View.winner and View.seconds then
            note = format(T("expected"), Team(View.winner), Clock(View.seconds))
        end
    end
    return title, Team("A") .. "   " .. Summary(s, "A"), Team("H") .. "   " .. Summary(s, "H"), note
end
local function ShowHint(f)
    local tip, s = _G.GameTooltip, View.state
    if not s or View.drag then return end
    local fresh = f ~= View.hover
    if fresh then
        CloseHint(View.hover)
        View.hover = f
        if f.highlight then f.highlight:Show() end
    end
    if not tip then return end
    if fresh then
        tip:SetOwner(f, "ANCHOR_BOTTOM")
    elseif not tip:IsOwned(f) then return end
    local title, line, other, note = HintText(f, s)
    if not fresh and f.title == title and f.line == line and f.other == other and f.note == note then return end
    f.title, f.line, f.other, f.note = title, line, other, note
    tip:ClearLines()
    tip:AddLine(title, 1, .84, .40)
    if other then
        tip:AddLine(line, .63, .86, 1)
        tip:AddLine(other, 1, .59, .53)
    else
        tip:AddLine(line, 1, 1, 1)
    end
    if note then tip:AddLine(note, .74, .8, .88, true) end
    tip:Show()
end
local function HintArea(parent, w, h)
    local f = Box(parent, w, h)
    f:SetScript("OnEnter", ShowHint)
    f:SetScript("OnLeave", CloseHint)
    f:SetScript("OnHide", CloseHint)
    f:SetMouseMotionEnabled(true)
    f:SetPropagateMouseMotion(false)
    f:SetMouseClickEnabled(false)
    return f
end

local function BarArt(parent, key, layer)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetAtlas("objectivewidget-bar-" .. key, false)
    return tex
end
local function ScoreTrack(parent, team, font)
    local left = team == "A"
    local edge = left and "LEFT" or "RIGHT"
    local bar = Box(parent)
    bar.background = BarArt(bar, "background", "BACKGROUND")
    bar.background:SetPoint("CENTER")
    bar.fill = BarArt(bar, left and "fill-left" or "fill-right", "BORDER")
    bar.fill:SetPoint(edge, bar, edge, left and 1 or -1, 0)
    bar.left = BarArt(bar, "border-left", "ARTWORK")
    bar.left:SetPoint("CENTER", bar, "LEFT", 1, 0)
    bar.middle = BarArt(bar, "border-middle", "ARTWORK")
    bar.middle:SetPoint("CENTER")
    bar.right = BarArt(bar, "border-right", "ARTWORK")
    bar.right:SetPoint("CENTER", bar, "RIGHT", -1, 0)
    bar.score = Label(bar, font)
    bar.score:SetPoint("CENTER")
    local badge = bar:CreateTexture(nil, "OVERLAY")
    badge:SetAtlas(crest[team], false)
    badge:SetSize(26, 31)
    badge:SetPoint("CENTER", bar, edge, left and -13 or 13, 0)
    -- 缩小后的徽章用同一图块轻微提亮，保留透明边缘和深色描边。
    local light = bar:CreateTexture(nil, "OVERLAY", nil, 1)
    light:SetAtlas(crest[team], false)
    light:SetAllPoints(badge)
    light:SetBlendMode("ADD")
    light:SetAlpha(.24)
    return bar
end
local function SizeTrack(bar, width, height, offset, font)
    -- 三段边框的端帽保持比例，只拉伸中间段。两侧填充继续从各自阵营端起算。
    local rim = height + 8
    local cap = rim / 3
    bar:SetSize(width, height)
    bar:ClearAllPoints()
    bar:SetPoint("CENTER", bar:GetParent(), "CENTER", offset, 0)
    bar.background:SetSize(width - 2, height)
    bar.fill:SetHeight(height)
    bar.left:SetSize(cap, rim)
    bar.middle:SetSize(width - 2 - cap, rim)
    bar.right:SetSize(cap, rim)
    Font(bar.score, font)
end
local function SetScore(bar, n, limit, width)
    if bar.value == n and bar.limit == limit and bar.trackWidth == width then return end
    bar.value, bar.limit, bar.trackWidth = n, limit, width
    Write(bar.score, n and tostring(n) or "—")
    Visible(bar.fill, n ~= nil and n > 0)
    if n and n > 0 then bar.fill:SetWidth((width - 2) * min(1, n / limit)) end
end
local function InfoGroup(cfg)
    local f = Group("info")
    f.stats = HintArea(f)
    f.stats:SetPoint("TOP")
    f.alliance = ScoreTrack(f.stats, "A", cfg.font)
    f.horde = ScoreTrack(f.stats, "H", cfg.font)
    f.outcome = Label(f.stats, cfg.font)
    f.outcome:SetPoint("CENTER")
    return f
end
local function Outcome(f, s, layout, known)
    View.winner, View.seconds, View.reason = nil, nil, nil
    local text, color = nil, WHITE
    if s.phase == "result" then
        text = HUD:T("bg.model.scene.end")
    elseif s.map == "ws" or s.map == "av" then
        text = T(s.map)
    elseif layout.forecast == false then
        text = s.elapsed and Clock(s.elapsed) or format(T("goal"), s.max)
    else
        if known then
            View.winner, View.seconds, View.reason = HUD.BattlegroundModel:Predict(s)
        end
        if View.winner and View.seconds and (s.team == "A" or s.team == "H") then
            local win = View.winner == s.team
            text = format(T(win and "win" or "loss"), Clock(View.seconds))
            color = win and WIN or LOSS
        else
            text = T("undecided")
        end
    end
    Write(f.outcome, text)
    Ink(f.outcome, color)
end

local function Node(f, i, cfg)
    local node = HintArea(f, cfg.size, cfg.size)
    node.icon = ObjectiveIcon(node, cfg.size)
    node.highlight = Border(node, 0, 1, .82, .29)
    node.tag = Label(node, cfg.count, "CENTER", GOLD)
    node.tag:SetPoint("TOP", node, "BOTTOM", 0, -2)
    View.nodes[i] = node
    return node
end
local function UpdateNodes(f, s, show, cfg, top, pitch)
    local map = s.map
    local order = objectiveOrder[map]
    local n = show and #order or 0
    f.nextTag = math.huge
    local y = -top - 4 - cfg.size / 2
    for i = 1, max(n, #View.nodes) do
        local p = i <= n and s.points[order[i]]
        local node = View.nodes[i] or Node(f, i, cfg)
        if p then
            local x = (i - (n + 1) / 2) * pitch
            if node.x ~= x or node.y ~= y then
                node.x, node.y = x, y
                node:ClearAllPoints()
                node:SetPoint("CENTER", f, "TOP", x, y)
            end
            if node.pitch ~= pitch then node.pitch = pitch; node.tag:SetWidth(pitch - 2) end
            ResizeSymbol(node.icon, cfg.size)
            Font(node.tag, cfg.count)
            node.objective = p
            if p.ends and p.ends > s.now then
                f.nextTag = min(f.nextTag, p.ends - ceil(p.ends - s.now) + 1)
            end
            local tag = ""
            local dim = p.burnt or (p.known == false and not p.attack) or (p.attack or p.carrier or p.owner) == "N"
            if p.kind == "flag" then
                local status = FlagState(s, p)
                if status == "unknown" then tag = "?"
                elseif map == "ws" then tag = T(status)
                elseif p.carrier then tag = "+" .. HUD.BattlegroundModel:FlagValue(s, p.id)
                elseif status ~= "available" then tag = T(status) end
                dim = dim or status == "reset" or status == "unknown"
            elseif p.attack then tag = Remaining(s, p)
            elseif p.known == false then tag = "?" end
            NodeSymbol(node.icon, s, p, dim)
            Write(node.tag, tag)
            Visible(node, true)
        else
            CloseHint(node)
            node.objective = nil
            Visible(node, false)
        end
    end
end
local function ObjectivesReady(s)
    if s.objectivesReady ~= nil then return s.objectivesReady end
    return HUD.BattlegroundModel:CanDisplayObjectives(s)
end
local function RenderInfo(s, layout)
    local cfg, av = layout.info, s.map == "av"
    -- 常规预览跟随计分栏开关。奥山的塔楼统计独立，位置编辑仍可定位关闭的组件。
    if not HUD.BattlegroundModel:InfoPhase(s) or not Enabled(cfg, "info")
        or (not av and not View.movingLayout and (layout.replace ~= true or View.design and layout.points == false)) then
        Dismiss(View.info)
        return false
    end
    local f = View.info or InfoGroup(cfg)
    View.info = f
    local known = s.ready == true
    local changed = f.infoState ~= s or f.infoRev ~= s.rev or f.side ~= s.team or f.known ~= known
    local width, height, top, bar, center, pitch = Settings:MeasureInfo(layout, #objectiveOrder[s.map])
    local refreshNodes = changed or f.points ~= layout.points or s.now >= f.nextTag
        or f.statsHeight ~= top or f.pitch ~= pitch or f.iconSize ~= cfg.size or f.tagFont ~= cfg.count
    local second = layout.forecast == false and s.elapsed and ceil(s.elapsed) or floor(s.now)
    local a, h, limit
    if av then
        if changed then
            f.towersA, f.towersH = Count(s, "A", "tower"), Count(s, "H", "tower")
        end
        a, h, limit = f.towersA, f.towersH, 4
    else
        limit = s.max
        if known then a, h = s.scoreA, s.scoreH end
    end
    local scores = known and a ~= nil and h ~= nil and limit and limit > 0
    local result = s.phase == "result"
    local complete = scores and not View.design and not av and layout.points ~= false and (result or ObjectivesReady(s))
    local native = HUD.BattlegroundNative
    -- 四图共用方案上沿和两行尺寸。奥山只换成塔楼统计，不单独下移整组及跟随计时。
    Place(f, cfg, width, height, cfg.y or Settings.defaultInfoY)
    -- 计时条按十分之一秒推进。布局、选择和悬停独立于比分、预测和目标图标。
    if f.statsHeight ~= top or f.statsWidth ~= width then
        f.statsWidth = width
        f.stats:SetSize(width, top)
    end
    if f.scoreWidth ~= cfg.width or f.barHeight ~= bar or f.scoreFont ~= cfg.font then
        f.scoreWidth, f.barHeight, f.scoreFont = cfg.width, bar, cfg.font
        local offset = (cfg.width + center) / 2
        SizeTrack(f.alliance, cfg.width, bar, -offset, cfg.font)
        SizeTrack(f.horde, cfg.width, bar, offset, cfg.font)
        Font(f.outcome, cfg.font)
        f.outcome:SetWidth(center - ceil((bar + 8) / 3) - 2)
    end
    SetScore(f.alliance, a, limit, cfg.width)
    SetScore(f.horde, h, limit, cfg.width)
    if changed or f.forecast ~= layout.forecast or f.second ~= second then
        Outcome(f, s, layout, scores)
    end
    if refreshNodes then
        f.statsHeight, f.pitch, f.iconSize, f.tagFont = top, pitch, cfg.size, cfg.count
        UpdateNodes(f, s, not result and layout.points ~= false, cfg, top, pitch)
    end
    f.infoState, f.infoRev, f.side, f.known = s, s.rev, s.team, known
    f.points, f.forecast, f.second = layout.points, layout.forecast, second
    -- 战歌准备时仍核对并接管原生比分，开战才显示整组。开门倒计时独立绘制。
    local show = (s.phase == "battle" or result) and (View.design or av or (complete and native and native:IsReplaced()))
    Visible(f, show == true)
    local flash = show and not result and s.map == "ws" and layout.points ~= false and not View.movingLayout
        and not (View.callbacks and View.callbacks.paused)
    for i = 1, 2 do
        FlashFlag(View.nodes[i], flash and FlagState(s, s.points[i]) == "taken" or false)
    end
    if show and View.hover then ShowHint(View.hover) end
    return complete == true
end

-- 计时条最多四条。时间轴只排最近三十秒内的四项，另留两个候场位。
local AXIS_SECONDS, AXIS_LENGTH = 30, Settings.axisLength
local QUEUE_PAD = 16
local function TimerGroup()
    local f = Group("timers")
    f.line = Solid(f, "BACKGROUND", .76, .85, .95, .75)
    f.tip = Solid(f, "BORDER", .98, .91, .75)
    f.tip:SetSize(7, 7)
    f.tip:SetPoint("CENTER", f.line, "BOTTOM")
    f.tip:SetRotation(math.pi / 4)
    f.breakLine = Solid(f, "BACKGROUND", .73, .8, .87, .55)
    f.extra = Label(f, 13, "RIGHT")
    f.empty = Label(f, 14)
    f.empty:SetPoint("CENTER")
    Write(f.empty, T("empty"))
    return f
end
local function TimerRow(parent, i, cfg)
    local row = Box(parent)
    row.track = Box(row)
    if i <= 4 then
        row.back = Solid(row.track, "BACKGROUND", .05, .09, .12, .94)
        row.back:SetAllPoints()
        GUI:CreateBorder(row.track, .03, .05, .08, 1)
        row.hasBorder = true
        row.fillHost = Box(row.track)
        row.fillHost:SetAllPoints()
        row.progress = row.fillHost:CreateTexture(nil, "ARTWORK")
        row.edge = Solid(row.fillHost, "OVERLAY", 1, 1, 1, .38)
        row.edge:SetPoint("RIGHT", row.progress, "RIGHT")
        if GUI.AddCornerLayer then GUI:AddCornerLayer(row.fillHost, row.edge) end
    end
    row.shade = Solid(row, "BACKGROUND", .04, .06, .09, .63)
    row.shade:SetPoint("RIGHT")
    -- 标题和数字放在同一前景层，长地名不能侵入倒计时列。
    local front = Box(row)
    front:SetAllPoints()
    if row.fillHost then front:SetFrameLevel(row.fillHost:GetFrameLevel() + 1) end
    row.badge = Box(front)
    row.icon = ObjectiveIcon(row.badge)
    row.name = Label(front, cfg.font, "LEFT")
    row.clock = Label(front, cfg.digits, "RIGHT")
    row.clock:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    View.rows[i] = row
    return row
end
-- 同组进度条共用材质和颜色。计时推进只更新宽度，不重复查询媒体库或解析颜色。
local function TimerPaint(f, cfg)
    local scale = f:GetEffectiveScale()
    if scale ~= f.paintScale then
        f.paintScale = scale
        f.pixel = GUI:GetPixelSize(f, 1, 1)
    end
    local key = cfg.fillTexture or "solid"
    if f.textureKey ~= key then
        f.textureKey = key
        if GUI.CompileStatusBarStyle then
            f.material = GUI:CompileStatusBarStyle(cfg, f.material)
        end
    end
    if f.colorKey ~= cfg.color or f.endKey ~= cfg.endColor or f.gradientEnabled ~= cfg.gradient or not f.red then
        f.colorKey, f.endKey, f.gradientEnabled = cfg.color, cfg.endColor, cfg.gradient
        f.red, f.green, f.blue = Settings:TimerColor(cfg.color)
        f.gradient = cfg.gradient and _G.CreateColor ~= nil
        if f.gradient then
            local r, g, b = Settings:TimerColor(cfg.endColor)
            f.firstColor = _G.CreateColor(f.red, f.green, f.blue, 1)
            f.lastColor = _G.CreateColor(r, g, b, 1)
        end
        f.inkRevision = (f.inkRevision or 0) + 1
    end
end
-- 两层亮面采样同一材质的上下两段，保留半行材质的透明区域。
local highlights
local function ApplyMaterial(texture, mat, top, bottom)
    if mat and texture:SetTexture(mat.texture) ~= false then
        local h = mat.textureV1 - mat.textureV0
        texture:SetTexCoord(mat.textureU0, mat.textureU1, mat.textureV0 + top * h, mat.textureV0 + bottom * h)
    else
        texture:SetColorTexture(1, 1, 1, 1)
        texture:SetTexCoord(0, 1, 0, 1)
    end
end
local function Sheen(row, enabled, mat, changed, resized)
    if enabled and not row.light and row.progress.SetGradient and _G.CreateColor then
        if not highlights then
            highlights = {
                _G.CreateColor(1, .98, .8, 0), _G.CreateColor(1, .98, .8, .12),
                _G.CreateColor(.57, .25, .20, .23), _G.CreateColor(.57, .25, .20, 0),
            }
        end
        local host = row.fillHost
        row.light = host:CreateTexture(nil, "ARTWORK", nil, 1)
        row.light:SetPoint("TOPLEFT", row.progress, "TOPLEFT")
        row.light:SetPoint("TOPRIGHT", row.progress, "TOPRIGHT")
        row.shadow = host:CreateTexture(nil, "ARTWORK", nil, 1)
        row.shadow:SetPoint("BOTTOMLEFT", row.progress, "BOTTOMLEFT")
        row.shadow:SetPoint("BOTTOMRIGHT", row.progress, "BOTTOMRIGHT")
        if GUI.AddCornerLayer then
            GUI:AddCornerLayer(host, row.light)
            GUI:AddCornerLayer(host, row.shadow)
        end
        changed, resized = true, true
    end
    if not row.light then return end
    if changed then
        ApplyMaterial(row.light, mat, 0, .54)
        ApplyMaterial(row.shadow, mat, .54, 1)
        row.light:SetGradient("VERTICAL", highlights[1], highlights[2])
        row.shadow:SetGradient("VERTICAL", highlights[3], highlights[4])
    end
    if resized then
        row.light:SetHeight(row.paintHeight * .54)
        row.shadow:SetHeight(row.paintHeight * .46)
    end
    Visible(row.light, enabled)
    Visible(row.shadow, enabled)
end

-- 底槽与移动填充各有一个遮罩，文字、图标及选择框不参与裁切。
local function RoundLayer(host, texture, radius, border)
    if (host.timerRadius == radius and host.timerBorder == border) or not GUI.InitTextureCorners then return end
    local sameBorder = host.timerBorder == border
    host.timerRadius, host.timerBorder = radius, border
    if host.SetCornerRadius and sameBorder then
        host:SetCornerRadius(radius)
    elseif radius > 0 or host.SetCornerRadius then
        GUI:InitTextureCorners(host, texture, { radius = radius, border = border, ignoreTheme = true }, "capsule")
    end
end

local function StyleBar(row, cfg, bar)
    local f = View.timers
    local border = cfg.border ~= false
    local height = max(1, floor(bar * (cfg.fillHeight or 100) / 100 + .5))
    local resized = row.stripHeight ~= height or row.trackWidth ~= cfg.width or row.pixel ~= f.pixel
        or row.barHeight ~= bar or row.hasBorder ~= border
    if resized then
        -- 固定整行外框，里面按 GUI2 的物理像素留边，缩放时不改变 YMove 尺寸或行距。
        local inset = border and f.pixel or 0
        local width = cfg.width + (border and 2 or 0)
        local outerHeight = border and max(height + 2, 3 * inset) or height
        row.trackWidth, row.barHeight, row.stripHeight = cfg.width, bar, height
        row.paintWidth, row.paintHeight = width - 2 * inset, outerHeight - 2 * inset
        row.track:SetSize(width, outerHeight)
        row.track:ClearAllPoints()
        row.track:SetPoint("RIGHT", row, "RIGHT", border and 0 or -1, (height - bar) / 2)
        row.progress:SetHeight(row.paintHeight)
        row.progress:ClearAllPoints()
        row.progress:SetPoint("LEFT", row.fillHost, "LEFT", inset, 0)
        row.edge:SetSize(f.pixel, row.paintHeight)
        if row.hasBorder ~= border then
            GUI:SetBorderShown(row.track, border)
            row.hasBorder = border
        end
        if row.pixel and row.pixel ~= f.pixel and row.track.UpdatePixelScale then row.track:UpdatePixelScale() end
        row.pixel = f.pixel
        row.track.timerRadius, row.fillHost.timerRadius = nil, nil
    end
    Visible(row.back, cfg.track ~= false)
    RoundLayer(row.track, row.back, cfg.radius or 0, border)
    local changed = row.textureKey ~= f.textureKey
    if changed then
        row.textureKey = f.textureKey
        ApplyMaterial(row.progress, f.material, 0, 1)
    end
    if changed or row.inkRevision ~= f.inkRevision then
        local fill = row.progress
        if f.gradient and fill.SetGradient then
            fill:SetVertexColor(1, 1, 1, 1)
            fill:SetGradient("HORIZONTAL", f.firstColor, f.lastColor)
        else
            fill:SetVertexColor(f.red, f.green, f.blue, 1)
        end
        row.inkRevision = f.inkRevision
    end
    if resized or changed or row.sheen ~= cfg.sheen then
        row.sheen = cfg.sheen
        Sheen(row, cfg.sheen == true, f.material, changed, resized)
    end
end

-- 副本和战场共用条身与警示画法。战场只按公开的剩余时间更新宽度。
local function StyleTimerArt(row, cfg, bar)
    local slot = row.barArt
    if not slot then
        local host = Box(row)
        host:SetPoint("RIGHT", row, "RIGHT")
        slot = { frame = row, icon = row.badge, bar = host, rangeHost = host, styled = true,
            background = Solid(host, "BACKGROUND", 0, 0, 0) }
        slot.background:SetAllPoints(host)
        row.barArt = slot
    end
    Visible(slot.bar, true)
    local palette = HUD:RaidBarPalette(cfg)
    slot.timelineCfg = cfg
    -- 收起面板和进入位置编辑时倒计时暂停，保留警示颜色，停止循环呼吸。
    local paused = View.movingLayout or (View.callbacks and View.callbacks.paused) or false
    if slot.noGlow ~= paused then slot.noGlow, slot.ready = paused, nil end
    if slot.rowHeight ~= bar or slot.barWidth ~= cfg.width then
        slot.bar:SetSize(cfg.width, bar)
        slot.barWidth, slot.rowHeight, slot.iconSize = cfg.width, bar, bar
        slot.dirty = true
    end
    if slot.dirty or slot.style ~= cfg.barStyle or slot.radius ~= cfg.barRadius or slot.iconGap ~= cfg.iconGap
        or slot.finish ~= cfg.barFinish or slot.shine ~= palette.shine or slot.bg ~= palette.bg
        or slot.strip ~= cfg.stripHeight then
        slot.style, slot.radius, slot.iconGap = cfg.barStyle, cfg.barRadius, cfg.iconGap
        slot.finish, slot.shine, slot.bg = cfg.barFinish, palette.shine, palette.bg
        slot.strip, slot.dirty = cfg.stripHeight, nil
        HUD.TimerBarArt.Apply(slot, slot, cfg)
        local art = slot.art
        if not slot.anchored then
            art.fill:SetPoint("TOPLEFT", art.track, "TOPLEFT")
            art.fill:SetPoint("BOTTOMLEFT", art.track, "BOTTOMLEFT")
            slot.anchored = true
        end
        slot.fillWidth, slot.ready, slot.tipWidth = nil, nil, nil
    end
    if slot.alertColor ~= cfg.alertColor or slot.alertPeriod ~= cfg.alertPeriod or slot.alertMode ~= cfg.alertMode then
        slot.alertColor, slot.alertPeriod, slot.alertMode = cfg.alertColor, cfg.alertPeriod, cfg.alertMode
        slot.ready = nil
    end
    return slot.art.lift
end

local function PaintTimerArt(slot, fraction, ready)
    local art, paint = slot.art, HUD.TimerBarArt
    local width = (slot.barWidth - 2) * fraction
    if slot.fillWidth ~= width then
        slot.fillWidth = width
        local shown = width > 0
        local split = slot.style == "split"
        Visible(art.fill, shown)
        Visible(art.gloss, shown)
        Visible(art.grain, shown and slot.shine > 0 and art.material == true)
        Visible(art.tip, shown and slot.shine > 0)
        Visible(art.edge, shown and split)
        Visible(art.core, shown and split and slot.finish ~= "ribbon")
        if shown then
            art.fill:SetWidth(width)
            local radius = min(art.track.radius or 0, width * .5)
            paint.Clip(slot.rangeHost, art.fill, radius, art.track.bits or 15,
                art.fill, art.grain, art.gloss, art.tip)
            local tip = min(width, art.fill.radius and (split and 12 or 19) or 1)
            if slot.tipWidth ~= tip then art.tip:SetWidth(tip); slot.tipWidth = tip end
        end
    end
    paint.Paint(slot, ready)
    if slot.ready ~= ready then
        slot.ready = ready
        if ready then
            if not slot.warning then paint.PrepareWarning(slot) end
            paint.WarningStyle(slot, slot, slot.timelineCfg)
            paint.Warn(slot)
        else
            paint.Stop(slot)
        end
    end
end

local function RowStyle(row, cfg, axis, waiting, width, height, size, bar)
    if row.waiting ~= waiting then
        row.waiting = waiting
        row:SetAlpha(waiting and .9 or 1)
    end
    local styled = not axis and (cfg.barStyle == "full" or cfg.barStyle == "split")
    if row.axis ~= axis or row.styled ~= styled then
        row.axis, row.styled = axis, styled
        Visible(row.track, not axis and not styled)
        Visible(row.shade, axis)
        if not styled and row.barArt then
            StopTimerArt(row)
            Visible(row.barArt.bar, false)
        end
    end
    if row.w ~= width or row.h ~= height then
        row.w, row.h = width, height
        row:SetSize(width, height)
    end
    if row.icon.symbolSize ~= size then ResizeSymbol(row.icon, size) end
    local x, y = axis and 0 or cfg.iconX or 0, axis and 0 or cfg.iconY or 0
    local gap = axis and 4 or cfg.iconGap or 4
    -- 图标右移时尽量为地名留出四个紧凑汉字，计时列优先，不改写用户偏移。
    if x > gap then x = min(x, gap + max(0, cfg.width - 12 - 46 - cfg.digits * 3)) end
    local lift = styled and StyleTimerArt(row, cfg, bar) or 0
    if styled then
        local slot, offset = row.barArt, x ~= 0 or y ~= 0
        if slot.offsetIcon ~= offset then slot.offsetIcon, slot.ready = offset, nil end
    end
    if row.iconX ~= x or row.iconY ~= y or row.labelSize ~= size or row.iconGap ~= gap or row.lift ~= lift then
        row.iconX, row.iconY, row.labelSize, row.iconGap, row.lift = x, y, size, gap, lift
        row.badge:ClearAllPoints()
        row.badge:SetPoint("LEFT", row, "LEFT", x, y)
        row.labelInset = max(x, gap) - 4
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row, "LEFT", size + 10 + row.labelInset, lift)
        row.clock:ClearAllPoints()
        row.clock:SetPoint("RIGHT", row, "RIGHT", -6, lift)
    end
    if axis then
        local shade = width - size - 7
        if row.shadeWidth ~= shade then
            row.shadeWidth = shade
            row.shade:SetSize(shade, 24)
        end
    elseif not styled then
        StyleBar(row, cfg, bar)
    end
end
local function TextWidth(label, value)
    if not label.GetUnboundedStringWidthForText then return 0 end
    local width = label:GetUnboundedStringWidthForText(value)
    if Secret and Secret(width) then return 0 end
    return width or 0
end
local function TimerColumns(row, cfg, long)
    -- 时间轴候场的长时钟沿用紧凑字号。为最长分钟数留独立列，秒数跳动不触发测量。
    local digits = long and max(11, cfg.digits - 3) or cfg.digits
    if row.clock.battleSize ~= digits or not row.clockWidth then
        Font(row.clock, digits)
        row.clockWidth = max(ceil(digits * 2.9), ceil(TextWidth(row.clock, "88:88")) + 5)
    end
    local width = max(1, row.w - row.icon.symbolSize - 16 - row.clockWidth - row.labelInset)
    local label = row.name
    if row.nameWidth == width and row.nameFont == cfg.font and row.title == row.fullTitle and row.titleAxis == row.axis then return end
    if row.nameWidth ~= width then label:SetWidth(width) end
    row.nameWidth, row.nameFont, row.title, row.titleAxis = width, cfg.font, row.fullTitle, row.axis
    -- 只在绑定或列宽变化时量标题，按当前字形换算，避免反复恢复字号再缩小。
    local text = row.title
    local measured = TextWidth(label, text)
    if not row.axis and row.objectiveName and measured * 10 > (width - 2) * label.battleSize then
        -- 最小字号仍放不下时，把阵营色移到地名上，优先保留据点信息。
        text = "|cff" .. row.objectiveColor .. row.objectiveName .. "|r"
        measured = TextWidth(label, text)
    end
    Write(label, text)
    local font = cfg.font
    if measured > 0 then font = min(font, max(10, floor((width - 2) * label.battleSize / measured))) end
    Font(label, font)
end
local function TimerLabel(s, t, p)
    local team = t.team
    local tag, name, art = Team(team), t.label, flags[team] or flags.N
    if t.kind == "res" then
        tag, name, art = T("res"), T("wave"), graves[s.team] or graves.N
    elseif t.kind == "capture" and p then
        art = Art(s, p)
    elseif t.kind == "flag" then
        local returning = p and p.dropped and s.map == "ws"
        tag = returning and T("returnFlag") or T("refresh")
        name = returning and p.name or T(s.map == "ws" and "both" or "central")
        art = returning and flags[p.owner] or flags.N
        if not returning then team = "N" end
    elseif t.kind == "invite" or t.kind == "start" then
        tag = T(t.kind)
    elseif t.kind == "boss" then
        tag = T(team == s.team and "ours" or "theirs")
    end
    local color = teamColor[team] or teamColor.N
    return "|cff" .. color .. tag .. "|r  " .. name, art, t.kind == "capture" and name, color
end
local function PaintTimer(row, s, t, cfg, axis, fill)
    local p, left = s.points[t.point], t.ends - s.now
    if row.state ~= s or row.rev ~= s.rev or row.key ~= t.key or row.side ~= s.team then
        row.state, row.rev, row.key, row.side = s, s.rev, t.key, s.team
        local art
        row.fullTitle, art, row.objectiveName, row.objectiveColor = TimerLabel(s, t, p)
        Symbol(row.icon, art, false)
    end
    TimerColumns(row, cfg, axis and left >= 60)
    local mode = left >= 60 and "clock" or axis and left > 9 and "seconds" or "tenths"
    local value = mode == "tenths" and ceil(left * 10 - .000001) or ceil(left)
    if row.timeMode ~= mode or row.timeValue ~= value then
        row.timeMode, row.timeValue = mode, value
        Write(row.clock, mode == "clock" and Clock(value) or mode == "seconds" and tostring(value)
            or format("%.1f", value / 10))
    end
    Ink(row.clock, left <= 3 and RED or WHITE)
    if not axis then
        local fraction = min(1, left / t.duration)
        if row.styled then
            PaintTimerArt(row.barArt, fill and 1 - fraction or fraction, left <= 3)
            return
        end
        local width = row.paintWidth * (fill and 1 - fraction or fraction)
        if width ~= row.fillWidth then
            row.fillWidth = width
            Visible(row.fillHost, width > 0)
            Visible(row.progress, width > 0)
            if width > 0 then row.progress:SetWidth(width) end
        end
        Visible(row.edge, cfg.edge ~= false and width >= row.pixel)
        if width > 0 then
            local radius = min(cfg.radius or 0, floor(min(width, row.paintHeight) / 2))
            RoundLayer(row.fillHost, row.progress, radius, false)
        end
    end
end
local function PrepareTimers(s, axis, layout)
    local items = View.upcoming
    local count, near = 0, 0
    for i = 1, #s.timers do
        local t = s.timers[i]
        if t.ends > s.now and HUD.BattlegroundModel:ShowTimer(layout, t.kind) then
            count = count + 1
            -- 模型已按结束时间排序，只保留显示的行，避免反复写入再移除候场以外的项目。
            if axis and count <= 4 and t.ends - s.now <= AXIS_SECONDS then near = count end
            if count <= (axis and near + 2 or 4) and items[count] ~= t then
                items[count] = t
            end
        end
    end
    local visible = min(count, axis and near + 2 or 4)
    for i = visible + 1, #items do items[i] = nil end
    return visible, near, count - visible
end
local function LayoutAxis(f, now, near, width, height, size, step)
    -- 最大步长 64，四项仍能在 200 的主轴上排开。每项给后续图标预留空间。
    local offsets, items = View.offsets, View.upcoming
    for i = 1, near do
        local y = (items[i].ends - now) * AXIS_LENGTH / AXIS_SECONDS
        y = min(AXIS_LENGTH - (near - i) * step, max(y, i > 1 and offsets[i - 1] + step or 0))
        if offsets[i] ~= y then offsets[i] = y end
    end
    if f.axisSize ~= size then
        f.axisSize = size
        f.line:ClearAllPoints()
        f.line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", size / 2, size / 2)
        f.breakLine:ClearAllPoints()
        f.breakLine:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, height + QUEUE_PAD / 2)
    end
    local scale = f:GetEffectiveScale()
    if f.axisScale ~= scale or f.axisWidth ~= width then
        f.axisScale, f.axisWidth = scale, width
        local pixel = GUI:GetPixelSize(f, 1, 1)
        f.line:SetSize(pixel, AXIS_LENGTH)
        f.breakLine:SetSize(width, pixel)
    end
end
local function RenderTimers(s, layout)
    local cfg, axis = layout.timers, layout.style == "axis"
    if not Enabled(cfg, "timers") then
        Dismiss(View.timers)
        return
    end
    local count, near, extra = PrepareTimers(s, axis, layout)
    if count == 0 and not View.movingLayout and not (View.callbacks and View.callbacks.selected == "timers") then
        Dismiss(View.timers)
        return
    end
    local f = View.timers or TimerGroup()
    View.timers = f
    local width, height, rowHeight, step, size, bar, padX, padY = Settings:MeasureTimers(layout, count + extra)
    padX, padY = padX or 0, padY or 0
    local queue = axis and count - near or 0
    local queueHeight = queue > 0 and QUEUE_PAD + rowHeight + (queue - 1) * step + (extra > 0 and 20 or 0) or 0
    Place(f, cfg, width, height + queueHeight, cfg.y or -20, queueHeight)
    if axis then LayoutAxis(f, s.now, near, width, height, size, step)
    elseif count > 0 and cfg.barStyle ~= "full" and cfg.barStyle ~= "split" then TimerPaint(f, cfg) end
    Visible(f.empty, count == 0)
    Visible(f.line, axis)
    Visible(f.tip, axis)
    Visible(f.breakLine, queue > 0)
    Visible(f.extra, extra > 0)
    if extra > 0 and f.extraAxis ~= axis then
        f.extraAxis = axis
        local anchor = axis and "TOPRIGHT" or "BOTTOMRIGHT"
        f.extra:ClearAllPoints()
        f.extra:SetPoint(anchor, f, anchor, 0, 0)
    end
    if extra > 0 and f.more ~= extra then
        f.more = extra
        Write(f.extra, format(T("more"), extra))
    end
    for i = 1, max(count, #View.rows) do
        local row = View.rows[i] or TimerRow(f, i, cfg)
        if i <= count then
            local waiting = axis and i > near
            local y = axis and (waiting and height + QUEUE_PAD + (i - near - 1) * step or View.offsets[i])
                or -(i - 1) * step - padY
            if row.y ~= y or row.x ~= padX or row.axis ~= axis then
                row.x, row.y = padX, y
                local anchor = axis and "BOTTOMLEFT" or "TOPLEFT"
                row:ClearAllPoints()
                row:SetPoint(anchor, f, anchor, padX, y)
            end
            RowStyle(row, cfg, axis, waiting, width - 2 * padX, rowHeight, size, bar)
            PaintTimer(row, s, View.upcoming[i], cfg, axis, layout.fill ~= false)
            Visible(row, true)
        else
            row.state = nil
            StopTimerArt(row)
            Visible(row, false)
        end
    end
    Visible(f, true)
end

function View:Render(state, layout, design, callbacks)
    if not (state and objectiveOrder[state.map] and layout) or state.phase == "end" then
        self:Hide()
        return false
    end
    self.design = design == true
    self.movingLayout = self.design and HUD.DesignerUI and HUD.DesignerUI.battlegroundLayoutActive
    self.callbacks = self.design and not self.movingLayout and callbacks or nil
    self.state = state
    local complete = RenderInfo(state, layout)
    RenderTimers(state, layout)
    return complete
end

function View:IsInfoShown(state)
    local f = self.info
    return not self.design and f and f.infoState == state and f:IsShown()
end

function View:GetDesignerFrame(key)
    local f = key == "info" and self.info or key == "timers" and self.timers
    if self.movingLayout and f and f:IsShown() then
        -- 位置编辑会临时改挂在 YMove 的外框上，退出后即使偏移没变也要重新定位。
        f.x = nil
        return f
    end
end

function View:Hide()
    CloseHint(self.hover)
    Dismiss(self.info)
    Dismiss(self.timers)
    self.state, self.callbacks, self.design, self.movingLayout = nil, nil, nil, nil
end
