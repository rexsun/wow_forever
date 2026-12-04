<#
.SYNOPSIS
Keeps the auction price feed (tools\ah_price_feed.py) current on the main machine.
.DESCRIPTION
Install (once): checks the credentials file (Interface\.env.blz-credentials) and the feed config, records uv,
registers a hidden current-user task that runs 2 minutes after sign-in and then every -IntervalHours, and runs one
fetch. Each run downloads the configured house's snapshot when it changed, writes the Git-ignored addon
AuctionPriceFeed_Data and publishes it to the settings watcher's always-on host (watch_wtf_settings.ps1 -Mode
Publish), from which synced machines fetch it. Install this only on the main machine; synced machines receive
the data through sync_from_github.ps1 and need no credentials.

Run is what the task runs. Status prints the task, state and recent log. Uninstall removes the task only.
.EXAMPLE
.\Interface\ah_price_feed.ps1 -Mode Install
.EXAMPLE
.\Interface\ah_price_feed.ps1 -Mode Run -Force
#>
[CmdletBinding()]
param(
    [ValidateSet('Run', 'Install', 'Uninstall', 'Status')]
    [string]$Mode = 'Run',
    [ValidateRange(1, 24)]
    [int]$IntervalHours = 1,
    [string]$UvPath,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:GameRoot = [IO.Path]::GetFullPath((Split-Path $PSScriptRoot -Parent)).TrimEnd('\')
$script:Fetcher = Join-Path $PSScriptRoot 'tools\ah_price_feed.py'
$script:Config = Join-Path $PSScriptRoot 'tools\ah_price_feed.json'
$script:Credentials = Join-Path $PSScriptRoot '.env.blz-credentials'

function Get-InstallationId([string]$Root) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Root.ToLowerInvariant())
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').Substring(0, 16).ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Get-FeedStateDirectory {
    return Join-Path $env:LOCALAPPDATA ('WowAhFeed\' + (Get-InstallationId $script:GameRoot))
}

function Get-FeedTaskName { return 'WoWAhFeed-' + (Get-InstallationId $script:GameRoot) }

function Write-FeedLog([string]$Message) {
    $directory = Get-FeedStateDirectory
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    [IO.File]::AppendAllText((Join-Path $directory 'feed.log'), $line + [Environment]::NewLine)
}

function Read-FeedSettings {
    $path = Join-Path (Get-FeedStateDirectory) 'task.json'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @{} }
    $values = @{}
    ([IO.File]::ReadAllText($path) | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $values[$_.Name] = $_.Value }
    return $values
}

function Save-FeedSettings([hashtable]$Values) {
    $directory = Get-FeedStateDirectory
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    [IO.File]::WriteAllText((Join-Path $directory 'task.json'), (ConvertTo-Json $Values))
}

function Invoke-Consoleless([string]$Executable, [string[]]$Arguments, [int]$TimeoutSeconds = 900) {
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
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch { }
            throw "$([IO.Path]::GetFileName($Executable)) did not finish within $TimeoutSeconds seconds."
        }
        $process.WaitForExit()
        return [pscustomobject]@{
            Code   = $process.ExitCode
            Output = $stdout.GetAwaiter().GetResult().Trim()
            Error  = $stderr.GetAwaiter().GetResult().Trim()
        }
    } finally { $process.Dispose() }
}

function Find-FeedPython([string]$Uv) {
    if (-not $Uv -or -not (Test-Path -LiteralPath $Uv -PathType Leaf)) { throw 'uv was not found; install it (winget install --id astral-sh.uv -e) and run Install again.' }
    $found = Invoke-Consoleless $Uv @('python', 'find', '--no-project', '>=3.13') 120
    if ($found.Code -ne 0 -or -not $found.Output) { throw 'No uv-managed Python 3.13 or newer was found; run: uv python install 3.13' }
    return ($found.Output -split '\r?\n')[-1].Trim()
}

function Assert-FeedPrerequisites([string]$Credentials = $script:Credentials, [string]$Config = $script:Config) {
    if (-not (Test-Path -LiteralPath $Credentials -PathType Leaf)) {
        throw "Create $Credentials with BNET_CLIENT_ID and BNET_CLIENT_SECRET from develop.battle.net first."
    }
    if (-not (Test-Path -LiteralPath $Config -PathType Leaf)) { throw "The feed config $Config is missing." }
}

<#
.SYNOPSIS
Runs the fetcher once and returns its one-line result; throws with the fetcher's own (secret-free) reason.
#>
function Invoke-PriceFeed([string]$Python, [switch]$ForceDownload, [scriptblock]$Runner = { param($Executable, $Arguments) Invoke-Consoleless $Executable $Arguments }) {
    $arguments = @($script:Fetcher, '--game-root', $script:GameRoot)
    if ($ForceDownload) { $arguments += '--force' }
    $result = & $Runner $Python $arguments
    if ($result.Code -ne 0) {
        $reason = @($result.Error -split '\r?\n' | Where-Object { $_.Trim() } | Select-Object -Last 1) -join ''
        if (-not $reason) { $reason = "the fetcher exited with code $($result.Code)" }
        throw ($reason -replace '^error: ', '')
    }
    return $result.Output
}

function New-FeedTaskDefinition([int]$Hours) {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $shell = Join-Path $env:SystemRoot 'System32\wscript.exe'
    $launcher = Join-Path $PSScriptRoot 'ah_price_feed.vbs'
    $action = New-ScheduledTaskAction -Execute $shell -Argument ('//B //NoLogo "{0}"' -f $launcher) -WorkingDirectory $PSScriptRoot
    $logon = New-ScheduledTaskTrigger -AtLogOn -User $user
    # Let the network come up after sign-in.
    $logon.Delay = 'PT2M'
    $repeat = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(5)) -RepetitionInterval (New-TimeSpan -Hours $Hours)
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 15) `
        -StartWhenAvailable -RunOnlyIfNetworkAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    return [pscustomobject]@{ Action = $action; Triggers = @($logon, $repeat); Principal = $principal; Settings = $settings }
}

function Install-PriceFeed {
    Assert-FeedPrerequisites
    $uv = if ($UvPath) { (Resolve-Path -LiteralPath $UvPath).Path } else {
        $command = Get-Command uv -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { $command.Source } else { $null }
    }
    $python = Find-FeedPython $uv
    Save-FeedSettings @{ uv = $uv; intervalHours = $IntervalHours }
    $definition = New-FeedTaskDefinition $IntervalHours
    Register-ScheduledTask -TaskName (Get-FeedTaskName) -Action $definition.Action -Trigger $definition.Triggers `
        -Principal $definition.Principal -Settings $definition.Settings `
        -Description 'Download the WoW Forever auction snapshot for AuctionPriceFeed and publish it to the always-on host.' -Force | Out-Null
    Write-FeedLog "Task $(Get-FeedTaskName) registered (every $IntervalHours h)."
    Write-Output "Task $(Get-FeedTaskName) registered: 2 minutes after sign-in, then every $IntervalHours hour(s)."
    Write-Output (Invoke-PriceFeed $python -ForceDownload:$Force)
}

function Invoke-ScheduledFeed {
    $mutex = New-Object Threading.Mutex($false, ('Local\WoWAhFeed-' + (Get-InstallationId $script:GameRoot)))
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { return 'Another feed run is already running.' }
        $settings = Read-FeedSettings
        $uv = if ($UvPath) { $UvPath } elseif ($settings.ContainsKey('uv')) { $settings.uv } else { $null }
        # The fetcher logs its own failures; only the ones that stop it from starting are logged here.
        try { $python = Find-FeedPython $uv }
        catch { Write-FeedLog ('Feed did not run: ' + $_.Exception.Message); throw }
        return Invoke-PriceFeed $python -ForceDownload:$Force
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

if ($MyInvocation.InvocationName -eq '.') { return }

switch ($Mode) {
    'Install' { Install-PriceFeed }
    'Run' { Write-Output (Invoke-ScheduledFeed) }
    'Uninstall' {
        Unregister-ScheduledTask -TaskName (Get-FeedTaskName) -Confirm:$false -ErrorAction SilentlyContinue
        Write-Output 'Price feed task removed. The data addon, credentials and state are unchanged.'
    }
    'Status' {
        $task = Get-ScheduledTask -TaskName (Get-FeedTaskName) -ErrorAction SilentlyContinue
        Write-Output ('Task: ' + $(if ($task) { "$($task.TaskName) ($($task.State))" } else { 'not installed' }))
        Write-Output ('State: ' + (Get-FeedStateDirectory))
        $log = Join-Path (Get-FeedStateDirectory) 'feed.log'
        if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 15 }
    }
}
