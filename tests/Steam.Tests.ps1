# Run with Windows PowerShell 5.1 or PowerShell 7+: no external test framework.
$ErrorActionPreference = 'Stop'
$source = Join-Path (Split-Path $PSScriptRoot -Parent) 'GameRelocator.ps1'
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($source, [ref]$null, [ref]$parseErrors)
if ($parseErrors.Count) { throw ($parseErrors | Out-String) }
# Load functions without running the CLI or touching installed launcher records.
foreach ($node in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
    . ([scriptblock]::Create($node.Extent.Text))
}
$realAssertClosed = ${function:Assert-SteamClosed}
$realWriteManifest = ${function:Write-SteamManifest}
function Write-Color([string]$Text, $Color) { }
$script:checks = 0
function Assert($Condition, [string]$Message) {
    if (-not $Condition) { throw "FAILED: $Message" }
    $script:checks++
}
function Assert-Throws([scriptblock]$Action, [string]$Pattern) {
    try { & $Action } catch {
        Assert ($_.Exception.Message -match $Pattern) ("Expected '$Pattern', got: " + $_.Exception.Message)
        return
    }
    throw "FAILED: Expected exception matching $Pattern"
}

$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('GameRelocator-SteamTests-' + [guid]::NewGuid().ToString('N'))
$script:fixtureRoot = Join-Path $testRoot 'Steam'
$secondLibrary = Join-Path $testRoot 'Library Two'
$legacyLibrary = Join-Path $testRoot 'Legacy Library'
$DryRun = $false
$Force = $false
function Get-SteamRoot { return $script:fixtureRoot }
function Assert-SteamClosed { }
try {
    foreach ($root in @($fixtureRoot, $secondLibrary, $legacyLibrary)) {
        $null = New-Item -ItemType Directory -Path (Join-Path $root 'steamapps\common') -Force
    }
    $libraryData = [ordered]@{libraryfolders=[ordered]@{
        '0'=[ordered]@{path=$fixtureRoot; apps=[ordered]@{}}
        '1'=[ordered]@{path=$secondLibrary; apps=[ordered]@{}}
        '2'=$legacyLibrary
    }}
    Write-Utf8NoBom (Join-Path $fixtureRoot 'steamapps\libraryfolders.vdf') (ConvertTo-SteamVdf $libraryData)
    Assert (@(Get-SteamLibraries).Count -eq 3) 'Discover current and legacy library entries'

    $vdf = '// comment' + "`n" + '"root" { "value" "C:\\Games\\quoted \"name\" {x}" /* comment */ "empty" {} "unknown" { key value } }'
    $parsed = ConvertFrom-SteamVdf $vdf
    Assert ($parsed['root']['value'] -eq 'C:\Games\quoted "name" {x}') 'Decode backslashes, quotes and braces'
    $roundTrip = ConvertFrom-SteamVdf (ConvertTo-SteamVdf $parsed)
    Assert ($roundTrip['root']['value'] -ceq $parsed['root']['value']) 'KeyValues round trip'
    Assert ($roundTrip['root']['unknown']['key'] -eq 'value') 'Preserve unknown nested fields'
    Assert ($roundTrip['root']['empty'].Count -eq 0) 'Preserve empty objects'
    Assert-Throws { ConvertFrom-SteamVdf '"root" { "key" "value"' } 'Unclosed'
    Assert-Throws { ConvertFrom-SteamVdf '"root" { "key" "unterminated' } 'Invalid'
    Assert-Throws { ConvertFrom-SteamVdf '"root" { "key" "1" "KEY" "2" }' } 'Duplicate'
    Assert-Throws { ConvertFrom-SteamVdf '}' } 'Unexpected'

    $oldFolder = Join-Path $fixtureRoot 'steamapps\common\Old Game'
    $newFolder = Join-Path $fixtureRoot 'steamapps\common\New Game'
    $crossFolder = Join-Path $secondLibrary 'steamapps\common\Game Elsewhere'
    foreach ($folder in @($oldFolder, $newFolder, $crossFolder)) {
        $null = New-Item -ItemType Directory -Path $folder
        Write-Utf8NoBom (Join-Path $folder 'content.dat') 'precious content'
    }
    $manifest = Join-Path $fixtureRoot 'steamapps\appmanifest_4321.acf'
    $gameName = 'Test ' + [char]0x2122
    $data = [ordered]@{AppState=[ordered]@{
        appid='4321'; name=$gameName; StateFlags='4'; installdir='Old Game'; buildid='987654'
        UserConfig=[ordered]@{BetaKey='dx11_non-rt'; language='english'}
        InstalledDepots=[ordered]@{'4322'=[ordered]@{manifest='18446744073709551614'; size='123456'}}
        Unknown=[ordered]@{setting='keep me'}
    }}
    Write-Utf8NoBom $manifest (ConvertTo-SteamVdf $data)
    $originalHash = (Get-FileHash -LiteralPath $manifest).Hash
    $games = @(Get-SteamGames)
    Assert ($games.Count -eq 1 -and $games[0].PathExists -and -not $games[0].IsPending) 'Discover a fully installed app'
    $DryRun = $true
    Relocate-SteamGame $games[0] $newFolder
    Assert ((Get-FileHash -LiteralPath $manifest).Hash -eq $originalHash) 'Dry run leaves manifest unchanged'
    Assert (@(Get-ChildItem -LiteralPath (Split-Path $manifest) -Filter '*.bak-*').Count -eq 0) 'Dry run creates no backups'
    $DryRun = $false
    Relocate-SteamGame $games[0] $newFolder
    $updated = ConvertFrom-SteamVdf (Get-Content -LiteralPath $manifest -Raw -Encoding UTF8)
    Assert ($updated['AppState']['installdir'] -eq 'New Game') 'Repair same-library folder name'
    Assert ($updated['AppState']['buildid'] -eq '987654') 'Preserve installed build'
    Assert ($updated['AppState']['UserConfig']['BetaKey'] -eq 'dx11_non-rt') 'Preserve branch'
    Assert ($updated['AppState']['InstalledDepots']['4322']['manifest'] -eq '18446744073709551614') 'Preserve 64-bit depot ID as text'
    Assert ($updated['AppState']['Unknown']['setting'] -eq 'keep me') 'Preserve unknown app metadata'
    Assert ($updated['AppState']['name'] -ceq $gameName) 'Preserve Unicode name'
    $backups = @(Get-ChildItem -LiteralPath (Split-Path $manifest) -Filter '*.bak-*')
    Assert ($backups.Count -eq 1 -and (Get-FileHash -LiteralPath $backups[0].FullName).Hash -eq $originalHash) 'Back up original byte-for-byte'
    $bytes = [IO.File]::ReadAllBytes($manifest)
    Assert (-not ($bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)) 'Write UTF-8 without BOM'

    $game = @(Get-SteamGames)[0]
    $DryRun = $true
    Relocate-SteamGame $game $crossFolder
    Assert ((Test-Path -LiteralPath $manifest) -and -not (Test-Path -LiteralPath (Join-Path $secondLibrary 'steamapps\appmanifest_4321.acf'))) 'Cross-library dry run changes neither library'
    $DryRun = $false
    # Exercise rollback when writing the destination fails.
    function Write-SteamManifest { throw 'Simulated destination write failure' }
    Assert-Throws { Relocate-SteamGame $game $crossFolder } 'Simulated destination write failure'
    Assert (Test-Path -LiteralPath $manifest) 'Restore source record on failed cross-library write'
    ${function:Write-SteamManifest} = $realWriteManifest
    Relocate-SteamGame $game $crossFolder
    $crossManifest = Join-Path $secondLibrary 'steamapps\appmanifest_4321.acf'
    Assert (-not (Test-Path -LiteralPath $manifest) -and (Test-Path -LiteralPath $crossManifest)) 'Move registration across libraries'
    Assert ((@(Get-SteamGames)[0]).InstallLocation -eq $crossFolder) 'Discover relocated record in second library'
    Assert ((ConvertFrom-SteamVdf (Get-Content -LiteralPath $crossManifest -Raw))['AppState']['buildid'] -eq '987654') 'Cross-library move retains build metadata'

    Copy-Item -LiteralPath $crossManifest -Destination $manifest
    Assert-Throws { Register-SteamGame $crossFolder '4321' } 'Multiple Steam manifests'
    # The fixture duplicate is archived rather than deleted, just like the tool.
    Move-Item -LiteralPath $manifest -Destination ($manifest + '.duplicate-test')
    Assert-Throws { Register-SteamGame $crossFolder '4321' '' 'public' } 'Existing Steam branch differs'
    Assert-Throws { Get-SteamTarget $testRoot '4321' } 'immediate child'
    Assert-Throws { Assert-SteamInstallDir '..\escape' } 'single folder name'
    Assert-Throws { Assert-SteamInstallDir '..' } 'single folder name'
    Assert-Throws { Assert-SteamInstallDir 'trailing.' } 'single folder name'

    $registerFolder = Join-Path $fixtureRoot 'steamapps\common\Unregistered Game'
    $null = New-Item -ItemType Directory -Path $registerFolder
    Write-Utf8NoBom (Join-Path $registerFolder 'steam_appid.txt') '1234'
    Write-Utf8NoBom (Join-Path $registerFolder 'content.dat') 'keep this'
    $registerManifest = Join-Path $fixtureRoot 'steamapps\appmanifest_1234.acf'
    $DryRun = $true
    Register-SteamGame $registerFolder '' 'New App' 'dx11_non-rt'
    Assert (-not (Test-Path -LiteralPath $registerManifest)) 'Registration dry run writes nothing'
    $DryRun = $false
    Assert-Throws { Register-SteamGame $registerFolder '9999' } 'steam_appid.txt contains 1234'
    Assert-Throws { Register-SteamGame $registerFolder '1234' '' 'bad branch' } 'Invalid Steam branch'
    Register-SteamGame $registerFolder '' 'New App' 'dx11_non-rt'
    $registered = ConvertFrom-SteamVdf (Get-Content -LiteralPath $registerManifest -Raw)
    Assert ($registered['AppState']['StateFlags'] -eq '2' -and $registered['AppState']['buildid'] -eq '0') 'Unverified registration requires discovery'
    Assert (-not $registered['AppState'].Contains('InstalledDepots')) 'Do not invent depot metadata'
    Assert ($registered['AppState']['UserConfig']['BetaKey'] -eq 'dx11_non-rt') 'Set requested branch for new registration'
    Assert ($registered['AppState']['AutoUpdateBehavior'] -eq '1') 'New registration updates only on launch'
    $registeredGame = @(Get-SteamGames | Where-Object { $_.Id -eq '1234' })[0]
    Assert ($registeredGame.IsPending) 'Expose pending discovery in listing'
    $DryRun = $true
    Unregister-SteamGame $registeredGame
    Assert (Test-Path -LiteralPath $registerManifest) 'Unregister dry run preserves manifest'
    $DryRun = $false
    Unregister-SteamGame $registeredGame
    Assert (-not (Test-Path -LiteralPath $registerManifest)) 'Archive registration on unregister'
    Assert ((Get-Content -LiteralPath (Join-Path $registerFolder 'content.dat') -Raw) -eq 'keep this') 'Unregister preserves game content'

    # Existing public-branch manifests need not have a UserConfig object.
    $publicData = [ordered]@{AppState=[ordered]@{appid='1234';name='Public';StateFlags='4';installdir='Unregistered Game';buildid='55'}}
    Write-Utf8NoBom $registerManifest (ConvertTo-SteamVdf $publicData)
    Register-SteamGame $registerFolder '1234'
    Assert ((ConvertFrom-SteamVdf (Get-Content -LiteralPath $registerManifest -Raw))['AppState']['buildid'] -eq '55') 'Existing public registration preserves build without UserConfig'

    # Exercise the actual shutdown guard using a fake process, without closing Steam.
    ${function:Assert-SteamClosed} = $realAssertClosed
    function Get-Process { [PSCustomObject]@{ProcessName='steam'} }
    Assert-Throws { Assert-SteamClosed } 'Close Steam'
    $DryRun = $true
    Assert-SteamClosed
    Assert $true 'Dry run allows running Steam'
    Write-Host ("PASS: " + $script:checks + ' Steam checks') -ForegroundColor Green
} finally {
    # Delete only the unique fixture directory created by this invocation.
    $resolvedTestRoot = [IO.Path]::GetFullPath($testRoot)
    $expectedParent = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    if ([IO.Path]::GetDirectoryName($resolvedTestRoot) -ne $expectedParent -or
        [IO.Path]::GetFileName($resolvedTestRoot) -notmatch '^GameRelocator-SteamTests-[a-f0-9]{32}$') {
        throw 'Refusing to clean up an unexpected test path.'
    }
    if (Test-Path -LiteralPath $resolvedTestRoot) { Remove-Item -LiteralPath $resolvedTestRoot -Recurse -Force }
}
