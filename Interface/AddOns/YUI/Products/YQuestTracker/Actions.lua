local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

local GUI = YUI.GUI2
local Security = YUI.API.Security
local Quest, System = YUI.API.Quest, YUI.API.System
local Event = YUI.Event

local Actions = {}
P.Actions = Actions

local menuSession, details, abandon, revealTimer, popupRequest
local linkedAPI, linkedCancel, linkedQuestID, linkedWaypoint, pendingLinkedQuestID
local NAVIGATION_OWNER = "YUI.YQuestTracker"
local menuOwners = setmetatable({}, { __mode = "k" })
local ABANDON = "ABANDON_QUEST"
local ABANDON_WITH_ITEMS = "ABANDON_QUEST_WITH_ITEMS"
local DETAIL_FRAME = "YUI_QuestTrackerDetails"
local DETAIL_MARGIN, DETAIL_GAP = 16, 12
local DETAIL_CHROME, DETAIL_MIN_HEIGHT = 62, 112
local DETAIL_MAX_HEIGHT_RATIO = 0.85
local DETAIL_TITLE_INSET = 5
local REWARD_ICON = {
    enabled = true, variant = "bare", size = 22, shape = "roundedSquare",
    border = "contour", zoom = 0.03, materialTint = true, animate = false,
}
local REWARD_TEXT_INSET, REWARD_ROW_GAP = REWARD_ICON.size + 6, 4
local REWARD_NEUTRAL_BORDER = { 1, 1, 1, 1 }
local REWARD_TEXT_COLOR = { 1, 0.96, 0.88 }
local REWARD_HEADING_COLOR = { 1, 0.88, 0.65 }
local REWARD_XP_COLOR = "|cffd8a8ff"
local min, max, ceil = math.min, math.max, math.ceil

local function Call(label, fn, ...)
    return Security.SafeCall("YQuestTracker." .. label, fn, ...)
end

local function Read(label, fn, ...)
    local ok, value = Call(label, fn, ...)
    if ok and not Security.IsSecretValue(value) then return value end
end

local function IsInLog(id)
    return Read("IsOnQuest", C_QuestLog.IsOnQuest, id) == true
end

local function GetQuest(id)
    if Security.IsSecretValue(id) or type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return end
    local quest = P:GetQuest(id)
    if quest and quest.id == id and IsInLog(id) then return quest end
    P:Notify("fallback.questMissing")
end

local function GameRuleAllows(rule)
    return rule ~= nil and Read("IsGameRuleActive", C_GameRules.IsGameRuleActive, rule) == false
end

local function CanOpenNativePanel()
    return not Security.InCombatLockdown()
        and Read("IsGamepadUIEnabled", InputUtil and InputUtil.IsGamepadUIEnabled) == false
end

local function CanOpenNativeMap()
    return CanOpenNativePanel()
        and GameRuleAllows(Enum.GameRule.WorldMapDisabled)
end

local function SelectLogRow(scroll, id)
    Call("ScrollToQuest", scroll.ScrollToQuest, scroll, id)
    Call("SelectLogRow", scroll.Contents.SelectButtonByQuestID, scroll.Contents, id)
end

local function RevealLogRow(scroll, id)
    local header = Read("GetHeaderIndexForQuest", C_QuestLog.GetHeaderIndexForQuest, id)
    if header then
        local info = Read("GetHeaderInfo", C_QuestLog.GetInfo, header)
        if type(info) == "table" and Security.CanAccessTable(info) and Security.SafeBoolean(info.isCollapsed) == true
            and Call("ExpandQuestHeader", ExpandQuestHeader, header) then
            revealTimer = C_Timer.NewTimer(0, function()
                revealTimer = nil
                if scroll:IsVisible() and IsInLog(id) and Read("GetSelectedQuest", C_QuestLog.GetSelectedQuest) == id then
                    SelectLogRow(scroll, id)
                end
            end)
        end
    end
    SelectLogRow(scroll, id)
end

local function StopReveal()
    if revealTimer then revealTimer:Cancel(); revealTimer = nil end
end

local function TryOpenNative(quest)
    if not CanOpenNativeMap() then return false end

    local mapID = quest.mapID
    if type(mapID) ~= "number" or mapID <= 0 then mapID = nil end
    -- WORLD_MAP_OPEN is synchronous on Forever. The native handler owns the map change.
    if not Call("OpenWorldMap", C_Map.OpenWorldMap, mapID) then return false end
    local map, log = WorldMapFrame, QuestMapFrame
    if not (map and map:IsVisible() and log) then return false end
    if mapID and map:GetMapID() ~= mapID then return false end

    -- Opening the log refreshes it. A retained details page can refocus the map
    -- during that refresh.
    local focusOK, focused = Call("GetFocusedQuestID", QuestMapFrame_GetFocusedQuestID)
    if not focusOK or Security.IsSecretValue(focused) then return false end
    if not log:IsVisible() and not focused and GameRuleAllows(Enum.GameRule.QuestLogPanelDisabled) then
        Call("OpenQuestLog", OpenQuestLog, mapID)
    end

    focusOK, focused = Call("GetFocusedQuestID", QuestMapFrame_GetFocusedQuestID)
    if not focusOK or Security.IsSecretValue(focused) or (focused and focused ~= quest.id)
        or not IsInLog(quest.id) then return false end
    if not Call("SetSelectedQuest", C_QuestLog.SetSelectedQuest, quest.id) then return false end

    if not (map:IsVisible() and (not mapID or map:GetMapID() == mapID) and log:IsVisible()
        and Read("GetSelectedQuest", C_QuestLog.GetSelectedQuest) == quest.id) then return false end
    if focused == quest.id and log.DetailsFrame and log.DetailsFrame:IsVisible() then return true end

    -- Reuse the log's focus and scroll affordances without changing map focus
    -- or constructing a pin. If its list is hidden (for example by another tab),
    -- show the clicked task in the independent details fallback.
    local scroll = QuestScrollFrame
    if not (scroll and scroll:IsVisible() and scroll.Contents) then return false end
    RevealLogRow(scroll, quest.id)
    if quest.navigable and EventRegistry then
        Call("PingQuestPin", EventRegistry.TriggerEvent, EventRegistry, "MapCanvas.PingQuestID", quest.id)
    end
    return true
end

local function DetailText(parent, template, size, outlined)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    local font = text:GetFont()
    if font then text:SetFont(font, size, outlined and "OUTLINE" or "") end
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    text:SetSpacing(3)
    if outlined then
        text:SetShadowColor(0, 0, 0, 0.45)
        text:SetShadowOffset(1, -1)
    else
        text:SetShadowOffset(0, 0)
    end
    return text
end

local function FinishDetailDrag(panel)
    if not panel.dragging then return end
    panel.dragging = nil
    panel:StopMovingOrSizing()
    panel:SetUserPlaced(false)
    local left, top = Security.SafeNumber(panel:GetLeft()), Security.SafeNumber(panel:GetTop())
    if left and top then
        local ratio = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
        panel.dragX = left * ratio - (UIParent:GetLeft() or 0)
        panel.dragY = UIParent:GetTop() - top * ratio
    end
end

local function HideDetailRewardTooltip(row)
    if not row then return end
    if details.rewardTooltipOwner == row then details.rewardTooltipOwner = nil end
    if GameTooltip and GameTooltip:IsOwned(row) then Security.HideTooltip(GameTooltip) end
end

local function TryShowDetailRewardTooltip(row, label, method, ...)
    if not method then return false end
    local tooltip = GameTooltip
    tooltip:SetOwner(row, "ANCHOR_RIGHT")
    if Read(label, method, tooltip, ...) == true then
        details.rewardTooltipOwner = row
        return true
    end
    HideDetailRewardTooltip(row)
    return false
end

local function ShowDetailRewardTooltip(row)
    local reward = row.rewardItem
    if not GameTooltip or not reward or not row:IsVisible() then return end
    if not IsInLog(reward.questID) then
        HideDetailRewardTooltip(row)
        return
    end
    local rewardType = reward.choice and "choice" or "reward"
    if TryShowDetailRewardTooltip(row, "QuestRewardTooltip", GameTooltip.SetQuestLogItem,
        rewardType, reward.rewardIndex, reward.questID) then return end
    if reward.itemID then
        TryShowDetailRewardTooltip(row, "QuestRewardItemTooltip", GameTooltip.SetItemByID, reward.itemID)
    end
end

local function CreateDetails()
    local panel = GUI:CreateFrame(UIParent, {
        name = DETAIL_FRAME, strata = "FULLSCREEN_DIALOG", mouse = true,
    })
    panel:Hide()
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:SetScript("OnHide", function(frame)
        HideDetailRewardTooltip(frame.rewardTooltipOwner)
        FinishDetailDrag(frame)
    end)

    local drag = GUI:CreateFrame(panel, { mouse = true, height = 22 })
    drag:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, 0)
    drag:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -42, 0)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function()
        if panel.dragging then return end
        panel:StartMoving()
        panel.dragging = true
    end)
    drag:SetScript("OnDragStop", function() FinishDetailDrag(panel) end)
    panel.dragHandle = drag

    local caption = DetailText(panel, "GameFontNormalSmall", 14)
    caption:SetPoint("CENTER", panel, "TOP", 0, -11)
    caption:SetJustifyH("CENTER")
    caption:SetWordWrap(false)
    caption:SetTextColor(1, 0.82, 0)
    caption:SetText(P:T("details.title"))
    local close = GUI:CreateButtonFrame(panel, {
        template = "UIPanelCloseButton", clicks = "LeftButtonUp", onClick = function() panel:Hide() end,
    })
    close:SetPoint("RIGHT", panel, "TOPRIGHT", -8, -11)
    -- The game's Escape binding closes the panel without a keyboard-capturing frame.
    if UISpecialFrames then table.insert(UISpecialFrames, DETAIL_FRAME) end

    local paperFill = GUI:CreateTexture(panel, { layer = "BACKGROUND", subLevel = 1 })
    paperFill:SetPoint("TOPLEFT", panel, "TOPLEFT", 7, -24)
    paperFill:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -7, 7)
    local paper = GUI:CreateTexture(panel, { layer = "BACKGROUND", subLevel = 2 })
    paper:SetAllPoints(paperFill)

    local scroll = GUI:CreateFrame(panel, { type = "ScrollFrame", template = "UIPanelScrollFrameTemplate", mouseWheel = true })
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, -44)
    scroll:SetClipsChildren(true)
    scroll:HookScript("OnVerticalScroll", function() HideDetailRewardTooltip(panel.rewardTooltipOwner) end)
    local content = GUI:CreateFrame(scroll, { width = 1, height = 1 })
    scroll:SetScrollChild(content)
    panel.paperFill, panel.paper, panel.scroll, panel.content = paperFill, paper, scroll, content
    panel.questTitle = DetailText(content, "QuestTitleFont", 17)
    panel.status = DetailText(content, "QuestFontNormalSmall", 13)
    panel.summary = DetailText(content, "QuestFontNormalSmall", 14)
    panel.description = DetailText(content, "QuestFont", 14)
    panel.objectivesTitle = DetailText(content, "QuestTitleFont", 14)
    panel.objectives = DetailText(content, "QuestFontNormalSmall", 13)
    panel.rewardsTitle = DetailText(content, "QuestTitleFont", 14, true)
    panel.rewardsChoice = DetailText(content, "QuestFontNormalSmall", 14, true)
    panel.rewardsTitle:SetTextColor(REWARD_HEADING_COLOR[1], REWARD_HEADING_COLOR[2], REWARD_HEADING_COLOR[3])
    panel.rewardsChoice:SetTextColor(REWARD_HEADING_COLOR[1], REWARD_HEADING_COLOR[2], REWARD_HEADING_COLOR[3])
    panel.rewardRows = {}
    GUI.WindowAppearance:Register(panel, {
        themeProvider = function() return "native" end,
        role = "helper", noTopBar = true, nativeBorderOverflow = true,
    })
    return panel
end

local function LayoutDetailText(text, content, value, width, offset, gap)
    text:SetShown(value ~= nil and value ~= "")
    if not text:IsShown() then return offset end
    text:SetWidth(width)
    text:SetText(value)
    text:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -offset)
    return offset + ceil(text:GetStringHeight()) + gap
end

local function ReadDetailItemQualityColor(quality)
    local itemAPI = YUI.API.Item
    if quality == nil or not (itemAPI and itemAPI.GetQualityColor) then return end
    local ok, r, g, b = Call("QuestDetailItemQuality", itemAPI.GetQualityColor, quality)
    if not ok then return end
    r, g, b = Security.SafeNumber(r), Security.SafeNumber(g), Security.SafeNumber(b)
    if r and r >= 0 and r <= 1 and g and g >= 0 and g <= 1 and b and b >= 0 and b <= 1 then
        return { r, g, b }
    end
end

local function TintDetailItemName(name, color)
    local r, g, b = color[1], color[2], color[3]
    -- Lift dark quality hues so the glyph fill stays distinct from its outline.
    local brightness = r * 0.2126 + g * 0.7152 + b * 0.0722
    local white = brightness < 0.62 and (0.62 - brightness) / (1 - brightness) or 0
    local scale = 1 - white
    return ("|cff%02x%02x%02x%s|r"):format(
        math.floor((r * scale + white) * 255 + 0.5),
        math.floor((g * scale + white) * 255 + 0.5),
        math.floor((b * scale + white) * 255 + 0.5), name)
end

local function GetDetailRewardRow(index)
    local row = details.rewardRows[index]
    if row then return row end
    row = GUI:CreateFrame(details.content)
    row:SetScript("OnEnter", ShowDetailRewardTooltip)
    row:SetScript("OnLeave", HideDetailRewardTooltip)
    row:SetScript("OnHide", HideDetailRewardTooltip)
    row.label = DetailText(row, "QuestFontNormalSmall", 14, true)
    row.label:SetTextColor(REWARD_TEXT_COLOR[1], REWARD_TEXT_COLOR[2], REWARD_TEXT_COLOR[3])
    row.label:SetPoint("LEFT", row, "LEFT", REWARD_TEXT_INSET, 0)
    row.label:SetJustifyV("MIDDLE")
    row.icon = GUI:CreateIconSlot(row, REWARD_ICON)
    row.icon:SetPoint("LEFT", row, "LEFT", 0, 0)
    local shadow = GUI:CreateShapeShadow(row.icon)
    GUI:ApplyShapeShadow(shadow, REWARD_ICON, { anchor = row.icon, width = REWARD_ICON.size, height = REWARD_ICON.size })
    details.rewardRows[index] = row
    return row
end

local function LayoutDetailRewardRow(row, offset, width, icon, color, item)
    row.label:SetWidth(max(1, width - REWARD_TEXT_INSET))
    local height = max(REWARD_ICON.size, ceil(row.label:GetStringHeight()))
    row:SetSize(width, height)
    row:SetPoint("TOPLEFT", details.content, "TOPLEFT", 0, -offset)
    if icon then
        row.icon:SetIcon(icon)
        row.icon:SetIconBorderColor(color or REWARD_NEUTRAL_BORDER)
    end
    row.icon:SetShown(icon ~= nil)
    row.rewardItem = item
    row:EnableMouse(item ~= nil)
    row:Show()
    return height + REWARD_ROW_GAP
end

local function DetailRewardAmount(amount)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(amount) or tostring(amount)
end

local function LayoutDetailRewards(questID, width, offset)
    local rewards = P.Data:ReadQuestRewards(questID)
    local index, choices = 0, false
    if rewards and #rewards > 0 then
        offset = LayoutDetailText(details.rewardsTitle, details.content, P:T("reward.title"), width, offset + 5, 5)
        for _, reward in ipairs(rewards) do
            if reward.choice and not choices then
                offset = LayoutDetailText(details.rewardsChoice, details.content, P:T("reward.choice"),
                    width, offset + (index > 0 and 4 or 0), REWARD_ROW_GAP)
                choices = true
            end
            local value = reward.text
            local color = ReadDetailItemQualityColor(reward.quality)
            if reward.xp then
                value = REWARD_XP_COLOR .. DetailRewardAmount(reward.xp) .. "|r"
                    .. P.Data:FormatRewardXPPercent(reward.percent)
            elseif reward.money then
                -- Keep native denominations and align their inline textures to the reward text.
                value = value:gsub("(|TInterface\\MoneyFrame\\UI%-%a+Icon):[^|]*|t", "%1:12:12:2:-1|t")
            elseif color then
                value = TintDetailItemName(value, color)
            end
            if reward.quantity then value = ("%s ×%d"):format(value, reward.quantity) end
            index = index + 1
            local row = GetDetailRewardRow(index)
            row.label:SetText(value)
            offset = offset + LayoutDetailRewardRow(row, offset, width, reward.icon, color,
                reward.rewardIndex and reward or nil)
        end
    else
        details.rewardsTitle:Hide()
    end
    if not choices then details.rewardsChoice:Hide() end
    for i = index + 1, #details.rewardRows do
        local row = details.rewardRows[i]
        row.rewardItem = nil
        row:Hide()
    end
    return offset
end

local function DetailPlacement(owner, screenWidth, screenHeight)
    local view = P.View
    local anchor = view and view:GetFrame() or owner
    local scale = UIParent:GetEffectiveScale()
    local width = min(356, screenWidth - DETAIL_MARGIN * 2)
    local heightLimit = min(screenHeight - DETAIL_MARGIN * 2, max(DETAIL_MIN_HEIGHT, math.floor(screenHeight * DETAIL_MAX_HEIGHT_RATIO)))
    if details.dragX and details.dragY then return width, details.dragX, details.dragY, heightLimit end
    local row = owner or anchor
    local top = row and Security.SafeNumber(row:GetTop())
    local screenTop = UIParent:GetTop()
    local y = top and (screenTop - top * row:GetEffectiveScale() / scale) or screenHeight * 0.18
    local left = anchor and Security.SafeNumber(anchor:GetLeft())
    local right = anchor and Security.SafeNumber(anchor:GetRight())
    if not left or not right then return width, (screenWidth - width) / 2, y, heightLimit end

    local ratio, origin = anchor:GetEffectiveScale() / scale, UIParent:GetLeft() or 0
    left, right = left * ratio - origin, right * ratio - origin
    local leftSpace = left - DETAIL_GAP - DETAIL_MARGIN
    local rightSpace = screenWidth - right - DETAIL_GAP - DETAIL_MARGIN
    local onLeft = leftSpace >= rightSpace
    local sideSpace = max(leftSpace, rightSpace)
    if sideSpace >= min(width, 248) then
        width = min(width, sideSpace)
        return width, onLeft and left - DETAIL_GAP - width or right + DETAIL_GAP, y, heightLimit
    end

    local anchorTop = Security.SafeNumber(anchor:GetTop())
    if anchorTop and view and view.GetMoverBounds then
        local _, height, _, centerOffset = view:GetMoverBounds()
        local center = screenTop - anchorTop * ratio + (anchor:GetHeight() / 2 - centerOffset) * ratio
        local above = center - height * ratio / 2 - DETAIL_GAP
        local below = center + height * ratio / 2 + DETAIL_GAP
        local topSpace, bottomSpace = above - DETAIL_MARGIN, screenHeight - below - DETAIL_MARGIN
        local placeAbove = topSpace >= bottomSpace
        if max(topSpace, bottomSpace) >= DETAIL_MIN_HEIGHT then
            return width, (left + right - width) / 2, placeAbove and above or below, heightLimit, placeAbove
        end
        y = placeAbove and DETAIL_MARGIN or screenHeight
    end
    return width, onLeft and left - DETAIL_GAP - width or right + DETAIL_GAP, y, heightLimit
end

local function ShowDetails(quest, owner)
    if not details then details = CreateDetails() end
    if owner and GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end

    local atlas = Read("QuestDetailParchment", QuestTextContrast and QuestTextContrast.GetDefaultBackgroundAtlas)
    if type(atlas) ~= "string" then atlas = "QuestBG-Parchment" end
    local atlasInfo = Read("QuestDetailParchmentInfo", C_Texture and C_Texture.GetAtlasInfo, atlas)
    local hasPaper = type(atlasInfo) == "table"
    local lightText = Read("QuestDetailTextContrast", QuestTextContrast and QuestTextContrast.UseLightText) == true
    if lightText then details.paperFill:SetColorTexture(0.16, 0.13, 0.11, 1)
    else details.paperFill:SetColorTexture(0.89, 0.79, 0.59, 1) end
    if hasPaper then details.paper:SetAtlas(atlas, false) end
    details.paper:SetShown(hasPaper)
    local ink, heading = { 0.18, 0.12, 0.07 }, { 0.28, 0.15, 0.07 }
    if GetMaterialTextColors then ink, heading = GetMaterialTextColors(lightText and "Stone" or "Parchment") end
    local completedColor = lightText and "|cff8ada96" or "|cff23532a"
    local failedColor = lightText and "|cffffa18f" or "|cff8d281c"
    details.questTitle:SetTextColor(heading[1], heading[2], heading[3])
    details.objectivesTitle:SetTextColor(heading[1], heading[2], heading[3])
    details.summary:SetTextColor(ink[1], ink[2], ink[3])
    details.description:SetTextColor(ink[1], ink[2], ink[3])
    details.objectives:SetTextColor(ink[1], ink[2], ink[3])

    local title = P.Model.QuestTitle(quest)
    local eliteAtlas = P.QuestTypeAtlas.elite
    if quest.elite and P:GetConfig().showQuestTypeIcons and CreateAtlasMarkup
        and C_Texture and C_Texture.GetAtlasInfo(eliteAtlas) then
        title = title .. " " .. CreateAtlasMarkup(eliteAtlas, 14, 14)
    end
    local status = quest.ready and (completedColor .. P:T("state.ready") .. "|r")
        or quest.failed and (failedColor .. P:T("state.failed") .. "|r") or nil
    local description, summary = P.Data:ReadQuestText(quest.id)
    local objectives = {}
    for _, objective in ipairs(quest.objectives or {}) do
        local text = type(objective) == "table" and objective.text or objective
        if type(text) == "string" and text ~= "" then
            local finished = type(objective) == "table" and objective.finished
            objectives[#objectives + 1] = finished and (completedColor .. text .. "|r") or text
        end
    end

    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    local width, x, y, heightLimit, placeAbove = DetailPlacement(owner, screenWidth, screenHeight)
    local textWidth = width - 61
    local content = details.content
    local offset = LayoutDetailText(details.questTitle, content, title, textWidth, DETAIL_TITLE_INSET, 8)
    offset = LayoutDetailText(details.status, content, status, textWidth, offset, 8)
    offset = LayoutDetailText(details.summary, content, summary, textWidth, offset, 10)
    if #objectives > 0 then
        offset = LayoutDetailText(details.objectivesTitle, content, QUEST_OBJECTIVES or P:T("details.objectives"), textWidth, offset, 5)
        offset = LayoutDetailText(details.objectives, content, table.concat(objectives, "\n"), textWidth, offset, 12)
    else
        details.objectivesTitle:Hide()
        details.objectives:Hide()
    end
    offset = LayoutDetailText(details.description, content, description, textWidth, offset, 3)
    offset = LayoutDetailRewards(quest.id, textWidth, offset)
    local height = min(heightLimit, max(DETAIL_MIN_HEIGHT, offset + DETAIL_CHROME))
    details:SetSize(width, height)
    details:ClearAllPoints()
    x = max(DETAIL_MARGIN, min(screenWidth - width - DETAIL_MARGIN, x))
    y = max(DETAIL_MARGIN, min(screenHeight - height - DETAIL_MARGIN, placeAbove and y - height or y))
    details:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
    details.scroll:SetSize(textWidth, height - DETAIL_CHROME)
    content:SetSize(textWidth, max(offset, 1))
    details.scroll:SetVerticalScroll(0)
    details:Show()
end

local function OpenQuest(id, owner, detailsOnly)
    if details then details:Hide() end
    local quest = GetQuest(id)
    if not quest then return false end
    if not detailsOnly then
        if TryOpenNative(quest) then return true end
        quest = GetQuest(id)
        if not quest then return false end
    end
    ShowDetails(quest, owner)
    if not detailsOnly and not Security.InCombatLockdown() then P:Notify("fallback.questDetails") end
    return true
end

function Actions:Open(id, owner, detailsOnly)
    StopReveal()
    self:CloseMenu()
    return OpenQuest(id, owner, detailsOnly)
end

function Actions:OpenDetails(id, owner)
    return self:Open(id, owner, true)
end

local function IsVisible(frame)
    return frame and Read("QuestPopupPanelVisible", frame.IsVisible, frame) == true
end

local function FinishQuestPopup(request)
    if not IsVisible(_G.QuestFrame) or Read("QuestPopupDialogID", _G.GetQuestID) ~= request.id then return false end
    if request.kind == "OFFER" then
        if not IsVisible(_G.QuestFrameDetailPanel) then return false end
    elseif not (IsVisible(_G.QuestFrameProgressPanel) or IsVisible(_G.QuestFrameRewardPanel)) then
        return false
    end

    if P.Data:IsQuestPopupCurrent(request.id, request.kind) then
        Call("RemoveQuestPopup", _G.RemoveAutoQuestPopUp, request.id)
    end
    return true
end

function Actions:OpenQuestPopup(id, kind)
    if not P.active or not P.snapshotReadable or Security.InCombatLockdown() then return false end
    popupRequest = nil
    if not P.Data:IsQuestPopupCurrent(id, kind) then
        P:RequestRefresh()
        return false
    end

    -- Only the tracker row's left click opens the native dialog. Its events can arrive later.
    local request = { id = id, kind = kind, opening = true }
    popupRequest = request
    local show = _G.ShowQuestOffer
    if kind == "COMPLETE" then show = _G.ShowQuestComplete end
    local ok = Call("OpenQuestPopup", show, id)
    request.opening = nil
    if not ok or (not Security.InCombatLockdown() and FinishQuestPopup(request)) then popupRequest = nil end
    P:RequestRefresh()
    return ok
end

function Actions:ObserveQuestPopupDialog(event)
    local request = popupRequest
    if not request then return end
    if event == "PLAYER_ENTERING_WORLD" or (event == "QUEST_FINISHED" and not request.opening) then
        popupRequest = nil
    elseif event == "QUEST_DETAIL" or event == "QUEST_PROGRESS" or event == "QUEST_COMPLETE" then
        local offer = event == "QUEST_DETAIL"
        if offer == (request.kind == "OFFER") and Read("QuestPopupDialogID", _G.GetQuestID) == request.id then
            request.observed = true
        elseif not request.opening then
            popupRequest = nil
        end
    end
end

-- Called before the coalesced snapshot read, after the native dialog event handlers.
function Actions:ConfirmQuestPopup()
    local request = popupRequest
    if not (request and request.observed and not request.opening) then return end
    popupRequest = nil
    if P.active and not Security.InCombatLockdown() then FinishQuestPopup(request) end
end

local function GetLinkedAPI()
    local addon = _G.Polestar
    local nav = type(addon) == "table" and addon.Nav
    local api = type(nav) == "table" and nav.API
    if type(api) == "table" and api.version == 1 and type(api.Navigate) == "function"
        and type(api.Cancel) == "function" and type(api.Active) == "function" then return api end
end

local function GetGuideActions()
    local addon = _G.Polestar
    if type(addon) ~= "table" then return end
    local start = type(addon.Lookup) == "table" and addon.Lookup.Guide
    if type(start) ~= "function" or type(addon.Hidden) ~= "function" or type(addon.GamepadUI) ~= "function"
        or type(addon.Get) ~= "function" then return end
    if Read("GuideHidden", addon.Hidden) ~= false or Read("GuideGamepad", addon.GamepadUI) ~= false
        or Read("GuideEnabled", addon.Get, "lookup.enabled") ~= true then return end
    local picker = type(addon.UI) == "table" and addon.UI.Picker
    local search = type(picker) == "table" and picker.ShowQuest
    return start, type(search) == "function" and search or nil
end

local function GuideMenuLabel()
    local label = P:T("menu.useGuide")
    local texture = System and Read("GuideIcon", System.GetAddOnMetadata, "Polestar", "IconTexture")
    if type(texture) == "string" and texture ~= "" then
        return ("%s |T%s:16:16|t"):format(label, texture)
    end
    return label
end

local function StartQuestGuide(id)
    local start, search = GetGuideActions()
    if not start then
        P:Notify("fallback.guideUnavailable")
        return
    end
    if not GetQuest(id) then return end

    local ok, guide, reason = Call("StartQuestGuide", start, "quest", id)
    if not ok or Security.IsSecretValue(guide) or Security.IsSecretValue(reason) then
        P:Notify("fallback.guideUnavailable")
        return
    end
    if guide then return end

    local tabsFull = reason == "tabs"
    if tabsFull then P:Notify("fallback.guideTabsFull") end
    local found = search and Read("ShowQuestInGuides", search, id) == true
    if not found and not tabsFull then P:Notify("fallback.guideUnavailable") end
end

local function ReadLinkedOwner(api)
    local ok, active, owner = Call("LinkedNavigationActive", api.Active)
    if ok and type(active) == "boolean" and not Security.IsSecretValue(active) and not Security.IsSecretValue(owner) then
        return active, owner
    end
end

function Actions:GetLinkedNavigationID()
    if not linkedQuestID then return end
    local active, owner = ReadLinkedOwner(linkedAPI)
    if active == nil then return nil, false end
    return active and owner == NAVIGATION_OWNER and linkedQuestID or nil, true
end

function Actions:ClearLinkedNavigation()
    linkedQuestID, linkedWaypoint, pendingLinkedQuestID = nil, nil, nil
    if not linkedAPI or Security.InCombatLockdown() then return end
    local cancel = linkedCancel
    linkedAPI, linkedCancel = nil, nil
    return Read("CancelLinkedNavigation", cancel, NAVIGATION_OWNER) == true
end

local function SetLinkedNavigation(quest, api)
    local point = quest.waypoint
    if not point or not api then return false end
    local cancel = api.Cancel
    if Read("SetLinkedNavigation", api.Navigate, NAVIGATION_OWNER, point.mapID, point.x, point.y, quest.title) == true then
        linkedAPI, linkedCancel, linkedQuestID, linkedWaypoint = api, cancel, quest.id, point
        return true
    end
    return false
end

local function StartLinkedNavigation(quest, deferred)
    local api = GetLinkedAPI()
    if deferred and api then
        -- A native quest click during combat cannot authorize replacing a later route.
        local active, owner = ReadLinkedOwner(api)
        if active == nil or (active and (owner ~= NAVIGATION_OWNER or api ~= linkedAPI)) then api = nil end
    end
    if not SetLinkedNavigation(quest, api) then
        Actions:ClearLinkedNavigation()
    end
end

local function FallBackToNative(snapshot, questID)
    if not Actions:ClearLinkedNavigation() then return end
    -- Recheck after release, since the provider may resume a mirrored native route.
    local superTrack = C_SuperTrack
    local ok, current = Call("GetSuperTrackedQuestID", superTrack.GetSuperTrackedQuestID)
    if not ok or Security.IsSecretValue(current) then return end
    if type(current) == "number" and current > 0 then
        snapshot.navigation = current
    elseif current == nil or current == 0 then
        snapshot.navigation = nil
        if Read("IsSuperTrackingAnything", superTrack.IsSuperTrackingAnything) == false and IsInLog(questID)
            and Call("SetSuperTrackedQuestID", superTrack.SetSuperTrackedQuestID, questID)
            and Read("GetSuperTrackedQuestID", superTrack.GetSuperTrackedQuestID) == questID then
            snapshot.navigation = questID
        end
    end
end

local function RefreshLinkedNavigation(snapshot, quest)
    if Security.InCombatLockdown() then return end
    local api, point = GetLinkedAPI(), quest.waypoint
    if api == linkedAPI and point then
        if point.mapID == linkedWaypoint.mapID and point.x == linkedWaypoint.x and point.y == linkedWaypoint.y then return end
        local active, owner = ReadLinkedOwner(api)
        if active ~= nil and (not active or owner ~= NAVIGATION_OWNER or SetLinkedNavigation(quest, api)) then return end
    end
    FallBackToNative(snapshot, quest.id)
end

function Actions:HasLinkedNavigation()
    return pendingLinkedQuestID ~= nil or self:GetLinkedNavigationID() ~= nil
end

function Actions:ResolveNavigation(snapshot, enabled, fresh)
    local native = snapshot.navigation
    if pendingLinkedQuestID then
        if not enabled then
            self:ClearLinkedNavigation()
        elseif fresh then
            local quest = snapshot.byID[pendingLinkedQuestID]
            if native ~= pendingLinkedQuestID or not quest then
                self:ClearLinkedNavigation()
            elseif not Security.InCombatLockdown() then
                pendingLinkedQuestID = nil
                StartLinkedNavigation(quest, true)
            end
        end
    elseif linkedAPI then
        local quest = linkedQuestID and snapshot.byID[linkedQuestID]
        if not linkedQuestID or (fresh and (not quest or (native and native ~= linkedQuestID))) then
            self:ClearLinkedNavigation()
        elseif not enabled then
            if not Security.InCombatLockdown() then FallBackToNative(snapshot, linkedQuestID) end
        elseif fresh then
            RefreshLinkedNavigation(snapshot, quest)
        end
    end
    if snapshot.navigation or not enabled then return snapshot.navigation end
    local current, readable = self:GetLinkedNavigationID()
    if readable == false and fresh and not Security.InCombatLockdown() then
        FallBackToNative(snapshot, linkedQuestID)
        return snapshot.navigation
    end
    return current
end

function Actions:ToggleNavigation(id)
    local quest = GetQuest(id)
    if not quest then return false end
    local ok, current = Call("GetSuperTrackedQuestID", C_SuperTrack.GetSuperTrackedQuestID)
    if not ok or Security.IsSecretValue(current) then
        P:Notify("fallback.actionFailed")
        return false
    end

    -- A linked provider can mirror its route to the native user-waypoint channel.
    if (current == nil or current == 0) and self:GetLinkedNavigationID() == id then
        self:ClearLinkedNavigation()
        if P.snapshot then P.snapshot.navigation = nil end
        P:RequestRefresh()
        return true
    end

    -- Native super tracking selects a quest by ID even when no waypoint is available.
    local start = current ~= id
    if Call("SetSuperTrackedQuestID", C_SuperTrack.SetSuperTrackedQuestID, start and id or 0) then
        P:RequestRefresh()
        local readOK, tracked = Call("GetSuperTrackedQuestID", C_SuperTrack.GetSuperTrackedQuestID)
        if readOK and not Security.IsSecretValue(tracked) and (tracked == id) == start then
            -- Preserve the confirmed selection if quest data is temporarily unreadable.
            if P.snapshot then P.snapshot.navigation = type(tracked) == "number" and tracked > 0 and tracked or nil end
            if start and P:GetConfig().linkNavigation then
                if Security.InCombatLockdown() then
                    linkedQuestID, linkedWaypoint, pendingLinkedQuestID = nil, nil, id
                else
                    pendingLinkedQuestID = nil
                    StartLinkedNavigation(quest)
                end
            else
                self:ClearLinkedNavigation()
            end
            return true
        end
    end
    P:Notify("fallback.actionFailed")
    return false
end

local function GetWatched(id)
    local ok, watchType = Call("GetQuestWatchType", C_QuestLog.GetQuestWatchType, id)
    if ok and not Security.IsSecretValue(watchType) then return watchType ~= nil end
end

function Actions:ToggleWatch(id)
    if not GetQuest(id) then return false end
    if Security.InCombatLockdown() then
        P:Notify("fallback.questRestricted")
        return false
    end
    local watched = GetWatched(id)
    if watched == true and Read("CanRemoveQuestWatch", QuestUtil.CanRemoveQuestWatch) ~= true then
        P:Notify("fallback.questRestricted")
        return false
    end
    if watched ~= nil then
        local label = watched and "RemoveQuestWatch" or "AddQuestWatch"
        local ok, changed = Call(label, C_QuestLog[label], id)
        if ok and Security.SafeBoolean(changed) == true then
            P:RequestRefresh()
            if GetWatched(id) == (not watched) then return true end
        end
    end
    P:Notify("fallback.questWatchFailed")
    return false
end

local function CanAbandon(id)
    return Read("CanAbandonQuest", C_QuestLog.CanAbandonQuest, id) == true
        and Read("IsQuestDisabledForSession", C_QuestLog.IsQuestDisabledForSession, id) == false
end

local function ReleaseAbandon(pending)
    abandon = nil
    PopupEventManager:UnregisterCallback("PopupClosed", pending)
    Event:OffOwner(pending)
end

local function CloseAbandon()
    local pending = abandon
    if not pending then return end
    ReleaseAbandon(pending)
    if StaticPopup_FindVisible(pending.which) == pending.dialog then
        StaticPopup_Hide(pending.which)
    end
end

local function OnAbandonClosed(pending, dialog)
    if pending ~= abandon or dialog ~= pending.dialog then return end
    ReleaseAbandon(pending)
    if not IsInLog(pending.id) then P:RequestRefresh() end
end

local function ValidateAbandon()
    local pending = abandon
    if not pending then return end
    if not CanOpenNativePanel() or not IsInLog(pending.id) or not CanAbandon(pending.id)
        or Read("GetAbandonQuest", C_QuestLog.GetAbandonQuest) ~= pending.id then
        CloseAbandon()
        P:RequestRefresh()
    end
end

local function OpenAbandon(id)
    local quest = GetQuest(id)
    if not quest then return false end
    if not CanOpenNativePanel() then
        P:Notify("fallback.questRestricted")
        return false
    end
    if not quest.canAbandon or not CanAbandon(id)
        or StaticPopup_FindVisible(ABANDON) or StaticPopup_FindVisible(ABANDON_WITH_ITEMS) then
        P:Notify("fallback.actionFailed")
        return false
    end

    -- This entry stages the quest by ID, restores selection, and chooses the
    -- native confirmation variant that warns about losing quest items.
    local ok = Call("AbandonConfirmation", QuestMapQuestOptions_AbandonQuest, id)
    local which = ABANDON_WITH_ITEMS
    local dialog = StaticPopup_FindVisible(which)
    if not dialog then
        which = ABANDON
        dialog = StaticPopup_FindVisible(which)
    end
    if not ok or not dialog or Read("GetAbandonQuest", C_QuestLog.GetAbandonQuest) ~= id then
        if dialog then StaticPopup_Hide(which) end
        P:Notify("fallback.actionFailed")
        return false
    end

    local pending = { id = id, dialog = dialog, which = which }
    abandon = pending
    PopupEventManager:RegisterCallback("PopupClosed", OnAbandonClosed, pending)
    Event:On("QUEST_LOG_UPDATE", ValidateAbandon, pending)
    Event:On("QUEST_REMOVED", ValidateAbandon, pending)
    Event:On("PLAYER_REGEN_DISABLED", ValidateAbandon, pending)
    Event:On("INPUT_DEVICE_INTERFACE_TRANSITION", CloseAbandon, pending)
    ValidateAbandon()
    return abandon == pending
end

local function OnMenuAction(session, action)
    if session ~= menuSession or not session.owner:IsVisible() then return end
    local id = session.id
    if action == "pin" then
        if GetQuest(id) then P:TogglePin(id) end
    elseif action == "watch" then
        Actions:ToggleWatch(id)
    elseif action == "details" then
        -- The menu processes the click response after this callback returns.
        StopReveal()
        OpenQuest(id, session.owner, true)
    elseif action == "abandon" then
        OpenAbandon(id)
    elseif action == "useGuide" then
        StartQuestGuide(id)
    elseif action == "share" and Quest and GetQuest(id) then
        local ok, reason = Quest.Share(id)
        if not ok then
            P:Notify(reason == "group-required" and "fallback.shareRequiresGroup" or "fallback.actionFailed")
        end
    end
end

local function ShowRowMenu(session, build)
    local owner = session.owner
    if not menuOwners[owner] then
        menuOwners[owner] = true
        owner:HookScript("OnHide", function(frame)
            if menuSession and menuSession.owner == frame then Actions:CloseMenu() end
        end)
    end
    local menu = MenuUtil.CreateContextMenu(owner, build)
    if not menu then return false end
    session.menu, menuSession = menu, session
    menu:SetClosedCallback(function()
        if menuSession == session then menuSession = nil end
    end)
    return true
end

function Actions:OpenMenu(owner, id)
    self:CloseMenu()
    if not owner or not owner:IsVisible() or not MenuUtil or not MenuUtil.CreateContextMenu then return false end
    local quest = GetQuest(id)
    if not quest then return false end

    local pinned = P:GetState().pinned
    local watched = GetWatched(id)
    if watched == nil then watched = quest.watched end
    local canAbandon = quest.canAbandon and CanAbandon(id) and CanOpenNativePanel()
    local session = { owner = owner, id = id }
    return ShowRowMenu(session, function(_, root)
        root:SetTag("MENU_YUI_QUEST_TRACKER")
        root:CreateTitle(quest.title)
        root:CreateButton(P:T(pinned[id] and "menu.unpin" or "menu.pin"), function() OnMenuAction(session, "pin") end)
        root:CreateButton(P:T(watched and "menu.unwatch" or "menu.watch"), function() OnMenuAction(session, "watch") end)
        root:CreateButton(P:T("menu.openDetails"), function() OnMenuAction(session, "details") end)
        if GetGuideActions() then
            root:CreateButton(GuideMenuLabel(), function() OnMenuAction(session, "useGuide") end)
        end
        root:CreateButton(P:T("menu.share"), function() OnMenuAction(session, "share") end)
            :SetEnabled(Quest ~= nil and Quest.IsShareable(id))
        root:CreateDivider()
        local abandonLabel = P:T("menu.abandon")
        if canAbandon and RED_FONT_COLOR then abandonLabel = RED_FONT_COLOR:WrapTextInColorCode(abandonLabel) end
        root:CreateButton(abandonLabel, function() OnMenuAction(session, "abandon") end):SetEnabled(canAbandon == true)
    end)
end

function Actions:OpenRecipeMenu(owner, recipe)
    self:CloseMenu()
    if not owner:IsVisible() or not MenuUtil or not MenuUtil.CreateContextMenu then return false end
    local session = { owner = owner }
    local function CurrentRecipe()
        local entry = owner.entry
        if menuSession == session and owner:IsVisible() and entry and entry.key == recipe.key then return entry end
    end
    return ShowRowMenu(session, function(_, root)
        root:SetTag("MENU_YUI_PROFESSIONS_TRACKER")
        root:CreateTitle(recipe.title)
        if not recipe.isRecraft then
            root:CreateButton(_G.PROFESSIONS_TRACKING_VIEW_RECIPE or P:T("menu.openRecipe"), function()
                local entry = CurrentRecipe()
                if entry then P.Recipes:Open(entry) end
            end)
        end
        root:CreateButton(_G.PROFESSIONS_UNTRACK_RECIPE or P:T("menu.unwatch"), function()
            local entry = CurrentRecipe()
            if entry then P.Recipes:Untrack(entry) end
        end)
    end)
end

function Actions:Stop()
    popupRequest = nil
    StopReveal()
    self:CloseMenu()
    if details then
        details:Hide()
        details.dragX, details.dragY = nil, nil
    end
    CloseAbandon()
    self:ClearLinkedNavigation()
end

function Actions:CloseMenu()
    if not menuSession then return end
    local menu = menuSession.menu
    menuSession = nil
    menu:Close()
end

function Actions:ReleaseRow(row)
    if menuSession and menuSession.owner.questRow == row then self:CloseMenu() end
end
