"""Run with uv run python -m unittest tools/test_apply_addon_patches.py."""

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from apply_addon_patches import (
    ADDONS,
    PATCHES,
    YHUD_NATIVE_ORDER_HELPER,
    YHUD_NATIVE_ORDER_WRAPPER,
    apply_patches,
)

FISHING = "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Fishing.lua"
FISHING_SFX = "    Sound_SFXVolume = SOUND_CVARS.Sound_SFXVolume,"


def write_upstream(root: Path, newline: str = "\n") -> None:
    grouped: dict[str, list[str]] = {}
    for patch in PATCHES:
        grouped.setdefault(patch.file, []).append(patch.upstream)
    for relative, lines in grouped.items():
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("w", encoding="utf-8", newline="") as stream:
            body = newline.join(["-- head", *lines, "-- tail"]).replace("\r\n", "\n").replace("\n", newline)
            stream.write(body + newline)


class ApplyAddonPatchesTests(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_applies_every_patch_and_is_idempotent(self) -> None:
        write_upstream(self.root)
        self.assertTrue(apply_patches(self.root, check=True))
        self.assertEqual(apply_patches(self.root), [])
        self.assertEqual(apply_patches(self.root, check=True), [])
        before = {path: path.read_bytes() for path in self.root.rglob("*") if path.is_file()}
        self.assertEqual(apply_patches(self.root), [])
        self.assertEqual(before, {path: path.read_bytes() for path in before})

    def test_preserves_line_endings(self) -> None:
        write_upstream(self.root, "\r\n")
        self.assertEqual(apply_patches(self.root), [])
        for path in self.root.rglob("*"):
            if path.is_file():
                self.assertEqual(path.read_bytes().count(b"\n"), path.read_bytes().count(b"\r\n"))

    def test_changed_upstream_fails_without_writing_anything(self) -> None:
        write_upstream(self.root)
        changed = self.root / PATCHES[-1].file
        changed.write_text("-- upstream rewrote this file\n", encoding="utf-8")
        before = {path: path.read_bytes() for path in self.root.rglob("*") if path.is_file()}
        problems = apply_patches(self.root)
        self.assertTrue(any(PATCHES[-1].file in problem for problem in problems))
        self.assertEqual(before, {path: path.read_bytes() for path in before})

    def test_uncovered_font_reference_fails(self) -> None:
        write_upstream(self.root)
        fonts = self.root / PATCHES[0].file
        with fonts.open("a", encoding="utf-8") as stream:
            stream.write('LSM:Register("font", "New", Bundle("sharedmedia-fonts", "YUI New.ttf"), 255)\n')
        self.assertTrue(any("uncovered" in problem for problem in apply_patches(self.root)))

    def test_additive_patch_keeps_upstream_line_once_with_file_line_endings(self) -> None:
        write_upstream(self.root, "\r\n")
        self.assertEqual(apply_patches(self.root), [])
        self.assertEqual(apply_patches(self.root), [])
        fishing = (self.root / FISHING).read_bytes()
        self.assertEqual(fishing.count(FISHING_SFX.encode() + b"\r\n"), 1)
        self.assertEqual(fishing.count(b"    Sound_MasterVolume = SOUND_CVARS.Sound_MasterVolume,\r\n"), 1)

    def test_stray_upstream_line_beside_additive_patch_fails(self) -> None:
        write_upstream(self.root)
        self.assertEqual(apply_patches(self.root), [])
        with (self.root / FISHING).open("a", encoding="utf-8", newline="") as stream:
            stream.write(FISHING_SFX + "\n")
        self.assertTrue(any("both patched" in problem for problem in apply_patches(self.root, check=True)))

    def test_installed_details_guards_every_spec_icon_lookup(self) -> None:
        for relative in (
            "Details/classes/class_damage.lua",
            "Details/functions/util.lua",
            "Details/frames/window_breakdown_midnight/breakdown_dataprovider.lua",
            "Details/core/parser_nocleu_tp.lua",
        ):
            for line in (ADDONS / relative).read_text(encoding="utf-8").splitlines():
                if ":GetSpecInfoFromSpecIcon(" in line or ":GetSpecIdFromSpecIcon(" in line or "guidCache[icon" in line:
                    self.assertIn("issecretvalue", line, f"{relative}: {line.strip()}")

    def test_multiline_upstream_matches_crlf_files(self) -> None:
        write_upstream(self.root, "\r\n")
        self.assertEqual(apply_patches(self.root), [])
        fishing = (self.root / FISHING).read_bytes()
        self.assertNotIn(b"return before * 0.3", fishing)

    def test_installed_fishing_sounds_silence_other_channels_at_full_effects(self) -> None:
        relative = "EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Fishing.lua"
        text = (ADDONS / relative).read_text(encoding="utf-8")
        block = text[text.index("local SOUND_CVARS = {") : text.index("local function KeyOn")]
        for cvar in ("Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume"):
            self.assertIn(f"{cvar} = function() return 0 end", block)
        for cvar in ("Sound_SFXVolume", "Sound_MasterVolume"):
            self.assertIn(f"{cvar} = function() return 1 end", block)
        sound_off = block[block.index("local SOUND_OFF_CVARS = {") :]
        for cvar in ("Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume"):
            self.assertIn(f"{cvar} = Silent,", sound_off)
        for cvar in ("Sound_SFXVolume", "Sound_MasterVolume"):
            self.assertIn(f"{cvar} = SOUND_CVARS.{cvar},", sound_off)

    def test_installed_maputils_fader_follows_its_fade_setting_only(self) -> None:
        text = (ADDONS / "MapUtils/mapframe.lua").read_text(encoding="utf-8")
        line = next(line for line in text.splitlines() if '["isEnabled"]' in line and "WORLDMAPFADE" in line)
        self.assertNotIn("PlayerMovementFrameFader", line)
        # 1.10.0's Map window module gate stays; only the fader shortcut is dropped.
        self.assertIn('MapUtils:IsModuleEnabled("MAPWINDOW")', line)
        self.assertIn('MAUTTAB["WORLDMAPFADE"] ~= false', line)

    def test_installed_maputils_does_not_load_its_error_reporter(self) -> None:
        maputils = ADDONS / "MapUtils"
        for manifest in [*maputils.rglob("*.xml"), *maputils.rglob("*.toc")]:
            for line in manifest.read_text(encoding="utf-8").splitlines():
                if "D4Errors" in line:
                    self.assertTrue(line.startswith("<!--"), f"{manifest.name}: {line}")

    def test_installed_maputils_joins_only_its_switchable_channel(self) -> None:
        # comm.lua's transport channel has a switch in /maputils; any other join needs a review.
        joins = {
            path.name
            for path in (ADDONS / "MapUtils").rglob("*.lua")
            if any(call in path.read_text(encoding="utf-8") for call in ("JoinTemporaryChannel", "JoinChannelByName"))
        }
        self.assertEqual(joins, {"comm.lua", "D4Errors.lua"})

    def test_installed_maputils_tolerates_the_missing_error_reporter(self) -> None:
        # Every other file must fetch the registry into a local and check it before use.
        for path in (ADDONS / "MapUtils").rglob("*.lua"):
            if path.name.startswith("D4Errors"):
                continue
            lines = path.read_text(encoding="utf-8").splitlines()
            for number, line in enumerate(lines):
                if "D4ErrorsRegistry" not in line:
                    continue
                name = line.split("=")[0].replace("local", "").strip()
                self.assertIn(f'type({name}) ', "\n".join(lines[number + 1 : number + 3]), f"{path.name}:{number + 1}")

    def test_installed_auctionator_loads_classic_crafting_data_once_on_forever(self) -> None:
        # 349 moves Forever's disenchant, prospect and mill data into camelot-gated TOC lines; the
        # classic and mainline manifests must not load a second copy on this client.
        auctionator = ADDONS / "Auctionator"
        toc = (auctionator / "Auctionator.toc").read_text(encoding="utf-8").splitlines()
        for module in ("Enchant", "Prospect", "Mill"):
            line = f"Source_Classic\\{module}\\Manifest.xml [AllowLoadGameType camelot][ExcludeLoadGameType classic, standard]"
            self.assertEqual(toc.count(line), 1, line)
            self.assertTrue((auctionator / "Source_Classic" / module / "Manifest.xml").is_file(), module)
        self.assertIn("Source_Classic\\Manifest.xml [AllowLoadGameType classic]", toc)
        self.assertIn("Source_Retail\\Enchant\\Manifest.xml [AllowLoadGameType standard]", toc)
        self.assertIn("Source_Mainline\\Manifest.xml [AllowLoadGameType mainline]", toc)
        mainline = (auctionator / "Source_Mainline/Manifest.xml").read_text(encoding="utf-8")
        self.assertNotIn("Enchant", mainline)

    def test_installed_auctionator_loads_forever_suffix_data_once_after_its_constants(self) -> None:
        # 351 keys Forever random-suffix gear prices by English suffix name; the table must load
        # only on camelot and after Auctionator.Utilities exists.
        auctionator = ADDONS / "Auctionator"
        toc = (auctionator / "Auctionator.toc").read_text(encoding="utf-8").splitlines()
        line = "Data_Forever\\Suffixes.lua [AllowLoadGameType camelot][ExcludeLoadGameType classic, standard]"
        self.assertEqual(toc.count(line), 1)
        self.assertEqual(
            [entry for entry in toc if "Suffixes.lua" in entry and entry != line],
            ["Data_Vanilla\\Suffixes.lua [AllowLoadGameType vanilla, tbc, wrath]"],
        )
        self.assertGreater(toc.index(line), toc.index("Source\\Manifest.xml"))
        suffixes = (auctionator / "Data_Forever/Suffixes.lua").read_text(encoding="utf-8")
        self.assertIn("Auctionator.Utilities.SuffixesToLabel = {}", suffixes)

    def _lua(self):
        try:
            from lupa import LuaRuntime
        except ImportError:
            self.skipTest("needs lupa: uv run --with lupa")
        return LuaRuntime()

    def test_yhud_blizzard_icons_follow_native_order_in_their_own_slots(self) -> None:
        lua = self._lua()
        prelude = (
            "YHUD = { GetCanonicalProfile = function(_, profile) return profile end }\n"
            'local function IsOfficialEntry(entry) return type(entry) == "table" and entry.origin == "official-cdm" end\n'
        )
        upstream_stub = "local function ApplySpecOverridesUpstream(profile) return profile end\n"
        sort, apply = lua.execute(
            prelude + YHUD_NATIVE_ORDER_HELPER + upstream_stub + YHUD_NATIVE_ORDER_WRAPPER
            + "return SortOfficialMembersByNative, ApplySpecOverrides"
        )
        lua.execute(
            """
            local function official(category, order)
              return { origin = "official-cdm", officialCategory = category, order = order }
            end
            content = {
              entries = {
                e1 = official("essential", 1), e2 = official("essential", 2), e3 = official("essential", 3),
                b1 = official("trackedBuff", 1), b2 = official("trackedBuff", 2),
                n1 = official("essential", nil), n2 = official("essential", nil),
                c = { origin = "custom" },
              },
              monitors = {},
              groupMembers = { main = { "m:e3", "m:c", "m:e1", "m:b2", "m:e2", "m:b1" } },
            }
            for _, key in ipairs({ "e1", "e2", "e3", "b1", "b2", "n1", "n2", "c" }) do
              content.monitors["m:" .. key] = { entryKey = key }
            end
            profile = { contentBySpec = { ["MAGE:1"] = content } }
            """
        )
        g = lua.globals()
        original = g.content.groupMembers.main
        sorted_members, changed = sort(g.content, original)
        self.assertTrue(changed)
        self.assertEqual(list(sorted_members.values()), ["m:e1", "m:c", "m:e2", "m:b1", "m:e3", "m:b2"])
        self.assertEqual(original[1], "m:e3", "the caller's list must not change")

        unchanged, changed = sort(g.content, sorted_members)
        self.assertFalse(changed)
        self.assertEqual(list(unchanged.values()), list(sorted_members.values()))

        unordered = lua.table_from(["m:n2", "m:e2", "m:n1", "m:e1"])
        result, _ = sort(g.content, unordered)
        self.assertEqual(list(result.values()), ["m:e1", "m:e2", "m:n2", "m:n1"])

        self.assertTrue(g.YHUD.HasNativeOrderDrift(g.YHUD, g.profile, "MAGE:1"))
        apply(g.profile, "MAGE:1")
        self.assertEqual(
            list(g.content.groupMembers.main.values()), ["m:e1", "m:c", "m:e2", "m:b1", "m:e3", "m:b2"]
        )
        self.assertEqual(g.content.monitors["m:e3"].order, 5)
        self.assertEqual(g.content.monitors["m:c"].order, 2)
        self.assertFalse(g.YHUD.HasNativeOrderDrift(g.YHUD, g.profile, "MAGE:1"))
        self.assertFalse(g.YHUD.HasNativeOrderDrift(g.YHUD, g.profile, "MAGE:2"))

    def test_installed_yhud_patched_files_parse(self) -> None:
        lua = self._lua()
        parse_error = lua.eval('function(source, name) local _, error = load(source, name); return error or "" end')
        for relative in ("YUI/Products/YHUD/Settings/ConfigSets.lua", "YUI/Products/YHUD/Catalog/CDM/Catalog.lua"):
            self.assertEqual(parse_error((ADDONS / relative).read_text(encoding="utf-8"), relative), "", relative)

    def _interaction_glow(self):
        lua = self._lua()
        lua.execute(
            """

            local function typed(kind)
              return function(value) if type(value) == kind then return value end end
            end
            unit = {}
            YUI = {
              InteractionGlow = {},
              API = {
                Security = {
                  SafeBoolean = typed("boolean"), SafeString = typed("string"), SafeNumber = typed("number"),
                  IsSecretValue = function() return false end, CanAccessTable = function() return true end,
                  InCombatLockdown = function() return false end,
                },
                Frame = {}, Profession = {},
                Item = { GetNameByID = function() return "Item" end, GetCount = function() return 0 end },
              },
              Data = { Forever = { LibraryBooks = {}, QuestObjectRelations = {
                [2852] = { 715, 929, 5 }, [900001] = { 900, 930, 1 },
              } } },
            }
            C_QuestLog = {
              IsOnQuest = function(id) return id == 715 end,
              GetQuestObjectives = function()
                return { { type = "item", text = "Item: 5/5", numRequired = 5, numFulfilled = 5, finished = true } }
              end,
            }
            UIParent = { CreateTexture = function()
              local texture = {}
              function texture:Hide() end
              function texture:SetTexture(value) self.value = value end
              function texture:GetTexture() return self.value end
              return texture
            end }
            function SetUnitCursorTexture(texture)
              if not unit.cursor then return false end
              texture:SetTexture("Interface\\\\Cursor\\\\" .. unit.cursor)
              return true
            end
            function UnitName() return unit.name end
            function UnitHasLootInteraction() return false end
            """
        )
        source = (ADDONS / "YUI/Components/InteractionGlow/API_Forever.lua").read_text(encoding="utf-8")
        lua.eval('function(source) return assert(load(source, "API_Forever.lua"))("YUI", {}) end')(source)
        classify = lua.eval(
            """function(id, name, cursor)
              unit.name, unit.cursor = name, cursor
              local kind, _, collected = YUI.InteractionGlow.Adapter.Classify(
                "GameObject-0-1-1-1-" .. id .. "-0000000001", "softinteract", true)
              return kind or "none", collected or false
            end"""
        )
        return lambda *args: tuple(classify(*args))

    def test_installed_interaction_glow_marks_chests_with_a_generic_cursor(self) -> None:
        classify = self._interaction_glow()
        chests = {
            "battered": 106318, "solid": 153453, "large solid": 153464, "mithril": 131978,
            "practice lockbox": 178244, "strongbox": 123330, "footlocker": 179498, "forever dented": 626718,
            "prince's chest": 179545,
        }
        for label, object_id in chests.items():
            for cursor in ("Interact", "UnableInteract", None):
                with self.subTest(label, cursor=cursor):
                    self.assertEqual(classify(object_id, None, cursor), ("chest", False))

    def test_installed_interaction_glow_keeps_chests_after_their_quest_item_is_done(self) -> None:
        self.assertEqual(self._interaction_glow()(2852, None, "Interact"), ("chest", False))

    def test_installed_interaction_glow_marks_unlisted_chests_by_name(self) -> None:
        classify = self._interaction_glow()
        for name in ("Weathered Chest", "Iron Footlocker", "凹陷的箱子", "生苔的提箱", "聯盟保險箱", "联盟保险箱",
                     "Iron Lockbox", "Dusty Coffer"):
            with self.subTest(name):
                self.assertEqual(classify(900000, name, "Interact"), ("chest", False))

    def test_installed_interaction_glow_leaves_other_objects_alone(self) -> None:
        classify = self._interaction_glow()
        for object_id, name, cursor in (
            (900000, "Mailbox", "Interact"), (900000, "郵箱", "Interact"), (900000, "Forge", "Interact"),
            (900000, None, "Interact"),
            (900001, "Quest Chest", "Interact"), (177790, "Strange Lockbox", "Interact"),
        ):
            with self.subTest(name, object_id=object_id, cursor=cursor):
                self.assertEqual(classify(object_id, name, cursor), ("none", False))
        self.assertEqual(classify(900000, None, "LootAll"), ("chest", False))

    def _group_finder(self):
        lua = self._lua()
        lua.execute(
            """
            log, listeners, restricted, hasEntry = {}, {}, false, false
            local function frame(events)
              local f = { events = {}, scripts = {}, shown = false, points = {} }
              for _, event in ipairs(events or {}) do f.events[event] = true end
              function f:IsForbidden() return false end
              function f:IsProtected() return false end
              function f:RegisterEvent(event) self.events[event] = true end
              function f:UnregisterEvent(event) self.events[event] = nil end
              function f:IsEventRegistered(event) return self.events[event] == true end
              function f:HookScript(script, handler) self.scripts[script] = handler end
              function f:IsShown() return self.shown end
              function f:IsVisible() return self.shown end
              function f:GetAlpha() return 1 end
              function f:Show() self.shown = true end
              function f:Hide() self.shown = false end
              return f
            end
            function hooksecurefunc(owner, name, hook)
              local native = owner[name]
              hooked = (hooked or 0) + 1
              owner[name] = function(...) native(...); hook(...) end
            end
            YUI = { IsForever = true, API = { Security = {
              IsSecretValue = function() return false end, CanAccessTable = function() return true end,
              InCombatLockdown = function() return false end,
              SecureCallFunction = function(fn, ...) return fn(...) end,
            } }, Event = {} }
            function YUI.Event:On(event, handler) listeners[event] = handler end
            C_ChatInfo = { InChatMessagingLockdown = function() return restricted end }
            C_LFGInfo = { CanPlayerUsePremadeGroup = function() return true end }
            C_LFGList = {
              HasActiveEntryInfo = function() return hasEntry end,
              Search = function() duringSearch = next(LFGBrowseFrame.events) == nil; return true end,
            }
            LFGParentFrame, LFGListingFrame = frame(), frame({ "LFG_LIST_ACTIVE_ENTRY_UPDATE", "GROUP_LEFT" })
            LFGBrowseFrame = frame({ "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULTS_RECEIVED" })
            LFGListingFrame.PostButton = frame()
            function LFGListingFrame:LoadActiveEntry() log[#log + 1] = "load" end
            function LFGListingFrame:IsAnyActivitySelected() return true end
            function LFGListingFrame:SetDirty(value) log[#log + 1] = "dirty:" .. tostring(value) end
            function LFGParentFrameTab1_OnClick() log[#log + 1] = "tab1"; LFGListingFrame.shown = true end
            function LFGVanilla_ShowFrame(tab) log[#log + 1] = "show" .. tab; LFGParentFrame.shown = true end
            function HideUIPanel(panel) panel:Hide() end
            QueueStatusButton = frame()
            function QueueStatusButton:ShowLFGFrame(toggle) log[#log + 1] = "native"; LFGParentFrame.shown = true end
            """
        )
        source = (ADDONS / "YUI/Core/API/GroupFinder.lua").read_text(encoding="utf-8")
        lua.eval('function(source) return assert(load(source, "GroupFinder.lua"))("YUI", YUI) end')(source)
        return lua

    def test_installed_group_finder_leaves_the_queue_eye_to_blizzard(self) -> None:
        lua = self._group_finder()
        lua.execute(
            """
            opened = 0
            local function open() opened = opened + 1; return true end
            YUI.API.GroupFinder.SetQueueToggleRoute(open)
            YUI.API.GroupFinder.SetQueueToggleRoute()
            YUI.API.GroupFinder.SetQueueToggleRoute(open)
            """
        )
        g = lua.globals()
        self.assertEqual(g.hooked, 1, "a plain method write would run Blizzard's window as YUI")
        lua.execute("QueueStatusButton:ShowLFGFrame(true)")
        self.assertEqual((g.opened, g.LFGParentFrame.shown), (1, False))
        lua.execute("QueueStatusButton:ShowLFGFrame()")
        self.assertEqual((g.opened, g.LFGParentFrame.shown), (1, True))
        lua.execute("restricted = true; QueueStatusButton:ShowLFGFrame(true)")
        self.assertEqual((g.opened, g.LFGParentFrame.shown), (1, True))
        lua.execute(
            "restricted = false; YUI.API.GroupFinder.SetQueueToggleRoute(); QueueStatusButton:ShowLFGFrame(true)"
        )
        self.assertEqual((g.opened, g.LFGParentFrame.shown), (1, True))

    def test_installed_group_finder_keeps_its_listing_form_away_from_the_result_list(self) -> None:
        lua = self._group_finder()
        lua.execute("result = YUI.API.GroupFinder.OpenNativeListing()")
        g = lua.globals()
        self.assertTrue(g.result)
        self.assertEqual(list(g.log.values()), ["tab1", "show1"], "Browse must be off before the window shows")
        self.assertIsNone(g.LFGListingFrame.events["LFG_LIST_ACTIVE_ENTRY_UPDATE"])
        self.assertTrue(g.LFGListingFrame.events["GROUP_LEFT"])
        lua.execute("log = {}; hasEntry = true; listeners.LFG_LIST_ACTIVE_ENTRY_UPDATE()")
        self.assertEqual(list(g.log.values()), ["load"])
        lua.execute("log = {}; hasEntry = false; listeners.LFG_LIST_ACTIVE_ENTRY_UPDATE()")
        self.assertEqual(list(g.log.values()), ["dirty:true"])
        lua.execute(
            """
            YUI.API.GroupFinder.IsNativePublisherVisible = function() return true end
            hasEntry = true; listeners.LFG_LIST_ACTIVE_ENTRY_UPDATE(); openAfterOthersUpdate = LFGListingFrame.shown
            LFGListingFrame.PostButton.scripts.OnClick(); listeners.LFG_LIST_ACTIVE_ENTRY_UPDATE()
            """
        )
        self.assertTrue(g.openAfterOthersUpdate, "only the player's own post closes the form")
        self.assertFalse(g.LFGListingFrame.shown)

    def test_installed_group_finder_pauses_the_result_list_during_its_own_search(self) -> None:
        lua = self._group_finder()
        lua.execute("result = YUI.API.GroupFinder.SearchFromClick(2, { 797 })")
        g = lua.globals()
        self.assertTrue(g.result)
        self.assertTrue(g.duringSearch)
        self.assertEqual(
            sorted(g.LFGBrowseFrame.events.keys()), ["LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULTS_RECEIVED"]
        )

    def test_installed_compact_publisher_isolates_the_listing_form_before_touching_it(self) -> None:
        text = (ADDONS / "YUI/Core/API/GroupFinder.lua").read_text(encoding="utf-8")
        body = text[text.index("local function PrepareCompactPublisher(") : text.index("function API.OpenNativePublisher(")]
        self.assertLess(body.index("IsolateNativeListing()"), body.index("_G.LFGParentFrameTab1_OnClick()"))

    def test_installed_chat_calls_wait_while_chat_is_locked(self) -> None:
        trade = (ADDONS / "YUI/Components/TradeEnhancement/TradeHistory/TradeHistory.lua").read_text(encoding="utf-8")
        send = trade[trade.index("local function SendWhisper(") : trade.index("local function OnReceipt(")]
        self.assertLess(send.index("InChatMessagingLockdown"), send.index("pcall(sender"))
        layer = (ADDONS / "GearInsight_Forever/Layer.lua").read_text(encoding="utf-8")
        leave = layer[layer.index("local function leave(name, any)") : layer.index("function LY.SyncPub()")]
        self.assertLess(leave.index("InChatMessagingLockdown"), leave.index("leftAt[name] = now()"))

    def test_installed_auctionator_logout_saves_the_live_price_database(self) -> None:
        text = (ADDONS / "Auctionator/Source/Variables/Main.lua").read_text(encoding="utf-8")
        self.assertNotIn("readyParts = AUCTIONATOR_PRICE_DATABASE[realm]", text)
        self.assertEqual(text.count("    readyParts = nil -- local patch: the live database holds AuctionPriceFeed's login merge\n"), 1)
        self.assertIn("PartsSerialize(realm)", text)

    def test_installed_dbm_vpvv_loads_on_the_forever_client(self) -> None:
        toc = (ADDONS / "DBM-VPVV/DBM-VPVV.toc").read_text(encoding="utf-8-sig")
        interface = next(line for line in toc.splitlines() if line.startswith("## Interface:"))
        self.assertIn("16001", [part.strip() for part in interface.split(":", 1)[1].split(",")])

    def test_installed_gi_pvpbg_av_enemy_list_uses_two_short_columns(self) -> None:
        relative = "GearInsight_Forever_PvPBG/PvPBGUI.lua"
        text = (ADDONS / relative).read_text(encoding="utf-8")
        self.assertNotIn("    local PER = 20\n", text.replace("\r\n", "\n"))
        self.assertEqual(text.count('local PER = (M.map == "AV" and n <= 16) and 8 or 20'), 1)
        self.assertLess(text.index("local n = math.min(#list, 40)"), text.index('local PER = (M.map == "AV"'))
        lua = self._lua()
        parse_error = lua.eval('function(source, name) local _, error = load(source, name); return error or "" end')
        self.assertEqual(parse_error(text, relative), "", relative)

    def test_installed_gi_pvpbg_frames_anchor_beside_raid_frames_and_flag_bar(self) -> None:
        text = (ADDONS / "GearInsight_Forever_PvPBG/PvPBGUI.lua").read_text(encoding="utf-8")
        self.assertEqual(text.count('enemy = { "TOPRIGHT", 627, -170, "TOPLEFT" }'), 1)
        self.assertEqual(text.count('timer = { "TOP", 430, -110 }, timerCenter = { "TOP", 0, -110 }'), 1)
        self.assertEqual(text.count('flag = { "TOP", 0, -110 }'), 1)
        self.assertEqual(text.count("f:SetPoint(d[1], UIParent, d[4] or d[1], d[2] / s, d[3] / s)"), 1)
        self.assertNotIn("f:SetPoint(d[1], UIParent, d[1], d[2] / s, d[3] / s)", text)
        self.assertEqual(text.count('if key == "timer" and not (M.boxes.flag and M.boxes.flag:IsShown()) then d = M.DEFPOS.timerCenter end'), 1)
        self.assertLess(text.index("local function layoutFlag(show)"), text.index("local function layoutTimer(show)"))
        self.assertLess(text.index("    layoutFlag(on and"), text.index("    layoutTimer(on and"))

    def test_installed_gi_pvpbg_place_anchors_each_frame(self) -> None:
        text = (ADDONS / "GearInsight_Forever_PvPBG/PvPBGUI.lua").read_text(encoding="utf-8").replace("\r\n", "\n")
        defpos = next(line for line in text.splitlines() if line.startswith("M.DEFPOS = "))
        start = text.index("local function boxScale(key)")
        end = text.index("function M.UIStopMoving()")
        lua = self._lua()
        run = lua.eval(
            """function(defpos, body)
                local points, flagShown, saved = {}, false, nil
                local function frame(name)
                    return { name = name, ClearAllPoints = function() end,
                        SetPoint = function(self, ...) points[self.name] = { ... } end,
                        IsShown = function() return flagShown end }
                end
                local env = { UIParent = "UIParent", type = type, string = string }
                env.M = { boxes = { enemy = frame("enemy"), timer = frame("timer"), flag = frame("flag") },
                    Get = function() return nil end, Opt = function() return { pos = saved } end }
                local chunk = assert(load(defpos .. "\\n" .. body .. "\\nreturn place", "place", "t", env))
                local place = chunk()
                local function at(key, flag, pos)
                    flagShown, saved, points = flag, pos, {}
                    place(key)
                    local p = points[key]
                    return string.format("%s %s %g %g", p[1], p[3], p[4], p[5])
                end
                return at("enemy", false), at("timer", true), at("timer", false),
                    at("enemy", false, { enemy = { x = 10, y = 20 } })
            end"""
        )
        enemy, timer_flag, timer_alone, dragged = run(defpos, text[start:end])
        self.assertEqual(enemy, "TOPRIGHT TOPLEFT 627 -170")
        self.assertEqual(timer_flag, "TOP TOP 430 -110")
        self.assertEqual(timer_alone, "TOP TOP 0 -110")
        self.assertEqual(dragged, "TOPLEFT BOTTOMLEFT 10 20")

    def test_installed_gi_assignments_window_text_is_built_without_word_wrap(self) -> None:
        relative = "GearInsight_Forever_PartyUI/PartyPanel.lua"
        text = (ADDONS / relative).read_text(encoding="utf-8").replace("\r\n", "\n")
        start = text.index("local function text(parent, sz, outline)")
        body = text[start : text.index("\nend\n", start) + len("\nend\n")]
        run = self._lua().eval(
            """function(body)
                local label, wrap = {}, nil
                function label:SetFont() end
                function label:SetJustifyH() end
                function label:SetTextColor() end
                function label.SetWordWrap(self, value)
                    assert(self == label, "SetWordWrap called without its font string")
                    wrap = value
                end
                local parent = { CreateFontString = function() return label end }
                local ok, err = pcall(assert(load(body .. "return text", "text", "t", { FONT = "font" }))(), parent, 11)
                return ok, tostring(err), wrap
            end"""
        )
        ok, error, wrap = run(body)
        self.assertTrue(ok, error)
        self.assertIs(wrap, False)

    def test_installed_eui_keeps_no_character_guid_without_assigned_profiles(self) -> None:
        text = (ADDONS / "EllesmereUI/EllesmereUI_Profiles.lua").read_text(encoding="utf-8").replace("\r\n", "\n")
        start = text.index("function EllesmereUI.PreSeedSpecProfile()")
        body = text[start : text.index("    if not targetProfile then\n", start)]
        run = self._lua().eval(
            """function(body)
                local function saved(db)
                    local env = { EllesmereUIDB = db, next = next,
                        ResolveSpecProfile = function() end,
                        EllesmereUI = { CharGUID = function() return "GUID-NEW" end } }
                    assert(load(body .. "\\nend", "preseed", "t", env))()
                    env.EllesmereUI.PreSeedSpecProfile()
                    local session = db.profileSession
                    return session and session.char or "none"
                end
                return saved({}), saved({ specProfiles = {}, profileSession = { char = "GUID-OLD" } }),
                    saved({ specProfiles = { [1] = "Tank" }, profileSession = { char = "GUID-OLD" } })
            end"""
        )
        self.assertEqual(run(body), ("none", "none", "GUID-NEW"))

    def test_no_patch_targets_an_addon_removed_from_the_pack(self) -> None:
        removed = {"Skinner", "YouDontNeedThis", "Details_RaidCheck"}
        self.assertEqual([p.file for p in PATCHES if p.file.split("/")[0] in removed], [])

    def test_installed_pack_is_patched(self) -> None:
        self.assertEqual(apply_patches(ADDONS, check=True), [])


if __name__ == "__main__":
    unittest.main()
