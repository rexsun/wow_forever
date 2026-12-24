import importlib.util
from contextlib import redirect_stderr, redirect_stdout
import io
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location("wtf_settings", Path(__file__).with_name("wtf_settings.py"))
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


INSTALLED = (
    "YUI", "EllesmereUI", "EllesmereUINameplates", "EllesmereUIRaidFrames", "EllesmereUIUnitFrames",
    "GearInsight_Forever", "MapUtils", "Auctionator", "Details", "GatherLite",
    "WaypointUI", "Skinner", "!BugGrabber", "CharacterUIBaseline", "AuctionPriceFeed", "DBM-Core",
)


class SettingsTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.game = self.root / "game"
        self.saved = self.game / "WTF/Account/SECRET123/SavedVariables"
        self.saved.mkdir(parents=True)
        (self.game / "Interface").mkdir()
        for addon in INSTALLED:
            folder = self.game / "Interface/AddOns" / addon
            folder.mkdir(parents=True)
            (folder / (addon + ".toc")).write_text("## Interface: 16001")
        self.state = self.root / "private"
        self.output = self.game / "Interface/Settings/WTF"
        subprocess.run(["git", "init", "-q", str(self.game)], check=True)
        (self.game / ".gitignore").write_text("/WTF/\n/Interface/.env*\n!/Interface/.env.example\n")
        self.source = self.saved / "YUI.lua"
        self.source.write_text('YUIDB = { ["profiles"] = { ["HiddenCharacter - HiddenRealm"] = { ["scale"] = 0.8, ["enabled"] = true, ["accountID"] = 1234567, ["note"] = "Name#1234", }, }, }')

    def tearDown(self):
        self.temp.cleanup()

    def export(self):
        return MODULE.export_settings(self.game, self.state)

    def test_exports_every_installed_addon_except_data_files_and_retired_addons(self):
        (self.saved / "GearInsight_Forever.lua").write_text('GearInsightForeverDB = {keysHud=false, qm={autoPlates=false}}')
        for name in ("Skinner", "WaypointUI", "Bagnon", "!BugGrabber", "BagBrother", "CharacterUIBaseline", "AuctionPriceFeed", "RXPGuides", "LootRollMover", "Blizzard_CombatLog"):
            (self.saved / (name + ".lua")).write_text('SomeDB = {enabled=true}')
        character = self.saved.parent / "Realm/Hero/SavedVariables"
        character.mkdir(parents=True)
        (character / "Skinner.lua").write_text('SkinnerCharDB = {enabled=true}')
        self.export()
        files = {p.name for p in self.output.rglob("*.json")}
        self.assertEqual(files, {"YUI.json", "GearInsight_Forever.json", "Skinner.json", "WaypointUI.json"})

    def test_data_caches_excluded_and_kept_live_by_restore(self):
        auctionator = self.saved / "Auctionator.lua"
        auctionator.write_text('AUCTIONATOR_CONFIG={undercut_percentage=5} AUCTIONATOR_SHOPPING_LISTS={{name="Herbs"}} AUCTIONATOR_PRICE_DATABASE={["PvE Horde"]={["123"]={m=500}}} AUCTIONATOR_RECENT_SEARCHES={"Secret Search"}')
        details = self.saved / "Details.lua"
        details.write_text('_detalhes_global={always_use_profile=true,__profiles={Main={row_height=14}},__char_profiles={Hero="Main"},boss_icon_cache={a=1},combat_id_global=8880} __details_backup={_exit_error={"boom"}}')
        gather = self.saved / "GatherLite.lua"
        gather.write_text('GatherLiteSettings={global={nodes={herb={1}},controlsGuideSeen=true},char={Hero={x=1}},profiles={Default={}}}')
        self.export()
        readable = MODULE.readable_snapshot(self.output, self.state)
        for wanted in ("undercut_percentage", "Herbs", "row_height", "always_use_profile", "controlsGuideSeen"):
            self.assertIn(wanted, readable)
        for unwanted in ("PRICE_DATABASE", "Secret Search", "__char_profiles", "boss_icon_cache", "combat_id_global", "__details_backup", "nodes"):
            self.assertNotIn(unwanted, readable)
        gather.write_text('GatherLiteSettings={global={nodes={ore={2}},controlsGuideSeen=false}}')
        details.write_text('_detalhes_global={always_use_profile=false,__char_profiles={Alt="Other"},combat_id_global=9999}')
        MODULE.restore_settings(self.game, self.state)
        gathered = MODULE.parse_lua(gather.read_text())['GatherLiteSettings']['global']
        self.assertEqual(gathered['nodes'], {'ore': {1: 2}})
        self.assertTrue(gathered['controlsGuideSeen'])
        restored = MODULE.parse_lua(details.read_text())['_detalhes_global']
        self.assertEqual(restored['__char_profiles'], {'Alt': 'Other'})
        self.assertEqual(restored['combat_id_global'], 9999)
        self.assertTrue(restored['always_use_profile'])
        self.assertEqual(restored['__profiles'], {'Main': {'row_height': 14}})

    def test_details_login_counters_and_shown_segment_excluded_and_kept_live_by_restore(self):
        details = self.saved / "Details.lua"
        window = 'skin="Minimalistic",bg_alpha=0.5,segmento=0,segmento_user=0,sessionId=146,sessionId_user=146,sessionType=2,sessionType_user=2,SegmentType=1,tempId=-1,overallByUser=true'
        details.write_text('_detalhes_global={tutorial={logons=258,main_help_button=258,unlock_button=3,bookmark_tutorial=false},'
                           '__profiles={Main={instances={{' + window + '}}}}}')
        self.export()
        snapshot = next(self.output.rglob('Details.json')).read_bytes()
        readable = MODULE.readable_snapshot(self.output, self.state)
        for wanted in ('unlock_button', 'bookmark_tutorial', 'Minimalistic', 'bg_alpha'):
            self.assertIn(wanted, readable)
        for unwanted in ('logons', 'main_help_button', 'segmento', 'sessionId', 'sessionType', 'SegmentType', 'tempId', 'overallByUser'):
            self.assertNotIn(unwanted, readable)

        details.write_text(details.read_text().replace('258', '259').replace('146', '1').replace('Type=2', 'Type=1').replace('Type_user=2', 'Type_user=1').replace('overallByUser=true', 'overallByUser=false'))
        self.export()
        self.assertEqual(snapshot, next(self.output.rglob('Details.json')).read_bytes())
        MODULE.restore_settings(self.game, self.state)
        restored = MODULE.parse_lua(details.read_text())['_detalhes_global']
        self.assertEqual(restored['tutorial']['logons'], 259)
        self.assertEqual(restored['__profiles']['Main']['instances'][1]['sessionId'], 1)
        self.assertEqual(restored['__profiles']['Main']['instances'][1]['skin'], 'Minimalistic')

    def test_float_noise_keeps_previous_snapshot_value(self):
        details = self.saved / "Details.lua"
        details.write_text('_detalhes_global={__profiles={Main={instances={{posicao={normal={x=296.6675109863281,y=-489.4456024169922}},row_height=14}}}}}')
        self.export()
        snapshot = next(self.output.rglob('Details.json')).read_bytes()
        details.write_text(details.read_text().replace('296.6675109863281', '296.6672973632813').replace('-489.4456024169922', '-489.4456405639648'))
        self.export()
        self.assertEqual(snapshot, next(self.output.rglob('Details.json')).read_bytes())
        details.write_text(details.read_text().replace('296.6672973632813', '310.5').replace('row_height=14', 'row_height=15'))
        self.export()
        readable = MODULE.readable_snapshot(self.output, self.state)
        self.assertIn('310.5', readable)
        self.assertIn('15', readable)
        self.assertIn('-489.4456024169922', readable)

    def test_restore_skips_snapshot_of_removed_addon(self):
        (self.saved / "Skinner.lua").write_text('SkinnerDB={profiles={Default={enabled=true}}}')
        self.export()
        for toc in (self.game / "Interface/AddOns/Skinner").glob("*.toc"):
            toc.unlink()
        (self.saved / "Skinner.lua").write_text('SkinnerDB={profiles={Default={enabled=false}}}')
        MODULE.restore_settings(self.game, self.state)
        self.assertIn('enabled=false', (self.saved / "Skinner.lua").read_text().replace(' ', ''))

    def test_privacy_and_stable_aliases(self):
        self.export()
        first = {p.relative_to(self.output): p.read_bytes() for p in self.output.rglob("*.json")}
        text = str(list(first)) + b"".join(first.values()).decode()
        for secret in ("SECRET123", "HiddenRealm", "HiddenCharacter", "Name#1234", "1234567"):
            self.assertNotIn(secret, text)
        self.assertIn("0.8", MODULE.readable_snapshot(self.output, self.state))
        self.assertIn("true", text)
        self.export()
        self.assertEqual(first, {p.relative_to(self.output): p.read_bytes() for p in self.output.rglob("*.json")})
        self.assertIn("SECRET123", (self.game / 'Interface/.env').read_text())

    def test_failure_preserves_previous_snapshot(self):
        self.export()
        before = {p: p.read_bytes() for p in self.output.rglob("*.json")}
        self.source.write_text('YUIDB = os.execute("never execute")')
        self.assertEqual(self.export().skipped, ("YUI.lua: Executable Lua is not accepted. Line 1.",))
        self.assertEqual(before, {p: p.read_bytes() for p in self.output.rglob("*.json")})

    def test_unreadable_addon_file_does_not_block_other_addons(self):
        eui = self.saved / "EllesmereUI.lua"
        eui.write_text('EllesmereUIDB = {panelScale=1.5}')
        self.export()
        yui_snapshot = next(self.output.rglob("YUI.json")).read_bytes()
        self.source.write_text('YUIDB = {\n  scale = 0.9,\n  broken = os.execute("never execute"),\n}')
        eui.write_text('EllesmereUIDB = {panelScale=1.25}')
        summary = self.export()
        self.assertEqual(summary.files, 2)
        self.assertEqual(summary.skipped, ("YUI.lua: Executable Lua is not accepted. Line 3.",))
        self.assertEqual(next(self.output.rglob("YUI.json")).read_bytes(), yui_snapshot)
        self.assertIn("1.25", MODULE.readable_snapshot(self.output, self.state))
        self.assertEqual(MODULE.check_fresh(self.game, self.state), summary.skipped)

    def test_unreadable_file_without_previous_snapshot_is_left_out(self):
        (self.saved / "EllesmereUI.lua").write_text('EllesmereUIDB = {panelScale=1.5}')
        self.source.write_text('YUIDB = {broken = os.execute("x")}')
        summary = self.export()
        self.assertEqual(summary.files, 1)
        self.assertEqual([p.name for p in self.output.rglob("*.json")], ["EllesmereUI.json"])

    def test_invalid_utf8_strings_export_and_restore_byte_for_byte(self):
        raw = b'YUIDB = {\n["note"] = "caf\xe9 \xe4\xb8",\n}\n'
        self.source.write_bytes(raw)
        self.export()
        self.assertEqual(MODULE.check_fresh(self.game, self.state), ())
        self.source.write_bytes(b'YUIDB = {\n["note"] = "changed",\n}\n')
        MODULE.restore_settings(self.game, self.state)
        restored = MODULE.parse_lua(MODULE.decode_saved(self.source.read_bytes()))
        self.assertEqual(restored, MODULE.parse_lua(MODULE.decode_saved(raw)))
        self.assertIn(b'caf\\233 \\228\\184', self.source.read_bytes())

    def test_main_reports_safe_reasons(self):
        (self.saved / "EllesmereUI.lua").write_text('EllesmereUIDB = {panelScale=1.5}')
        self.source.write_text('YUIDB = {broken = os.execute("x")}')
        argv = ["wtf_settings.py", "export", "--game-root", str(self.game), "--state", str(self.state)]
        with patch("sys.argv", argv), patch.object(MODULE, "require_game_closed"), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(MODULE.main(), 0)
        self.assertIn("Skipped YUI.lua: Executable Lua is not accepted. Line 1.; kept its previous snapshot.", out.getvalue())
        self.assertEqual(MODULE.safe_reason(FileNotFoundError(2, "missing", str(self.saved))),
                         "Settings operation failed (FileNotFoundError); no private file paths or contents are logged.")
        self.assertEqual(MODULE.safe_reason(ValueError("Source has no supported display preferences"), fixed_text=(ValueError,)),
                         "Source has no supported display preferences")
        self.assertNotIn("SECRET123", MODULE.safe_reason(ValueError(str(self.saved))))

    def test_failed_ui_baseline_refresh_does_not_block_export(self):
        settings = self.game / "Interface/Settings"
        settings.mkdir(parents=True)
        (settings / "character-ui-source.local.json").write_text('{"unexpected": true}')
        argv = ["wtf_settings.py", "export", "--game-root", str(self.game), "--state", str(self.state)]
        with patch("sys.argv", argv), patch("sys.path", [str(Path(__file__).parent), *sys.path]), \
                patch.object(MODULE, "require_game_closed"), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(MODULE.main(), 0)
        self.assertIn("Skipped UI baseline refresh: Invalid UI source configuration", out.getvalue())
        self.assertTrue(next(self.output.rglob("YUI.json")).is_file())

    def test_only_approved_files_and_settings_cvars(self):
        (self.saved / "!BugGrabber.lua").write_text('bad data containing secrets')
        (self.game / "WTF/Config.wtf").write_text('SET accountName "SECRET123"\nSET gxWindowedResolution "1920x1080"\nSET uiScale "0.75"\n')
        self.export()
        self.assertFalse(any("BugGrabber" in p.name for p in self.output.rglob("*")))
        decoded = MODULE.readable_snapshot(self.output, self.state)
        self.assertIn("1920x1080", decoded)
        self.assertNotIn("accountName", decoded)

    def test_git_index_is_untouched(self):
        subprocess.run(["git", "-C", str(self.game), "add", ".gitignore"], check=True)
        index = self.game / ".git/index"
        before = index.read_bytes()
        self.export()
        self.assertEqual(before, index.read_bytes())

    def test_local_review_decodes_keys_and_values(self):
        self.export()
        decoded = MODULE.readable_snapshot(self.output, self.state)
        self.assertIn('scale', decoded)
        self.assertIn('HiddenCharacter - HiddenRealm', decoded)

    def test_parser_handles_lua_escaping_comments_and_arrays(self):
        parsed = MODULE.parse_lua('DB = { "a\\n\\065", -- trailing\n [2] = false, ["nested"] = {value = -1.25e2;}, }')
        self.assertEqual(parsed["DB"][1], "a\nA")
        self.assertEqual(parsed["DB"]["nested"]["value"], -125)

    def test_parser_keeps_comments_names_numbers_and_errors(self):
        parsed = MODULE.parse_lua('--[==[ long\n]] comment ]==] DB = { a = 0x1F, b = .5, c = 1e3, -- end\n d = nil; ["e"]=true }\nOther = "x";')
        self.assertEqual(parsed, {"DB": {"a": 31, "b": 0.5, "c": 1000.0, "e": True}, "Other": "x"})
        for text in ('DB = { a = print("x") }', 'DB = { a = 1, a = 2 }', 'DB = { "open', '--[[ never closed'):
            with self.assertRaises(MODULE.SettingsError):
                MODULE.parse_lua(text)

    def test_parser_is_linear_on_large_saved_variables(self):
        # Large live files (YUI.lua is several MB) once took minutes to parse because every token copied the rest of the text.
        value = {"DB": {f"profile{i}": {"scale": i / 7, "enabled": i % 2 == 0, "name": f"Name {i}", "list": {1: i, 2: -i}} for i in range(25000)}}
        text = MODULE.serialize_lua(value)
        self.assertGreater(len(text), 2_000_000)
        started = time.perf_counter()
        self.assertEqual(MODULE.parse_lua(text), value)
        self.assertLess(time.perf_counter() - started, 5)

    def test_lock_excludes_another_exporter(self):
        with MODULE.state_lock(self.state):
            with self.assertRaises(MODULE.SettingsError):
                self.export()

    def test_missing_private_map_does_not_reassign_existing_aliases(self):
        self.export()
        (self.game / 'Interface/.env').unlink()
        with self.assertRaises(MODULE.SettingsError):
            self.export()

    def test_dry_run_does_not_publish_or_save_map(self):
        MODULE.export_settings(self.game, self.state, dry_run=True)
        self.assertFalse(self.output.exists())
        self.assertFalse((self.game / 'Interface/.env').exists())
        with self.assertRaises(MODULE.SettingsError):
            MODULE.check_fresh(self.game, self.state)

    def test_check_requires_a_recorded_export(self):
        with self.assertRaises(MODULE.SettingsError):
            MODULE.check_fresh(self.game, self.state)

    def test_check_detects_settings_saved_after_export(self):
        self.export()
        MODULE.check_fresh(self.game, self.state)
        self.source.write_text(self.source.read_text().replace('0.8', '0.9'))
        with self.assertRaises(MODULE.SettingsError):
            MODULE.check_fresh(self.game, self.state)
        self.export()
        MODULE.check_fresh(self.game, self.state)

    def test_check_detects_added_and_removed_approved_files(self):
        self.export()
        extra = self.saved / "EllesmereUI.lua"
        extra.write_text('EllesmereUIDB = {activeProfile="Default"}')
        with self.assertRaises(MODULE.SettingsError):
            MODULE.check_fresh(self.game, self.state)
        self.export()
        extra.unlink()
        with self.assertRaises(MODULE.SettingsError):
            MODULE.check_fresh(self.game, self.state)

    def test_check_ignores_unapproved_files(self):
        self.export()
        (self.saved / "LootRollMover.lua").write_text('LRMDB = {}')
        (self.saved / "BagBrother.lua").write_text('BrotherBags = {}')
        character = self.saved.parent / "Realm/Hero/SavedVariables"
        character.mkdir(parents=True)
        (character / "YUI.lua").write_text('YUI_CHAR = {}')
        MODULE.check_fresh(self.game, self.state)
        (self.saved / "WaypointUI.lua").write_text('WaypointDB_Global = {}')
        with self.assertRaises(MODULE.SettingsError):
            MODULE.check_fresh(self.game, self.state)

    def test_restart_before_publication_preserves_snapshot(self):
        self.export()
        before = {p: p.read_bytes() for p in self.output.rglob("*.json")}
        def restarted():
            raise MODULE.SettingsError("Game restarted")
        with self.assertRaises(MODULE.SettingsError):
            MODULE.export_settings(self.game, self.state, before_publish=restarted)
        self.assertEqual(before, {p: p.read_bytes() for p in self.output.rglob("*.json")})

    def test_numeric_keys_are_also_private(self):
        self.source.write_text('DB = { [123456789] = { ["scale"] = 0.75 } }')
        self.export()
        self.assertNotIn("123456789", "".join(p.read_text() for p in self.output.rglob("*.json")))

    def test_unknown_numeric_identity_fields_are_private(self):
        self.source.write_text('DB = { ["unexpectedField"] = 987654321, ["scale"] = 0.85 }')
        self.export()
        text = "".join(p.read_text() for p in self.output.rglob("*.json"))
        self.assertNotIn("987654321", text)
        self.assertIn("0.85", MODULE.readable_snapshot(self.output, self.state))

    def test_invalid_alias_map_cannot_publish_private_text(self):
        self.export()
        data = MODULE.load_aliases(self.game)
        data["strings"]["scale"] = "SECRET123"
        with self.assertRaises(MODULE.SettingsError):
            MODULE.save_aliases(self.game, data)

    def test_env_variables_preserve_quotes_unicode_and_multiline_values(self):
        path = self.game / 'Interface/.env'
        path.write_text('WTF_SETTINGS_STATE_DIR=\'D:\\Private\\Settings\'\nWTF_MAP_VERSION=1\n')
        data = {'version':1,'strings':{'a"\\\né':'text-0000001'},'numbers':{'0.85':'number-0000001'}}
        MODULE.save_aliases(self.game, data)
        self.assertEqual(MODULE.load_aliases(self.game), data)
        self.assertEqual(MODULE.read_env(path)['WTF_SETTINGS_STATE_DIR'], 'D:\\Private\\Settings')

    def test_private_env_must_be_ignored_and_untracked(self):
        (self.game / '.gitignore').write_text('/WTF/\n')
        with self.assertRaises(MODULE.SettingsError):
            self.export()

    def test_invalid_alias_variable_is_rejected(self):
        path = self.game / 'Interface/.env'
        path.write_text('WTF_MAP_VERSION=1\nWTF_TEXT_SECRET="scale"\n')
        with self.assertRaises(MODULE.SettingsError):
            MODULE.load_aliases(self.game)

    def test_example_only_env_cannot_reassign_existing_snapshots(self):
        self.export()
        before = {p: p.read_bytes() for p in self.output.rglob('*.json')}
        (self.game / 'Interface/.env').write_text('WTF_MAP_VERSION=1\n')
        with self.assertRaises(MODULE.SettingsError):
            self.export()
        self.assertEqual(before, {p: p.read_bytes() for p in self.output.rglob('*.json')})

    def test_local_review_includes_untracked_baseline(self):
        self.export()
        stream = io.StringIO()
        with redirect_stdout(stream):
            MODULE.review(self.game, self.state)
        self.assertIn('scale', stream.getvalue())
        self.assertIn('0.8', stream.getvalue())

    def test_new_source_file_during_export_defers_publication(self):
        self.export()
        before = {p: p.read_bytes() for p in self.output.rglob("*.json")}
        def add_file():
            (self.saved / 'EllesmereUI.lua').write_text('DB = {scale = 1}')
        with self.assertRaises(MODULE.SettingsError):
            MODULE.export_settings(self.game, self.state, before_publish=add_file)
        self.assertEqual(before, {p: p.read_bytes() for p in self.output.rglob("*.json")})

    def test_restore_round_trip_and_private_backup(self):
        expected = MODULE.parse_lua(self.source.read_text())
        self.export()
        snapshots = {p: p.read_bytes() for p in self.output.rglob('*.json')}
        private = (self.game / 'Interface/.env').read_bytes()
        subprocess.run(['git', '-C', str(self.game), 'add', '.gitignore'], check=True)
        index = (self.game / '.git/index').read_bytes()
        changed = b'YUIDB = { ["scale"] = 0.1 }\n'
        self.source.write_bytes(changed)
        count, backup = MODULE.restore_settings(self.game, self.state)
        self.assertEqual(count, 1)
        self.assertEqual(expected, MODULE.parse_lua(self.source.read_text()))
        self.assertEqual((backup / self.source.relative_to(self.game / 'WTF')).read_bytes(), changed)
        self.assertEqual(snapshots, {p: p.read_bytes() for p in self.output.rglob('*.json')})
        self.assertEqual(private, (self.game / 'Interface/.env').read_bytes())
        self.assertEqual(index, (self.game / '.git/index').read_bytes())

    def test_restore_keeps_only_the_two_newest_backups(self):
        self.export()
        backups = self.state / 'backups'
        for stamp in ('20261101-000000-aaaaaaaa', '20261102-000000-bbbbbbbb'):
            (backups / ('restore-' + stamp)).mkdir(parents=True)
        (backups / 'manual-20261101').mkdir()
        self.source.write_bytes(b'YUIDB = { ["scale"] = 0.1 }\n')
        _, backup = MODULE.restore_settings(self.game, self.state)
        kept = sorted(path.name for path in backups.iterdir())
        self.assertEqual(kept, ['manual-20261101', 'restore-20261102-000000-bbbbbbbb', backup.name])

    def test_restore_preserves_config_identity_and_unrepresented_files(self):
        config = self.game / 'WTF/Config.wtf'
        config.write_text('SET accountName "SECRET123"\nSET uiScale "0.8"\n')
        self.export()
        config.write_text('SET accountName "CURRENT456"\nSET uiScale "0.5"\nSET gamma "1.2"\n')
        other = self.saved / 'OtherAddon.lua'
        other.write_text('OtherDB = { untouched = true }')
        MODULE.restore_settings(self.game, self.state)
        self.assertIn('SET accountName "CURRENT456"', config.read_text())
        self.assertIn('SET uiScale "0.8"', config.read_text())
        self.assertIn('SET gamma "1.2"', config.read_text())
        self.assertEqual(other.read_text(), 'OtherDB = { untouched = true }')

    def test_restore_missing_file_in_existing_account(self):
        self.export()
        self.source.unlink()
        MODULE.restore_settings(self.game, self.state)
        self.assertIn('YUIDB', self.source.read_text())

    def test_restore_dry_run_preserves_live_bundle_map_and_index(self):
        self.export()
        self.source.write_text('YUIDB = { changed = true }')
        before = {p: p.read_bytes() for p in self.game.rglob('*') if p.is_file()}
        private = (self.game / 'Interface/.env').read_bytes()
        count, backup = MODULE.restore_settings(self.game, self.state, dry_run=True)
        self.assertEqual(count, 1)
        self.assertIsNone(backup)
        self.assertEqual(before, {p: p.read_bytes() for p in self.game.rglob('*') if p.is_file()})
        self.assertEqual(private, (self.game / 'Interface/.env').read_bytes())
        self.assertFalse((self.state / 'backups').exists())

    def test_restore_rejects_unknown_alias_before_writes(self):
        self.export()
        snapshot = next(self.output.rglob('YUI.json'))
        data = json.loads(snapshot.read_text())
        data['$table'][0]['key'] = {'$text':'text-9999999'}
        snapshot.write_text(json.dumps(data))
        before = self.source.read_bytes()
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(self.game, self.state)
        self.assertEqual(before, self.source.read_bytes())

    def test_restore_rejects_mapped_path_traversal(self):
        self.export()
        data = MODULE.load_aliases(self.game)
        token = data['strings'].pop('SECRET123')
        data['strings']['..'] = token
        MODULE.save_aliases(self.game, data)
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(self.game, self.state)

    def test_restore_does_not_recreate_missing_account(self):
        self.export()
        account = self.game / 'WTF/Account/SECRET123'
        account.rename(account.with_name('CURRENT456'))
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(self.game, self.state)
        self.assertFalse(account.exists())

    def test_restore_rolls_back_all_previous_replacements(self):
        config = self.game / 'WTF/Config.wtf'
        config.write_text('SET uiScale "0.8"\n')
        self.export()
        config.write_text('SET uiScale "0.5"\n')
        self.source.write_text('YUIDB = { changed = true }')
        original_config = config.read_bytes()
        original_lua = self.source.read_bytes()
        real_write = MODULE.atomic_bytes
        calls = []
        def fail_second(path, content):
            calls.append(path)
            if len(calls) == 2:
                raise OSError('Simulated replacement failure')
            return real_write(path, content)
        with patch.object(MODULE, 'atomic_bytes', side_effect=fail_second):
            with self.assertRaises(MODULE.SettingsError):
                MODULE.restore_settings(self.game, self.state)
        self.assertEqual(original_config, config.read_bytes())
        self.assertEqual(original_lua, self.source.read_bytes())

    def test_restore_restart_refusal_before_writes(self):
        self.export()
        before = self.source.read_bytes()
        def restarted():
            raise MODULE.SettingsError('Game restarted')
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(self.game, self.state, before_publish=restarted)
        self.assertEqual(before, self.source.read_bytes())

    def test_restore_lua_strings_are_not_executable(self):
        value = {'DB': {'quote': '"\\\n\x00é', 'payload': 'os.execute("never")', 1: False}}
        serialized = MODULE.serialize_lua(value)
        self.assertEqual(value, MODULE.parse_lua(serialized))

    def test_restore_rejects_unapproved_cvar(self):
        config = self.game / 'WTF/Config.wtf'
        config.write_text('SET uiScale "0.8"\n')
        self.export()
        data = MODULE.load_aliases(self.game)
        token = data['strings'].pop('uiScale')
        data['strings']['accountName'] = token
        MODULE.save_aliases(self.game, data)
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(self.game, self.state)

    def test_restore_rejects_raw_text_in_snapshot(self):
        self.export()
        snapshot = next(self.output.rglob('YUI.json'))
        data = json.loads(snapshot.read_text())
        data['$table'][0]['value'] = 'os.execute("never")'
        snapshot.write_text(json.dumps(data))
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(self.game, self.state)

    def test_restore_rolls_back_new_files_on_failure(self):
        config = self.game / 'WTF/Config.wtf'
        config.write_text('SET uiScale "0.8"\n')
        self.export()
        config.unlink()
        self.source.write_text('YUIDB = { changed = true }')
        real_write = MODULE.atomic_bytes
        calls = []
        def fail_second(path, content):
            calls.append(path)
            if len(calls) == 2:
                raise OSError('Simulated replacement failure')
            return real_write(path, content)
        with patch.object(MODULE, 'atomic_bytes', side_effect=fail_second):
            with self.assertRaises(MODULE.SettingsError):
                MODULE.restore_settings(self.game, self.state)
        self.assertFalse(config.exists())
        self.assertEqual(self.source.read_text(), 'YUIDB = { changed = true }')

    def test_restore_serializes_escaped_utf8_and_binary_bytes(self):
        self.assertEqual(MODULE.parse_lua(r'DB = {text = "\195\169", binary = "\255"}'), {'DB': {'text': 'é', 'binary': '\udcff'}})
        self.assertEqual(MODULE.parse_lua(MODULE.serialize_lua({'DB': {'text': 'é', 'binary': '\udcff'}})), {'DB': {'text': 'é', 'binary': '\udcff'}})

    def test_restore_empty_config_preserves_exact_bytes(self):
        original = b'SET accountName "SECRET123"'
        self.assertEqual(MODULE.merge_config(original, {}), original)

    def test_restore_rejects_lua_keyword_global(self):
        with self.assertRaises(MODULE.SettingsError):
            MODULE.serialize_lua({'end': 1})

    def test_character_only_gameplay_does_not_change_export(self):
        character = self.saved.parent / 'Realm/Hero/SavedVariables'
        character.mkdir(parents=True)
        personal = character / 'YUI.lua'
        personal.write_text('PersonalDB = {xp=100}')
        self.source.write_text('YUI_DB = {profiles={Default={scale=0.8}}, profileKeys={Hero="Default"}, char={Hero={xp=100, gold=50}}, global={Gold={Hero=50}, settingsWindowScale=1}, realm={Realm={data=true}}}')
        self.export()
        before = {p.relative_to(self.output): p.read_bytes() for p in self.output.rglob('*.json')}
        self.assertEqual(len(before), 1)
        self.source.write_text('YUI_DB = {profiles={Default={scale=0.8}}, profileKeys={Other="Default"}, char={Hero={xp=500, gold=90}}, global={Gold={Hero=90}, settingsWindowScale=1}, realm={Realm={data=false}}}')
        personal.write_text('PersonalDB = {xp=500}')
        self.export()
        self.assertEqual(before, {p.relative_to(self.output): p.read_bytes() for p in self.output.rglob('*.json')})
        readable = MODULE.readable_snapshot(self.output, self.state)
        self.assertNotIn('Hero', readable)
        self.assertNotIn('Gold', readable)
        self.assertIn('scale', readable)

    def test_runtime_caches_are_excluded_without_removing_display_preferences(self):
        self.source.write_text('YUI_DB={profiles={Default={YHUD={enabled=true,nativePreviewCache={characters={Hero={xp=5}}}}, YActionBar={runtime={blocked=true},bars={main={size=36}}}, YChat={history={enabled=true,limit=200}}}},global={WhisperManager={history={"private message"}},MailAssistant={characters={Hero={}}},inputHistoryByCharacter={Hero={"private input"}},installedCharsByClient={Hero=true}}}')
        self.export()
        readable = MODULE.readable_snapshot(self.output, self.state)
        for unwanted in ('nativePreviewCache', 'runtime', 'Hero', 'private message', 'private input'):
            self.assertNotIn(unwanted, readable)
        for wanted in ('size', 'limit', 'enabled'):
            self.assertIn(wanted, readable)

    def test_yui_captured_position_fallbacks_are_excluded_and_restore_keeps_live(self):
        placement = '{anchor={point="BOTTOM",relative="Mover",relativePoint="TOP"},offset={x=0,y=4},fallback={anchor={point="LEFT",relative="UIParent",relativePoint="LEFT"},offset={x=1,y=-135},version=2}}'
        self.source.write_text('YUI_DB={profiles={Default={layout={frames={chatbar=' + placement + '}},'
                               'SettingsConfigSetsV2={providers={bars={items={u1={data={screenPosition={main=' + placement + '}}}}}}},'
                               'YHUD={profile={layout={placements={group=' + placement + '}},entries={slot={contract={fallback="hide"}}}}}}}}')
        self.export()
        snapshot = next(self.output.rglob('YUI.json'))
        aliases = MODULE.load_aliases(self.game)
        reverse = {k: {v: a for a, v in aliases[k].items()} for k in ('strings', 'numbers')}
        profile = MODULE.restore_decode(json.loads(snapshot.read_bytes()), reverse)['YUI_DB']['profiles']['Default']
        expected = {'anchor': {'point': 'BOTTOM', 'relative': 'Mover', 'relativePoint': 'TOP'}, 'offset': {'x': 0, 'y': 4}}
        self.assertEqual(profile['layout']['frames']['chatbar'], expected)
        self.assertEqual(profile['SettingsConfigSetsV2']['providers']['bars']['items']['u1']['data']['screenPosition']['main'], expected)
        self.assertEqual(profile['YHUD']['profile']['layout']['placements']['group'], expected)
        self.assertEqual(profile['YHUD']['profile']['entries']['slot']['contract']['fallback'], 'hide')

        live = MODULE.parse_lua(self.source.read_text())
        live['YUI_DB']['profiles']['Default']['layout']['frames']['chatbar']['fallback']['offset']['y'] = 345
        self.source.write_text(MODULE.serialize_lua(live))
        self.export()
        self.assertEqual(snapshot.read_bytes(), next(self.output.rglob('YUI.json')).read_bytes())
        MODULE.restore_settings(self.game, self.state)
        restored = MODULE.parse_lua(self.source.read_text())['YUI_DB']['profiles']['Default']
        self.assertEqual(restored['layout']['frames']['chatbar']['fallback']['offset']['y'], 345)

    def test_gearinsight_exports_preferences_without_character_or_navigation_state(self):
        gear = self.saved / 'GearInsight_Forever.lua'
        gear.write_text('GearInsightForeverDB={keysHud=false,collect=true,leveling={shown=false,pos={"CENTER",0,0}},minimap={angle=90},qm={autoPlates=false,share=true,declined={Hero=true},busy={Hero=true}},ui={page="tier",planRange={Hero={1,60}}},chars={Hero={level=26}},uid="private-id",buildPick={Hero="tank"},wish={123},loot={456},autoExport={stats="private"}}')
        self.export()
        snapshot = next(self.output.rglob('GearInsight_Forever.json'))
        aliases = MODULE.load_aliases(self.game)
        reverse = {k: {v: a for a, v in aliases[k].items()} for k in ('strings', 'numbers')}
        actual = MODULE.restore_decode(json.loads(snapshot.read_bytes()), reverse)
        self.assertEqual(actual, {'GearInsightForeverDB': {'keysHud': False, 'collect': True, 'leveling': {'shown': False, 'pos': {1: 'CENTER', 2: 0, 3: 0}}, 'minimap': {'angle': 90}, 'qm': {'autoPlates': False, 'share': True}}})

    def test_restore_preserves_current_excluded_data_even_from_old_snapshots(self):
        self.source.write_text('YUI_DB={profiles={Default={scale=0.8,YHUD={enabled=false,nativePreviewCache={characters={Hero={xp=100}}}}}},char={Hero={xp=100}},profileKeys={Hero="Default"},global={Gold={Hero=5},settingsWindowScale=1}}')
        self.export()
        snapshot = next(self.output.rglob('YUI.json'))
        aliases = MODULE.load_aliases(self.game)
        legacy = MODULE.Aliases(aliases).encode(MODULE.parse_lua(self.source.read_text()))
        MODULE.save_aliases(self.game, aliases)
        snapshot.write_text(json.dumps(legacy))
        current = {'YUI_DB': {'profiles': {'Default': {'scale': 0.4, 'YHUD': {'enabled': True, 'nativePreviewCache': {'characters': {'Hero': {'xp': 900}}}}}, 'New': {'YHUD': {'nativePreviewCache': {'characters': {'Alt': {}}}}}}, 'char': {'Hero': {'xp': 900}}, 'profileKeys': {'Hero': 'New'}, 'global': {'Gold': {'Hero': 90}, 'settingsWindowScale': 2}}}
        self.source.write_text(MODULE.serialize_lua(current))
        MODULE.restore_settings(self.game, self.state)
        actual = MODULE.parse_lua(self.source.read_text())['YUI_DB']
        self.assertEqual(actual['char'], {'Hero': {'xp': 900}})
        self.assertEqual(actual['profileKeys'], {'Hero': 'New'})
        self.assertEqual(actual['global'], {'Gold': {'Hero': 90}, 'settingsWindowScale': 1})
        self.assertEqual(actual['profiles']['Default']['scale'], 0.8)
        self.assertFalse(actual['profiles']['Default']['YHUD']['enabled'])
        self.assertEqual(actual['profiles']['Default']['YHUD']['nativePreviewCache']['characters']['Hero']['xp'], 900)
        self.assertIn('New', actual['profiles'])

    def test_ellesmere_character_cache_excluded_but_spec_layouts_retained(self):
        (self.saved / 'EllesmereUI.lua').write_text('EllesmereUIDB={lastSpecByChar={Hero=1},restoreOnUninstall={chars={Hero={cvar=1}}},lastLoginVersion="9.5.5",patchDotPending=true,activeProfile="Default",specProfiles={[1]="Default"},profiles={Default={fonts={global="Font"},_migrations={fixed=true}}}}')
        self.export()
        readable = MODULE.readable_snapshot(self.output, self.state)
        for unwanted in ('lastSpecByChar', 'lastLoginVersion', 'patchDotPending', 'Hero'):
            self.assertNotIn(unwanted, readable)
        for wanted in ('specProfiles', 'Font', '_migrations'):
            self.assertIn(wanted, readable)

    def test_ellesmere_learned_flight_data_excluded_and_kept_live(self):
        eui = self.saved / 'EllesmereUI.lua'
        eui.write_text('EllesmereUIDB={flightTimer={times={["23:40"]=416.8},speed=30.3,width=500}}')
        self.export()
        readable = MODULE.readable_snapshot(self.output, self.state)
        for unwanted in ('times', '23:40', 'speed'):
            self.assertNotIn(unwanted, readable)
        self.assertIn('width', readable)

        eui.write_text('EllesmereUIDB={flightTimer={times={["23:40"]=416.9,["3203:17"]=328.5},speed=30.2,width=400}}')
        MODULE.restore_settings(self.game, self.state)
        self.assertEqual(MODULE.parse_lua(eui.read_text())['EllesmereUIDB']['flightTimer'],
                         {'times': {'23:40': 416.9, '3203:17': 328.5}, 'speed': 30.2, 'width': 500})

    def test_runtime_markers_in_ellesmere_dbm_mods_and_yui_config_sets_excluded_and_kept_live(self):
        (self.saved / 'EllesmereUI.lua').write_text('EllesmereUIDB={cogSeen="abcde",inlineCogTipSeen=true,activeProfile="Default"}')
        dbm = self.saved / 'DBM-Party-Vanilla.lua'
        (self.game / 'Interface/AddOns/DBM-Party-Vanilla').mkdir()
        (self.game / 'Interface/AddOns/DBM-Party-Vanilla/DBM-Party-Vanilla.toc').write_text('## Interface: 16001')
        dbm.write_text('DBMPartyVanilla_AllSavedVars={Hero={talent1="Elemental",Fairbanks={{Enabled=true,talentWarn=true}}}}')
        self.source.write_text('YUI_DB={profiles={Default={SettingsConfigSetsV2={providers={yhud={items={u1={createdAt=100,updatedAt=200,data={size=36}}}}}}}}}')
        self.export()
        readable = MODULE.readable_snapshot(self.output, self.state)
        for unwanted in ('cogSeen', 'inlineCogTipSeen', 'talent1', 'Elemental', 'updatedAt'):
            self.assertNotIn(unwanted, readable)
        for wanted in ('activeProfile', 'Fairbanks', 'talentWarn', 'createdAt', 'size'):
            self.assertIn(wanted, readable)

        dbm.write_text(dbm.read_text().replace('Elemental', 'Restoration'))
        self.source.write_text(self.source.read_text().replace('updatedAt=200', 'updatedAt=300'))
        MODULE.restore_settings(self.game, self.state)
        self.assertEqual(MODULE.parse_lua(dbm.read_text())['DBMPartyVanilla_AllSavedVars']['Hero']['talent1'], 'Restoration')
        item = MODULE.parse_lua(self.source.read_text())['YUI_DB']['profiles']['Default']['SettingsConfigSetsV2']['providers']['yhud']['items']['u1']
        self.assertEqual(item['updatedAt'], 300)

    def test_restore_skips_legacy_character_files_and_missing_character_folders(self):
        self.export()
        aliases = MODULE.load_aliases(self.game)
        encoder = MODULE.Aliases(aliases)
        realm, hero = encoder.text('Realm'), encoder.text('Hero')
        account = aliases['strings']['SECRET123']
        legacy = self.output / 'scopes/Account' / account / realm / hero / 'SavedVariables/YUI.json'
        legacy.parent.mkdir(parents=True)
        legacy.write_text(json.dumps(encoder.encode({'PersonalDB': {'xp': 1}})))
        MODULE.save_aliases(self.game, aliases)
        count, _ = MODULE.restore_settings(self.game, self.state)
        self.assertEqual(count, 1)
        self.assertFalse((self.saved.parent / 'Realm').exists())

    def test_restore_gearinsight_preserves_current_character_data_and_unknown_fields(self):
        gear = self.saved / 'GearInsight_Forever.lua'
        gear.write_text('GearInsightForeverDB={keysHud=false,chars={Hero={level=10}},qm={autoPlates=false,declined={Old=true}},futureRecords={Hero=100}}')
        self.export()
        gear.write_text('GearInsightForeverDB={keysHud=true,chars={Hero={level=26}},qm={autoPlates=true,declined={New=true}},futureRecords={Hero=900}}')
        MODULE.restore_settings(self.game, self.state)
        actual = MODULE.parse_lua(gear.read_text())
        self.assertEqual(actual, {'GearInsightForeverDB': {'keysHud': False, 'chars': {'Hero': {'level': 26}}, 'qm': {'autoPlates': False, 'declined': {'New': True}}, 'futureRecords': {'Hero': 900}}})

    def test_dbm_runtime_state_excluded_but_profile_options_kept(self):
        (self.saved / 'DBM-Core.lua').write_text('DBM_AllSavedOptions={Default={AutoRespond=false,CountdownVoice="Hao",CoreSavedRevision=20261127,RestoreSettingBreakTimer="300/1795894779",musicPlaying=true}}\nDBM_MinimapIcon={hide=true}\nDBM_Keystones={keys={["Groupmate-Realm"]={level=5}}}\nDBM_AnnoyingPopupDisables={Vanilla=1795894780}\n')
        self.export()
        snapshot = next(self.output.rglob('DBM-Core.json'))
        aliases = MODULE.load_aliases(self.game)
        reverse = {k: {v: a for a, v in aliases[k].items()} for k in ('strings', 'numbers')}
        actual = MODULE.restore_decode(json.loads(snapshot.read_bytes()), reverse)
        self.assertEqual(actual, {'DBM_AllSavedOptions': {'Default': {'AutoRespond': False, 'CountdownVoice': 'Hao'}}, 'DBM_MinimapIcon': {'hide': True}})
        for secret in ('Groupmate-Realm', '1795894779', '1795894780', '20261127'):
            self.assertNotIn(secret, MODULE.readable_snapshot(self.output, self.state))

    def test_maputils_exports_top_level_preferences_only(self):
        (self.saved / 'MapUtils.lua').write_text('MAUTTAB={INSTANCEPLAYERPOS=true,MAPSTYLE="MIXED",WORLDMAPPINS_ENABLED=false,minimapPos=0,flightKnowledgeVersion=4,WINDOWHEIGHT=683,TRANSPORTSYNC={forever={{s="Friend Name",b="71139"}}},flightKnowledge={["Player-1-0001"]={[58]=true}},SHAREDSETTINGS={INSTANCEPLAYERPOS=1795894779},WHATSNEW={enabled=false},FutureTable={secret="Hidden#1"}}')
        self.export()
        snapshot = next(self.output.rglob('MapUtils.json'))
        aliases = MODULE.load_aliases(self.game)
        reverse = {k: {v: a for a, v in aliases[k].items()} for k in ('strings', 'numbers')}
        actual = MODULE.restore_decode(json.loads(snapshot.read_bytes()), reverse)
        self.assertEqual(actual, {'MAUTTAB': {'INSTANCEPLAYERPOS': True, 'MAPSTYLE': 'MIXED', 'WORLDMAPPINS_ENABLED': False, 'minimapPos': 0, 'FutureTable': {}}})
        for secret in ('Friend Name', 'Player-1-0001', 'Hidden#1', '1795894779'):
            self.assertNotIn(secret, MODULE.readable_snapshot(self.output, self.state))

    def test_restore_maputils_switches_preference_and_keeps_runtime_data(self):
        saved = self.saved / 'MapUtils.lua'
        saved.write_text('MAUTTAB={INSTANCEPLAYERPOS=true,MAPSTYLE="MIXED"}')
        self.export()
        saved.write_text('MAUTTAB={INSTANCEPLAYERPOS=false,MAPSTYLE="MIXED",WINDOWHEIGHT=500,flightKnowledge={Hero={[58]=true}},SHAREDSETTINGS={INSTANCEPLAYERPOS=1795000000},FutureTable={kept=true}}')
        MODULE.restore_settings(self.game, self.state)
        actual = MODULE.parse_lua(saved.read_text())
        self.assertEqual(actual, {'MAUTTAB': {'INSTANCEPLAYERPOS': True, 'MAPSTYLE': 'MIXED', 'WINDOWHEIGHT': 500, 'flightKnowledge': {'Hero': {58: True}}, 'SHAREDSETTINGS': {'INSTANCEPLAYERPOS': 1795000000}, 'FutureTable': {'kept': True}}})

    def test_restore_missing_file_never_resurrects_legacy_character_data(self):
        self.source.write_text('YUI_DB={profiles={Default={scale=0.8}},char={Hero={xp=10}},global={Gold={Hero=50}}}')
        self.export()
        snapshot = next(self.output.rglob('YUI.json'))
        aliases = MODULE.load_aliases(self.game)
        legacy = MODULE.Aliases(aliases).encode(MODULE.parse_lua(self.source.read_text()))
        MODULE.save_aliases(self.game, aliases)
        snapshot.write_text(json.dumps(legacy))
        self.source.unlink()
        MODULE.restore_settings(self.game, self.state)
        self.assertEqual(MODULE.parse_lua(self.source.read_text()), {'YUI_DB': {'profiles': {'Default': {'scale': 0.8}}, 'global': {}}})

    def use_publishable_source(self):
        self.source.write_text('YUIDB = { ["profiles"] = { ["HiddenCharacter - HiddenRealm"] = { ["scale"] = 0.8, ["enabled"] = true, }, }, }')

    def public_map_path(self):
        return self.game / 'Interface/Settings/public-map.env'

    def test_export_refuses_public_map_with_battletag(self):
        summary = self.export()
        self.assertFalse(self.public_map_path().exists())
        self.assertEqual(len(summary.public), 1)
        self.assertTrue(summary.public[0].startswith('YUI '))
        self.assertNotIn('Name#1234', summary.public[0])

    def test_export_writes_public_map_without_private_names(self):
        self.use_publishable_source()
        summary = self.export()
        self.assertEqual(summary.public, ())
        text = self.public_map_path().read_text(encoding='utf-8')
        for private in ('SECRET123', 'HiddenCharacter', 'HiddenRealm'):
            self.assertNotIn(private, text)
        account = MODULE.load_aliases(self.game)['strings']['SECRET123'].split('-')[1]
        self.assertNotIn('WTF_TEXT_' + account, text)
        used = {match.group(0) for p in self.output.rglob('*.json') for match in re.finditer(r'(?:text|number)-\d{7}', p.read_text())}
        used.discard('text-' + account)
        self.assertTrue(used)
        lines = text.splitlines()
        for alias in used:
            kind, digits = alias.split('-')
            self.assertTrue(any(line.startswith(f'WTF_{kind.upper()}_{digits}=') for line in lines), alias)
        data = MODULE.load_public_map(self.game)
        reverse = {name: {v: k for k, v in data[name].items()} for name in ('strings', 'numbers')}
        decoded = MODULE.restore_decode(json.loads(next(self.output.rglob('YUI.json')).read_bytes()), reverse)
        self.assertEqual(decoded['YUIDB']['profiles'][self.public_profile_name()]['scale'], 0.8)

    def test_export_dry_run_writes_no_public_map(self):
        self.use_publishable_source()
        MODULE.export_settings(self.game, self.state, dry_run=True)
        self.assertFalse(self.public_map_path().exists())

    def test_export_keeps_old_map_when_gate_refuses(self):
        self.use_publishable_source()
        self.export()
        before = self.public_map_path().read_bytes()
        with (self.game / 'Interface/.env').open('a', encoding='utf-8') as env:
            env.write('WTF_PUBLIC_DENY="Herbs"\n')
        (self.saved / 'Auctionator.lua').write_text('AUCTIONATOR_SHOPPING_LISTS={{name="Herbs"}}')
        summary = self.export()
        self.assertEqual(before, self.public_map_path().read_bytes())
        self.assertEqual(len(summary.public), 1)
        self.assertTrue(summary.public[0].startswith('Auctionator '))
        self.assertNotIn('Herbs', summary.public[0])

    def test_export_map_write_error_is_a_refusal_not_a_failure(self):
        self.use_publishable_source()
        real = MODULE.atomic_text

        def locked(path, text):
            if Path(path).name == 'public-map.env':
                raise OSError(13, 'locked by SECRET123 editor')
            return real(path, text)

        with patch.object(MODULE, 'atomic_text', locked):
            summary = self.export()
        self.assertEqual(len(summary.public), 1)
        self.assertIn('Settings operation failed', summary.public[0])
        self.assertNotIn('SECRET123', summary.public[0])
        self.assertTrue(any(self.output.rglob('YUI.json')))
        self.assertFalse(self.public_map_path().exists())

    def test_export_map_value_error_is_a_refusal_not_a_failure(self):
        self.use_publishable_source()
        with patch.object(MODULE.public_map, 'build_public_map', side_effect=ValueError('Snapshot alias is missing or invalid in the private map.')):
            summary = self.export()
        self.assertEqual(len(summary.public), 1)
        self.assertTrue(any(self.output.rglob('YUI.json')))

    def export_with_note(self, note):
        self.source.write_text('YUIDB = { ["profiles"] = { ["Default"] = { ["scale"] = 0.8, ["note"] = "' + note + '", }, }, }')
        return self.export()

    def test_export_gate_refuses_own_character_folder_in_a_value(self):
        (self.game / 'WTF/Account/SECRET123/Realmia/Ownchar').mkdir(parents=True)
        summary = self.export_with_note('Ownchar bank')
        self.assertEqual(len(summary.public), 1)
        self.assertNotIn('Ownchar', summary.public[0])
        self.assertFalse(self.public_map_path().exists())

    def test_export_gate_refuses_sibling_character_in_a_value(self):
        (self.root / '_classic_beta_/WTF/Account/OTHERACC/Realmia/Siblingchar').mkdir(parents=True)
        summary = self.export_with_note('Siblingchar bank')
        self.assertEqual(len(summary.public), 1)
        self.assertNotIn('Siblingchar', summary.public[0])
        self.assertFalse(self.public_map_path().exists())

    def test_export_gate_publishes_when_no_folder_name_matches(self):
        (self.game / 'WTF/Account/SECRET123/Realmia/Ownchar').mkdir(parents=True)
        summary = self.export_with_note('Neutral bank')
        self.assertEqual(summary.public, ())
        self.assertTrue(self.public_map_path().is_file())

    def check_public_output(self):
        argv = ['check-public', '--game-root', str(self.game), '--state', str(self.state)]
        with redirect_stdout(io.StringIO()) as out:
            code = MODULE.main(argv)
        return code, out.getvalue()

    def test_check_public_accepts_a_fresh_map(self):
        self.use_publishable_source()
        self.export()
        self.assertEqual(self.check_public_output(), (0, 'Public map covers the settings bundle.\n'))

    def test_check_public_reports_missing_alias(self):
        self.use_publishable_source()
        self.export()
        lines = self.public_map_path().read_text(encoding='utf-8').splitlines()
        dropped = next(line for line in lines if line.startswith('WTF_TEXT_'))
        kept = [line for line in lines if line != dropped]
        self.public_map_path().write_text('\n'.join(kept) + '\n', encoding='utf-8')
        code, output = self.check_public_output()
        self.assertEqual(code, 1)
        self.assertIn('text-' + dropped.split('=')[0].split('_')[2], output)

    def test_check_public_refuses_a_hand_edited_private_value(self):
        self.use_publishable_source()
        self.export()
        text = self.public_map_path().read_text(encoding='utf-8')
        edited = re.sub(r'(WTF_TEXT_\d{7})="scale"', r'\1="SECRET123"', text)
        self.assertNotEqual(text, edited)
        self.public_map_path().write_text(edited, encoding='utf-8')
        code, output = self.check_public_output()
        self.assertEqual(code, 1)
        self.assertIn('contains a private name', output)
        self.assertNotIn('SECRET123', output)

    def add_account_alias_value(self):
        account = MODULE.load_aliases(self.game)['strings']['SECRET123']
        target = self.game / 'Interface/Settings/WTF/global/Extra.json'
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps({'$text': account}), encoding='utf-8')
        return account

    def test_check_public_refuses_component_alias_used_as_value(self):
        self.use_publishable_source()
        self.export()
        account = self.add_account_alias_value()
        code, output = self.check_public_output()
        self.assertEqual(code, 1)
        self.assertIn(f'Public map is missing {account}.', output)
        self.assertNotIn('SECRET123', output)

    def test_check_public_refuses_account_folder_alias_line(self):
        self.use_publishable_source()
        self.export()
        account = MODULE.load_aliases(self.game)['strings']['SECRET123']
        with self.public_map_path().open('a', encoding='utf-8', newline='') as stream:
            stream.write('WTF_TEXT_' + account.split('-')[1] + '="Unrelated"\n')
        code, output = self.check_public_output()
        self.assertEqual(code, 1)
        self.assertIn(f'Public map publishes the account folder alias {account}.', output)
        self.assertNotIn('Unrelated', output)

    def hook_repo(self):
        self.use_publishable_source()
        tools = self.game / 'Interface/tools'
        (tools / 'git-hooks').mkdir(parents=True)
        for name in ('wtf_settings.py', 'public_map.py', 'git-hooks/pre-commit'):
            shutil.copy2(Path(__file__).parent / name, tools / name)
        (self.game / 'Interface/.env').write_text(f"WTF_MAP_VERSION=1\nWTF_SETTINGS_STATE_DIR='{self.state}'\n")
        self.export()
        git = ['git', '-C', str(self.game), '-c', 'core.hooksPath=Interface/tools/git-hooks', '-c', 'user.name=t', '-c', 'user.email=t@example.com']
        return lambda *args: subprocess.run([*git, *args], capture_output=True, text=True)

    def test_pre_commit_blocks_bundle_without_public_map(self):
        git = self.hook_repo()
        saved_map = self.public_map_path().read_bytes()
        self.public_map_path().unlink()
        git('add', 'Interface/Settings')
        blocked = git('commit', '-q', '-m', 'x')
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn('public settings map', blocked.stderr)
        self.public_map_path().write_bytes(saved_map)
        git('add', 'Interface/Settings')
        allowed = git('commit', '-q', '-m', 'x')
        self.assertEqual(allowed.returncode, 0, allowed.stderr)

    def test_pre_commit_blocks_bundle_staged_without_public_map(self):
        git = self.hook_repo()
        self.assertTrue(self.public_map_path().is_file())
        git('add', '--', 'Interface/Settings/WTF')
        blocked = git('commit', '-q', '-m', 'x')
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn('public settings map', blocked.stderr)
        self.assertEqual(git('rev-parse', '--verify', '-q', 'HEAD').returncode, 1)

    def test_pre_commit_checks_the_staged_map_not_the_worktree(self):
        git = self.hook_repo()
        clean = self.public_map_path().read_text(encoding='utf-8')
        edited = re.sub(r'(WTF_TEXT_\d{7})="scale"', r'\1="SECRET123"', clean)
        self.assertNotEqual(clean, edited)
        self.public_map_path().write_text(edited, encoding='utf-8')
        git('add', 'Interface/Settings')
        self.public_map_path().write_text(clean, encoding='utf-8')
        blocked = git('commit', '-q', '-m', 'x')
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn('private name', blocked.stderr + blocked.stdout)
        self.assertNotIn('SECRET123', blocked.stderr + blocked.stdout)
        git('add', 'Interface/Settings')
        allowed = git('commit', '-q', '-m', 'x')
        self.assertEqual(allowed.returncode, 0, allowed.stderr)

    def test_pre_commit_blocks_a_commit_that_stages_only_a_map_with_a_private_name(self):
        git = self.hook_repo()
        git('add', 'Interface/Settings')
        first = git('commit', '-q', '-m', 'x')
        self.assertEqual(first.returncode, 0, first.stderr)
        clean = self.public_map_path().read_text(encoding='utf-8')
        edited = re.sub(r'(WTF_TEXT_\d{7})="scale"', r'\1="SECRET123"', clean)
        self.assertNotEqual(clean, edited)
        self.public_map_path().write_text(edited, encoding='utf-8')
        git('add', '--', 'Interface/Settings/public-map.env')
        blocked = git('commit', '-q', '-m', 'y')
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn('private name', blocked.stderr + blocked.stdout)
        self.assertNotIn('SECRET123', blocked.stderr + blocked.stdout)

    def test_pre_commit_blocks_component_alias_used_as_value(self):
        git = self.hook_repo()
        self.add_account_alias_value()
        git('add', 'Interface/Settings')
        blocked = git('commit', '-q', '-m', 'x')
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn('is missing', blocked.stderr + blocked.stdout)
        self.assertNotIn('SECRET123', blocked.stderr + blocked.stdout)

    def test_pre_commit_allows_removing_a_bundle_file(self):
        git = self.hook_repo()
        git('add', 'Interface/Settings')
        first = git('commit', '-q', '-m', 'x')
        self.assertEqual(first.returncode, 0, first.stderr)
        bundled = git('ls-files', '--', 'Interface/Settings/WTF').stdout.split()
        self.assertTrue(bundled)
        removed = git('rm', '-q', '--', bundled[0])
        self.assertEqual(removed.returncode, 0, removed.stderr)
        allowed = git('commit', '-q', '-m', 'y')
        self.assertEqual(allowed.returncode, 0, allowed.stderr)

    def test_pre_commit_blocks_when_the_staged_files_cannot_be_extracted(self):
        git = self.hook_repo()
        real_hook = (self.game / 'Interface/tools/git-hooks/pre-commit').as_posix()
        shim = self.root / 'shim'
        shim.mkdir()
        (shim / 'pre-commit').write_text(
            f'#!/bin/sh\ngit() {{ if [ "$1" = checkout-index ]; then return 1; fi; command git "$@"; }}\n. "{real_hook}"\n')
        git('add', 'Interface/Settings')
        blocked = subprocess.run(['git', '-C', str(self.game), '-c', f'core.hooksPath={shim.as_posix()}', '-c', 'user.name=t',
                                  '-c', 'user.email=t@example.com', 'commit', '-q', '-m', 'x'], capture_output=True, text=True)
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn('could not extract the staged settings files', blocked.stderr)

    def public_player_game(self, account='OTHER'):
        self.use_publishable_source()
        self.export()
        other = self.root / 'game2'
        shutil.copytree(self.game / 'Interface/Settings', other / 'Interface/Settings')
        for addon in INSTALLED:
            folder = other / 'Interface/AddOns' / addon
            folder.mkdir(parents=True)
            (folder / (addon + '.toc')).write_text('## Interface: 16001')
        (other / 'WTF/Account' / account / 'SavedVariables').mkdir(parents=True)
        return other, self.root / 'private2'

    def public_profile_name(self):
        alias = MODULE.load_aliases(self.game)['strings']['HiddenCharacter - HiddenRealm']
        return 'Forever ' + str(int(alias.split('-')[1]))

    def files_under(self, root):
        return {p: p.read_bytes() for p in root.rglob('*') if p.is_file()}

    def test_public_restore_into_another_account(self):
        other, state = self.public_player_game()
        count, backup = MODULE.restore_settings(other, state, public_account='OTHER')
        self.assertEqual(count, 1)
        restored = MODULE.parse_lua((other / 'WTF/Account/OTHER/SavedVariables/YUI.lua').read_text())
        self.assertEqual(restored['YUIDB']['profiles'][self.public_profile_name()]['scale'], 0.8)
        self.assertFalse((other / 'WTF/Account/SECRET123').exists())
        self.assertFalse((other / 'Interface/.env').exists())

    def test_public_restore_ignores_a_private_env_in_the_player_game(self):
        other, state = self.public_player_game()
        (other / 'Interface/.env').write_text('WTF_MAP_VERSION=1\nWTF_TEXT_0000001="zzz"\n')
        MODULE.restore_settings(other, state, public_account='OTHER')
        restored = MODULE.parse_lua((other / 'WTF/Account/OTHER/SavedVariables/YUI.lua').read_text())
        self.assertEqual(restored['YUIDB']['profiles'][self.public_profile_name()]['scale'], 0.8)

    def test_public_restore_refuses_unsafe_account(self):
        other, state = self.public_player_game()
        before = self.files_under(other)
        for account in ('..', 'a\\b', ''):
            with self.assertRaises(MODULE.SettingsError):
                MODULE.restore_settings(other, state, public_account=account)
        self.assertEqual(before, self.files_under(other))
        self.assertFalse(state.exists())

    def test_public_restore_refuses_missing_or_linked_map(self):
        other, state = self.public_player_game()
        public = other / 'Interface/Settings/public-map.env'
        kept = public.read_bytes()
        before = self.files_under(other)
        with patch.object(Path, 'is_symlink', lambda path: path.name == 'public-map.env'):
            with self.assertRaises(MODULE.SettingsError):
                MODULE.restore_settings(other, state, public_account='OTHER')
        self.assertEqual(before, self.files_under(other))
        public.unlink()
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(other, state, public_account='OTHER')
        self.assertEqual({p: b for p, b in before.items() if p != public}, self.files_under(other))
        self.assertEqual(kept, before[public])

    def test_public_restore_says_when_the_map_is_not_published(self):
        other, state = self.public_player_game()
        (other / 'Interface/Settings/public-map.env').unlink()
        with self.assertRaises(MODULE.SettingsError) as raised:
            MODULE.restore_settings(other, state, public_account='OTHER')
        self.assertEqual(str(raised.exception), 'The public settings map is not published yet.')

    def test_public_restore_refuses_a_map_without_the_public_flag(self):
        other, state = self.public_player_game()
        public = other / 'Interface/Settings/public-map.env'
        text = public.read_text(encoding='utf-8')
        self.assertIn('WTF_PUBLIC_MAP=1', text)
        public.write_text(text.replace('WTF_PUBLIC_MAP=1\n', ''), encoding='utf-8')
        before = self.files_under(other)
        with self.assertRaises(MODULE.SettingsError) as raised:
            MODULE.restore_settings(other, state, public_account='OTHER')
        self.assertEqual(str(raised.exception), 'The public settings map is not valid.')
        self.assertEqual(before, self.files_under(other))

    def test_public_restore_refuses_missing_alias(self):
        other, state = self.public_player_game()
        public = other / 'Interface/Settings/public-map.env'
        kept = [line for line in public.read_text(encoding='utf-8').splitlines() if not line.endswith('="scale"')]
        self.assertLess(len(kept), len(public.read_text(encoding='utf-8').splitlines()))
        public.write_text('\n'.join(kept) + '\n', encoding='utf-8')
        before = self.files_under(other)
        with self.assertRaises(MODULE.SettingsError) as raised:
            MODULE.restore_settings(other, state, public_account='OTHER')
        self.assertEqual(str(raised.exception), 'Snapshot alias is missing or invalid in the private map.')
        self.assertEqual(before, self.files_under(other))

    def test_public_restore_refuses_missing_account_folder(self):
        other, state = self.public_player_game()
        before = self.files_under(other)
        with self.assertRaises(MODULE.SettingsError):
            MODULE.restore_settings(other, state, public_account='ABSENT')
        self.assertEqual(before, self.files_under(other))
        self.assertFalse((other / 'WTF/Account/ABSENT').exists())

    def test_public_restore_dry_run_writes_nothing(self):
        other, state = self.public_player_game()
        before = self.files_under(other)
        count, backup = MODULE.restore_settings(other, state, dry_run=True, public_account='OTHER')
        self.assertEqual(count, 1)
        self.assertIsNone(backup)
        self.assertEqual(before, self.files_under(other))
        self.assertFalse((state / 'backups').exists())

    def test_main_public_flags_go_together(self):
        for argv in (['restore', '--public'], ['restore', '--account', 'X']):
            with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as raised:
                MODULE.main(argv)
            self.assertNotEqual(raised.exception.code, 0)

    def test_main_public_restore_writes_into_the_account(self):
        other, state = self.public_player_game()
        argv = ['restore', '--public', '--account', 'OTHER', '--game-root', str(other), '--state', str(state)]
        with patch.object(MODULE, 'require_game_closed'), redirect_stdout(io.StringIO()):
            self.assertEqual(MODULE.main(argv), 0)
        self.assertTrue((other / 'WTF/Account/OTHER/SavedVariables/YUI.lua').is_file())


if __name__ == "__main__":
    unittest.main()
