local ADDON_NAME, addon = ...
local YUI = _G.YUI or addon
local Glow = YUI and YUI.InteractionGlow
local bootstrap = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[ADDON_NAME]
if not Glow or (bootstrap and bootstrap.productEnabled == false) then return end

local Security, System = YUI.API.Security, YUI.API.System
local PlayerMask = {}
PlayerMask.__index = PlayerMask

local MIN_ZOOM = 2
local BODY_HEIGHT = 1.71

function PlayerMask:ReadFieldOfView()
    local degrees = tonumber(Security.SafeString(System.GetCVarSafe("cameraFov")))
    if not degrees or degrees <= 0 or degrees >= 180 then degrees = 90 end
    self.halfFovTangent = math.tan(math.rad(degrees * 0.5))
end

function PlayerMask:Place(width, height, y)
    local mask = self.mask
    if self.width ~= width or self.height ~= height then
        mask:SetSize(width, height)
        self.width, self.height = width, height
        self.writes = self.writes + 1
    end
    if self.y ~= y then
        mask:SetPoint("CENTER", self.owner, "CENTER", 0, y)
        self.y = y
        self.writes = self.writes + 1
    end
end

function PlayerMask:Detach()
    if not self.applied then return end
    for _, layer in ipairs(self.applied.textures) do
        pcall(layer.texture.RemoveMaskTexture, layer.texture, self.mask)
    end
    self.applied = nil
    self.owner:Hide()
end

function PlayerMask:Sample()
    local zoom = Security.SafeNumber(GetCameraZoom())
    if not zoom or zoom < MIN_ZOOM then
        self:Detach()
        return
    end

    -- World nameplates can restrict measurements on their descendants. The
    -- mask lives in screen space and only needs the public camera inputs.
    local screenHeight = Security.SafeNumber(UIParent:GetHeight())
    if not screenHeight or screenHeight <= 0 then
        self:Detach()
        return
    end

    local mounted = IsMounted and Security.SafeBoolean(IsMounted()) == true
    local height = BODY_HEIGHT * screenHeight / (zoom * self.halfFovTangent)
    if mounted then height = height * 1.3 end
    local width = height * (mounted and 0.8 or 0.45)
    local maskWidth, maskHeight = width * 1.9, height * 1.5
    if maskWidth < 1 or maskHeight < 1 then
        self:Detach()
        return
    end

    self:Place(maskWidth, maskHeight, -0.42 * height)
    if not self.applied then
        self.applied = self.style
        self.owner:Show()
        for _, layer in ipairs(self.style.textures) do
            layer.texture:AddMaskTexture(self.mask)
        end
    end
end

function PlayerMask:Update()
    if pcall(self.Sample, self) then return end
    self:SetStyle(nil)
    self.failed = true
end

function PlayerMask:SetStyle(style)
    if self.style == style or self.failed then return end
    local previous = self.style
    self:Detach()
    self.style = style
    if not style then
        self.frame:SetScript("OnUpdate", nil)
        return
    end
    if not previous then self:ReadFieldOfView() end
    self:Update()
    if not previous and self.style then
        self.frame:SetScript("OnUpdate", function() self:Update() end)
    end
end

function Glow.CreatePlayerMask(frame)
    if not (GetCameraZoom and UIParent and UIParent.CreateMaskTexture) then return end
    local owner = YUI.GUI2:CreateFrame(UIParent, { width = 1, height = 1, mouse = false, hidden = true })
    owner:SetPoint("CENTER", WorldFrame or UIParent, "CENTER", 0, 0)
    local ok, mask = pcall(owner.CreateMaskTexture, owner)
    if not ok or not mask then return end
    local path = YUI.Assets:Component("InteractionGlow", "player-cutout.tga")
    if not path or path == "" then return end
    local loaded, result = pcall(mask.SetTexture, mask, path, "CLAMPTOWHITE", "CLAMPTOWHITE")
    if not loaded or Security.SafeBoolean(result) == false then return end
    return setmetatable({ frame = frame, owner = owner, mask = mask, writes = 0 }, PlayerMask)
end
