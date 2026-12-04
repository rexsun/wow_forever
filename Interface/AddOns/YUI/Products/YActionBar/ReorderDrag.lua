local YUI = _G.YUI
local YAB = YUI and YUI.YActionBar
if not YAB then return end

local Drag = {}
YAB.ReorderDrag = Drag

local SHIFT, DIM = 4, .22
local GHOST_NAME = "YUI_YActionBar_ReorderDrag"

local function Position(region, x, y)
    region:ClearAllPoints()
    region:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end

local function ReadSlot(button, rootScale)
    if not (button:IsVisible() and button.GetRect and button.GetEffectiveScale) then return end
    local number = YUI.API.Security.SafeNumber
    local alpha = number(button:GetEffectiveAlpha())
    if not alpha or alpha <= 0 then return end
    local x, y, w, h = button:GetRect()
    x, y, w, h = number(x), number(y), number(w), number(h)
    local scale = number(button:GetEffectiveScale())
    if not (x and y and w and h and scale and w > 0 and h > 0 and scale > 0) then return end
    scale = scale / rootScale
    return { button = button, x = (x + w * .5) * scale, y = (y + h * .5) * scale, w = w * scale, h = h * scale, scale = scale }
end

local function CopyIcon(slot, source, fallback)
    local button = source.button
    local visual = YAB.Visuals and YAB.Visuals.buttons and YAB.Visuals.buttons[button]
    local icon = visual and visual.icon
    local security = YUI.API.Security
    local number = security.SafeNumber
    local raw = icon and icon.GetTexture and icon:GetTexture()
    local texture = number(raw) or security.SafeString(raw) or number(fallback) or security.SafeString(fallback)
    if not texture then return false end
    local snapshot = visual and visual.runtimeSnapshot or {}
    local width = visual and visual.visualWidth and visual.visualWidth * source.scale or source.w
    local height = visual and visual.visualHeight and visual.visualHeight * source.scale or source.h
    slot:SetIconAppearance({
        size = width, shape = visual and visual.runtimeSkin or snapshot.skin or "square",
        border = snapshot.border or "thin", zoom = snapshot.iconZoom or .08,
    })
    slot:SetSize(width, height)
    slot:SetIconBorderColor(snapshot.borderColor or visual and visual.borderColorOverride)
    local art = slot.icon
    art:SetTexture(texture)
    art:SetVertexColor(1, 1, 1, 1)
    art:SetDesaturated(false)
    if icon and icon.GetVertexColor then
        local r, g, b, a = icon:GetVertexColor()
        r, g, b, a = number(r), number(g), number(b), number(a)
        if r and g and b and a then art:SetVertexColor(r, g, b, a) end
    end
    if icon and icon.GetDesaturation and art.SetDesaturation then
        local value = number(icon:GetDesaturation())
        if value then art:SetDesaturation(value) end
    elseif icon and icon.IsDesaturated then
        art:SetDesaturated(security.SafeBoolean(icon:IsDesaturated()) == true)
    end
    if icon and icon.GetTexCoord then
        local coords = { icon:GetTexCoord() }
        local valid = #coords == 4 or #coords == 8
        for _, coord in ipairs(coords) do
            if number(coord) == nil then valid = false; break end
        end
        if valid then art:SetTexCoord(unpack(coords)) end
    end
    return true
end

local function RestoreAlpha(button, alpha)
    local current = YUI.API.Security.SafeNumber(button:GetAlpha())
    if current and math.abs(current - alpha * DIM) < .001 then button:SetAlpha(alpha) end
end

local function SetTarget(self, target, before)
    if target == self.target and before == self.before then return end
    if self.targetAlpha then RestoreAlpha(self.target.button, self.targetAlpha) end
    self.target, self.before, self.targetAlpha = target, before, nil
    self.shifted:Hide()
    self.marker:Hide()
    if not target then return end
    local dx, dy, x, y = 0, 0, target.x, target.y
    local sign = before and 1 or -1
    if self.reverse then sign = -sign end
    local line = YUI.GUI2:GetPixelSize(self.ghost, 2, 2)
    if self.vertical then
        dy, y = -sign * SHIFT, y + sign * target.h * .5
        self.marker:SetSize(target.w, line)
    else
        dx, x = sign * SHIFT, x - sign * target.w * .5
        self.marker:SetSize(line, target.h)
    end
    if CopyIcon(self.shifted, target) then
        self.targetAlpha = YUI.API.Security.SafeNumber(target.button:GetAlpha()) or 1
        target.button:SetAlpha(self.targetAlpha * DIM)
        Position(self.shifted, target.x + dx, target.y + dy)
        self.shifted:Show()
    end
    Position(self.marker, x, y)
    self.marker:Show()
end

function Drag:Clear(owner)
    if owner ~= self.owner or not self.owner then return end
    self.owner = nil
    SetTarget(self, nil, nil)
    RestoreAlpha(self.source, self.sourceAlpha)
    self.source, self.sourceAlpha, self.slots, self.sourceIndex, self.onCancel = nil, nil, nil, nil, nil
    self.x, self.y = nil, nil
    self.ghost:SetScript("OnUpdate", nil)
    self.ghost:Hide()
end

function Drag:Cancel()
    local owner, onCancel = self.owner, self.onCancel
    self:Clear(owner)
    if onCancel then onCancel(owner) end
end

local function FindTarget(self, x, y)
    local best, distance
    for index, slot in ipairs(self.slots) do
        local dx, dy = math.abs(x - slot.x), math.abs(y - slot.y)
        if dx <= slot.w * .5 + SHIFT * .5 and dy <= slot.h * .5 + SHIFT * .5 then
            local d = dx * dx + dy * dy
            if not distance or d < distance then best, distance = index, d end
        end
    end
    if not best or best == self.sourceIndex then return end
    local target = self.slots[best]
    if not target.button:IsVisible() then return end
    local before
    if self.vertical then
        before = (self.reverse and target.y - y or y - target.y) > 0
    else
        before = x < target.x
    end
    local to = best - (self.sourceIndex < best and 1 or 0) + (before and 0 or 1)
    if to ~= self.sourceIndex then return target, before end
end

local function Update()
    if not Drag.owner then return end
    if YAB.Adapter:InCombat() or not Drag.source:IsVisible() or GetCursorInfo and GetCursorInfo() then
        Drag:Cancel()
        return
    end
    local x, y = GetCursorPosition()
    x, y = x / Drag.rootScale, y / Drag.rootScale
    if x == Drag.x and y == Drag.y then return end
    Drag.x, Drag.y = x, y
    Position(Drag.ghost, x, y)
    SetTarget(Drag, FindTarget(Drag, x, y))
end

local function GhostHidden()
    if Drag.owner then Drag:Cancel() end
end

function Drag:Prepare()
    local gui = YUI.GUI2
    if not (gui and gui.CreateIconSlot and gui.CreateTexture) then return false end
    if self.ghost then return true end
    local ghost = gui:CreateIconSlot(UIParent, { name = GHOST_NAME, size = 32, variant = "bare", border = "none", animate = false })
    local shifted = gui:CreateIconSlot(UIParent, { size = 32, variant = "bare", border = "none", animate = false })
    shifted:SetFrameStrata("TOOLTIP")
    shifted:EnableMouse(false)
    shifted:Hide()
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetFrameLevel(shifted:GetFrameLevel() + 1)
    ghost:EnableMouse(false)
    ghost:Hide()
    ghost:SetScript("OnHide", GhostHidden)
    local marker = gui:CreateTexture(ghost, "color.state.warning", "OVERLAY")
    marker:Hide()
    self.ghost, self.shifted, self.marker = ghost, shifted, marker
    if UISpecialFrames then table.insert(UISpecialFrames, GHOST_NAME) end
    return true
end

function Drag:Begin(owner, source, orderedButtons, options)
    if YAB.Adapter:InCombat() or not GetCursorPosition or GetCursorInfo and GetCursorInfo() then return false end
    if self.owner then self:Cancel() end
    local rootScale = YUI.API.Security.SafeNumber(UIParent:GetEffectiveScale())
    if not rootScale or rootScale <= 0 then return false end
    local slots, sourceIndex = {}
    for _, button in ipairs(orderedButtons) do
        local slot = ReadSlot(button, rootScale)
        if slot then
            slots[#slots + 1] = slot
            if button == source then sourceIndex = #slots end
        end
    end
    if not sourceIndex or #slots < 2 or not self:Prepare()
        or not CopyIcon(self.ghost, slots[sourceIndex], options.texture) then return false end
    self.owner, self.source, self.slots, self.sourceIndex = owner, source, slots, sourceIndex
    self.vertical, self.onCancel, self.rootScale = options.vertical, options.onCancel, rootScale
    self.reverse = options.reverse == true
    self.sourceAlpha = YUI.API.Security.SafeNumber(source:GetAlpha()) or 1
    source:SetAlpha(self.sourceAlpha * DIM)
    self.ghost:SetScript("OnUpdate", Update)
    Update()
    if self.owner then self.ghost:Show() end
    return self.owner == owner
end

function Drag:GetTarget(owner)
    if self.owner ~= owner then return end
    Update()
    if self.owner == owner and self.target and self.target.button:IsVisible() then
        return self.target.button, self.before
    end
end
