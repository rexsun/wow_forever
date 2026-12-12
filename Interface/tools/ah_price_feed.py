"""Download one Forever auction house's hourly snapshot and write it as a generated addon.

No scheduler here runs this any more: the server's bgop task wow_ah_price produces the feed, and this copy stays
as the format reference that the add-on's Lua tests render with. The result, the
Git-ignored addon AuctionPriceFeed_Data, is read by the AuctionPriceFeed loader at login and
merged into Auctionator's price database. Personal use only: the data goes nowhere except the
owner's private always-on host, which hands it to the owner's synced machines.
"""

from __future__ import annotations

import argparse
import base64
from dataclasses import dataclass
from datetime import datetime, timezone
from email.utils import format_datetime, parsedate_to_datetime
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from typing import Callable, Mapping, NamedTuple
import urllib.error
import urllib.request

FORMAT_VERSION = 1
DATA_ADDON = "AuctionPriceFeed_Data"
PAYLOAD_MAGIC = "AHFEED"
TOKEN_URL = "https://oauth.battle.net/token"
STORE_COMMAND = "store-price-feed"
# Lua 5.1 keeps one constant table per function; splitting the item table across functions keeps
# every chunk far below its limits whatever the market size.
LUA_CHUNK_ITEMS = 1000
RETRY_ATTEMPTS = 3
RETRY_SECONDS = 10
LOG_LIMIT_BYTES = 512 * 1024
CREDENTIAL_KEYS = ("BNET_CLIENT_ID", "BNET_CLIENT_SECRET")
SSH_TARGET = re.compile(r"^([A-Za-z0-9._-]+@)?[A-Za-z0-9][A-Za-z0-9._:-]*$")


class FeedError(Exception):
    """A failure whose message is safe to log: it never contains credentials or tokens."""


class Response(NamedTuple):
    status: int
    headers: Mapping[str, str]
    body: bytes


Transport = Callable[[str, Mapping[str, str], "bytes | None", float], Response]


@dataclass(frozen=True)
class FeedConfig:
    region: str
    namespace: str
    locale: str
    ruleset: int
    house: int
    faction: str
    ruleset_name: str
    min_listings: int

    @property
    def house_url(self) -> str:
        return f"https://{self.region}.api.blizzard.com/data/wow/ruleset/{self.ruleset}/auctions/{self.house}"

    def query(self) -> str:
        return f"?namespace={self.namespace}&locale={self.locale}"


@dataclass(frozen=True)
class Entry:
    price: int
    available: int
    bonuses: tuple[tuple[int, int, int], ...] = ()


@dataclass(frozen=True)
class Snapshot:
    items: Mapping
    commodities: Mapping
    last_modified: str
    snapshot: int


@dataclass(frozen=True)
class Paths:
    game_root: Path
    state: Path
    config: Path
    credentials: Path

    @property
    def addon(self) -> Path:
        return self.game_root / "Interface" / "AddOns" / DATA_ADDON

    @property
    def data(self) -> Path:
        return self.addon / "Data.lua"


@dataclass(frozen=True)
class RunOptions:
    force: bool = False
    dry_run: bool = False
    publish: bool = True


def load_config(path: Path) -> FeedConfig:
    try:
        raw = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError) as error:
        raise FeedError(f"cannot read {path.name}: {error}") from None
    checks = {
        "region": r"^[a-z]{2}$", "namespace": r"^[a-z0-9-]+$", "locale": r"^[a-z]{2}_[A-Z]{2}$",
        "faction": r"^(Horde|Alliance|Neutral)$", "rulesetName": r"^[A-Za-z]+$",
    }
    for key, pattern in checks.items():
        if not isinstance(raw.get(key), str) or not re.match(pattern, raw[key]):
            raise FeedError(f"{path.name}: '{key}' is missing or invalid")
    for key in ("ruleset", "house", "minListings"):
        if not isinstance(raw.get(key), int) or isinstance(raw.get(key), bool) or raw[key] < 0:
            raise FeedError(f"{path.name}: '{key}' must be a non-negative integer")
    return FeedConfig(raw["region"], raw["namespace"], raw["locale"], raw["ruleset"], raw["house"],
                      raw["faction"], raw["rulesetName"], raw["minListings"])


def load_credentials(path: Path) -> tuple[str, str]:
    try:
        text = path.read_text(encoding="utf-8-sig")
    except OSError:
        raise FeedError(f"credentials file {path.name} is missing") from None
    values = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    missing = [key for key in CREDENTIAL_KEYS if not values.get(key)]
    if missing:
        raise FeedError(f"{path.name} lacks {', '.join(missing)}")
    return values["BNET_CLIENT_ID"], values["BNET_CLIENT_SECRET"]


def urllib_transport(url: str, headers: Mapping[str, str], data: bytes | None, timeout: float) -> Response:
    request = urllib.request.Request(url, data=data, headers=dict(headers), method="POST" if data is not None else "GET")
    try:
        with urllib.request.urlopen(request, timeout=timeout) as reply:
            status, raw_headers, body = reply.status, reply.headers, reply.read()
    except urllib.error.HTTPError as error:
        status, raw_headers, body = error.code, error.headers, error.read() if error.fp else b""
    except (urllib.error.URLError, OSError) as error:
        reason = getattr(error, "reason", error)
        raise FeedError(f"network error: {reason}") from None
    lowered = {key.lower(): value for key, value in (raw_headers or {}).items()}
    if lowered.get("content-encoding", "").lower() == "gzip" and body:
        body = gzip.decompress(body)
    return Response(status, lowered, body)


def get_token(transport: Transport, client_id: str, secret: str) -> str:
    basic = base64.b64encode(f"{client_id}:{secret}".encode()).decode()
    reply = transport(TOKEN_URL, {"Authorization": f"Basic {basic}",
                                  "Content-Type": "application/x-www-form-urlencoded"},
                      b"grant_type=client_credentials", 30)
    if reply.status in (400, 401):
        raise FeedError("Battle.net refused the client credentials; check Interface\\.env.blz-credentials")
    if reply.status != 200:
        raise FeedError(f"token request failed with HTTP {reply.status}")
    try:
        token = json.loads(reply.body).get("access_token")
    except ValueError:
        token = None
    if not token:
        raise FeedError("token response had no access token")
    return token


class ApiClient:
    """Bearer-authenticated GETs with one token refresh on 401 and backoff on 429 and 5xx."""

    def __init__(self, transport: Transport, credentials: tuple[str, str], sleep: Callable[[float], None]):
        self._transport = transport
        self._credentials = credentials
        self._sleep = sleep
        self._token: str | None = None

    def get(self, url: str, since: str | None) -> Response:
        reply = self._get(url, since)
        if reply.status == 401:
            self._token = None
            reply = self._get(url, since)
        return reply

    def _get(self, url: str, since: str | None) -> Response:
        if self._token is None:
            self._token = get_token(self._transport, *self._credentials)
        headers = {"Authorization": f"Bearer {self._token}", "Accept-Encoding": "gzip"}
        if since:
            headers["If-Modified-Since"] = since
        for attempt in range(1, RETRY_ATTEMPTS + 1):
            reply = self._transport(url, headers, None, 120)
            if (reply.status == 429 or reply.status >= 500) and attempt < RETRY_ATTEMPTS:
                self._sleep(RETRY_SECONDS * attempt)
                continue
            return reply
        return reply


def _decode(reply: Response, what: str, config: FeedConfig) -> Mapping:
    if reply.status == 404:
        raise FeedError(f"house {config.house} {what} returned 404; the house ID may have changed")
    if reply.status != 200:
        raise FeedError(f"house {config.house} {what} returned HTTP {reply.status}")
    try:
        payload = json.loads(reply.body)
    except ValueError:
        raise FeedError(f"house {config.house} {what} sent invalid JSON") from None
    if not isinstance(payload, dict):
        raise FeedError(f"house {config.house} {what} sent an unexpected document")
    return payload


def _http_time(value: str | None) -> int:
    if not value:
        return 0
    try:
        return int(parsedate_to_datetime(value).timestamp())
    except (TypeError, ValueError):
        return 0


def fetch_snapshot(client: ApiClient, config: FeedConfig, since: str | None) -> Snapshot | None:
    """Returns None when both endpoints are unchanged since `since`."""
    items_url = config.house_url + config.query()
    commodities_url = config.house_url + "/commodities" + config.query()
    items = client.get(items_url, since)
    if items.status == 304:
        commodities = client.get(commodities_url, since)
        if commodities.status == 304:
            return None
        items = client.get(items_url, None)
    else:
        commodities = client.get(commodities_url, None)
    items_doc = _decode(items, "items", config)
    commodities_doc = _decode(commodities, "commodities", config)
    stamps = [items.headers.get("last-modified"), commodities.headers.get("last-modified")]
    newest = max(stamps, key=_http_time)
    snapshot = _http_time(newest)
    if snapshot == 0:
        raise FeedError("the API sent no Last-Modified time")
    return Snapshot(items_doc, commodities_doc, newest, snapshot)


def aggregate(items_doc: Mapping, commodities_doc: Mapping) -> tuple[dict[int, Entry], int]:
    """Lowest unit price and total quantity per item, plus per-bonus-ID minimums for item listings."""
    best: dict[int, list[int]] = {}
    bonuses: dict[int, dict[int, list[int]]] = {}
    listings = 0

    def add(item_id: object, unit: object, quantity: object) -> bool:
        if not isinstance(item_id, int) or not isinstance(unit, int) or not isinstance(quantity, int):
            return False
        if item_id <= 0 or unit <= 0 or quantity <= 0:
            return False
        current = best.get(item_id)
        if current is None:
            best[item_id] = [unit, quantity]
        else:
            current[0] = min(current[0], unit)
            current[1] += quantity
        return True

    for auction in items_doc.get("auctions") or []:
        item = auction.get("item") or {}
        buyout, quantity = auction.get("buyout"), auction.get("quantity")
        if not isinstance(buyout, int) or not isinstance(quantity, int) or buyout <= 0 or quantity <= 0:
            continue
        unit = max(1, round(buyout / quantity))
        if not add(item.get("id"), unit, quantity):
            continue
        listings += 1
        for bonus in item.get("bonus_lists") or []:
            if isinstance(bonus, int) and bonus > 0:
                slot = bonuses.setdefault(item["id"], {}).setdefault(bonus, [unit, 0])
                slot[0] = min(slot[0], unit)
                slot[1] += quantity
    for auction in commodities_doc.get("auctions") or []:
        if add((auction.get("item") or {}).get("id"), auction.get("unit_price"), auction.get("quantity")):
            listings += 1

    entries = {
        item_id: Entry(price, available, tuple(
            (bonus, values[0], values[1]) for bonus, values in sorted(bonuses.get(item_id, {}).items())))
        for item_id, (price, available) in best.items()
    }
    return entries, listings


def _lua_string(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def render_lua(config: FeedConfig, snapshot: int, generated: int, listings: int, entries: Mapping[int, Entry]) -> str:
    lines = [
        f"-- {PAYLOAD_MAGIC} {FORMAT_VERSION} {snapshot} {config.house} {config.namespace}",
        "-- Generated by Interface/tools/ah_price_feed.py from the Battle.net API. Do not edit or share.",
        "local items = {}",
    ]
    ordered = sorted(entries.items())
    for start in range(0, len(ordered), LUA_CHUNK_ITEMS):
        lines.append("do local function load(t)")
        for item_id, entry in ordered[start:start + LUA_CHUNK_ITEMS]:
            if entry.bonuses:
                suffix = ",".join(f"[{bonus}]={{{price},{available}}}" for bonus, price, available in entry.bonuses)
                lines.append(f"t[{item_id}]={{{entry.price},{entry.available},{{{suffix}}}}}")
            else:
                lines.append(f"t[{item_id}]={{{entry.price},{entry.available}}}")
        lines.append("end load(items) end")
    lines.append(
        "AuctionPriceFeedData = {"
        f"v={FORMAT_VERSION},house={config.house},namespace={_lua_string(config.namespace)},"
        f"faction={_lua_string(config.faction)},ruleset={_lua_string(config.ruleset_name)},"
        f"snapshot={snapshot},generated={generated},listings={listings},count={len(entries)},items=items}}"
    )
    return "\n".join(lines) + "\n"


def render_toc() -> str:
    return (
        "## Interface: 16001\n"
        "## Title: AuctionPriceFeed Data\n"
        "## Notes: Generated auction prices for AuctionPriceFeed. Do not edit or share.\n"
        f"## Version: {FORMAT_VERSION}\n"
        "## Author: local\n"
        "\n"
        "Data.lua\n"
    )


def write_atomic(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(handle, "wb") as stream:
            stream.write(data)
        os.replace(temporary, path)
    except BaseException:
        Path(temporary).unlink(missing_ok=True)
        raise


def write_addon(paths: Paths, lua_text: str) -> None:
    toc = paths.addon / f"{DATA_ADDON}.toc"
    toc_bytes = render_toc().encode()
    if not toc.exists() or toc.read_bytes() != toc_bytes:
        write_atomic(toc, toc_bytes)
    write_atomic(paths.data, lua_text.encode())


def installation_id(game_root: Path) -> str:
    """Matches Get-InstallationId in the PowerShell scripts, so all of them share one hash per game root."""
    text = os.path.abspath(str(game_root)).rstrip("\\/").lower()
    return hashlib.sha256(text.encode()).hexdigest()[:16]


def default_state_directory(game_root: Path) -> Path:
    base = os.environ.get("LOCALAPPDATA") or str(Path.home())
    return Path(base) / "WowAhFeed" / installation_id(game_root)


def publish_config_path(game_root: Path) -> Path:
    override = os.environ.get("WTF_SETTINGS_STATE_DIR")
    if override:
        return Path(override) / "env-publish.json"
    base = os.environ.get("LOCALAPPDATA") or str(Path.home())
    return Path(base) / "WowSettings" / installation_id(game_root) / "env-publish.json"


def read_publish_config(game_root: Path) -> dict | None:
    """The settings watcher's publish target (watch_wtf_settings.ps1 -Mode Publish); the feed uses the same host."""
    path = publish_config_path(game_root)
    try:
        config = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return None
    target = config.get("target") if isinstance(config, dict) else None
    if not target or not SSH_TARGET.match(target):
        return None
    return {"target": target, "key": config.get("key") or None}


def build_payload(config: FeedConfig, snapshot: int, data: bytes) -> bytes:
    header = f"{PAYLOAD_MAGIC} {FORMAT_VERSION} {snapshot} {config.house} {config.namespace}\n"
    body = base64.b64encode(gzip.compress(data, mtime=0))
    return header.encode() + body + b"\n"


def port_open(host: str, port: int = 22, timeout: float = 5.0) -> bool:
    try:
        addresses = {info[4][0] for info in socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)}
    except OSError:
        return False
    for address in addresses:
        try:
            with socket.create_connection((address, port), timeout=timeout):
                return True
        except OSError:
            continue
    return False


def _last_line(text: bytes) -> str:
    lines = [line.strip() for line in text.decode(errors="replace").splitlines() if line.strip()]
    return lines[-1] if lines else ""


def ssh_publish(config: Mapping, payload: bytes) -> str:
    """Pipes the payload to the always-on host, whose forced command for this key stores it."""
    target = config["target"]
    host = target.split("@", 1)[-1]
    if not port_open(host):
        raise FeedError(f"{host} does not answer on port 22 (switched off or offline)")
    ssh = shutil.which("ssh")
    if not ssh:
        raise FeedError("the OpenSSH client (ssh.exe) is not installed")
    arguments = [ssh, "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "ServerAliveInterval=5",
                 "-o", "ServerAliveCountMax=2", "-o", "StrictHostKeyChecking=accept-new", "-o", "LogLevel=ERROR"]
    if config.get("key"):
        arguments += ["-i", config["key"], "-o", "IdentitiesOnly=yes"]
    arguments += [target, STORE_COMMAND]
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    try:
        # Windows ssh.exe without a console can hang on a dead host despite ConnectTimeout.
        result = subprocess.run(arguments, input=payload, capture_output=True, timeout=120, creationflags=flags)
    except subprocess.TimeoutExpired:
        raise FeedError("ssh did not finish within 120 seconds") from None
    if result.returncode != 0:
        reason = _last_line(result.stderr) or f"exit code {result.returncode}"
        raise FeedError(f"ssh to the publish host failed: {reason}")
    return _last_line(result.stdout)


def read_state(directory: Path) -> dict:
    try:
        state = json.loads((directory / "state.json").read_text(encoding="utf-8"))
        return state if isinstance(state, dict) else {}
    except (OSError, ValueError):
        return {}


def save_state(directory: Path, state: Mapping) -> None:
    write_atomic(directory / "state.json", json.dumps(state, indent=2, sort_keys=True).encode())


def log(directory: Path, message: str, clock: Callable[[], float] = time.time) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    path = directory / "feed.log"
    if path.exists() and path.stat().st_size > LOG_LIMIT_BYTES:
        os.replace(path, directory / "feed.log.1")
    stamp = datetime.fromtimestamp(clock(), timezone.utc).astimezone().strftime("%Y-%m-%d %H:%M:%S")
    with path.open("a", encoding="utf-8") as stream:
        stream.write(f"{stamp} {message}\n")


def _publish_pending(paths: Paths, config: FeedConfig, state: dict,
                     publisher: Callable[[Mapping, bytes], str]) -> tuple[str, dict]:
    snapshot = state.get("snapshot")
    if not snapshot or state.get("publishedSnapshot") == snapshot or not paths.data.exists():
        return "current", state
    target = read_publish_config(paths.game_root)
    if target is None:
        return "off", state
    try:
        reply = publisher(target, build_payload(config, snapshot, paths.data.read_bytes()))
    except FeedError as error:
        return f"failed: {error}", state
    return f"published: {reply}", {**state, "publishedSnapshot": snapshot}


def run(paths: Paths, options: RunOptions, *, transport: Transport = urllib_transport,
        publisher: Callable[[Mapping, bytes], str] = ssh_publish,
        clock: Callable[[], float] = time.time, sleep: Callable[[float], None] = time.sleep) -> dict:
    config = load_config(paths.config)
    credentials = load_credentials(paths.credentials)
    state = read_state(paths.state)
    have_data = paths.data.exists()
    since = None if options.force or not have_data else state.get("lastModified")
    snapshot = fetch_snapshot(ApiClient(transport, credentials, sleep), config, since)
    summary: dict = {"house": config.house}

    stored = int(state.get("snapshot") or 0)
    # The API may answer 200 instead of 304 for an unchanged snapshot; the stored data is then still current.
    if snapshot is None or (have_data and not options.force and snapshot.snapshot == stored):
        summary["fetch"] = "unchanged"
    elif have_data and snapshot.snapshot < stored:
        summary["fetch"] = "older snapshot ignored"
    else:
        entries, listings = aggregate(snapshot.items, snapshot.commodities)
        if listings < config.min_listings:
            raise FeedError(f"only {listings} listings (minimum {config.min_listings}); previous data kept")
        text = render_lua(config, snapshot.snapshot, int(clock()), listings, entries)
        summary.update(fetch="updated", snapshot=snapshot.snapshot, listings=listings, items=len(entries),
                       bytes=len(text.encode()))
        if options.dry_run:
            summary["fetch"] = "dry run"
            return summary
        write_addon(paths, text)
        state = {**state, "lastModified": snapshot.last_modified, "snapshot": snapshot.snapshot,
                 "listings": listings, "items": len(entries)}

    if options.publish and not options.dry_run:
        summary["publish"], state = _publish_pending(paths, config, state, publisher)
    stamp = datetime.fromtimestamp(clock(), timezone.utc)
    state = {**state, "lastRun": stamp.isoformat(), "lastResult": summary.get("fetch")}
    save_state(paths.state, state)
    return summary


def describe(summary: Mapping) -> str:
    parts = [f"house {summary.get('house')}: {summary.get('fetch')}"]
    if summary.get("snapshot"):
        snapshot = datetime.fromtimestamp(summary["snapshot"], timezone.utc)
        parts.append(f"snapshot {format_datetime(snapshot, usegmt=True)}, {summary.get('listings')} listings, "
                     f"{summary.get('items')} items")
    if summary.get("publish"):
        parts.append(f"publish {summary['publish']}")
    return "; ".join(parts)


def parse_arguments(argv: list[str] | None) -> argparse.Namespace:
    interface = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--game-root", type=Path, default=interface.parent)
    parser.add_argument("--state", type=Path)
    parser.add_argument("--config", type=Path, default=Path(__file__).with_name("ah_price_feed.json"))
    parser.add_argument("--credentials", type=Path, default=interface / ".env.blz-credentials")
    parser.add_argument("--force", action="store_true", help="download even when the snapshot is unchanged")
    parser.add_argument("--dry-run", action="store_true", help="download and convert, write nothing")
    parser.add_argument("--no-publish", action="store_true", help="do not send the data to the always-on host")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    arguments = parse_arguments(argv)
    paths = Paths(arguments.game_root, arguments.state or default_state_directory(arguments.game_root),
                  arguments.config, arguments.credentials)
    options = RunOptions(force=arguments.force, dry_run=arguments.dry_run, publish=not arguments.no_publish)
    try:
        summary = run(paths, options)
    except FeedError as error:
        log(paths.state, f"Failed: {error}")
        sys.stderr.write(f"error: {error}\n")
        return 1
    line = describe(summary)
    if not options.dry_run:
        log(paths.state, line)
    sys.stdout.write(line + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
