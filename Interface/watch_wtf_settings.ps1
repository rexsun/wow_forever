[CmdletBinding()]
param(
    [ValidateSet('Watch', 'Export', 'Review', 'Restore', 'Publish', 'Install', 'Uninstall')]
    [string]$Mode = 'Watch',
    [ValidateRange(1, 60)]
    [int]$PollSeconds = 2,
    [ValidateRange(2, 120)]
    [int]$StableSeconds = 6,
    [string]$UvPath,
    [string]$EnvTarget,
    [string]$EnvTargetKey,
    [string]$PublicAccount,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:GameRoot = [IO.Path]::GetFullPath((Split-Path $PSScriptRoot -Parent)).TrimEnd('\')
$script:Helper = Join-Path $PSScriptRoot 'tools\wtf_settings.py'
$script:MapPath = Join-Path $PSScriptRoot '.env'
$script:PublishRetrySeconds = 300

function Get-InstallationId([string]$Root) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Root.ToLowerInvariant())
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').Substring(0, 16).ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Initialize-SettingsEnvironment {
    param([string]$Path = (Join-Path $PSScriptRoot '.env'))
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $found = $false
    foreach ($line in Get-Content -LiteralPath $path -Encoding UTF8) {
        if ($line -match '^\s*(?:export\s+)?WTF_SETTINGS_STATE_DIR\s*=\s*(.*)$') {
            if ($found) { throw 'Duplicate WTF_SETTINGS_STATE_DIR in .env.' }
            $found = $true
            $value = $Matches[1].Trim()
            if ($value.StartsWith('"')) {
                $value = ConvertFrom-Json -InputObject $value
            } elseif ($value.StartsWith("'")) {
                if (-not $value.EndsWith("'") -or $value.Length -lt 2) { throw 'Invalid quoted .env value.' }
                $value = $value.Substring(1, $value.Length - 2)
            } else {
                $value = ($value -split ' #', 2)[0].TrimEnd()
            }
            $env:WTF_SETTINGS_STATE_DIR = [Environment]::ExpandEnvironmentVariables($value)
        }
    }
}

function Get-PrivateStateDirectory {
    if ($env:WTF_SETTINGS_STATE_DIR) {
        if (-not [IO.Path]::IsPathRooted($env:WTF_SETTINGS_STATE_DIR)) { throw 'WTF_SETTINGS_STATE_DIR must be an absolute private path.' }
        return [IO.Path]::GetFullPath($env:WTF_SETTINGS_STATE_DIR)
    }
    return Join-Path $env:LOCALAPPDATA ('WowSettings\' + (Get-InstallationId $script:GameRoot))
}

function Test-InstallationRunning([string]$Root) {
    foreach ($process in @(Get-CimInstance Win32_Process -Filter "Name LIKE 'Wow%.exe'")) {
        if (-not $process.ExecutablePath) {
            throw 'A WoW process path is unavailable; closure cannot be confirmed.'
        }
        if ((Split-Path $process.ExecutablePath -Parent) -ieq $Root) { return $true }
    }
    return $false
}

function Get-WtfSignature([string]$Root) {
    $path = Join-Path $Root 'WTF'
    if (-not (Test-Path -LiteralPath $path -PathType Container)) { throw 'WTF directory is missing.' }
    $lines = foreach ($file in @(Get-ChildItem -LiteralPath $path -File -Recurse | Sort-Object FullName)) {
        '{0}|{1}|{2}' -f $file.FullName, $file.Length, $file.LastWriteTimeUtc.Ticks
    }
    return ($lines -join "`n")
}

function Wait-WtfStable {
    param(
        [string]$Root,
        [int]$Seconds,
        [scriptblock]$ProcessProbe,
        [scriptblock]$SleepAction = { param($Milliseconds) Start-Sleep -Milliseconds $Milliseconds },
        [int]$Attempts = 180
    )
    $previous = Get-WtfSignature $Root
    $quiet = 0
    for ($attempt = 0; $attempt -lt $Attempts; $attempt++) {
        & $SleepAction 1000
        if (& $ProcessProbe) { return $false }
        $current = Get-WtfSignature $Root
        if ($current -ceq $previous) { $quiet++ } else { $quiet = 0 }
        if ($quiet -ge $Seconds) { return $true }
        $previous = $current
    }
    throw 'WTF did not settle before the export timeout.'
}

function Invoke-SettingsHelper([string]$Action, [switch]$ValidateOnly) {
    $uv = if ($UvPath) { $UvPath } else { (Get-Command uv -ErrorAction Stop).Source }
    $python = try { Invoke-ConsolelessProcess $uv @('python', 'find', '--no-project', '>=3.13') }
    catch { throw 'No uv-managed Python 3.13 or newer was found; run: uv python install 3.13' }
    $arguments = @($script:Helper, $Action, '--game-root', $script:GameRoot, '--state', (Get-PrivateStateDirectory))
    if ($Action -eq 'restore' -and $PublicAccount) { $arguments += @('--public', '--account', $PublicAccount) }
    if ($ValidateOnly) { $arguments += '--dry-run' }
    # uv run can allocate a console for Python even when uv itself has no window.
    Invoke-ConsolelessProcess $python $arguments
}

function Invoke-ConsolelessProcess([string]$Executable, [string[]]$Arguments) {
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Executable
    $start.Arguments = ($Arguments | ForEach-Object {
        '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
    }) -join ' '
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $start
    try {
        $null = $process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $output = $stdout.GetAwaiter().GetResult()
        $errorOutput = $stderr.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0) {
            # The helper prints only its own generic SettingsError text, so the reason is safe to surface.
            $reason = @($output -split '\r?\n' | Where-Object { $_.Trim() } | Select-Object -Last 1)
            $detail = if ($reason.Count -eq 1 -and $reason[0].Length -le 300) { ' ' + $reason[0].Trim() } else { '' }
            throw ('Settings helper failed; inspect local settings and retry.' + $detail)
        }
        if ($output) { Write-Output $output.TrimEnd("`r", "`n") }
        if ($errorOutput) { Write-Warning $errorOutput.TrimEnd("`r", "`n") }
    } finally {
        $process.Dispose()
    }
}

function Write-WatcherLog([string]$Message) {
    $directory = Get-PrivateStateDirectory
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    $log = Join-Path $directory 'watcher.log'
    if ((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).Length -gt 1MB) {
        Move-Item -LiteralPath $log -Destination ($log + '.old') -Force
    }
    Add-Content -LiteralPath $log -Value ('{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
}

function Get-SafeFailureReason([Management.Automation.ErrorRecord]$Record) {
    $exception = $Record.Exception
    # Only this script's own `throw 'text'` (an exact RuntimeException whose id is its text) carries a fixed,
    # path-free message; cmdlet and .NET errors can name private account paths.
    if ($exception.GetType() -eq [Management.Automation.RuntimeException] -and $Record.FullyQualifiedErrorId -ceq $exception.Message) {
        return ($exception.Message -replace '\s+', ' ').Trim()
    }
    return 'unexpected ' + $exception.GetType().Name + '.'
}

function Invoke-WatchedExport([scriptblock]$ProcessProbe) {
    if (-not (Wait-WtfStable -Root $script:GameRoot -Seconds $StableSeconds -ProcessProbe $ProcessProbe)) { return $false }
    $output = Invoke-SettingsHelper 'export' -ValidateOnly:$DryRun
    foreach ($line in @([string]$output -split '\r?\n')) {
        if ($line -like 'Skipped *' -or $line -like 'Public map not published: *') { Write-WatcherLog $line.Trim() }
    }
    Write-WatcherLog 'Anonymous settings exported. Git index and history untouched.'
    return $true
}

function Get-PublishConfigPath { return Join-Path (Get-PrivateStateDirectory) 'env-publish.json' }

function Get-PublishConfig {
    $path = Get-PublishConfigPath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    $config = [IO.File]::ReadAllText($path) | ConvertFrom-Json
    if (-not $config.target) { return $null }
    return $config
}

<#
.SYNOPSIS
Records where the private alias map is published, or turns publishing off with -Target off.
.DESCRIPTION
The target is an SSH destination on an always-on host. Its authorized_keys line for this key runs
tools/env_map_store.sh as a forced command, so the key can only store a map that keeps every stored alias.
Synced machines then fetch the map from that host instead of from this machine, which may be switched off.
#>
function Set-PublishConfig([string]$Target, [string]$Key) {
    $path = Get-PublishConfigPath
    $marker = Join-Path (Get-PrivateStateDirectory) 'env-published'
    if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker }
    if ($Target -eq 'off') {
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        return 'Alias map publishing turned off.'
    }
    # A leading dash would reach ssh as an option.
    if ($Target -notmatch '^([A-Za-z0-9._-]+@)?[A-Za-z0-9][A-Za-z0-9._:-]*$') { throw 'EnvTarget must look like user@host.' }
    $keyPath = $null
    if ($Key) {
        if (-not (Test-Path -LiteralPath $Key -PathType Leaf)) { throw 'EnvTargetKey must name an existing private key file.' }
        $keyPath = (Resolve-Path -LiteralPath $Key).ProviderPath
    }
    [IO.Directory]::CreateDirectory((Split-Path $path -Parent)) | Out-Null
    [IO.File]::WriteAllText($path, (ConvertTo-Json @{ target = $Target; key = $keyPath }))
    return 'Alias map publishing set.'
}

function Get-Sha256Hex([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

<#
.SYNOPSIS
Sends the map as base64 on stdin to the publish host and returns the store script's reply.
.DESCRIPTION
Base64 keeps the bytes intact through any shell on the way. Windows ssh.exe started without a console can ignore
ConnectTimeout and hang, so the call has a hard limit.
#>
function Invoke-MapTransfer($Config, [string]$Payload, [int]$TimeoutSeconds = 60) {
    $ssh = Get-Command ssh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ssh) { throw 'The OpenSSH client (ssh.exe) is not installed.' }
    $arguments = @('-T', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=5',
        '-o', 'ServerAliveCountMax=2', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'LogLevel=ERROR')
    if ($Config.key) { $arguments += @('-i', $Config.key, '-o', 'IdentitiesOnly=yes') }
    $arguments += @($Config.target, 'store-map')
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $ssh.Source
    $start.Arguments = ($arguments | ForEach-Object {
        '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
    }) -join ' '
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $start
    try {
        $null = $process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.StandardInput.Write($Payload)
        $process.StandardInput.Close()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { }
            throw "ssh did not finish within $TimeoutSeconds seconds."
        }
        $process.WaitForExit()
        $lastLine = { param($Text) @($Text -split '\r?\n' | Where-Object { $_.Trim() } | Select-Object -Last 1) -join '' }
        if ($process.ExitCode -ne 0) {
            $reason = & $lastLine $stderr.GetAwaiter().GetResult()
            if (-not $reason) { $reason = "exit code $($process.ExitCode)" }
            throw ('ssh to the publish host failed: ' + $reason.Trim())
        }
        return (& $lastLine $stdout.GetAwaiter().GetResult()).Trim()
    } finally { $process.Dispose() }
}

<#
.SYNOPSIS
Publishes Interface\.env when it changed since its last publish to the same target. Returns a log line, or $null
when publishing is off or the host already has this map.
#>
function Publish-PrivateMap {
    param(
        [scriptblock]$Transfer = { param($Config, $Payload) Invoke-MapTransfer $Config $Payload },
        [switch]$Force
    )
    $config = Get-PublishConfig
    if (-not $config) { return $null }
    if (-not (Test-Path -LiteralPath $script:MapPath -PathType Leaf)) { throw 'Interface\.env is missing; nothing to publish.' }
    $bytes = [IO.File]::ReadAllBytes($script:MapPath)
    $stamp = $config.target + ' ' + (Get-Sha256Hex $bytes)
    $marker = Join-Path (Get-PrivateStateDirectory) 'env-published'
    if (-not $Force -and (Test-Path -LiteralPath $marker) -and ([IO.File]::ReadAllText($marker) -ceq $stamp)) { return $null }
    $reply = & $Transfer $config ([Convert]::ToBase64String($bytes))
    [IO.File]::WriteAllText($marker, $stamp)
    return ('Alias map published: ' + $reply)
}

function Watch-Installation {
    param(
        [scriptblock]$ProcessProbe,
        [scriptblock]$ExportAction,
        [scriptblock]$PublishAction = { $null },
        [scriptblock]$SleepAction = { param($Milliseconds) Start-Sleep -Milliseconds $Milliseconds },
        [scriptblock]$Clock = { [DateTime]::UtcNow },
        [int]$Interval = 2,
        [int]$IterationLimit = 0,
        [switch]$SkipInitialExport
    )
    $pending = -not $SkipInitialExport
    $lastFailure = $null
    # Publishing runs at start and after each export, and a failure retries on its own timer, so a host that was
    # unreachable at export time still gets the map without waiting for the next game session.
    $publishDue = & $Clock
    $lastPublishFailure = $null
    $iteration = 0
    while ($IterationLimit -eq 0 -or $iteration -lt $IterationLimit) {
        try {
            if (& $ProcessProbe) {
                $pending = $true
            } elseif ($pending) {
                if (& $ExportAction) { $pending = $false; $lastFailure = $null; $publishDue = & $Clock }
            }
        } catch {
            # A failing probe may hide a whole session (e.g. an elevated WoW has no readable path),
            # so assume WTF may have changed and export once the probe reports closure.
            $pending = $true
            $reason = Get-SafeFailureReason $_
            if ($reason -cne $lastFailure) {
                Write-WatcherLog ('Export deferred: ' + $reason + ' Retrying every 30 seconds.')
                $lastFailure = $reason
            }
            & $SleepAction 30000
        }
        if ($null -ne $publishDue -and (& $Clock) -ge $publishDue) {
            try {
                $message = & $PublishAction
                if ($message) { Write-WatcherLog $message }
                $publishDue = $null
                $lastPublishFailure = $null
            } catch {
                $reason = Get-SafeFailureReason $_
                if ($reason -cne $lastPublishFailure) {
                    Write-WatcherLog ('Alias map not published: ' + $reason + " Retrying every $([int]($script:PublishRetrySeconds / 60)) minutes.")
                    $lastPublishFailure = $reason
                }
                $publishDue = (& $Clock).AddSeconds($script:PublishRetrySeconds)
            }
        }
        $iteration++
        & $SleepAction ($Interval * 1000)
    }
}

function Get-OrphanedWatcherIds {
    $scriptPath = Join-Path $PSScriptRoot 'watch_wtf_settings.ps1'
    foreach ($process in @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'")) {
        $commandLine = [string]$process.CommandLine
        if ($process.ProcessId -eq $PID -or $commandLine.IndexOf($scriptPath, [StringComparison]::OrdinalIgnoreCase) -lt 0 -or $commandLine -notmatch '\s-Mode\s+"?Watch"?(\s|$)') { continue }
        # A live non-launcher parent means a foreground watcher, which the user stops with Ctrl+C.
        $parent = Get-Process -Id $process.ParentProcessId -ErrorAction SilentlyContinue
        if (-not $parent -or $parent.ProcessName -ieq 'wscript') { $process.ProcessId }
    }
}

function Stop-OrphanedWatchers {
    # Stop-ScheduledTask ends only the wscript.exe launcher; its hidden PowerShell child
    # survives with the installation mutex, so a restarted task or Restore cannot take over.
    $ids = @(Get-OrphanedWatcherIds)
    if ($ids.Count -gt 0) {
        foreach ($id in $ids) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
        Wait-Process -Id $ids -Timeout 5 -ErrorAction SilentlyContinue
    }
    return $ids.Count
}

function Invoke-SettingsRestore {
    $id = Get-InstallationId $script:GameRoot
    $taskName = 'WoWSettings-' + $id
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    $resumeTask = $task -and $task.State -eq 'Running'
    $mutex = New-Object Threading.Mutex($false, ('Local\WoWSettings-' + $id))
    $owned = $false
    try {
        if ($resumeTask) { Stop-ScheduledTask -TaskName $taskName }
        if ($task -and (Stop-OrphanedWatchers) -gt 0) { $resumeTask = $true }
        try { $owned = $mutex.WaitOne(5000) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { throw 'Stop the foreground settings watcher before restoring. No live settings were changed.' }
        if (Test-InstallationRunning $script:GameRoot) { throw 'Close this installation before restoring settings.' }
        if (-not (Wait-WtfStable -Root $script:GameRoot -Seconds $StableSeconds -ProcessProbe { Test-InstallationRunning $script:GameRoot })) {
            throw 'WoW restarted; restore cancelled.'
        }
        Invoke-SettingsHelper 'restore' -ValidateOnly:$DryRun
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
        if ($resumeTask) {
            $directory = Get-PrivateStateDirectory
            [IO.Directory]::CreateDirectory($directory) | Out-Null
            [IO.File]::WriteAllText((Join-Path $directory 'skip-initial-export'), 'restore')
            Start-ScheduledTask -TaskName $taskName
        }
    }
}

function Install-WatcherTask {
    $uv = (Get-Command uv -ErrorAction Stop).Source
    $id = Get-InstallationId $script:GameRoot
    $taskName = 'WoWSettings-' + $id
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $shell = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $launcher = Join-Path $PSScriptRoot 'watch_wtf_settings.vbs'
    $action = New-ScheduledTaskAction -Execute $shell -Argument ('//B //NoLogo "{0}" "{1}"' -f $launcher, $uv) -WorkingDirectory $PSScriptRoot
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) { Stop-ScheduledTask -TaskName $taskName }
    Stop-OrphanedWatchers | Out-Null
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'Export anonymous WoW settings after exit; leave Git staging and commits manual.' -Force | Out-Null
    Start-ScheduledTask -TaskName $taskName
    git -C $script:GameRoot config core.hooksPath 'Interface/tools/git-hooks'
    if ($LASTEXITCODE -ne 0) { throw 'Could not enable the settings pre-commit hook.' }
    Write-Output 'Installed and started the current-user settings watcher and enabled the settings pre-commit hook. No automatic Git writes.'
}

Initialize-SettingsEnvironment
if ($MyInvocation.InvocationName -eq '.') { return }

$probe = { Test-InstallationRunning $script:GameRoot }
switch ($Mode) {
    'Install' { Install-WatcherTask }
    'Uninstall' {
        $taskName = 'WoWSettings-' + (Get-InstallationId $script:GameRoot)
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        Stop-OrphanedWatchers | Out-Null
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        Write-Output 'Watcher removed; exported settings and the private alias map are retained.'
    }
    'Review' { Invoke-SettingsHelper 'review' }
    'Restore' { Invoke-SettingsRestore }
    'Publish' {
        if ($EnvTarget) {
            Set-PublishConfig $EnvTarget $EnvTargetKey
            if ($EnvTarget -eq 'off') { return }
        }
        if (-not (Get-PublishConfig)) { throw 'No publish target is set; run -Mode Publish -EnvTarget user@host -EnvTargetKey <key>.' }
        $message = Publish-PrivateMap -Force
        Write-Output $message
        Write-WatcherLog $message
    }
    'Export' {
        if (& $probe) { throw 'Close this installation before exporting settings.' }
        if (Wait-WtfStable -Root $script:GameRoot -Seconds $StableSeconds -ProcessProbe $probe) {
            Invoke-SettingsHelper 'export' -ValidateOnly:$DryRun
        } else { throw 'WoW restarted; export deferred.' }
        if (-not $DryRun) {
            try {
                $message = Publish-PrivateMap
                if ($message) { Write-Output $message; Write-WatcherLog $message }
            } catch { Write-Warning ('Alias map not published: ' + (Get-SafeFailureReason $_) + ' The settings watcher retries it.') }
        }
    }
    'Watch' {
        $mutex = New-Object Threading.Mutex($false, ('Local\WoWSettings-' + (Get-InstallationId $script:GameRoot)))
        $owned = $false
        try {
            try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
            if (-not $owned) {
                Write-WatcherLog 'Another watcher for this installation is already running; this instance exited.'
                throw 'A watcher for this installation is already running.'
            }
            Write-WatcherLog 'Watcher started.'
            $skipPath = Join-Path (Get-PrivateStateDirectory) 'skip-initial-export'
            $skipInitial = Test-Path -LiteralPath $skipPath
            if ($skipInitial) { Remove-Item -LiteralPath $skipPath }
            Watch-Installation -ProcessProbe $probe -Interval $PollSeconds -SkipInitialExport:$skipInitial -ExportAction { Invoke-WatchedExport $probe } -PublishAction { if (-not $DryRun) { Publish-PrivateMap } }
        } finally {
            if ($owned) { $mutex.ReleaseMutex() }
            $mutex.Dispose()
        }
    }
}
