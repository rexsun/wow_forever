local YUI = _G.YUI
local HUD, GUI = YUI and YUI.YHUD, YUI and YUI.GUI2
if not (HUD and GUI and YUI.IsForever) or HUD.RaidPortrait then return end

local Portrait = {}
HUD.RaidPortrait = Portrait

-- 无限服 1.60.1.71346。按战斗 ID 取外观，模型文件仅用于核对异步加载结果。
-- 多人战选实际参战成员，不使用隐形控制器。
local portraits = {
    [3491] = { display = 141938, file = 126547 },  -- 寒嚎
    [3486] = { display = 145087, file = 7579238 }, -- 长者纠爪
    [3489] = { display = 144154, file = 124166 },  -- 恐网者卡利斯
    [3483] = { display = 144287, file = 7579236 }, -- 悲伤之井
    [3484] = { display = 144670, file = 124957 },  -- 阿梅斯拉克斯
    -- 1.60.1.71427 未核实固定外观，由客户端按参战生物解析。
    [3487] = { creature = 259911 }, -- 德利纳尔·歌木
    [3485] = { creature = 259905 }, -- 拉弗斯与达莉莎 · 拉弗斯

    [3337] = { display = 136071, file = 7581813 }, -- 班达拉尔
    [3344] = { display = 137771, file = 122895 },  -- 腐朽古树
    [3339] = { display = 136165, file = 974343 },  -- 迷时军团 · 瓦洛里安
    [3340] = { display = 140306, file = 921844 },  -- 希尔维斯翠丝·暮歌
    [3338] = { display = 140148, file = 586057 },  -- 老暮暗潜伏者
    [3345] = { display = 138177, file = 7579699 }, -- 深渊者加拉里斯
    [3346] = { display = 136184, file = 1252028 }, -- 鬼影缠身的卡斯里斯
    [3341] = { display = 136065, file = 921844 },  -- 阿娜拉·寒风
    [3342] = { display = 138023, file = 974343 },  -- 长者敏德雷尔
    [3343] = { display = 136167, file = 974343 },  -- 追踪者静风
    [3347] = { display = 136168, file = 974343 },  -- 荆棘议会 · 长者森达瑞尔
    [3348] = { display = 137726, file = 7581805 }, -- 缚梦者尼苏斯
    [3349] = { display = 139553, file = 7581811 }, -- 荒野之王

    [1084] = { display = 8570, file = 123465 },    -- 奥妮克希亚
}
local unknown = {}
local security = YUI.API and YUI.API.Security
local IsSecret = security and security.IsSecretValue or _G.issecretvalue

-- 设计器、选中行、悬浮行，以及切换时短暂重叠的一行。只为可见的激活项借用。
local MAX_MODELS = 4
local available, created = {}, 0
local modelOptions = { type = "PlayerModel", mouse = false, hidden = true }
local assets = YUI.Assets
local circle = assets and assets.Core and assets:Core("gui2\\shapes\\circle-mask.tga")
local inverse = assets and assets.Core and assets:Core("gui2\\shapes\\duration-ring-inner-mask.tga")

local function Mask(parent, texture, path)
    if not (path and parent.CreateMaskTexture and texture.AddMaskTexture) then return end
    local mask = parent:CreateMaskTexture()
    mask:SetAllPoints(texture)
    if mask:SetTexture(path, "CLAMP", "CLAMP", "LINEAR") == false then return end
    -- 反向遮罩中央的透明圆直径为素材宽度的 3/4。
    if path == inverse then mask:SetTexCoord(.125, .875, .125, .875) end
    texture:AddMaskTexture(mask)
    return true
end

-- 只有设计器的小头像需要盖住模型四角。模型借给列表时，主题刷新也不能重绘遮罩。
local function PaintCorners(corners)
    local model = corners:GetParent()
    local frame = model:GetParent()
    if not frame or frame.model ~= model or frame.rowPortrait then return end
    local r, g, b, a = GUI:GetColor(frame.portraitSurface)
    local pr, pg, pb = GUI:GetColor("color.surface.panel")
    corners:SetColorTexture(pr + (r-pr)*a, pg + (g-pg)*a, pb + (b-pb)*a, 1)
end

local function CreateCorners(model)
    if not (inverse and model.SetModelDrawLayer and model.CreateMaskTexture) then return false end
    local corners = GUI:CreateTexture(model, { layer = "OVERLAY" })
    corners:SetAllPoints(model)
    if not Mask(model, corners, inverse) then
        corners:Hide()
        return false
    end
    corners.RefreshTheme = PaintCorners
    GUI:RegisterThemeObject(corners)
    return corners
end

local function Release(frame)
    local model = frame.model
    if not model then return end
    frame.model = nil
    model:SetScript("OnModelLoaded", nil)
    model:Hide()
    model:ClearModel()
    model:ClearAllPoints()
    model:SetParent(_G.UIParent)
    available[#available + 1] = model
end

local function DrawFace(face, display)
    face:SetTexture(nil)
    local draw = _G.SetPortraitTextureFromCreatureDisplayID
    if not (display and draw and pcall(draw, face, display)) then
        face:SetTexture(GUI:GetUIIcon("raid-skull"))
    end
end

local function ShowLoadedModel(model, creature)
    local frame = model:GetParent()
    if not frame or frame.model ~= model or not frame.active or not frame:IsVisible() then return end
    if frame.portrait.creature ~= creature then return end
    if not frame.rowPortrait and not model.corners then
        Release(frame)
        frame.face:Show()
        return
    end
    local data = frame.portrait
    local display, file = model:GetDisplayInfo(), model:GetModelFileID()
    if (IsSecret and (IsSecret(display) or IsSecret(file)))
        or type(display) ~= "number" or display <= 0 or type(file) ~= "number" or file <= 0
        or not data.creature and (display ~= data.display or file ~= data.file) then
        model:SetAlpha(0)
        frame.face:Show()
        return
    end
    -- 只给当前行保留本次解析的静态头像，不改写全局外观表。
    if data.creature then DrawFace(frame.face, display) end
    model:SetPortraitZoom(1)
    model:SetRotation(0, false)
    model:SetAlpha(1)
    frame.face:Hide()
end

local function OnModelLoaded(model)
    ShowLoadedModel(model, nil)
end

-- 每个按生物加载的条目只建一个回调，旧行回调不能接管另一名首领。
local function CreatureLoaded(creature)
    return function(model) ShowLoadedModel(model, creature) end
end

local function Activate(frame)
    local model = available[#available]
    if model then
        available[#available] = nil
        model:SetParent(frame)
    else
        if created >= MAX_MODELS then return end
        local ok, widget = pcall(GUI.CreateFrame, GUI, frame, modelOptions)
        if not ok or not widget or not widget.SetDisplayInfo then return end
        model = widget
        created = created + 1
    end
    frame.model = model
    model:SetAllPoints(frame)
    if model.SetModelDrawLayer then
        model:SetModelDrawLayer(frame.rowPortrait and "BACKGROUND" or "ARTWORK")
    end
    if not frame.rowPortrait and model.corners == nil then
        model.corners = CreateCorners(model)
    end
    if model.corners then
        model.corners:SetShown(not frame.rowPortrait)
        if not frame.rowPortrait then PaintCorners(model.corners) end
    end
    local data = frame.portrait
    local setter, id = model.SetDisplayInfo, data.display
    if data.creature then
        setter, id = model.SetCreature, data.creature
        data.loaded = data.loaded or CreatureLoaded(id)
    end
    model:SetAlpha(0)
    model:SetScript("OnModelLoaded", data.loaded or OnModelLoaded)
    model:Show()
    if not setter or not pcall(setter, model, id) then
        Release(frame)
        frame.face:Show()
    end
end

local function Paint(frame)
    local data = frame.portrait
    if not data or (frame.bound == data and frame.active and frame.model) then return end
    local face = frame.face
    if frame.bound ~= data then
        Release(frame)
        frame.bound = data
        DrawFace(face, data.display)
    end
    face:Show()
    if frame.active and (data.display or data.creature) then
        Activate(frame)
    else
        Release(frame)
    end
end

local function Unbind(frame)
    if not frame.bound then return end
    Release(frame)
    frame.bound = nil
    frame.face:SetTexture(nil)
end

function Portrait:Create(parent, size, rowPortrait)
    size = size or 38
    local opts = { mouse = false }
    if not rowPortrait then opts.width, opts.height = size, size end
    local frame = GUI:CreateFrame(parent, opts)
    frame:Hide()
    frame.rowPortrait = rowPortrait
    frame.face = GUI:CreateTexture(frame, { layer = "ARTWORK" })
    if rowPortrait then
        -- 列表只在整行裁剪。静态图独立居中，模型随行高伸缩。
        frame.face:SetPoint("CENTER", frame, "CENTER", 0, 0)
        frame.face:SetSize(size, size)
    else
        frame:SetClipsChildren(true)
        frame.face:SetAllPoints(frame)
    end
    Mask(frame, frame.face, circle)
    frame:HookScript("OnShow", Paint)
    frame:HookScript("OnHide", Unbind)
    return frame
end

function Portrait:Set(frame, boss, active, surface)
    if not boss then return self:Clear(frame) end
    local data = portraits[boss.boss] or unknown
    active = active == true
    surface = surface or "color.surface.header"
    if frame.portrait == data and frame.active == active and frame:IsShown() then
        if frame.portraitSurface ~= surface then
            frame.portraitSurface = surface
            if frame.model and frame.model.corners then PaintCorners(frame.model.corners) end
        end
        return
    end
    frame.portraitSurface = surface
    frame.portrait, frame.active = data, active
    if not frame:IsShown() then
        frame:Show()
    elseif frame:IsVisible() then
        Paint(frame)
    end
end

function Portrait:Clear(frame)
    frame.portrait, frame.active, frame.portraitSurface = nil, nil, nil
    -- 父窗口可能正在隐藏，不能依赖子控件再收到一次 OnHide。
    Unbind(frame)
    frame:Hide()
end
