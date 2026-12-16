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

    def test_installed_skinner_loads_forever_support_once_on_forever(self) -> None:
        toc = (ADDONS / "Skinner/Skinner.toc").read_text(encoding="utf-8")
        self.assertEqual(toc.count("Forever\\_Support.xml"), 1)
        self.assertIn(
            "Forever\\_Support.xml [AllowLoadGameType camelot] [ExcludeLoadGameType standard, classic]", toc
        )
        self.assertNotIn("[Game]\\_Support.xml", toc)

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

    def test_installed_ydnt_marks_own_yui_bags_items_only(self) -> None:
        try:
            from lupa import LuaRuntime
        except ImportError:
            self.skipTest("needs lupa: uv run --with lupa")
        lua = LuaRuntime()
        lua.execute(
            """
            marks, onEvent = {}, nil
            function hooksecurefunc(t, name, hook)
              local original = t[name]
              t[name] = function(...) local r = original(...); hook(...); return r end
            end
            function CreateFrame()
              return { RegisterEvent = function() end, SetScript = function(_, _, f) onEvent = f end }
            end
            function LibStub() return nil end
            local view = { buttonData = {} }
            function view:Bind(button, w, item) self.buttonData[button] = { item = item, window = w } end
            YUI = { YBags = { View = view, Cache = { playerKey = "me" } } }
            ns = { refreshHooks = {}, loggedIn = true, unneeded = { [5] = true } }
            function ns.SetMark(button, show) marks[button] = show end
            function ns.ItemStatus(id) return ns.unneeded[id] == true end
            function ns.DB() return { settings = { marks = true } } end
            """
        )
        source = (ADDONS / "YouDontNeedThis/Integrations.lua").read_text(encoding="utf-8")
        lua.execute(source, "YouDontNeedThis", lua.globals().ns)
        lua.execute(
            """
            onEvent(nil, "PLAYER_LOGIN")
            local function button() return { IsVisible = function() return true end } end
            bag, other, alt, guild, empty, ownBank = button(), button(), button(), button(), button(), button()
            local view = YUI.YBags.View
            view:Bind(bag, { kind = "bags" }, { itemID = 5 })
            view:Bind(other, { kind = "bags" }, { itemID = 6 })
            view:Bind(alt, { kind = "bags", owner = "alt" }, { itemID = 5 })
            view:Bind(guild, { kind = "guild", liveBank = "guild" }, { itemID = 5 })
            view:Bind(empty, { kind = "bags" }, { itemID = 5, empty = true })
            view:Bind(ownBank, { kind = "bank", owner = "me" }, { itemID = 5 })
            """
        )
        marks = lua.globals().marks
        bag, other, alt, guild, empty, own_bank = (
            lua.globals()[name] for name in ("bag", "other", "alt", "guild", "empty", "ownBank")
        )
        self.assertEqual(
            [marks[bag], marks[other], marks[alt], marks[guild], marks[empty], marks[own_bank]],
            [True, False, False, False, False, True],
        )
        lua.execute("ns.unneeded = { [6] = true }; for _, hook in ipairs(ns.refreshHooks) do hook(true) end")
        self.assertEqual([marks[bag], marks[other]], [False, True])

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

    def test_installed_auctionator_logout_saves_the_live_price_database(self) -> None:
        text = (ADDONS / "Auctionator/Source/Variables/Main.lua").read_text(encoding="utf-8")
        self.assertNotIn("readyParts = AUCTIONATOR_PRICE_DATABASE[realm]", text)
        self.assertEqual(text.count("    readyParts = nil -- local patch: the live database holds AuctionPriceFeed's login merge\n"), 1)
        self.assertIn("PartsSerialize(realm)", text)

    def test_installed_pack_is_patched(self) -> None:
        self.assertEqual(apply_patches(ADDONS, check=True), [])


if __name__ == "__main__":
    unittest.main()
