# Auto-update another machine from GitHub

Players who just want the add-ons should use the install wizard instead (see [Install with the wizard](readme.md#install-with-the-wizard)): `Interface/install_wizard.ps1` asks up to six questions and drives the script below with `-AddOns`, `-AutoUpdate`, `-Settings` and `-SettingsAccount`. This page is the manual setup for the owner's own machines.

## Owner machines and players

Which settings map the sync uses depends on the private file `Interface\.env` on that machine:

- **Owner machine:** `.env` holds `WTF_IS_GITHUB_OWNER=True`, or holds private alias lines (`WTF_TEXT_0000001=...`) and no flag at all, which is how the owner's machines worked before the flag existed. It decodes the bundle with that private map. The SSH alias-map fetch and the price feed below are for these machines only.
- **Player:** no `.env` (unless the machine was given `-EnvSource`, which makes it an owner that fetches the flagged `.env`), the flag set to anything but `True` (such a machine also ignores `-EnvSource`, with a warning), or no flag and no alias lines. The sync decodes the bundle with the public map `Interface/Settings/public-map.env` and writes it into the account folder given by `-SettingsAccount`. It never fetches the private map or the price feed; Install prints `-EnvSource is for the owner's machines; ignored.` when a player passes `-EnvSource`.

Add `WTF_IS_GITHUB_OWNER=True` to `Interface\.env` on every owner machine, including a new one: copy `.env` first, or install with `-EnvSource` so the sync fetches it, because a machine without `.env` and without a source counts as a player. An owner whose `.env` later goes missing stays an owner and is told to copy it back. A player who was given a copy of the owner's private `.env` should delete it (or set `WTF_IS_GITHUB_OWNER=False`) and run the wizard again; installing with `-EnvSource off` also stops a stored owner role from counting.

`-Settings` takes `Off` (leave `WTF` untouched), `InSync` (apply the bundle whenever it changes and fit the resolution at every sign-in) or `SelfHosted` (apply it and fit the resolution once, then leave `WTF` alone; Install with `-Settings SelfHosted` applies it once more). `On`, from earlier installs, is read as `InSync`.

[`Interface/sync_from_github.ps1`](Interface/sync_from_github.ps1) keeps a second installation on the repository's `main` branch. It runs hidden at every Windows sign-in.

Install it only on machines that consume the repository, because each sync force-resets the checkout to `origin/main`. Install refuses a checkout with uncommitted or unpushed work, or one where the settings export watcher task is installed.

## Set up the new machine

Do this once, with WoW closed:

1. Install Git and uv: `winget install --id Git.Git -e` and `winget install --id astral-sh.uv -e`. Restore needs Python 3.13 or newer under uv. If uv has none, Install and each sync install one with `uv python install 3.13`.
2. Start the game once and log in with the same account, so `WTF\Account\<account>` exists.
3. Owner machines only: copy `Interface\.env` privately from the main machine, with `WTF_IS_GITHUB_OWNER=True` in it. Copying it by hand is fine. Exports on the main machine add aliases that an older copy cannot decode, so either copy it again whenever a sync logs "Copy Interface\.env from the main machine again", or let each sync fetch it over SSH (see [Fetch the alias map over SSH](#fetch-the-alias-map-over-ssh)).
4. Download the script and run it with Windows PowerShell 5.1:

```powershell
Invoke-WebRequest https://raw.githubusercontent.com/rexsun/wow_forever/main/Interface/sync_from_github.ps1 -OutFile .\sync_from_github.ps1
powershell -ExecutionPolicy Bypass -File .\sync_from_github.ps1 -Mode Install -GameRoot 'D:\...\World of Warcraft\_forever_'
```

If the game root is not a Git checkout yet, Install creates one:

- It keeps the Git data in `repo.git` in the private state directory (see [Maintenance](#maintenance)) and leaves only a one-line `.git` pointer file in the game root. Battle.net checks every file under the install, and Git writes its object files read-only. A `.git` folder in the game root fails that check, and Battle.net then repairs the game with repeated same-version updates.
- It moves the old `Interface` folder to `bootstrap-<timestamp>` in `WoW Addon Backups\<game folder>` beside the WoW install folder (for `D:\Program Files\World of Warcraft\_forever_` that is `D:\Program Files\WoW Addon Backups\_forever_`). Keeping backups outside the Battle.net install stops its file checks from scanning them. If your account can't create or write that folder, as under Blizzard's default `C:\Program Files (x86)`, backups go to `addon-backups` inside the game root instead. To keep them outside, have an administrator create the folder once and give your account Modify permission on it.
- It copies the Git-ignored private files found in that old folder into the new `Interface`: `.env`, and the CharacterUIBaseline source configuration (`Settings/character-ui-source.local.json`, `AddOns/CharacterUIBaseline/Source.local.lua`) that an earlier adoption brought over. Later syncs leave these ignored files alone.
- It copies any tracked YUI font it is about to replace into the same backup.
- It leaves the rest of `Fonts`, the client and `WTF` alone.
- If anything fails, it rolls all of this back.

Install then registers the current-user task `WoWSync-<installation-hash>`. The task starts 30 seconds after sign-in, runs without elevation and opens no visible window. Install finishes by running one sync in the terminal.

If the game root is already a checkout with a `.git` folder inside it, from before Install kept Git data outside, Install moves that folder to `repo.git` in the private state directory. Each sync does the same for older installations. The move copies first, checks that the checkout still points at the same commit, and only then deletes the old folder. If anything fails, `.git` stays where it was and the log says why.

If the game lives under `C:\Program Files`, grant your account Modify permission on the game root instead of running elevated. If Git reports that the folder is owned by another account, Install adds that one path to Git's `safe.directory`.

## What each sync does

1. Fetches `main`, retrying three times 30 seconds apart. If the machine is offline, it continues with the current checkout.
2. Waits for this installation's WoW to close, if it is running.
3. Moves the checkout to `origin/main`.
   - Edits to tracked files are first saved as `local-changes-<timestamp>.patch` in the private state directory.
   - Local commits are kept on a `sync-backup-<timestamp>` branch.
   - Addons removed upstream disappear along with their tracked files. Untracked and ignored files stay.
4. On an owner machine with `-EnvSource` set, installs the newest auction price feed from the always-on host (see [the AuctionPriceFeed readme](Interface/AddOns/AuctionPriceFeed/readme.md)) as the Git-ignored addon `AuctionPriceFeed_Data`, when its snapshot is newer than the installed one. A missing or malformed feed is logged as `Price feed not refreshed` and never stops the sync. `-Mode FeedOnly` runs only this step, without waiting for WoW to close.
5. Restores `Interface/Settings/WTF` through `watch_wtf_settings.ps1 -Mode Restore` (with `-PublicAccount <account>` for a player), but only when that folder changed since its last successful restore, or once for `-Settings SelfHosted`; a self-hosted machine whose resolution fit failed retries only the fit at later sign-ins (`selfHostedFitPending` in `sync.json`), never the restore. The bundle holds the account-wide settings of every installed addon (see [what is covered](Interface/Settings/readme.md#privacy-and-coverage)). Settings you change in game therefore survive until the bundle changes again. On an owner machine with `-EnvSource` set, the restore first fetches `Interface\.env` from the main machine. If `.env`, uv or the account folder is missing, the restore is skipped or fails with a hint, and the next sign-in retries it. If WoW is started while the restore runs, the restore rolls back, waits for the game to close and then runs once more.
6. Fits the window to this machine. Like `adopt_addons.ps1 -Resolution`, it sets `gxWindowedResolution` and the EllesmereUI options-panel scale, and keeps the restored gameplay UI scale. The resolution comes from the first of these that applies:
   1. a fixed `-Resolution` given to Install (`Auto` clears it);
   2. the game's own setting, whenever it differs from what the script last wrote. This covers the first run and later in-game changes;
   3. the value last applied;
   4. the primary display's mode in physical pixels.

   Each value snaps to the largest supported size that fits: 1920x1080, 2560x1440 or 3840x2160. An ultrawide 3440x1440 display becomes 2560x1440.

## Fetch the alias map over SSH

Owner machines only. The synced machine pulls the map itself when a restore is pending. It pulls from an always-on host, such as a home server, and not from the main machine. The main machine may be switched off or asleep when a synced machine signs in, and a restore that needs new aliases cannot run without them. The main machine's settings watcher publishes the map to that host after every export, so the host has every alias before the bundle that uses them is committed.

The always-on host needs an OpenSSH server and `sh`, `base64`, `grep` and `sed`; macOS and Linux have them. Run [`Interface/tools/env-map-store-tests.sh`](Interface/tools/env-map-store-tests.sh) there once to check them.

1. On the always-on host, make a private folder and copy [`Interface/tools/env_map_store.sh`](Interface/tools/env_map_store.sh), [`feed_store.sh`](Interface/tools/feed_store.sh) and [`wowsync_read.sh`](Interface/tools/wowsync_read.sh) into it:

   ```sh
   mkdir -m 700 ~/.wowsync
   cp env_map_store.sh feed_store.sh wowsync_read.sh ~/.wowsync/
   ```

2. On the main machine and on each synced machine, create a key without a passphrase. The hidden tasks cannot answer a prompt.

   ```powershell
   ssh-keygen -t ed25519 -N '""' -C wowsync-publish -f $HOME\.ssh\wowsync_publish_ed25519   # main machine
   ssh-keygen -t ed25519 -N '""' -C wowsync -f $HOME\.ssh\wowsync_ed25519                   # synced machine
   ```

3. On the always-on host, authorize both keys in `~/.ssh/authorized_keys`, each with a forced command. Use the folder's full path:

   ```text
   restrict,command="/bin/sh /Users/me/.wowsync/env_map_store.sh /Users/me/.wowsync" ssh-ed25519 AAAA... wowsync-publish
   restrict,command="/bin/sh /Users/me/.wowsync/wowsync_read.sh /Users/me/.wowsync" ssh-ed25519 AAAA... wowsync
   ```

   `restrict` turns off forwarding and terminals, and `command=` replaces whatever the client asks to run. The publishing key can only store a map or a price feed: the store keeps a new map only when it keeps every alias the stored copy has, and a feed only when its snapshot is newer. The reading key can only print the map as base64 or the stored price feed, both plain ASCII, so they reach the synced machine unchanged. A reading line from before the price feed (`command="/usr/bin/base64 -i .../forever.env"`) still serves the map; switch it to `wowsync_read.sh` so synced machines also get prices:

   ```sh
   sed -i.bak 's#command="/usr/bin/base64 -i \([^"]*\)/forever.env"#command="/bin/sh \1/wowsync_read.sh \1"#' ~/.ssh/authorized_keys
   ```

   Run [`Interface/tools/feed-store-tests.sh`](Interface/tools/feed-store-tests.sh) beside the copied scripts to check the host's tools.

4. On the main machine, record the host and publish once:

   ```powershell
   .\Interface\watch_wtf_settings.ps1 -Mode Publish -EnvTarget user@always-on-host -EnvTargetKey $HOME\.ssh\wowsync_publish_ed25519
   ```

   After this, the settings watcher publishes whenever an export changes the map, and at each start. If the host can't be reached, `watcher.log` gets `Alias map not published: <reason>` and the watcher tries again every 5 minutes. `-Mode Export` publishes too. `-Mode Publish` sends the map now, and `-EnvTarget off` turns publishing off. The record and the last published map's fingerprint are in the watcher's private state directory (`env-publish.json`, `env-published`).
5. On each synced machine, record the host once:

   ```powershell
   .\Interface\sync_from_github.ps1 -Mode Install -EnvSource user@always-on-host -EnvSourceKey $HOME\.ssh\wowsync_ed25519
   ```

   A synced machine behind a different router than the always-on host cannot reach it. Give such a machine a comma-separated list, tried in order until one sends a valid map, and add a machine it can reach, such as a main machine connected to both networks: `-EnvSource user@always-on-host,user@main-host`. The same key must be authorized on each. On a Windows main machine, authorize it with a forced command that prints `Interface\.env` as base64:

   ```powershell
   $read = "`$ProgressPreference = 'SilentlyContinue'; [Convert]::ToBase64String([IO.File]::ReadAllBytes('D:\...\World of Warcraft\_forever_\Interface\.env'))"
   'restrict,command="powershell -NoProfile -NonInteractive -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($read)) + '" ' + (Get-Content .\wowsync_ed25519.pub)
   ```

   That line goes in `%ProgramData%\ssh\administrators_authorized_keys` for an administrator account, otherwise in `~\.ssh\authorized_keys`. Such a source serves only the map, so the price feed still comes from the always-on host. When it is unreachable, the price feed is skipped.

   An always-on host can also join the synced machine's network over Wi-Fi as a second link, keeping its wired link as the default route. Use its Wi-Fi address in the list, such as `-EnvSource user@192.168.68.83,user@main-host`: its `.local` name does not resolve from that network. Some mesh routers do not pass broadcasts to a Wi-Fi client, and the TP-Link network here is one. Other machines then cannot look up the host's hardware address (ARP), so ping and port 22 fail, although the host itself can reach them. Pin the address once in an elevated PowerShell on the synced machine; the entry survives restarts:

   ```powershell
   $if = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object IPAddress -like '192.168.68.*').InterfaceIndex
   New-NetNeighbor -InterfaceIndex $if -IPAddress 192.168.68.83 -LinkLayerAddress 'd0-11-e5-39-fe-5b' -State Permanent
   ```

   Use the host's Wi-Fi hardware address (`ifconfig en1 | grep ether` on a Mac), and turn off its private Wi-Fi address for that network so the address stays fixed. The pin works only while the host keeps the same IP address on that network, so reserve that address for it in the router's DHCP settings. If the address changes, the log shows `<source> does not answer on port 22`. Map fetches then fall through to the next source and the price feed is skipped. To recover, find the host's new address (`ipconfig getifaddr en1` on a Mac). Replace the pinned entry (`Remove-NetNeighbor -IPAddress <old>`, then the command above), and change the address in the list (`-Mode Install -EnvSource ...`).

Each fetch first checks that port 22 answers within 5 seconds, and `ssh` is stopped after 60 seconds, so an unreachable host costs the sync a few seconds. The check tries every address the host name resolves to at once, since an mDNS name also lists adapters this machine cannot reach, and `ssh` then connects to the address that answered. The fetched map replaces the local one only when it keeps every alias the local copy has, because the main machine only ever adds aliases. The replaced copy is saved as `env-<timestamp>.bak` in the private state directory, and the two newest are kept. A refused map, an unreachable source or a missing key is logged as `Interface\.env not refreshed`. The restore then runs with the local copy, and if that fails, the next sign-in tries again. The first connection records the source's host key. `-EnvSource off` turns fetching off.

## Maintenance

The private state directory `%LOCALAPPDATA%\WowSettings\<installation-hash>\` holds `sync.json`, the rotating `sync.log` and the checkout's Git data `repo.git`. Don't delete it while sync is installed: the game root's `.git` file points into it. `-Mode Status` shows where the Git data and backups are.

Every backup kind keeps only its two newest copies, and older ones are deleted:

- After each sync: `bootstrap-*` folders, `local-changes-*.patch`, `env-*.bak` and `sync-backup-*` branches.
- After each settings restore: `restore-*` folders in the state directory's `backups`.
- After each run of `adopt_addons.ps1` and `tools/character_ui_baseline.py refresh`: their own backup folders.

Folders with other names in the backup folder are never touched. `sync.json` records the tool paths, the fixed resolution, the applied resolution, the alias-map source, the settings mode (`settings`), the player's account folder (`settingsAccount`) and the last restored bundle (`restoredTree` for in-sync, `selfHostedTree` for self-hosted).

```powershell
.\Interface\sync_from_github.ps1 -Mode Status
.\Interface\sync_from_github.ps1 -Mode Sync
.\Interface\sync_from_github.ps1 -Mode Install -Resolution 2560x1440
.\Interface\sync_from_github.ps1 -Mode Uninstall
```

Tests: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File Interface/tools/sync-from-github-tests.ps1`. The settings bundle itself is described in [Interface/Settings/readme.md](Interface/Settings/readme.md).
