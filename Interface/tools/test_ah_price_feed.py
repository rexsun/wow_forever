import gzip
import base64
import importlib.util
import json
import re
from pathlib import Path
import tempfile
import sys
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location("ah_price_feed", Path(__file__).with_name("ah_price_feed.py"))
MODULE = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = MODULE
SPEC.loader.exec_module(MODULE)

SECRET = "s3cr3t-value"
TOKEN = "tok-123"
STAMP = "Fri, 04 Dec 2026 19:04:41 GMT"
LATER = "Fri, 04 Dec 2026 20:04:41 GMT"
ITEMS = {"auctions": [
    {"id": 1, "item": {"id": 7454, "bonus_lists": [12730]}, "buyout": 7499, "quantity": 1},
    {"id": 2, "item": {"id": 7454, "bonus_lists": [12730]}, "buyout": 6000, "quantity": 1},
    {"id": 3, "item": {"id": 7454, "bonus_lists": [12688]}, "buyout": 9000, "quantity": 1},
    {"id": 4, "item": {"id": 2589}, "buyout": 60, "quantity": 2},
    {"id": 5, "item": {"id": 9999}, "bid": 100, "quantity": 1},
    {"id": 6, "item": {"id": 8888}, "buyout": 0, "quantity": 1},
]}
COMMODITIES = {"auctions": [
    {"id": 7, "item": {"id": 2589}, "unit_price": 22, "quantity": 40},
    {"id": 8, "item": {"id": 2447}, "unit_price": 55, "quantity": 5},
    {"id": 9, "item": {"id": 2447}, "unit_price": 70, "quantity": 3},
]}


class FakeApi:
    """Serves the token and both house endpoints; records every request."""

    def __init__(self, items=ITEMS, commodities=COMMODITIES, stamp=STAMP, statuses=None):
        self.documents = {"items": items, "commodities": commodities}
        self.stamp = stamp
        self.statuses = dict(statuses or {})
        self.requests = []

    def __call__(self, url, headers, data, timeout):
        self.requests.append((url, dict(headers), data))
        if url == MODULE.TOKEN_URL:
            status = self.statuses.pop("token", 200)
            return MODULE.Response(status, {}, json.dumps({"access_token": TOKEN}).encode())
        kind = "commodities" if "/commodities" in url else "items"
        queued = self.statuses.get(kind)
        if isinstance(queued, list) and queued:
            return MODULE.Response(queued.pop(0), {}, b"")
        if headers.get("If-Modified-Since") == self.stamp:
            return MODULE.Response(304, {"last-modified": self.stamp}, b"")
        return MODULE.Response(200, {"last-modified": self.stamp}, json.dumps(self.documents[kind]).encode())

    def calls(self, kind):
        return [r for r in self.requests if r[0] != MODULE.TOKEN_URL and ("/commodities" in r[0]) == (kind == "commodities")]


class FeedTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        root = Path(self.temp.name)
        self.game = root / "game"
        (self.game / "Interface" / "AddOns").mkdir(parents=True)
        self.state = root / "state"
        self.settings = root / "settings"
        self.settings.mkdir()
        config = root / "ah_price_feed.json"
        config.write_text(json.dumps({
            "region": "us", "namespace": "dynamic-forever-us", "locale": "en_US", "ruleset": 2, "house": 114,
            "faction": "Horde", "rulesetName": "PvE", "minListings": 3,
        }))
        credentials = root / ".env.blz-credentials"
        credentials.write_text(f"BNET_CLIENT_ID=abc\nBNET_CLIENT_SECRET={SECRET}")
        self.paths = MODULE.Paths(self.game, self.state, config, credentials)
        self.published = []
        env = patch.dict("os.environ", {"WTF_SETTINGS_STATE_DIR": str(self.settings)})
        env.start()
        self.addCleanup(env.stop)

    def tearDown(self):
        self.temp.cleanup()

    def publisher(self, config, payload):
        self.published.append((config, payload))
        return "stored snapshot"

    def run_feed(self, api, **options):
        return MODULE.run(self.paths, MODULE.RunOptions(**options), transport=api, publisher=self.publisher,
                          clock=lambda: 1796500000, sleep=lambda seconds: None)

    def test_aggregates_lowest_unit_price_total_quantity_and_bonus_minimums(self):
        entries, listings = MODULE.aggregate(ITEMS, COMMODITIES)
        self.assertEqual(listings, 7)
        self.assertEqual(entries[2589], MODULE.Entry(22, 42))
        self.assertEqual(entries[2447], MODULE.Entry(55, 8))
        self.assertEqual(entries[7454], MODULE.Entry(6000, 3, ((12688, 9000, 1), (12730, 6000, 2))))
        self.assertNotIn(9999, entries, "bid-only listing")
        self.assertNotIn(8888, entries, "zero buyout")

    def test_writes_addon_that_records_house_and_snapshot(self):
        summary = self.run_feed(FakeApi())
        self.assertEqual(summary["fetch"], "updated")
        data = self.paths.data.read_text()
        self.assertTrue(data.startswith("-- AHFEED 1 1796411081 114 dynamic-forever-us\n"))
        self.assertIn("t[2447]={55,8}", data)
        self.assertIn("t[7454]={6000,3,{[12688]={9000,1},[12730]={6000,2}}}", data)
        self.assertIn('faction="Horde",ruleset="PvE",snapshot=1796411081', data)
        toc = (self.paths.addon / "AuctionPriceFeed_Data.toc").read_text()
        self.assertIn("## Interface: 16001", toc)
        state = json.loads((self.state / "state.json").read_text())
        self.assertEqual((state["snapshot"], state["lastModified"]), (1796411081, STAMP))

    def test_unchanged_snapshot_skips_download_and_write(self):
        self.run_feed(FakeApi())
        before = self.paths.data.stat().st_mtime_ns
        api = FakeApi()
        summary = self.run_feed(api)
        self.assertEqual(summary["fetch"], "unchanged")
        self.assertEqual(self.paths.data.stat().st_mtime_ns, before)
        self.assertTrue(all(r[1].get("If-Modified-Since") == STAMP for r in api.calls("items")))

    def test_same_snapshot_without_304_is_not_rewritten(self):
        self.run_feed(FakeApi())
        before = self.paths.data.stat().st_mtime_ns
        api = FakeApi()
        api.stamp = "ignores If-Modified-Since"

        def full(url, headers, data, timeout):
            reply = FakeApi.__call__(api, url, headers, data, timeout)
            if reply.status == 200 and url != MODULE.TOKEN_URL:
                return MODULE.Response(200, {"last-modified": STAMP}, reply.body)
            return reply

        self.assertEqual(self.run_feed(full)["fetch"], "unchanged")
        self.assertEqual(self.paths.data.stat().st_mtime_ns, before)
        self.assertEqual(self.run_feed(full, force=True)["fetch"], "updated")

    def test_missing_data_forces_full_download(self):
        self.run_feed(FakeApi())
        self.paths.data.unlink()
        api = FakeApi()
        self.assertEqual(self.run_feed(api)["fetch"], "updated")
        self.assertNotIn("If-Modified-Since", api.calls("items")[0][1])

    def test_changed_commodities_refetch_items_in_full(self):
        self.run_feed(FakeApi())
        api = FakeApi(stamp=LATER)
        api.statuses["items"] = [304]
        summary = self.run_feed(api)
        self.assertEqual(summary["fetch"], "updated")
        self.assertEqual(len(api.calls("items")), 2)
        self.assertNotIn("If-Modified-Since", api.calls("items")[1][1])

    def test_too_few_listings_keeps_previous_data(self):
        self.run_feed(FakeApi())
        before = self.paths.data.read_bytes()
        with self.assertRaisesRegex(MODULE.FeedError, "previous data kept"):
            self.run_feed(FakeApi(items={}, commodities={"auctions": []}, stamp=LATER))
        self.assertEqual(self.paths.data.read_bytes(), before)

    def test_older_snapshot_is_ignored(self):
        self.run_feed(FakeApi(stamp=LATER))
        self.assertEqual(self.run_feed(FakeApi(), force=True)["fetch"], "older snapshot ignored")

    def test_house_404_names_the_house(self):
        api = FakeApi(statuses={"items": [404]})
        with self.assertRaisesRegex(MODULE.FeedError, "house 114 items returned 404"):
            self.run_feed(api)
        self.assertFalse(self.paths.data.exists())

    def test_rate_limit_and_server_errors_retry(self):
        api = FakeApi(statuses={"items": [429, 503]})
        self.assertEqual(self.run_feed(api)["fetch"], "updated")
        self.assertEqual(len(api.calls("items")), 3)

    def test_expired_token_is_renewed_once(self):
        api = FakeApi(statuses={"items": [401]})
        self.assertEqual(self.run_feed(api)["fetch"], "updated")
        self.assertEqual(sum(1 for r in api.requests if r[0] == MODULE.TOKEN_URL), 2)

    def test_refused_credentials_message_has_no_secret(self):
        with self.assertRaises(MODULE.FeedError) as caught:
            self.run_feed(FakeApi(statuses={"token": 401}))
        self.assertIn(".env.blz-credentials", str(caught.exception))
        self.assertNotIn(SECRET, str(caught.exception))

    def test_missing_credential_key_is_reported(self):
        self.paths.credentials.write_text("BNET_CLIENT_ID=abc\n")
        with self.assertRaisesRegex(MODULE.FeedError, "BNET_CLIENT_SECRET"):
            self.run_feed(FakeApi())

    def test_dry_run_writes_nothing(self):
        self.assertEqual(self.run_feed(FakeApi(), dry_run=True)["fetch"], "dry run")
        self.assertFalse(self.paths.addon.exists())
        self.assertFalse((self.state / "state.json").exists())

    def test_publishes_new_snapshot_to_the_watchers_host(self):
        (self.settings / "env-publish.json").write_text(json.dumps({"target": "me@host", "key": None}))
        summary = self.run_feed(FakeApi())
        self.assertEqual(summary["publish"], "published: stored snapshot")
        config, payload = self.published[0]
        self.assertEqual(config["target"], "me@host")
        header, body = payload.decode().split("\n", 1)
        self.assertEqual(header, "AHFEED 1 1796411081 114 dynamic-forever-us")
        self.assertEqual(gzip.decompress(base64.b64decode(body)), self.paths.data.read_bytes())
        self.assertEqual(self.run_feed(FakeApi())["publish"], "current")
        self.assertEqual(len(self.published), 1)

    def test_failed_publish_retries_on_next_run_without_redownload(self):
        (self.settings / "env-publish.json").write_text(json.dumps({"target": "me@host"}))

        def failing(config, payload):
            raise MODULE.FeedError("host down")

        MODULE.run(self.paths, MODULE.RunOptions(), transport=FakeApi(), publisher=failing,
                   clock=lambda: 1796500000, sleep=lambda s: None)
        summary = self.run_feed(FakeApi())
        self.assertEqual(summary["fetch"], "unchanged")
        self.assertEqual(summary["publish"], "published: stored snapshot")

    def test_publishing_off_without_watcher_target(self):
        self.assertEqual(self.run_feed(FakeApi())["publish"], "off")
        (self.settings / "env-publish.json").write_text(json.dumps({"target": "-oProxyCommand=x"}))
        self.assertEqual(self.run_feed(FakeApi(), force=True)["publish"], "off")

    def test_lua_splits_items_across_functions(self):
        entries = {item: MODULE.Entry(item, 1) for item in range(1, 2502)}
        config = MODULE.load_config(self.paths.config)
        text = MODULE.render_lua(config, 1, 2, 2501, entries)
        self.assertEqual(text.count("do local function load(t)"), 3)
        self.assertEqual(text.count("end load(items) end"), 3)

    def test_log_and_state_never_contain_secret_or_token(self):
        self.run_feed(FakeApi())
        MODULE.log(self.state, "line")
        for path in self.state.iterdir():
            text = path.read_text()
            self.assertNotIn(SECRET, text)
            self.assertNotIn(TOKEN, text)

    def test_sync_script_writes_the_same_toc(self):
        sync = (Path(__file__).resolve().parents[1] / "sync_from_github.ps1").read_text(encoding="utf-8")
        start = sync.index("$script:PriceFeedToc = ")
        literal = sync[start:sync.index("\n\n", start)]
        rebuilt = "".join(part for part in re.findall(r'"([^"]*)"', literal)).replace("`n", "\n")
        self.assertEqual(rebuilt, MODULE.render_toc())

    def test_installation_id_matches_powershell_hash(self):
        # Get-InstallationId: SHA-256 of the lower-cased full path without a trailing backslash.
        self.assertEqual(MODULE.installation_id(Path(r"D:\Program Files\World of Warcraft\_forever_")), "b78415c3d1c56cb8")


if __name__ == "__main__":
    unittest.main()
