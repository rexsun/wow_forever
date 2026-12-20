$ErrorActionPreference = 'Stop'
$env:WOWF_WIZARD_TEST = '1'
$interfaceRoot = Split-Path $PSScriptRoot -Parent
. (Join-Path $interfaceRoot 'sync_from_github.ps1')
. (Join-Path $interfaceRoot 'install_wizard.ps1')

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

    $good = Join-Path $testRoot 'good'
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
