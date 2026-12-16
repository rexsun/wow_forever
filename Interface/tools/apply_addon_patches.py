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
YDNT_ADIBAGS_SECTION = (
    "------------------------------------------------------------------------\n"
    "-- AdiBags plugins register while loading"
)
# View:Bind finishes every YUI Bags redraw and leaves the slot's item and window in buttonData.
# Other characters' cached views and the guild bank are skipped: quest completion is only known
# for this character.
YDNT_YUI_BAGS = """------------------------------------------------------------------------
-- YUI Bags (local patch of this pack): mark its item buttons after each View:Bind redraw.
------------------------------------------------------------------------
local yuiDone = false

local function SetupYUIBags()
    local bags = not yuiDone and type(YUI) == "table" and type(YUI.YBags) == "table" and YUI.YBags
    local view = bags and bags.View
    if not (view and type(view.Bind) == "function" and type(view.buttonData) == "table") then return end
    yuiDone = true

    local function Mark(button)
        local data = view.buttonData[button]
        local item, w = data and data.item, data and data.window
        local own = w and (not w.owner or (bags.Cache and w.owner == bags.Cache.playerKey))
        local show = ns.loggedIn and MarksOn() and own and item and not item.empty
            and w.kind ~= "guild" and w.liveBank ~= "guild" and Unneeded(item.itemID) or false
        ns.SetMark(button, show)
    end

    hooksecurefunc(view, "Bind", function(_, button) Mark(button) end)

    ns.refreshHooks[#ns.refreshHooks + 1] = function(changed)
        if not changed then return end
        for button in pairs(view.buttonData) do
            if button:IsVisible() then Mark(button) end
        end
    end
end

"""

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
    # Upstream's EUI skin switches Skinner to a profile with every Blizzard skin disabled
    # and routes skinning through callbacks that only EllesmereUIBlizzardSkin delivers.
    # That module is not in this pack and Skinner offers no setting to skip the file.
    Patch(
        "Skinner/AddonSkins/_AddonSkins.xml",
        '<Script file="EllesmereUI.lua"/>',
        '<!-- Script file="EllesmereUI.lua" excluded by this pack: see AddOns/readme.md -->',
    ),
    # beta12.70938.1 loads Forever support through [Game] and game type "forever"; every other
    # addon here gates Forever on "camelot", which is proven on this client. If the Forever
    # files do not load, SetupForever_* stay nil and OnInitialize aborts.
    Patch(
        "Skinner/Skinner.toc",
        "[Game]\\_Support.xml [AllowLoadGameType forever] [ExcludeLoadGameType standard, classic]",
        "Forever\\_Support.xml [AllowLoadGameType camelot] [ExcludeLoadGameType standard, classic]",
    ),
    # Auctionator 358's Info tab has no bug-report link; indexing it threw on every visit to the
    # tab and skipped the rest of the skin (BugGrabber, 2026-12-04).
    Patch(
        "Skinner/AddonSkins/Auctionator.lua",
        'aObj:skinObject("editbox", {obj=this.BugReportLink.InputBox})',
        'if this.BugReportLink then aObj:skinObject("editbox", {obj=this.BugReportLink.InputBox}) end',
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
    # 0.6.0 marks Blizzard's, Bagnon's, Baganator's, AdiBags' and ArkInventory's bag buttons only;
    # YUI Bags replaced Bagnon here, so its red X would vanish from the bags.
    Patch(
        "YouDontNeedThis/Integrations.lua",
        YDNT_ADIBAGS_SECTION,
        YDNT_YUI_BAGS + YDNT_ADIBAGS_SECTION,
    ),
    Patch(
        "YouDontNeedThis/Integrations.lua",
        '    if event == "PLAYER_LOGIN" or name == "ArkInventory" then SetupArkInventory() end\n',
        '    if event == "PLAYER_LOGIN" or name == "ArkInventory" then SetupArkInventory() end\n'
        '    if event == "PLAYER_LOGIN" or name == "YUI" then SetupYUIBags() end\n',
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
    # Registering an event this client lacks throws once per login; MapUtils already wraps
    # the same event in pcall.
    Patch(
        "YouDontNeedThis/Version.lua",
        'f:RegisterEvent("PARTY_MEMBERS_CHANGED") -- older clients',
        'pcall(f.RegisterEvent, f, "PARTY_MEMBERS_CHANGED") -- older clients; unknown on Forever',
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
    Patch(
        "YouDontNeedThis/YouDontNeedThis.toc",
        "## OptionalDeps: QuestieDB, Questie, AdiBags, ArkInventory, Bagnon, Baganator",
        "## OptionalDeps: QuestieDB, Questie, AdiBags, ArkInventory, Bagnon, Baganator, YUI",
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
