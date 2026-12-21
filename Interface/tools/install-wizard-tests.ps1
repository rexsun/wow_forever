$ErrorActionPreference = 'Stop'
$env:WOWF_WIZARD_TEST = '1'
$interfaceRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $interfaceRoot 'sync_from_github.ps1')
. (Join-Path $interfaceRoot 'install_wizard.ps1')
Import-Module (Join-Path $PSScriptRoot 'WowResolution.psm1') -Force

function Assert([bool]$Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Write-File([string]$Path, [string]$Text) {
    [IO.Directory]::CreateDirectory((Split-Path $Path -Parent)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function New-GameRoot([string]$Path, [string]$Flavor = 'wowf') {
    Write-File (Join-Path $Path 'Wow.exe') ''
    Write-File (Join-Path $Path '.flavor.info') "Product Flavor!STRING:0`n$Flavor`n"
}

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('wow wizard tests ' + [guid]::NewGuid().ToString('N'))
$checks = 0
$global:answers = New-Object Collections.Queue
$script:ReadAnswer = { param($p) $global:answers.Dequeue() }
try {
    $utf8 = [Text.Encoding]::UTF8
    $db = Join-Path $testRoot 'product.db'
    [IO.Directory]::CreateDirectory($testRoot) | Out-Null
    [IO.File]::WriteAllBytes($db, [byte[]](0x0A, 0x22) + $utf8.GetBytes('D:/Games/World of Warcraft') + [byte[]](0x12, 0x04) + $utf8.GetBytes('wowf'))
    $roots = @(Get-BattleNetGameRoots $db)
    Assert ($roots.Count -eq 1 -and $roots[0] -eq 'D:\Games\World of Warcraft\_forever_') 'product.db must yield the install folder with _forever_ appended'
    Assert (@(Get-BattleNetGameRoots (Join-Path $testRoot 'absent.db')).Count -eq 0) 'A missing product.db must yield nothing'
    $checks += 2

    $good = Join-Path $testRoot 'WoW\good'
    New-GameRoot $good
    $classic = Join-Path $testRoot 'classic'
    New-GameRoot $classic 'wow_classic'
    $noFlavor = Join-Path $testRoot 'noflavor'
    Write-File (Join-Path $noFlavor 'Wow.exe') ''
    $noExe = Join-Path $testRoot 'noexe'
    Write-File (Join-Path $noExe '.flavor.info') "Product Flavor!STRING:0`nwowf`n"
    Assert (Test-ForeverGameRoot $good) 'A folder with Wow.exe and the wowf flavor is a WoW: Forever root'
    Assert (-not (Test-ForeverGameRoot $classic)) 'Another flavor must be refused'
    Assert (-not (Test-ForeverGameRoot $noFlavor)) 'A folder without .flavor.info must be refused'
    Assert (-not (Test-ForeverGameRoot $noExe)) 'A folder without Wow.exe must be refused'
    $checks += 4

    $disk = Join-Path $testRoot 'd1'
    $hit = Join-Path $disk 'Games\World of Warcraft\_forever_'
    New-GameRoot $hit
    [IO.Directory]::CreateDirectory((Join-Path $hit 'Interface')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $hit 'Fonts')) | Out-Null
    $nested = Join-Path $hit 'x\_forever_'
    New-GameRoot $nested
    [IO.Directory]::CreateDirectory((Join-Path $nested 'Interface')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $nested 'Fonts')) | Out-Null
    $nearMiss = Join-Path $disk 'Other\_forever_'
    New-GameRoot $nearMiss
    [IO.Directory]::CreateDirectory((Join-Path $nearMiss 'Interface')) | Out-Null
    $inWindows = Join-Path $disk 'Windows\_forever_'
    New-GameRoot $inWindows
    [IO.Directory]::CreateDirectory((Join-Path $inWindows 'Interface')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $inWindows 'Fonts')) | Out-Null
    New-Item -ItemType Junction -Path (Join-Path $disk 'Loop') -Target $disk | Out-Null
    $global:progress = @()
    $found = @(Find-ForeverFolders @($disk) { param($r) $global:progress += $r })
    Assert ($found.Count -eq 1 -and $found[0] -eq $hit) "The scan must find only the real install, found: $($found -join ', ')"
    Assert ($global:progress.Count -eq 1) 'The scan must report progress once per root'
    $checks += 2

    $wrongFlavor = Join-Path $testRoot 'd2\_forever_'
    New-GameRoot $wrongFlavor 'wow_classic'
    [IO.Directory]::CreateDirectory((Join-Path $wrongFlavor 'Interface')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $wrongFlavor 'Fonts')) | Out-Null
    $global:scanned = $false
    $scan = { $global:scanned = $true; @($disk, (Join-Path $testRoot 'd2')) }
    $fromDb = Join-Path $testRoot 'db roots'
    New-GameRoot (Join-Path $fromDb 'World of Warcraft\_forever_')
    $dbPath = Join-Path $testRoot 'good.db'
    [IO.File]::WriteAllBytes($dbPath, [byte[]](0x0A, 0x22) + $utf8.GetBytes(($fromDb.Replace('\', '/') + '/World of Warcraft')))
    $candidates = @(Find-GameRootCandidates (Join-Path $testRoot 'nowhere') $dbPath (Join-Path $testRoot 'no default') $scan)
    Assert ($candidates.Count -eq 1 -and $candidates[0] -eq (Join-Path $fromDb 'World of Warcraft\_forever_') -and -not $global:scanned) 'A valid Battle.net record must end the search without a disk scan'
    $badDb = Join-Path $testRoot 'bad.db'
    [IO.File]::WriteAllBytes($badDb, [byte[]](0x0A, 0x22) + $utf8.GetBytes('Z:/nowhere/World of Warcraft'))
    $candidates = @(Find-GameRootCandidates (Join-Path $testRoot 'nowhere') $badDb (Join-Path $testRoot 'no default') $scan)
    Assert ($global:scanned -and $candidates.Count -eq 1 -and $candidates[0] -eq $hit) 'The scan must run when the fast sources fail and keep only valid hits'
    $global:scanned = $false
    $scanValid = $scan
    $fromScript = Join-Path $testRoot 'script game'
    New-GameRoot $fromScript
    $candidates = @(Find-GameRootCandidates (Join-Path $fromScript 'Interface') (Join-Path $testRoot 'absent.db') (Join-Path $testRoot 'no default') $scanValid)
    Assert ($global:scanned -and $candidates -notcontains $fromScript) 'The script folder counts only when it ends in _forever_\Interface'
    $scripted = Join-Path $testRoot 'S\_forever_'
    New-GameRoot $scripted
    $global:scanned = $false
    $candidates = @(Find-GameRootCandidates (Join-Path $scripted 'Interface') (Join-Path $testRoot 'absent.db') (Join-Path $testRoot 'no default') $scanValid)
    Assert ($candidates.Count -eq 1 -and $candidates[0] -eq $scripted -and -not $global:scanned) 'The script folder must be a fast source'
    $checks += 4

    $global:answers.Clear()
    $global:answers.Enqueue('1')
    Assert ((Select-GameRoot @($good)) -eq $good) 'Answer 1 must pick the first candidate'
    foreach ($answer in @('2', $noExe, $good)) { $global:answers.Enqueue($answer) }
    $text = (& { Select-GameRoot @($hit) } 6>&1 | Out-String -Width 4096)
    Assert ($text -like '*is not a WoW: Forever installation*' -and $global:answers.Count -eq 0) 'A typed folder that is not a WoW: Forever install must be refused and re-asked'
    Assert ($text -like "*$good*") 'The valid typed path must be returned after the re-ask'
    $global:answers.Clear()
    foreach ($answer in @('2', 'C:\bad|path', $good)) { $global:answers.Enqueue($answer) }
    $picked = @(& { Select-GameRoot @($hit) } 6>$null)[-1]
    Assert ($picked -eq $good -and $global:answers.Count -eq 0) 'A path that throws in GetFullPath must be re-asked'
    $global:answers.Clear()
    $global:answers.Enqueue('3')
    Assert ($null -eq (@(& { Select-GameRoot @($hit) } 6>$null)[-1])) 'Quit must return nothing'
    $global:answers.Clear()
    $global:answers.Enqueue('')
    Assert ($null -eq (@(& { Select-GameRoot @() } 6>$null)[-1])) 'A blank answer with no candidates must quit'
    $checks += 7

    $global:answers.Clear()
    foreach ($answer in @('maybe', 'N')) { $global:answers.Enqueue($answer) }
    Assert ((Read-YesNo 'Sure?' $true) -eq $false) 'An invalid answer must be re-asked'
    $global:answers.Enqueue('')
    Assert ((Read-YesNo 'Sure?' $true) -eq $true) 'A blank answer must pick the default'
    foreach ($answer in @('9', '2')) { $global:answers.Enqueue($answer) }
    Assert ((Read-Choice 'Pick' @('a', 'b') 1) -eq 2) 'An out-of-range answer must be re-asked'
    $checks += 3

    function Invoke-Wizard([string]$Root, [string]$Detected, [string[]]$Responses, [scriptblock]$Published = { $true }) {
        $global:answers.Clear()
        foreach ($response in $Responses) { $global:answers.Enqueue($response) }
        $captured = @(Get-WizardAnswers $Root $Detected $Published 6>&1)
        $global:wizardOutput = ($captured | Where-Object { $_ -is [Management.Automation.InformationRecord] } | Out-String -Width 4096)
        return @($captured | Where-Object { $_ -isnot [Management.Automation.InformationRecord] })[-1]
    }
    $envMap = "WTF_MAP_VERSION=1`nWTF_TEXT_0000001=`"a`"`n"
    $ownerEnv = "WTF_IS_GITHUB_OWNER=True`n" + $envMap
    $bare = Join-Path $testRoot 'answers bare'
    [IO.Directory]::CreateDirectory($bare) | Out-Null
    $withEnv = Join-Path $testRoot 'answers env'
    Write-File (Join-Path $withEnv 'Interface\.env') $ownerEnv
    Write-File (Join-Path $withEnv 'WTF\Account\ACC\SavedVariables\x.lua') ''
    $player = Join-Path $testRoot 'answers player'
    Write-File (Join-Path $player 'WTF\Account\ACC\SavedVariables\x.lua') ''
    $twoAccounts = Join-Path $testRoot 'answers two accounts'
    foreach ($account in 'AAA', 'BBB') { Write-File (Join-Path $twoAccounts "WTF\Account\$account\SavedVariables\x.lua") '' }
    Write-File (Join-Path $twoAccounts 'WTF\Account\SavedVariables\global.lua') ''

    $answer = Invoke-Wizard $withEnv '2560x1440' @('1', 'n', '2')
    Assert ($answer.AddOns -eq 'Replace' -and $answer.Settings -eq 'Off' -and $null -eq $answer.Resolution -and $answer.AutoUpdate -eq 'Off') 'Delete yes, settings no, auto-update off must map to Replace/Off/null/Off'
    Assert ($global:answers.Count -eq 0) 'Settings no must not ask for a resolution'
    $answer = Invoke-Wizard $withEnv '2560x1440' @('1', '', '1')
    Assert ($answer.Settings -eq 'Off' -and $null -eq $answer.Resolution -and $global:answers.Count -eq 0) 'A blank settings answer must default to No and skip the resolution question'
    $checks += 1
    $answer = Invoke-Wizard $withEnv '2560x1440' @('2', 'y', '', '1', '')
    Assert ($answer.AddOns -eq 'Keep' -and $answer.Settings -eq 'InSync' -and $answer.Resolution -eq '2560x1440' -and $answer.AutoUpdate -eq 'On') 'A blank resolution answer must take the detected supported size'
    $answer = Invoke-Wizard $withEnv '3440x1440' @('1', 'y', '', '1', '')
    Assert ($answer.Resolution -eq 'Auto' -and $global:wizardOutput -like '*your screen resolution is not yet supported, may have issues*') 'An unsupported display must default to Other and warn'
    $answer = Invoke-Wizard $withEnv '2560x1440' @('1', 'y', '4', '1', '')
    Assert ($answer.Resolution -eq 'Auto' -and $global:wizardOutput -like '*your screen resolution is not yet supported, may have issues*') 'Choosing Other must warn and map to Auto'
    $answer = Invoke-Wizard $withEnv '2560x1440' @('1', 'y', '', '1', '1')
    Assert ($answer.Settings -eq 'InSync' -and $global:wizardOutput -like '*The size you picked is applied at every sign-in; run this wizard again to change it.*') 'An in-sync choice must say the size is applied at every sign-in'
    $answer = Invoke-Wizard $withEnv '2560x1440' @('1', 'y', '', '1', '2')
    Assert ($answer.Settings -eq 'SelfHosted' -and $global:wizardOutput -like '*The size you picked is applied now.*' -and $global:wizardOutput -notlike '*picked is applied at every sign-in*') 'A self-hosted choice must say the size is applied now'
    Assert ($global:wizardOutput -like '*answering Yes to the default settings applies the defaults again over your own changes*' -and $global:wizardOutput -like '*answer No to keep your own settings*' -and $global:wizardOutput -like '*change the resolution in the game*') 'A self-hosted choice must warn that running the wizard again with Yes applies the defaults again'
    $checks += 8

    $sourceOwner = Join-Path $testRoot 'answers source owner'
    Write-File (Join-Path $sourceOwner 'WTF\Account\ACC\SavedVariables\x.lua') ''
    $sourceState = Get-StateDirectory $sourceOwner
    Save-SyncState $sourceState @{ envSource = 'user@source.invalid' }
    $global:publishedAsked = $false
    try {
        $answer = Invoke-Wizard $sourceOwner '2560x1440' @('1', 'y', '', '1', '') { $global:publishedAsked = $true; $false }
        Assert ($answer.Settings -eq 'InSync' -and -not $answer.SettingsAccount -and $global:wizardOutput -notlike '*Which account*' -and -not $global:publishedAsked -and $global:answers.Count -eq 0) 'An owner PC with a stored envSource and no .env must be asked no player questions'
        $args = Get-InstallArguments 'x.ps1' $sourceOwner $answer
        Assert ($args -notcontains '-SettingsAccount') 'An owner PC with a stored envSource must not pass -SettingsAccount'
    } finally {
        if (Test-Path -LiteralPath $sourceState) { Remove-Item -LiteralPath $sourceState -Recurse -Force }
    }
    $checks += 2

    $roleOwner = Join-Path $testRoot 'answers role owner'
    Write-File (Join-Path $roleOwner 'WTF\Account\ACC\SavedVariables\x.lua') ''
    $roleState = Get-StateDirectory $roleOwner
    Save-SyncState $roleState @{ settingsRole = 'owner'; envSource = $null }
    $global:publishedAsked = $false
    try {
        $answer = Invoke-Wizard $roleOwner '2560x1440' @('1', 'y', '', '1', '')
        Assert ($answer.Settings -eq 'InSync' -and -not $answer.SettingsAccount -and $global:wizardOutput -notlike '*Which account*' -and -not $global:publishedAsked -and $global:answers.Count -eq 0) 'A stored owner role without .env or source must be asked no player questions'
        $answer = Invoke-Wizard $roleOwner '2560x1440' @('1', 'y', '', '1', '') { $global:publishedAsked = $true; $false }
        Assert (-not $global:publishedAsked -and $answer.Settings -eq 'InSync') 'A stored owner role must never call the published-map probe'
    } finally {
        if (Test-Path -LiteralPath $roleState) { Remove-Item -LiteralPath $roleState -Recurse -Force }
    }
    $checks += 2

    $answer = Invoke-Wizard $player '2560x1440' @('1', 'y', '', '1', '1')
    Assert ($answer.Settings -eq 'InSync' -and $answer.SettingsAccount -eq 'ACC' -and $global:answers.Count -eq 0 -and $global:wizardOutput -notlike '*Which account*') 'One account folder must be used without asking'
    $answer = Invoke-Wizard $bare '2560x1440' @('1', 'y', '1')
    Assert ($answer.Settings -eq 'Off' -and $null -eq $answer.SettingsAccount -and $null -eq $answer.Resolution -and $global:answers.Count -eq 0) 'No account folder must fall back to settings off without a resolution prompt'
    Assert ((@($answer.Notes) -join '|') -like '*log in once, enter the world and log out*') 'The fallback must be explained'
    $halfAccount = Join-Path $testRoot 'answers half account'
    [IO.Directory]::CreateDirectory((Join-Path $halfAccount 'WTF\Account\ACC')) | Out-Null
    $answer = Invoke-Wizard $halfAccount '2560x1440' @('1', 'y', '1')
    Assert ($answer.Settings -eq 'Off' -and $null -eq $answer.SettingsAccount -and (@($answer.Notes) -join '|') -like '*enter the world and log out*') 'An account folder without SavedVariables must not be offered'
    $answer = Invoke-Wizard $twoAccounts '2560x1440' @('1', 'y', '2', '', '1', '')
    Assert ($answer.SettingsAccount -eq 'BBB' -and $global:wizardOutput -like '*Which account should receive the settings?*' -and $global:wizardOutput -like '*AAA*' -and $global:wizardOutput -like '*BBB*' -and $global:wizardOutput -notlike '*SavedVariables*') 'Several account folders must be offered, without the account-wide SavedVariables folder'
    $checks += 4

    $answer = Invoke-Wizard $player '2560x1440' @('1', 'y', '', '1', '')
    Assert ($answer.Settings -eq 'SelfHosted' -and $global:wizardOutput -like '*Keep your settings in sync with GitHub?*') 'A blank sync answer must default to self-hosted for a player'
    $answer = Invoke-Wizard $player '2560x1440' @('1', 'y', '', '1', '1')
    Assert ($answer.Settings -eq 'InSync') 'Choosing 1 must select in-sync'
    $answer = Invoke-Wizard $withEnv '2560x1440' @('1', 'y', '', '1', '')
    Assert ($answer.Settings -eq 'InSync' -and $null -eq $answer.SettingsAccount -and $global:wizardOutput -notlike '*Which account*') 'A blank sync answer must default to in-sync for an owner, who is never asked for an account'
    $answer = Invoke-Wizard $player '2560x1440' @('1', 'y', '', '2')
    Assert ($answer.Settings -eq 'SelfHosted' -and $global:answers.Count -eq 0 -and $global:wizardOutput -notlike '*Keep your settings in sync*') 'Auto-update off must mean self-hosted without asking'
    $answer = Invoke-Wizard $player '2560x1440' @('1', 'n', '1')
    Assert ($answer.Settings -eq 'Off' -and $global:answers.Count -eq 0 -and $global:wizardOutput -notlike '*Keep your settings in sync*') 'Settings no must never ask the sync question'
    $checks += 5

    $answer = Invoke-Wizard $player '2560x1440' @('1', 'y', '1') { $false }
    Assert ($answer.Settings -eq 'Off' -and $null -eq $answer.SettingsAccount -and $null -eq $answer.Resolution -and $global:answers.Count -eq 0) 'Unpublished default settings must turn a player Yes into Settings Off without more questions'
    Assert ($global:wizardOutput -like '*The default settings are not published yet; continuing without them.*') 'The unpublished defaults must be explained'
    $answer = Invoke-Wizard $withEnv '2560x1440' @('1', 'y', '', '1', '') { $false }
    Assert ($answer.Settings -eq 'InSync' -and $global:wizardOutput -notlike '*not published yet*') 'An owner must keep Settings On while the defaults are unpublished'
    $published = Join-Path $testRoot 'published source'
    Assert (-not (Test-DefaultSettingsPublished $published)) 'A source without Interface/Settings/public-map.env is not published'
    Write-File (Join-Path $published 'Interface\Settings\public-map.env') "WTF_MAP_VERSION=1`nWTF_PUBLIC_MAP=1`n"
    Assert (Test-DefaultSettingsPublished $published) 'A source with the public map is published'
    $unpublished = Join-Path $testRoot 'unpublished source'
    foreach ($relative in @('sync_from_github.ps1', 'tools\WowResolution.psm1')) { Write-File (Join-Path $unpublished "Interface\$relative") (Get-Content -LiteralPath (Join-Path $interfaceRoot $relative) -Raw) }
    $unpublishedGame = Join-Path $testRoot 'WoW\unpublished game'
    New-GameRoot $unpublishedGame
    Write-File (Join-Path $unpublishedGame 'WTF\Account\ACC\SavedVariables\x.lua') ''
    $global:answers.Clear()
    foreach ($answer in @('1', '1', 'y', '1', 'y')) { $global:answers.Enqueue($answer) }
    $global:installArguments = $null
    $unpublishedRun = Start-InstallWizard $unpublished { @($unpublishedGame) } { '2560x1440' } { param($Arguments) $global:installArguments = $Arguments; 0 } 6>$null
    Assert ($unpublishedRun.Status -eq 'Installed' -and $global:installArguments[($global:installArguments.IndexOf('-Settings')) + 1] -eq 'Off' -and $global:installArguments -notcontains '-SettingsAccount') "The wizard must check the source for the public map and fall back to Settings Off: $($unpublishedRun.Message) $($global:installArguments -join ' ')"
    $checks += 7

    $noAccount = Join-Path $testRoot 'answers noaccount'
    Write-File (Join-Path $noAccount 'Interface\.env') $ownerEnv
    $answer = Invoke-Wizard $noAccount '2560x1440' @('1', 'y', '1', '2')
    Assert ((@($answer.Notes) -join '|') -like '*start WoW, log in once and exit, then run this wizard again*') 'A missing account folder must be explained for auto-update off'
    $answer = Invoke-Wizard $noAccount '2560x1440' @('1', 'y', '1', '1', '')
    Assert ((@($answer.Notes) -join '|') -like '*the settings are applied at your next Windows sign-in*') 'A missing account folder must be explained for auto-update on'
    $checks += 2

    $arguments = @(Get-InstallArguments 'C:\t\s.ps1' 'D:\G\_forever_' ([pscustomobject]@{ AddOns = 'Keep'; Settings = 'SelfHosted'; SettingsAccount = 'ACC'; Resolution = 'Auto'; AutoUpdate = 'Off' }))
    $expected = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'C:\t\s.ps1', '-Mode', 'Install', '-GameRoot', 'D:\G\_forever_', '-AddOns', 'Keep', '-AutoUpdate', 'Off', '-Settings', 'SelfHosted', '-SettingsAccount', 'ACC', '-Resolution', 'Auto')
    Assert (($arguments -join '|') -ceq ($expected -join '|')) "Install arguments wrong: $($arguments -join ' ')"
    $arguments = @(Get-InstallArguments 'C:\t\s.ps1' 'D:\G\_forever_' ([pscustomobject]@{ AddOns = 'Replace'; Settings = 'Off'; SettingsAccount = $null; Resolution = $null; AutoUpdate = 'On' }))
    Assert ($arguments -notcontains '-Resolution' -and $arguments -notcontains '-SettingsAccount' -and $arguments[-1] -eq 'Off') 'No resolution or account must mean no -Resolution or -SettingsAccount argument'
    $checks += 2

    $source = Get-Content -LiteralPath (Join-Path $interfaceRoot 'install_wizard.ps1') -Raw
    $wizardAst = [Management.Automation.Language.Parser]::ParseInput($source, [ref]$null, [ref]$null)
    $exits = @($wizardAst.FindAll({ param($node) $node -is [Management.Automation.Language.ExitStatementAst] }, $true))
    Assert ($exits.Count -eq 0 -and $null -eq $wizardAst.ParamBlock) 'The wizard must not call exit or declare script parameters'
    $declared = @($wizardAst.FindAll({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object Name)
    Assert ($declared -notcontains 'Read-EnvText' -and $declared -notcontains 'Write-EnvFile' -and $declared -contains 'Read-AccountFolder') 'The wizard must no longer ask for or write a .env, and must pick an account folder'
    Assert ($source.Split("`n").Count -le 400) 'The wizard must stay at or under 400 lines'
    $checks += 3

    $installFolders = { @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'wowf-install-*' -ErrorAction SilentlyContinue).Count }
    $foldersBefore = & $installFolders
    $unreachable = Start-InstallWizard (Join-Path $testRoot 'no such source') { @() } { '2560x1440' } { param($Arguments) 0 } 6>$null
    Assert ($unreachable.Status -eq 'Failed' -and $unreachable.Message -like "Couldn't reach GitHub*") "A missing source must fail with the GitHub message: $($unreachable.Message)"
    Assert ((& $installFolders) -eq $foldersBefore) 'A failed download must leave no wowf-install folder'
    $checks += 2

    $global:elevated = @()
    $elevate = { param($Root, $User) $global:elevated += , @($Root, $User); 0 }
    Assert ((Grant-GameRootAccess $good $elevate) -eq $true -and $global:elevated.Count -eq 0) 'A writable folder needs no grant'
    $global:answers.Clear()
    $global:answers.Enqueue('n')
    $text = (& {
        function Test-DirectoryWritable { $false }
        $global:grantResult = Grant-GameRootAccess $good $elevate
    } 6>&1 | Out-String -Width 4096)
    Assert ($global:grantResult -eq $false -and $global:elevated.Count -eq 0 -and $text -like '*icacls*') 'A declined grant must change nothing and print the icacls command'
    $global:answers.Enqueue('y')
    & {
        function Test-DirectoryWritable { $false }
        $global:grantResult = Grant-GameRootAccess $good $elevate 6>$null
    }
    Assert ($global:elevated.Count -eq 1 -and $global:elevated[0][0] -eq $good -and $global:elevated[0][1] -eq [Security.Principal.WindowsIdentity]::GetCurrent().Name) 'The grant must run for the current user on the confirmed folder'
    $global:answers.Enqueue('y')
    $text = (& {
        function Test-DirectoryWritable { $false }
        $global:grantResult = Grant-GameRootAccess $good { throw 'The operation was canceled by the user' }
    } 6>&1 | Out-String -Width 4096)
    Assert ($global:grantResult -eq $false -and $text -like '*icacls*') 'A cancelled UAC prompt must print the manual command and return false'
    $global:answers.Enqueue('y')
    $text = (& {
        function Test-DirectoryWritable { $false }
        $global:grantResult = Grant-GameRootAccess $good { 5 }
    } 6>&1 | Out-String -Width 4096)
    Assert ($global:grantResult -eq $false -and $text -like '*exited with code 5*' -and $text -like '*icacls "*') 'A failing icacls must print the manual command and return false'
    $checks += 4

    $global:wingetCalls = 0
    $global:answers.Clear()
    foreach ($answer in @('n', 'n')) { $global:answers.Enqueue($answer) }
    $tools = & {
        function Find-Tool { param($Name, $Hint) $null }
        Install-MissingTools $true { $global:wingetCalls++; 0 } 6>$null
    }
    Assert (-not $tools.Ready -and $tools.Commands -contains 'winget install --id Git.Git -e' -and $tools.Commands -contains 'winget install --id astral-sh.uv -e' -and $global:wingetCalls -eq 0) 'Declined prerequisites must be listed as commands and never installed'
    $checks += 1

    $local = Join-Path $testRoot 'local source'
    foreach ($relative in @('sync_from_github.ps1', 'tools\WowResolution.psm1')) { Write-File (Join-Path $local "Interface\$relative") (Get-Content -LiteralPath (Join-Path $interfaceRoot $relative) -Raw) }
    $saved = Save-WizardScripts $local (Join-Path $testRoot 'saved')
    Assert ($saved -eq (Join-Path $testRoot 'saved\sync_from_github.ps1') -and (Test-Path -LiteralPath $saved) -and (Test-Path -LiteralPath (Join-Path $testRoot 'saved\tools\WowResolution.psm1'))) 'The wizard must save both scripts'
    $checks += 1

    $tempBefore = @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'wowf-install-*' | ForEach-Object Name)
    $global:answers.Clear()
    foreach ($answer in @('1', '1', 'n', '1', 'y')) { $global:answers.Enqueue($answer) }
    $failedRun = Start-InstallWizard $local { @($good) } { '2560x1440' } { param($Arguments) throw 'boom' } 6>$null
    $tempAfter = @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'wowf-install-*' | ForEach-Object Name)
    Assert ($failedRun.Status -eq 'Failed' -and $failedRun.Message -like '*boom*') 'A failing install must return Failed with its message'
    Assert (@($tempAfter | Where-Object { $tempBefore -notcontains $_ }).Count -eq 0) 'The wizard must delete its temporary folder'
    $checks += 2

    $global:answers.Clear()
    foreach ($answer in @('1', '1', 'n', '1', 'y')) { $global:answers.Enqueue($answer) }
    $exitRun = Start-InstallWizard $local { @($good) } { '2560x1440' } { param($Arguments) 1 } 6>$null
    Assert ($exitRun.Status -eq 'Failed' -and $exitRun.Message -like '*exit code 1*Backups:*') "A failing install script must return Failed with its exit code and the backup folder: $($exitRun.Message)"
    function New-OverrideSource([string]$Path, [string]$Override) {
        Write-File (Join-Path $Path 'Interface\tools\WowResolution.psm1') (Get-Content -LiteralPath (Join-Path $interfaceRoot 'tools\WowResolution.psm1') -Raw)
        $guard = "if (`$MyInvocation.InvocationName -eq '.') { return }"
        $original = Get-Content -LiteralPath (Join-Path $interfaceRoot 'sync_from_github.ps1') -Raw
        Assert ($original.Contains($guard)) 'The dot-source guard moved; update New-OverrideSource'
        Write-File (Join-Path $Path 'Interface\sync_from_github.ps1') $original.Replace($guard, "$Override`n$guard")
    }
    $unwritableSource = Join-Path $testRoot 'unwritable source'
    New-OverrideSource $unwritableSource 'function Test-DirectoryWritable([string]$Path) { return $false }'
    $global:answers.Clear()
    foreach ($answer in @('1', 'n')) { $global:answers.Enqueue($answer) }
    $declinedRun = Start-InstallWizard $unwritableSource { @($good) } { '2560x1440' } { param($Arguments) throw "must not run" } 6>$null
    Assert ($declinedRun.Status -eq 'Cancelled' -and $declinedRun.Message -like '*cannot write*Nothing was changed*') "Declining the permission grant must cancel the wizard: $($declinedRun.Message)"
    $runningSource = Join-Path $testRoot 'running source'
    New-OverrideSource $runningSource 'function Test-InstallationRunning([string]$Root) { return $true }'
    $global:answers.Clear()
    foreach ($answer in @('1', '', 'q')) { $global:answers.Enqueue($answer) }
    $runningRun = Start-InstallWizard $runningSource { @($good) } { '2560x1440' } { param($Arguments) throw "must not run" } 6>$null
    Assert ($runningRun.Status -eq 'Cancelled' -and $runningRun.Message -like '*WoW is running*' -and $global:answers.Count -eq 0) "Quitting the Close WoW prompt must cancel after it was asked again: $($runningRun.Message)"
    $checks += 3

    $outputSource = Join-Path $testRoot 'output source'
    foreach ($relative in @('tools\WowResolution.psm1')) { Write-File (Join-Path $outputSource "Interface\$relative") (Get-Content -LiteralPath (Join-Path $interfaceRoot $relative) -Raw) }
    Write-File (Join-Path $outputSource 'Interface\sync_from_github.ps1') ("[CmdletBinding()]`r`nparam([string]`$Mode, [string]`$GameRoot, [string]`$AddOns, [string]`$Settings, [string]`$AutoUpdate, [string]`$Resolution)`r`nif (`$Mode) { Write-Output 'WIZARD-INSTALL-MARKER'; exit 0 }`r`n")
    $global:answers.Clear()
    foreach ($answer in @('1', '1', 'n', '1', 'y')) { $global:answers.Enqueue($answer) }
    $outputTranscript = Join-Path $testRoot 'wizard.transcript'
    Start-Transcript -LiteralPath $outputTranscript | Out-Null
    try { Start-InstallWizard $outputSource { @($good) } { '2560x1440' } 6>&1 | Out-Null } finally { Stop-Transcript | Out-Null }
    Assert ((Get-Content -LiteralPath $outputTranscript -Raw) -like '*WIZARD-INSTALL-MARKER*') 'The default install runner must show the Install output to the player'
    $checks += 1

    Assert ($script:WizardSourceBase -ceq 'https://raw.githubusercontent.com/rexsun/wow_forever/main') 'The wizard must download from the official repository only'
    $wizardPath = Join-Path $interfaceRoot 'install_wizard.ps1'
    $parseErrors = $null
    $wizardAst = [Management.Automation.Language.Parser]::ParseFile($wizardPath, [ref]$null, [ref]$parseErrors)
    $grant = $wizardAst.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Grant-GameRootAccess' }, $true)
    $elevatedDefault = $grant.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'RunElevated' } | ForEach-Object { $_.DefaultValue.Extent.Text }
    Assert ($elevatedDefault -like '*icacls.exe -Verb RunAs*' -and $elevatedDefault -like '*(OI)(CI)M*') 'The elevated default must run icacls with Modify on the game folder'
    Assert ([regex]::Matches((Get-Content -LiteralPath $wizardPath -Raw), '-Verb RunAs').Count -eq 1) 'The wizard must ask for elevation in exactly one place'
    $checks += 3

    $git = (Get-Command git -CommandType Application | Select-Object -First 1).Source
    function Invoke-TestGit([string]$Root, [string[]]$Arguments) {
        $result = Invoke-Native $git (@('-C', $Root, '-c', 'user.name=test', '-c', 'user.email=test@example.invalid') + $Arguments)
        if ($result.Code -ne 0) { throw "git $($Arguments -join ' ') failed: $($result.Error)" }
    }
    function Copy-RepoFiles([string]$Upstream) {
        Copy-Item -LiteralPath (Join-Path (Split-Path $interfaceRoot -Parent) '.gitignore') -Destination (Join-Path $Upstream '.gitignore') -Force
        foreach ($relative in @('sync_from_github.ps1', 'sync_from_github.vbs', 'tools\WowResolution.psm1')) {
            Write-File (Join-Path $Upstream "Interface\$relative") (Get-Content -LiteralPath (Join-Path $interfaceRoot $relative) -Raw)
        }
    }
    function New-IntegrationGame([string]$Path) {
        New-GameRoot $Path
        Write-File (Join-Path $Path 'Interface\AddOns\Mine\m.lua') 'mine'
        Write-File (Join-Path $Path 'WTF\Config.wtf') "SET gxWindowedResolution `"3440x1440`"`r`n"
        Write-File (Join-Path $Path 'Interface\.env') $envMap
    }
    $wtfHash = { param($Game) (Get-ChildItem -LiteralPath (Join-Path $Game 'WTF') -Recurse -File | Sort-Object FullName | Get-FileHash | ForEach-Object Hash) -join ',' }
    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $integration = Join-Path $testRoot 'integration'
    $upstream = Join-Path $integration 'upstream repo'
    $game = Join-Path $integration 'World of Warcraft\_forever_'
    $olderUpstream = Join-Path $integration 'older upstream'
    $olderGame = Join-Path $integration 'Older\World of Warcraft\_forever_'
    $runReal = { param($Arguments) & $powershell @($Arguments + @('-Repository', $global:integrationRepo)) | Out-Host; $LASTEXITCODE }
    try {
        [IO.Directory]::CreateDirectory($upstream) | Out-Null
        Invoke-TestGit $upstream @('init', '-q', '-b', 'main')
        Copy-RepoFiles $upstream
        Write-File (Join-Path $upstream 'Interface\AddOns\A\a.lua') 'a = 1'
        Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":1}'
        Invoke-TestGit $upstream @('add', '-A')
        Invoke-TestGit $upstream @('commit', '-q', '-m', 'initial')
        New-IntegrationGame $game
        $hashBefore = & $wtfHash $game
        $global:integrationRepo = $upstream
        $global:answers.Clear()
        foreach ($answer in @('1', '2', 'n', '2', 'y')) { $global:answers.Enqueue($answer) }
        $run = Start-InstallWizard $upstream { @($game) } { '2560x1440' } $runReal 6>$null
        Assert ($run.Status -eq 'Installed') "The wizard run must install: $($run.Message)"
        Assert ((Test-Path -LiteralPath (Join-Path $game 'Interface\AddOns\Mine\m.lua')) -and (Test-Path -LiteralPath (Join-Path $game 'Interface\AddOns\A\a.lua'))) 'Keep must leave the player add-on next to the pack'
        Assert ((Read-SyncState (Get-StateDirectory $game)).settings -eq 'Off') 'The settings answer must be stored for later syncs'
        Assert ($null -eq (Get-ScheduledTask -TaskName (Get-TaskName $game) -ErrorAction SilentlyContinue)) 'Auto-update off must register no sign-in task'
        Assert ((& $wtfHash $game) -eq $hashBefore) 'Settings off must leave WTF byte-identical'
        Write-File (Join-Path $upstream 'Interface\Settings\WTF\global\Config.json') '{"v":2}'
        Write-File (Join-Path $upstream 'Interface\AddOns\A\a.lua') 'a = 2'
        Invoke-TestGit $upstream @('add', '-A')
        Invoke-TestGit $upstream @('commit', '-q', '-m', 'bundle change')
        & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $game 'Interface\sync_from_github.ps1') -Mode Sync -GameRoot $game | Out-Null
        Assert ((Get-Content -LiteralPath (Join-Path $game 'Interface\AddOns\A\a.lua') -Raw) -eq 'a = 2') 'The later sync must still update the add-ons'
        Assert ((& $wtfHash $game) -eq $hashBefore) 'A later sync must leave WTF byte-identical after a bundle change'
        $checks += 7

        $global:answers.Clear()
        & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $game 'Interface\sync_from_github.ps1') -Mode Install -GameRoot $game -AutoUpdate Off -Repository $upstream | Out-Null
        Assert ((Read-SyncState (Get-StateDirectory $game)).settings -eq 'Off') 'Install without -Settings must keep a stored Off'
        Assert ((& $wtfHash $game) -eq $hashBefore) 'Install without -Settings must leave WTF byte-identical after a stored Off'
        $checks += 2

        Write-File (Join-Path $game 'Interface\AddOns\Theirs\t.lua') 'theirs'
        foreach ($answer in @('1', '1', 'n', '2', 'y')) { $global:answers.Enqueue($answer) }
        $run = Start-InstallWizard $upstream { @($game) } { '2560x1440' } $runReal 6>$null
        Assert ($run.Status -eq 'Installed') "The re-run with Delete yes must install: $($run.Message)"
        $removedFolders = @(Get-ChildItem -LiteralPath (Get-AddonBackupRoot $game) -Directory -Filter 'removed-addons-*')
        Assert (-not (Test-Path -LiteralPath (Join-Path $game 'Interface\AddOns\Theirs'))) 'A re-run with Delete yes must move an untracked add-on out of AddOns'
        Assert (@($removedFolders | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'Theirs\t.lua') }).Count -eq 1) 'The moved add-on must be in a removed-addons backup'
        Assert (Test-Path -LiteralPath (Join-Path $game 'Interface\AddOns\A\a.lua')) 'Delete yes must keep the add-ons the repository ships'
        $checks += 4

        [IO.Directory]::CreateDirectory($olderUpstream) | Out-Null
        Invoke-TestGit $olderUpstream @('init', '-q', '-b', 'main')
        Copy-Item -LiteralPath (Join-Path (Split-Path $interfaceRoot -Parent) '.gitignore') -Destination (Join-Path $olderUpstream '.gitignore')
        Write-File (Join-Path $olderUpstream 'Interface\sync_from_github.ps1') "[CmdletBinding()]`r`nparam([string]`$Mode, [string]`$GameRoot, [string]`$Branch)`r`nWrite-Output 'old script'`r`n"
        Write-File (Join-Path $olderUpstream 'Interface\AddOns\A\a.lua') 'a = 1'
        Invoke-TestGit $olderUpstream @('add', '-A')
        Invoke-TestGit $olderUpstream @('commit', '-q', '-m', 'old')
        New-IntegrationGame $olderGame
        Initialize-Checkout $git $olderGame $olderUpstream { $false }
        Copy-RepoFiles $olderUpstream
        Invoke-TestGit $olderUpstream @('add', '-A')
        Invoke-TestGit $olderUpstream @('commit', '-q', '-m', 'new script')
        $global:integrationRepo = $olderUpstream
        $global:answers.Clear()
        foreach ($answer in @('1', '2', 'n', '2', 'y')) { $global:answers.Enqueue($answer) }
        $run = Start-InstallWizard $olderUpstream { @($olderGame) } { '2560x1440' } $runReal 6>$null
        Assert ($run.Status -eq 'Installed') "Re-running on an older checkout must update the in-repo script first: $($run.Message)"
        Assert ((Read-SyncState (Get-StateDirectory $olderGame)).settings -eq 'Off') 'The re-run must store the settings answer'
        $checks += 2

        $uvTool = Get-Command uv -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        $uvPython = if ($uvTool) { Invoke-Native $uvTool.Source @('python', 'find', '--no-project', '>=3.13') } else { $null }
        if (-not $uvPython -or $uvPython.Code -ne 0 -or -not $uvPython.Output.Trim()) {
            Write-Output 'SKIPPED the public default settings integration run: it needs uv with a Python 3.13 or newer.'
        } else {
            $python = $uvPython.Output.Trim()
            $sourceGame = Join-Path $integration 'settings source\_forever_'
            New-GameRoot $sourceGame
            Invoke-TestGit $sourceGame @('init', '-q')
            Write-File (Join-Path $sourceGame '.gitignore') "/WTF/`n/Interface/.env*`n"
            Write-File (Join-Path $sourceGame 'Interface\AddOns\YUI\YUI.toc') '## Interface: 16001'
            Write-File (Join-Path $sourceGame 'WTF\Account\SRC\SavedVariables\YUI.lua') 'YUIDB = { ["profiles"] = { ["HiddenCharacter - HiddenRealm"] = { ["scale"] = 0.8, ["enabled"] = true, }, }, }'
            $exported = Invoke-Native $python @((Join-Path $interfaceRoot 'tools\wtf_settings.py'), 'export', '--game-root', $sourceGame, '--state', (Join-Path $integration 'export state'))
            Assert ($exported.Code -eq 0 -and $exported.Output -notmatch 'Public map not published') "The real export must publish the bundle and the public map: $($exported.Output)"
            Assert (Test-Path -LiteralPath (Join-Path $sourceGame 'Interface\Settings\public-map.env')) 'The real export must write public-map.env'

            $publicUpstream = Join-Path $integration 'public upstream'
            [IO.Directory]::CreateDirectory($publicUpstream) | Out-Null
            Invoke-TestGit $publicUpstream @('init', '-q', '-b', 'main')
            Copy-RepoFiles $publicUpstream
            foreach ($relative in @('watch_wtf_settings.ps1', 'watch_wtf_settings.vbs', 'tools\wtf_settings.py', 'tools\public_map.py', 'tools\character_ui_baseline.py')) {
                Write-File (Join-Path $publicUpstream "Interface\$relative") (Get-Content -LiteralPath (Join-Path $interfaceRoot $relative) -Raw)
            }
            Copy-Item -LiteralPath (Join-Path $sourceGame 'Interface\AddOns\YUI') -Destination (Join-Path $publicUpstream 'Interface\AddOns\YUI') -Recurse
            Copy-Item -LiteralPath (Join-Path $sourceGame 'Interface\Settings') -Destination (Join-Path $publicUpstream 'Interface\Settings') -Recurse
            Invoke-TestGit $publicUpstream @('add', '-A')
            Invoke-TestGit $publicUpstream @('commit', '-q', '-m', 'public settings')
            Assert ((Invoke-Native $git @('-C', $publicUpstream, 'ls-files', 'Interface/Settings/public-map.env')).Output -match 'public-map\.env') 'The upstream must track the public map'

            $publicGame = Join-Path $integration 'Public\World of Warcraft\_forever_'
            New-GameRoot $publicGame
            Write-File (Join-Path $publicGame 'WTF\Config.wtf') "SET gxWindowedResolution `"3440x1440`"`r`n"
            Write-File (Join-Path $publicGame 'WTF\Account\ACC\SavedVariables\placeholder.lua') ''
            $global:integrationRepo = $publicUpstream
            $previousStateDir = $env:WTF_SETTINGS_STATE_DIR
            $env:WTF_SETTINGS_STATE_DIR = Join-Path $integration 'watcher state'
            try {
                $global:answers.Clear()
                foreach ($answer in @('1', '2', 'y', '1', '1', '', 'y')) { $global:answers.Enqueue($answer) }
                $run = Start-InstallWizard $publicUpstream { @($publicGame) } { '2560x1440' } $runReal 6>$null
                Assert ($run.Status -eq 'Installed') "A player without .env must install the public default settings: $($run.Message)"
                $restored = Join-Path $publicGame 'WTF\Account\ACC\SavedVariables\YUI.lua'
                Assert (Test-Path -LiteralPath $restored) 'The public defaults must be written into the player account folder'
                $restoredText = Get-Content -LiteralPath $restored -Raw
                Assert ($restoredText -match '\["scale"\] = 0\.8' -and $restoredText -match 'Forever \d+' -and $restoredText -notmatch 'HiddenCharacter|HiddenRealm') 'The restored settings must carry the values and the neutral profile name'
                $installed = Read-SyncState (Get-StateDirectory $publicGame)
                Assert ($installed.settings -eq 'SelfHosted' -and $installed.settingsAccount -eq 'ACC' -and $installed.selfHostedTree) 'The wizard run must store the self-hosted choice, the account and the restored bundle'
                Assert (-not (Test-Path -LiteralPath (Join-Path $publicGame 'Interface\.env'))) 'A player install must never create a private .env'
                $publicHash = & $wtfHash $publicGame
                Write-File (Join-Path $publicUpstream 'Interface\Settings\WTF\global\Config.json') '{"v":2}'
                Invoke-TestGit $publicUpstream @('add', '-A')
                Invoke-TestGit $publicUpstream @('commit', '-q', '-m', 'bundle change')
                & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $publicGame 'Interface\sync_from_github.ps1') -Mode Sync -GameRoot $publicGame | Out-Null
                Assert ((& $wtfHash $publicGame) -eq $publicHash) 'A later sync of a self-hosted player must leave WTF byte-identical after a bundle change'
                $checks += 9
            } finally {
                $env:WTF_SETTINGS_STATE_DIR = $previousStateDir
                Unregister-ScheduledTask -TaskName (Get-TaskName $publicGame) -Confirm:$false -ErrorAction SilentlyContinue
                $publicState = Get-StateDirectory $publicGame
                if (Test-Path -LiteralPath $publicState) { Remove-Item -LiteralPath $publicState -Recurse -Force }
                $profileSettings = Join-Path $env:LOCALAPPDATA ('WowSettings\' + (Get-InstallationId $publicGame))
                if (Test-Path -LiteralPath $profileSettings) { Remove-Item -LiteralPath $profileSettings -Recurse -Force }
                Assert ($null -eq (Get-ScheduledTask -TaskName (Get-TaskName $publicGame) -ErrorAction SilentlyContinue)) 'The integration run must leave no sign-in task behind'
                $checks += 1
            }
        }
    } finally {
        foreach ($installed in @($game, $olderGame)) {
            $stateFolder = Get-StateDirectory $installed
            if (Test-Path -LiteralPath $stateFolder) { Remove-Item -LiteralPath $stateFolder -Recurse -Force }
        }
    }
} finally {
    $resolved = [IO.Path]::GetFullPath($testRoot)
    $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    if (-not $resolved.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Test cleanup escaped the temporary directory.' }
    if (Test-Path -LiteralPath $resolved) {
        $loop = Join-Path $resolved 'd1\Loop'
        if (Test-Path -LiteralPath $loop) { [IO.Directory]::Delete($loop) }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
Write-Output "$checks wizard checks passed."
