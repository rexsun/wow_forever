# Console install wizard for WoW: Forever. Started with `irm <url> | iex`, so it has no param block and never calls
# `exit` (that would close the player's PowerShell window); every file change is delegated to sync_from_github.ps1.
$script:WizardSourceBase = 'https://raw.githubusercontent.com/rexsun/wow_forever/main'
$script:ReadAnswer = { param($Prompt) Read-Host $Prompt }

function Read-Choice([string]$Prompt, [string[]]$Options, [int]$Default) {
    while ($true) {
        Write-Host $Prompt
        for ($i = 0; $i -lt $Options.Count; $i++) { Write-Host ('  {0}) {1}' -f ($i + 1), $Options[$i]) }
        $answer = ([string](& $script:ReadAnswer "Choose 1-$($Options.Count) [$Default]")).Trim()
        if (-not $answer) { return $Default }
        $number = 0
        if ([int]::TryParse($answer, [ref]$number) -and $number -ge 1 -and $number -le $Options.Count) { return $number }
        Write-Host "Please answer with a number from 1 to $($Options.Count)."
    }
}

function Read-YesNo([string]$Prompt, [bool]$Default) {
    $hint = if ($Default) { 'Y/n' } else { 'y/N' }
    while ($true) {
        $answer = ([string](& $script:ReadAnswer "$Prompt [$hint]")).Trim().ToLowerInvariant()
        if (-not $answer) { return $Default }
        if ($answer -in 'y', 'yes') { return $true }
        if ($answer -in 'n', 'no') { return $false }
        Write-Host 'Please answer y or n.'
    }
}

function Get-BattleNetGameRoots([string]$ProductDbPath) {
    if (-not (Test-Path -LiteralPath $ProductDbPath -PathType Leaf)) { return @() }
    try { $text = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($ProductDbPath)) } catch { return @() }
    $found = New-Object Collections.Generic.List[string]
    foreach ($match in [regex]::Matches($text, '[A-Za-z]:[\\/][^\x00-\x1f"]{0,200}?World of Warcraft')) {
        $root = $match.Value.Replace('/', '\') + '\_forever_'
        if (-not $found.Contains($root)) { $found.Add($root) }
    }
    return $found.ToArray()
}

function Test-ForeverGameRoot([string]$Path) {
    try {
        if (-not [IO.File]::Exists((Join-Path $Path 'Wow.exe'))) { return $false }
        $flavor = Join-Path $Path '.flavor.info'
        if (-not [IO.File]::Exists($flavor)) { return $false }
        return @([IO.File]::ReadAllLines($flavor) | Where-Object { $_.Trim() -eq 'wowf' }).Count -gt 0
    } catch { return $false }
}

function Get-FixedDriveRoots() {
    return @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object { $_.RootDirectory.FullName })
}

function Find-ForeverFolders([string[]]$Roots, [scriptblock]$OnProgress) {
    $skipped = @('Windows', '$Recycle.Bin', 'System Volume Information')
    $found = New-Object Collections.Generic.List[string]
    foreach ($root in $Roots) {
        if ($OnProgress) { & $OnProgress $root }
        $queue = New-Object Collections.Generic.Queue[string]
        $queue.Enqueue($root)
        while ($queue.Count -gt 0) {
            $folder = $queue.Dequeue()
            try { $children = [IO.Directory]::GetDirectories($folder) } catch { continue }
            foreach ($child in $children) {
                $name = [IO.Path]::GetFileName($child)
                try { if (([IO.File]::GetAttributes($child) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { continue } } catch { continue }
                if ($skipped -contains $name) { continue }
                if ($name -ieq '_forever_' -and [IO.Directory]::Exists((Join-Path $child 'Interface')) -and
                    [IO.Directory]::Exists((Join-Path $child 'Fonts')) -and [IO.File]::Exists((Join-Path $child 'Wow.exe'))) {
                    $found.Add($child)
                    continue
                }
                $queue.Enqueue($child)
            }
        }
    }
    return $found.ToArray()
}

function Find-GameRootCandidates([string]$ScriptRoot, [string]$ProductDbPath,
    [string]$DefaultRoot = 'C:\Program Files (x86)\World of Warcraft\_forever_',
    [scriptblock]$ScanRoots = { Get-FixedDriveRoots }, [scriptblock]$OnProgress) {
    $fast = @(Get-BattleNetGameRoots $ProductDbPath)
    if ($ScriptRoot -and $ScriptRoot.TrimEnd('\') -match '\\_forever_\\Interface$') { $fast += Split-Path $ScriptRoot.TrimEnd('\') -Parent }
    $fast += $DefaultRoot
    $valid = @($fast | Where-Object { Test-ForeverGameRoot $_ } | Select-Object -Unique)
    if ($valid.Count -gt 0) { return $valid }
    Write-Host 'Searching your disks for WoW: Forever; this can take a few minutes.'
    return @(Find-ForeverFolders @(& $ScanRoots) $OnProgress | Where-Object { Test-ForeverGameRoot $_ } | Select-Object -Unique)
}

function Select-GameRoot([string[]]$Candidates) {
    $candidates = @($Candidates)
    $options = $candidates + @('Type another folder', 'Quit')
    $choice = if ($candidates.Count -gt 0) { Read-Choice 'Which WoW: Forever folder should be installed into?' $options 1 } else { $candidates.Count + 1 }
    if ($choice -le $candidates.Count) { return $candidates[$choice - 1] }
    if ($choice -gt $candidates.Count + 1) { return $null }
    while ($true) {
        $typed = ([string](& $script:ReadAnswer 'Folder that contains Wow.exe (blank to quit)')).Trim().Trim('"')
        if (-not $typed) { return $null }
        try {
            $full = [IO.Path]::GetFullPath($typed).TrimEnd('\')
            if (Test-ForeverGameRoot $full) { return $full }
        } catch { }
        Write-Host "$typed is not a WoW: Forever installation (it needs Wow.exe and a wowf .flavor.info)."
    }
}

function Read-AccountFolder([string]$GameRoot) {
    $accounts = Join-Path $GameRoot 'WTF\Account'
    if (-not (Test-Path -LiteralPath $accounts -PathType Container)) { return $null }
    $names = @(Get-ChildItem -LiteralPath $accounts -Directory | Where-Object { $_.Name -ne 'SavedVariables' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'SavedVariables') -PathType Container) } | Sort-Object Name | ForEach-Object Name)
    if ($names.Count -eq 0) { return $null }
    if ($names.Count -eq 1) { return $names[0] }
    return $names[(Read-Choice 'Which account should receive the settings?' $names 1) - 1]
}

function Read-ResolutionChoice([string]$Detected) {
    $sizes = @(Get-SupportedResolutions)
    $default = [array]::IndexOf($sizes, $Detected) + 1
    if ($default -lt 1) { $default = $sizes.Count + 1 }
    $choice = Read-Choice "Screen resolution (detected $Detected)" ($sizes + @('Other')) $default
    if ($choice -le $sizes.Count) { return $sizes[$choice - 1] }
    Write-Host 'your screen resolution is not yet supported, may have issues'
    return 'Auto'
}

function Test-DefaultSettingsPublished([string]$SourceBase) {
    $relative = 'Interface/Settings/public-map.env'
    if ($SourceBase -notmatch '^https?://') { return [bool](Test-Path -LiteralPath (Join-Path $SourceBase $relative.Replace('/', '\')) -PathType Leaf) }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        return (Invoke-WebRequest -UseBasicParsing -Method Head -Uri ($SourceBase.TrimEnd('/') + '/' + $relative)).StatusCode -eq 200
    } catch { return $false }
}

function Get-WizardAnswers([string]$GameRoot, [string]$DetectedResolution, [scriptblock]$PublishedProbe = { $true }) {
    $notes = New-Object Collections.Generic.List[string]
    $addOns = if ((Read-Choice 'Delete the add-ons already installed? They are moved to a backup folder.' @('Yes', 'No') 1) -eq 1) { 'Replace' } else { 'Keep' }
    $settings = 'Off'
    $account = $null
    $owner = $false
    if (Read-YesNo 'Adopt the default settings from GitHub? No leaves your WTF settings untouched.' $false) {
        $settings = 'On'
        $storedState = Read-SyncState (Get-StateDirectory $GameRoot)
        $storedSource = Get-StateValue $storedState 'envSource'
        $owner = [bool](Test-OwnerMachine $GameRoot $storedSource (Get-StateValue $storedState 'settingsRole'))
        if (-not $owner -and -not [bool](& $PublishedProbe)) {
            $settings = 'Off'
            Write-Host 'The default settings are not published yet; continuing without them.'
        } elseif (-not $owner) {
            $account = Read-AccountFolder $GameRoot
            if (-not $account) {
                $settings = 'Off'
                $notes.Add('No account folder in WTF yet: start WoW, log in once, enter the world and log out, then run this wizard again to adopt the default settings; your WTF settings were left untouched.')
            }
        }
    }
    $resolution = if ($settings -eq 'On') { Read-ResolutionChoice $DetectedResolution } else { $null }
    $autoUpdate = if ((Read-Choice 'Update automatically from GitHub at every sign-in?' @('On', 'Off') 1) -eq 1) { 'On' } else { 'Off' }
    if ($settings -eq 'On') {
        $settings = 'SelfHosted'
        if ($autoUpdate -eq 'On') {
            $options = @('in-sync: apply the defaults again whenever GitHub changes them, replacing your own tweaks',
                'self-hosted: apply the defaults once, then keep your own changes')
            if ((Read-Choice 'Keep your settings in sync with GitHub?' $options $(if ($owner) { 1 } else { 2 })) -eq 1) { $settings = 'InSync' }
        }
        Write-Host $(if ($settings -eq 'InSync') { 'The size you picked is applied at every sign-in; run this wizard again to change it.' }
            else { 'The size you picked is applied now. Running this wizard again and answering Yes to the default settings applies the defaults again over your own changes; answer No to keep your own settings, and change the resolution in the game then.' })
        if ($owner) {
            $accounts = Join-Path $GameRoot 'WTF\Account'
            if (-not (Test-Path -LiteralPath $accounts -PathType Container) -or @(Get-ChildItem -LiteralPath $accounts -Directory).Count -eq 0) {
                $notes.Add($(if ($autoUpdate -eq 'On') { 'No account folder in WTF yet: start WoW, log in once and exit; the settings are applied at your next Windows sign-in.' }
                    else { 'No account folder in WTF yet: start WoW, log in once and exit, then run this wizard again.' }))
            }
        }
    }
    return [pscustomobject]@{
        AddOns = $addOns; Settings = $settings; SettingsAccount = $account; Resolution = $resolution; AutoUpdate = $autoUpdate
        Notes = $notes.ToArray()
    }
}

function Get-InstallArguments([string]$ScriptPath, [string]$GameRoot, $Answers) {
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath, '-Mode', 'Install', '-GameRoot', $GameRoot,
        '-AddOns', $Answers.AddOns, '-AutoUpdate', $Answers.AutoUpdate, '-Settings', $Answers.Settings)
    if ($Answers.SettingsAccount) { $arguments += @('-SettingsAccount', $Answers.SettingsAccount) }
    if ($Answers.Resolution) { $arguments += @('-Resolution', $Answers.Resolution) }
    return $arguments
}

function Grant-GameRootAccess([string]$GameRoot, [scriptblock]$RunElevated = {
        param($Root, $User) (Start-Process icacls.exe -Verb RunAs -Wait -PassThru -ArgumentList ('"{0}" /grant "{1}:(OI)(CI)M"' -f $Root, $User)).ExitCode }) {
    if (Test-DirectoryWritable $GameRoot) { return $true }
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $manual = 'icacls "{0}" /grant "{1}:(OI)(CI)M"' -f $GameRoot, $user
    Write-Host "Your account cannot write to $GameRoot. Windows will ask for administrator approval once, to give your account Modify permission on that folder only."
    if (-not (Read-YesNo 'Grant that permission now?' $true)) {
        Write-Host "To do it yourself, run this in an administrator PowerShell: $manual"
        $script:GrantDeclined = $true
        return $false
    }
    try {
        $exitCode = & $RunElevated $GameRoot $user
        if ($exitCode -ne 0) { throw "icacls exited with code $exitCode" }
    } catch {
        Write-Host "The permission was not granted ($($_.Exception.Message)). In an administrator PowerShell run: $manual"
        return $false
    }
    return [bool](Test-DirectoryWritable $GameRoot)
}

function Update-ProcessPath() {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Install-MissingTools([bool]$NeedUv, [scriptblock]$Winget = { param($Id) & winget install --id $Id -e --accept-source-agreements --accept-package-agreements; $LASTEXITCODE }) {
    $tools = @(@{ Name = 'git'; Id = 'Git.Git'; Known = 'C:\Program Files\Git\cmd\git.exe' })
    if ($NeedUv) { $tools += @{ Name = 'uv'; Id = 'astral-sh.uv'; Known = (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\uv.exe') } }
    $commands = New-Object Collections.Generic.List[string]
    foreach ($tool in $tools) {
        if (Find-Tool $tool.Name $null) { continue }
        $command = "winget install --id $($tool.Id) -e"
        if (-not (Read-YesNo "$($tool.Name) is required and was not found. Install it with winget?" $true)) { $commands.Add($command); continue }
        if (-not (Get-Command winget -CommandType Application -ErrorAction SilentlyContinue)) {
            Write-Host 'winget is not available on this computer.'
            $commands.Add($command)
            continue
        }
        & $Winget $tool.Id | Out-Host
        Update-ProcessPath
        if (-not (Find-Tool $tool.Name $null) -and (Test-Path -LiteralPath $tool.Known -PathType Leaf)) {
            $env:Path = (Split-Path $tool.Known -Parent) + ';' + $env:Path
        }
        if (-not (Find-Tool $tool.Name $null)) { $commands.Add($command) }
    }
    return [pscustomobject]@{ Ready = ($commands.Count -eq 0); Commands = $commands.ToArray() }
}

function Save-WizardScripts([string]$SourceBase, [string]$Destination) {
    $files = @(@('Interface/sync_from_github.ps1', 'sync_from_github.ps1'), @('Interface/tools/WowResolution.psm1', 'tools\WowResolution.psm1'))
    $isUrl = $SourceBase -match '^https?://'
    if ($isUrl) { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 }
    foreach ($file in $files) {
        $target = Join-Path $Destination $file[1]
        [IO.Directory]::CreateDirectory((Split-Path $target -Parent)) | Out-Null
        try {
            if ($isUrl) { Invoke-WebRequest -UseBasicParsing -Uri ($SourceBase.TrimEnd('/') + '/' + $file[0]) -OutFile $target }
            else { Copy-Item -LiteralPath (Join-Path $SourceBase $file[0].Replace('/', '\')) -Destination $target }
        } catch { throw "Couldn't reach GitHub: $($_.Exception.Message)" }
    }
    return (Join-Path $Destination 'sync_from_github.ps1')
}

function New-WizardResult([string]$Status, [string]$Message) { return [pscustomobject]@{ Status = $Status; Message = $Message } }

function Write-InstallSummary([string]$GameRoot, $Answers) {
    Write-Host ''
    Write-Host "Game folder:     $GameRoot"
    Write-Host ('Add-ons:         ' + $(if ($Answers.AddOns -eq 'Replace') { 'the installed add-ons are moved to a backup folder' } else { 'installed add-ons are kept next to the pack' }))
    Write-Host ('Settings:        ' + $(if ($Answers.Settings -eq 'Off') { 'your WTF folder is left untouched' }
        else { "adopt the defaults, resolution $($Answers.Resolution), $(if ($Answers.Settings -eq 'InSync') { 'kept in sync with GitHub' } else { 'applied once' })" + $(if ($Answers.SettingsAccount) { ", account $($Answers.SettingsAccount)" } else { '' }) }))
    Write-Host ('Auto-update:     ' + $Answers.AutoUpdate)
    if ($Answers.AddOns -eq 'Keep') { Write-Host 'Kept add-ons are not supported by the pack and can clash with it; run the wizard again and delete them if the UI misbehaves.' }
    foreach ($note in $Answers.Notes) { Write-Host "Note: $note" }
}

function Start-InstallWizard([string]$SourceBase = $script:WizardSourceBase, [scriptblock]$FindCandidates, [scriptblock]$DetectResolution = { Get-DisplayResolution },
    [scriptblock]$RunInstall = { param($Arguments) & (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') @Arguments | Out-Host; $LASTEXITCODE },
    [scriptblock]$PublishedProbe = { param($Base) Test-DefaultSettingsPublished $Base }) {
    if (-not $FindCandidates) { $FindCandidates = { Find-GameRootCandidates $PSScriptRoot "$env:ProgramData\Battle.net\Agent\product.db" } }
    $workFolder = Join-Path ([IO.Path]::GetTempPath()) ('wowf-install-' + [guid]::NewGuid().ToString('N'))
    try {
        $syncScript = Save-WizardScripts $SourceBase $workFolder
        . $syncScript
        Import-Module (Join-Path $workFolder 'tools\WowResolution.psm1') -Force
        $targetRoot = Select-GameRoot @(& $FindCandidates)
        if (-not $targetRoot) { return New-WizardResult 'Cancelled' 'No game folder was chosen. Nothing was changed.' }
        while (Test-InstallationRunning $targetRoot) {
            if ((([string](& $script:ReadAnswer 'Close WoW, then press Enter (q to quit)')).Trim()) -eq 'q') { return New-WizardResult 'Cancelled' 'WoW is running. Nothing was changed.' }
        }
        $script:GrantDeclined = $false
        if (-not (Grant-GameRootAccess $targetRoot)) { return New-WizardResult $(if ($script:GrantDeclined) { 'Cancelled' } else { 'Failed' }) "Your account cannot write to $targetRoot. Nothing was changed." }
        $detected = try { [string](& $DetectResolution) } catch { '' }
        $sourceProbe = $PublishedProbe
        $probeBase = $SourceBase
        $answers = Get-WizardAnswers $targetRoot $detected { & $sourceProbe $probeBase }
        Write-InstallSummary $targetRoot $answers
        if (-not (Read-YesNo 'Proceed?' $true)) { return New-WizardResult 'Cancelled' 'Cancelled. Nothing was changed.' }
        $tools = Install-MissingTools ($answers.Settings -ne 'Off')
        if (-not $tools.Ready) { return New-WizardResult 'Cancelled' ("Install the missing tools, then run the wizard again. Nothing was changed.`n" + ($tools.Commands -join "`n")) }
        $exitCode = @(& $RunInstall (Get-InstallArguments $syncScript $targetRoot $answers))[-1]
        if ($exitCode -ne 0) { return New-WizardResult 'Failed' "The install did not finish (exit code $exitCode); read the messages above. Backups: $(Get-AddonBackupRoot $targetRoot)" }
        $status = "powershell -ExecutionPolicy Bypass -File `"$targetRoot\Interface\sync_from_github.ps1`" -Mode Status"
        return New-WizardResult 'Installed' "Installed. Backups of anything replaced: $(Get-AddonBackupRoot $targetRoot)`nCheck the installation with: $status"
    } catch {
        return New-WizardResult 'Failed' $_.Exception.Message
    } finally {
        if (Test-Path -LiteralPath $workFolder) { Remove-Item -LiteralPath $workFolder -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

if ($env:WOWF_WIZARD_TEST -eq '1') { return }

$wizardResult = Start-InstallWizard
Write-Host $wizardResult.Message
