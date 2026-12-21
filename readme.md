# WoW: Forever add-ons

Version control for the user interface of a **World of Warcraft: Forever** client (`wowf`). The repository root is the game's `_forever_` folder. Interface files, selected custom fonts and anonymous settings snapshots are eligible for version control. The game client, caches, logs and live `WTF` settings are ignored (see [.gitignore](.gitignore)).

## Game version

| | |
| --- | --- |
| Client | 1.60.1.70790 (`wowf`, region `us`) |
| Add-on interface | 16001 |

Every add-on here must declare Interface 16001 in its TOC and work on this client.

## Contents

- [Interface/AddOns/readme.md](Interface/AddOns/readme.md): YUI v338, modular EllesmereUI 9.4 frames/nameplates, RXPGuides and four specialist addons, with OverlapSettingsGuard. The frame and arrow setup has been reported working in-game; see the inventory for remaining caveats.
- [Interface/AddOns/updates-2026-Q4.md](Interface/AddOns/updates-2026-Q4.md): change log, one file per calendar quarter (`updates-YYYY-QN.md`), newest first. It covers installs, removals, setting changes and local patches, which upstream updates can overwrite. [Interface/CHANGELOG.md](Interface/CHANGELOG.md) links every quarter.
- [Interface/AGENTS.md](Interface/AGENTS.md): rules for maintaining the add-ons.
- [Interface/Settings/readme.md](Interface/Settings/readme.md): anonymous settings snapshots after game exit, with readable local review and manual Git staging/commits.
- [auto-update.md](auto-update.md): set up another machine to update its add-ons and settings from GitHub at every sign-in.

## Updating

Exit the game before replacing add-on folders. Record each change in the current quarter's `AddOns/updates-YYYY-QN.md` and keep `readme.md` in sync. Then commit.

The `ForeverUI` branch preserves the addon bundle before the 2026-10-10 replacement. Its saved settings are separately backed up in `addon-backups/foreverui-replacement-20261010-211803/WTF`; switching branches does not restore WTF.

## Install with the wizard

Close WoW, then run this in Windows PowerShell 5.1:

```powershell
powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/rexsun/wow_forever/main/Interface/install_wizard.ps1 | iex"
```

The wizard finds the `_forever_` folder (Battle.net's install record, the script's own folder, Blizzard's default path, then a scan of your fixed disks) and asks you to confirm it. It offers to install Git and uv with `winget` when they are missing, then asks up to six questions. Pressing Enter takes the default shown in brackets:

| Question | Default | Choices |
| --- | --- | --- |
| Game folder | the first folder found | any listed folder, another folder you type, or quit |
| 1. Delete already installed add-ons? | **Yes** | Yes / No |
| 2. Adopt the default settings from GitHub? | **No** | Yes / No |
| 2a. Which account receives the settings? (only with settings *Yes* and several account folders) | **the first folder** | one of your `WTF\Account` folders |
| 3. Screen resolution (only with settings *Yes*) | **the detected size**, or *Other* when it is not one of the three | 1920x1080 / 2560x1440 / 3840x2160 / Other |
| 4. Auto-update from GitHub? | **On** | On / Off |
| 4a. Keep your settings in sync with GitHub? (only with settings *Yes* and auto-update *On*) | **self-hosted** (**in-sync** on the owner's machines) | in-sync / self-hosted |

The prompts to grant folder access, to install Git or uv, and the final *Proceed?* default to Yes.

1. **Delete already installed add-ons?** *Yes* moves them to a backup so only this repository's add-ons remain. *No* keeps add-ons the repository does not ship; if one has the same name as a repository add-on, the repository's wins and yours goes to the backup. Kept add-ons are not supported and can clash with the pack.
2. **Adopt the default settings from GitHub?** *No* leaves `WTF` untouched, now and at every later update. *Yes* applies the owner's default settings (EllesmereUI, YUI, GatherLite, DBM-Core, Details and the other add-ons the bundle covers) to your own Battle.net account. It needs no private file: the wizard decodes the bundle with the public map [`Interface/Settings/public-map.env`](Interface/Settings/readme.md#public-default-settings), and the settings replace the files they cover in your account folder, with a private backup first. The owner's exported settings are public on GitHub, and every profile name in them is replaced by a neutral `Forever <n>`. Log in and enter the world once, then log out, before running the wizard so your account folder exists; with none, the wizard installs as *No* and says so. With one account folder the wizard uses it, with several it asks (2a). New characters share the *Default* EllesmereUI and YUI profiles; guide progress, keybindings and character-only layouts stay per character, and DBM keeps its boss-mod options per character, so those do not transfer.
3. **Screen resolution:** the chosen size is applied at every sign-in when in-sync, once when self-hosted. *Other* prints `your screen resolution is not yet supported, may have issues` and uses the largest supported size that fits.
4. **Auto-update from GitHub:** *On* registers the hidden sign-in task `WoWSync-<installation-hash>`; *Off* installs once.
   - **4a. Keep your settings in sync?** *in-sync* applies the defaults again whenever GitHub changes them and fits the resolution at every sign-in, so your own tweaks are replaced each time. *self-hosted* applies them and fits the resolution once, then never writes `WTF` again. Running the wizard again and answering Yes to the default settings applies the defaults again over your own changes; answer No to keep your own settings, and change the resolution in the game then. With auto-update *Off* the choice is self-hosted without asking.

If your account cannot write to the game folder (as under `C:\Program Files (x86)`), the wizard offers a one-time elevated `icacls` grant of Modify on that folder; Git's installer may also ask for administrator approval. Backups go to `WoW Addon Backups\_forever_` beside the install, or `_forever_\addon-backups` when that is not writable; the wizard prints the path.

Run the wizard again to change your answers. To see the state: `powershell -ExecutionPolicy Bypass -File "<game folder>\Interface\sync_from_github.ps1" -Mode Status`.

## Keeping another machine in sync

[`Interface/sync_from_github.ps1`](Interface/sync_from_github.ps1) keeps a second installation on `main`. Install it once on that machine, with WoW closed:

```powershell
powershell -ExecutionPolicy Bypass -File .\sync_from_github.ps1 -Mode Install -GameRoot 'D:\...\World of Warcraft\_forever_'
```

Install turns the game root into a checkout if it isn't one yet, with its Git data outside the install, and registers a hidden current-user task `WoWSync-<installation-hash>` that runs at every sign-in. Each sync:

1. fetches `main` and waits for that installation's WoW to close;
2. force-resets the checkout to `origin/main`, saving tracked edits as a patch and local commits on a `sync-backup-<timestamp>` branch;
3. restores the `Interface/Settings/WTF` bundle when it changed and the settings choice is in-sync, or once when it is self-hosted. A player's restore uses the public map and the account folder chosen at install. On the owner's machines it needs the private `Interface\.env` from the main machine, copied by hand, or fetched over SSH with `-EnvSource` from an always-on host that the main machine's settings watcher publishes it to;
4. fits the windowed resolution and EllesmereUI options scale to the display.

Use it only on machines that consume the repository: Install refuses a checkout with uncommitted or unpushed work, or one running the settings export watcher. `-Mode Status`, `-Mode Sync` and `-Mode Uninstall` show the state and log, run a sync now, and remove the task. The private state and log are in `%LOCALAPPDATA%\WowSettings\<installation-hash>\`.

Keep Git data and backups outside the install. Battle.net checks every file under `_forever_`, and Git writes its object files read-only. A `.git` folder in the game root fails that check ("Permissions check failure"), and Battle.net then repairs the game with repeated same-version updates.

- **Git data:** the script keeps it in `repo.git` in the private state folder, with only a `.git` pointer file in the game root. Install and every sync move an older in-game `.git` folder there.
- **Other checkouts:** on a machine without the sync, such as the one where add-ons are edited, move the Git data out by hand with `git init --separate-git-dir <folder outside the install>`.
- **Backups:** they go to `WoW Addon Backups\_forever_` beside the WoW install folder. If your account can't write there, as under `C:\Program Files (x86)`, they fall back to `addon-backups` inside the game root. To keep them outside, have an administrator create the folder once and give your account Modify permission on it.

[auto-update.md](auto-update.md) has the full setup, the SSH alias-map fetch and the maintenance commands.

## Release migration

The active project is now in `_forever_` for the installed `wowf` release build 1.60.1.70532 (Interface 16001). The beta copy is retained only as a migration source; use the release folder for subsequent edits and Git operations.

The 2026-10-23 migration carries Git history and uncommitted changes, the complete Interface (including private snapshot aliases and source configuration), live WTF and Fonts. Historical addon backups, diagnostics, utility files and private watcher state are preserved in `WoW Addon Backups/_forever_/beta-migration-20261023-141603/`, beside the WoW install folder (moved out of `_forever_/addon-backups/` on 2026-11-25). These private files stay outside version control. Client binaries and caches come from the release installation.

The beta settings watcher is removed and the release watcher uses the release installation path. Existing beta realm/character folders remain intact; release realms and characters may have different identities, so select the intended shared profiles and update the private source-character configuration if needed after first login. Migration and offline tests do not establish in-game compatibility or rendering at 1080p, 1440p and 4K.
