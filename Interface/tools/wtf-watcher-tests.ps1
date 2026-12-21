$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\watch_wtf_settings.ps1')

function Assert([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$script:states = @($true, $true, $false, $false, $true, $false, $false)
$script:position = 0
$script:exports = 0
Watch-Installation -ProcessProbe { $value = $script:states[$script:position]; $script:position++; return $value } -ExportAction { $script:exports++; return $true } -SleepAction {} -IterationLimit 7
Assert ($script:exports -eq 2) 'Each session must export once after exit.'

$script:exports = 0
Watch-Installation -ProcessProbe { return $false } -ExportAction { $script:exports++; return $true } -SleepAction {} -IterationLimit 3
Assert ($script:exports -eq 1) 'Startup with a closed game must export a baseline once.'

$script:exports = 0
Watch-Installation -ProcessProbe { return $false } -ExportAction { $script:exports++; return ($script:exports -ge 2) } -SleepAction {} -IterationLimit 3
Assert ($script:exports -eq 2) 'Interrupted exports must retry and then stop.'

$script:exports = 0
Watch-Installation -ProcessProbe { return $false } -ExportAction { $script:exports++; return $true } -SleepAction {} -IterationLimit 3 -SkipInitialExport
Assert ($script:exports -eq 0) 'Resume after restore must preserve the selected bundle.'
$script:states = @($false, $true, $false)
$script:position = 0
Watch-Installation -ProcessProbe { $value = $script:states[$script:position]; $script:position++; return $value } -ExportAction { $script:exports++; return $true } -SleepAction {} -IterationLimit 3 -SkipInitialExport
Assert ($script:exports -eq 1) 'Resume must still capture the next session.'

$script:logged = New-Object 'Collections.Generic.List[string]'
function Write-WatcherLog([string]$Message) { $script:logged.Add($Message) }
$script:exports = 0
$script:states = @($false, 'unreadable', 'unreadable', $false)
$script:position = 0
Watch-Installation -ProcessProbe {
    $value = $script:states[$script:position]; $script:position++
    if ($value -is [string]) { throw $value }
    return $value
} -ExportAction { $script:exports++; return $true } -SleepAction {} -IterationLimit 4 -SkipInitialExport
Assert ($script:exports -eq 1) 'A session seen only through a failing probe must export after exit.'
Assert (($script:logged -join '|') -ceq 'Export deferred: unreadable Retrying every 30 seconds.') 'A repeated failure must be logged once, with its reason.'

$script:now = [DateTime]'2026-01-01T00:00:00Z'
$fakeClock = { $script:now }
$fakeSleep = { param($Milliseconds) $script:now = $script:now.AddMilliseconds($Milliseconds) }
$script:logged.Clear()
$script:publishes = 0
$script:states = @($false, $true, $false, $false)
$script:position = 0
Watch-Installation -ProcessProbe { $value = $script:states[$script:position]; $script:position++; return $value } -ExportAction { $true } -PublishAction { $script:publishes++; 'Alias map published: stored 1 alias(es)' } -SleepAction $fakeSleep -Clock $fakeClock -IterationLimit 4 -SkipInitialExport
Assert ($script:publishes -eq 2) 'The map must be published at start and again after each export.'
Assert (($script:logged -join '|') -ceq 'Alias map published: stored 1 alias(es)|Alias map published: stored 1 alias(es)') 'Each publish must be logged.'

$script:logged.Clear()
$script:publishes = 0
$originalRetry = $script:PublishRetrySeconds
$script:PublishRetrySeconds = 60
try {
    Watch-Installation -ProcessProbe { $false } -ExportAction { $true } -PublishAction {
        $script:publishes++
        if ($script:publishes -le 2) { throw 'host down.' }
        'Alias map published: unchanged'
    } -SleepAction $fakeSleep -Clock $fakeClock -IterationLimit 70 -SkipInitialExport
} finally { $script:PublishRetrySeconds = $originalRetry }
Assert ($script:publishes -eq 3) 'A failed publish must retry on its timer until it succeeds, then stop.'
Assert (($script:logged -join '|') -ceq 'Alias map not published: host down. Retrying every 1 minutes.|Alias map published: unchanged') 'A repeated publish failure must be logged once.'

$publishRoot = Join-Path ([IO.Path]::GetTempPath()) ('wtf-publish-' + [guid]::NewGuid().ToString('N'))
$originalState = $env:WTF_SETTINGS_STATE_DIR
$originalMap = $script:MapPath
try {
    $env:WTF_SETTINGS_STATE_DIR = Join-Path $publishRoot 'state'
    $script:MapPath = Join-Path $publishRoot '.env'
    [IO.Directory]::CreateDirectory($publishRoot) | Out-Null
    [IO.File]::WriteAllText($script:MapPath, "WTF_MAP_VERSION=`"1`"`nWTF_TEXT_0000001=`"A`"`n")
    $script:sent = New-Object 'Collections.Generic.List[string]'
    $transfer = { param($Config, $Payload) $script:sent.Add($Config.target + ' ' + $Payload); 'stored 1 alias(es)' }
    Assert ($null -eq (Publish-PrivateMap -Transfer $transfer) -and $script:sent.Count -eq 0) 'Without a target nothing may be sent.'
    $key = Join-Path $publishRoot 'key'
    [IO.File]::WriteAllText($key, 'private')
    $null = Set-PublishConfig 'user@always-on.invalid' $key
    $expected = 'user@always-on.invalid ' + [Convert]::ToBase64String([IO.File]::ReadAllBytes($script:MapPath))
    Assert ((Publish-PrivateMap -Transfer $transfer) -ceq 'Alias map published: stored 1 alias(es)' -and $script:sent[0] -ceq $expected) 'The map must be sent as base64 to the target.'
    Assert ($null -eq (Publish-PrivateMap -Transfer $transfer) -and $script:sent.Count -eq 1) 'An unchanged map must not be sent again.'
    Assert ($null -ne (Publish-PrivateMap -Transfer $transfer -Force) -and $script:sent.Count -eq 2) 'Force must send an unchanged map.'
    [IO.File]::AppendAllText($script:MapPath, "WTF_TEXT_0000002=`"B`"`n")
    $null = Publish-PrivateMap -Transfer $transfer
    Assert ($script:sent.Count -eq 3) 'A changed map must be sent.'
    $failing = { param($Config, $Payload) throw 'rejected.' }
    [IO.File]::AppendAllText($script:MapPath, "WTF_TEXT_0000003=`"C`"`n")
    $blocked = $false
    try { $null = Publish-PrivateMap -Transfer $failing } catch { $blocked = $true }
    $null = Publish-PrivateMap -Transfer $transfer
    Assert ($blocked -and $script:sent.Count -eq 4) 'A failed publish must not mark the map as published.'
    Assert ((Get-PublishConfig).key -ceq $key) 'The key path must be recorded.'
    $refused = 0
    foreach ($bad in @('-oProxyCommand=calc', 'user@host name', 'user@')) {
        try { $null = Set-PublishConfig $bad $null } catch { $refused++ }
    }
    try { $null = Set-PublishConfig 'user@host' (Join-Path $publishRoot 'missing-key') } catch { $refused++ }
    Assert ($refused -eq 4) 'Targets that are not user@host and missing keys must be refused.'
    $null = Set-PublishConfig 'off' $null
    Assert ($null -eq (Get-PublishConfig)) 'Publishing must turn off.'
} finally {
    $env:WTF_SETTINGS_STATE_DIR = $originalState
    $script:MapPath = $originalMap
    $resolvedPublish = [IO.Path]::GetFullPath($publishRoot)
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $resolvedPublish.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Publish-test cleanup escaped the temporary directory.' }
    if (Test-Path -LiteralPath $resolvedPublish) { Remove-Item -LiteralPath $resolvedPublish -Recurse -Force }
}

$originalProcessFunction = ${function:Invoke-ConsolelessProcess}
$script:helperCalls = New-Object 'Collections.Generic.List[string[]]'
function Invoke-ConsolelessProcess([string]$Executable, [string[]]$Arguments) {
    if ($Arguments -contains 'find') { return 'python.exe' }
    $script:helperCalls.Add($Arguments)
    return ''
}
try {
    $PublicAccount = 'OTHER'
    $UvPath = 'uv.exe'
    Invoke-SettingsHelper 'restore' -ValidateOnly | Out-Null
    $helperArguments = @($script:helperCalls[0])
    Assert ($helperArguments[-1] -ceq '--dry-run') 'A validate-only restore must end with --dry-run.'
    $publicAt = [Array]::IndexOf($helperArguments, '--public')
    Assert ($publicAt -ge 0 -and $helperArguments[$publicAt + 1] -ceq '--account' -and $helperArguments[$publicAt + 2] -ceq 'OTHER') 'A public account must be passed as --public --account <folder>.'
    $PublicAccount = $null
    Invoke-SettingsHelper 'restore' | Out-Null
    Assert ($script:helperCalls[1] -notcontains '--public' -and $script:helperCalls[1] -notcontains '--account') 'Without a public account no public flags may be passed.'
    $PublicAccount = 'OTHER'
    Invoke-SettingsHelper 'export' | Out-Null
    Assert ($script:helperCalls[2] -notcontains '--public') 'Only a restore may carry the public flags.'
} finally {
    ${function:Invoke-ConsolelessProcess} = $originalProcessFunction
    $PublicAccount = $null
    $UvPath = $null
}

$script:logged.Clear()
try { throw [IO.FileNotFoundException]::new('C:\PrivateAccount\SavedVariables\YUI.lua') } catch { $reason = Get-SafeFailureReason $_ }
Assert ($reason -ceq 'unexpected FileNotFoundException.') 'Errors that can carry private paths must be logged by type only.'
try { throw "Settings helper failed; inspect local settings and retry.`n Unsupported saved-variable syntax. Line 3." } catch { $reason = Get-SafeFailureReason $_ }
Assert ($reason -ceq 'Settings helper failed; inspect local settings and retry. Unsupported saved-variable syntax. Line 3.') 'Fixed helper failure texts must be logged on one line.'

function Wait-WtfStable { return $true }
function Invoke-SettingsHelper { "Skipped YUI.lua: Unsupported saved-variable syntax. Line 3.; kept its previous snapshot.`nExported 6 anonymous settings files. Git index and history untouched." }
Assert (Invoke-WatchedExport { $false }) 'A partial export must count as finished.'
Assert (($script:logged -join '|') -ceq 'Skipped YUI.lua: Unsupported saved-variable syntax. Line 3.; kept its previous snapshot.|Anonymous settings exported. Git index and history untouched.') 'Skipped files must be logged with their reason.'
Remove-Item Function:\Wait-WtfStable, Function:\Invoke-SettingsHelper

$script:logged.Clear()
function Wait-WtfStable { $true }
function Invoke-SettingsHelper { "Public map not published: YUI x contains a private name`nExported 6 anonymous settings files. Git index and history untouched." }
Assert (Invoke-WatchedExport { $false }) 'A refused public map must not fail the export.'
Assert (($script:logged -join '|') -ceq 'Public map not published: YUI x contains a private name|Anonymous settings exported. Git index and history untouched.') "A public map refusal must reach watcher.log: $($script:logged -join '|')"
Remove-Item Function:\Wait-WtfStable, Function:\Invoke-SettingsHelper
. (Join-Path $PSScriptRoot '..\watch_wtf_settings.ps1')

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('wtf-watcher-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory((Join-Path $testRoot 'WTF')) | Out-Null
try {
    Set-Content -LiteralPath (Join-Path $testRoot 'WTF\Config.wtf') -Value 'SET uiScale "0.8"'
    $result = Wait-WtfStable -Root $testRoot -Seconds 2 -ProcessProbe { return $false } -SleepAction {} -Attempts 3
    Assert $result 'Stable files must permit export.'
    $result = Wait-WtfStable -Root $testRoot -Seconds 2 -ProcessProbe { return $true } -SleepAction {} -Attempts 3
    Assert (-not $result) 'Restart during the settling interval must cancel export.'
    $script:changes = 0
    $result = Wait-WtfStable -Root $testRoot -Seconds 2 -ProcessProbe { return $false } -SleepAction {
        $script:changes++
        if ($script:changes -eq 1) { Add-Content -LiteralPath (Join-Path $testRoot 'WTF\Config.wtf') -Value 'changed' }
    } -Attempts 4
    Assert ($result -and $script:changes -eq 3) 'New writes must reset the quiet interval.'
} finally {
    $resolvedTest = [IO.Path]::GetFullPath($testRoot)
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $resolvedTest.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Test cleanup escaped the temporary directory.' }
    Remove-Item -LiteralPath $resolvedTest -Recurse -Force
}

$tokens = $null
$errors = $null
$null = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\watch_wtf_settings.ps1'), [ref]$tokens, [ref]$errors)
Assert ($errors.Count -eq 0) 'Watcher must parse in Windows PowerShell.'

function Get-CimInstance { return $script:fakeProcesses }
$script:fakeProcesses = @([pscustomobject]@{ ExecutablePath = (Join-Path $script:GameRoot 'WowB.exe') })
Assert (Test-InstallationRunning $script:GameRoot) 'This installation must be detected.'
$script:fakeProcesses = @([pscustomobject]@{ ExecutablePath = 'C:\OtherWoW\WowB.exe' })
Assert (-not (Test-InstallationRunning $script:GameRoot)) 'Other installations must not prevent exports.'
$script:fakeProcesses = @([pscustomobject]@{ ExecutablePath = $null })
$blocked = $false
try { Test-InstallationRunning $script:GameRoot | Out-Null } catch { $blocked = $true }
Assert $blocked 'Unreadable process paths must block export.'

$watcherScript = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\watch_wtf_settings.ps1'))
function New-FakeWatcher([int]$Id, [int]$Parent, [string]$Arguments) {
    [pscustomobject]@{ ProcessId = $Id; ParentProcessId = $Parent; CommandLine = 'powershell.exe -NoProfile -File ' + $Arguments }
}
function Get-Process { [CmdletBinding()] param([int]$Id) if ($script:liveParents.ContainsKey($Id)) { [pscustomobject]@{ ProcessName = $script:liveParents[$Id] } } }
function Stop-Process { [CmdletBinding()] param([int]$Id, [switch]$Force) $script:killed.Add($Id) }
function Wait-Process { [CmdletBinding()] param([int[]]$Id, [int]$Timeout) }
$script:liveParents = @{ 20 = 'wscript'; 30 = 'WindowsTerminal'; 40 = 'wscript' }
$script:killed = New-Object 'Collections.Generic.List[int]'
$script:fakeProcesses = @(
    (New-FakeWatcher 11 10 ('"' + $watcherScript + '" -Mode Watch -UvPath "uv.exe"')),
    (New-FakeWatcher 21 20 ('"' + $watcherScript + '" -Mode Watch -UvPath "uv.exe"')),
    (New-FakeWatcher 31 30 ('"' + $watcherScript + '" -Mode Watch')),
    (New-FakeWatcher 41 40 ('"' + $watcherScript + '" -Mode Restore')),
    (New-FakeWatcher 51 10 '"C:\OtherWoW\Interface\watch_wtf_settings.ps1" -Mode Watch'),
    (New-FakeWatcher $PID 10 ('"' + $watcherScript + '" -Mode Watch'))
)
Assert ((Stop-OrphanedWatchers) -eq 2 -and ($script:killed -join ',') -eq '11,21') 'Stopping the task must end only launcher-owned or orphaned watchers of this installation.'
$script:fakeProcesses = @()

$restoreRoot = Join-Path ([IO.Path]::GetTempPath()) ('wtf-restore-wrapper-' + [guid]::NewGuid().ToString('N'))
$originalLocalData = $env:LOCALAPPDATA
$originalWtfState = $env:WTF_SETTINGS_STATE_DIR
$env:WTF_SETTINGS_STATE_DIR = $null
$originalGameRoot = $script:GameRoot
$env:LOCALAPPDATA = Join-Path $restoreRoot 'private'
$script:GameRoot = Join-Path $restoreRoot 'game'
$script:DryRun = $true
$script:taskState = 'Running'
$script:simulateRunning = $false
$script:simulateFailure = $false
$script:calls = New-Object 'Collections.Generic.List[string]'
function Get-ScheduledTask { return [pscustomobject]@{ State = $script:taskState } }
function Stop-ScheduledTask { $script:calls.Add('stop') }
function Start-ScheduledTask {
    $script:calls.Add('start')
    $skip = Join-Path $env:LOCALAPPDATA ('WowSettings\' + (Get-InstallationId $script:GameRoot) + '\skip-initial-export')
    Assert (Test-Path -LiteralPath $skip) 'Resume must skip initial export.'
}
function Test-InstallationRunning { return $script:simulateRunning }
function Wait-WtfStable { $script:calls.Add('stable'); return $true }
function Invoke-SettingsHelper {
    param([string]$Action, [switch]$ValidateOnly)
    Assert ($Action -eq 'restore' -and $ValidateOnly) 'Restore must dispatch the dry-run helper.'
    $script:calls.Add('restore')
    if ($script:simulateFailure) { throw 'Simulated helper failure' }
}
try {
    Invoke-SettingsRestore
    Assert (($script:calls -join ',') -eq 'stop,stable,restore,start') 'Restore must stop, validate, restore and resume the scheduled watcher.'
    $script:calls.Clear()
    $script:simulateRunning = $true
    $blocked = $false
    try { Invoke-SettingsRestore } catch { $blocked = $true }
    Assert ($blocked -and ($script:calls -join ',') -eq 'stop,start') 'Running game must block restore and resume the watcher.'
    $script:calls.Clear()
    $script:simulateRunning = $false
    $script:simulateFailure = $true
    $blocked = $false
    try { Invoke-SettingsRestore } catch { $blocked = $true }
    Assert ($blocked -and ($script:calls -join ',') -eq 'stop,stable,restore,start') 'Failed restore must resume the watcher.'
    $script:calls.Clear()
    $script:simulateFailure = $false
    $script:taskState = 'Ready'
    Invoke-SettingsRestore
    Assert (($script:calls -join ',') -eq 'stable,restore') 'Restore must leave a stopped watcher stopped.'
    $script:calls.Clear()
    $script:killed.Clear()
    $script:fakeProcesses = @(New-FakeWatcher 11 10 ('"' + $watcherScript + '" -Mode Watch -UvPath "uv.exe"'))
    Invoke-SettingsRestore
    Assert (($script:killed -join ',') -eq '11' -and ($script:calls -join ',') -eq 'stable,restore,start') 'Restore must end an orphaned watcher and resume the task afterward.'
    $script:fakeProcesses = @()
    $envFile = Join-Path $restoreRoot '.env'
    $privateDir = Join-Path $restoreRoot 'custom-private'
    [IO.File]::WriteAllText($envFile, ('WTF_SETTINGS_STATE_DIR=' + "'" + $privateDir + "'"))
    Initialize-SettingsEnvironment -Path $envFile
    Assert ((Get-PrivateStateDirectory) -eq $privateDir) 'PowerShell must load private-state mappings from .env.'
    $env:WTF_SETTINGS_STATE_DIR = 'relative-private'
    $blocked = $false
    try { Get-PrivateStateDirectory | Out-Null } catch { $blocked = $true }
    Assert $blocked 'Relative private-state directories must be rejected.'
    [IO.File]::WriteAllText($envFile, ('WTF_SETTINGS_STATE_DIR=' + "'" + $privateDir + "'`nWTF_SETTINGS_STATE_DIR='duplicate'"))
    $blocked = $false
    try { Initialize-SettingsEnvironment -Path $envFile } catch { $blocked = $true }
    Assert $blocked 'Duplicate .env configuration variables must be rejected.'
} finally {
    $env:LOCALAPPDATA = $originalLocalData
    $env:WTF_SETTINGS_STATE_DIR = $originalWtfState
    $script:GameRoot = $originalGameRoot
    $resolvedRestore = [IO.Path]::GetFullPath($restoreRoot)
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $resolvedRestore.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Restore-test cleanup escaped the temporary directory.' }
    if (Test-Path -LiteralPath $resolvedRestore) { Remove-Item -LiteralPath $resolvedRestore -Recurse -Force }
}
Write-Output '43 watcher/restore lifecycle, publish, .env, stability, process and syntax checks passed.'
