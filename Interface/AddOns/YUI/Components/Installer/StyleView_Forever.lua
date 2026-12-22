local _, YUI = ...
local GUI2 = YUI.GUI2
local LC = YUI.Locale:Get("Core")
local View = {}
YUI.InstallerStyleView = View

-- 两边使用同一组静态素材，不读取当前角色，也不依赖配套插件。
local PORTRAIT = 132089
local SKILLS = { 135846, 135848, 136048, 135841, 136076 }
local CARD_WIDTH, CARD_HEIGHT = 256, 174
local page

-- 头像、技能用等比图标遮罩。长条和卡片由 GUI2 按固定半径裁切。
local function Icon(card, source, x, y, size, level, shape)
    local image = type(source) == "number"
    local texture = GUI2:CreateTexture(card, {
        layer = "ARTWORK", subLevel = level, width = size, height = size,
        texture = image and source or nil, paint = not image and source or nil,
    })
    texture:SetPoint("CENTER", card, "TOP", x, -y)
    if image then texture:SetTexCoord(0.075, 0.925, 0.075, 0.925) end
    if shape then
        local mask = card:CreateMaskTexture()
        mask:SetTexture(GUI2:GetIconAppearancePreset(shape).mask, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        if shape == "diamond" then
            -- 等量裁掉左右两尖，得到六边形。
            mask:SetSize(size * 2, size)
            mask:SetPoint("CENTER", texture, "CENTER")
        else
            mask:SetAllPoints(texture)
        end
        texture:AddMaskTexture(mask)
    end
end

local function Bar(card, x, y, width, height, fraction, color, radius)
    local track = GUI2:CreateFrame(card, {
        template = "BackdropTemplate", width = width, height = height, mouse = false,
        surface = "color.surface.raised", radius = card.rounded and radius or 0,
    })
    track:SetPoint("CENTER", card, "TOP", x, -y)
    -- 进度只裁外沿，未满时的分界保持笔直。
    local fill = GUI2:CreateTexture(track, {
        paint = color, width = math.floor(width * fraction + 0.5), height = height,
    })
    fill:SetPoint("LEFT", track, "LEFT", 0, 0)
    fill:SetAlpha(0.76)
    GUI2:AddCornerLayer(track, fill)
    local gloss = GUI2:CreateTexture(track, {
        layer = "OVERLAY", paint = "color.text.primary", width = width, height = 1,
    })
    gloss:SetPoint("TOP", track, "TOP", 0, 0)
    gloss:SetAlpha(0.16)
    GUI2:AddCornerLayer(track, gloss)
    return track
end

local function DrawPreview(card)
    local art = GUI2:CreateTexture(card, {
        layer = "ARTWORK", subLevel = -5, width = CARD_WIDTH - 2, height = 136,
        texture = YUI.Assets:Core("gui2\\settings\\settings-background-v1.png"),
    })
    art:SetPoint("BOTTOM", card, "BOTTOM", 0, 1)
    art:SetAlpha(0.82)
    GUI2:AddCornerLayer(card, art)
    local divider = GUI2:CreateTexture(card, { paint = "color.border.default", width = CARD_WIDTH - 2, height = 1 })
    divider:SetPoint("TOP", card, "TOP", 0, -36)

    -- 上方是敌方姓名板，下方的角色框体与技能栏共用两侧边线。
    Bar(card, 7, 54, 112, 8, 0.76, "color.state.error", 3)
    local marker = GUI2:CreateTexture(card, {
        texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", width = 14, height = 14,
    })
    marker:SetPoint("CENTER", card, "TOP", -60, -54)

    local portrait = card.rounded and "circle" or "diamond"
    Icon(card, "color.border.strong", -77, 90, 44, 0, portrait)
    Icon(card, PORTRAIT, -77, 90, 41, 1, portrait)
    local health = Bar(card, 27, 84, 144, 24, 0.85, "color.state.success", 5)
    local name = GUI2:CreateText(health, "YUI", 12, "color.badge.text")
    name:SetPoint("LEFT", health, "LEFT", 8, 0)
    local percent = GUI2:CreateText(health, "85%", 12, "color.badge.text")
    percent:SetPoint("RIGHT", health, "RIGHT", -8, 0)
    Bar(card, 27, 103, 144, 6, 0.68, "color.state.info", 2)

    local shape = card.rounded and "roundedSquare" or nil
    local border = GUI2:GetIconBorderThickness(card.rounded and "medium" or "thin")
    for index, icon in ipairs(SKILLS) do
        local x = (index - 3) * 41
        Icon(card, "color.border.strong", x, 141, 34, 0, shape)
        Icon(card, icon, x, 141, 34 - 2 * border, 1, shape)
    end
end

local function RefreshCard(card)
    local active = card.value == page.selected
    GUI2:SetBorderColor(card, active and "color.configset.current.border"
        or card.hover and "color.border.strong" or "color.border.default")
    GUI2:SetTextColorKey(card.label, active and "color.text.rewardHeading"
        or card.hover and "color.text.primary" or "color.text.secondary")
    card.tint:SetShown(active or card.hover)
    card.tint:SetAlpha(active and 0.65 or 0.28)
    card.check:SetShown(active)
end

local function SelectCard(card)
    if not page.onSelect or card.value == page.selected then return end
    if page.onSelect(card.value) == false then return end
    page.selected = card.value
    RefreshCard(page.round)
    RefreshCard(page.square)
end

local function CreateCard(parent, value, offset)
    local card = GUI2:CreateButtonFrame(parent, {
        template = "BackdropTemplate", width = CARD_WIDTH, height = CARD_HEIGHT,
        surface = "color.surface.window", border = "color.border.default", radius = 7, pixelOutline = true,
        clicks = "LeftButtonUp", onClick = SelectCard,
    })
    card:SetPoint("TOP", parent, "TOP", offset, -47)
    card.value = value
    card.rounded = value == "round"
    DrawPreview(card)
    card.tint = GUI2:CreateTexture(card, {
        paint = "color.configset.current.surface", width = CARD_WIDTH - 2, height = 35,
    })
    card.tint:SetPoint("TOP", card, "TOP", 0, -1)
    GUI2:AddCornerLayer(card, card.tint)
    card.label = GUI2:CreateText(card, LC["installer.style." .. value], 15, "color.text.primary")
    card.label:SetPoint("LEFT", card, "TOPLEFT", 16, -18)
    card.check = GUI2:CreateMicroIcon(card, {
        icon = "check", size = 20, point = "CENTER", relativePoint = "TOPRIGHT",
        x = -24, y = -18, colorKey = "color.text.rewardHeading",
    })
    card:SetScript("OnEnter", function(self)
        self.hover = true
        RefreshCard(self)
    end)
    card:SetScript("OnLeave", function(self)
        self.hover = false
        RefreshCard(self)
    end)
    return card
end

-- 只在向导真正清理页面时释放，过场动画暂时隐藏窗口后仍需恢复。
local function Release(content)
    if page:GetParent() ~= content then return end
    page.onSelect = nil
    page:Hide()
    page:ClearAllPoints()
    page:SetParent(nil)
end

function View:Build(content, selected, onSelect)
    -- 安装器每次切页都会更换 content。复用一组预览，避免反复创建纹理和主题对象。
    if not page then
        page = GUI2:CreateFrame(content, { hidden = true })
        page.round = CreateCard(page, "round", -136)
        page.square = CreateCard(page, "square", 136)
        local hint = GUI2:CreateText(page, LC["installer.style.hint"], 12, "color.text.secondary", "CENTER")
        hint:SetPoint("BOTTOM", page, "BOTTOM", 0, 4)
        hint:SetWidth(548)
        hint:SetWordWrap(false)
    else
        page:ClearAllPoints()
        page:SetParent(content)
    end
    content.ReleaseStyleView = Release
    page:SetAllPoints(content)
    page.selected = selected == "square" and "square" or "round"
    page.onSelect = onSelect
    page.round.hover, page.square.hover = false, false
    RefreshCard(page.round)
    RefreshCard(page.square)
    page:Show()
end
