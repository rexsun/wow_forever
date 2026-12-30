local ADDON, ns = ...
local YUI = _G.YUI or ns
local A = YUI and YUI.RaidBuffAssistant
if not A then return end

local G, L = YUI.GUI2, A.L
local cells = {}

local function PaintSelection()
    for _, b in ipairs(cells) do
        b.outline:SetShown(b.id == A.me)
    end
end

function A:Hover(ids)
    if not self.preview or self.inlinePreview then return end
    for _, b in ipairs(cells) do b.highlight:Hide() end
    if ids then
        for _, id in ipairs(ids) do
            local m = self.byId[id]
            if m and cells[m.index] then cells[m.index].highlight:Show() end
        end
    end
end

function A:SwitchView(id)
    if not self.preview or not self.byId[id] then return end
    self.byId[self.me].me = false
    self.me, self.byId[id].me, self.edit = id, true, self.byId[id].officer == true
    PaintSelection()
    self:Refresh()
    if self.readyUntil then self:DrawReady() end
end

function A:Simulate(key, renew)
    if not self.preview or not self.state[key] then return end
    local list = renew and self.state[key].soon or self.state[key].missing
    for _, id in ipairs(list) do self.byId[id].auras[key] = GetTime() + 3600 end
    self:UpdateState()
end

local function Pick(button)
    A:SelectPreviewMember(button.id)
end

local function Fill(parent, layer, r, g, b, alpha, pad)
    local texture = G:CreateTexture(parent, { layer = layer })
    texture:SetPoint("TOPLEFT", pad, -pad)
    texture:SetPoint("BOTTOMRIGHT", -pad, pad)
    texture:SetColorTexture(r, g, b, alpha)
    return texture
end

local function CreateTeam()
    local frame = G:CreateFrame(UIParent, { width = 464, height = 286, strata = "FULLSCREEN_DIALOG", mouse = true })
    frame:SetPoint("CENTER", UIParent, "CENTER", -194, 84)
    frame:SetClampedToScreen(true)
    -- 给下方常驻条预留边距。只在松开时重选侧栏方向，不逐帧跟踪鼠标。
    if frame.SetClampRectInsets then frame:SetClampRectInsets(-12, 12, 0, -52) end
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f)
        f.dragging = true
        f:StartMoving()
    end)
    local function StopDrag(f)
        if not f.dragging then return end
        f.dragging = nil
        f:StopMovingOrSizing()
        if A.preview and not A.inlinePreview and f:IsShown() then A:Refresh() end
    end
    frame:SetScript("OnDragStop", StopDrag)
    frame:SetScript("OnHide", StopDrag)
    A.previewFrame = frame
    Fill(frame, "BACKGROUND", 0.045, 0.055, 0.075, 0.96, 0)
    local label = G:CreateText(frame, L.demo, 13, "color.text.accent", "LEFT")
    label:SetPoint("TOPLEFT", 9, -12)
    local close = G:CreateButton(frame, L.stop, 99, 26, { variant = "secondary" })
    close:SetPoint("TOPRIGHT", -6, -6)
    A.demoClose = close
    close:SetScript("OnClick", function()
        if not A.preview then return end
        if A.previewDock then A:ToggleDemoTeam() else A:TogglePreview() end
    end)
    for i, m in ipairs(A.members) do
        local col, row = math.floor((i - 1) / 5), (i - 1) % 5
        local b = G:CreateButtonFrame(frame, { width = 111, height = 46, clicks = "AnyUp", onClick = Pick })
        b:SetPoint("TOPLEFT", 7 + col * 113, -40 - row * 48)
        local color = YUI.API.Unit.GetClassColor(m.class)
        b.id, cells[i] = m.id, b
        b.outline = Fill(b, "BACKGROUND", 1, 0.79, 0.32, 1, 0)
        Fill(b, "BORDER", color.r * 0.62, color.g * 0.62, color.b * 0.62, 1, 2)
        b.highlight = Fill(b, "ARTWORK", 1, 0.94, 0.61, 0.45, 2)
        b.highlight:Hide()
        local name = G:CreateText(b, (m.officer and "★ " or "") .. m.name, 13, "color.text.primary", "CENTER")
        name:SetPoint("CENTER", 0, 2)
        name:SetWidth(105)
        name:SetWordWrap(false)
        name:SetTextColor(1, 1, 1)
        name:SetShadowOffset(1, -1)
        name:SetShadowColor(0, 0, 0, 1)
        local bar = G:CreateTexture(b, { layer = "ARTWORK" })
        bar:SetPoint("BOTTOMLEFT", 2, 2)
        bar:SetSize(65 + (i * 7) % 42, 3)
        bar:SetColorTexture(0.25, 0.68, 0.98, 1)
    end
end

-- 仅在首次打开预览时创建模拟框架。重开重置计时和草稿，不替换真实配置或写入成员数据。
function A:StartDemo()
    local roster = {
        { L.player, 4, 3 }, { "Xeno", 1, 3 }, { "Grimjaw", 1, 2 }, { "Stickymittens", 7, 3 }, { "Toxik", 6, 1 },
        { "Delasteve", 7, 1 }, { "Burne", 9, 3 }, { "Lily", 3, 2 }, { "Kulia", 9, 2 }, { "Thiaspriest", 6, 2 },
        { "Pelleas", 8, 3 }, { "Khardi", 3, 1 }, { "Morgath", 1, 1 }, { "Drakmoor", 5, 3 }, { "Embertide", 7, 2 },
        { "Elyndra", 4, 2 }, { "Fenwick", 2, 2 }, { "Zulkhar", 5, 1 }, { "Luneth", 9, 1 }, { "Stormhelm", 8, 2 },
    }
    for i, data in ipairs(roster) do
        local name, class, spec = data[1], self.classes[data[2]], data[3]
        local healer = i == 5 or i == 6 or i == 7 or i == 10 or i == 11
        -- 模拟名单与真实队伍完全隔离，演示名均唯一，提示和菜单直接显示该名字。
        local m = { name = name, id = name, index = i, class = class, spec = spec, group = math.ceil(i / 5),
            role = (i == 2 or i == 15) and "TANK" or healer and "HEALER" or "DAMAGER",
            online = true, known = true, dead = false, me = i == 1, officer = i == 1,
            auras = {}, skills = {}, boosts = {} }
        for _, key in ipairs(self.keys) do
            if self.buffs[key].class == class then m.skills[key] = self.buffs[key].spell end
            m.auras[key] = self.now + 3000
        end
        self.members[i], self.byId[m.id] = m, m
    end
    local team = self.members
    team[4].boosts.might, team[6].boosts.wisdom, team[10].boosts.fort = 5, 2, 2
    team[10].skills.spirit = 0
    self.me, self.edit = team[1].id, true
    self.live = self:BuildPlan(nil, true, {team[6].id, team[4].id, team[15].id})
    self.live.blessPublished = true
    self.draft, self.published = CopyTable(self.live), true
    local missing = { fort = {1,8,14}, int = {7,14}, mark = {1,3}, shadow = {7,8}, kings = {7},
        might = {3,9}, wisdom = {7,14} }
    for key, people in pairs(missing) do
        for _, i in ipairs(people) do team[i].auras[key] = nil end
    end
    team[7].auras.fort, team[2].auras.fort = self.now + 157, self.now + 392
    team[1].auras.kings, team[8].auras.mark = self.now + 311, self.now + 490
    if not self.inlinePreview then self:ShowDemoTeam() end
end

function A:ShowDemoTeam()
    if not self.previewFrame then CreateTeam() end
    if self.demoClose then self.demoClose:SetText(self.previewDock and L.backBar or L.stop) end
    self:Hover()
    PaintSelection()
    self.previewFrame:Show()
end

function A:ToggleDemoTeam()
    if not self.preview then return self:TogglePreview(true) end
    self:HideView()
    self.inlinePreview = not self.inlinePreview
    if self.inlinePreview then self.previewFrame:Hide() else self:ShowDemoTeam() end
    self:Mount(true)
    if self.inlinePreview then self:Refresh() else self:OpenBlessings() end
end
