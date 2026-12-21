<#
.SYNOPSIS
Keeps this installation's Interface on the repository's main branch, applies its settings bundle and fits the
window resolution to this machine.
.DESCRIPTION
Install (once, with WoW closed): turns the game root into a checkout of the repository when it is not one yet,
records git/uv and an optional fixed resolution, registers a hidden current-user sign-in task and runs one sync.
The Git data goes to repo.git in the private state directory, leaving only a .git pointer file in the game root
(see Get-GitDirectory); Install and Sync move an older checkout's .git folder there.
The previous Interface folder is moved to bootstrap-<timestamp> in the backup folder beside the WoW install
(WoW Addon Backups\<game folder>, see Get-AddonBackupRoot); the Git-ignored private files in it
(Interface\.env and the CharacterUIBaseline source configuration) are carried over.

Sync (what the sign-in task runs): fetch main, wait for WoW to close, move the checkout to main, restore the
Settings\WTF bundle through watch_wtf_settings.ps1 when the bundle changed since its last successful restore,
then set gxWindowedResolution and the EllesmereUI options-panel scale. Tracked local edits are saved as a patch
in the private state directory before they are overwritten. On the owner's machines restore needs Interface\.env
copied from the main machine. Any other player restores from the public map Interface\Settings\public-map.env into
the account folder chosen with -SettingsAccount. Both need an account folder created by logging in once; until then
the restore is retried at every sign-in.

Owner machine: Interface\.env holds WTF_IS_GITHUB_OWNER=True, or holds private alias lines and no flag at all. A
machine without .env is a player unless it was given -EnvSource (then it is an owner and fetches the flagged .env); a
flag set to anything other than True is a player and ignores -EnvSource with a warning. Every player never uses the
private map fetch or the price feed.

Resolution: a fixed -Resolution chosen at Install wins. Otherwise the game's own setting is adopted whenever it
differs from what this script last wrote (first run, or a change made in game), else the primary display is used.
Values snap to the largest supported size that fits: 1920x1080, 2560x1440 or 3840x2160.

Private map: with -EnvSource user@host (and -EnvSourceKey for a dedicated key) given at Install, every sync with a
pending restore first fetches Interface\.env from that machine over SSH. A comma-separated list of sources is tried in
order until one answers with a valid map, for a machine that cannot always reach the first one. The fetched map replaces the local one only
when it keeps every alias the local copy has; the old copy is kept in the private state directory. When the source
is off or unreachable the local copy is used and the restore is retried at the next sign-in. -EnvSource off clears
the setting.

Price feed: with -EnvSource set, every sync also fetches the auction price feed that the server's bgop task
wow_ah_price publishes to the same host, and installs it as the Git-ignored addon AuctionPriceFeed_Data when
its snapshot is newer than the installed one. The feed is never fetched from the main machine itself. FeedOnly runs
just this step, without waiting for WoW to close, to refresh prices before playing.

Settings: -Settings Off (stored in the private state, so every later sign-in sync honours it) leaves everything under
WTF untouched: no settings bundle restore and no resolution fit. -Settings InSync restores the bundle whenever it
changes and fits the resolution at every sign-in. -Settings SelfHosted restores the bundle and fits the resolution
once, then leaves WTF untouched; running Install again with -Settings SelfHosted applies the defaults once more.
-Settings On, from older installs, is read as InSync. Leaving it out keeps the stored choice, which is InSync until
one is given. -SettingsAccount names the WTF\Account folder that a player's restore writes into.

Auto-update: -AutoUpdate Off at Install registers no sign-in task (and removes one that exists); the install still
runs one sync. Left out, the task is registered as before.

Add-ons: -AddOns Keep at the first install moves add-on folders that the repository does not ship back into
Interface\AddOns (a same-named folder stays in the backup, the repository's wins). -AddOns Replace on an existing
checkout moves add-on folders that are neither tracked nor Git-ignored to removed-addons-<timestamp> in the backup
folder. A kept add-on that a later update starts shipping is moved to replaced-addons-<timestamp> in the backup
folder before the repository's copy is checked out. At the first install Replace, and on an existing checkout Keep,
is the default behaviour. Only the newest backups of each kind are kept.

Uninstall removes the task only. Status prints configuration, state and the recent log.
.EXAMPLE
.\Interface\sync_from_github.ps1 -Mode Install
.EXAMPLE
.\sync_from_github.ps1 -Mode Install -GameRoot 'D:\Games\World of Warcraft\_forever_' -Resolution 2560x1440
#>
[CmdletBinding()]
param(
    [ValidateSet('Sync', 'Install', 'Uninstall', 'Status', 'FeedOnly')]
    [string]$Mode = 'Sync',
    [string]$GameRoot,
    [string]$Repository = 'https://github.com/rexsun/wow_forever.git',
    [ValidatePattern('^[A-Za-z0-9._/-]+$')]
    [string]$Branch = 'main',
    [ValidateSet('Auto', '1920x1080', '2560x1440', '3840x2160')]
    [string]$Resolution,
    [ValidatePattern('^(off|[A-Za-z0-9._-]+@[A-Za-z0-9._-]+(,[A-Za-z0-9._-]+@[A-Za-z0-9._-]+)*)$')]
    [string]$EnvSource,
    [string]$EnvSourceKey,
    [ValidateSet('Off', 'InSync', 'SelfHosted', 'On')]
    [string]$Settings,
    [string]$SettingsAccount,
    [ValidateSet('On', 'Off')]
    [string]$AutoUpdate,
    [ValidateSet('Keep', 'Replace')]
    [string]$AddOns
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:LogPath = $null
# Newest backups kept of each kind: bootstrap folders, local-edit patches, .env copies and sync-backup branches.
# adopt_addons.ps1 and tools\wtf_settings.py (settings-restore and UI-baseline backups) keep the same number.
$KeptBackups = 2
# Git-ignored files under Interface that GitHub cannot provide; Install keeps them from the replaced folder.
$PrivateInterfaceFiles = @(
    '.env',
    'Settings\character-ui-source.local.json',
    'AddOns\CharacterUIBaseline\Source.local.lua'
)

<#
.SYNOPSIS
Where backups for this game root go; matches adopt_addons.ps1 and addon_backup_root in tools\character_ui_baseline.py.
.DESCRIPTION
Kept here rather than in a module because Install runs before the game root has a checkout. The folder holding the
WoW install gets 'WoW Addon Backups\<game folder>': outside the Battle.net install, which scans and repairs every file
under it, but on the same volume so folders can be moved in. A game root with no folder above its install, or one
whose folder above cannot be written by this account (the default C:\Program Files (x86)), keeps the old in-game
'addon-backups'.
#>
function Get-AddonBackupRoot([string]$GameRoot) {
    $game = [IO.Path]::GetFullPath($GameRoot).TrimEnd('\')
    $inside = Join-Path $game 'addon-backups'
    $install = [IO.Path]::GetDirectoryName($game)
    $outside = if ($install) { [IO.Path]::GetDirectoryName($install) } else { $null }
    if (-not $outside) { return $inside }
    $beside = Join-Path $outside ('WoW Addon Backups\' + [IO.Path]::GetFileName($game))
    if (Test-DirectoryWritable $beside) { return $beside }
    return $inside
}

function Test-DirectoryWritable([string]$Path) {
    try {
        [IO.Directory]::CreateDirectory($Path) | Out-Null
        $probe = Join-Path $Path ('.write-test-' + [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($probe, '')
        [IO.File]::Delete($probe)
        return $true
    } catch { return $false }
}

function Get-InstallationId([string]$Root) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Root.ToLowerInvariant())
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').Substring(0, 16).ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Resolve-GameRoot([string]$Requested) {
    $candidate = if ($Requested) { $Requested }
    elseif ((Split-Path $PSScriptRoot -Leaf) -ieq 'Interface') { Split-Path $PSScriptRoot -Parent }
    else { throw 'Supply -GameRoot (the folder containing Wow.exe, Interface and WTF).' }
    $root = [IO.Path]::GetFullPath($candidate).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw "Game root does not exist: $root" }
    if (@(Get-ChildItem -LiteralPath $root -Filter 'Wow*.exe' -File).Count -eq 0) {
        throw "Not a game root (no Wow*.exe): $root"
    }
    return $root
}

function Get-StateDirectory([string]$Root) {
    return Join-Path $env:LOCALAPPDATA ('WowSettings\' + (Get-InstallationId $Root))
}

<#
.SYNOPSIS
Where this installation's Git data lives. The game root holds only a '.git' pointer file to it.
.DESCRIPTION
Battle.net checks every file under the install, and Git writes its object files read-only. A .git folder in the game
root fails that check ("Permissions check failure") and makes Battle.net repair the game with repeated same-version
updates. The private state directory is always writable by this account, wherever the game is installed.
#>
function Get-GitDirectory([string]$Root) {
    return Join-Path (Get-StateDirectory $Root) 'repo.git'
}

function Get-GitPointerTarget([string]$Root) {
    $dotGit = Join-Path $Root '.git'
    if (-not (Test-Path -LiteralPath $dotGit -PathType Leaf)) { return $null }
    $line = @(Get-Content -LiteralPath $dotGit -TotalCount 1)[0]
    if ($line -notmatch '^gitdir:\s*(.+?)\s*$') { return $null }
    $target = $Matches[1]
    if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path $Root $target }
    return [IO.Path]::GetFullPath($target)
}

function Write-SyncLog([string]$Message) {
    $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    Write-Host $line
    if (-not $script:LogPath) { return }
    if ((Test-Path -LiteralPath $script:LogPath) -and (Get-Item -LiteralPath $script:LogPath).Length -gt 1MB) {
        Move-Item -LiteralPath $script:LogPath -Destination ($script:LogPath + '.old') -Force
    }
    Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
}

function Invoke-Native([string]$Executable, [string[]]$Arguments, [hashtable]$Environment = @{}, [int]$TimeoutSeconds = 0, [Text.Encoding]$OutputEncoding) {
    $start = New-Object Diagnostics.ProcessStartInfo
    if ($OutputEncoding) { $start.StandardOutputEncoding = $OutputEncoding }
    foreach ($name in $Environment.Keys) { $start.EnvironmentVariables[$name] = [string]$Environment[$name] }
    $start.FileName = $Executable
    $start.Arguments = ($Arguments | ForEach-Object {
        '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
    }) -join ' '
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.EnvironmentVariables['GIT_TERMINAL_PROMPT'] = '0'
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $start
    try {
        $null = $process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if ($TimeoutSeconds -gt 0 -and -not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { }
            throw "$([IO.Path]::GetFileName($Executable)) did not finish within $TimeoutSeconds seconds."
        }
        $process.WaitForExit()
        return [pscustomobject]@{
            Code   = $process.ExitCode
            Output = $stdout.GetAwaiter().GetResult().TrimEnd("`r", "`n")
            Error  = $stderr.GetAwaiter().GetResult().TrimEnd("`r", "`n")
        }
    } finally { $process.Dispose() }
}

function Get-LastLine([string]$Text) {
    $lines = @($Text -split '\r?\n' | Where-Object { $_.Trim() })
    if ($lines.Count -eq 0) { return '' }
    return $lines[-1].Trim()
}

function Get-GitReason($Result) {
    $text = $Result.Error + "`n" + $Result.Output
    $fatal = @($text -split '\r?\n' | Where-Object { $_ -match '^(fatal|error):' } | Select-Object -First 1)
    $reason = if ($fatal.Count -eq 1) { $fatal[0].Trim() } else { Get-LastLine $text }
    return $reason.TrimEnd('.')
}

function Invoke-Git([string]$Git, [string]$Root, [string[]]$Arguments, [switch]$AllowFailure) {
    $result = Invoke-Native $Git (@('-C', $Root) + $Arguments)
    if ($result.Code -ne 0 -and -not $AllowFailure) {
        throw ("git $($Arguments[0]) failed: " + (Get-GitReason $result))
    }
    return $result
}

function Test-InstallationRunning([string]$Root) {
    foreach ($process in @(Get-CimInstance Win32_Process -Filter "Name LIKE 'Wow%.exe'")) {
        # An unreadable path may be this installation, so it counts as running.
        if (-not $process.ExecutablePath) { return $true }
        if ((Split-Path $process.ExecutablePath -Parent) -ieq $Root) { return $true }
    }
    return $false
}

function Read-SyncState([string]$StateDirectory) {
    $path = Join-Path $StateDirectory 'sync.json'
    $state = @{}
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $json = [IO.File]::ReadAllText($path) | ConvertFrom-Json
        foreach ($property in $json.PSObject.Properties) { $state[$property.Name] = $property.Value }
    }
    return $state
}

function Save-SyncState([string]$StateDirectory, [hashtable]$State) {
    [IO.Directory]::CreateDirectory($StateDirectory) | Out-Null
    $path = Join-Path $StateDirectory 'sync.json'
    $temporary = $path + '.tmp'
    [IO.File]::WriteAllText($temporary, ($State | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $temporary -Destination $path -Force
}

function Get-StateValue([hashtable]$State, [string]$Name) {
    if ($State.ContainsKey($Name)) { return $State[$Name] }
    return $null
}

function Update-SyncState([hashtable]$State, [hashtable]$Changes) {
    $next = @{}
    foreach ($key in $State.Keys) { $next[$key] = $State[$key] }
    foreach ($key in $Changes.Keys) { $next[$key] = $Changes[$key] }
    return $next
}

function ConvertTo-SettingsMode([string]$Value) {
    switch ($Value) {
        { $_ -in 'On', 'InSync' } { return 'InSync' }
        'SelfHosted' { return 'SelfHosted' }
        'Off' { return 'Off' }
    }
    return $null
}

function Get-EnvFlagValue([string]$Raw) {
    $value = $Raw.Trim()
    if ($value -match '^"([^"]*)"') { return $Matches[1] }
    if ($value -match "^'([^']*)'") { return $Matches[1] }
    return ($value -split ' #', 2)[0].Trim()
}

<#
.SYNOPSIS
True on the owner's machines, where Interface\.env is the private alias map; false for every other player.
.DESCRIPTION
A machine given an -EnvSource (passed or stored) is an owner too, so a fresh owner PC can fetch its .env, and so is a
machine whose stored role is owner while its .env is missing, so the owner is told to copy the .env back. An .env that
sets the owner flag to anything but True keeps the machine a player whatever the source says.
#>
function Test-OwnerMachine([string]$Root, [string]$EnvSource, [string]$StoredRole) {
    $hasSource = [bool]$EnvSource -and $EnvSource -ne 'off'
    $path = Join-Path $Root 'Interface\.env'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $hasSource -or $StoredRole -eq 'owner' }
    $lines = @(Get-Content -LiteralPath $path -Encoding UTF8)
    foreach ($line in $lines) {
        if ($line -cmatch '^\s*(?:export\s+)?WTF_IS_GITHUB_OWNER\s*=\s*(.*?)\s*$') {
            return (Get-EnvFlagValue $Matches[1]) -ieq 'True'
        }
    }
    return $hasSource -or @($lines | Where-Object { $_ -cmatch '^\s*(?:export\s+)?WTF_TEXT_\d{7}\s*=' }).Count -gt 0
}

function Get-ResolutionHint([string]$Message, [switch]$Player) {
    if ($Player -and $Message -match 'not published yet') {
        return 'The default settings are not published yet; it will be retried at the next sign-in.'
    }
    if ($Player -and $Message -match 'alias|public settings map') {
        return 'The public settings map in your checkout is out of date or missing; it will be retried at the next sign-in.'
    }
    if ($Message -match 'alias|\.env|private map') {
        return 'Copy Interface\.env from the main machine again (or Install with -EnvSource so sync fetches it); it gains aliases whenever settings are exported there.'
    }
    if ($Message -match 'Python') {
        return 'Run: uv python install 3.13'
    }
    if ($Message -match 'account or character folder') {
        return 'Log in to the game once with the same account so its WTF folder exists.'
    }
    return 'It will be retried at the next sign-in.'
}

<#
.SYNOPSIS
Chooses the window resolution: fixed override, then a game setting this script did not write, then the last
applied value, then the display. Returns @{ Resolution; Source }.
#>
function Resolve-TargetResolution([string]$Override, [string]$Live, [string]$Applied, [scriptblock]$DisplayProbe) {
    if ($Override -and $Override -ne 'Auto') { return @{ Resolution = $Override; Source = 'fixed' } }
    if ($Live -and $Live -ne $Applied) {
        $size = $Live.Split('x')
        return @{ Resolution = (ConvertTo-SupportedResolution ([int]$size[0]) ([int]$size[1])); Source = "game setting $Live" }
    }
    if ($Applied) { return @{ Resolution = $Applied; Source = 'previous' } }
    $display = & $DisplayProbe
    $size = $display.Split('x')
    return @{ Resolution = (ConvertTo-SupportedResolution ([int]$size[0]) ([int]$size[1])); Source = "display $display" }
}

function Wait-GameClosed([scriptblock]$ProcessProbe, [scriptblock]$SleepAction) {
    $waited = $false
    while ($true) {
        $running = $true
        try { $running = [bool](& $ProcessProbe) } catch { $running = $true }
        if (-not $running) { break }
        if (-not $waited) { Write-SyncLog 'WoW is running; waiting for it to close.' }
        $waited = $true
        & $SleepAction 30000
    }
    # Give the client time to finish writing SavedVariables after it exits.
    if ($waited) { & $SleepAction 10000 }
}

function Update-Checkout([string]$Git, [string]$Root, [string]$Target, [string]$StateDirectory) {
    $head = (Invoke-Git $Git $Root @('rev-parse', '--verify', '--quiet', 'HEAD') -AllowFailure).Output
    $targetCommit = (Invoke-Git $Git $Root @('rev-parse', '--verify', $Target)).Output
    $dirty = (Invoke-Git $Git $Root @('status', '--porcelain', '--untracked-files=no')).Output
    $currentBranch = (Invoke-Git $Git $Root @('symbolic-ref', '--quiet', '--short', 'HEAD') -AllowFailure).Output
    if ($head -eq $targetCommit -and -not $dirty -and $currentBranch -eq $Branch) { return $null }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    if ($dirty) {
        [IO.Directory]::CreateDirectory($StateDirectory) | Out-Null
        $patch = Join-Path $StateDirectory ("local-changes-$stamp.patch")
        Invoke-Git $Git $Root @('diff', 'HEAD', '--binary', ('--output=' + $patch)) | Out-Null
        Write-SyncLog "Local edits to tracked files saved to $patch before being replaced."
    }
    if ($head -and (Invoke-Git $Git $Root @('merge-base', '--is-ancestor', 'HEAD', $targetCommit) -AllowFailure).Code -ne 0) {
        Invoke-Git $Git $Root @('branch', '-f', "sync-backup-$stamp", 'HEAD') | Out-Null
        Write-SyncLog "Local commits kept on branch sync-backup-$stamp."
    }
    $shipped = Get-TrackedAddOnNames $Git $Root $targetCommit
    $collisions = @(Get-UntrackedAddOnNames $Git $Root | Where-Object { $shipped -contains $_ })
    if ($collisions.Count -gt 0) {
        $backup = Move-AddOnFolders $Root $collisions 'replaced-addons-'
        foreach ($name in $collisions) { Write-SyncLog "Kept add-on $name is now shipped by the repository; your copy was moved to $backup." }
    }
    Invoke-Git $Git $Root @('checkout', '--force', '-B', $Branch, $targetCommit) | Out-Null
    return @{ From = $head; To = $targetCommit }
}

<#
.SYNOPSIS
Makes sure uv has a Python 3.13+ for the settings helper, installing one into uv's user store when none exists.
#>
function Initialize-UvPython([string]$Uv) {
    if ((Invoke-Native $Uv @('python', 'find', '--no-project', '>=3.13')).Code -eq 0) { return }
    Write-SyncLog 'No Python 3.13+ found for uv; installing it with uv python install 3.13.'
    $install = Invoke-Native $Uv @('python', 'install', '3.13')
    if ($install.Code -ne 0) { throw ('uv could not install Python 3.13: ' + (Get-LastLine $install.Error)) }
}

function Get-MapLines([string]$Text) {
    return @($Text.TrimStart([char]0xFEFF) -split '\r?\n' | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ })
}

<#
.SYNOPSIS
Decides whether a fetched alias map may replace the local Interface\.env. Returns @{ Action = Keep|Replace|Reject;
Reason; Added }. The main machine only ever adds aliases, so a map that drops or changes one the local copy has is
the wrong file and is refused.
#>
function Test-PrivateMapUpdate([string]$Current, [string]$Fetched) {
    $lines = @(Get-MapLines $Fetched)
    $foreign = @($lines | Where-Object { -not $_.StartsWith('#') -and $_ -notmatch '^[A-Za-z_][A-Za-z0-9_]*=' })
    if ($lines.Count -eq 0 -or $foreign.Count -gt 0) {
        return [pscustomobject]@{ Action = 'Reject'; Reason = 'the source did not send an alias map.'; Added = 0 }
    }
    if (@($lines | Where-Object { $_ -cmatch '^WTF_MAP_VERSION="?1"?$' }).Count -ne 1) {
        return [pscustomobject]@{ Action = 'Reject'; Reason = 'the fetched map has no WTF_MAP_VERSION 1.'; Added = 0 }
    }
    if ($Fetched -ceq $Current) { return [pscustomobject]@{ Action = 'Keep'; Reason = $null; Added = 0 } }
    $aliasPattern = '^WTF_(TEXT|NUMBER)_\d{7}='
    $fetchedAliases = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    foreach ($line in $lines) { if ($line -cmatch $aliasPattern) { [void]$fetchedAliases.Add($line) } }
    $currentAliases = @(Get-MapLines $Current | Where-Object { $_ -cmatch $aliasPattern })
    $missing = @($currentAliases | Where-Object { -not $fetchedAliases.Contains($_) }).Count
    if ($missing -gt 0) {
        return [pscustomobject]@{ Action = 'Reject'; Reason = "the fetched map drops or changes $missing alias(es) the local copy has."; Added = 0 }
    }
    return [pscustomobject]@{ Action = 'Replace'; Reason = $null; Added = $fetchedAliases.Count - $currentAliases.Count }
}

function ConvertFrom-PrivateMapOutput([string]$Text) {
    $compact = $Text -replace '\s', ''
    if (-not $compact -or $compact -notmatch '^[A-Za-z0-9+/]+={0,2}$') { throw 'the source did not send an alias map.' }
    try { return , [Convert]::FromBase64String($compact) }
    catch { throw 'the source did not send an alias map.' }
}

function Resolve-SourceAddress([string]$HostName) {
    $literal = $null
    if ([Net.IPAddress]::TryParse($HostName.Trim('[', ']'), [ref]$literal)) { return , [Net.IPAddress[]]@($literal) }
    try { return , [Net.IPAddress[]]@([Net.Dns]::GetHostAddresses($HostName)) }
    catch { return , [Net.IPAddress[]]@() }
}

<#
.SYNOPSIS
Returns the first address that accepts a TCP connection on the port, or $null when none does within the timeout.
.DESCRIPTION
A multihomed source lists addresses this machine cannot reach: mDNS answers with every adapter, including a second
subnet and Hyper-V's virtual switch, in no fixed order. Connecting to them in turn spends the whole timeout on the
first dead one, so every address is tried at once.
#>
function Find-ReachableAddress([Net.IPAddress[]]$Addresses, [int]$Port = 22, [int]$TimeoutMilliseconds = 5000) {
    $clients = New-Object 'Collections.Generic.List[Net.Sockets.TcpClient]'
    $pending = New-Object 'Collections.Generic.List[Threading.Tasks.Task]'
    $addressOf = @{}
    try {
        foreach ($address in $Addresses) {
            $client = New-Object Net.Sockets.TcpClient ($address.AddressFamily)
            $clients.Add($client)
            $task = $client.ConnectAsync($address, $Port)
            $pending.Add($task)
            $addressOf[$task] = $address
        }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($pending.Count -gt 0) {
            $remaining = $TimeoutMilliseconds - [int]$clock.ElapsedMilliseconds
            if ($remaining -le 0) { break }
            $index = [Threading.Tasks.Task]::WaitAny($pending.ToArray(), $remaining)
            if ($index -lt 0) { break }
            $done = $pending[$index]
            $pending.RemoveAt($index)
            if ($done.Status -eq [Threading.Tasks.TaskStatus]::RanToCompletion) { return $addressOf[$done] }
        }
        return $null
    }
    catch { return $null }
    finally { foreach ($client in $clients) { $client.Dispose() } }
}

<#
.SYNOPSIS
Runs the source's forced command for this machine's key and returns its output. The requested command is only a
label (tools/wowsync_read.sh picks the private map or the price feed by it), and the forced command prints ASCII, so
no shell between can re-encode the data. -n closes stdin, which a PowerShell default shell would otherwise wait on.
#>
function Invoke-SourceCommand([string]$Source, [string]$Key, [string]$Label) {
    # Windows ssh.exe started without a console can ignore ConnectTimeout and hang on a host that is switched off,
    # so reachability is checked first and the call itself has a hard limit.
    $hostName = $Source.Substring($Source.IndexOf('@') + 1)
    $address = Find-ReachableAddress (Resolve-SourceAddress $hostName)
    if (-not $address) { throw "$Source does not answer on port 22 (switched off or offline)." }
    $ssh = Find-Tool 'ssh' 'The OpenSSH client (ssh.exe) is not installed.'
    # ssh would try the source's addresses in turn again, so it is sent to the one that answered. HostKeyAlias keeps
    # the host key recorded under the name, as earlier fetches recorded it. ssh expands % tokens in HostName, and a
    # link-local IPv6 address carries its zone as %<index>, which ssh rejects and then hangs on unless it is doubled.
    $arguments = @('-n', '-T', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=5',
        '-o', 'ServerAliveCountMax=2', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'LogLevel=ERROR',
        '-o', ('HostName=' + $address.ToString().Replace('%', '%%')), '-o', "HostKeyAlias=$hostName")
    if ($Key) { $arguments += @('-i', $Key, '-o', 'IdentitiesOnly=yes') }
    $result = Invoke-Native $ssh ($arguments + @($Source, $Label)) -TimeoutSeconds 60
    if ($result.Code -ne 0) {
        $reason = Get-LastLine $result.Error
        if (-not $reason) { $reason = "exit code $($result.Code)" }
        throw "ssh to $Source failed: $($reason.TrimEnd('.'))."
    }
    return $result.Output
}

function Get-SourceList([string]$Sources) {
    return @($Sources -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

<#
.SYNOPSIS
Returns the first output that $Parse accepts, trying each comma-separated source in order; throws every reason when
none does.
.DESCRIPTION
A synced machine on another router's subnet cannot reach the always-on host, but it can reach a main machine that is
on both networks while that machine is switched on, so a later source covers the first one.
#>
function Invoke-FirstSource([string]$Sources, [string]$Key, [string]$Label, [scriptblock]$Parse) {
    $failures = @()
    foreach ($source in (Get-SourceList $Sources)) {
        try { $output = Invoke-SourceCommand $source $Key $Label }
        catch { $failures += $_.Exception.Message; continue }
        try { return , (& $Parse $output) }
        catch { $failures += "${source}: $($_.Exception.Message)" }
    }
    if ($failures.Count -eq 0) { throw 'no source is set.' }
    throw ($failures -join ' ')
}

function Get-PrivateMapFromSource([string]$Source, [string]$Key) {
    return , (Invoke-FirstSource $Source $Key 'private-map' { param($Text) ConvertFrom-PrivateMapOutput $Text })
}

function Get-PriceFeedFromSource([string]$Source, [string]$Key) {
    return Invoke-FirstSource $Source $Key 'price-feed' {
        param($Text)
        if (-not (Get-PriceFeedHeader ($Text -split '\r?\n', 2)[0].Trim())) { throw 'the source did not send a price feed.' }
        $Text
    }
}

# Must match TOC in bgop's wow_ah_price_sync.py, which writes the same addon on the main machine.
$script:PriceFeedToc = "## Interface: 16001`n## Title: AuctionPriceFeed Data`n" +
    "## Notes: Generated auction prices for AuctionPriceFeed. Do not edit or share.`n## Version: 1`n## Author: local`n`nData.lua`n"

function Get-PriceFeedHeader([string]$Line) {
    if ($Line -cnotmatch '^AHFEED 1 (\d{1,12}) (\d{1,9}) ([a-z0-9-]{1,64})$') { return $null }
    return @{ Snapshot = [long]$Matches[1]; House = [int]$Matches[2]; Namespace = $Matches[3] }
}

function Get-InstalledFeedSnapshot([string]$DataPath) {
    if (-not (Test-Path -LiteralPath $DataPath -PathType Leaf)) { return 0 }
    $reader = New-Object IO.StreamReader($DataPath)
    try { $first = $reader.ReadLine() } finally { $reader.Dispose() }
    if (-not $first -or -not $first.StartsWith('-- ')) { return 0 }
    $header = Get-PriceFeedHeader $first.Substring(3)
    if ($header) { return $header.Snapshot }
    return 0
}

function Expand-Gzip([byte[]]$Bytes) {
    $source = New-Object IO.MemoryStream (, $Bytes)
    $gzip = New-Object IO.Compression.GZipStream ($source, [IO.Compression.CompressionMode]::Decompress)
    $target = New-Object IO.MemoryStream
    try { $gzip.CopyTo($target); return , $target.ToArray() }
    finally { $gzip.Dispose(); $source.Dispose(); $target.Dispose() }
}

<#
.SYNOPSIS
Installs a fetched price feed (header line, then base64 of the gzipped Data.lua) as AuctionPriceFeed_Data when its
snapshot is newer than the installed one. Returns a log line; throws on a malformed feed, leaving the addon alone.
#>
function Update-PriceFeed([string]$Root, [string]$Text) {
    $parts = $Text -split '\r?\n', 2
    $headerLine = $parts[0].Trim()
    $header = Get-PriceFeedHeader $headerLine
    if (-not $header -or $parts.Count -lt 2) { throw 'the source did not send a price feed.' }
    $folder = Join-Path $Root 'Interface\AddOns\AuctionPriceFeed_Data'
    $dataPath = Join-Path $folder 'Data.lua'
    if ($header.Snapshot -le (Get-InstalledFeedSnapshot $dataPath)) { return 'Current.' }
    try { $compressed = [Convert]::FromBase64String(($parts[1] -replace '\s', '')) }
    catch { throw 'the price feed is not base64.' }
    if ($compressed.Length -eq 0) { throw 'the price feed has no data.' }
    try { $data = Expand-Gzip $compressed }
    catch { throw 'the price feed is not gzip.' }
    $text = [Text.Encoding]::UTF8.GetString($data)
    if (-not $text.StartsWith('-- ' + $headerLine + "`n")) { throw 'the price feed data does not match its header.' }
    [IO.Directory]::CreateDirectory($folder) | Out-Null
    $toc = Join-Path $folder 'AuctionPriceFeed_Data.toc'
    if (-not (Test-Path -LiteralPath $toc -PathType Leaf) -or [IO.File]::ReadAllText($toc) -cne $script:PriceFeedToc) {
        [IO.File]::WriteAllText($toc, $script:PriceFeedToc, [Text.UTF8Encoding]::new($false))
    }
    $temporary = $dataPath + '.sync-tmp'
    [IO.File]::WriteAllBytes($temporary, $data)
    Move-Item -LiteralPath $temporary -Destination $dataPath -Force
    $when = [DateTimeOffset]::FromUnixTimeSeconds($header.Snapshot).UtcDateTime.ToString('yyyy-MM-dd HH:mm')
    return "Installed house $($header.House) snapshot $when UTC."
}

<#
.SYNOPSIS
Fetches and installs the price feed; never throws, so a missing or unreachable feed cannot fail a sync.
#>
function Invoke-PriceFeedStep([string]$Root, [scriptblock]$Fetch) {
    try {
        $message = Update-PriceFeed $Root ([string](& $Fetch))
        Write-SyncLog ('Price feed: ' + $message)
        return $message
    } catch {
        Write-SyncLog ('Price feed not refreshed: ' + $_.Exception.Message)
        return 'Failed: ' + $_.Exception.Message
    }
}

function Update-PrivateMap([string]$Root, [string]$StateDirectory, [byte[]]$Fetched) {
    $path = Join-Path $Root 'Interface\.env'
    try { $text = [Text.UTF8Encoding]::new($false, $true).GetString($Fetched) }
    catch { throw 'the fetched map is not UTF-8.' }
    $current = if (Test-Path -LiteralPath $path -PathType Leaf) { [IO.File]::ReadAllText($path) } else { '' }
    $decision = Test-PrivateMapUpdate $current $text
    if ($decision.Action -eq 'Reject') { throw $decision.Reason }
    if ($decision.Action -eq 'Keep') { return 'Current.' }
    if ($current) {
        [IO.Directory]::CreateDirectory($StateDirectory) | Out-Null
        Copy-Item -LiteralPath $path -Destination (Join-Path $StateDirectory ('env-{0}.bak' -f (Get-Date -Format 'yyyyMMdd-HHmmss')))
    }
    $temporary = $path + '.sync-tmp'
    [IO.File]::WriteAllBytes($temporary, $Fetched)
    Move-Item -LiteralPath $temporary -Destination $path -Force
    return "Updated: $($decision.Added) new alias(es)."
}

# Prefix that marks the one line of the restore child's output carrying its failure reason.
$script:RestoreErrorPrefix = 'RESTORE-ERROR: '

function Invoke-DefaultRestore([string]$Root, [string]$Uv, [string]$PublicAccount) {
    Initialize-UvPython $Uv
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    # Paths travel as environment variables, so no quoting is needed. The catch keeps the failure reason on one line
    # instead of PowerShell's multi-line error record.
    $accountArgument = if ($PublicAccount) { ' -PublicAccount $env:WOWSYNC_ACCOUNT' } else { '' }
    $command = '$ErrorActionPreference = ''Stop''; try { & $env:WOWSYNC_WATCHER -Mode Restore -UvPath $env:WOWSYNC_UV' + $accountArgument + ' } ' +
        'catch { [Console]::Out.WriteLine($env:WOWSYNC_PREFIX + $_.Exception.Message); exit 1 }'
    $environment = @{
        WOWSYNC_WATCHER = (Join-Path $Root 'Interface\watch_wtf_settings.ps1')
        WOWSYNC_UV      = $Uv
        WOWSYNC_PREFIX  = $script:RestoreErrorPrefix
        WOWSYNC_ACCOUNT = $PublicAccount
    }
    $result = Invoke-Native $powershell @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', $command) $environment
    if ($result.Code -ne 0) {
        $reason = @($result.Output -split '\r?\n' | Where-Object { $_.StartsWith($script:RestoreErrorPrefix) } | Select-Object -Last 1)
        if ($reason.Count -eq 1) { throw $reason[0].Substring($script:RestoreErrorPrefix.Length) }
        throw ('Restore exited with code ' + $result.Code + ': ' + (Get-LastLine ($result.Output + "`n" + $result.Error)))
    }
    return Get-LastLine $result.Output
}

<#
.SYNOPSIS
One sync pass. Collaborators are injectable for tests. Returns a summary object.
#>
function Invoke-WowSync {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$StateDirectory,
        [Parameter(Mandatory = $true)][string]$Git,
        [string]$Uv,
        [string]$ResolutionOverride,
        [string]$Settings,
        [string]$SettingsAccount,
        [scriptblock]$OwnerProbe = { Test-OwnerMachine $Root $EnvSource (Get-StateValue $state 'settingsRole') },
        [scriptblock]$ProcessProbe = { Test-InstallationRunning $Root },
        [scriptblock]$SleepAction = { param($Milliseconds) Start-Sleep -Milliseconds $Milliseconds },
        [scriptblock]$RestoreAction = { param([string]$PublicAccount) Invoke-DefaultRestore $Root $Uv $PublicAccount },
        [scriptblock]$DisplayProbe = { Get-DisplayResolution },
        [int]$FetchAttempts = 3,
        [string]$EnvSource,
        [string]$EnvSourceKey,
        [scriptblock]$PrivateMapFetch = { Get-PrivateMapFromSource $EnvSource $EnvSourceKey },
        [scriptblock]$PriceFeedFetch = { Get-PriceFeedFromSource $EnvSource $EnvSourceKey }
    )
    $state = Read-SyncState $StateDirectory
    $summary = [ordered]@{
        Fetched = $false; Updated = $null; Restored = $false; Resolution = $null; PrivateMap = $null; PriceFeed = $null
        Problems = @()
    }
    $owner = [bool](& $OwnerProbe)
    $role = if ($owner) { 'owner' } else { 'player' }
    $storedRole = Get-StateValue $state 'settingsRole'
    $roleChanges = @{ settingsRole = $role }
    if ($storedRole -and $storedRole -ne $role) {
        $roleChanges.restoredTree = $null
        $roleChanges.selfHostedTree = $null
        Write-SyncLog "Role changed from $storedRole to ${role}: the settings bundle is restored again."
    }
    $state = Update-SyncState $state $roleChanges
    $refreshMap = $owner -and ($EnvSource -or $PSBoundParameters.ContainsKey('PrivateMapFetch'))
    $refreshFeed = $owner -and ($EnvSource -or $PSBoundParameters.ContainsKey('PriceFeedFetch'))
    $mode = ConvertTo-SettingsMode $Settings
    if (-not $mode) { $mode = 'InSync' }
    $target = "refs/remotes/origin/$Branch"

    for ($attempt = 1; $attempt -le $FetchAttempts; $attempt++) {
        $fetch = Invoke-Git $Git $Root @('fetch', '--no-tags', '--prune', 'origin', "+refs/heads/${Branch}:$target") -AllowFailure
        if ($fetch.Code -eq 0) { $summary.Fetched = $true; break }
        if ($attempt -lt $FetchAttempts) { & $SleepAction 30000 }
    }
    if (-not $summary.Fetched) {
        $summary.Problems += 'Fetch failed: ' + (Get-GitReason $fetch) + '. Using the current checkout.'
        Write-SyncLog $summary.Problems[-1]
    }

    Wait-GameClosed $ProcessProbe $SleepAction
    $wtf = Join-Path $Root 'WTF'
    $configPath = Join-Path $wtf 'Config.wtf'
    $hasConfig = Test-Path -LiteralPath $configPath -PathType Leaf

    $haveTarget = (Invoke-Git $Git $Root @('rev-parse', '--verify', '--quiet', $target) -AllowFailure).Code -eq 0
    if ($haveTarget) {
        $change = Update-Checkout $Git $Root $target $StateDirectory
        if ($change) {
            $summary.Updated = $change
            Write-SyncLog ('Interface updated {0} -> {1}.' -f $(if ($change.From) { $change.From.Substring(0, 7) } else { 'none' }), $change.To.Substring(0, 7))
        } else { Write-SyncLog 'Interface already on the latest commit.' }
    }

    Import-Module (Join-Path $Root 'Interface\tools\WowResolution.psm1') -Force
    $selfHostedDone = $mode -eq 'SelfHosted' -and [bool](Get-StateValue $state 'selfHostedTree')
    $fitRetry = $selfHostedDone -and [bool](Get-StateValue $state 'selfHostedFitPending')
    $skipWtf = $mode -eq 'Off' -or $selfHostedDone
    $live = if ($hasConfig -and (-not $skipWtf -or $fitRetry)) { Get-ConfigResolution $configPath } else { $null }

    if ($mode -eq 'Off') { Write-SyncLog 'Settings off: WTF left untouched.' }
    elseif ($fitRetry) { Write-SyncLog 'Settings self-hosted: the settings stay as they are; the resolution fit is retried.' }
    elseif ($selfHostedDone) { Write-SyncLog 'Settings self-hosted: WTF left untouched.' }
    $tree = (Invoke-Git $Git $Root @('rev-parse', '--verify', '--quiet', 'HEAD:Interface/Settings/WTF') -AllowFailure).Output
    $treeKey = if ($mode -eq 'SelfHosted') { 'selfHostedTree' } else { 'restoredTree' }
    $pending = -not $skipWtf -and $tree -and ($mode -eq 'SelfHosted' -or $tree -ne (Get-StateValue $state 'restoredTree'))
    if ($pending) {
        # Only a pending restore needs the map, and a source that is switched off must not block the restore.
        if ($refreshMap) {
            try {
                $summary.PrivateMap = Update-PrivateMap $Root $StateDirectory ([byte[]](& $PrivateMapFetch))
                Write-SyncLog ('Interface\.env from the main machine: ' + $summary.PrivateMap)
            } catch {
                $summary.PrivateMap = 'Failed: ' + $_.Exception.Message
                Write-SyncLog ('Interface\.env not refreshed, using the local copy: ' + $_.Exception.Message)
            }
        }
        $skip = if (-not $hasConfig) { 'WTF\Config.wtf is missing; start the game once and log in.' }
        elseif ($owner -and -not (Test-Path -LiteralPath (Join-Path $Root 'Interface\.env') -PathType Leaf)) {
            'Interface\.env is missing; copy it from the main machine.'
        } elseif (-not $owner -and (-not $SettingsAccount -or -not (Test-Path -LiteralPath (Join-Path $wtf ('Account\' + $SettingsAccount + '\SavedVariables')) -PathType Container))) {
            'log in once and enter the world, or run the wizard again to choose an account.'
        } elseif (-not $Uv) { 'uv is not installed; install it and run Install again.' }
        else { $null }
        if ($skip) {
            $summary.Problems += "Settings restore skipped: $skip"
            Write-SyncLog $summary.Problems[-1]
        } else {
            $restoreArguments = @{}
            if (-not $owner) { $restoreArguments.PublicAccount = $SettingsAccount }
            try {
                try { $message = & $RestoreAction @restoreArguments }
                catch {
                    # Battle.net starts at sign-in, so WoW is often launched while the restore runs. The helper then
                    # rolls back; retrying once the game exits avoids playing a whole session on the old settings.
                    $gameRunning = $false
                    try { $gameRunning = [bool](& $ProcessProbe) } catch { }
                    if (-not $gameRunning) { throw }
                    Write-SyncLog 'Settings restore stopped because WoW started; retrying after it closes.'
                    Wait-GameClosed $ProcessProbe $SleepAction
                    $message = & $RestoreAction @restoreArguments
                }
                $summary.Restored = $true
                $state = Update-SyncState $state @{ $treeKey = $tree }
                if ($mode -eq 'SelfHosted') { $state = Update-SyncState $state @{ selfHostedFitPending = $true } }
                Write-SyncLog "Settings bundle restored. $message"
            } catch {
                $failure = $_.Exception.Message
                $summary.Problems += "Settings restore failed: $failure $(Get-ResolutionHint $failure -Player:(-not $owner))"
                Write-SyncLog $summary.Problems[-1]
            }
        }
    }

    if ($refreshFeed) { $summary.PriceFeed = Invoke-PriceFeedStep $Root $PriceFeedFetch }

    $fit = $fitRetry -or (-not $skipWtf -and ($mode -eq 'InSync' -or $summary.Restored))
    if ($fit -and $hasConfig) {
        try {
            $choice = Resolve-TargetResolution $ResolutionOverride $live (Get-StateValue $state 'appliedResolution') $DisplayProbe
            $changed = Set-WowResolution -WtfPath $wtf -Resolution $choice.Resolution
            $state = Update-SyncState $state @{ appliedResolution = $choice.Resolution }
            $summary.Resolution = $choice.Resolution
            Write-SyncLog ('Resolution {0} ({1}); {2} file(s) changed.' -f $choice.Resolution, $choice.Source, $changed)
            if ($mode -eq 'SelfHosted') { $state = Update-SyncState $state @{ selfHostedFitPending = $false } }
        } catch {
            $summary.Problems += 'Resolution not applied: ' + $_.Exception.Message
            Write-SyncLog $summary.Problems[-1]
        }
    } elseif ($mode -eq 'InSync') {
        $summary.Problems += 'Resolution not applied: WTF\Config.wtf is missing; start the game once.'
        Write-SyncLog $summary.Problems[-1]
    }

    try { Remove-OldSyncBackups $Git $Root $StateDirectory }
    catch { Write-SyncLog ('Old backups not pruned: ' + $_.Exception.Message) }
    $head = (Invoke-Git $Git $Root @('rev-parse', '--verify', '--quiet', 'HEAD') -AllowFailure).Output
    Save-SyncState $StateDirectory (Update-SyncState $state @{ lastCommit = $head; lastRun = (Get-Date).ToString('o') })
    return [pscustomobject]$summary
}

<#
.SYNOPSIS
Deletes all but the newest $Keep items in $Parent whose names match $Filter; returns the deleted names.
.DESCRIPTION
Every backup name starts with its timestamp after a fixed prefix, so name order is age order. Links are skipped
so a pruned name can never reach outside $Parent.
#>
function Remove-OldBackups([string]$Parent, [string]$Filter, [int]$Keep = $KeptBackups) {
    if (-not (Test-Path -LiteralPath $Parent -PathType Container)) { return @() }
    $removed = @()
    $old = @(Get-ChildItem -LiteralPath $Parent -Filter $Filter -Force |
        Where-Object { ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0 } |
        Sort-Object Name -Descending | Select-Object -Skip $Keep)
    foreach ($item in $old) {
        try {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -Confirm:$false -ErrorAction Stop
            $removed += $item.Name
        } catch { Write-SyncLog "Could not delete the old backup $($item.FullName): $($_.Exception.Message)" }
    }
    return $removed
}

function Remove-OldSyncBackups([string]$Git, [string]$Root, [string]$StateDirectory) {
    $removed = @()
    $removed += Remove-OldBackups (Get-AddonBackupRoot $Root) 'bootstrap-*'
    $removed += Remove-OldBackups (Get-AddonBackupRoot $Root) 'removed-addons-*'
    $removed += Remove-OldBackups (Get-AddonBackupRoot $Root) 'replaced-addons-*'
    $removed += Remove-OldBackups $StateDirectory 'local-changes-*.patch'
    $removed += Remove-OldBackups $StateDirectory 'env-*.bak'
    $branches = @((Invoke-Git $Git $Root @('for-each-ref', '--sort=-refname', '--format=%(refname:short)', 'refs/heads/sync-backup-*') -AllowFailure).Output -split '\r?\n' | Where-Object { $_ })
    foreach ($branch in @($branches | Select-Object -Skip $KeptBackups)) {
        if ((Invoke-Git $Git $Root @('branch', '-D', $branch) -AllowFailure).Code -eq 0) { $removed += $branch }
    }
    if ($removed.Count -gt 0) { Write-SyncLog ("Deleted old backups beyond the newest {0} of each kind: {1}" -f $KeptBackups, ($removed -join ', ')) }
}

function Grant-SafeDirectory([string]$Git, [string]$Root) {
    $probe = Invoke-Git $Git $Root @('rev-parse', '--git-dir') -AllowFailure
    if ($probe.Code -eq 0 -or $probe.Error -notmatch 'dubious ownership') { return }
    $path = $Root.Replace('\', '/')
    Invoke-Native $Git @('config', '--global', '--add', 'safe.directory', $path) | Out-Null
    Write-SyncLog "Marked $path as a safe git directory (the folder is owned by another account)."
}

<#
.SYNOPSIS
Renames a file or folder within one volume, or throws with nothing moved.
.DESCRIPTION
Move-Item is avoided because, when a folder below the source is in use, it falls back to copy-then-delete and
leaves the content split between both places.
#>
function Move-PathAtomic([string]$Source, [string]$Destination) {
    if (Test-Path -LiteralPath $Source -PathType Container) { [IO.Directory]::Move($Source, $Destination) }
    else { [IO.File]::Move($Source, $Destination) }
}

<#
.SYNOPSIS
Moves each add-on folder of $PreviousAddOns that the checkout does not ship into $AddOnsDirectory; returns the names.
.DESCRIPTION
All or nothing: when a move fails, the folders already moved go back to $PreviousAddOns before the error is rethrown.
The names that could not go back are added to $Stranded for the caller to report.
#>
function Restore-KeptAddOns([string]$PreviousAddOns, [string]$AddOnsDirectory, [Collections.Generic.List[string]]$Stranded) {
    [IO.Directory]::CreateDirectory($AddOnsDirectory) | Out-Null
    $moved = New-Object Collections.Generic.List[string]
    foreach ($folder in @(Get-ChildItem -LiteralPath $PreviousAddOns -Directory -Force)) {
        $destination = Join-Path $AddOnsDirectory $folder.Name
        if (Test-Path -LiteralPath $destination) { continue }
        try { Move-PathAtomic $folder.FullName $destination }
        catch {
            $stuck = Undo-FolderMoves $moved $AddOnsDirectory $PreviousAddOns
            if ($null -ne $Stranded) { foreach ($name in $stuck) { $Stranded.Add($name) } }
            throw
        }
        $moved.Add($folder.Name)
    }
    return $moved.ToArray()
}

<#
.SYNOPSIS
Moves each named folder from $From back to $To, last first, trying every one; returns the names that could not go back.
#>
function Undo-FolderMoves([System.Collections.Generic.List[string]]$Names, [string]$From, [string]$To) {
    $stuck = New-Object Collections.Generic.List[string]
    for ($i = $Names.Count - 1; $i -ge 0; $i--) {
        try { Move-PathAtomic (Join-Path $From $Names[$i]) (Join-Path $To $Names[$i]) }
        catch { $stuck.Add($Names[$i]) }
    }
    return , $stuck
}

function Get-UntrackedAddOnNames([string]$Git, [string]$Root) {
    $listing = Invoke-Native $Git @('-C', $Root, '-c', 'core.quotePath=false', 'ls-files', '--others', '--exclude-standard', '--directory', '--no-empty-directory', '--', 'Interface/AddOns') `
        -OutputEncoding ([Text.UTF8Encoding]::new($false))
    if ($listing.Code -ne 0) { throw ('git ls-files failed: ' + (Get-GitReason $listing)) }
    return @($listing.Output -split '\r?\n' | Where-Object { $_ -match '^Interface/AddOns/[^/]+/$' } |
        ForEach-Object { $_.Substring('Interface/AddOns/'.Length).TrimEnd('/') })
}

function Get-TrackedAddOnNames([string]$Git, [string]$Root, [string]$Commit) {
    $listing = Invoke-Native $Git @('-C', $Root, '-c', 'core.quotePath=false', 'ls-tree', '--name-only', $Commit, 'Interface/AddOns/') `
        -OutputEncoding ([Text.UTF8Encoding]::new($false))
    if ($listing.Code -ne 0) { throw ('git ls-tree failed: ' + (Get-GitReason $listing)) }
    return @($listing.Output -split '\r?\n' | Where-Object { $_ -match '^Interface/AddOns/[^/]+$' } |
        ForEach-Object { $_.Substring('Interface/AddOns/'.Length) })
}

<#
.SYNOPSIS
Moves the named folders of Interface\AddOns into a new <Prefix><timestamp> in the backup folder; returns it.
Replace uses removed-addons- and the collision backups of Update-Checkout use replaced-addons-, so pruning one kind never deletes the other.
.DESCRIPTION
All or nothing: when a move fails, the folders already moved go back to Interface\AddOns (last first), the empty
backup folder is removed, and the error names the folder that failed and says nothing was moved.
#>
function Move-AddOnFolders([string]$Root, [string[]]$Names, [string]$Prefix) {
    $backup = Join-Path (Get-AddonBackupRoot $Root) ($Prefix + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    [IO.Directory]::CreateDirectory($backup) | Out-Null
    $done = New-Object Collections.Generic.List[string]
    foreach ($name in $Names) {
        try { Move-PathAtomic (Join-Path $Root "Interface\AddOns\$name") (Join-Path $backup $name) }
        catch {
            $reason = $_.Exception.Message
            $stuck = Undo-FolderMoves $done $backup (Join-Path $Root 'Interface\AddOns')
            if ($stuck.Count -gt 0) {
                throw "Could not move add-on folder $name out of Interface\AddOns ($reason). These folders could not be put back and are in ${backup}: $($stuck -join ', '). Move them back by hand."
            }
            if (@(Get-ChildItem -LiteralPath $backup -Force).Count -eq 0) { Remove-Item -LiteralPath $backup -Force }
            throw "Could not move add-on folder $name out of Interface\AddOns; nothing was moved. $reason"
        }
        $done.Add($name)
    }
    return $backup
}

<#
.SYNOPSIS
Moves add-on folders that are untracked and not Git-ignored out of Interface\AddOns into removed-addons-<timestamp> in
the backup folder; returns that folder, or $null when there were none.
.DESCRIPTION
Ignored folders (the generated AuctionPriceFeed_Data) and untracked files inside tracked add-ons stay. All or
nothing: see Move-AddOnFolders.
#>
function Remove-UntrackedAddOns([string]$Git, [string]$Root) {
    $names = @(Get-UntrackedAddOnNames $Git $Root)
    if ($names.Count -eq 0) { return $null }
    $backup = Move-AddOnFolders $Root $names 'removed-addons-'
    Write-SyncLog "Moved $($names.Count) add-on folder(s) the repository does not ship to $backup."
    return $backup
}

<#
.SYNOPSIS
Turns an existing game root into a checkout of the repository. The old Interface contents and any tracked font
the checkout would overwrite are moved or copied to bootstrap-<timestamp> in the backup folder; a failure puts them back.
.DESCRIPTION
The Interface folder itself stays in place: Windows refuses to move a folder that is any process's current
directory, which it is whenever Install is started from inside Interface.
#>
function Initialize-Checkout([string]$Git, [string]$Root, [string]$Repo, [scriptblock]$ProcessProbe,
    [string]$GitDirectory = (Get-GitDirectory $Root), [string]$AddOns) {
    if (& $ProcessProbe) { throw 'Close WoW before installing. Nothing was changed.' }
    # Only a failed earlier Install leaves data here, and reinitialising it would keep its stale remote.
    if (Test-Path -LiteralPath $GitDirectory) { Remove-Item -LiteralPath $GitDirectory -Recurse -Force -Confirm:$false }
    $backup = Join-Path (Get-AddonBackupRoot $Root) ('bootstrap-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $interface = Join-Path $Root 'Interface'
    $previous = Join-Path $backup 'Interface'
    $movedItems = New-Object Collections.Generic.List[string]
    $checkoutStarted = $false
    $savedFonts = @()
    $strandedKept = New-Object Collections.Generic.List[string]
    try {
        [IO.Directory]::CreateDirectory((Split-Path $GitDirectory -Parent)) | Out-Null
        Invoke-Git $Git $Root @('init', '--quiet', '--separate-git-dir', $GitDirectory) | Out-Null
        Grant-SafeDirectory $Git $Root
        Invoke-Git $Git $Root @('remote', 'add', 'origin', $Repo) | Out-Null
        Invoke-Git $Git $Root @('fetch', '--no-tags', 'origin', "+refs/heads/${Branch}:refs/remotes/origin/$Branch") | Out-Null
        [IO.Directory]::CreateDirectory($backup) | Out-Null
        $fonts = (Invoke-Git $Git $Root @('ls-tree', '-r', '--name-only', "origin/$Branch", '--', 'Fonts')).Output
        foreach ($font in @($fonts -split '\r?\n' | Where-Object { $_ })) {
            $existing = Join-Path $Root $font
            if (Test-Path -LiteralPath $existing -PathType Leaf) {
                $saved = Join-Path $backup $font
                [IO.Directory]::CreateDirectory((Split-Path $saved -Parent)) | Out-Null
                Copy-Item -LiteralPath $existing -Destination $saved
                $savedFonts += $font
            }
        }
        [IO.Directory]::CreateDirectory($previous) | Out-Null
        if (Test-Path -LiteralPath $interface) {
            foreach ($item in @(Get-ChildItem -LiteralPath $interface -Force)) {
                Move-PathAtomic $item.FullName (Join-Path $previous $item.Name)
                $movedItems.Add($item.Name)
            }
        }
        $checkoutStarted = $true
        Invoke-Git $Git $Root @('checkout', '--force', '-B', $Branch, "origin/$Branch") | Out-Null
        foreach ($privateFile in $PrivateInterfaceFiles) {
            $kept = Join-Path $previous $privateFile
            if (Test-Path -LiteralPath $kept -PathType Leaf) {
                $target = Join-Path $interface $privateFile
                [IO.Directory]::CreateDirectory((Split-Path $target -Parent)) | Out-Null
                Copy-Item -LiteralPath $kept -Destination $target
                Write-SyncLog "Carried the private Interface\$privateFile over from the previous Interface folder."
            }
        }
        if ($AddOns -eq 'Keep' -and (Test-Path -LiteralPath (Join-Path $previous 'AddOns') -PathType Container)) {
            $keptNames = @(Restore-KeptAddOns (Join-Path $previous 'AddOns') (Join-Path $interface 'AddOns') $strandedKept)
            Write-SyncLog ('Kept {0} add-on folder(s) the repository does not ship.' -f $keptNames.Count)
        }
        Write-SyncLog "Checkout created. Previous Interface and fonts: $backup"
    } catch {
        $cause = $_.Exception
        while ($cause.InnerException) { $cause = $cause.InnerException }
        $failure = $cause.Message
        if ($cause -is [IO.IOException] -or $cause -is [UnauthorizedAccessException] -or $failure -match 'in use|being used') {
            $failure += ' Close File Explorer windows, editors and other programs using files inside Interface, then retry.'
        }
        $leftovers = Join-Path $backup 'failed-Interface'
        $stranded = New-Object Collections.Generic.List[object]
        if ($checkoutStarted -and (Test-Path -LiteralPath $interface)) {
            try {
                [IO.Directory]::CreateDirectory($leftovers) | Out-Null
                $generated = @(Get-ChildItem -LiteralPath $interface -Force)
            } catch { $generated = @() }
            foreach ($item in $generated) {
                try { Move-PathAtomic $item.FullName (Join-Path $leftovers $item.Name) } catch { }
            }
        }
        foreach ($name in $movedItems) {
            try { Move-PathAtomic (Join-Path $previous $name) (Join-Path $interface $name) }
            catch { $stranded.Add([pscustomobject]@{ Name = $name; Location = $previous }) }
        }
        foreach ($name in $strandedKept) {
            $location = if (Test-Path -LiteralPath (Join-Path $leftovers "AddOns\$name")) { Join-Path $leftovers 'AddOns' } else { Join-Path $interface 'AddOns' }
            $stranded.Add([pscustomobject]@{ Name = $name; Location = $location })
        }
        foreach ($font in $savedFonts) {
            try { Copy-Item -LiteralPath (Join-Path $backup $font) -Destination (Join-Path $Root $font) -Force }
            catch { $stranded.Add([pscustomobject]@{ Name = $font; Location = (Split-Path (Join-Path $backup $font) -Parent) }) }
        }
        foreach ($gitData in @((Join-Path $Root '.git'), $GitDirectory)) {
            try { if (Test-Path -LiteralPath $gitData) { Remove-Item -LiteralPath $gitData -Recurse -Force -Confirm:$false } }
            catch { $stranded.Add([pscustomobject]@{ Name = (Split-Path $gitData -Leaf); Location = (Split-Path $gitData -Parent) }) }
        }
        if ($stranded.Count -eq 0) { throw "Install failed and was rolled back: $failure" }
        $where = (@($stranded | Group-Object Location | ForEach-Object { '{0}: {1}' -f $_.Name, (($_.Group | ForEach-Object Name) -join ', ') })) -join ' and in '
        throw "Install failed and could not be fully rolled back: $($failure.TrimEnd('.', ' ')). These items are still in $where. Move them back into $interface by hand."
    }
}

<#
.SYNOPSIS
Moves a .git folder out of the game root to $Destination and leaves a pointer file in its place; returns whether it
moved anything. On failure everything stays as it was and the error says so.
.DESCRIPTION
For checkouts made before Install kept Git data outside the install (see Get-GitDirectory). The data is copied rather
than renamed because the state directory is usually on another volume, and the original is deleted only after the
pointer resolves HEAD to the same commit.
#>
function Move-GitDataOutOfInstall([string]$Git, [string]$Root, [string]$Destination) {
    $dotGit = Join-Path $Root '.git'
    if (-not (Test-Path -LiteralPath $dotGit -PathType Container)) { return $false }
    if (Test-Path -LiteralPath $Destination) {
        throw "Git data is still inside the game folder: $Destination already exists. Move or delete it, then sync again."
    }
    $head = (Invoke-Git $Git $Root @('rev-parse', '--verify', '--quiet', 'HEAD') -AllowFailure).Output
    $staging = $Destination + '.partial'
    $parked = Join-Path $Root ('.git-moved-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    try {
        if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force -Confirm:$false }
        [IO.Directory]::CreateDirectory((Split-Path $Destination -Parent)) | Out-Null
        Copy-Item -LiteralPath $dotGit -Destination $staging -Recurse -Force
        [IO.Directory]::Move($staging, $Destination)
        [IO.Directory]::Move($dotGit, $parked)
        [IO.File]::WriteAllText($dotGit, 'gitdir: ' + $Destination.Replace('\', '/') + "`n", [Text.UTF8Encoding]::new($false))
        $moved = (Invoke-Git $Git $Root @('rev-parse', '--verify', '--quiet', 'HEAD') -AllowFailure).Output
        if ($moved -ne $head) { throw "the moved copy resolves HEAD to '$moved' instead of '$head'." }
    } catch {
        $failure = $_.Exception.Message
        if (Test-Path -LiteralPath $parked) {
            if (Test-Path -LiteralPath $dotGit -PathType Leaf) { Remove-Item -LiteralPath $dotGit -Force }
            [IO.Directory]::Move($parked, $dotGit)
        }
        foreach ($copy in @($Destination, $staging)) {
            if (Test-Path -LiteralPath $copy) { Remove-Item -LiteralPath $copy -Recurse -Force -Confirm:$false }
        }
        throw "Git data is still inside the game folder; moving it to $Destination failed: $failure"
    }
    # -Force also deletes the read-only object files that Battle.net trips over.
    try { Remove-Item -LiteralPath $parked -Recurse -Force -Confirm:$false }
    catch { throw "Git data moved to $Destination, but the old copy $parked could not be deleted; delete it by hand: $($_.Exception.Message)" }
    return $true
}

function Move-GitDataWithLog([string]$Git, [string]$Root) {
    try {
        $destination = Get-GitDirectory $Root
        if (Move-GitDataOutOfInstall $Git $Root $destination) {
            Write-SyncLog "Moved the Git data out of the game folder to $destination, so Battle.net no longer repairs the game for it."
        }
    } catch { Write-SyncLog $_.Exception.Message }
}

function Get-TaskName([string]$Root) { return 'WoWSync-' + (Get-InstallationId $Root) }

function Register-SyncTask([string]$Root) {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $shell = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $launcher = Join-Path $Root 'Interface\sync_from_github.vbs'
    $action = New-ScheduledTaskAction -Execute $shell -Argument ('//B //NoLogo "{0}"' -f $launcher) -WorkingDirectory (Join-Path $Root 'Interface')
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    # Let the network come up after sign-in; fetch retries cover the rest.
    $trigger.Delay = 'PT30S'
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    # No time limit: a sync started while WoW is open waits for it to close.
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName (Get-TaskName $Root) -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'Update WoW Forever addons from GitHub main and fit settings to this display.' -Force | Out-Null
}

function Set-SyncTask([string]$Root, [string]$AutoUpdate,
    [scriptblock]$Register = { Register-SyncTask $Root },
    [scriptblock]$Unregister = { Unregister-ScheduledTask -TaskName (Get-TaskName $Root) -Confirm:$false -ErrorAction SilentlyContinue }) {
    if ($AutoUpdate -eq 'Off') { & $Unregister; return 'removed' }
    & $Register
    return 'registered'
}

function Assert-Writable([string]$Root) {
    $probe = Join-Path $Root ('.sync-write-test-' + [guid]::NewGuid().ToString('N'))
    try { [IO.File]::WriteAllText($probe, ''); Remove-Item -LiteralPath $probe -Force }
    catch { throw "Your account cannot write to $Root. Grant it Modify permission on that folder, then retry." }
}

function Find-Tool([string]$Name, [string]$Hint) {
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    if ($Hint) { throw $Hint }
    return $null
}

<#
.SYNOPSIS
Refuses an existing checkout with uncommitted or unpushed work: Sync force-resets to origin, so it belongs only on
machines that consume the repository, never on the one where addons are updated and committed.
#>
function Assert-ConsumerCheckout([string]$Git, [string]$Root) {
    $exportTask = 'WoWSettings-' + (Get-InstallationId $Root)
    if (Get-ScheduledTask -TaskName $exportTask -ErrorAction SilentlyContinue) {
        throw "The settings export watcher ($exportTask) is installed here, so this is the authoring machine. Sync would overwrite its exports; install it only on machines that just consume the repository."
    }
    Invoke-Git $Git $Root @('fetch', '--no-tags', 'origin', "+refs/heads/${Branch}:refs/remotes/origin/$Branch") | Out-Null
    $dirty = (Invoke-Git $Git $Root @('status', '--porcelain', '--untracked-files=no')).Output
    $ahead = (Invoke-Git $Git $Root @('rev-list', '--count', "refs/remotes/origin/$Branch..HEAD")).Output
    if ($dirty -or [int]$ahead -gt 0) {
        throw 'This checkout has uncommitted or unpushed changes, so it looks like the authoring machine. Sync would reset it to origin; install it only on machines that just consume the repository.'
    }
}

function Install-Sync([string]$Root, [scriptblock]$Reinvoke = { param($Arguments) & (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') @Arguments | Out-Host; $LASTEXITCODE }) {
    Assert-Writable $Root
    $git = Find-Tool 'git' 'Git is required: winget install --id Git.Git -e'
    $probe = { Test-InstallationRunning $Root }
    $script:LogPath = $null
    $pointer = Get-GitPointerTarget $Root
    if ($pointer -and -not (Test-Path -LiteralPath $pointer -PathType Container)) {
        throw "The game folder's .git file points to $pointer, which does not exist. Restore that folder, or delete the .git file so Install creates a new checkout."
    }
    $mutex = $null
    $owned = $false
    try {
        if (-not (Test-Path -LiteralPath (Join-Path $Root '.git'))) { Initialize-Checkout $git $Root $Repository $probe (Get-GitDirectory $Root) $AddOns }
        else {
            $mutex = New-Object Threading.Mutex($false, ('Local\WoWSync-' + (Get-InstallationId $Root)))
            try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
            if (-not $owned) { throw 'A sign-in sync is running for this game folder; wait for it to finish, then run the wizard again.' }
            Grant-SafeDirectory $git $Root
            Assert-ConsumerCheckout $git $Root
            if (& $probe) { throw 'Close WoW before installing. Nothing was changed.' }
            $destination = Get-GitDirectory $Root
            if (Move-GitDataOutOfInstall $git $Root $destination) { Write-Host "Moved the Git data out of the game folder to $destination." }
            Update-Checkout $git $Root "refs/remotes/origin/$Branch" (Get-StateDirectory $Root) | Out-Null
        }

        $inRepo = Join-Path $Root 'Interface\sync_from_github.ps1'
        $isCheckedOutCopy = [IO.Path]::GetFullPath($PSCommandPath) -ieq $inRepo
        if ($isCheckedOutCopy -and $AddOns -eq 'Replace' -and $owned) {
            $removedAddOns = Remove-UntrackedAddOns $git $Root
            if ($removedAddOns) { Write-Host "Moved the add-ons the repository does not ship to $removedAddOns." }
        }
        if (-not $isCheckedOutCopy) {
            if ($owned) { $mutex.ReleaseMutex(); $owned = $false }
            # A standalone download only bootstraps; the checked-out copy finishes the install.
            $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $inRepo, '-Mode', 'Install', '-GameRoot', $Root, '-Branch', $Branch)
            if ($Resolution) { $arguments += @('-Resolution', $Resolution) }
            if ($EnvSource) { $arguments += @('-EnvSource', $EnvSource) }
            if ($EnvSourceKey) { $arguments += @('-EnvSourceKey', $EnvSourceKey) }
            if ($AddOns) { $arguments += @('-AddOns', $AddOns) }
            if ($Settings) { $arguments += @('-Settings', $Settings) }
            if ($SettingsAccount) { $arguments += @('-SettingsAccount', $SettingsAccount) }
            if ($AutoUpdate) { $arguments += @('-AutoUpdate', $AutoUpdate) }
            $exitCode = @(& $Reinvoke $arguments)[-1]
            if ($exitCode -ne 0) { throw 'The checked-out sync script failed to finish the install.' }
            return
        }
        Complete-Install $Root $git
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        if ($mutex) { $mutex.Dispose() }
    }
}

function Complete-Install([string]$Root, [string]$git) {
    if ($SettingsAccount -and ($SettingsAccount -ne $SettingsAccount.Trim() -or $SettingsAccount -eq '.' -or $SettingsAccount -eq '..' -or $SettingsAccount -match '[\\/:]')) {
        throw '-SettingsAccount must be the name of one folder under WTF\Account.'
    }
    $stateDirectory = Get-StateDirectory $Root
    [IO.Directory]::CreateDirectory($stateDirectory) | Out-Null
    $script:LogPath = Join-Path $stateDirectory 'sync.log'
    $state = Read-SyncState $stateDirectory
    $requested = ConvertTo-SettingsMode $Settings
    $previous = ConvertTo-SettingsMode (Get-StateValue $state 'settings')
    $settingsChoice = if ($requested) { $requested } elseif ($previous) { $previous } else { 'InSync' }
    $account = if ($SettingsAccount) { $SettingsAccount } else { Get-StateValue $state 'settingsAccount' }
    $uv = $null
    if ($settingsChoice -ne 'Off') {
        $uv = Find-Tool 'uv' $null
        if (-not $uv) { Write-Warning 'uv was not found; settings restore stays off until you install it (winget install --id astral-sh.uv -e) and run Install again.' }
        else {
            try { Initialize-UvPython $uv } catch { Write-Warning $_.Exception.Message }
        }
    }
    $override = if ($Resolution) { $Resolution } else { Get-StateValue $state 'resolution' }
    $requestedKey = $EnvSourceKey
    $source = if ($EnvSource -eq 'off') { $null } elseif ($EnvSource) { $EnvSource } else { Get-StateValue $state 'envSource' }
    $storedOwnerRole = if ($EnvSource -eq 'off') { $null } else { Get-StateValue $state 'settingsRole' }
    $ownerMachine = [bool](Test-OwnerMachine $Root $source $storedOwnerRole)
    if (-not $ownerMachine) {
        if ($EnvSource -and $EnvSource -ne 'off') { Write-Warning '-EnvSource is for the owner''s machines; ignored.' }
        $source = $null
        $requestedKey = $null
    }
    $sourceKey = if (-not $source) { $null }
    elseif ($requestedKey) { (Resolve-Path -LiteralPath $requestedKey).Path }
    else { Get-StateValue $state 'envSourceKey' }
    $changes = @{
        git = $git; uv = $uv; resolution = $override; envSource = $source; envSourceKey = $sourceKey
        settings = $settingsChoice; settingsAccount = $account
    }
    $role = if ($ownerMachine) { 'owner' } else { 'player' }
    $previousRole = Get-StateValue $state 'settingsRole'
    $restoreTarget = ([string](Get-StateValue $state 'settingsAccount') -ne [string]$account) -or ($previousRole -and $previousRole -ne $role)
    $changes.settingsRole = $role
    if (($settingsChoice -ne 'Off' -and $previous -eq 'Off') -or $restoreTarget) { $changes.restoredTree = $null }
    if ($requested -eq 'SelfHosted' -or $restoreTarget) { $changes.selfHostedTree = $null }
    Save-SyncState $stateDirectory (Update-SyncState $state $changes)
    if ((Set-SyncTask $Root $AutoUpdate) -eq 'registered') { Write-SyncLog "Sign-in task $(Get-TaskName $Root) registered." }
    else { Write-SyncLog "Auto-update off: sign-in task $(Get-TaskName $Root) not installed." }
    $syncArguments = @{
        Root = $Root; StateDirectory = $stateDirectory; Git = $git; Uv = $uv; ResolutionOverride = $override; Settings = $settingsChoice
        EnvSource = $source; EnvSourceKey = $sourceKey
    }
    if ($account) { $syncArguments.SettingsAccount = $account }
    $summary = Invoke-WowSync @syncArguments
    if ($summary.Problems.Count -gt 0) { Write-Warning ('Needs attention: ' + ($summary.Problems -join ' | ')) }
}

function Invoke-ScheduledSync([string]$Root) {
    $stateDirectory = Get-StateDirectory $Root
    [IO.Directory]::CreateDirectory($stateDirectory) | Out-Null
    $script:LogPath = Join-Path $stateDirectory 'sync.log'
    $mutex = New-Object Threading.Mutex($false, ('Local\WoWSync-' + (Get-InstallationId $Root)))
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { Write-SyncLog 'Another sync is already running.'; return }
        $state = Read-SyncState $stateDirectory
        $git = Get-StateValue $state 'git'
        if (-not $git) { Write-SyncLog 'Sync is not installed for this game root; run -Mode Install first.'; return }
        if (-not (Test-Path -LiteralPath $git)) { $git = Find-Tool 'git' 'Git is not installed.' }
        $uv = Get-StateValue $state 'uv'
        if ($uv -and -not (Test-Path -LiteralPath $uv)) { $uv = Find-Tool 'uv' $null }
        Move-GitDataWithLog $git $Root
        $syncArguments = @{
            Root = $Root; StateDirectory = $stateDirectory; Git = $git; Uv = $uv; ResolutionOverride = (Get-StateValue $state 'resolution'); Settings = (Get-StateValue $state 'settings')
            EnvSource = (Get-StateValue $state 'envSource'); EnvSourceKey = (Get-StateValue $state 'envSourceKey')
        }
        $account = Get-StateValue $state 'settingsAccount'
        if ($account) { $syncArguments.SettingsAccount = $account }
        Invoke-WowSync @syncArguments | Out-Null
    } catch {
        Write-SyncLog ('Sync failed: ' + $_.Exception.Message)
        throw
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

function Invoke-FeedOnlySync([string]$Root) {
    $stateDirectory = Get-StateDirectory $Root
    [IO.Directory]::CreateDirectory($stateDirectory) | Out-Null
    $script:LogPath = Join-Path $stateDirectory 'sync.log'
    $state = Read-SyncState $stateDirectory
    $source = Get-StateValue $state 'envSource'
    if (-not $source) { return 'No source is set; run Install with -EnvSource user@host first.' }
    if (-not (Test-OwnerMachine $Root $source (Get-StateValue $state 'settingsRole'))) { return 'Price feed skipped: this machine is not an owner machine.' }
    $key = Get-StateValue $state 'envSourceKey'
    return 'Price feed: ' + (Invoke-PriceFeedStep $Root { Get-PriceFeedFromSource $source $key })
}

if ($MyInvocation.InvocationName -eq '.') { return }

$root = Resolve-GameRoot $GameRoot
switch ($Mode) {
    'Install' { Install-Sync $root }
    'Sync' { Invoke-ScheduledSync $root }
    'FeedOnly' { Write-Output (Invoke-FeedOnlySync $root) }
    'Uninstall' {
        Unregister-ScheduledTask -TaskName (Get-TaskName $root) -Confirm:$false -ErrorAction SilentlyContinue
        Write-Output 'Sign-in sync task removed. The checkout, settings and private state are unchanged.'
    }
    'Status' {
        $stateDirectory = Get-StateDirectory $root
        $task = Get-ScheduledTask -TaskName (Get-TaskName $root) -ErrorAction SilentlyContinue
        Write-Output ('Task: ' + $(if ($task) { "$($task.TaskName) ($($task.State))" } else { 'not installed' }))
        Write-Output "State: $stateDirectory"
        $gitData = if (Test-Path -LiteralPath (Join-Path $root '.git') -PathType Container) {
            'inside the game folder (Battle.net will keep repairing the game; run Sync or Install to move it out)'
        } else { Get-GitPointerTarget $root }
        Write-Output "Git data: $gitData"
        Write-Output ('Backups: ' + (Get-AddonBackupRoot $root))
        (Read-SyncState $stateDirectory).GetEnumerator() | Sort-Object Name | ForEach-Object { Write-Output ('  {0} = {1}' -f $_.Name, $_.Value) }
        $log = Join-Path $stateDirectory 'sync.log'
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 20 }
    }
}
