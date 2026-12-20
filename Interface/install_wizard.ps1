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

if ($env:WOWF_WIZARD_TEST -eq '1') { return }
