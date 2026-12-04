"""Run the AuctionPriceFeed loader tests in Lua 5.1 (the game's Lua).

    uv run --with lupa python tools/auctionpricefeed-tests/run_tests.py

The generated data comes from ah_price_feed.render_lua, so these tests also prove that its
output loads in Lua 5.1 at a market size beyond the live one.
"""

import importlib.util
from pathlib import Path
import sys

from lupa import lua51

TESTS_ROOT = Path(__file__).resolve().parent
TOOLS = TESTS_ROOT.parent
SPEC = importlib.util.spec_from_file_location("ah_price_feed", TOOLS / "ah_price_feed.py")
FEED = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = FEED
SPEC.loader.exec_module(FEED)

CONFIG = FEED.FeedConfig("us", "dynamic-forever-us", "en_US", 2, 114, "Horde", "PvE", 0)


def sample_lua() -> str:
    entries = {
        2447: FEED.Entry(55, 8),
        7454: FEED.Entry(6000, 3, ((12688, 9000, 1), (12730, 6000, 2), (99999, 5000, 4))),
    }
    return FEED.render_lua(CONFIG, 1000, 1001, 11, entries)


def large_lua() -> str:
    entries = {
        item: FEED.Entry(item * 7 + 1, item % 50 + 1, tuple((12000 + b, item + b, 1) for b in range(item % 4)))
        for item in range(1, 20001)
    }
    return FEED.render_lua(CONFIG, 2000, 2001, 40000, entries)


def main() -> int:
    lua = lua51.LuaRuntime()
    lua.globals().CORE_PATH = (TOOLS.parent / "AddOns" / "AuctionPriceFeed" / "Core.lua").as_posix()
    lua.globals().SAMPLE_LUA = sample_lua()
    lua.globals().LARGE_LUA = large_lua()
    failures = lua.execute((TESTS_ROOT / "tests.lua").read_text(encoding="utf-8"))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
