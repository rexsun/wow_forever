# Settings snapshots

`WTF/` under this directory is generated after the game exits. It is eligible for version control; the live game-root `WTF/` remains ignored. Newly generated snapshots are untracked until you manually add them.

The tool never stages, commits or pushes. Export leaves live WTF untouched; Restore changes only the represented approved live files.

With `character-ui-source.local.json` configured, export also refreshes CharacterUIBaseline's two generated addon files from the selected source's persisted UI settings. This runs in the existing post-exit watcher; live WTF remains read-only. The private JSON makes the source account, realm folder, character folder and in-game realm configurable. Copy `character-ui-source.example.json` to that private filename to configure another installation; do not publish the private file. See [login UI sync](../AddOns/CharacterUIBaseline/readme.md).

## Operation

From the game's Interface directory, install and immediately start the current-user sign-in task:

```powershell
.\watch_wtf_settings.ps1 -Mode Install
```

Alternatively run the watcher in a terminal, stopping it with Ctrl+C:

```powershell
.\watch_wtf_settings.ps1 -Mode Watch
```

The sign-in task uses `watch_wtf_settings.vbs` through Windows Script Host to launch PowerShell invisibly from the outset. Export helpers also run without console windows; background status stays in the private `watcher.log`. Manual Export, Review and Restore still return output to the invoking terminal. Run Install again to upgrade an existing task. Install, Uninstall and Restore stop the task and also end its hidden PowerShell watcher, which Task Scheduler leaves running when it stops the `wscript.exe` launcher. A watcher started from a terminal is left alone.

The watcher polls every two seconds. It observes only WoW executables directly in this installation, waits until all of them have exited, then requires six seconds without WTF file changes. A restart during export defers the snapshot. Starting the watcher while the game is closed exports one baseline. Failed exports retry after 30 seconds and preserve the previous snapshot. Duplicate watcher instances are prevented.

If one addon's saved-variables file cannot be parsed, the rest still export. That file keeps its previous snapshot, and `watcher.log` gets a `Skipped <file>: <reason> Line <n>.` line. While the skip lasts, the pre-commit hook prints a warning but doesn't block. Strings that WoW saved with invalid UTF-8 bytes (for example, cut mid-character) are kept byte for byte through export and restore. A failed CharacterUIBaseline refresh is logged as `Skipped UI baseline refresh: …` and no longer stops the settings export.

Manual export or validation, with the game closed:

```powershell
.\watch_wtf_settings.ps1 -Mode Export
.\watch_wtf_settings.ps1 -Mode Export -DryRun
```

Synced machines fetch the private alias map from an always-on host. With a host recorded by `-Mode Publish -EnvTarget user@host -EnvTargetKey <key>`, the watcher and `-Mode Export` publish the map there whenever it changes, and the watcher retries every 5 minutes while the host is unreachable. Setup is in [auto-update.md](../../auto-update.md#fetch-the-alias-map-over-ssh).

Review readable changes against HEAD locally:

```powershell
.\watch_wtf_settings.ps1 -Mode Review
git diff -- Settings/WTF
git status --short -- Settings/WTF
```

Review resolves private aliases, so its terminal output can contain your identifiers. Keep that output local. Ordinary Git diffs contain aliases. After reviewing, stage and commit explicitly:

```powershell
git add -- Settings/WTF
git commit -m "Update interface settings"
```

The export finishes about a minute after WoW exits, so a commit made right after exit could capture stale JSON. A pre-commit hook in `tools/git-hooks/` (enabled by Install through `core.hooksPath`) runs when `Settings/WTF` or `public-map.env` is staged and checks the staged copies. For `Settings/WTF` it blocks the commit if those files changed after staging, or if the approved live WTF files differ from the ones the last export read. Each export records a content fingerprint in the private `last-export.json`. If the commit is blocked, wait for `Anonymous settings exported` in `watcher.log` (or run Export), then stage again. After a Restore, run Export before committing settings. To enable the hook without reinstalling the task, run `git config core.hooksPath Interface/tools/git-hooks` from the game folder.

Remove the sign-in task without deleting settings or the private map:

```powershell
.\watch_wtf_settings.ps1 -Mode Uninstall
```

## Restore the current bundle

With WoW closed, treat the files currently in `Interface/Settings/WTF` as the intended settings bundle:

```powershell
.\watch_wtf_settings.ps1 -Mode Restore -DryRun
.\watch_wtf_settings.ps1 -Mode Restore
```

Restore does not check out a commit or read HEAD. Select your desired snapshot files before running it. It resolves their aliases using `Interface/.env` and restores the original mapped account/character paths already present in this installation. Missing account/character folders, unsafe paths, missing aliases and invalid snapshot data fail before live writes. It does not guess a different account or profile destination.

Exported account-level addon files are restored with their shared configuration and profile definitions. Excluded character records, profile-to-character assignments and runtime data are preserved from the current live file, including excluded data nested inside profiles. This protection also applies to older, unfiltered snapshots: their excluded data is ignored, and legacy character-file snapshots are skipped. Missing addon files can be recreated inside existing account SavedVariables folders without resurrecting excluded historical data.

Within represented addon files, included configuration is replaced by the selected snapshot; omitted included settings are removed. Excluded live data is retained even beneath a profile absent from the selected bundle. Approved CVars represented in Config.json are merged into live Config.wtf; account information and other CVars are preserved. Files absent from the bundle are not deleted.

The command pauses a running scheduled watcher, holds its installation mutex, checks closure and stable writes, then restores under the private state lock. It resumes the task afterward without exporting a startup baseline over your selected bundle. It also resumes the task when it had to end a watcher left behind by an earlier stop. If you run a foreground watcher, stop it with Ctrl+C before restoring. A previously stopped task remains stopped.

Before replacement, changed files and prepared replacements are backed up privately in `<state-directory>\backups\restore-<timestamp>-<id>`. A private manifest records which files existed. Failed writes trigger rollback, including removal of newly created files; incomplete rollback retains the backup and reports its identifier. Neither the selected snapshots nor Git are changed. DryRun validates destinations and data without modifying live files or creating restore backups.

## Public default settings

Other players can adopt these settings on their own Battle.net account without any private file. Every export also writes `Interface/Settings/public-map.env`, a tracked, public decoding map for the committed bundle. Exporting settings therefore makes them publicly readable on GitHub, where the bundle alone is only obfuscated.

The map holds every alias the bundle uses except the account-folder alias, so it carries no account, realm or character name. Every profile name other than `Default` becomes a neutral `Forever <n>` (`<n>` is the number of the profile's `text-NNNNNNN` alias without zero padding, so a profile keeps its public name across exports), in the map and wherever a value refers to it. Profile names are the keys of the `profiles` and `__profiles` tables (EllesmereUI, YUI, GatherLite, Details) and the profile keys in the `*_AllSavedOptions` and `*_AllSavedVars` tables (DBM).

A name gate runs at every export and again at every commit, and refuses to publish while a published string (a text value or a key) matches a private name; number values are never gated:

- **Names:** the `Account\<account>` and `Account\<account>\<realm>\<character>` folders of this installation and every sibling `_*_` installation, plus the comma-separated `WTF_PUBLIC_DENY="name1,name2"` list in the private `Interface/.env` (Battle.net name, guild, realm display names, old characters). Names shorter than 2 characters are ignored.
- **Matching:** case-insensitive whole words (no letter or digit right before or after); an all-digit name (such as a numeric realm folder) matches only a whole string; any string shaped like a BattleTag (`Name#1234`) is always refused.
- **Refusal:** export keeps the previous `public-map.env`, prints `Public map not published: <file> <path> contains a private name` (never the name) and still publishes the bundle; a map that cannot be written (locked, linked) is reported the same way as `Public map not published: <reason>`. Two account scopes in the bundle are refused too.

The commit check (`tools/git-hooks/pre-commit`) runs `wtf_settings.py check-public` whenever `Settings/WTF` or `public-map.env` is staged. It checks the staged copies (what the commit will contain), not the working tree, so a bundle staged without a map is refused and a staged map with a private name is refused even when the working copy is clean. It blocks a bundle whose aliases the map lacks, and a map that contains a private name, so players never pull a bundle they cannot decode. Run it by hand on the working tree with `uv run --no-project python tools/wtf_settings.py check-public`.

Owner machines say so with `WTF_IS_GITHUB_OWNER=True` in `Interface/.env`; a machine whose `.env` holds alias lines and no flag counts as an owner too. They keep decoding with the private map, the SSH alias-map fetch and the price feed. Everyone else is a player. Set the flag before the first export with this feature, then review `public-map.env` before committing it.

A player's restore is `wtf_settings.py restore --public --account <folder>`, or `watch_wtf_settings.ps1 -Mode Restore -PublicAccount <folder>`. It decodes with the game root's `Interface/Settings/public-map.env` only (never `.env`, never a link) and writes into `WTF\Account\<folder>`, which must already exist. Everything else is unchanged: included settings are replaced, excluded ones are kept, the changed files are backed up first and a failed restore rolls back. The integrity anchor is the trusted checkout of the repository.

## Sync another machine from GitHub

To keep another installation updated from GitHub at every sign-in, see [auto-update.md](../../auto-update.md).

## Private .env mappings

`Interface/.env` is ignored by Git; `.env.example` is the shareable format reference. Export generates the full private alias list. Preserve and privately back up this file. Replacing it with the example cannot recover existing snapshots.

```dotenv
WTF_MAP_VERSION=1
# Optional; otherwise locks/logs/backups stay under LocalAppData.
# WTF_SETTINGS_STATE_DIR='D:\Private\WowSettings'
# Owner machines only; see "Public default settings".
# WTF_IS_GITHUB_OWNER=True
# WTF_PUBLIC_DENY="Guild Name,Old Realm"
# Illustrative aliases, not real mappings:
# WTF_TEXT_0000001="settingName"
# WTF_NUMBER_0000001="0.85"
```

PowerShell loads the optional state-directory environment variable. The helper reads the text/number mapping variables directly from the same .env file, rather than putting thousands of aliases into the Windows process environment. Double-quoted values use JSON escaping for quotes, backslashes and newlines; single-quoted values preserve backslashes literally. Variables are data, never shell code. Export preserves non-alias variables when updating the file.

Existing aliases were migrated from the former external map.json without changing snapshots. That old file remains a private historical backup; the tool now uses .env for all mappings. Moving the installation preserves the mappings if .env is copied privately; adjust any explicitly configured state directory for the destination. The optional state directory must be absolute and outside the game repository.

## Privacy and coverage

All strings, including setting keys, profile labels and directory identifiers, become stable `text-*` aliases. All numeric keys and values become `number-*` aliases, so an unexpected numeric identifier cannot leak through an unknown field. Booleans remain visible. Local Review restores readable setting names and values. Lua is parsed as data and never executed. Anonymous JSON preserves table types and mixed keys; it is a review artifact, not a Lua file for the game to load.

The private reverse map is now `Interface/.env`, excluded from Git. Logs, locks and restore backups default to `%LOCALAPPDATA%\WowSettings\<installation-hash>\`, outside this repository, with an optional override in .env. Losing .env prevents consistent exports, readable review and restore. Repeated values remain linkable across snapshots, and the map provides reversibility; this is pseudonymization, not encryption.

Every installed addon's account-level saved-variables file is exported: a file counts as installed when `Interface/AddOns/<name>/` holds a `.toc`, so a newly installed addon is covered without a code change. Two are excluded as a whole because they hold no settings: `!BugGrabber` (the error log) and `CharacterUIBaseline` (the captured source baseline, already published through its generated addon files). Files left behind by removed addons and Blizzard's own `Blizzard_*` UI data have no installed folder and are skipped; Restore also skips a snapshot whose addon is no longer installed. Character SavedVariables files are excluded entirely: they hold per-character progress, combat data and session state, and a new machine has no character folders until each character logs in there. An explicit CVar allowlist includes display resolution, UI scale, camera/nameplate preferences, display effects and sound volumes. Standalone macros/keybindings, backups, logs and arbitrary Config.wtf fields are excluded. File names still reveal which addons you use; stable aliases reveal when values repeat or change.

The helper filters parsed data before assigning aliases:

- Shared UI profile definitions, layouts, fonts, scales, feature preferences and migration markers remain included. Named profiles and class/spec display configuration remain reusable settings; per-character profile assignments do not.
- Character, realm, class, race and faction database scopes and profileKeys are excluded. YUI gold, XP/session statistics, known flights, character installations, chat/input/whisper history, mail records and per-character console preferences are excluded. Only its reviewed global migration/schema markers, switch-prompt preference and settings-window scale are included. HUD spell-preview caches, action-bar runtime status and CPU diagnostics are excluded. So is the absolute `fallback` YUI stores beside each relative frame placement (`layout.frames`, config-set `screenPosition`, YHUD `layout.placements`): YUI re-captures it from live frame geometry at every login, so it follows the last character played rather than any setting. The relative anchor and offset stay included, and Restore keeps the live fallback. The `updatedAt` time that config-set autosave stamps on every capture is excluded too; YUI only displays it.
- EllesmereUI's last-character specialization cache, uninstall recovery records, login-version/patch-notification state and its record of opened option cogs and tips (`cogSeen`, `inlineCogTipSeen`) are excluded. So are the route times and flight speed its flight timer learns at each landing (`flightTimer.times`, `flightTimer.speed`); each machine keeps its own. Shared spec-to-profile configuration and migration markers remain included.
- GearInsight uses a preference allowlist: collection toggle, minimap settings, leveling-panel visibility/position, key HUD/board visibility and position, key mode, and quest-group sharing/range/nameplate preferences. Character identities, progression, deaths, loot, plans, wishlists, generated macros, key sources/backups, upload payloads, social records and navigation/page state are excluded. Unknown GearInsight fields are excluded by default.
- MapUtils exports the top-level preferences of `MAUTTAB` only, such as `INSTANCEPLAYERPOS` (player position on dungeon maps). Every nested table is excluded: friends' transport sightings, per-character flight knowledge, captured and edited pins, What's New state and D4 shared-setting timestamps. Window size and position are excluded too.
- Auctionator keeps its configuration, shopping lists and selling groups; its price database, posting history, vendor-price cache, recent searches and scan time are excluded.
- Details keeps its profiles and options; per-character profile assignments, spell/NPC/item/keystone caches, encounter data, recent players, exit logs, backups and access timestamps are excluded. So are its login counters (`tutorial.logons`, `tutorial.main_help_button`) and the combat segment each window was showing at logout (`segmento`, `sessionId`, `sessionType`, their `_user` copies, `SegmentType`, `tempId`, `overallByUser`).
- GatherLite's node database and Waypoint UI's last-loaded version are excluded.
- DBM keeps its profiles, minimap button and module options; groupmates' keystones (`DBM_Keystones`), the times install reminders were dismissed (`DBM_AnnoyingPopupDisables`) and, in each profile, its last-run revision and the sound and break-timer state it restores after a fight are excluded. So is the `talent<N>` key that boss-mod files (`DBM-Party-*`, `DBM-Raids-*`) set to each character's current spec at login.
- Other installed addons are exported in full, apart from the AceDB character scopes above. When an addon is installed or updated, check its new file with Review and add any cache or history to `EXCLUDED_PATHS` in `tools/wtf_settings.py`.

WoW re-saves frame positions with tiny float drift. When a saved number moved by 0.001 or less, export keeps the previous snapshot's value, so that drift alone doesn't change a snapshot.

The next export removes previously captured excluded data from the current snapshot directory; it does not rewrite Git history or erase historical private aliases. Addon updates may still add real defaults and migrations. Review the filter when addon schemas change; this is a policy for the installed schemas, not a universal detector of arbitrary future character data.

The exporter owns the complete generated `Settings/WTF/` directory and replaces it as a unit. Put hand-written documentation outside it. A private file lock serializes exports and releases automatically if the exporter exits or crashes. The old snapshot is restored on a failed replacement; if Windows also blocks rollback, the previous snapshot is retained in an ignored `.wtf-stage.local-*-backup` directory for recovery.

Windows PowerShell 5.1, `uv`, a uv-managed Python 3.13+ and Git are required. The installed task runs as the current user with limited privileges and a hidden window; no administrator elevation or password is requested. Logs rotate at 1 MiB. They show a failure's reason only when it is one of the tool's fixed messages (with a line number for parse errors). Any other error is logged by its type alone, because its text can contain private account paths. A failure that repeats is logged once until an export succeeds. If a WoW process's executable path cannot be read, export waits rather than assuming closure, and the session is still exported once the path check succeeds again.

`adopt_addons.ps1` still copies live WTF and therefore contains real account paths. Its existing behavior is appropriate for a private machine-to-machine transfer. Copying Interface also copies .env and the snapshots, but does not install the watcher task or copy external logs/backups. Restore remains an explicit command, separate from exit capture.

## Verification

```powershell
uv run --no-project python tools/test_wtf_settings.py
uv run --no-project python tools/test_public_map.py
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/wtf-watcher-tests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/wtf-helper-process-tests.ps1
```

Fixture tests exercise privacy, repeatable output, safe parsing/serialization, .env mappings, unchanged source/index, selective Config merging, private backups, missing destinations, restart refusal and rollback. PowerShell checks exercise session transitions, initial baseline, retry, settling, process filtering and restore's watcher suspension/resumption.
