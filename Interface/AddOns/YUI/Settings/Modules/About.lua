local YUI = _G.YUI
local S = YUI.Settings
local PAGE_ID = "core.about"
if S.modulesById and S.modulesById[PAGE_ID] then return end

local GUI2 = YUI.GUI2
local Assets = YUI.Assets
local LC = YUI.Locale:Get("Core")
local page

local function GetProductLogo(product)
    local logo = product.logo
    if not logo or logo == "" then logo = product.smallLogo end
    if not logo or logo == "" then return Assets:Core("images\\YUI-LOGO-300.png") end
    if logo:find("^Interface[\\/]") then return logo end
    if S.CelestialSeries then
        local icon = S.CelestialSeries:GetIcon(product.id, 128)
        if icon then return icon end
    end
    return Assets:Product(product.id, logo)
end

local function ShowArtwork(frame)
    frame.logo:SetTexture(frame.logoPath)
    frame.mountains:SetTexture(Assets:Core("images\\about-mountains.blp"))
end

local function HideArtwork(frame)
    frame.logo:SetTexture(nil)
    frame.mountains:SetTexture(nil)
end

local function AddRule(frame, offset)
    local rule = GUI2:CreateTexture(frame, { paintKey = "color.border.strong", layer = "ARTWORK" })
    rule:SetPoint("TOPLEFT", 0, -offset)
    rule:SetPoint("TOPRIGHT", 0, -offset)
    rule:SetHeight(GUI2:GetPixelSize(frame, 1, 1))
end

local function CreatePage(parent)
    local frame = GUI2:CreateFrame(parent)
    frame:Hide()
    frame.mountains = GUI2:CreateTexture(frame, { layer = "BACKGROUND" })
    frame.mountains:SetPoint("RIGHT", frame, "TOPRIGHT", 32, -92)
    frame.mountains:SetAlpha(0.82)
    frame.logo = GUI2:CreateTexture(frame, { layer = "ARTWORK", width = 84, height = 84 })
    frame.logo:SetPoint("LEFT", frame, "TOPLEFT", 0, -100)
    frame.title = GUI2:CreateText(frame, "", 28, "color.text.rewardHeading", "LEFT")
    frame.title:SetPoint("TOPLEFT", 100, -56)
    frame.brand = GUI2:CreateText(frame, "", "font.size.title", "color.text.primary", "LEFT")
    frame.brand:SetPoint("BOTTOMLEFT", frame.title, "BOTTOMRIGHT", 6, 2)
    frame.summary = GUI2:CreateText(frame, "", "font.size.lg", "color.text.primary", "LEFT")
    frame.summary:SetPoint("TOPLEFT", 100, -96)
    frame.details = GUI2:CreateText(frame, "", "font.size.md", "color.text.secondary", "LEFT")
    frame.details:SetPoint("TOPLEFT", frame.summary, "BOTTOMLEFT", 0, -10)

    AddRule(frame, 186)
    local heading = GUI2:CreateText(frame, LC["settings.about.resources"], "font.size.title", "color.text.rewardHeading", "LEFT")
    heading:SetPoint("TOPLEFT", 4, -218)
    local copy = GUI2.Form:CreateButton(frame, {
        text = LC["settings.about.copy_url"], width = 138, height = 32, contentAlign = "center",
        icon = GUI2:GetSettingsIcon("copy"), iconSize = 16, iconCrop = false, iconGap = 8, preserveIconColor = true,
        onClick = function()
            S:ShowCopyPopup(LC["settings.about.copy_url"], "https://ayanyui.com/")
        end,
    })
    copy:SetPoint("RIGHT", frame, "TOPRIGHT", -4, -246)
    S:ApplySolidHeaderButton(copy, "color.interaction.primary", "color.border.accent",
        "color.interaction.primaryHover", "color.interaction.primaryPressed")
    frame.description = GUI2:CreateText(frame, LC["settings.about.intro"], "font.size.lg", "color.text.primary", "LEFT")
    frame.description:SetPoint("TOPLEFT", 4, -252)
    frame.description:SetWordWrap(true)
    AddRule(frame, 306)
    local signature = GUI2:CreateText(frame, LC["settings.about.signature"], 18, "color.tooltip.city", "CENTER")
    signature:SetPoint("TOP", 0, -372)
    signature:SetShadowOffset(0, 0)
    signature:SetAlpha(0.92)

    frame:SetScript("OnShow", ShowArtwork)
    frame:SetScript("OnHide", HideArtwork)
    return frame
end

-- Settings clears the page container on product switches. Reuse its contents across all standalones.
local function RenderPage(parent, x, y, width)
    if not page then page = CreatePage(parent) end
    page:Hide()
    page:ClearAllPoints()
    page:SetParent(parent)
    page:SetPoint("TOPLEFT", x + 12, y)
    page:SetSize(width - 12, 432)
    page.description:SetWidth(width - 174)

    local product = YUI.Products[S.ActiveProductId]
    local title = YUI:GetProductTitle(product)
    local name, brand = title:match("^(.-)%s+(·%s+.+)$")
    page.logoPath = GetProductLogo(product)
    page.title:SetText(name or title)
    page.brand:SetText(brand or "")
    page.summary:SetText(YUI.Locale:Resolve("Core", "settings.about.summary." .. product.id) or YUI:GetProductNotes(product))
    local client = YUI.Locale:Resolve("Core", "settings.about.client." .. YUI.GameVersion) or YUI.GameVersion
    local author = YUI.Locale:Resolve("Core", "settings.about.author") or product.author
    page.details:SetText(string.format(LC["settings.about.byline"], client, author))
    local textWidth = math.max(page.title:GetStringWidth() + 6 + page.brand:GetStringWidth(),
        page.summary:GetStringWidth(), page.details:GetStringWidth())
    -- The transparent left quarter can sit behind the last part of the text.
    local artWidth = math.min(440, math.max(0, (width - textWidth - 88) / 0.75))
    page.mountains:SetSize(artWidth, artWidth / 2)
    page:Show()
    return width, page:GetHeight(), page
end

local function Render(parent)
    -- A compatible older embedded Core may own both the locale table and the media root.
    if not YUI.Locale:Resolve("Core", "settings.about.resources") then
        local product = YUI.Products[S.ActiveProductId]
        S:RenderConfig(parent, {
            { type = "header", label = YUI:GetProductTitle(product) },
            { type = "text", label = YUI:GetProductNotes(product), wrap = true },
            { type = "text", label = LC["settings.about.standalone_note"], wrap = true },
        })
        return
    end
    S:RenderConfig(parent, { { type = "custom", render = RenderPage } })
end

S:RegisterModule(LC["settings.modules.about"], "Interface\\Icons\\INV_Misc_Note_02", Render,
    { id = PAGE_ID, product = "core", scope = "core", standaloneOnly = true, titleKey = "settings.modules.about" })
