# AuctionPriceFeed

Auctionator's prices for the PvE Horde market come from Blizzard's hourly auction snapshot, so they are current at every login without scanning in game.

- **Server:** the bgop task `wow_ah_price` downloads house 114's items and commodities only when the snapshot changed, writes the Git-ignored addon data and publishes it to the same always-on host as the alias map. It needs `BNET_CLIENT_ID` and `BNET_CLIENT_SECRET` from a develop.battle.net client in bgop's secrets. The add-on's Lua tests ([`tools/auctionpricefeed-tests`](../../tools/auctionpricefeed-tests/run_tests.py)) render sample data in the same format.
- **Main machine:** the bgop task `wow_ah_price_sync` pulls the published feed every 15 minutes and installs it as `AuctionPriceFeed_Data`.
- **Other synced machines:** `sync_from_github.ps1` installs the newest published feed at each sign-in, or on demand with `-Mode FeedOnly`. They never contact the main machine and need no credentials.
- **In game:** this addon merges the snapshot into Auctionator's database at login or `/reload`, once per snapshot, only for Horde characters on PvE realms, and only when your last in-game full scan is older. `/apf` shows the house, snapshot age and result.
- **Autoscan off:** on those characters OverlapSettingsGuard keeps Auctionator's autoscan off (`auctionator.autoscan`), because its background scan blocked the Post button until it finished and lost its prices when the auction house closed early. Use Auctionator's Full Scan button for an in-game scan.
- The data is for personal use: it is never committed or published anywhere else.
