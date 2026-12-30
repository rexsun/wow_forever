"""Reapply the pack's local patches to upstream addon files after an update.

    uv run python tools/apply_addon_patches.py          # apply, idempotent
    uv run python tools/apply_addon_patches.py --check  # report only; exit 1 if unpatched

A patch whose expected text is missing fails loudly: upstream changed, so review it
rather than leave a file half patched. No file is written unless every patch applies.
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass
from pathlib import Path

ADDONS = Path(__file__).resolve().parents[1] / "AddOns"
LSM_PREFIX = 'LSM:Register("font", " |cFFFF00FFY|r|cFFFF6666U|r|cFFFF9900I|r |CFFBA55D3'
# YHUD stores a group's icon order as a per-spec override whenever it differs from Blizzard's
# Cooldown Manager, and reapplies it after every sync, so a reorder in Blizzard's settings never
# reached the HUD. Blizzard icons of one category keep the slots they hold in a group (other
# icons stay put) and are re-sorted into Blizzard's order there, both when the order is saved
# and whenever it is restored.
YHUD_NATIVE_ORDER_HELPER = """-- Local patch of this pack: Blizzard's Cooldown Manager order wins for its own icons.
local function SortOfficialMembersByNative(content, members)
    local entries = type(content) == "table" and content.entries or {}
    local monitors = type(content) == "table" and content.monitors or {}
    local slotsByCategory, rowsByCategory = {}, {}
    for index = 1, #members do
        local monitor = monitors[members[index]]
        local entry = type(monitor) == "table" and entries[monitor.entryKey] or nil
        local category = IsOfficialEntry(entry) and entry.officialCategory or nil
        if category then
            local slots = slotsByCategory[category]
            if not slots then
                slots = {}
                slotsByCategory[category] = slots
                rowsByCategory[category] = {}
            end
            slots[#slots + 1] = index
            local rows = rowsByCategory[category]
            rows[#rows + 1] = {
                id = members[index],
                order = tonumber(entry.order) or math.huge,
                index = index,
            }
        end
    end
    local sorted, changed = {}, false
    for index = 1, #members do sorted[index] = members[index] end
    for category, rows in pairs(rowsByCategory) do
        table.sort(rows, function(left, right)
            if left.order ~= right.order then return left.order < right.order end
            return left.index < right.index
        end)
        local slots = slotsByCategory[category]
        for index = 1, #rows do
            if sorted[slots[index]] ~= rows[index].id then changed = true end
            sorted[slots[index]] = rows[index].id
        end
    end
    return sorted, changed
end

"""

YHUD_NATIVE_ORDER_WRAPPER = """-- Local patch of this pack: saved overrides from before the patch, and a sync that keeps
-- retained icons in place, must not hold Blizzard's icons in an older order.
local function ApplySpecOverrides(target, specKey, options)
    target = ApplySpecOverridesUpstream(target, specKey, options)
    local content = type(target) == "table" and target.contentBySpec
        and target.contentBySpec[specKey]
    if type(content) ~= "table" or type(content.groupMembers) ~= "table" then
        return target
    end
    for groupId, members in pairs(content.groupMembers) do
        local sorted, changed = SortOfficialMembersByNative(content, members)
        if changed then
            content.groupMembers[groupId] = sorted
            for index = 1, #sorted do
                local monitor = content.monitors[sorted[index]]
                if monitor then monitor.order = index end
            end
        end
    end
    return target
end

function YHUD:HasNativeOrderDrift(profile, specKey)
    local root = self:GetCanonicalProfile(profile)
    local content = type(root) == "table" and root.contentBySpec
        and root.contentBySpec[specKey]
    if type(content) ~= "table" or type(content.groupMembers) ~= "table" then
        return false
    end
    for _, members in pairs(content.groupMembers) do
        local _, changed = SortOfficialMembersByNative(content, members)
        if changed then return true end
    end
    return false
end

"""


# Interaction Glow recognises a closed chest by a loot cursor, but many show the generic interact
# cursor and report no loot until opened. v383 lists most of them and learns others when they are
# looted, but only counts a few nouns, and most of those only with the pickup cursor, so an unlisted
# chest or lockbox still gets no glow before its first opening. The Prince's Chest (179545) can drop a
# quest item and is not on upstream's list, so it would be hidden once that quest is done.
GLOW_CHESTS_UPSTREAM = "[181083] = true, [181366] = true,\n}\n"

GLOW_CHESTS = """[181083] = true, [181366] = true,
    [179545] = true, -- local patch of this pack: The Prince's Chest
}
-- Local patch of this pack: Forever adds chests no list has yet. Whole nouns only: a mailbox also
-- ends in the Chinese "box".
local chestNames = {
    "chest$", "footlocker$", "strongbox$", "lockbox$", "coffer$",
    "箱子$", "寶箱$", "宝箱$", "提箱$", "保險箱$", "保险箱$", "儲物箱$", "储物箱$",
}
local function HasChestName(name)
    if not name then return false end
    name = name:lower()
    for _, pattern in ipairs(chestNames) do
        if name:find(pattern) then return true end
    end
    return false
end
"""


# YUI's Group Finder+ made Blizzard's group finder run as YUI, so every search result with a secret
# name width threw in Blizzard_LFGVanilla_Browse.lua (BugGrabber, 2026-12-18 to 12-24). Three routes
# led there: YUI replaced the queue eye's method, so the native window opened as YUI whenever YUI's
# finder could not (in combat or with chat locked); YUI fills in Blizzard's listing form, whose
# active-entry handler then runs Blizzard's search and result list; and a search that fails inside
# YUI's own call refreshes that list at once.
GROUP_FINDER_EYE_UPSTREAM = """local restoreQueueToggle

function API.SetQueueToggleRoute(open)
    if restoreQueueToggle then
        restoreQueueToggle()
        restoreQueueToggle = nil
    end
    local button = _G.QueueStatusButton
    if not YUI.IsForever or not open or not button or (button.IsForbidden and button:IsForbidden()) then return end
    local native = button.ShowLFGFrame
    if type(native) ~= "function" then return end
    -- The eye passes true for its group finder toggle. The other queue actions stay in OnClick.
    local function toggleFinder(owner, toggle, ...)
        if open and owner == button and Public(toggle, "boolean") == true and CanInteract() and open() then return end
        MarkLFGAction("lfgEyeObserved")
        return Security.SecureCallFunction(native, owner, toggle, ...)
    end
    button.ShowLFGFrame = toggleFinder
    restoreQueueToggle = function()
        open = nil
        if not (button.IsForbidden and button:IsForbidden()) and button.ShowLFGFrame == toggleFinder then
            button.ShowLFGFrame = native
        end
    end
end
"""

GROUP_FINDER_EYE = """-- Local patch of this pack: a replaced method makes Blizzard's window run as YUI, so Blizzard
-- opens its window first and this secure post-hook swaps it for YUI's when that one can open.
local queueToggleOpen, queueToggleHooked

function API.SetQueueToggleRoute(open)
    queueToggleOpen = YUI.IsForever and open or nil
    local button = _G.QueueStatusButton
    if queueToggleHooked or not queueToggleOpen or not button or (button.IsForbidden and button:IsForbidden())
        or type(button.ShowLFGFrame) ~= "function" then return end
    queueToggleHooked = true
    -- The eye passes true for its group finder toggle. The other queue actions stay in OnClick.
    hooksecurefunc(button, "ShowLFGFrame", function(_, toggle)
        if not queueToggleOpen or Public(toggle, "boolean") ~= true or not CanInteract() then return end
        if not queueToggleOpen() then return end
        local frame = _G.LFGParentFrame
        if frame and frame:IsShown() then pcall(_G.HideUIPanel, frame) end
    end)
end
"""

GROUP_FINDER_PAUSE = """-- Local patch of this pack: a search can fail inside this call, and Blizzard's result list would
-- then refresh as YUI. Later results reach it untouched.
local function PauseNativeResults()
    local browse, paused = YUI.IsForever and _G.LFGBrowseFrame, {}
    if browse and not browse:IsForbidden() then
        for _, event in ipairs({ "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULTS_RECEIVED" }) do
            if browse:IsEventRegistered(event) then
                browse:UnregisterEvent(event)
                paused[#paused + 1] = event
            end
        end
    end
    return function()
        for _, event in ipairs(paused) do browse:RegisterEvent(event) end
    end
end

"""

GROUP_FINDER_ISOLATE = """-- Local patch of this pack: once YUI fills in Blizzard's listing form, the form's active-entry
-- handler runs as YUI and takes Blizzard's search and result list with it. YUI refreshes the form
-- itself instead, without that search, for the rest of the session.
local listingIsolated, listingPosted
local function IsolateNativeListing()
    local editor = YUI.IsForever and _G.LFGListingFrame
    if listingIsolated or not editor or editor:IsForbidden() then return end
    listingIsolated = true
    editor:UnregisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    if editor.PostButton then
        editor.PostButton:HookScript("OnClick", function() listingPosted = true end)
    end
    YUI.Event:On("LFG_LIST_ACTIVE_ENTRY_UPDATE", function()
        local posted = listingPosted
        listingPosted = nil
        if Public(Read(LFG().HasActiveEntryInfo), "boolean") ~= true then
            pcall(function() editor:SetDirty(editor:IsAnyActivitySelected()) end)
            return
        end
        pcall(editor.LoadActiveEntry, editor)
        if not posted then return end
        if _G.PlaySound and _G.SOUNDKIT then pcall(_G.PlaySound, _G.SOUNDKIT.PVP_ENTER_QUEUE) end
        -- Blizzard's switch to its result list used to hide the form, which closes YUI's composer.
        if API.IsNativePublisherVisible() then editor:Hide() end
    end, API)
end

"""


@dataclass(frozen=True)
class Patch:
    file: str
    upstream: str
    patched: str


def _font(label: str, bundled: str, portable: str) -> Patch:
    return Patch(
        "YUI/Media/Init_SharedMedia.lua",
        f'{LSM_PREFIX}{label}|r", Bundle("sharedmedia-fonts", "{bundled}"), 255)',
        f'{LSM_PREFIX}{label}|r", "Fonts\\\\{portable}", 255)',
    )


PATCHES = (
    _font("Inter Black", "YUI Inter Black.ttf", "YUIInterBlack.ttf"),
    _font("Inter Bold", "YUI Inter Bold.ttf", "YUIInterBold.ttf"),
    _font("Text", "YUI Text.TTF", "YUIText.ttf"),
    _font("龙珠", "YUI LongZhu.ttf", "YUILongZhu.ttf"),
    _font("HOOGE", "YUI HOOGE.ttf", "YUIHOOGE.ttf"),
    _font("胖娃", "YUI Damage1.ttf", "YUIDamage1.ttf"),
    _font("Dark", "YUI Dark.ttf", "YUIDark.ttf"),
    Patch(
        "YUI/Components/TalentFrameEnhancement/TalentFrameEnhancement.lua",
        'local RANK_FONT = "Interface\\\\AddOns\\\\YUI\\\\Media\\\\Bundles\\\\sharedmedia-fonts\\\\YUI Inter Black.ttf"',
        'local RANK_FONT = "Fonts\\\\YUIInterBlack.ttf"',
    ),
    # Auctionator 360 saves, at a logout without an auction house visit, the serialized copy it
    # loaded instead of the live database. AuctionPriceFeed merges prices into the live database
    # at login, so that merge was lost; serializing at logout again is 359's behaviour.
    Patch(
        "Auctionator/Source/Variables/Main.lua",
        "    readyParts = AUCTIONATOR_PRICE_DATABASE[realm]\n",
        "    readyParts = nil -- local patch: the live database holds AuctionPriceFeed's login merge\n",
    ),
    # Details 15400 ships commit 803d6220 and the parser guard, so four of these six now match
    # upstream and are reported as already applied. The util.lua death-log and Midnight breakdown
    # lookups are still unguarded upstream. Guarding callers rather
    # than DF:GetSpec* keeps the fix effective if another addon's newer DetailsFramework loads.
    Patch(
        "Details/classes/class_damage.lua",
        "spec = detailsFramework:GetSpecInfoFromSpecIcon(specIcon), --0",
        "spec = not issecretvalue(specIcon) and detailsFramework:GetSpecInfoFromSpecIcon(specIcon) or nil, --0",
    ),
    Patch(
        "Details/classes/class_damage.lua",
        "local specInfo = detailsFramework:GetSpecInfoFromSpecIcon(self.thisSpecIcon)",
        "local specInfo = not issecretvalue(self.thisSpecIcon)"
        " and detailsFramework:GetSpecInfoFromSpecIcon(self.thisSpecIcon)",
    ),
    Patch(
        "Details/functions/util.lua",
        "local specInfo = detailsFramework:GetSpecInfoFromSpecIcon(blzSpecIcon)",
        "local specInfo = not issecretvalue(blzSpecIcon) and detailsFramework:GetSpecInfoFromSpecIcon(blzSpecIcon)",
    ),
    Patch(
        "Details/functions/util.lua",
        '["spec"] = detailsFramework:GetSpecIdFromSpecIcon(specIcon),',
        '["spec"] = not issecretvalue(specIcon) and detailsFramework:GetSpecIdFromSpecIcon(specIcon) or nil,',
    ),
    Patch(
        "Details/frames/window_breakdown_midnight/breakdown_dataprovider.lua",
        "source.classFilename, detailsFramework:GetSpecIdFromSpecIcon(source.specIconID) or 62,",
        "source.classFilename, not issecretvalue(source.specIconID)"
        " and detailsFramework:GetSpecIdFromSpecIcon(source.specIconID) or 62,",
    ),
    Patch(
        "Details/core/parser_nocleu_tp.lua",
        "thisSerial = thisSerial or bParser.guidCache[icon or sourcePlayer.specIconID] or nil",
        "thisSerial = thisSerial or (not issecretvalue(icon or sourcePlayer.specIconID)"
        " and bParser.guidCache[icon or sourcePlayer.specIconID]) or nil",
    ),
    # Upstream skips the check only when the text has a secret aspect, but IsTruncated() can still
    # return a secret boolean, which threw on row hover (BugGrabber, 2026-11-05).
    Patch(
        "Details/frames/window_main.lua",
        "if (canCheckForTrancation and lefttext:IsTruncated()) then",
        "if (canCheckForTrancation and not issecretvalue(lefttext:IsTruncated()) and lefttext:IsTruncated()) then",
    ),
    # 10.2.5 saves the GUID of the character playing at every load, and the settings export would
    # publish it. It only serves classes with an assigned profile, so without one nothing is kept.
    Patch(
        "EllesmereUI/EllesmereUI_Profiles.lua",
        "        if not session or session.char ~= guid then EllesmereUIDB.profileSession = { char = guid } end\n",
        "        -- Local patch of this pack: no character GUID in the saved data while no class has a profile.\n"
        "        if not (EllesmereUIDB.specProfiles and next(EllesmereUIDB.specProfiles)) then\n"
        "            EllesmereUIDB.profileSession = nil\n"
        "        elseif not session or session.char ~= guid then EllesmereUIDB.profileSession = { char = guid } end\n",
    ),
    # Upstream fixes the size and Unlock Mode cannot resize it; 40 was too small to read at a glance.
    Patch(
        "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Fishing.lua",
        "local INDICATOR_SIZE = 40",
        "local INDICATOR_SIZE = 100",
    ),
    # Upstream only ducks music and ambience. Every float plays the same file on the effects
    # channel, so other players' floats cannot be filtered: silencing the other channels and
    # maximising effects is the most an addon can do.
    Patch(
        "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Fishing.lua",
        "    Sound_MusicVolume = function(before) return before * 0.3 end,\n"
        "    Sound_AmbienceVolume = function(before) return before * 0.3 end,\n"
        "    Sound_SFXVolume = function(before) return math.max(before, 0.8) end,\n",
        "    Sound_MusicVolume = function() return 0 end,\n"
        "    Sound_AmbienceVolume = function() return 0 end,\n"
        "    Sound_DialogVolume = function() return 0 end,\n"
        "    Sound_SFXVolume = function() return 1 end,\n"
        "    Sound_MasterVolume = function() return 1 end,\n",
    ),
    # 9.8.7 switches to a second set when the game's sound was off as fishing starts; it reuses
    # the effects entry above but sets no master volume, so add the patched one there too.
    Patch(
        "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Fishing.lua",
        "    Sound_SFXVolume = SOUND_CVARS.Sound_SFXVolume,\n",
        "    Sound_SFXVolume = SOUND_CVARS.Sound_SFXVolume,\n"
        "    Sound_MasterVolume = SOUND_CVARS.Sound_MasterVolume,\n",
    ),
    Patch(
        "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Fishing.lua",
        "--  Fishing Sounds   sound and effects on and up, music and ambience down,\n"
        "--                   for the session (the game's sound off before: the\n"
        "--                   effects alone).",
        "--  Fishing Sounds   sound and effects on, music, ambience and dialog off,\n"
        "--                   effects and master full, for the session.",
    ),
    Patch(
        "EllesmereUIOptions/EUI_ForeverEssentials_General_Options.lua",
        'tooltip = "Boosts sound and lowers music while you fish, even in the background.",',
        'tooltip = "While you fish: sound and effects on, music, ambience and dialog off, effects and master volume full,'
        ' sound on in the background.",',
    ),
    # The tooltip is the translation key, so the client's locale must move with it.
    Patch(
        "EllesmereUILocales/zhTW.lua",
        'L["Boosts sound and lowers music while you fish, even in the background."] = '
        '"釣魚時提高聲音並降低音樂，即使在背景執行也一樣。"',
        'L["While you fish: sound and effects on, music, ambience and dialog off, effects and master volume full,'
        ' sound on in the background."] = '
        '"釣魚時：開啟聲音與音效，關閉音樂、環境音與對話，音效與主音量調到最大，並在遊戲於背景執行時仍播放聲音。"',
    ),
    # 1.5.6 keeps its world map fader on whenever PlayerMovementFrameFader exists, even with
    # WORLDMAPFADE off; it then holds the map at full opacity and its SetAlpha hook undoes YUI's
    # fade while moving. Restoring the 1.4.25 check lets the mu.worldmapfade guard rule work again.
    # 1.10.0 also gates the fade on its Map window module; that gate is kept.
    Patch(
        "MapUtils/mapframe.lua",
        '["isEnabled"] = function() return PlayerMovementFrameFader ~= nil or '
        '((MapUtils.IsModuleEnabled == nil or MapUtils:IsModuleEnabled("MAPWINDOW"))'
        ' and type(MAUTTAB) == "table" and MAUTTAB["WORLDMAPFADE"] ~= false) end,',
        '["isEnabled"] = function() return (MapUtils.IsModuleEnabled == nil or MapUtils:IsModuleEnabled("MAPWINDOW"))'
        ' and type(MAUTTAB) == "table" and MAUTTAB["WORLDMAPFADE"] ~= false end,',
    ),
    # 1.10.78 adds an error reporter that, while a MapUtils error is unsent, joins a hidden chat
    # channel by itself and answers its author there. No setting stops it, so it is not loaded.
    Patch(
        "MapUtils/libs/D4Lib/D4Lib.xml",
        '<Script file="D4Errors.lua"/>\n\n<Script file="D4ErrorsUI.lua"/>\n',
        "<!-- Local patch of this pack: the D4Errors reporter is not loaded. -->\n",
    ),
    # YUI Bags handles PLAYER_REGEN_DISABLED through its queued dispatcher, so the lockdown is
    # already on when a protected item input changes route: the call is blocked, yet the route is
    # recorded and never retried. Leaving it unrecorded lets the post-combat repaint apply it.
    # v377 sets the pass-through buttons once, outside combat, but still switches clicks here.
    Patch(
        "YUI/Products/YBags/View.lua",
        "    if previous==route then return end\n",
        "    if previous==route then return end\n"
        "    if inCombat and input:IsProtected() then return end\n",
    ),
    Patch(
        "YUI/Products/YHUD/Settings/ConfigSets.lua",
        "local function BuildSpecOverrides(profile, content, previous)\n",
        YHUD_NATIVE_ORDER_HELPER + "local function BuildSpecOverrides(profile, content, previous)\n",
    ),
    Patch(
        "YUI/Products/YHUD/Settings/ConfigSets.lua",
        "        local members = content.groupMembers\n"
        "            and content.groupMembers[groupId] or {}\n"
        "        for index = 1, #members do\n",
        "        local members = SortOfficialMembersByNative(\n"
        "            content,\n"
        "            content.groupMembers and content.groupMembers[groupId] or {}\n"
        "        )\n"
        "        for index = 1, #members do\n",
    ),
    Patch(
        "YUI/Products/YHUD/Settings/ConfigSets.lua",
        "local function ApplySpecOverrides(profile, specKey, options)\n",
        "local function ApplySpecOverridesUpstream(profile, specKey, options)\n",
    ),
    Patch(
        "YUI/Products/YHUD/Settings/ConfigSets.lua",
        "local function CollectCompactedPresetOrderSpecs(profile)\n",
        YHUD_NATIVE_ORDER_WRAPPER + "local function CollectCompactedPresetOrderSpecs(profile)\n",
    ),
    # VV 10.5.1 lists Interface 16002 (Forever 1.60.2) but not 16001, so the 1.60.1 client
    # marks it out of date and does not load it. Its sounds and DBM metadata are flavor-neutral.
    Patch(
        "DBM-VPVV/DBM-VPVV.toc",
        "## Interface: 11509, 16002, 20506, 30405, 38002, 40402, 50504, 120107, 120200",
        "## Interface: 11509, 16001, 16002, 20506, 30405, 38002, 40402, 50504, 120107, 120200",
    ),
    # Upstream skips the restore when the spec has no saved override at all, which would leave
    # Blizzard's icons in their previous order until a reload.
    Patch(
        "YUI/Products/YHUD/Catalog/CDM/Catalog.lua",
        '    if type(overrides) ~= "table" or next(overrides) == nil then\n'
        "        return profile, { changed = false }\n",
        '    if (type(overrides) ~= "table" or next(overrides) == nil)\n'
        "        and not (YHUD.HasNativeOrderDrift and YHUD:HasNativeOrderDrift(profile, specKey)) then\n"
        "        return profile, { changed = false }\n",
    ),
    # GearInsight's enemy list is one column of up to 20 rows, centred left of the screen centre.
    # In Alterac Valley that column reached down into EllesmereUI's 40-man raid frames; two
    # 8-row columns for up to 16 enemies keep it short enough to sit above them.
    Patch(
        "GearInsight_Forever_PvPBG/PvPBGUI.lua",
        "    local PER = 20\n",
        '    local PER = (M.map == "AV" and n <= 16) and 8 or 20\n',
    ),
    # Default frame places: the enemy list's top-right corner sits at x 627 (the right edge of
    # EllesmereUI's raid frames at UI scale 0.64), 170 below the screen top; the base timer list's
    # top lines up with the flag-carrier bar's, right of centre where that bar shows and in its
    # place, centred, where it does not. d[4] is the screen point to anchor to, when it differs.
    Patch(
        "GearInsight_Forever_PvPBG/PvPBGUI.lua",
        'M.DEFPOS = { enemy = { "CENTER", -430, 160 }, flag = { "TOP", 0, -110 }, timer = { "CENTER", 430, 160 },',
        'M.DEFPOS = { enemy = { "TOPRIGHT", 627, -170, "TOPLEFT" }, flag = { "TOP", 0, -110 }, timer = { "TOP", 430, -110 }, timerCenter = { "TOP", 0, -110 },',
    ),
    # layoutFlag runs before layoutTimer in M.Layout, so the flag bar's visibility is current here.
    Patch(
        "GearInsight_Forever_PvPBG/PvPBGUI.lua",
        "    else local d = M.DEFPOS[key]; f:SetPoint(d[1], UIParent, d[1], d[2] / s, d[3] / s) end\n",
        "    else\n"
        "        local d = M.DEFPOS[key]\n"
        '        if key == "timer" and not (M.boxes.flag and M.boxes.flag:IsShown()) then d = M.DEFPOS.timerCenter end\n'
        "        f:SetPoint(d[1], UIParent, d[4] or d[1], d[2] / s, d[3] / s)\n"
        "    end\n",
    ),
    Patch("YUI/Components/InteractionGlow/API_Forever.lua", GLOW_CHESTS_UPSTREAM, GLOW_CHESTS),
    # "eligible" leaves out containers with quest relations and the look-alikes upstream lists; one that
    # only dropped quest items has already returned. The object ID lets upstream learn the chest.
    Patch(
        "YUI/Components/InteractionGlow/API_Forever.lua",
        "    if gathered[objectID] then return end\n",
        "    if gathered[objectID] then return end\n"
        '    if eligible and (cursor == nil or cursor == "interact") and HasChestName(name) then\n'
        '        return "chest", blocked, nil, objectID\n'
        "    end\n",
    ),
    Patch("YUI/Core/API/GroupFinder.lua", GROUP_FINDER_EYE_UPSTREAM, GROUP_FINDER_EYE),
    Patch(
        "YUI/Core/API/GroupFinder.lua",
        "local function Search(category, activities, source)\n",
        GROUP_FINDER_PAUSE + "local function Search(category, activities, source)\n",
    ),
    Patch(
        "YUI/Core/API/GroupFinder.lua",
        "    local ok, result = pcall(search, id, filter, 0, nil, nil, nil, selected)\n",
        "    local resumeNativeResults = PauseNativeResults()\n"
        "    local ok, result = pcall(search, id, filter, 0, nil, nil, nil, selected)\n"
        "    resumeNativeResults()\n",
    ),
    Patch(
        "YUI/Core/API/GroupFinder.lua",
        "function API.OpenNativeListing()\n",
        GROUP_FINDER_ISOLATE + "function API.OpenNativeListing()\n",
    ),
    # Selecting the listing tab first keeps a result list left open last time from showing as YUI.
    Patch(
        "YUI/Core/API/GroupFinder.lua",
        "        ok = pcall(_G.LFGVanilla_ShowFrame, 1)\n",
        "        IsolateNativeListing()\n"
        '        if type(_G.LFGParentFrameTab1_OnClick) == "function" then pcall(_G.LFGParentFrameTab1_OnClick) end\n'
        "        ok = pcall(_G.LFGVanilla_ShowFrame, 1)\n",
    ),
    Patch(
        "YUI/Core/API/GroupFinder.lua",
        "    _G.LFGParentFrameTab1_OnClick()\n    frame:Show()\n",
        "    IsolateNativeListing()\n    _G.LFGParentFrameTab1_OnClick()\n    frame:Show()\n",
    ),
    # Instances lock chat: the game blocks these calls there and logs an error for each.
    Patch(
        "YUI/Components/TradeEnhancement/TradeHistory/TradeHistory.lua",
        '    if type(sender) ~= "function" then return false end\n',
        '    if type(sender) ~= "function" then return false end\n'
        "    local lockdown = _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown\n"
        '    local locked = type(lockdown) == "function" and lockdown()\n'
        "    if Security.IsSecretValue(locked) or locked then return false end\n",
    ),
    Patch(
        "GearInsight_Forever/Layer.lua",
        "local function leave(name, any)\n",
        "local function leave(name, any)\n"
        "    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end\n",
    ),
    # 1.15.13 calls this method without its font string, so building the group assignments window
    # (/gi ps) throws at its title and the window never opens.
    Patch(
        "GearInsight_Forever_PartyUI/PartyPanel.lua",
        "    if f.SetWordWrap then f.SetWordWrap(false) end\n",
        "    if f.SetWordWrap then f:SetWordWrap(false) end\n",
    ),
)

# Any other use of these markers means upstream added a reference the patches do not cover.
UNCOVERED_MARKERS = {
    "YUI/Media/Init_SharedMedia.lua": ', Bundle("sharedmedia-fonts"',
    "YUI/Components/TalentFrameEnhancement/TalentFrameEnhancement.lua": "sharedmedia-fonts",
}


def apply_patches(addons: Path, check: bool = False) -> list[str]:
    """Return problems found; write files only when there are none and check is False."""
    problems: list[str] = []
    updated: dict[Path, str] = {}
    for patch in PATCHES:
        path = addons / patch.file
        if not path.is_file():
            problems.append(f"{patch.file}: file not found")
            continue
        with path.open(encoding="utf-8", newline="") as stream:
            text = updated.get(path, stream.read())
        newline = "\r\n" if "\r\n" in text else "\n"
        upstream = patch.upstream.replace("\n", newline)
        patched = patch.patched.replace("\n", newline)
        if patched in text:
            # An additive patch legitimately contains its upstream line, so only look outside it.
            if upstream in text.replace(patched, ""):
                problems.append(f"{patch.file}: both patched and upstream text present: {patch.upstream}")
            updated.setdefault(path, text)
        elif text.count(upstream) == 1:
            if check:
                problems.append(f"{patch.file}: not patched: {patch.upstream}")
            updated[path] = text.replace(upstream, patched)
        else:
            problems.append(f"{patch.file}: expected text not found once: {patch.upstream}")
    for relative, marker in UNCOVERED_MARKERS.items():
        path = addons / relative
        if path in updated and marker in updated[path]:
            problems.append(f"{relative}: uncovered reference remains: {marker}")
    if problems or check:
        return problems
    for path, text in updated.items():
        with path.open("w", encoding="utf-8", newline="") as stream:
            stream.write(text)
    return []


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="report without writing")
    parser.add_argument("--addons", type=Path, default=ADDONS)
    args = parser.parse_args()
    problems = apply_patches(args.addons, args.check)
    for problem in problems:
        print(f"FAIL: {problem}", file=sys.stderr)
    if problems:
        return 1
    print(f"OK: {len(PATCHES)} local patches in place")
    return 0


if __name__ == "__main__":
    sys.exit(main())
