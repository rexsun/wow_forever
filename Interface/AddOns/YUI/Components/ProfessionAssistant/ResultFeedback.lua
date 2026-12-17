local ADDON_NAME, YUI = ...
YUI = _G.YUI or YUI
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not YUI or not YUI.IsForever or (bootstrap and bootstrap.productEnabled == false) then return end

-- 专业共用结算反馈。调用者提供材料图标、标题占位和差额落点，组件不读取配方或拾取。
local GUI, Animation = YUI.GUI2, YUI.Animation
local Sound, Bags, Security = YUI.API.Sound, YUI.API.Bags, YUI.API.Security
local L = YUI.Locale:Get("ProfessionAssistant")
local Feedback = {}
Feedback.__index = Feedback
YUI.ProfessionResultFeedback = Feedback

-- Nova 不依赖声音提醒。共享 Core 由其他单体先加载时，补上当前载体的金币资源。
local Assets = YUI.Assets
if bootstrap and bootstrap.productId == "toolbox" and not Assets:IsBundleAvailable("sfx-coins") then
    Assets:RegisterBundleRoot("sfx-coins", "Interface\\AddOns\\" .. ADDON_NAME .. "\\CoreEmbed\\Media\\Bundles\\sfx-coins")
end

local styles = {
    loss = { color = "ff797a", duration = 1.06, tint = { 1, .39, .34 } },
    low = { color = "edb192" },
    normal = { color = "e3dece" },
    lucky = { color = "76fa9b", duration = 1.32, tint = { .31, 1, .71 }, coins = 2,
        sound = "system:sfx-coin-lucky", file = "ResultLucky.ogg" },
    jackpot = { color = "ffe278", duration = 1.97, tint = { 1, .75, .22 }, coins = 5,
        sound = "system:sfx-coin-jackpot", file = "ResultJackpot.ogg" },
}
local function SoundFile(style)
    -- Halo 可以晚于 Nova 加载。仅向声音库取路径，播放和停止仍由当前窗口管理。
    local library = YUI.Sound
    if library and library.Resolve then
        local kind, path = library:Resolve(style.sound)
        if kind == "file" and path then return path end
    end
    return Assets:Bundle("sfx-coins", style.file)
end
local function Colored(hex, text)
    return "|cff" .. hex .. text .. "|r"
end
function Feedback.Label(grade)
    return Colored(styles[grade].color, L["grade." .. grade])
end
function Feedback.Delta(amount, size)
    local text = Bags.MoneyText(math.abs(amount), size)
    if amount == 0 then return text end
    return amount > 0 and Colored(styles.lucky.color, "+" .. text) or Colored("ff9980", "-" .. text)
end

local function Sprite(layer, atlas, column, row, size)
    local tex = layer:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(atlas)
    tex:SetTexCoord(column * .5, column * .5 + .5, row * .5, row * .5 + .5)
    tex:SetBlendMode("ADD")
    tex:SetSize(size, size)
    return tex
end

-- 纹理图集依次是柔光、分段光环、星芒、渐隐横幅。整个窗口只建一套。
local function Build(self)
    local layer = GUI:CreateFrame(self.parent, { mouse = false, hidden = true })
    self.layer = layer
    layer:SetAllPoints(self.parent)
    local atlas = YUI.Assets:Component("ProfessionAssistant", "ResultEffects.tga")
    self.banner = Sprite(layer, atlas, 1, 1, 210)
    self.banner:SetHeight(32)
    self.banner:SetVertexColor(.065, .054, .038, .94)
    self.banner:SetBlendMode("BLEND")
    self.banner:SetPoint("CENTER", self.header)
    self.title = GUI:CreateText(layer, "", 17, "color.text.primary", "CENTER")
    self.title:SetPoint("CENTER", self.header)
    self.title:SetWidth(206)
    self.title:SetWordWrap(false)
    self.glow = Sprite(layer, atlas, 0, 0, 85)
    self.arrival = Sprite(layer, atlas, 0, 0, 134)
    self.arrival:SetHeight(40)
    self.arrival:SetPoint("CENTER", self.destination)
    self.rings, self.stars, self.coins = {}, {}, {}
    for i = 1, 2 do self.rings[i] = Sprite(layer, atlas, 1, 0, i == 1 and 74 or 89) end
    for i = 1, 12 do
        local star = Sprite(layer, atlas, 0, 1, 10 + i % 3 * 5)
        local angle = i * 2.39996
        self.stars[i] = { texture = star, x = math.cos(angle), y = math.sin(angle) }
    end
    for i = 1, 5 do
        local coin = layer:CreateTexture(nil, "OVERLAY")
        coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        coin:SetSize(11, 11)
        self.coins[i] = coin
    end
end

local function Clamp(v) return math.min(1, math.max(0, v)) end
local function Envelope(t, start, top, finish)
    return Clamp((t - start) / (top - start)) * Clamp((finish - t) / (finish - top))
end
local function Place(texture, source, x, y)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", source, "CENTER", x, y)
end

local function DrawCoins(self, t)
    local count = self.style.coins
    local big = count == 5
    for i = 1, count do
        local coin = self.coins[i]
        local u = (t - (big and .52 or .28) - (i - 1) * .053) / (big and .59 or .51)
        if u > 0 and u < 1 then
            local bend = (i - (count + 1) * .5) * 17 + self.bend
            local arc = 4 * u * (1 - u)
            Place(coin, self.source, self.dx * u + bend * arc, self.dy * u + self.lift * arc)
            coin:SetWidth(4 + 7 * math.abs(math.cos(13 * u + i)))
            coin:Show()
        elseif coin:IsShown() then coin:Hide() end
    end
end

-- 一个短时 Tween 共用一条时间线。仅启动时读坐标；逐帧不查价格、不建控件。
local function Draw(t, _, _, handle)
    local self = handle.owner
    local style, source = self.style, self.source
    local duration = style.duration
    self.layer:SetAlpha(Clamp(t / .12) * Clamp((duration - t) / .24))
    if self.quiet then
        self.glow:SetAlpha(.42 * math.sin(math.pi * t / duration))
        return
    end
    local loss = not style.coins
    local pop = Envelope(t, .04, .22, .66)
    local scale = 1 + (loss and -.24 or (style.coins == 5 and .57 or .36)) * pop
    source:SetScale(self.scale * scale)
    self.glow:SetAlpha((loss and .3 or .68) * pop)
    if not loss then
        local pulse = Envelope(t, .04, .24, style.coins == 5 and 1.55 or 1.1)
        for i = 1, self.ringCount do
            self.rings[i]:SetRotation(t * (i == 1 and 3 or -2))
            self.rings[i]:SetAlpha(pulse)
        end
        local hit = style.coins == 5 and 1.12 or .8
        self.arrival:SetAlpha(.7 * Envelope(t, hit - .08, hit + .09, duration))
        if self.dx then DrawCoins(self, t) end
    end
    for i = 1, self.starCount do
        local s = self.stars[i]
        local u = (t - .13 - (i % 4) * .032) / (.47 + i % 5 * .09)
        if u > 0 and u < 1 then
            local d = (1 - (1 - u)^3) * (loss and 25 or 43 + i % 4 * 6)
            local x, y = s.x * d, s.y * d
            if loss then
                x = (i % 2 == 0 and 1 or -1) * (9 + d * (.45 + math.abs(s.x) * .55))
                y = (14 + i % 3 * 12) * u * (1 - u) - u * u * 24
            end
            Place(s.texture, source, x, y)
            s.texture:SetAlpha(math.sin(math.pi * u))
            s.texture:Show()
        elseif s.texture:IsShown() then s.texture:Hide() end
    end
end

local function Finish(handle)
    local self = handle.owner
    self.layer:Hide()
    self.header:SetAlpha(self.headerAlpha)
    if not self.quiet then self.source:SetScale(self.scale) end
    self.source, self.handle = nil, nil
end

function Feedback:StopSound()
    if self.sound then Sound.Stop(self.sound); self.sound = nil end
end
function Feedback:StopAnimation()
    if self.handle then self.handle:Stop() end
end
function Feedback:Stop()
    self:StopAnimation()
    self:StopSound()
end
function Feedback.New(parent, header, destination)
    local self = setmetatable({ parent = parent, header = header, destination = destination, plays = 0 }, Feedback)
    parent:HookScript("OnHide", function() self:Stop() end)
    return self
end

function Feedback:Play(source, comparison, options)
    self:Stop()
    local style = comparison and styles[comparison.grade]
    if not style or not style.duration or not source or not self.parent:IsVisible() then return end
    if style.sound and (not options or options.resultSound ~= false) then
        local ok, id = Sound.PlayFile(SoundFile(style), "SFX")
        if ok then self.sound = id end
    end
    local motion = GUI:GetMotionStrength()
    if (options and options.resultAnimation == false) or motion == "off" then return end
    if not self.layer then Build(self) end
    local level = self.parent:GetFrameLevel() + 12
    if self.layer:GetFrameLevel() ~= level then self.layer:SetFrameLevel(level) end
    local quiet = motion == "low"
    self.style, self.source, self.quiet = style, source, quiet
    self.scale, self.headerAlpha = source:GetScale(), self.header:GetAlpha()
    self.dx = nil
    if style.coins and not quiet then
        local sx, sy = source:GetCenter()
        local tx, ty = self.destination:GetCenter()
        sx, sy = Security.SafeNumber(sx), Security.SafeNumber(sy)
        tx, ty = Security.SafeNumber(tx), Security.SafeNumber(ty)
        if sx and sy and tx and ty then
            self.dx, self.dy = tx - sx, ty - sy
            self.bend = math.abs(self.dx) < 60 and -46 or 0
            self.lift = math.min(60, math.max(8, -self.dy * .15))
        end
    end
    local r, g, b = unpack(style.tint)
    self.title:SetText(Feedback.Label(comparison.grade) .. "  " .. Feedback.Delta(comparison.delta, 13))
    self.header:SetAlpha(0)
    self.glow:SetVertexColor(r, g, b)
    Place(self.glow, source, 0, 0)
    self.arrival:SetVertexColor(r, g, b)
    self.arrival:SetAlpha(0)
    self.ringCount = (quiet or not style.coins) and 0 or (style.coins == 5 and 2 or 1)
    for i, ring in ipairs(self.rings) do
        ring:SetShown(i <= self.ringCount)
        ring:SetVertexColor(r, g, b)
        Place(ring, source, 0, 0)
    end
    self.starCount = quiet and 0 or (style.coins == 5 and 12 or 8)
    for _, s in ipairs(self.stars) do
        s.texture:Hide()
        s.texture:SetTexCoord(0, .5, style.coins and .5 or 0, style.coins and 1 or .5)
        s.texture:SetVertexColor(r, g, b)
    end
    for _, coin in ipairs(self.coins) do coin:Hide() end
    self.plays = self.plays + 1
    self.layer:Show()
    self.handle = Animation:Tween({ target = self.layer, owner = self, key = "profession-result",
        from = 0, to = style.duration, duration = style.duration, easing = "linear",
        onUpdate = Draw, onFinished = Finish })
    if self.handle.noop then Finish(self.handle) end
end
