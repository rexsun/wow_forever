$ErrorActionPreference = 'Stop'
$interfaceRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $interfaceRoot 'ah_price_feed.ps1')

function Assert([bool]$Condition, [string]$Message) { if (-not $Condition) { throw $Message } }

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('ah feed tests ' + [guid]::NewGuid().ToString('N'))
$savedLocalAppData = $env:LOCALAPPDATA
$checks = 0
try {
    [IO.Directory]::CreateDirectory($testRoot) | Out-Null
    $env:LOCALAPPDATA = $testRoot

    Assert ((Get-InstallationId 'D:\Program Files\World of Warcraft\_forever_') -eq 'b78415c3d1c56cb8') 'The hash must match the other scripts and the fetcher'
    Assert ((Get-FeedTaskName) -like 'WoWAhFeed-*') 'Task name'
    Assert ((Get-FeedStateDirectory).StartsWith((Join-Path $testRoot 'WowAhFeed\'))) 'State goes under LOCALAPPDATA\WowAhFeed'
    $checks += 3

    $definition = New-FeedTaskDefinition 3
    Assert ($definition.Action.Execute -like '*\wscript.exe' -and $definition.Action.Arguments -like '*ah_price_feed.vbs*') 'The task must start hidden through the launcher'
    Assert ($definition.Triggers[0].Delay -eq 'PT2M') 'The sign-in run waits for the network'
    Assert ($definition.Triggers[1].Repetition.Interval -eq 'PT3H') 'The repeat follows -IntervalHours'
    Assert ($definition.Settings.RunOnlyIfNetworkAvailable -and $definition.Settings.StartWhenAvailable) 'Runs need the network and catch up after sleep'
    Assert ($definition.Settings.MultipleInstances -eq 'IgnoreNew' -and $definition.Settings.ExecutionTimeLimit -eq 'PT15M') 'Runs never overlap or hang'
    Assert ($definition.Principal.RunLevel -eq 'Limited') 'The task runs without elevation'
    $checks += 6

    $missing = $null
    try { Assert-FeedPrerequisites (Join-Path $testRoot 'none') $script:Config } catch { $missing = $_.Exception.Message }
    Assert ($missing -like '*BNET_CLIENT_ID*develop.battle.net*') "Install must explain the missing credentials: $missing"
    $credentials = Join-Path $testRoot '.env.blz-credentials'
    [IO.File]::WriteAllText($credentials, "BNET_CLIENT_ID=a`nBNET_CLIENT_SECRET=b`n")
    Assert-FeedPrerequisites $credentials $script:Config
    $noUv = $null
    try { $null = Find-FeedPython (Join-Path $testRoot 'uv.exe') } catch { $noUv = $_.Exception.Message }
    Assert ($noUv -like 'uv was not found*') 'A missing uv must be explained'
    $checks += 3

    $global:ran = $null
    $ok = { param($Python, $Arguments) $global:ran = @($Python) + $Arguments; [pscustomobject]@{ Code = 0; Output = 'house 114: updated'; Error = '' } }
    Assert ((Invoke-PriceFeed 'py.exe' -Runner $ok) -eq 'house 114: updated') 'The fetcher result is returned'
    Assert ($global:ran[1] -like '*tools\ah_price_feed.py' -and $global:ran -contains '--game-root' -and $global:ran -notcontains '--force') 'The fetcher gets the game root'
    $null = Invoke-PriceFeed 'py.exe' -ForceDownload -Runner $ok
    Assert ($global:ran -contains '--force') '-Force reaches the fetcher'
    $failed = { param($Python, $Arguments) [pscustomobject]@{ Code = 1; Output = ''; Error = "error: house 114 items returned 404; the house ID may have changed" } }
    $reason = $null
    try { $null = Invoke-PriceFeed 'py.exe' -Runner $failed } catch { $reason = $_.Exception.Message }
    Assert ($reason -eq 'house 114 items returned 404; the house ID may have changed') "The fetcher's reason must surface: $reason"
    $checks += 4

    Save-FeedSettings @{ uv = 'C:\tools\uv.exe'; intervalHours = 2 }
    $settings = Read-FeedSettings
    Assert ($settings.uv -eq 'C:\tools\uv.exe' -and $settings.intervalHours -eq 2) 'Task settings round-trip'
    Write-FeedLog 'line one'
    Assert ((Get-Content -LiteralPath (Join-Path (Get-FeedStateDirectory) 'feed.log') -Tail 1) -like '* line one') 'Log lines are appended'
    $checks += 2

    $launcher = [IO.File]::ReadAllText((Join-Path $interfaceRoot 'ah_price_feed.vbs'))
    Assert ($launcher -match 'ah_price_feed\.ps1' -and $launcher -match '-Mode Run' -and $launcher -match 'WindowStyle Hidden') 'The launcher runs the feed hidden'
    $checks += 1
} finally {
    $env:LOCALAPPDATA = $savedLocalAppData
    $resolved = [IO.Path]::GetFullPath($testRoot)
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $resolved.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Test cleanup escaped the temporary directory.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}
Write-Output "$checks price feed task checks passed."
