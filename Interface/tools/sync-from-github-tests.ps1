$ErrorActionPreference = 'Stop'
$git = (Get-Command git -CommandType Application | Select-Object -First 1).Source
$interfaceRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $interfaceRoot 'sync_from_github.ps1')
Import-Module (Join-Path $PSScriptRoot 'WowResolution.psm1') -Force

function Assert([bool]$Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Invoke-TestGit([string]$Root, [string[]]$Arguments) {
    $result = Invoke-Native $git (@('-C', $Root, '-c', 'user.name=test', '-c', 'user.email=test@example.invalid') + $Arguments)
    if ($result.Code -ne 0) { throw "git $($Arguments -join ' ') failed: $($result.Error)" }
}
function Write-File([string]$Path, [string]$Text) {
    [IO.Directory]::CreateDirectory((Split-Path $Path -Parent)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Read-File([string]$Path) { return [IO.File]::ReadAllText($Path) }
function Start-DirectoryLock([string]$Path) {
    # A process whose current directory is $Path stops Windows from moving that folder or its parents.
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    return Start-Process -FilePath $powershell -ArgumentList '-NoProfile', '-Command', 'Start-Sleep -Seconds 120' -WorkingDirectory $Path -WindowStyle Hidden -PassThru
}
function Stop-DirectoryLock($Process) {
    Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
    $Process.WaitForExit()
}
function Commit-Upstream([string]$Message) {
    Invoke-TestGit $upstream @('add', '-A')
    Invoke-TestGit $upstream @('commit', '-q', '-m', $Message)
}

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('wow sync tests ' + [guid]::NewGuid().ToString('N'))
$upstream = Join-Path $testRoot 'upstream repo'
$global:syncGame = Join-Path $testRoot 'WoW\game root'
$state = Join-Path $testRoot 'private state'
$gitData = Join-Path $testRoot 'git data'
$brokenGitData = Join-Path $gitData 'broken'
$checks = 0
try {
    foreach ($case in @(
        @(3840, 2160, '3840x2160'), @(3440, 1440, '2560x1440'), @(2560, 1600, '2560x1440'),
        @(1920, 1200, '1920x1080'), @(1366, 768, '1920x1080'), @(5120, 2880, '3840x2160'))) {
        Assert ((ConvertTo-SupportedResolution $case[0] $case[1]) -eq $case[2]) "Snap of $($case[0])x$($case[1]) wrong"
    }
    Assert ((Get-EuiPanelScale '1920x1080') -eq 0.9) 'EUI 1080p scale'
    Assert ((Get-EuiPanelScale '2560x1440') -eq 1.0) 'EUI 1440p scale'
    Assert ((Get-EuiPanelScale '3840x2160') -eq 1.5) 'EUI 4K scale'
    Assert ((Get-DisplayResolution) -match '^\d+x\d+$') 'Display probe format'
    $probeConfig = Join-Path $testRoot 'probe\Config.wtf'
    Write-File $probeConfig "SET gxWindowedResolution `"auto`"`r`nSET gxFullscreenResolution `"2560x1080`"`r`n"
    Assert ((Get-ConfigResolution $probeConfig) -eq '2560x1080') 'Fullscreen fallback when windowed is auto'
    Assert ($null -eq (Get-ConfigResolution (Join-Path $testRoot 'absent.wtf'))) 'Missing Config.wtf'
    $checks += 11

    [IO.Directory]::CreateDirectory($upstream) | Out-Null
    Invoke-TestGit $upstream @('init', '-q', '-b', 'main')
    Copy-Item -LiteralPath (Join-Path (Split-Path $interfaceRoot -Parent) '.gitignore') -Destination (Join-Path $upstream '.gitignore')
    foreach ($relative in @('sync_from_github.ps1', 'tools\WowResolution.psm1')) {
        Write-File (Join-Path $upstream "Interface\$relative") (Read-File (Join-Path $interfaceRoot $relative))
    }
    Write-File (Join-Path $upstream 'Interface\AddOns\A\a.lua') 'a = 1'
    Write-File (Join-Path $upstream 'Interface\AddOns\Gone\g.lua') 'g = 1'
    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":1}'
    Write-File (Join-Path $upstream 'Fonts\YUIText.ttf') 'new font'
    Commit-Upstream 'initial'

    Write-File (Join-Path $syncGame 'Wow.exe') ''
    Write-File (Join-Path $syncGame 'Interface\AddOns\Old\o.lua') 'old = 1'
    Write-File (Join-Path $syncGame 'Interface\.env') 'WTF_MAP_VERSION=1'
    Write-File (Join-Path $syncGame 'Fonts\YUIText.ttf') 'old font'
    Write-File (Join-Path $syncGame 'Interface\Settings\character-ui-source.local.json') '{"enabled": true}'
    Write-File (Join-Path $syncGame 'Interface\AddOns\CharacterUIBaseline\Source.local.lua') 'source = 1'
    Write-File (Join-Path $syncGame 'Fonts\Other.ttf') 'untracked font'
    Write-File (Join-Path $syncGame 'WTF\Config.wtf') "SET gxWindowedResolution `"3440x1440`"`r`nSET uiScale `"0.6`"`r`n"
    $eui = Join-Path $syncGame 'WTF\Account\ACC\SavedVariables\EllesmereUI.lua'
    Write-File $eui "EllesmereUIDB = {`r`n[`"panelScale`"] = 1.5,`r`n[`"marker`"] = `"測試`",`r`n}`r`n"

    $broken = Join-Path $testRoot 'WoW\broken game'
    Write-File (Join-Path $broken 'Wow.exe') ''
    Write-File (Join-Path $broken 'Interface\AddOns\Mine\m.lua') 'mine'
    $failed = $false
    try { Initialize-Checkout $git $broken (Join-Path $testRoot 'no such repo') { $false } $brokenGitData } catch { $failed = $_.Exception.Message -like 'Install failed and was rolled back*' }
    Assert $failed 'Bootstrap from a missing repository must fail with rollback'
    Assert (Test-Path -LiteralPath (Join-Path $broken 'Interface\AddOns\Mine\m.lua')) 'Rollback lost the existing Interface'
    Assert (-not (Test-Path -LiteralPath (Join-Path $broken '.git'))) 'Rollback left a .git folder'
    Assert (-not (Test-Path -LiteralPath $brokenGitData)) 'Rollback left the Git data outside the install'
    $refused = $false
    try { Initialize-Checkout $git $broken $upstream { $true } $brokenGitData } catch { $refused = $_.Exception.Message -like 'Close WoW*' }
    Assert ($refused -and -not (Test-Path -LiteralPath (Join-Path $broken '.git'))) 'Bootstrap must refuse while WoW runs'
    $checks += 4

    $locked = Join-Path $testRoot 'WoW\locked game'
    Write-File (Join-Path $locked 'Wow.exe') ''
    Write-File (Join-Path $locked 'Interface\a.txt') 'top'
    Write-File (Join-Path $locked 'Interface\AddOns\Mine\m.lua') 'mine'
    $lock = Start-DirectoryLock (Join-Path $locked 'Interface\AddOns\Mine')
    $failed = $false
    try { Initialize-Checkout $git $locked $upstream { $false } (Join-Path $gitData 'locked') } catch { $failed = $_.Exception.Message -like '*Close File Explorer windows*' }
    finally { Stop-DirectoryLock $lock }
    Assert $failed 'A locked Interface subfolder must fail with the in-use hint'
    Assert ((Read-File (Join-Path $locked 'Interface\a.txt')) -eq 'top' -and (Test-Path -LiteralPath (Join-Path $locked 'Interface\AddOns\Mine\m.lua'))) 'Partial move was not rolled back'
    Assert (-not (Test-Path -LiteralPath (Join-Path $locked '.git'))) 'Locked rollback left a .git folder'
    $checks += 3

    $keepFail = Join-Path $testRoot 'WoW\keep fail game'
    Write-File (Join-Path $keepFail 'Wow.exe') ''
    Write-File (Join-Path $keepFail 'Interface\keep.txt') 'top'
    Write-File (Join-Path $keepFail 'Interface\AddOns\Mine\m.lua') 'mine'
    $global:keepFailLock = $null
    $keepFailMessage = ''
    try {
        & {
            function Restore-KeptAddOns([string]$PreviousAddOns, [string]$AddOnsDirectory, $Stranded) {
                $global:keepFailLock = Start-DirectoryLock (Join-Path $PreviousAddOns 'Mine')
                throw 'The kept move failed'
            }
            try { Initialize-Checkout $git $keepFail $upstream { $false } (Join-Path $gitData 'keepfail') 'Keep' 6>$null } catch { $global:keepFailMessage = $_.Exception.Message }
        }
    } finally { if ($global:keepFailLock) { Stop-DirectoryLock $global:keepFailLock } }
    $keepFailBackup = @(Get-ChildItem -LiteralPath (Join-Path $testRoot 'WoW Addon Backups\keep fail game') -Directory -Filter 'bootstrap-*')[0].FullName
    Assert ($keepFailMessage -like 'Install failed*' -and $keepFailMessage -like '*The kept move failed*') "A failed Keep move must report an install failure: $keepFailMessage"
    Assert ((Read-File (Join-Path $keepFail 'Interface\keep.txt')) -eq 'top') 'A failed Keep rollback must still put back every item that can go back'
    Assert (-not (Test-Path -LiteralPath (Join-Path $keepFail '.git')) -and -not (Test-Path -LiteralPath (Join-Path $gitData 'keepfail'))) 'A failed Keep rollback must remove the Git data'
    Assert ($keepFailMessage -like 'Install failed and could not be fully rolled back*' -and $keepFailMessage -like '*AddOns*' -and $keepFailMessage -like "*$(Join-Path $keepFailBackup 'Interface')*" -and $keepFailMessage -like '*by hand*') "An item that cannot go back must be named with its location: $keepFailMessage"
    Assert (Test-Path -LiteralPath (Join-Path $keepFailBackup 'Interface\AddOns\Mine\m.lua')) 'The item that could not go back must stay in the backup'
    Assert (-not (Test-Path -LiteralPath (Join-Path $keepFail 'Interface\AddOns\A'))) 'The failed checkout must be moved out of Interface'
    Start-Sleep -Milliseconds 1100
    Initialize-Checkout $git $keepFail $upstream { $false } (Join-Path $gitData 'keepfail') 6>$null
    Assert (Test-Path -LiteralPath (Join-Path $keepFail '.git') -PathType Leaf) 'A later Install must not be blocked by the failed one'
    $checks += 7

    $strayGame = Join-Path $testRoot 'WoW\stray game'
    Write-File (Join-Path $strayGame 'Wow.exe') ''
    Write-File (Join-Path $strayGame 'Interface\AddOns\Mine\m.lua') 'mine'
    $strayMessage = ''
    & {
        function Restore-KeptAddOns([string]$PreviousAddOns, [string]$AddOnsDirectory, $Stranded) {
            Write-File (Join-Path $AddOnsDirectory 'Stray\s.lua') 'stray'
            $Stranded.Add('Stray')
            throw 'Stray could not go back'
        }
        try { Initialize-Checkout $git $strayGame $upstream { $false } (Join-Path $gitData 'stray') 'Keep' 6>$null } catch { $global:strayMessage = $_.Exception.Message }
    }
    $strayBackup = @(Get-ChildItem -LiteralPath (Join-Path $testRoot 'WoW Addon Backups\stray game') -Directory -Filter 'bootstrap-*')[0].FullName
    Assert ($strayMessage -like 'Install failed and could not be fully rolled back*' -and $strayMessage -like '*Stray*' -and $strayMessage -like "*$(Join-Path $strayBackup 'failed-Interface\AddOns')*") "A kept folder stranded by the Keep move must be reported at its final location: $strayMessage"
    Assert (Test-Path -LiteralPath (Join-Path $strayBackup 'failed-Interface\AddOns\Stray\s.lua')) 'The stranded kept folder must be where the message says'
    Assert (Test-Path -LiteralPath (Join-Path $strayGame 'Interface\AddOns\Mine\m.lua')) 'The original add-ons must be back after a stranded Keep move'
    $checks += 3

    # Reproduces Install started from a shell whose current directory is Interface.
    $lock = Start-DirectoryLock (Join-Path $syncGame 'Interface')
    try { Initialize-Checkout $git $syncGame $upstream { $false } (Join-Path $gitData 'game') } finally { Stop-DirectoryLock $lock }
    Assert (-not (Test-Path -LiteralPath (Join-Path $syncGame 'addon-backups'))) 'Bootstrap backup written inside the install'
    $backup = @(Get-ChildItem -LiteralPath (Join-Path $testRoot 'WoW Addon Backups\game root') -Directory)[0].FullName
    Assert (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\A\a.lua')) 'Bootstrap did not check out addons'
    Assert (-not (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Old'))) 'Bootstrap kept the old Interface'
    Assert (Test-Path -LiteralPath (Join-Path $backup 'Interface\AddOns\Old\o.lua')) 'Old Interface not backed up'
    Assert ((Read-File (Join-Path $syncGame 'Interface\.env')) -eq 'WTF_MAP_VERSION=1') '.env not carried over'
    Assert ((Read-File (Join-Path $syncGame 'Interface\Settings\character-ui-source.local.json')) -eq '{"enabled": true}') 'UI source configuration not carried over'
    Assert ((Read-File (Join-Path $syncGame 'Interface\AddOns\CharacterUIBaseline\Source.local.lua')) -eq 'source = 1') 'UI source metadata not carried over'
    Assert ((Read-File (Join-Path $backup 'Fonts\YUIText.ttf')) -eq 'old font') 'Overwritten font not backed up'
    Assert ((Read-File (Join-Path $syncGame 'Fonts\YUIText.ttf')) -eq 'new font') 'Tracked font not installed'
    Assert ((Read-File (Join-Path $syncGame 'Fonts\Other.ttf')) -eq 'untracked font') 'Untracked font touched'
    Assert (Test-Path -LiteralPath (Join-Path $syncGame '.git') -PathType Leaf) 'Bootstrap must leave only a .git pointer file in the install'
    Assert ((Get-GitPointerTarget $syncGame) -eq (Join-Path $gitData 'game')) 'Bootstrap Git data must live outside the install'
    $checks += 11

    $oldGame = Join-Path $testRoot 'WoW\old game'
    Invoke-TestGit $testRoot @('clone', '-q', $upstream, $oldGame)
    $oldHead = (Invoke-Native $git @('-C', $oldGame, 'rev-parse', 'HEAD')).Output
    $readOnly = { param($Path) @(Get-ChildItem -LiteralPath $Path -Recurse -File -Force | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReadOnly }).Count }
    Assert ((& $readOnly (Join-Path $oldGame '.git')) -gt 0) 'Fixture must have the read-only Git objects Battle.net rejects'
    $taken = Join-Path $gitData 'taken'
    [IO.Directory]::CreateDirectory($taken) | Out-Null
    $refused = $false
    try { Move-GitDataOutOfInstall $git $oldGame $taken | Out-Null } catch { $refused = $_.Exception.Message -like 'Git data is still inside*' }
    Assert ($refused -and (Test-Path -LiteralPath (Join-Path $oldGame '.git') -PathType Container)) 'An occupied destination must leave .git in place'
    $outside = Join-Path $gitData 'old'
    Assert (Move-GitDataOutOfInstall $git $oldGame $outside) 'An in-install .git folder must be moved'
    Assert ((Invoke-Native $git @('-C', $oldGame, 'rev-parse', 'HEAD')).Output -eq $oldHead) 'Moved checkout must keep HEAD'
    Assert ((Invoke-Native $git @('-C', $oldGame, 'status', '--porcelain')).Output -eq '') 'Moved checkout must stay clean'
    Assert ((& $readOnly $oldGame) -eq 0) 'Read-only files left inside the install'
    Assert (@(Get-ChildItem -LiteralPath $oldGame -Force -Filter '.git-moved-*').Count -eq 0) 'Old .git copy left inside the install'
    Assert (-not (Move-GitDataOutOfInstall $git $oldGame $outside)) 'A pointer file must not be moved again'
    $checks += 8

    $cramped = Join-Path $testRoot 'Locked down\WoW\game'
    Write-File (Join-Path $testRoot 'Locked down\WoW Addon Backups') 'a file where the backup folder would go'
    Assert ((Get-AddonBackupRoot $cramped) -eq (Join-Path $cramped 'addon-backups')) 'An unwritable folder beside the install must fall back inside it'
    $checks += 1

    $global:restoreCalls = 0
    $global:restoreFails = $null
    $restore = {
        param([string]$PublicAccount)
        $global:restoreCalls++
        $global:lastAccount = $PublicAccount
        if ($global:restoreFails) { throw $global:restoreFails }
        Write-File (Join-Path $global:syncGame 'WTF\Config.wtf') "SET gxWindowedResolution `"3840x2160`"`r`nSET uiScale `"0.53`"`r`n"
        'Restored 2 settings targets.'
    }
    $global:sleeps = @()
    $sleep = { param($Milliseconds) $global:sleeps += $Milliseconds }
    function Sync([hashtable]$Extra = @{}) {
        $arguments = @{
            Root = $syncGame; StateDirectory = $state; Git = $git; Uv = 'uv.exe'
            ProcessProbe = { $false }; SleepAction = $sleep; RestoreAction = $restore; DisplayProbe = { '3840x2160' }
            OwnerProbe = { $true }
        }
        foreach ($key in $Extra.Keys) { $arguments[$key] = $Extra[$key] }
        return Invoke-WowSync @arguments
    }
    $configPath = Join-Path $syncGame 'WTF\Config.wtf'

    $result = Sync
    Assert ($result.Fetched -and $null -eq $result.Updated) 'First sync should find the checkout current'
    Assert ($global:restoreCalls -eq 1 -and $result.Restored) 'First sync must restore the bundle'
    Assert ((Get-ConfigResolution $configPath) -eq '2560x1440') 'The pre-restore game setting 3440x1440 must snap to 2560x1440'
    Assert ((Read-File $configPath) -match 'uiScale "0.53"') 'Restored gameplay UI scale must be kept'
    Assert ((Read-File $eui) -match '\["panelScale"\] = 1\.00,' -and (Read-File $eui) -match '測試') 'EUI panel scale or Unicode wrong'
    $checks += 5

    $configHash = (Get-FileHash -LiteralPath $configPath).Hash
    $euiTime = (Get-Item -LiteralPath $eui).LastWriteTimeUtc
    $result = Sync
    Assert ($global:restoreCalls -eq 1) 'An unchanged bundle must not be restored again'
    Assert ((Get-FileHash -LiteralPath $configPath).Hash -eq $configHash) 'Idempotent sync changed Config.wtf'
    Assert ((Get-Item -LiteralPath $eui).LastWriteTimeUtc -eq $euiTime) 'Idempotent sync rewrote EllesmereUI.lua'
    $checks += 3

    Remove-Item -LiteralPath (Join-Path $upstream 'Interface\AddOns\Gone') -Recurse
    Write-File (Join-Path $upstream 'Interface\AddOns\B\b.lua') 'b = 1'
    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":2}'
    Commit-Upstream 'update'
    $result = Sync
    Assert ($null -ne $result.Updated) 'New upstream commit not applied'
    Assert (-not (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Gone'))) 'Removed addon still installed'
    Assert (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\B\b.lua')) 'Added addon missing'
    Assert ($global:restoreCalls -eq 2) 'Changed bundle not restored'
    Assert ((Get-ConfigResolution $configPath) -eq '2560x1440') 'Resolution not re-fitted after restore'
    $checks += 5

    Write-File $configPath "SET gxWindowedResolution `"1920x1080`"`r`n"
    $null = Sync
    Assert ((Get-ConfigResolution $configPath) -eq '1920x1080') 'In-game change must be adopted'
    Assert ((Read-SyncState $state).appliedResolution -eq '1920x1080') 'Adopted resolution not remembered'
    $null = Sync @{ ResolutionOverride = '3840x2160' }
    Assert ((Get-ConfigResolution $configPath) -eq '3840x2160') 'Fixed resolution not applied'
    $checks += 3

    Write-File (Join-Path $syncGame 'Interface\AddOns\A\a.lua') 'a = "local edit"'
    Write-File (Join-Path $upstream 'Interface\AddOns\A\a.lua') 'a = 2'
    Commit-Upstream 'upstream edit'
    $null = Sync
    $patches = @(Get-ChildItem -LiteralPath $state -Filter 'local-changes-*.patch')
    Assert ($patches.Count -eq 1 -and (Read-File $patches[0].FullName) -match 'local edit') 'Local edit not saved as a patch'
    Assert ((Read-File (Join-Path $syncGame 'Interface\AddOns\A\a.lua')) -eq 'a = 2') 'Local edit not replaced by upstream'
    $checks += 2

    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":3}'
    Commit-Upstream 'settings'
    $global:restoreFails = 'Settings helper failed; inspect local settings and retry. Snapshot alias is missing or invalid in the private map.'
    $result = Sync
    Assert (-not $result.Restored -and ($result.Problems -join ' ') -match 'Copy Interface\\\.env') 'Stale .env must produce the copy hint'
    $global:restoreFails = $null
    $result = Sync
    Assert ($result.Restored -and $global:restoreCalls -eq 4) 'Failed restore must be retried at the next sync'
    $checks += 2

    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":4}'
    Commit-Upstream 'settings again'
    Remove-Item -LiteralPath (Join-Path $syncGame 'Interface\.env')
    $result = Sync
    Assert (-not $result.Restored -and $global:restoreCalls -eq 4 -and ($result.Problems -join ' ') -match '\.env is missing') 'Missing .env must skip restore'
    Write-File (Join-Path $syncGame 'Interface\.env') 'WTF_MAP_VERSION=1'
    $checks += 1

    $global:probeCalls = 0
    $global:sleeps = @()
    $result = Sync @{ ProcessProbe = { $global:probeCalls++; $global:probeCalls -le 2 } }
    Assert ($global:sleeps.Count -eq 3 -and $global:sleeps[-1] -eq 10000 -and $result.Restored) 'Sync must wait for WoW to close, settle, then continue'
    $checks += 1

    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":"playing"}'
    Commit-Upstream 'settings while playing'
    $global:raceCalls = 0
    $global:gameStarted = $false
    $global:probeCalls = 0
    $global:sleeps = @()
    $restoreRacingGame = {
        $global:raceCalls++
        if ($global:raceCalls -eq 1) {
            $global:gameStarted = $true
            throw 'Settings helper failed; inspect local settings and retry. Game closure could not be confirmed. Close WoW before changing settings files.'
        }
        'Restored 2 settings targets.'
    }
    $raceProbe = { if ($global:gameStarted) { $global:probeCalls++; $global:probeCalls -le 2 } else { $false } }
    $result = Sync @{ RestoreAction = $restoreRacingGame; ProcessProbe = $raceProbe }
    Assert ($result.Restored -and $global:raceCalls -eq 2 -and $result.Problems.Count -eq 0) 'A restore stopped by a game launch must be retried after WoW closes'
    Assert ($global:sleeps.Count -eq 2 -and $global:sleeps[-1] -eq 10000) 'The retry must wait for WoW to close and settle'
    Assert ((Read-SyncState $state).restoredTree -eq (Invoke-Native $git @('-C', $syncGame, 'rev-parse', 'HEAD:Interface/Settings/WTF')).Output.Trim()) 'The retried restore must be recorded'
    $checks += 3

    $script:LogPath = Join-Path $state 'sync.log'
    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":"off"}'
    Commit-Upstream 'settings while off'
    $wtfHash = { (Get-ChildItem -LiteralPath (Join-Path $syncGame 'WTF') -Recurse -File | Sort-Object FullName | Get-FileHash | ForEach-Object Hash) -join ',' }
    $before = & $wtfHash
    $calls = $global:restoreCalls
    $result = Sync @{ Settings = 'Off'; ResolutionOverride = '1920x1080' }
    Assert ($null -ne $result.Updated -and $global:restoreCalls -eq $calls -and -not $result.Restored) 'Settings Off must update add-ons but skip the restore'
    Assert ((& $wtfHash) -eq $before -and $null -eq $result.Resolution) 'Settings Off must not write WTF'
    Assert ((Get-Content -LiteralPath $script:LogPath -Raw) -match 'Settings off: WTF left untouched\.') 'Settings Off must be logged'
    $configLock = [IO.File]::Open($configPath, 'Open', 'Read', 'None')
    try { $lockedResult = Sync @{ Settings = 'Off' } } finally { $configLock.Dispose() }
    Assert ($null -ne $lockedResult) 'Settings Off must not read Config.wtf at all'
    $checks += 1
    $result = Sync
    Assert ($result.Restored -and $global:restoreCalls -eq $calls + 1) 'A bundle skipped while Off must be restored once settings are On'
    $checks += 4
    $script:LogPath = $null

    $ownerRoots = @{}
    foreach ($case in @(
            @('flag-true', "WTF_IS_GITHUB_OWNER=True`nWTF_MAP_VERSION=1`n"),
            @('flag-lower', "WTF_IS_GITHUB_OWNER=true`n"),
            @('flag-quoted', "WTF_IS_GITHUB_OWNER=`"True`"`n"),
            @('flag-false', "WTF_IS_GITHUB_OWNER=False`nWTF_MAP_VERSION=1`nWTF_TEXT_0000001=`"a`"`n"),
            @('legacy-aliases', "WTF_MAP_VERSION=1`nWTF_TEXT_0000001=`"a`"`n"),
            @('no-aliases', "WTF_MAP_VERSION=1`n"),
            @('flag-comment', "WTF_IS_GITHUB_OWNER=True # owner`nWTF_MAP_VERSION=1`nWTF_TEXT_0000001=`"a`"`n"),
            @('flag-quoted-space', "WTF_IS_GITHUB_OWNER = 'True'  `n"),
            @('flag-false-comment', "WTF_IS_GITHUB_OWNER=False # not an owner`nWTF_MAP_VERSION=1`nWTF_TEXT_0000001=`"a`"`n"))) {
        $caseRoot = Join-Path $testRoot ('owner probe ' + $case[0])
        Write-File (Join-Path $caseRoot 'Interface\.env') $case[1]
        $ownerRoots[$case[0]] = $caseRoot
    }
    Assert (Test-OwnerMachine $ownerRoots['flag-true']) 'The owner flag set to True must mark an owner machine'
    Assert (Test-OwnerMachine $ownerRoots['flag-lower']) 'The owner flag must be compared without regard to case'
    Assert (Test-OwnerMachine $ownerRoots['flag-quoted']) 'A quoted owner flag must still count'
    Assert (Test-OwnerMachine $ownerRoots['legacy-aliases']) 'A flagless .env holding private aliases must count as an owner machine'
    Assert (-not (Test-OwnerMachine $ownerRoots['flag-false'])) 'The owner flag set to False must win over private aliases'
    Assert (-not (Test-OwnerMachine $ownerRoots['no-aliases'])) 'A flagless .env without aliases must be a player'
    Assert (-not (Test-OwnerMachine (Join-Path $testRoot 'owner probe none'))) 'A machine without .env must be a player'
    $freshPc = Join-Path $testRoot 'owner probe none'
    Assert (Test-OwnerMachine $freshPc 'user@source.invalid') 'A machine without .env but with an -EnvSource must be an owner machine'
    Assert (-not (Test-OwnerMachine $freshPc 'off')) 'An -EnvSource of off must not make an owner machine'
    Assert (Test-OwnerMachine $ownerRoots['no-aliases'] 'user@source.invalid') 'A flagless .env without aliases plus an -EnvSource must be an owner machine'
    Assert (-not (Test-OwnerMachine $ownerRoots['flag-false'] 'user@source.invalid')) 'An explicit non-owner .env must stay a player whatever the -EnvSource says'
    Assert ((ConvertTo-SettingsMode 'On') -eq 'InSync' -and (ConvertTo-SettingsMode 'SelfHosted') -eq 'SelfHosted' -and (ConvertTo-SettingsMode 'Off') -eq 'Off') 'Stored settings values must normalise, with On read as InSync'
    Assert ($null -eq (ConvertTo-SettingsMode '') -and $null -eq (ConvertTo-SettingsMode $null)) 'An empty settings value must stay unset'
    Assert (Test-OwnerMachine $ownerRoots['flag-comment']) 'An owner flag followed by an inline comment must still count, as read_env strips it'
    Assert (Test-OwnerMachine $ownerRoots['flag-quoted-space']) 'A quoted owner flag with spaces around it must still count'
    Assert (-not (Test-OwnerMachine $ownerRoots['flag-false-comment'])) 'A False owner flag with an inline comment must stay a player'
    Assert (Test-OwnerMachine $freshPc '' 'owner') 'A machine without .env whose stored role is owner must stay an owner machine'
    Assert (-not (Test-OwnerMachine $freshPc '' 'player')) 'A stored player role must not make an owner machine'
    Assert (-not (Test-OwnerMachine $ownerRoots['flag-false'] '' 'owner')) 'A non-owner .env must win over a stored owner role'
    $lowerFlag = Join-Path $testRoot 'owner probe lower key'
    Write-File (Join-Path $lowerFlag 'Interface\.env') "wtf_is_github_owner=True`nwtf_text_0000001=`"a`"`n"
    Assert (-not (Test-OwnerMachine $lowerFlag)) 'A lower-case owner key must neither set the flag nor count as an alias line, as read_env is case-sensitive'
    $checks += 19

    New-Item -ItemType Directory -Force -Path (Join-Path $syncGame 'WTF\Account\ACC\SavedVariables') | Out-Null
    $savedConfig = Read-File $configPath
    $savedSyncState = Read-SyncState $state
    $global:privateFetches = 0
    $global:feedFetches = 0
    $remoteFetches = @{ PrivateMapFetch = { $global:privateFetches++; , [byte[]]@() }; PriceFeedFetch = { $global:feedFetches++; '' }; EnvSource = 'user@source.invalid' }
    $setTrees = { param($Changes) Save-SyncState $state (Update-SyncState (Read-SyncState $state) $Changes) }
    $headTree = { (Invoke-Native $git @('-C', $syncGame, 'rev-parse', 'HEAD:Interface/Settings/WTF')).Output.Trim() }
    $bundle = 100
    $newBundle = { $script:bundle++; Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') ('{"v":' + $script:bundle + '}'); Commit-Upstream "settings $($script:bundle)" }

    & $newBundle
    $calls = $global:restoreCalls
    $global:lastAccount = 'unset'
    $result = Sync @{ Settings = 'On' }
    Assert ($result.Restored -and $global:restoreCalls -eq $calls + 1 -and -not $global:lastAccount) 'A stored On on an owner machine must restore through the private path'
    $checks += 1

    & $newBundle
    & $setTrees @{ selfHostedTree = $null }
    $calls = $global:restoreCalls
    $result = Sync @{ Settings = 'SelfHosted' }
    Assert ($result.Restored -and $global:restoreCalls -eq $calls + 1 -and -not $global:lastAccount) 'An owner with SelfHosted must restore once through the private path'
    Assert ((Read-SyncState $state).selfHostedTree -eq (& $headTree)) 'A successful self-hosted restore must record the bundle tree'
    Write-File $configPath "SET gxWindowedResolution `"1920x1080`"`r`n"
    & $newBundle
    $before = & $wtfHash
    $result = Sync @{ Settings = 'SelfHosted' }
    Assert ($global:restoreCalls -eq $calls + 1 -and -not $result.Restored -and $null -eq $result.Resolution) 'A self-hosted owner must not restore a later bundle'
    Assert ((& $wtfHash) -eq $before) 'A self-hosted owner must leave WTF byte-identical after a bundle change'
    $checks += 4

    & $setTrees @{ restoredTree = $null }
    & $newBundle
    $calls = $global:restoreCalls
    $global:privateFetches = 0
    $global:feedFetches = 0
    $result = Sync ($remoteFetches + @{ Settings = 'InSync'; OwnerProbe = { $false }; SettingsAccount = 'ACC' })
    Assert ($result.Restored -and $global:restoreCalls -eq $calls + 1 -and $global:lastAccount -eq 'ACC') 'A player with InSync must restore through the public path into the chosen account'
    & $newBundle
    $result = Sync ($remoteFetches + @{ Settings = 'InSync'; OwnerProbe = { $false }; SettingsAccount = 'ACC' })
    Assert ($result.Restored -and $global:restoreCalls -eq $calls + 2) 'A player with InSync must restore again after a bundle change'
    Assert ($global:privateFetches -eq 0 -and $global:feedFetches -eq 0 -and $null -eq $result.PrivateMap -and $null -eq $result.PriceFeed) 'A player must never fetch the private map or the price feed, even with an EnvSource'
    $checks += 3

    & $setTrees @{ selfHostedTree = $null }
    & $newBundle
    $calls = $global:restoreCalls
    $player = @{ Settings = 'SelfHosted'; OwnerProbe = { $false }; SettingsAccount = 'ACC' }
    $result = Sync $player
    Assert ($result.Restored -and $global:restoreCalls -eq $calls + 1 -and $global:lastAccount -eq 'ACC') 'A self-hosted player must restore once'
    Assert ((Read-SyncState $state).selfHostedTree -eq (& $headTree)) 'The self-hosted restore must be recorded'
    Write-File $configPath "SET gxWindowedResolution `"1920x1080`"`r`n"
    & $newBundle
    $before = & $wtfHash
    $result = Sync $player
    Assert ($global:restoreCalls -eq $calls + 1 -and -not $result.Restored -and $null -eq $result.Resolution) 'A self-hosted player must not restore a later bundle'
    Assert ((& $wtfHash) -eq $before) 'A self-hosted player must leave WTF byte-identical after a bundle change'
    $checks += 4

    & $setTrees @{ selfHostedTree = $null }
    & $newBundle
    $calls = $global:restoreCalls
    $failing = @{ Settings = 'SelfHosted'; OwnerProbe = { $false }; SettingsAccount = 'ACC'; ResolutionOverride = 'not-a-size' }
    $result = Sync $failing
    Assert ($result.Restored -and ($result.Problems -join ' ') -match 'Resolution not applied' -and (Read-SyncState $state).selfHostedTree -eq (& $headTree) -and (Read-SyncState $state).selfHostedFitPending) 'A self-hosted fit that throws must still record the restored bundle and leave the fit pending'
    $result = Sync $failing
    Assert (-not $result.Restored -and $global:restoreCalls -eq $calls + 1 -and ($result.Problems -join ' ') -match 'Resolution not applied' -and (Read-SyncState $state).selfHostedFitPending) 'A later self-hosted sync must retry only the fit, never the restore, while the fit keeps failing'
    $result = Sync $player
    Assert (-not $result.Restored -and $global:restoreCalls -eq $calls + 1 -and $result.Resolution -and -not (Read-SyncState $state).selfHostedFitPending -and (Read-SyncState $state).selfHostedTree -eq (& $headTree)) 'A working fit must run once more without a restore and clear the pending flag'
    $result = Sync $player
    Assert (-not $result.Restored -and $null -eq $result.Resolution) 'Once the fit succeeded a self-hosted sync must leave WTF alone'
    $checks += 4

    & $setTrees @{ selfHostedTree = $null }
    & $newBundle
    $calls = $global:restoreCalls
    $before = & $wtfHash
    $result = Sync @{ Settings = 'SelfHosted'; OwnerProbe = { $false }; SettingsAccount = 'GONE' }
    Assert (-not $result.Restored -and $global:restoreCalls -eq $calls -and ($result.Problems -join ' ') -match 'log in once and enter the world, or run the wizard again to choose an account') 'A player whose account folder is missing must be told to log in'
    New-Item -ItemType Directory -Force -Path (Join-Path $syncGame 'WTF\Account\NOSV') | Out-Null
    $calls = $global:restoreCalls
    $result = Sync @{ Settings = 'SelfHosted'; OwnerProbe = { $false }; SettingsAccount = 'NOSV' }
    Assert (-not $result.Restored -and $global:restoreCalls -eq $calls -and ($result.Problems -join ' ') -match 'log in once and enter the world') 'An account folder without SavedVariables must be told to log in, not restored'
    Remove-Item -LiteralPath (Join-Path $syncGame 'WTF\Account\NOSV') -Recurse -Force
    Assert ((& $wtfHash) -eq $before -and $null -eq $result.Resolution) 'A missing account folder must leave WTF unchanged'
    $result = Sync @{ Settings = 'InSync'; OwnerProbe = { $false } }
    Assert (-not $result.Restored -and ($result.Problems -join ' ') -match 'log in once and enter the world, or run the wizard again to choose an account') 'A player with no account chosen must be told to log in'
    $checks += 3

    $envPath = Join-Path $syncGame 'Interface\.env'
    if (Test-Path -LiteralPath $envPath) { Remove-Item -LiteralPath $envPath -Force }
    $defaultProbeSync = {
        param([hashtable]$Extra)
        $arguments = @{
            Root = $syncGame; StateDirectory = $state; Git = $git; Uv = 'uv.exe'
            ProcessProbe = { $false }; SleepAction = $sleep; RestoreAction = $restore; DisplayProbe = { '3840x2160' }
        }
        foreach ($key in $Extra.Keys) { $arguments[$key] = $Extra[$key] }
        return Invoke-WowSync @arguments
    }
    $ownerMapText = "WTF_MAP_VERSION=`"1`"`nWTF_IS_GITHUB_OWNER=True`nWTF_TEXT_0000001=`"a`"`n"
    $ownerMapBytes = [Text.UTF8Encoding]::new($false).GetBytes($ownerMapText)
    $fetchMap = { $global:privateFetches++; , $ownerMapBytes }

    & $setTrees @{ restoredTree = $null }
    & $newBundle
    $calls = $global:restoreCalls
    $global:privateFetches = 0
    $global:lastAccount = 'unset'
    $result = & $defaultProbeSync @{ Settings = 'InSync'; EnvSource = 'user@source.invalid'; PrivateMapFetch = $fetchMap; PriceFeedFetch = { '' } }
    Assert ($global:privateFetches -eq 1 -and $result.PrivateMap -like 'Updated*' -and (Read-File $envPath) -ceq $ownerMapText) 'An -EnvSource on a machine without .env must fetch the flagged private map'
    Assert ($result.Restored -and $global:restoreCalls -eq $calls + 1 -and -not $global:lastAccount) 'An -EnvSource machine without .env must restore through the private path'
    $checks += 2

    & $newBundle
    $calls = $global:restoreCalls
    $global:privateFetches = 0
    $global:lastAccount = 'unset'
    $result = & $defaultProbeSync @{ Settings = 'InSync'; SettingsAccount = 'ACC'; PrivateMapFetch = $fetchMap }
    Assert ($global:privateFetches -eq 1 -and $result.Restored -and -not $global:lastAccount) 'The default probe must treat a flagged owner .env as the private path'
    Write-File $envPath "WTF_IS_GITHUB_OWNER=False`nWTF_MAP_VERSION=1`n"
    & $newBundle
    $global:privateFetches = 0
    $result = & $defaultProbeSync @{ Settings = 'InSync'; SettingsAccount = 'ACC'; PrivateMapFetch = $fetchMap }
    Assert ($global:privateFetches -eq 0 -and $result.Restored -and $global:lastAccount -eq 'ACC') 'The default probe must treat a non-owner .env as a player with the public account'
    Remove-Item -LiteralPath $envPath -Force
    $checks += 2

    $installCase = {
        param([string]$Mode, [string]$Account, [string]$Source, [bool]$Owner)
        $global:installOwner = $Owner
        & {
            $Settings = $Mode
            $SettingsAccount = $Account
            $EnvSource = $Source
            $AutoUpdate = 'Off'
            $realSync = Get-Command Invoke-WowSync -CommandType Function
            function Invoke-WowSync {
                param([string]$Root, [string]$StateDirectory, [string]$Git, [string]$Uv, [string]$ResolutionOverride, [string]$Settings, [string]$EnvSource, [string]$EnvSourceKey, [string]$SettingsAccount)
                & $realSync -Root $Root -StateDirectory $StateDirectory -Git $Git -Uv 'uv.exe' -ResolutionOverride $ResolutionOverride -Settings $Settings -SettingsAccount $SettingsAccount `
                    -OwnerProbe { $global:installOwner } -ProcessProbe { $false } -SleepAction $sleep -RestoreAction $restore -DisplayProbe { '3840x2160' } -FetchAttempts 1
            }
            Complete-Install $syncGame $git 3>&1
        }
    }
    $installStateFolder = Get-StateDirectory $syncGame
    New-Item -ItemType Directory -Force -Path (Join-Path $syncGame 'WTF\Account\ACC2\SavedVariables') | Out-Null
    $installTree = & $headTree
    $seedInstall = { param([hashtable]$Changes) Save-SyncState $installStateFolder (Update-SyncState (Read-SyncState $installStateFolder) $Changes) }

    & $seedInstall @{ settings = 'InSync'; settingsAccount = 'ACC'; settingsRole = 'player'; restoredTree = $installTree; selfHostedTree = $null; envSource = $null }
    $global:restoreCalls = 0
    $null = & $installCase 'InSync' 'ACC' '' $false
    Assert ($global:restoreCalls -eq 0) 'Re-installing with the same account and role must keep the restored marker'
    $null = & $installCase 'InSync' 'ACC2' '' $false
    Assert ($global:restoreCalls -eq 1 -and $global:lastAccount -eq 'ACC2') 'Changing settingsAccount must clear restoredTree so the bundle reaches the new account'
    $checks += 2

    Write-File $envPath "WTF_IS_GITHUB_OWNER=False`n"
    & $seedInstall @{ settings = 'InSync'; settingsAccount = 'ACC2'; settingsRole = 'owner'; restoredTree = $installTree }
    $global:restoreCalls = 0
    $null = & $installCase 'InSync' 'ACC2' '' $false
    Assert ($global:restoreCalls -eq 1 -and (Read-SyncState $installStateFolder).settingsRole -eq 'player') 'An explicit non-owner .env must switch a stored owner to player and clear restoredTree'
    Remove-Item -LiteralPath $envPath -Force
    $checks += 1

    $installDefaultProbe = {
        param([string]$Mode, [string]$Account, [string]$Source = '')
        & {
            $Settings = $Mode
            $SettingsAccount = $Account
            $EnvSource = $Source
            $AutoUpdate = 'Off'
            $realSync = Get-Command Invoke-WowSync -CommandType Function
            function Invoke-WowSync {
                param([string]$Root, [string]$StateDirectory, [string]$Git, [string]$Uv, [string]$ResolutionOverride, [string]$Settings, [string]$EnvSource, [string]$EnvSourceKey, [string]$SettingsAccount)
                & $realSync -Root $Root -StateDirectory $StateDirectory -Git $Git -Uv 'uv.exe' -ResolutionOverride $ResolutionOverride -Settings $Settings -SettingsAccount $SettingsAccount `
                    -ProcessProbe { $false } -SleepAction $sleep -RestoreAction $restore -DisplayProbe { '3840x2160' } -FetchAttempts 1
            }
            Complete-Install $syncGame $git 3>&1
        }
    }
    & $seedInstall @{ settings = 'InSync'; settingsAccount = 'ACC'; settingsRole = 'owner'; restoredTree = 'stale-tree'; selfHostedTree = $null; envSource = $null }
    $global:restoreCalls = 0
    $global:lastAccount = 'unset'
    $warned = & $installDefaultProbe 'InSync' 'ACC' | Out-String
    $afterOwner = Read-SyncState $installStateFolder
    Assert ($afterOwner.settingsRole -eq 'owner' -and $afterOwner.restoredTree -eq 'stale-tree') 'Re-installing a stored owner without .env or source must keep the owner role and its restored marker'
    Assert ($global:restoreCalls -eq 0 -and $global:lastAccount -eq 'unset') 'A stored owner without .env must take no public restore at install'
    Assert ($warned -match '\.env is missing' -and $warned -notmatch 'log in once') 'A stored owner without .env must be told the .env is missing at install'
    $checks += 3

    & $seedInstall @{ settings = 'InSync'; settingsAccount = 'ACC'; settingsRole = 'owner'; restoredTree = 'stale-tree'; selfHostedTree = $null; envSource = $null }
    $null = & $installDefaultProbe 'InSync' 'ACC' 'off'
    Assert ((Read-SyncState $installStateFolder).settingsRole -eq 'player') 'An explicit -EnvSource off must stop the stored owner role from counting'
    $checks += 1

    & $seedInstall @{ settings = 'SelfHosted'; settingsAccount = 'ACC'; settingsRole = 'player'; selfHostedTree = $installTree }
    $global:restoreCalls = 0
    $null = & $installCase 'SelfHosted' 'ACC' '' $false
    Assert ($global:restoreCalls -eq 1) 'Re-installing self-hosted must apply the defaults once more'
    & $seedInstall @{ selfHostedTree = $installTree }
    $global:restoreCalls = 0
    $null = & $installCase '' 'ACC2' '' $false
    Assert ($global:restoreCalls -eq 1 -and (Read-SyncState $installStateFolder).settingsAccount -eq 'ACC2') 'Changing settingsAccount must clear selfHostedTree'
    $checks += 2

    Write-File $envPath "WTF_IS_GITHUB_OWNER=False`n"
    & $seedInstall @{ settings = 'InSync'; settingsAccount = 'ACC'; settingsRole = 'player'; envSource = 'user@source.invalid' }
    $null = & $installCase 'InSync' 'ACC' '' $false 3>$null
    Assert (-not (Read-SyncState $installStateFolder).envSource) 'A player must drop a stored envSource at install'
    & $seedInstall @{ envSource = 'user@source.invalid' }
    $feedNote = Invoke-FeedOnlySync $syncGame
    Assert ($feedNote -like 'Price feed skipped*not an owner*') "FeedOnly must skip on a player machine: $feedNote"
    Remove-Item -LiteralPath $envPath -Force
    & $seedInstall @{ envSource = $null; settingsRole = $null }
    $checks += 2

    $scheduledSync = {
        & {
            $realSync = Get-Command Invoke-WowSync -CommandType Function
            function Invoke-WowSync {
                param([string]$Root, [string]$StateDirectory, [string]$Git, [string]$Uv, [string]$ResolutionOverride, [string]$Settings, [string]$EnvSource, [string]$EnvSourceKey, [string]$SettingsAccount)
                & $realSync -Root $Root -StateDirectory $StateDirectory -Git $Git -Uv 'uv.exe' -ResolutionOverride $ResolutionOverride -Settings $Settings -SettingsAccount $SettingsAccount `
                    -ProcessProbe { $false } -SleepAction $sleep -RestoreAction $restore -DisplayProbe { '3840x2160' } -FetchAttempts 1
            }
            Invoke-ScheduledSync $syncGame
        }
    }
    $installTree = & $headTree

    Write-File $envPath "WTF_IS_GITHUB_OWNER=True`nWTF_MAP_VERSION=1`n"
    & $seedInstall @{ git = $git; settings = 'SelfHosted'; settingsAccount = 'ACC'; settingsRole = 'player'; selfHostedTree = $installTree; restoredTree = $null; envSource = $null }
    $global:restoreCalls = 0
    $global:lastAccount = 'unset'
    & $scheduledSync
    $stored = Read-SyncState $installStateFolder
    Assert ($global:restoreCalls -eq 1 -and -not $global:lastAccount -and $stored.settingsRole -eq 'owner') 'A player PC that gains the flagged .env must get the private restore at the next scheduled sync'
    & $scheduledSync
    Assert ($global:restoreCalls -eq 1) 'A self-hosted owner must not restore again once the role is stored'
    Remove-Item -LiteralPath $envPath -Force
    & $seedInstall @{ settings = 'InSync'; settingsAccount = 'ACC'; settingsRole = 'owner'; restoredTree = $installTree; selfHostedTree = $null }
    $global:restoreCalls = 0
    $global:lastAccount = 'unset'
    & $scheduledSync
    Assert ($global:restoreCalls -eq 0 -and (Read-SyncState $installStateFolder).settingsRole -eq 'owner') 'An owner whose .env went missing must stay an owner and not take the public path'
    $checks += 3

    & $setTrees @{ settingsRole = 'owner'; restoredTree = $null; selfHostedTree = $null }
    $result = & $defaultProbeSync @{ Settings = 'InSync'; SettingsAccount = 'ACC' }
    $problems = $result.Problems -join ' '
    Assert (-not $result.Restored -and $problems -match '\.env is missing' -and $problems -notmatch 'log in once') 'A stored owner role without .env must get the .env is missing hint, not the player hint'
    $checks += 1
    & $setTrees @{ settingsRole = $null }

    & $seedInstall @{ git = $git; settings = 'InSync'; settingsAccount = 'ACC'; settingsRole = 'player'; restoredTree = $null; selfHostedTree = $null; envSource = $null }
    & $newBundle
    $global:restoreCalls = 0
    $global:lastAccount = 'unset'
    & $scheduledSync
    Assert ($global:restoreCalls -eq 1 -and $global:lastAccount -eq 'ACC') 'A scheduled sync must restore a changed bundle into the stored settingsAccount'
    $checks += 1
    & $seedInstall @{ settingsRole = $null; settings = $null; settingsAccount = $null; restoredTree = $null; selfHostedTree = $null }

    $stateFolder = Get-StateDirectory $syncGame
    & $setTrees @{ settings = 'On'; settingsAccount = $null; envSource = $null }
    $global:restoreCalls = 0
    Write-File $envPath "WTF_IS_GITHUB_OWNER=False`n"
    Save-SyncState $stateFolder (Update-SyncState (Read-SyncState $stateFolder) @{ settings = 'SelfHosted'; settingsAccount = 'ACC'; settingsRole = 'player'; selfHostedTree = (& $headTree) })
    $warnings = & {
        $Settings = 'SelfHosted'
        $SettingsAccount = 'ACC'
        $EnvSource = 'user@source.invalid'
        $AutoUpdate = 'Off'
        $realSync = Get-Command Invoke-WowSync -CommandType Function
        function Invoke-WowSync {
            param([string]$Root, [string]$StateDirectory, [string]$Git, [string]$Uv, [string]$ResolutionOverride, [string]$Settings, [string]$EnvSource, [string]$EnvSourceKey, [string]$SettingsAccount)
            & $realSync -Root $Root -StateDirectory $StateDirectory -Git $Git -Uv 'uv.exe' -ResolutionOverride $ResolutionOverride -Settings $Settings -SettingsAccount $SettingsAccount `
                -OwnerProbe { $false } -ProcessProbe { $false } -SleepAction $sleep -RestoreAction $restore -DisplayProbe { '3840x2160' } -FetchAttempts 1
        }
        Complete-Install $syncGame $git 3>&1
    }
    Remove-Item -LiteralPath $envPath -Force
    $installed = Read-SyncState $stateFolder
    Assert (($warnings | Out-String) -match "-EnvSource is for the owner's machines; ignored\." -and -not $installed.envSource) 'A player passing -EnvSource must be warned and the source must not be stored'
    Assert ($installed.settings -eq 'SelfHosted' -and $installed.settingsAccount -eq 'ACC') 'Complete-Install must store the settings mode and the account'
    Assert ($global:restoreCalls -eq 1 -and $installed.selfHostedTree -eq (& $headTree)) 'A re-install with SelfHosted must apply the defaults once more'
    $checks += 3
    foreach ($badAccount in @('..\..\x', '..', '.', 'a/b', 'C:x', ' ACC', 'ACC ')) {
        $refused = $null
        try {
            & {
                $Settings = 'SelfHosted'
                $SettingsAccount = $badAccount
                $AutoUpdate = 'Off'
                Complete-Install $syncGame $git 3>$null
            } | Out-Null
        } catch { $refused = $_.Exception.Message }
        $after = Read-SyncState $stateFolder
        Assert ($refused -eq '-SettingsAccount must be the name of one folder under WTF\Account.' -and $after.settingsAccount -eq 'ACC') "Install must refuse -SettingsAccount '$badAccount' and store nothing"
        $checks += 1
    }
    Write-File $configPath $savedConfig
    Save-SyncState $state $savedSyncState

    $map = "# Private settings aliases.`nWTF_MAP_VERSION=`"1`"`nWTF_TEXT_0000001=`"a`"`n"
    $grown = $map + "WTF_TEXT_0000002=`"b`"`n"
    $decision = Test-PrivateMapUpdate $map $grown
    Assert ($decision.Action -eq 'Replace' -and $decision.Added -eq 1) 'A map with a new alias must replace the local copy'
    Assert ((Test-PrivateMapUpdate $map $map).Action -eq 'Keep') 'An identical map must be kept'
    Assert ((Test-PrivateMapUpdate '' $map).Action -eq 'Replace') 'A missing local map must be replaced'
    Assert ((Test-PrivateMapUpdate $grown $map).Action -eq 'Reject') 'A map that drops an alias must be refused'
    Assert ((Test-PrivateMapUpdate $map ($map -replace '"a"', '"z"')).Action -eq 'Reject') 'A map that changes an alias must be refused'
    Assert ((Test-PrivateMapUpdate $map "'type' is not recognized as an internal or external command,`r`n").Action -eq 'Reject') 'Command output must not pass as a map'
    Assert ((Test-PrivateMapUpdate $map "WTF_TEXT_0000001=`"a`"`n").Action -eq 'Reject') 'A map without its version must be refused'
    $checks += 7

    $mapBytes = [Text.UTF8Encoding]::new($false).GetBytes("WTF_TEXT_0000009=`"測試`"`r`nlast line without newline")
    $encoded = [Convert]::ToBase64String($mapBytes)
    $wrapped = $encoded.Substring(0, 10) + "`r`n" + $encoded.Substring(10) + "`r`n"
    $decoded = ConvertFrom-PrivateMapOutput $wrapped
    Assert ($decoded -is [byte[]] -and [Convert]::ToBase64String($decoded) -eq $encoded) 'Base64 map output must decode to the exact bytes'
    $refused = 0
    foreach ($bad in @('', "Permission denied (publickey).`r`n", 'WTF_MAP_VERSION="1"', 'QUJD=Q')) {
        try { $null = ConvertFrom-PrivateMapOutput $bad } catch { if ($_.Exception.Message -like '*did not send an alias map*') { $refused++ } }
    }
    Assert ($refused -eq 4) 'Output that is not base64 must be refused'
    $checks += 2

    $listener = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback, 0)
    $listener.Start()
    $openPort = $listener.LocalEndpoint.Port
    $loopback = Resolve-SourceAddress '127.0.0.1'
    Assert ("$(Find-ReachableAddress $loopback $openPort 3000)" -eq '127.0.0.1') 'A listening port must count as reachable'
    # 192.0.2.1 (TEST-NET-1) is never routed, so a connection to it hangs until its timeout.
    $deadFirst = [Net.IPAddress[]]@([Net.IPAddress]::Parse('192.0.2.1'), [Net.IPAddress]::Loopback)
    $started = Get-Date
    Assert ("$(Find-ReachableAddress $deadFirst $openPort 3000)" -eq '127.0.0.1') 'An address that answers must win over an earlier dead one'
    Assert (((Get-Date) - $started).TotalSeconds -lt 3) 'A dead address must not hold up one that answers'
    $listener.Stop()
    $started = Get-Date
    Assert ($null -eq (Find-ReachableAddress $loopback $openPort 3000)) 'A closed port must count as unreachable'
    Assert ($null -eq (Find-ReachableAddress (Resolve-SourceAddress 'no-such-host.invalid') 22 3000)) 'An unknown host must count as unreachable'
    Assert (((Get-Date) - $started).TotalSeconds -lt 10) 'Reachability checks must respect their timeout'
    $checks += 6

    $sshArguments = & {
        function Find-ReachableAddress { [Net.IPAddress]::Parse('fe80::1%3') }
        function Find-Tool { 'ssh.exe' }
        function Invoke-Native([string]$Executable, [string[]]$Arguments) { throw ($Arguments -join "`n") }
        try { $null = Get-PrivateMapFromSource 'user@main-host.invalid' $null } catch { $_.Exception.Message }
    }
    $sshArguments = @($sshArguments -split "`n")
    Assert ($sshArguments -ccontains 'HostName=fe80::1%%3') 'ssh must get the answering address with its zone escaped'
    Assert ($sshArguments -ccontains 'HostKeyAlias=main-host.invalid') 'ssh must check the host key under the source name'
    Assert ($sshArguments[-2] -ceq 'user@main-host.invalid') 'ssh must still connect as the configured source'
    $checks += 3

    $fallback = & {
        function Invoke-SourceCommand([string]$Source, [string]$Key, [string]$Label) {
            if ($Source -eq 'a@always-on') { throw 'a@always-on does not answer on port 22 (switched off or offline).' }
            return 'TWFw'
        }
        $map = Get-PrivateMapFromSource 'a@always-on, b@main' $null
        $feed = try { Get-PriceFeedFromSource 'a@always-on,b@main' $null } catch { $_.Exception.Message }
        $none = try { Get-PrivateMapFromSource 'a@always-on' $null } catch { $_.Exception.Message }
        @{ Map = $map; Feed = $feed; None = $none }
    }
    Assert ($fallback.Map -is [byte[]] -and [Text.Encoding]::ASCII.GetString($fallback.Map) -ceq 'Map') 'An unreachable source must fall through to the next one'
    Assert ($fallback.Feed -ceq 'a@always-on does not answer on port 22 (switched off or offline). b@main: the source did not send a price feed.') "Every source's reason must be reported: $($fallback.Feed)"
    Assert ($fallback.None -ceq 'a@always-on does not answer on port 22 (switched off or offline).') "A single source must keep its own reason: $($fallback.None)"
    $feedFirst = & {
        function Invoke-SourceCommand([string]$Source, [string]$Key, [string]$Label) { "AHFEED 1 1700000000 114 forever`nH4sI" }
        Get-PriceFeedFromSource 'a@always-on,b@main' $null
    }
    Assert ($feedFirst -ceq "AHFEED 1 1700000000 114 forever`nH4sI") 'A valid feed from the first source must be returned unchanged'
    $checks += 4

    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $started = Get-Date
    $timedOut = $false
    try { $null = Invoke-Native $powershell @('-NoProfile', '-Command', 'Start-Sleep -Seconds 60') -TimeoutSeconds 2 }
    catch { $timedOut = $_.Exception.Message -like '*did not finish within 2 seconds*' }
    Assert ($timedOut -and ((Get-Date) - $started).TotalSeconds -lt 20) 'A hung native command must be stopped at its timeout'
    $quick = Invoke-Native $powershell @('-NoProfile', '-Command', 'Write-Output done') -TimeoutSeconds 30
    Assert ($quick.Code -eq 0 -and $quick.Output -eq 'done') 'A timeout must not change a command that finishes'
    $checks += 2

    $global:envPath = Join-Path $syncGame 'Interface\.env'
    Write-File $global:envPath $map
    $global:fetchCalls = 0
    $global:fetchFails = $null
    $global:fetched = $grown + "WTF_TEXT_0000003=`"測試`"`n"
    $fetch = {
        $global:fetchCalls++
        if ($global:fetchFails) { throw $global:fetchFails }
        , [Text.UTF8Encoding]::new($false).GetBytes($global:fetched)
    }
    $global:mapAtRestore = $null
    $restoreWithMap = { $global:mapAtRestore = Read-File $global:envPath; & $restore }
    $mapSync = @{ PrivateMapFetch = $fetch; RestoreAction = $restoreWithMap }

    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":5}'
    Commit-Upstream 'settings with a new alias'
    $result = Sync $mapSync
    Assert ($global:fetchCalls -eq 1 -and $result.Restored -and $result.PrivateMap -like 'Updated*') 'A pending restore must fetch the map first'
    Assert ($global:mapAtRestore -eq $global:fetched) 'Restore must run against the fetched map'
    Assert ([Convert]::ToBase64String([IO.File]::ReadAllBytes($global:envPath)) -eq [Convert]::ToBase64String([Text.UTF8Encoding]::new($false).GetBytes($global:fetched))) 'Fetched map bytes changed on disk'
    $backups = @(Get-ChildItem -LiteralPath $state -Filter 'env-*.bak')
    Assert ($backups.Count -eq 1 -and (Read-File $backups[0].FullName) -eq $map) 'Replaced map must be backed up in the private state'
    $checks += 4

    $result = Sync $mapSync
    Assert ($global:fetchCalls -eq 1 -and $null -eq $result.PrivateMap) 'No pending restore must mean no fetch'
    $checks += 1

    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":6}'
    Commit-Upstream 'settings while the source is off'
    $before = Read-File $global:envPath
    $global:fetchFails = 'ssh to source failed: connect to host source port 22: Connection timed out.'
    $result = Sync $mapSync
    Assert ($result.Restored -and $result.PrivateMap -like 'Failed*timed out*') 'An unreachable source must not block the restore'
    Assert ((Read-File $global:envPath) -eq $before) 'A failed fetch must leave the map alone'
    $global:fetchFails = $null
    $checks += 2

    Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":7}'
    Commit-Upstream 'settings from a shrunken map'
    $global:fetched = $map
    $result = Sync $mapSync
    Assert ($result.PrivateMap -like 'Failed*drops or changes 2*' -and (Read-File $global:envPath) -eq $before) 'A map losing aliases must be refused'
    $checks += 1

    function New-FeedText([long]$Snapshot, $Body = $null, $DataHeader = $null) {
        $header = "AHFEED 1 $Snapshot 114 dynamic-forever-us"
        if ($null -ne $Body) { return $header + "`n" + $Body + "`n" }
        $first = if ($DataHeader) { $DataHeader } else { $header }
        $data = [Text.UTF8Encoding]::new($false).GetBytes("-- $first`nAuctionPriceFeedData = {v=1}`n")
        $buffer = New-Object IO.MemoryStream
        $gzip = New-Object IO.Compression.GZipStream ($buffer, [IO.Compression.CompressionMode]::Compress)
        $gzip.Write($data, 0, $data.Length)
        $gzip.Dispose()
        return $header + "`n" + [Convert]::ToBase64String($buffer.ToArray()) + "`n"
    }
    $feedData = Join-Path $syncGame 'Interface\AddOns\AuctionPriceFeed_Data\Data.lua'
    $global:feedText = New-FeedText 1796411081
    $global:feedFails = $null
    $feedSync = @{ PriceFeedFetch = { if ($global:feedFails) { throw $global:feedFails }; $global:feedText } }

    $result = Sync
    Assert ($null -eq $result.PriceFeed -and -not (Test-Path -LiteralPath $feedData)) 'Without a source no price feed may be fetched'
    $result = Sync $feedSync
    Assert ($result.PriceFeed -eq 'Installed house 114 snapshot 2026-12-04 19:04 UTC.') "A new feed must be installed: $($result.PriceFeed)"
    Assert ((Read-File $feedData).StartsWith("-- AHFEED 1 1796411081 114 dynamic-forever-us`n")) 'The installed data must be the decompressed Data.lua'
    Assert ((Read-File (Join-Path (Split-Path $feedData -Parent) 'AuctionPriceFeed_Data.toc')) -ceq $script:PriceFeedToc) 'The data addon needs its TOC'
    Assert ((Sync $feedSync).PriceFeed -eq 'Current.') 'The same snapshot must not be reinstalled'
    $global:feedText = New-FeedText 1796407481
    Assert ((Sync $feedSync).PriceFeed -eq 'Current.') 'An older snapshot must not replace a newer one'
    $checks += 5

    $before = Read-File $feedData
    $global:feedText = New-FeedText 1796414681 'not base64!'
    Assert ((Sync $feedSync).PriceFeed -like 'Failed*not base64*') 'A corrupt feed must be refused'
    $global:feedText = New-FeedText 1796414681 ([Convert]::ToBase64String([byte[]](1, 2, 3)))
    Assert ((Sync $feedSync).PriceFeed -like 'Failed*not gzip*') 'Data that is not gzip must be refused'
    $global:feedText = New-FeedText 1796414681 $null 'AHFEED 1 1 114 dynamic-forever-us'
    Assert ((Sync $feedSync).PriceFeed -like 'Failed*does not match its header*') 'Data from another snapshot must be refused'
    $global:feedText = New-FeedText 1796414681 ''
    Assert ((Sync $feedSync).PriceFeed -like 'Failed*has no data*') 'A feed without data must be refused'
    $global:feedText = 'no price feed is stored.'
    Assert ((Sync $feedSync).PriceFeed -like 'Failed*did not send a price feed*') 'Command output must not pass as a feed'
    $global:feedFails = 'ssh to source failed: no price feed is stored.'
    $result = Sync $feedSync
    Assert ($result.PriceFeed -like 'Failed*no price feed*' -and $result.Resolution) 'A missing feed must not stop the sync'
    Assert ((Read-File $feedData) -ceq $before) 'Refused feeds must leave the installed data alone'
    $global:feedFails = $null
    $global:feedText = New-FeedText 1796414681
    Assert ((Sync $feedSync).PriceFeed -like 'Installed*2026-12-04 20:04 UTC.') 'A newer snapshot must replace the installed one'
    $checks += 8

    $feedArguments = & {
        function Find-ReachableAddress { [Net.IPAddress]::Parse('192.0.2.7') }
        function Find-Tool { 'ssh.exe' }
        function Invoke-Native([string]$Executable, [string[]]$Arguments) { throw ($Arguments -join "`n") }
        try { $null = Get-PriceFeedFromSource 'user@source.invalid' 'C:\keys\wowsync' } catch { $_.Exception.Message }
    }
    $feedArguments = @($feedArguments -split "`n")
    Assert ($feedArguments[-1] -ceq 'price-feed' -and $feedArguments[-2] -ceq 'user@source.invalid') 'The feed must be requested from the source by its label'
    Assert ($feedArguments -ccontains 'C:\keys\wowsync') 'The feed request must use the reading key'
    $checks += 2

    Assert-ConsumerCheckout $git $syncGame
    Write-File (Join-Path $syncGame 'Interface\AddOns\A\a.lua') 'a = "authoring"'
    Invoke-TestGit $syncGame @('commit', '-q', '-am', 'local work')
    $guarded = $false
    try { Assert-ConsumerCheckout $git $syncGame } catch { $guarded = $_.Exception.Message -like '*authoring machine*' }
    Assert $guarded 'Install must refuse a checkout with unpushed commits'
    $result = Sync
    Assert ((Read-File (Join-Path $syncGame 'Interface\AddOns\A\a.lua')) -eq 'a = 2') 'Sync must return to origin'
    Assert ((Invoke-Native $git @('-C', $syncGame, 'branch', '--list', 'sync-backup-*')).Output -match 'sync-backup-') 'Local commits must be kept on a backup branch'
    $checks += 3

    $bootstraps = Join-Path $testRoot 'WoW Addon Backups\game root'
    foreach ($stamp in @('20261101-000000', '20261102-000000', '20261103-000000')) {
        Write-File (Join-Path $state "local-changes-$stamp.patch") 'old patch'
        Write-File (Join-Path $state "env-$stamp.bak") 'old map'
        Write-File (Join-Path $bootstraps "bootstrap-$stamp\Interface\x.lua") 'old interface'
        Invoke-TestGit $syncGame @('branch', "sync-backup-$stamp", 'HEAD')
    }
    Write-File (Join-Path $bootstraps 'manual-20261101\keep.txt') 'hand-made'
    $null = Sync
    foreach ($kind in @(@($state, 'local-changes-*.patch'), @($state, 'env-*.bak'), @($bootstraps, 'bootstrap-*'))) {
        $left = @(Get-ChildItem -LiteralPath $kind[0] -Filter $kind[1] | Sort-Object Name)
        Assert ($left.Count -eq 2 -and $left[0].Name -notmatch '20261101') "Only the 2 newest $($kind[1]) must be kept"
    }
    $branches = @((Invoke-Native $git @('-C', $syncGame, 'for-each-ref', '--format=%(refname:short)', 'refs/heads/sync-backup-*')).Output -split '\r?\n' | Where-Object { $_ })
    Assert ($branches.Count -eq 2 -and ($branches -join ' ') -notmatch '2026110[12]') 'Only the 2 newest sync-backup branches must be kept'
    Assert (Test-Path -LiteralPath (Join-Path $bootstraps 'manual-20261101\keep.txt')) 'A hand-made backup must not be pruned'
    $checks += 5

    Invoke-TestGit $syncGame @('remote', 'set-url', 'origin', (Join-Path $testRoot 'missing remote'))
    $global:sleeps = @()
    $result = Sync @{ FetchAttempts = 2 }
    Assert (-not $result.Fetched -and ($result.Problems -join ' ') -match 'Fetch failed' -and $global:sleeps.Count -eq 1) 'Offline fetch must retry then continue'
    Assert ($result.Resolution -eq '3840x2160') 'Offline sync must still fit the resolution'
    $checks += 2

    Remove-Item -LiteralPath $configPath
    $result = Sync
    Assert (($result.Problems -join ' ') -match 'Config\.wtf is missing') 'Missing Config.wtf must be reported, not thrown'
    $checks += 1

    $fakeRoot = Join-Path $testRoot 'restore root'
    $uvLog = Join-Path $testRoot 'uv calls.txt'
    $fakeUv = Join-Path $testRoot 'fake uv.cmd'
    Write-File $fakeUv "@echo %~1 %~2 %~3>>`"$uvLog`"`r`n@if `"%~2`"==`"find`" if exist `"$testRoot\python ready`" exit /b 0`r`n@if `"%~2`"==`"find`" exit /b 2`r`n@if `"%~2`"==`"install`" echo.>`"$testRoot\python ready`"`r`n@exit /b 0`r`n"
    $fakeWatcher = Join-Path $fakeRoot 'Interface\watch_wtf_settings.ps1'
    Write-File $fakeWatcher "param(`$Mode, `$UvPath)`nif (`$env:FAKE_RESTORE_FAIL) { throw 'Settings helper failed; inspect local settings and retry. Mapped account or character folder is missing.' }`nWrite-Output ('Restored 3 settings targets via ' + (Split-Path `$UvPath -Leaf))`n"
    $message = Invoke-DefaultRestore $fakeRoot $fakeUv
    Assert ($message -eq 'Restored 3 settings targets via fake uv.cmd') "Restore success output wrong: $message"
    $calls = @(Get-Content -LiteralPath $uvLog)
    Assert ($calls.Count -eq 2 -and $calls[1] -like 'python install 3.13*') 'Missing Python must be installed once through uv'
    $null = Invoke-DefaultRestore $fakeRoot $fakeUv
    Assert (@(Get-Content -LiteralPath $uvLog).Count -eq 3) 'An installed Python must not be reinstalled'
    $env:FAKE_RESTORE_FAIL = '1'
    $reason = $null
    try { Invoke-DefaultRestore $fakeRoot $fakeUv | Out-Null } catch { $reason = $_.Exception.Message } finally { $env:FAKE_RESTORE_FAIL = $null }
    Assert ($reason -eq 'Settings helper failed; inspect local settings and retry. Mapped account or character folder is missing.') "Restore failure reason lost: $reason"
    Assert ((Get-ResolutionHint 'No uv-managed Python 3.13 or newer was found') -like 'Run: uv python install*') 'Python hint missing'
    $checks += 5

    $global:taskCalls = @()
    $register = { $global:taskCalls += 'register' }
    $unregister = { $global:taskCalls += 'unregister' }
    Assert ((Set-SyncTask $syncGame 'Off' $register $unregister) -eq 'removed' -and ($global:taskCalls -join ',') -eq 'unregister') 'AutoUpdate Off must only remove the task'
    $global:taskCalls = @()
    Assert ((Set-SyncTask $syncGame 'On' $register $unregister) -eq 'registered' -and ($global:taskCalls -join ',') -eq 'register') 'AutoUpdate On must register the task'
    Assert ((Set-SyncTask $syncGame '' $register $unregister) -eq 'registered') 'Omitted AutoUpdate must register as today'
    $checks += 3

    $keepGame = Join-Path $testRoot 'WoW\keep game'
    Write-File (Join-Path $keepGame 'Wow.exe') ''
    Write-File (Join-Path $keepGame 'Interface\AddOns\Mine\m.lua') 'mine'
    Write-File (Join-Path $keepGame 'Interface\AddOns\A\old.lua') 'theirs'
    Initialize-Checkout $git $keepGame $upstream { $false } (Join-Path $gitData 'keep') 'Keep'
    $keepBackup = @(Get-ChildItem -LiteralPath (Join-Path $testRoot 'WoW Addon Backups\keep game') -Directory -Filter 'bootstrap-*')[0].FullName
    Assert ((Read-File (Join-Path $keepGame 'Interface\AddOns\Mine\m.lua')) -eq 'mine') 'Keep must move a non-repository add-on back'
    Assert (-not (Test-Path -LiteralPath (Join-Path $keepBackup 'Interface\AddOns\Mine'))) 'A kept add-on must leave the backup'
    Assert ((Test-Path -LiteralPath (Join-Path $keepGame 'Interface\AddOns\A\a.lua')) -and -not (Test-Path -LiteralPath (Join-Path $keepGame 'Interface\AddOns\A\old.lua'))) 'The repository add-on must win a name clash'
    Assert ((Read-File (Join-Path $keepBackup 'Interface\AddOns\A\old.lua')) -eq 'theirs') 'The clashing copy must stay in the backup'

    $previous = Join-Path $testRoot 'kept previous'
    $target = Join-Path $testRoot 'kept target'
    Write-File (Join-Path $previous 'One\1.lua') '1'
    Write-File (Join-Path $previous 'Two\2.lua') '2'
    [IO.Directory]::CreateDirectory($target) | Out-Null
    $lock = Start-DirectoryLock (Join-Path $previous 'Two')
    $failed = $false
    try { Restore-KeptAddOns $previous $target | Out-Null } catch { $failed = $true } finally { Stop-DirectoryLock $lock }
    Assert ($failed -and (Test-Path -LiteralPath (Join-Path $previous 'One\1.lua')) -and -not (Test-Path -LiteralPath (Join-Path $target 'One'))) 'A failed move-back must return already-moved add-ons to the backup'

    Write-File (Join-Path $syncGame 'Interface\AddOns\Theirs\t.lua') 'theirs'
    Write-File (Join-Path $syncGame 'Interface\AddOns\AuctionPriceFeed_Data\Data.lua') 'feed'
    Write-File (Join-Path $syncGame 'Interface\AddOns\A\media\m.tga') 'media'
    Write-File (Join-Path $syncGame 'Interface\AddOns\readme.txt') 'readme'
    $cjk = [string][char]0x6E2C + [char]0x8A66
    Write-File (Join-Path $syncGame "Interface\AddOns\$cjk\t.lua") 'cjk'
    Write-File (Join-Path $syncGame 'Interface\AddOns\OnlyLocal\x.local.lua') 'ignored'
    Write-File (Join-Path $syncGame 'Interface\AddOns\Theirs\x.local.lua') 'ignored beside real files'
    $removed = Remove-UntrackedAddOns $git $syncGame
    Assert (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\OnlyLocal\x.local.lua')) 'Replace must keep a folder holding only ignored files'
    Assert ((Read-File (Join-Path $removed 'Theirs\x.local.lua')) -eq 'ignored beside real files') 'Replace must still move a folder that holds untracked files'
    Assert ((Split-Path $removed -Leaf) -like 'removed-addons-*' -and (Read-File (Join-Path $removed 'Theirs\t.lua')) -eq 'theirs') 'Replace must back up an untracked add-on'
    Assert (-not (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Theirs'))) 'Replace must remove the untracked add-on'
    Assert ((Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\AuctionPriceFeed_Data\Data.lua')) -and (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\A\a.lua'))) 'Replace must keep ignored and tracked add-ons'
    Assert ((Read-File (Join-Path $removed "$cjk\t.lua")) -eq 'cjk') 'Replace must move a non-ASCII add-on folder'
    Assert ((Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\A\media\m.tga')) -and -not (Test-Path -LiteralPath (Join-Path $removed 'A'))) 'Replace must leave untracked files inside a tracked add-on'
    Assert ((Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\readme.txt')) -and -not (Test-Path -LiteralPath (Join-Path $removed 'readme.txt'))) 'Replace must leave untracked files directly under AddOns'
    Assert ($null -eq (Remove-UntrackedAddOns $git $syncGame)) 'A second Replace has nothing to move'

    Write-File (Join-Path $syncGame 'Interface\AddOns\Z1\z.lua') 'z1'
    Write-File (Join-Path $syncGame 'Interface\AddOns\Z2\z.lua') 'z2'
    $lock = Start-DirectoryLock (Join-Path $syncGame 'Interface\AddOns\Z2')
    $partial = ''
    try { Remove-UntrackedAddOns $git $syncGame | Out-Null } catch { $partial = $_.Exception.Message } finally { Stop-DirectoryLock $lock }
    Assert ($partial -like '*Z2*' -and $partial -like '*nothing was moved*') "A failed Replace must name the locked folder and say nothing was moved: $partial"
    Assert ((Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Z1\z.lua')) -and (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Z2\z.lua'))) 'A failed Replace must leave every add-on in AddOns'
    Assert (@(Get-ChildItem -LiteralPath (Get-AddonBackupRoot $syncGame) -Directory -Filter 'removed-addons-*' -ErrorAction SilentlyContinue | Where-Object { @(Get-ChildItem -LiteralPath $_.FullName -Force).Count -eq 0 }).Count -eq 0) 'A failed Replace must not leave an empty removed-addons folder'
    Remove-UntrackedAddOns $git $syncGame | Out-Null
    $checks += 1

    Get-ChildItem -LiteralPath (Get-AddonBackupRoot $syncGame) -Directory -Filter 'removed-addons-*' | Remove-Item -Recurse -Force
    foreach ($zone in 'Z1', 'Z2', 'Z3') { Write-File (Join-Path $syncGame "Interface\AddOns\$zone\z.lua") $zone }
    $rollbackMessage = ''
    & {
        function Move-PathAtomic([string]$Source, [string]$Destination) {
            if ($Source -like '*\Interface\AddOns\Z3') { throw 'Z3 is locked' }
            if ($Destination -like '*\Interface\AddOns\Z2') { throw 'Z2 cannot move back' }
            [IO.Directory]::Move($Source, $Destination)
        }
        try { Move-AddOnFolders $syncGame @('Z1', 'Z2', 'Z3') 'removed-addons-' | Out-Null } catch { $global:rollbackMessage =$_.Exception.Message }
    }
    $strandedBackup = @(Get-ChildItem -LiteralPath (Get-AddonBackupRoot $syncGame) -Directory -Filter 'removed-addons-*' | Sort-Object Name -Descending)[0]
    Assert (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Z1\z.lua')) 'A failed rollback must still put back every folder that can go back'
    Assert (Test-Path -LiteralPath (Join-Path $strandedBackup.FullName 'Z2\z.lua')) 'A folder that cannot go back must stay in the backup'
    Assert ($rollbackMessage -like '*Z3*' -and $rollbackMessage -like '*Z3 is locked*' -and $rollbackMessage -like '*Z2*' -and $rollbackMessage -like '*removed-addons-*' -and $rollbackMessage -like '*by hand*') "A failed rollback must name the failed folder, its reason, what stayed and where: $rollbackMessage"
    Remove-Item -LiteralPath $strandedBackup.FullName -Recurse -Force
    Remove-Item -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Z1'), (Join-Path $syncGame 'Interface\AddOns\Z3') -Recurse -Force
    $checks += 3

    $keepPrevious = Join-Path $testRoot 'rollback previous'
    $keepTarget = Join-Path $testRoot 'rollback target'
    foreach ($zone in 'K1', 'K2', 'K3') { Write-File (Join-Path $keepPrevious "$zone\k.lua") $zone }
    [IO.Directory]::CreateDirectory($keepTarget) | Out-Null
    $keepMessage = ''
    $global:keepStranded = New-Object Collections.Generic.List[string]
    & {
        function Move-PathAtomic([string]$Source, [string]$Destination) {
            if ($Source -like '*\rollback previous\K3') { throw 'K3 is locked' }
            if ($Destination -like '*\rollback previous\K2') { throw 'K2 cannot move back' }
            [IO.Directory]::Move($Source, $Destination)
        }
        try { Restore-KeptAddOns $keepPrevious $keepTarget $global:keepStranded | Out-Null } catch { $global:keepMessage =$_.Exception.Message }
    }
    Assert (Test-Path -LiteralPath (Join-Path $keepPrevious 'K1\k.lua')) 'A failed Keep rollback must still put back every folder that can go back'
    Assert (Test-Path -LiteralPath (Join-Path $keepTarget 'K2\k.lua')) 'A Keep folder that cannot go back must stay where it is'
    Assert ($keepMessage -like '*K3 is locked*' -and $global:keepStranded.Count -eq 1 -and $global:keepStranded[0] -eq 'K2') "A failed Keep rollback must rethrow the original failure and list the folder that stayed: $keepMessage"
    $checks += 3

    $backupRoot = Get-AddonBackupRoot $syncGame
    foreach ($stamp in '20260101-000000', '20260102-000000', '20260103-000000') { [IO.Directory]::CreateDirectory((Join-Path $backupRoot "removed-addons-$stamp")) | Out-Null }
    Remove-OldSyncBackups $git $syncGame $state
    Assert (@(Get-ChildItem -LiteralPath $backupRoot -Directory -Filter 'removed-addons-*').Count -eq 2) 'Removed-add-on backups must be pruned to two'

    $mutexName = 'Local\WoWSync-' + (Get-InstallationId $syncGame)
    $held = Join-Path $testRoot 'mutex.held'
    $release = Join-Path $testRoot 'mutex.release'
    $holder = Start-Job -ArgumentList $mutexName, $held, $release -ScriptBlock {
        param($Name, $Held, $Release)
        $m = New-Object Threading.Mutex($false, $Name)
        [void]$m.WaitOne()
        New-Item -ItemType File -Path $Held | Out-Null
        while (-not (Test-Path -LiteralPath $Release)) { Start-Sleep -Milliseconds 100 }
        $m.ReleaseMutex()
    }
    while (-not (Test-Path -LiteralPath $held)) { Start-Sleep -Milliseconds 100 }
    $AutoUpdate = 'Off'
    $message = ''
    try { Install-Sync $syncGame } catch { $message = $_.Exception.Message } finally { New-Item -ItemType File -Path $release | Out-Null; Wait-Job $holder | Out-Null; Remove-Job $holder }
    Assert ($message -like '*A sign-in sync is running for this game folder; wait for it to finish, then run the wizard again.*') 'Install must refuse while a sign-in sync holds the mutex'
    $checks += 13

    Invoke-TestGit $syncGame @('remote', 'set-url', 'origin', $upstream)
    $inRepoScript = Join-Path $syncGame 'Interface\sync_from_github.ps1'
    $global:probeResult = $null
    $global:orphanDir = Join-Path $syncGame 'Interface\AddOns\Dropped'
    Write-File (Join-Path $orphanDir 'd.lua') 'dropped'
    $AutoUpdate = 'Off'
    $Settings = 'Off'
    $AddOns = 'Replace'
    $runningHead = (Invoke-Native $git @('-C', $syncGame, 'rev-parse', 'HEAD')).Output
    $global:runningMessage = ''
    & {
        function Test-InstallationRunning([string]$Root) { return $true }
        try { Install-Sync $syncGame { param($Arguments) 0 } } catch { $global:runningMessage = $_.Exception.Message }
    }
    $message = $global:runningMessage
    Assert ($message -like '*Close WoW before installing. Nothing was changed.*') "Install on an existing checkout must refuse while WoW runs: $message"
    Assert ((Invoke-Native $git @('-C', $syncGame, 'rev-parse', 'HEAD')).Output -eq $runningHead -and (Test-Path -LiteralPath (Join-Path $orphanDir 'd.lua'))) 'A refused Install must change nothing'
    $checks += 2
    $failedReinvoke = { param($Arguments) 1 }
    $message = ''
    try { Install-Sync $syncGame $failedReinvoke } catch { $message = $_.Exception.Message }
    Assert ($message -like '*checked-out sync script failed*') "The test must reach the re-invocation: $message"
    Assert (Test-Path -LiteralPath (Join-Path $orphanDir 'd.lua')) 'The downloaded copy must not move add-ons before the checked-out copy takes over'
    $checks += 2

    & {
        . $inRepoScript
        $AutoUpdate = 'Off'
        $Settings = 'Off'
        $AddOns = 'Keep'
        function Invoke-WowSync {
            param([string]$Root, [string]$StateDirectory, [string]$Git, [string]$Uv, [string]$ResolutionOverride, [string]$Settings, [string]$EnvSource, [string]$EnvSourceKey)
            $name = 'Local\WoWSync-' + (Get-InstallationId $Root)
            $global:probeResult = Start-Job -ArgumentList $name -ScriptBlock {
                param($Name)
                $m = New-Object Threading.Mutex($false, $Name)
                $got = $m.WaitOne(0)
                if ($got) { $m.ReleaseMutex() }
                $got
            } | Wait-Job | Receive-Job
            return [pscustomobject]@{ Problems = @() }
        }
        Install-Sync $syncGame
    } 6>$null
    Assert ($global:probeResult -eq $false) 'The checked-out copy must hold the sync mutex through the first sync of Install'
    $checks += 1

    $stateFolder = Get-StateDirectory $syncGame
    $reenableCurrent = (Invoke-Native $git @('-C', $syncGame, 'rev-parse', 'HEAD:Interface/Settings/WTF')).Output.Trim()
    Save-SyncState $stateFolder (Update-SyncState (Read-SyncState $stateFolder) @{ settings = 'Off'; restoredTree = $reenableCurrent })
    Write-File (Join-Path $syncGame 'Interface\.env') "WTF_MAP_VERSION=1`n"
    Write-File (Join-Path $syncGame 'WTF\Config.wtf') "SET gxWindowedResolution `"3840x2160`"`r`n"
    $global:restoreCalls = 0
    $Settings = 'On'
    $AutoUpdate = 'Off'
    & {
        $realSync = Get-Command Invoke-WowSync -CommandType Function
        function Invoke-WowSync {
            param([string]$Root, [string]$StateDirectory, [string]$Git, [string]$Uv, [string]$ResolutionOverride, [string]$Settings, [string]$EnvSource, [string]$EnvSourceKey)
            & $realSync -Root $Root -StateDirectory $StateDirectory -Git $Git -Uv 'uv.exe' -ResolutionOverride $ResolutionOverride -Settings $Settings `
                -OwnerProbe { $true } -ProcessProbe { $false } -SleepAction $sleep -RestoreAction $restore -DisplayProbe { '3840x2160' } -FetchAttempts 1
        }
        Complete-Install $syncGame $git 3>$null
    }
    Assert ($global:restoreCalls -eq 1) "Turning settings back on must restore the current bundle even when its tree was restored before (restore ran $($global:restoreCalls) times)"
    Assert ((Read-SyncState $stateFolder).settings -eq 'InSync') 'Complete-Install must store the re-enabled choice, with On normalised to InSync'
    $checks += 2

    Write-File (Join-Path $upstream 'Interface\AddOns\Mine\m.lua') 'repository'
    Commit-Upstream 'ships Mine'
    Invoke-TestGit $syncGame @('fetch', '-q', 'origin')
    Write-File (Join-Path $syncGame 'Interface\AddOns\Mine\m.lua') 'mine'
    Write-File (Join-Path $syncGame 'Interface\AddOns\Mine\extra.lua') 'extra'
    $collisionLog = Update-Checkout $git $syncGame 'refs/remotes/origin/main' (Get-StateDirectory $syncGame) 6>&1 | Out-String -Width 4096
    $mineBackups = @(Get-ChildItem -LiteralPath (Get-AddonBackupRoot $syncGame) -Directory -Filter 'replaced-addons-*' | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'Mine\m.lua') })
    Assert ((Read-File (Join-Path $syncGame 'Interface\AddOns\Mine\m.lua')) -eq 'repository' -and -not (Test-Path -LiteralPath (Join-Path $syncGame 'Interface\AddOns\Mine\extra.lua'))) 'A shipped add-on must replace the kept folder of the same name, not mix with it'
    Assert ($mineBackups.Count -eq 1 -and (Read-File (Join-Path $mineBackups[0].FullName 'Mine\m.lua')) -eq 'mine' -and (Read-File (Join-Path $mineBackups[0].FullName 'Mine\extra.lua')) -eq 'extra') 'The kept copy must be found whole in replaced-addons before the checkout'
    Assert ($collisionLog -like '*Kept add-on Mine is now shipped by the repository; your copy was moved to *') "The collision must be logged: $collisionLog"
    $checks += 3

    Write-File (Join-Path $syncGame 'Interface\AddOns\Z1\z.lua') 'z1 mine'
    Write-File (Join-Path $syncGame 'Interface\AddOns\Z2\z.lua') 'z2 mine'
    Write-File (Join-Path $upstream 'Interface\AddOns\Z1\z.lua') 'z1 repository'
    Write-File (Join-Path $upstream 'Interface\AddOns\Z2\z.lua') 'z2 repository'
    Commit-Upstream 'ships Z1 and Z2'
    Invoke-TestGit $syncGame @('fetch', '-q', 'origin')
    $headBefore = (Invoke-Native $git @('-C', $syncGame, 'rev-parse', 'HEAD')).Output.Trim()
    $lock = Start-DirectoryLock (Join-Path $syncGame 'Interface\AddOns\Z2')
    $collisionFailure = ''
    try { Update-Checkout $git $syncGame 'refs/remotes/origin/main' (Get-StateDirectory $syncGame) 6>&1 | Out-Null } catch { $collisionFailure = $_.Exception.Message } finally { Stop-DirectoryLock $lock }
    Assert ($collisionFailure -like '*Z2*') "A locked colliding add-on must fail the checkout: $collisionFailure"
    Assert ((Read-File (Join-Path $syncGame 'Interface\AddOns\Z1\z.lua')) -eq 'z1 mine' -and (Read-File (Join-Path $syncGame 'Interface\AddOns\Z2\z.lua')) -eq 'z2 mine') 'A failed collision move must leave every kept add-on in place'
    Assert ((Invoke-Native $git @('-C', $syncGame, 'rev-parse', 'HEAD')).Output.Trim() -eq $headBefore) 'A failed collision move must stop before the checkout'
    Update-Checkout $git $syncGame 'refs/remotes/origin/main' (Get-StateDirectory $syncGame) 6>&1 | Out-Null
    Assert ((Read-File (Join-Path $syncGame 'Interface\AddOns\Z1\z.lua')) -eq 'z1 repository') 'Once the lock is gone the same collision must resolve'
    $checks += 4

    $backupRoot = Get-AddonBackupRoot $syncGame
    Get-ChildItem -LiteralPath $backupRoot -Directory -Filter 'removed-addons-*' | Remove-Item -Recurse -Force
    Write-File (Join-Path $backupRoot 'removed-addons-20260101-000000\Theirs\t.lua') 'replace backup'
    $collisionBackups = @(Get-ChildItem -LiteralPath $backupRoot -Directory -Filter 'replaced-addons-*')
    Assert ($collisionBackups.Count -ge 1 -and @(Get-ChildItem -LiteralPath $backupRoot -Directory -Filter 'removed-addons-*').Count -eq 1) 'Collision backups must not share the Replace backup prefix'
    foreach ($stamp in '20260102-000000', '20260103-000000') { Write-File (Join-Path $backupRoot "replaced-addons-$stamp\Extra\e.lua") 'collision' }
    Remove-OldSyncBackups $git $syncGame $state
    Assert ((Read-File (Join-Path $backupRoot 'removed-addons-20260101-000000\Theirs\t.lua')) -eq 'replace backup') 'Collision backups must never prune a Replace backup'
    Assert (@(Get-ChildItem -LiteralPath $backupRoot -Directory -Filter 'replaced-addons-*').Count -eq 2) 'Collision backups must be pruned to two among themselves'
    $checks += 3

    $stubScript = '[CmdletBinding()]' + "`n" + 'param([string]$Mode, [string]$GameRoot, [string]$Branch, [string]$Resolution, [string]$EnvSource, [string]$EnvSourceKey, [string]$AddOns, [string]$Settings, [string]$AutoUpdate, [string]$Repository)' + "`n" + 'Write-Host ''Needs attention: stub child line''' + "`n" + 'exit 0' + "`n"
    Write-File (Join-Path $upstream 'Interface\sync_from_github.ps1') $stubScript
    Commit-Upstream 'stub script'
    Invoke-TestGit $syncGame @('fetch', '-q', 'origin')
    $AutoUpdate = 'Off'
    $Settings = 'Off'
    $AddOns = 'Keep'
    $transcript = Join-Path $testRoot 'reinvoke.transcript'
    Start-Transcript -LiteralPath $transcript | Out-Null
    try { Install-Sync $syncGame 6>&1 | Out-Null } finally { Stop-Transcript | Out-Null }
    Assert ((Get-Content -LiteralPath $transcript -Raw) -like '*Needs attention: stub child line*') 'Install from a downloaded copy must show the checked-out copy output to the player'
    $checks += 1
} finally {
    # Install-Sync and Complete-Install write the real per-user state folder of the temporary game root.
    $installedState = Get-StateDirectory $syncGame
    if (Test-Path -LiteralPath $installedState) { Remove-Item -LiteralPath $installedState -Recurse -Force }
    $resolved = [IO.Path]::GetFullPath($testRoot)
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $resolved.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Test cleanup escaped the temporary directory.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}
Assert (-not (Test-Path -LiteralPath (Get-StateDirectory $syncGame))) 'The sync tests must not leave a state folder in the real profile'
Write-Output "$checks sync checks passed."
