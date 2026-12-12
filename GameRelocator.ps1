<#
.SYNOPSIS
    Game Relocator - Universal PC game installation and path relocator.

.DESCRIPTION
    A unified PowerShell tool that updates game manifests and registry configurations
    across multiple PC gaming platforms (Epic Games, Ubisoft Connect, EA App / EA Play,
    Rockstar Games, and GOG Galaxy) when game folders are moved or drive letters change.

.PARAMETER List
    Lists all detected games across all platforms, their installation paths, and disk status.

.PARAMETER Platform
    Filter games by platform: 'All', 'Steam', 'Epic', 'Ubisoft', 'EA', 'Wargaming', 'Rockstar', 'GOG'.

.PARAMETER Game
    The name or ID/GUID of the game to relocate.

.PARAMETER NewPath
    The new installation folder path on disk.

.PARAMETER OldDrive
    For bulk drive migration: specify the old drive letter (e.g. D: or D).

.PARAMETER NewDrive
    For bulk drive migration: specify the new drive letter (e.g. E: or E).

.PARAMETER Register
    Register an existing Steam or Ubisoft Connect game folder on disk.

.PARAMETER Path
    The existing game folder path on disk to register.

.PARAMETER AppId
    Optional explicit Steam or Ubisoft AppId (otherwise detected from folder metadata).

.PARAMETER Name
    Optional display name for a new Steam registration (defaults to the folder name).

.PARAMETER Branch
    Steam branch for a new registration, e.g. dx11_non-rt. Defaults to public.

.PARAMETER DryRun
    Simulate the relocation process without modifying any files or registry keys.

.PARAMETER Force
    Suppress confirmation prompts and automatically proceed.

.EXAMPLE
    .\GameRelocator.ps1 -List
    Lists all detected games across all supported platforms.

.EXAMPLE
    .\GameRelocator.ps1 -Game "Need for Speed" -NewPath "E:\Games\Need for Speed"
    Relocates an EA game.

.EXAMPLE
    .\GameRelocator.ps1 -Register -Path "D:\Games\Assassins Creed Syndicate"
    Registers an existing Ubisoft Connect game folder on disk into Ubisoft Launcher.

.EXAMPLE
    .\GameRelocator.ps1 -OldDrive "D:" -NewDrive "E:"
    Batch updates all games across all platforms from drive D: to drive E:.

.EXAMPLE
    .\GameRelocator.ps1
    Launches the interactive menu.

.NOTES
    Version: 1.3.0
#>

[CmdletBinding(DefaultParameterSetName = 'Interactive')]
param(
    [Parameter(ParameterSetName = 'List')]
    [switch]$List,

    [Parameter(ParameterSetName = 'Single', Mandatory = $true)]
    [string]$Game,

    [Parameter(ParameterSetName = 'Single', Mandatory = $true)]
    [string]$NewPath,

    [Parameter(ParameterSetName = 'BulkDrive', Mandatory = $true)]
    [string]$OldDrive,

    [Parameter(ParameterSetName = 'BulkDrive', Mandatory = $true)]
    [string]$NewDrive,

    [Parameter(ParameterSetName = 'Unregister', Mandatory = $true)]
    [switch]$Unregister,

    [Parameter(ParameterSetName = 'Unregister', Mandatory = $true)]
    [string]$TargetGame,

    [Parameter(ParameterSetName = 'CleanGhosts')]
    [switch]$CleanGhosts,

    [Parameter(ParameterSetName = 'Register', Mandatory = $true)]
    [switch]$Register,

    [Parameter(ParameterSetName = 'Register', Mandatory = $true)]
    [string]$Path,

    [Parameter(ParameterSetName = 'Register')]
    [Parameter(ParameterSetName = 'Single')]
    [string]$AppId,

    [Parameter(ParameterSetName = 'Register')]
    [string]$Name,

    [Parameter(ParameterSetName = 'Register')]
    [string]$Branch,

    [Parameter()]
    [ValidateSet('All', 'Steam', 'Epic', 'Ubisoft', 'EA', 'Wargaming', 'Rockstar', 'GOG')]
    [string]$Platform = 'All',

    [Parameter()]
    [switch]$DryRun,

    [Parameter()]
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$EpicManifestDir       = 'C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests'
$EpicPendingDir        = 'C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests\Pending'
$EpicEOSItems          = 'C:\ProgramData\Epic\EpicOnlineServicesShared\InstallHelper\InstalledItems'
$UbisoftInstalls       = 'HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs'
$UbisoftBase           = 'HKLM:\SOFTWARE\WOW6432Node\Ubisoft'
$UbisoftUserInstalls   = 'HKCU:\Software\Ubisoft\Launcher\Installs'
$UbisoftUninstallKey   = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Uplay Install '
$RockstarBase          = 'HKLM:\SOFTWARE\WOW6432Node\Rockstar Games'
$EAGamesBase           = 'HKLM:\SOFTWARE\WOW6432Node\EA Games'
$EAArtsBase            = 'HKLM:\SOFTWARE\WOW6432Node\Electronic Arts'
$GOGBase               = 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games'
$WGCPreferences        = 'C:\ProgramData\Wargaming.net\GameCenter\preferences.xml'

$UbisoftKnownAppIds = @{
    'assassinscreed'             = '82'
    'assassinscreed2'            = '4'
    'assassinscreedii'           = '4'
    'assassinscreedbrotherhood'  = '26'
    'assassinscreedrevelations'  = '40'
    'assassinscreed3'            = '54'
    'assassinscreediii'          = '54'
    'assassinscreed4blackflag'   = '273'
    'assassinscreedivblackflag'  = '273'
    'assassinscreedunity'        = '720'
    'assassinscreedrogue'        = '895'
    'assassinscreedsyndicate'    = '1875'
    'assassinscreedorigins'      = '3539'
    'assassinscreedodyssey'      = '5059'
    'assassinscreedvalhalla'     = '13504'
    'assassinscreedmirage'       = '6100'
    'farcry'                     = '84'
    'farcry2'                    = '85'
    'farcry3'                    = '46'
    'farcry3blooddragon'         = '205'
    'farcry4'                    = '420'
    'farcryprimal'               = '2010'
    'farcry5'                    = '1803'
    'farcrynewdawn'              = '5210'
    'farcry6'                    = '5266'
    'watchdogs'                  = '274'
    'watchdogscompleteedition'   = '1428'
    'watchdogs2'                 = '2688'
    'watchdogslegion'            = '3353'
    'tomclancysthedivision'      = '568'
    'thedivision'                = '568'
}

function Write-Color([string]$Text, [ConsoleColor]$Color = [ConsoleColor]::White) {
    Write-Host $Text -ForegroundColor $Color
}

function Write-Header {
    Write-Host ''
    Write-Color '============================================================' Cyan
    Write-Color '           Universal Game Installation Relocator            ' Cyan
    Write-Color '    [Steam | Epic | Ubisoft | EA | Wargaming | Rockstar | GOG]' Cyan
    Write-Color '============================================================' Cyan
    Write-Host ''
}

# Writes a file as UTF-8 *without* a BOM.
# PowerShell 5.1's `Set-Content -Encoding UTF8` prepends a UTF-8 BOM (EF BB BF),
# which breaks strict JSON parsers. Epic's EOSH install helper fails to parse a
# BOM-prefixed .egi/.item manifest and then reports the game as "not installed",
# causing the launcher to delete the manifest on the next start.
function Write-Utf8NoBom([string]$Path, [string]$Content) {
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $encoding)
}

function Check-LaunchersRunning {
    # Steam mutations use Assert-SteamClosed, which never force-kills the client.
    if ($Platform -eq 'Steam') { return }
    $procNames = @('EpicGamesLauncher', 'upc', 'Uplay', 'UbisoftConnect', 'UbisoftGameLauncher', 'RockstarGamesLauncher', 'RockstarService', 'EADesktop', 'Origin', 'GalaxyClient', 'wgc')
    $running = Get-Process -Name $procNames -ErrorAction SilentlyContinue

    if ($running) {
        $uniqueNames = ($running | Select-Object -ExpandProperty ProcessName -Unique) -join ', '
        if ($List -or $DryRun) {
            Write-Color ("[i] Note: Running launcher processes detected: " + $uniqueNames) Gray
            return
        }
        Write-Color ("[!] WARNING: Running launcher processes detected: " + $uniqueNames) Yellow
        Write-Color "    Running launchers can overwrite manifest and registry changes on exit." Yellow
        if (-not $Force) {
            $answer = Read-Host '    Do you want to automatically close these launcher processes? (Y/N)'
            if ($answer -match '^[Yy]') {
                $running | Stop-Process -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 1
                Write-Color '    [+] Launcher processes terminated.' Green
            } else {
                Write-Color '    Continuing anyway. Changes will take effect once launchers are restarted.' Yellow
            }
        }
    }
}

# ----------------- Discovery Functions -----------------

# Steam's library and app manifests use nested KeyValues, not JSON. Parse the
# complete document so unknown fields, branches and InstalledDepots survive edits.
function ConvertFrom-SteamVdf([string]$Text) {
    $tokens = [System.Collections.Generic.List[string]]::new()
    $pattern = '\G\s*(?:(//[^\r\n]*|/\*[\s\S]*?\*/)|("(?:\\.|[^"\\])*"|[{}]|[^\s{}"]+))'
    $lexer = [regex]::new($pattern, [System.Text.RegularExpressions.RegexOptions]::None, [TimeSpan]::FromSeconds(5))
    $offset = 0
    while ($offset -lt $Text.Length) {
        if ([string]::IsNullOrWhiteSpace($Text.Substring($offset))) { break }
        $token = $lexer.Match($Text, $offset)
        if (-not $token.Success -or $token.Index -ne $offset) { throw "Invalid Steam KeyValues at character $offset." }
        if ($token.Groups[2].Success) { $tokens.Add($token.Groups[2].Value) }
        $offset += $token.Length
    }
    $position = 0
    $result = Read-SteamVdfObject -Tokens $tokens -Position ([ref]$position)
    if ($position -ne $tokens.Count) { throw 'Unexpected closing brace in Steam KeyValues.' }
    return $result
}

function ConvertFrom-SteamVdfToken([string]$Token) {
    if (-not $Token.StartsWith('"')) { return $Token }
    return [regex]::Replace($Token.Substring(1, $Token.Length - 2), '\\([\\"nrt])', {
        param($escape)
        switch ($escape.Groups[1].Value) {
            'n' { "`n" }
            'r' { "`r" }
            't' { "`t" }
            default { $escape.Groups[1].Value }
        }
    })
}

function Read-SteamVdfObject($Tokens, [ref]$Position, [switch]$Nested) {
    $result = [ordered]@{}
    while ($Position.Value -lt $Tokens.Count) {
        $keyToken = $Tokens[$Position.Value]
        $Position.Value++
        if ($keyToken -eq '}') {
            if (-not $Nested) { throw 'Unexpected closing brace in Steam KeyValues.' }
            return $result
        }
        if ($keyToken -eq '{' -or $Position.Value -ge $Tokens.Count) { throw 'Missing Steam KeyValues key or value.' }
        $key = ConvertFrom-SteamVdfToken $keyToken
        if ($result.Contains($key)) { throw "Duplicate Steam KeyValues key: $key" }
        $valueToken = $Tokens[$Position.Value]
        $Position.Value++
        if ($valueToken -eq '{') {
            $result[$key] = Read-SteamVdfObject -Tokens $Tokens -Position $Position -Nested
        } elseif ($valueToken -eq '}') {
            throw "Missing Steam KeyValues value for $key."
        } else {
            $result[$key] = ConvertFrom-SteamVdfToken $valueToken
        }
    }
    if ($Nested) { throw 'Unclosed Steam KeyValues object.' }
    return $result
}

function ConvertTo-SteamVdfToken([string]$Value) {
    return '"' + $Value.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n').Replace("`t", '\t') + '"'
}

function ConvertTo-SteamVdf([System.Collections.IDictionary]$Data, [int]$Depth = 0) {
    $lines = [System.Collections.Generic.List[string]]::new()
    $indent = "`t" * $Depth
    foreach ($key in $Data.Keys) {
        $quotedKey = ConvertTo-SteamVdfToken ([string]$key)
        if ($Data[$key] -is [System.Collections.IDictionary]) {
            $lines.Add($indent + $quotedKey)
            $lines.Add($indent + '{')
            $lines.Add((ConvertTo-SteamVdf -Data $Data[$key] -Depth ($Depth + 1)).TrimEnd("`r", "`n"))
            $lines.Add($indent + '}')
        } else {
            $lines.Add($indent + $quotedKey + "`t`t" + (ConvertTo-SteamVdfToken ([string]$Data[$key])))
        }
    }
    return ($lines -join "`r`n") + "`r`n"
}

function Get-SteamRoot {
    $settings = Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue
    $root = $settings.SteamPath
    if (-not $root) {
        $settings = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -ErrorAction SilentlyContinue
        $root = $settings.InstallPath
    }
    if (-not $root) { return $null }
    return [IO.Path]::GetFullPath($root.Replace('/', '\')).TrimEnd('\')
}

function Get-SteamLibraries {
    $root = Get-SteamRoot
    if (-not $root) { return @() }
    $paths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $null = $paths.Add($root)
    $libraryFile = Join-Path $root 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $libraryFile -PathType Leaf) {
        $data = ConvertFrom-SteamVdf (Get-Content -LiteralPath $libraryFile -Raw -Encoding UTF8)
        $libraries = $data['libraryfolders']
        if ($libraries -isnot [System.Collections.IDictionary]) { throw 'Invalid Steam libraryfolders.vdf.' }
        foreach ($key in $libraries.Keys) {
            if ($key -notmatch '^\d+$') { continue }
            $entry = $libraries[$key]
            $path = if ($entry -is [System.Collections.IDictionary]) { $entry['path'] } else { $entry }
            if ($path) { $null = $paths.Add([IO.Path]::GetFullPath($path.Replace('/', '\')).TrimEnd('\')) }
        }
    }
    return @($paths | ForEach-Object { $_ })
}

function Assert-SteamInstallDir([string]$InstallDir) {
    if ([string]::IsNullOrWhiteSpace($InstallDir) -or $InstallDir -in @('.', '..') -or
        $InstallDir.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
        $InstallDir -ne $InstallDir.TrimEnd('.', ' ')) {
        throw 'Steam installdir must be a single folder name, without traversal or separators.'
    }
}

function Get-SteamGames {
    $games = @()
    foreach ($library in (Get-SteamLibraries)) {
        $steamapps = Join-Path $library 'steamapps'
        foreach ($file in (Get-ChildItem -LiteralPath $steamapps -Filter 'appmanifest_*.acf' -File -ErrorAction SilentlyContinue)) {
            try {
                $data = ConvertFrom-SteamVdf (Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8)
                $state = $data['AppState']
                if ($state -isnot [System.Collections.IDictionary] -or $state['appid'] -notmatch '^[1-9]\d*$' -or
                    $file.Name -ne ('appmanifest_' + $state['appid'] + '.acf')) { throw 'AppId does not match manifest filename.' }
                Assert-SteamInstallDir $state['installdir']
                $path = Join-Path (Join-Path $steamapps 'common') $state['installdir']
                $games += [PSCustomObject]@{
                    Id = $state['appid']; Platform = 'Steam'; DisplayName = $state['name']
                    InstallLocation = $path; AppName = $state['appid']
                    PathExists = (Test-Path -LiteralPath $path -PathType Container)
                    IsPending = (([long]$state['StateFlags'] -band 4) -eq 0)
                    ManifestFile = $file.FullName; RawData = $data
                }
            } catch {
                Write-Color ("[-] Warning: Skipping Steam manifest '" + $file.FullName + "': " + $_.Exception.Message) Yellow
            }
        }
    }
    return $games
}

function Get-SteamTarget([string]$FolderPath, [string]$SteamAppId) {
    if ($SteamAppId -notmatch '^[1-9]\d*$') { throw 'Steam AppId must be a positive numeric ID.' }
    $fullPath = [IO.Path]::GetFullPath($FolderPath.Replace('/', '\')).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $fullPath -PathType Container)) { throw "Steam game folder does not exist: $fullPath" }
    Assert-SteamInstallDir ([IO.Path]::GetFileName($fullPath))
    foreach ($library in (Get-SteamLibraries)) {
        $steamapps = Join-Path $library 'steamapps'
        $common = Join-Path $steamapps 'common'
        if ([IO.Path]::GetDirectoryName($fullPath) -eq $common) {
            # Junctions into another library or arbitrary directory do not establish
            # which filesystem Steam will actually manage. Require a real folder.
            foreach ($part in @($library, $steamapps, $common, $fullPath)) {
                if ((Get-Item -LiteralPath $part).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                    throw "Steam target contains a junction or symbolic link: $part"
                }
            }
            $idFile = Join-Path $fullPath 'steam_appid.txt'
            if (Test-Path -LiteralPath $idFile -PathType Leaf) {
                $folderId = (Get-Content -LiteralPath $idFile -Raw).Trim()
                if ($folderId -ne $SteamAppId) { throw "steam_appid.txt contains $folderId, not $SteamAppId." }
            }
            return [PSCustomObject]@{Folder=$fullPath; Manifest=(Join-Path $steamapps ('appmanifest_' + $SteamAppId + '.acf'))}
        }
    }
    throw 'Steam target must be an immediate child of steamapps\common in a registered Steam library. Move the files there first.'
}

function Assert-SteamClosed {
    if ($DryRun -or -not (Get-Process -Name steam -ErrorAction SilentlyContinue)) { return }
    if (-not $Force) { throw 'Close Steam before editing its manifests, or use -Force for a graceful Steam shutdown.' }
    $steamExe = Join-Path (Get-SteamRoot) 'steam.exe'
    Write-Color '[*] Waiting for Steam to shut down gracefully...' Cyan
    Start-Process -FilePath $steamExe -ArgumentList '-shutdown' -WindowStyle Hidden
    $deadline = (Get-Date).AddSeconds(30)
    while ((Get-Process -Name steam -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 500 }
    if (Get-Process -Name steam -ErrorAction SilentlyContinue) { throw 'Steam is still running; no Steam manifests changed.' }
}

function Assert-SteamGameStopped([string]$SteamAppId, [string[]]$Folders) {
    $app = Get-ItemProperty -LiteralPath ("HKCU:\Software\Valve\Steam\Apps\" + $SteamAppId) -ErrorAction SilentlyContinue
    if ($app.Running -eq 1) { throw "Steam app $SteamAppId is running. Close the game first." }
    foreach ($process in (Get-Process -ErrorAction SilentlyContinue)) {
        try { $exe = $process.Path } catch { continue }
        if (-not $exe) { continue }
        foreach ($folder in $Folders) {
            if ($folder -and $exe.StartsWith($folder.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
                throw ('Close the game first: ' + $process.ProcessName)
            }
        }
    }
}

function New-SteamBackupPath([string]$FilePath) {
    return $FilePath + '.bak-' + (Get-Date -Format 'yyyyMMdd-HHmmssfff') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
}

function Write-SteamManifest([string]$FilePath, [System.Collections.IDictionary]$Data) {
    $text = ConvertTo-SteamVdf $Data
    $null = ConvertFrom-SteamVdf $text
    if ($DryRun) {
        Write-Color ("  [DryRun] Would write Steam manifest: " + $FilePath) Cyan
        return
    }
    # Commit only a complete, parseable UTF-8 document; retain an original backup.
    $temporary = $FilePath + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    Write-Utf8NoBom -Path $temporary -Content $text
    if (Test-Path -LiteralPath $FilePath) {
        $backup = New-SteamBackupPath $FilePath
        [IO.File]::Replace($temporary, $FilePath, $backup)
        Write-Color ("  [+] Original manifest backed up: " + $backup) Gray
    } else {
        [IO.File]::Move($temporary, $FilePath)
    }
    Write-Color ("  [+] Saved Steam manifest: " + $FilePath) Green
}

function Relocate-SteamGame([PSCustomObject]$GameObj, [string]$TargetLocation) {
    $target = Get-SteamTarget -FolderPath $TargetLocation -SteamAppId $GameObj.Id
    Assert-SteamGameStopped -SteamAppId $GameObj.Id -Folders @($GameObj.InstallLocation, $target.Folder)
    Assert-SteamClosed
    # Read again after Steam exits: its final flush may have changed the manifest.
    $data = ConvertFrom-SteamVdf (Get-Content -LiteralPath $GameObj.ManifestFile -Raw -Encoding UTF8)
    if ($data['AppState']['appid'] -ne $GameObj.Id) { throw 'Steam AppId changed; refusing to edit the manifest.' }
    $duplicates = @(Get-SteamGames | Where-Object { $_.Id -eq $GameObj.Id -and $_.ManifestFile -ne $GameObj.ManifestFile })
    if ($duplicates.Count) { throw 'Multiple Steam manifests have this AppId. Resolve the duplicate registrations first.' }
    $data['AppState']['installdir'] = [IO.Path]::GetFileName($target.Folder)
    if ($target.Manifest -eq $GameObj.ManifestFile) {
        Write-SteamManifest -FilePath $target.Manifest -Data $data
        return
    }
    if (Test-Path -LiteralPath $target.Manifest) { throw 'Destination Steam manifest already exists; refusing to overwrite it.' }
    if ($DryRun) {
        Write-SteamManifest -FilePath $target.Manifest -Data $data
        Write-Color ("  [DryRun] Would archive old Steam manifest: " + $GameObj.ManifestFile) Cyan
        return
    }
    # Archive instead of deleting the old record. Roll back if the new write fails.
    $backup = New-SteamBackupPath $GameObj.ManifestFile
    Move-Item -LiteralPath $GameObj.ManifestFile -Destination $backup
    try { Write-SteamManifest -FilePath $target.Manifest -Data $data }
    catch {
        Copy-Item -LiteralPath $backup -Destination $GameObj.ManifestFile
        throw
    }
    Write-Color ("  [+] Old Steam manifest archived: " + $backup) Gray
}

function Register-SteamGame([string]$FolderPath, [string]$ExplicitAppId = '', [string]$DisplayName = '', [string]$SteamBranch = '') {
    if (-not $ExplicitAppId) {
        $idFile = Join-Path $FolderPath 'steam_appid.txt'
        if (Test-Path -LiteralPath $idFile -PathType Leaf) { $ExplicitAppId = (Get-Content -LiteralPath $idFile -Raw).Trim() }
    }
    $target = Get-SteamTarget -FolderPath $FolderPath -SteamAppId $ExplicitAppId
    if ($SteamBranch -and $SteamBranch -notmatch '^[a-zA-Z0-9._-]+$') { throw 'Invalid Steam branch name.' }
    $existing = @(Get-SteamGames | Where-Object { $_.Id -eq $ExplicitAppId })
    if ($existing.Count -gt 1) { throw 'Multiple Steam manifests have this AppId. Resolve the duplicate registrations first.' }
    if ($existing.Count -eq 1) {
        $userConfig = $existing[0].RawData['AppState']['UserConfig']
        $currentBranch = if ($userConfig -is [System.Collections.IDictionary]) { $userConfig['BetaKey'] } else { '' }
        if (-not $currentBranch) { $currentBranch = 'public' }
        if ($SteamBranch -and $SteamBranch -ne $currentBranch) { throw 'Existing Steam branch differs. Change branches in Steam, not with path repair.' }
        Relocate-SteamGame -GameObj $existing[0] -TargetLocation $target.Folder
        return
    }
    Assert-SteamGameStopped -SteamAppId $ExplicitAppId -Folders @($target.Folder)
    Assert-SteamClosed
    # Re-check after the client exits to avoid replacing a manifest it just wrote.
    if (@(Get-SteamGames | Where-Object { $_.Id -eq $ExplicitAppId }).Count -or (Test-Path -LiteralPath $target.Manifest)) {
        throw 'A Steam registration appeared during shutdown. Run the command again to preserve it.'
    }
    if (-not $DisplayName) { $DisplayName = [IO.Path]::GetFileName($target.Folder) }
    $size = (Get-ChildItem -LiteralPath $target.Folder -File -Recurse -Force | Measure-Object -Property Length -Sum).Sum
    if ($null -eq $size) { $size = 0 }
    $config = [ordered]@{}
    if ($SteamBranch -and $SteamBranch -ne 'public') { $config['BetaKey'] = $SteamBranch }
    $data = [ordered]@{AppState = [ordered]@{
        appid=$ExplicitAppId; Universe='1'; name=$DisplayName; StateFlags='2'
        installdir=[IO.Path]::GetFileName($target.Folder); SizeOnDisk=([string][long]$size)
        buildid='0'; AutoUpdateBehavior='1'; UserConfig=$config
    }}
    Write-SteamManifest -FilePath $target.Manifest -Data $data
    if ($DryRun) {
        Write-Color '[DryRun] Would register for Steam file discovery, without assuming build or depot IDs.' Cyan
    } else {
        Write-Color '[i] Registered for Steam file discovery. No installed build or depot IDs were assumed.' Yellow
        Write-Color '[i] Restart Steam and check the selected branch before allowing verification or updates.' Yellow
    }
}

function Unregister-SteamGame([PSCustomObject]$GameObj) {
    Assert-SteamGameStopped -SteamAppId $GameObj.Id -Folders @($GameObj.InstallLocation)
    Assert-SteamClosed
    $expected = @(Get-SteamLibraries | ForEach-Object { Join-Path $_ ('steamapps\appmanifest_' + $GameObj.Id + '.acf') })
    if ($GameObj.ManifestFile -notin $expected) { throw 'Steam manifest is outside the registered libraries.' }
    if ($DryRun) {
        Write-Color ("  [DryRun] Would archive Steam manifest: " + $GameObj.ManifestFile) Cyan
        return
    }
    $backup = New-SteamBackupPath $GameObj.ManifestFile
    Move-Item -LiteralPath $GameObj.ManifestFile -Destination $backup
    Write-Color ("  [+] Steam manifest archived: " + $backup) Green
    Write-Color '  [+] Game files and saves preserved.' Green
}

function Get-EpicGames {
    $games = @()
    $searchPaths = @($EpicManifestDir, $EpicPendingDir) | Where-Object { Test-Path $_ }

    foreach ($p in $searchPaths) {
        $files = Get-ChildItem -Path $p -Filter '*.item' -ErrorAction SilentlyContinue
        foreach ($file in $files) {
            try {
                $raw = Get-Content $file.FullName -Raw -Encoding UTF8
                $json = $raw | ConvertFrom-Json
                $exists = $false
                if ($json.InstallLocation -and (Test-Path $json.InstallLocation)) {
                    $exists = $true
                }

                $games += [PSCustomObject]@{
                    Id              = $json.InstallationGuid
                    Platform        = 'Epic Games'
                    DisplayName     = $json.DisplayName
                    InstallLocation = $json.InstallLocation
                    AppName         = $json.AppName
                    PathExists      = $exists
                    IsPending       = ($file.DirectoryName -match 'Pending')
                    ManifestFile    = $file.FullName
                    RawData         = $json
                }
            } catch {
                Write-Color ("[-] Warning: Failed to parse Epic manifest: " + $file.FullName) Yellow
            }
        }
    }
    return $games
}

function Get-UbisoftGames {
    $games = @()
    if (-not (Test-Path $UbisoftInstalls)) { return $games }

    $nameMap = @{}
    if (Test-Path $UbisoftBase) {
        $subkeys = Get-ChildItem -Path $UbisoftBase -ErrorAction SilentlyContinue
        foreach ($sub in $subkeys) {
            if ($sub.PSChildName -ne 'Launcher') {
                $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
                if ($props.InstallDir) {
                    $norm = $props.InstallDir.TrimEnd('\', '/').ToLower()
                    $nameMap[$norm] = $sub.PSChildName
                }
            }
        }
    }

    $appKeys = Get-ChildItem -Path $UbisoftInstalls -ErrorAction SilentlyContinue
    foreach ($appKey in $appKeys) {
        $props = Get-ItemProperty -Path $appKey.PSPath -ErrorAction SilentlyContinue
        if ($props.InstallDir) {
            $dir = $props.InstallDir
            $norm = $dir.TrimEnd('\', '/').ToLower()
            $cleanPath = $dir.Replace('/', '\').TrimEnd('\')

            $displayName = ""
            if ($nameMap.ContainsKey($norm)) {
                $displayName = $nameMap[$norm]
            } else {
                $displayName = Split-Path $cleanPath -Leaf
                if (-not $displayName) { $displayName = "Ubisoft App " + $appKey.PSChildName }
            }

            $exists = Test-Path $cleanPath

            $games += [PSCustomObject]@{
                Id              = $appKey.PSChildName
                Platform        = 'Ubisoft Connect'
                DisplayName     = $displayName
                InstallLocation = $cleanPath
                AppName         = $appKey.PSChildName
                PathExists      = $exists
                IsPending       = $false
                ManifestFile    = $appKey.PSPath
                RawData         = $props
            }
        }
    }
    return $games
}

function Get-EAGames {
    $games = @()
    $ignoreKeys = @('EA Core', 'EA Desktop', 'EADM', 'Electronic Arts')

    foreach ($basePath in @($EAGamesBase, $EAArtsBase)) {
        if (Test-Path $basePath) {
            $subkeys = Get-ChildItem -Path $basePath -ErrorAction SilentlyContinue
            foreach ($sub in $subkeys) {
                if ($sub.PSChildName -notin $ignoreKeys) {
                    $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
                    $loc = if ($props.'Install Dir') { $props.'Install Dir' } elseif ($props.InstallDir) { $props.InstallDir } else { $null }

                    if ($loc) {
                        $cleanPath = $loc.TrimEnd('\', '/')
                        $dispName = if ($props.DisplayName) { $props.DisplayName } else { $sub.PSChildName }

                        $games += [PSCustomObject]@{
                            Id              = $sub.PSChildName
                            Platform        = 'EA App'
                            DisplayName     = $dispName
                            InstallLocation = $cleanPath
                            AppName         = $sub.PSChildName
                            PathExists      = (Test-Path $cleanPath)
                            IsPending       = $false
                            ManifestFile    = $sub.PSPath
                            RawData         = $props
                        }
                    }
                }
            }
        }
    }
    return $games
}


function Get-WargamingGames {
    $games = @()
    $trackedPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    if (Test-Path $WGCPreferences) {
        try {
            [xml]$xml = Get-Content $WGCPreferences -Raw
            $nodes = $xml.SelectNodes("//games_manager/games/game/game_instance_path | //games_manager/selectedGames/game/game_instance_path")
            foreach ($node in $nodes) {
                $p = $node.InnerText
                if ($p -and $trackedPaths.Add($p)) {
                    $cleanPath = $p.TrimEnd('\', '/')
                    $dispName = Split-Path $cleanPath -Leaf
                    $gameInfo = Join-Path $cleanPath "game_info.xml"
                    if (Test-Path $gameInfo) {
                        try {
                            [xml]$gXml = Get-Content $gameInfo -Raw
                            $id = $gXml.SelectSingleNode("//game/id").InnerText
                            if ($id -like "*WOT*") { $dispName = "World of Tanks EU" }
                            elseif ($id -like "*WOWS*") { $dispName = "World of Warships" }
                            elseif ($id -like "*WOWP*") { $dispName = "World of Warplanes" }
                        } catch {}
                    }

                    $games += [PSCustomObject]@{
                        Id              = $dispName
                        Platform        = 'Wargaming'
                        DisplayName     = $dispName
                        InstallLocation = $cleanPath
                        AppName         = $dispName
                        PathExists      = (Test-Path $cleanPath)
                        IsPending       = $false
                        ManifestFile    = $WGCPreferences
                        RawData         = $p
                    }
                }
            }
        } catch {}
    }

    $uninstPaths = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    )
    foreach ($uPath in $uninstPaths) {
        if (Test-Path $uPath) {
            $subkeys = Get-ChildItem -Path $uPath -ErrorAction SilentlyContinue
            foreach ($sub in $subkeys) {
                $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
                if ($props.Publisher -eq 'Wargaming.net' -and $props.InstallLocation) {
                    $p = $props.InstallLocation.TrimEnd('\', '/')
                    if ($trackedPaths.Add($p)) {
                        $dispName = if ($props.DisplayName) { $props.DisplayName } else { Split-Path $p -Leaf }
                        $games += [PSCustomObject]@{
                            Id              = $sub.PSChildName
                            Platform        = 'Wargaming'
                            DisplayName     = $dispName
                            InstallLocation = $p
                            AppName         = $dispName
                            PathExists      = (Test-Path $p)
                            IsPending       = $false
                            ManifestFile    = $sub.PSPath
                            RawData         = $props
                        }
                    }
                }
            }
        }
    }
    return $games
}

function Get-RockstarStandaloneGames {
    $games = @()
    if (-not (Test-Path $RockstarBase)) { return $games }

    $subkeys = Get-ChildItem -Path $RockstarBase -ErrorAction SilentlyContinue
    foreach ($sub in $subkeys) {
        if ($sub.PSChildName -notin @('Launcher', 'Rockstar Games Social Club', 'Steam')) {
            $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
            $loc = if ($props.InstallFolder) { $props.InstallFolder } elseif ($props.InstallFolderEpic) { $props.InstallFolderEpic } else { $null }

            if ($loc) {
                $cleanPath = $loc.TrimEnd('\', '/')
                $games += [PSCustomObject]@{
                    Id              = $sub.PSChildName
                    Platform        = 'Rockstar Games'
                    DisplayName     = $sub.PSChildName
                    InstallLocation = $cleanPath
                    AppName         = $sub.PSChildName
                    PathExists      = (Test-Path $cleanPath)
                    IsPending       = $false
                    ManifestFile    = $sub.PSPath
                    RawData         = $props
                }
            }
        }
    }
    return $games
}

function Get-GOGGames {
    $games = @()
    if (-not (Test-Path $GOGBase)) { return $games }

    $subkeys = Get-ChildItem -Path $GOGBase -ErrorAction SilentlyContinue
    foreach ($sub in $subkeys) {
        $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
        if ($props.PATH) {
            $cleanPath = $props.PATH.TrimEnd('\', '/')
            $dispName = if ($props.gameName) { $props.gameName } else { $sub.PSChildName }

            $games += [PSCustomObject]@{
                Id              = $sub.PSChildName
                Platform        = 'GOG Galaxy'
                DisplayName     = $dispName
                InstallLocation = $cleanPath
                AppName         = $sub.PSChildName
                PathExists      = (Test-Path $cleanPath)
                IsPending       = $false
                ManifestFile    = $sub.PSPath
                RawData         = $props
            }
        }
    }
    return $games
}

function Get-AllGames {
    $all = @()
    if ($Platform -in @('All', 'Steam')) { $all += Get-SteamGames }
    if ($Platform -in @('All', 'Epic')) { $all += Get-EpicGames }
    if ($Platform -in @('All', 'Ubisoft')) { $all += Get-UbisoftGames }
    if ($Platform -in @('All', 'EA')) { $all += Get-EAGames }
    if ($Platform -in @('All', 'Wargaming')) { $all += Get-WargamingGames }
    if ($Platform -in @('All', 'Rockstar')) { $all += Get-RockstarStandaloneGames }
    if ($Platform -in @('All', 'GOG')) { $all += Get-GOGGames }
    return $all
}

# ----------------- Relocation Logic -----------------

function Relocate-EpicGame([PSCustomObject]$GameObj, [string]$TargetLocation) {
    $cleanTarget = $TargetLocation.TrimEnd('\', '/')
    $json = $GameObj.RawData
    $guid = $GameObj.Id

    $json.InstallLocation      = $cleanTarget
    $json.ManifestLocation     = "$cleanTarget\.egstore"
    $json.CompleteManifestPath = "$cleanTarget\.egstore\$guid.manifest"
    $json.PendingManifestPath  = "$cleanTarget\.egstore\Pending\$guid.manifest"
    $json.StagingLocation      = "$cleanTarget\.egstore/bps"
    $json.bIsIncompleteInstall = $false
    if ($json.PSObject.Properties['bNeedsValidation']) {
        $json.bNeedsValidation = $false
    }

    $destFile = Join-Path $EpicManifestDir "$guid.item"

    if ($DryRun) {
        Write-Color ("  [DryRun] Would write Epic manifest to: " + $destFile) Cyan
        if ($GameObj.IsPending) {
            Write-Color ("  [DryRun] Would remove pending manifest: " + $GameObj.ManifestFile) Cyan
        }
    } else {
        if (Test-Path $GameObj.ManifestFile) {
            Copy-Item -Path $GameObj.ManifestFile -Destination ($GameObj.ManifestFile + ".bak") -Force -ErrorAction SilentlyContinue
        }

        $newJsonText = $json | ConvertTo-Json -Depth 10
        Write-Utf8NoBom -Path $destFile -Content $newJsonText
        Write-Color ("  [+] Saved Epic manifest: " + $destFile) Green

        if ($GameObj.IsPending -and (Test-Path $GameObj.ManifestFile)) {
            Remove-Item -Path $GameObj.ManifestFile -Force -ErrorAction SilentlyContinue
            Write-Color ("  [+] Removed pending manifest: " + $GameObj.ManifestFile) Green

            # If pending manifest in .egstore exists, promote it to main manifest
            $pendingEgstore = "$cleanTarget\.egstore\Pending\$guid.manifest"
            $mainEgstore    = "$cleanTarget\.egstore\$guid.manifest"
            if ((Test-Path $pendingEgstore) -and (-not (Test-Path $mainEgstore) -or ((Get-Item $pendingEgstore).Length -gt 0))) {
                Copy-Item -Path $pendingEgstore -Destination $mainEgstore -Force -ErrorAction SilentlyContinue
                Write-Color ("  [+] Promoted pending .egstore manifest to active: " + $mainEgstore) Green
            }
        }

        # Update Epic Online Services Shared .egi item if present
        $egiFile = Join-Path $EpicEOSItems ($guid + ".egi")
        if (Test-Path $egiFile) {
            try {
                $egiRaw = Get-Content $egiFile -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($egiRaw.v4) {
                    $egiRaw.v4.dir = $cleanTarget
                    $egiRaw.v4.metaDir = "$cleanTarget\.egstore"
                    $egiRaw.v4.manifestPath = "$cleanTarget\.egstore\$guid.manifest"
                    $egiRaw.v4.pendingManifestPath = "$cleanTarget\.egstore\Pending\$guid.manifest"
                    $egiRaw.v4.state = "Installed"
                    if ($egiRaw.v4.pendingManifestData -and $egiRaw.v4.pendingManifestData.version) {
                        $egiRaw.v4.manifestData = $egiRaw.v4.pendingManifestData
                        $egiRaw.v4.pendingManifestData = [PSCustomObject]@{
                            version = ""
                            launchCommand = ""
                            launchExe = ""
                            prereqSHA1Hash = ""
                            buildSize = 0
                        }
                    }
                    $egiJson = $egiRaw | ConvertTo-Json -Depth 10 -Compress
                    Write-Utf8NoBom -Path $egiFile -Content $egiJson
                    Write-Color ("  [+] Updated Epic Online Services .egi: " + $egiFile) Green
                }
            } catch {}
        }
    }

    # Also update Rockstar registry if GTA/RDR title
    Update-RockstarRegistry -OldPath $GameObj.InstallLocation -NewPath $cleanTarget
}

function Normalize-GameName([string]$Name) {
    if (-not $Name) { return '' }
    return ($Name.ToLower() -replace '[^a-z0-9]', '')
}

# Reads an unsigned base-128 protobuf varint from $Bytes at $Offset, advancing $Offset.
function Read-ProtobufVarint([byte[]]$Bytes, [ref]$Offset) {
    [long]$result = 0
    [int]$shift = 0
    while ($Offset.Value -lt $Bytes.Length) {
        [byte]$b = $Bytes[$Offset.Value]
        $Offset.Value++
        $result = $result -bor ([long]($b -band 0x7F) -shl $shift)
        if (($b -band 0x80) -eq 0) { return $result }
        $shift += 7
        if ($shift -gt 63) { break }
    }
    return $null
}

# Extracts Ubisoft game metadata (language, registry key name, optional exe) from uplay_install.state.
function Get-UbisoftFolderMetadata([string]$FolderPath) {
    $cleanPath    = $FolderPath.TrimEnd('\', '/')
    $stateFile    = Join-Path $cleanPath 'uplay_install.state'
    $manifestFile = Join-Path $cleanPath 'uplay_install.manifest'
    $hasUbiFiles  = (Test-Path $stateFile) -or (Test-Path $manifestFile)

    $language     = 'en-US'
    $gameRegKey   = ''
    $exeName      = ''
    $hasStartArgs = $false

    if (Test-Path $stateFile) {
        try {
            $bytes = [System.IO.File]::ReadAllBytes($stateFile)
            $pos = 0
            while ($pos -lt $bytes.Length) {
                $tag = Read-ProtobufVarint -Bytes $bytes -Offset ([ref]$pos)
                if ($null -eq $tag -or $tag -eq 0) { break }
                $fieldNum = $tag -shr 3
                $wireType = $tag -band 7
                if ($wireType -eq 0) {
                    $null = Read-ProtobufVarint -Bytes $bytes -Offset ([ref]$pos)
                } elseif ($wireType -eq 1) {
                    $pos += 8
                } elseif ($wireType -eq 2) {
                    $len = Read-ProtobufVarint -Bytes $bytes -Offset ([ref]$pos)
                    if ($null -eq $len -or $len -lt 0 -or ($pos + $len) -gt $bytes.Length) { break }
                    if ($fieldNum -eq 3 -and $len -ge 2 -and $len -le 16) {
                        $cand = [System.Text.Encoding]::UTF8.GetString($bytes, $pos, [int]$len)
                        if ($cand -match '^[a-z]{2}(-[A-Z]{2})?$') {
                            $language = $cand
                        }
                    }
                    $pos += [int]$len
                } elseif ($wireType -eq 5) {
                    $pos += 4
                } else {
                    break
                }
            }

            $rawText = [System.Text.Encoding]::UTF8.GetString($bytes)
            if ($rawText -match 'HKEY_LOCAL_MACHINE\\SOFTWARE\\Ubisoft\\([^\\\x00-\x1F]+)\\') {
                $gameRegKey = $Matches[1]
            }
            if ($rawText -match 'HKEY_LOCAL_MACHINE\\SOFTWARE\\Ubisoft\\[^\\\x00-\x1F]+\\Exe[\x00-\x1F]+([A-Za-z0-9_.\- ]+\.exe)') {
                $exeName = $Matches[1].Trim()
            }
            if ($rawText -match 'HKEY_LOCAL_MACHINE\\SOFTWARE\\Ubisoft\\[^\\\x00-\x1F]+\\StartArguments') {
                $hasStartArgs = $true
            }
        } catch {}
    }

    $displayName = if ($gameRegKey) { $gameRegKey } else { Split-Path $cleanPath -Leaf }

    return [PSCustomObject]@{
        HasUbisoftFiles = $hasUbiFiles
        DisplayName     = $displayName
        GameRegKey      = $gameRegKey
        Language        = $language
        Exe             = $exeName
        HasStartArgs    = $hasStartArgs
    }
}

function Resolve-UbisoftAppId([string]$ExplicitAppId, [string]$DisplayName, [string]$FallbackName, [string]$FolderPath) {
    if ($ExplicitAppId -and $ExplicitAppId.Trim() -match '^\d+$') {
        return $ExplicitAppId.Trim()
    }

    $candidates = @($DisplayName, $FallbackName, (Split-Path $FolderPath -Leaf)) | Where-Object { $_ }
    foreach ($c in $candidates) {
        $norm = Normalize-GameName $c
        if ($norm -and $UbisoftKnownAppIds.ContainsKey($norm)) {
            return $UbisoftKnownAppIds[$norm]
        }
    }

    if (Test-Path $UbisoftInstalls) {
        $normTarget = $FolderPath.Replace('/', '\').TrimEnd('\').ToLower()
        foreach ($appKey in (Get-ChildItem -Path $UbisoftInstalls -ErrorAction SilentlyContinue)) {
            $props = Get-ItemProperty -Path $appKey.PSPath -ErrorAction SilentlyContinue
            if ($props.InstallDir -and $props.InstallDir.Replace('/', '\').TrimEnd('\').ToLower() -eq $normTarget) {
                return $appKey.PSChildName
            }
        }
    }

    return $null
}

function Set-RegistryValue([string]$KeyPath, [string]$Name, $Value, [string]$PropertyType = 'String') {
    if ($DryRun) {
        Write-Color ("  [DryRun] Would set '" + $KeyPath + "\" + $Name + "' (" + $PropertyType + ") -> '" + $Value + "'") Cyan
        return $true
    }
    try {
        if (-not (Test-Path $KeyPath)) {
            $null = New-Item -Path $KeyPath -Force -ErrorAction Stop
        }
        $null = New-ItemProperty -Path $KeyPath -Name $Name -Value $Value -PropertyType $PropertyType -Force -ErrorAction Stop
        return $true
    } catch {
        Write-Color ("  [-] Failed to update registry '" + $KeyPath + "\" + $Name + "' (requires admin for HKLM): " + $_.Exception.Message) Yellow
        return $false
    }
}

function Set-UbisoftRegistryInstallation(
    [string]$AppId,
    [string]$TargetLocation,
    [string]$GameRegKey,
    [string]$Language = 'en-US',
    [string]$OldLocation = '',
    [string]$Exe = '',
    [bool]$HasStartArgs = $false
) {
    $cleanTargetSlash        = $TargetLocation.Replace('\', '/').TrimEnd('/') + '/'
    $cleanTargetSlashNoTrail = $cleanTargetSlash.TrimEnd('/')
    $installKey              = "$UbisoftInstalls\$AppId"

    $existingInstallProps = if (Test-Path $installKey) { Get-ItemProperty -Path $installKey -ErrorAction SilentlyContinue } else { $null }
    if (Set-RegistryValue -KeyPath $installKey -Name 'InstallDir' -Value $cleanTargetSlash -PropertyType 'String') {
        if (-not $DryRun) {
            Write-Color ("  [+] Set Ubisoft App " + $AppId + " InstallDir -> " + $cleanTargetSlash) Green
        }
    }
    if ($Language -and (-not $existingInstallProps -or -not $existingInstallProps.Language)) {
        if (Set-RegistryValue -KeyPath $installKey -Name 'Language' -Value $Language -PropertyType 'String') {
            if (-not $DryRun) {
                Write-Color ("  [+] Set Ubisoft App " + $AppId + " Language -> " + $Language) Green
            }
        }
    }

    $matchedGameKey = $false
    if (Test-Path $UbisoftBase) {
        $subkeys = Get-ChildItem -Path $UbisoftBase -ErrorAction SilentlyContinue
        foreach ($sub in $subkeys) {
            if ($sub.PSChildName -eq 'Launcher') { continue }
            $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
            $normCurrent = if ($props.InstallDir) { $props.InstallDir.Replace('/', '\').TrimEnd('\').ToLower() } else { '' }
            $normOld     = if ($OldLocation) { $OldLocation.Replace('/', '\').TrimEnd('\').ToLower() } else { '' }
            $sameName    = $GameRegKey -and ((Normalize-GameName $sub.PSChildName) -eq (Normalize-GameName $GameRegKey))

            if (($normOld -and $normCurrent -eq $normOld) -or $sameName) {
                $matchedGameKey = $true
                if (Set-RegistryValue -KeyPath $sub.PSPath -Name 'InstallDir' -Value $cleanTargetSlashNoTrail -PropertyType 'String') {
                    if (-not $DryRun) {
                        Write-Color ("  [+] Updated Ubisoft Game key '" + $sub.PSChildName + "\InstallDir' -> " + $cleanTargetSlashNoTrail) Green
                    }
                }
                if ($Language -and -not $props.Language) {
                    $null = Set-RegistryValue -KeyPath $sub.PSPath -Name 'Language' -Value $Language -PropertyType 'String'
                }
            }
        }
    }

    if (-not $matchedGameKey -and $GameRegKey) {
        $newGameKeyPath = "$UbisoftBase\$GameRegKey"
        if (Set-RegistryValue -KeyPath $newGameKeyPath -Name 'InstallDir' -Value $cleanTargetSlashNoTrail -PropertyType 'String') {
            if (-not $DryRun) {
                Write-Color ("  [+] Created Ubisoft Game key '" + $GameRegKey + "\InstallDir' -> " + $cleanTargetSlashNoTrail) Green
            }
        }
        if ($Language) {
            if (Set-RegistryValue -KeyPath $newGameKeyPath -Name 'Language' -Value $Language -PropertyType 'String') {
                if (-not $DryRun) {
                    Write-Color ("  [+] Set '" + $GameRegKey + "\Language' -> " + $Language) Green
                }
            }
        }
        if ($Exe) {
            $null = Set-RegistryValue -KeyPath $newGameKeyPath -Name 'Exe' -Value $Exe -PropertyType 'String'
        }
        if ($HasStartArgs) {
            $null = Set-RegistryValue -KeyPath $newGameKeyPath -Name 'StartArguments' -Value '' -PropertyType 'String'
        }
    }

    $userInstallKey = "$UbisoftUserInstalls\$AppId"
    if (Set-RegistryValue -KeyPath $userInstallKey -Name 'InstallState' -Value 1 -PropertyType 'DWord') {
        if (-not $DryRun) {
            Write-Color ("  [+] Set HKCU Ubisoft InstallState (" + $AppId + ") -> 1") Green
        }
    }

    $uninstKey = "$UbisoftUninstallKey$AppId"
    if (Test-Path $uninstKey) {
        if (Set-RegistryValue -KeyPath $uninstKey -Name 'InstallLocation' -Value $cleanTargetSlash -PropertyType 'String') {
            if (-not $DryRun) {
                Write-Color ("  [+] Updated Uninstall entry 'Uplay Install " + $AppId + "\InstallLocation' -> " + $cleanTargetSlash) Green
            }
        }
    }
}

function Relocate-UbisoftGame([PSCustomObject]$GameObj, [string]$TargetLocation) {
    $meta = Get-UbisoftFolderMetadata -FolderPath $TargetLocation
    $gameRegKey = if ($meta.GameRegKey) { $meta.GameRegKey } elseif ($GameObj.DisplayName -notmatch '^Ubisoft App ') { $GameObj.DisplayName } else { '' }
    $lang = if ($GameObj.RawData.Language) { $GameObj.RawData.Language } else { $meta.Language }

    Set-UbisoftRegistryInstallation `
        -AppId $GameObj.Id `
        -TargetLocation $TargetLocation `
        -GameRegKey $gameRegKey `
        -Language $lang `
        -OldLocation $GameObj.InstallLocation `
        -Exe $meta.Exe `
        -HasStartArgs $meta.HasStartArgs
}

function Register-UbisoftGame([string]$FolderPath, [string]$ExplicitAppId = '', [string]$ExplicitName = '') {
    $cleanTarget = $FolderPath.TrimEnd('\', '/')
    Write-Color ("`n[*] Registering Ubisoft Connect game folder: " + $cleanTarget) Cyan

    if (-not (Test-Path $cleanTarget)) {
        Write-Color ("[-] Error: Target directory '" + $cleanTarget + "' does not exist on disk.") Red
        return
    }

    $meta = Get-UbisoftFolderMetadata -FolderPath $cleanTarget
    if (-not $meta.HasUbisoftFiles) {
        Write-Color "[!] Notice: Neither uplay_install.manifest nor uplay_install.state was found in this folder." Yellow
        if (-not $Force -and -not $DryRun) {
            $ans = Read-Host '    Continue registering with Ubisoft Connect anyway? (Y/N)'
            if ($ans -notmatch '^[Yy]') {
                Write-Color '    Skipped.' Yellow
                return
            }
        }
    }

    $resolvedAppId = Resolve-UbisoftAppId -ExplicitAppId $ExplicitAppId -DisplayName $meta.DisplayName -FallbackName $ExplicitName -FolderPath $cleanTarget
    if (-not $resolvedAppId) {
        if ($Force) {
            Write-Color ("[-] Error: Could not auto-detect Ubisoft AppId for '" + $meta.DisplayName + "'. Please specify -AppId <NumericAppId>.") Red
            return
        }
        $inputId = Read-Host ("    Could not auto-detect Ubisoft AppId for '" + $meta.DisplayName + "'. Enter numeric Ubisoft AppId (e.g. 1875)")
        if ($inputId -notmatch '^\d+$') {
            Write-Color '[-] Error: Invalid numeric Ubisoft AppId.' Red
            return
        }
        $resolvedAppId = $inputId.Trim()
    }

    $gameRegKey = if ($meta.GameRegKey) {
        $meta.GameRegKey
    } elseif ($ExplicitName -and $ExplicitName -notmatch '^\d+$') {
        $ExplicitName
    } else {
        $meta.DisplayName
    }

    Write-Color ("    Title    : " + $gameRegKey) White
    Write-Color ("    AppId    : " + $resolvedAppId) White
    Write-Color ("    Language : " + $meta.Language) Gray
    Write-Color ("    Path     : " + $cleanTarget) Cyan

    Set-UbisoftRegistryInstallation `
        -AppId $resolvedAppId `
        -TargetLocation $cleanTarget `
        -GameRegKey $gameRegKey `
        -Language $meta.Language `
        -Exe $meta.Exe `
        -HasStartArgs $meta.HasStartArgs

    Write-Color ("  [OK] Ubisoft Connect registration complete for '" + $gameRegKey + "' (AppId: " + $resolvedAppId + ").") Green
}

function Relocate-EAGame([PSCustomObject]$GameObj, [string]$TargetLocation) {
    $cleanTarget = $TargetLocation.TrimEnd('\', '/') + '\'
    $regPath = $GameObj.ManifestFile

    foreach ($prop in @('Install Dir', 'InstallDir')) {
        if ($GameObj.RawData.PSObject.Properties[$prop]) {
            if ($DryRun) {
                Write-Color ("  [DryRun] Would set '" + $regPath + "\" + $prop + "' -> '" + $cleanTarget + "'") Cyan
            } else {
                try {
                    Set-ItemProperty -Path $regPath -Name $prop -Value $cleanTarget -ErrorAction Stop
                    Write-Color ("  [+] Updated EA key '" + $GameObj.Id + "\" + $prop + "' -> " + $cleanTarget) Green
                } catch {
                    Write-Color ("  [-] Failed to update registry (requires admin): " + $_.Exception.Message) Yellow
                }
            }
        }
    }
}


function Relocate-WargamingGame([PSCustomObject]$GameObj, [string]$TargetLocation) {
    $cleanTarget = $TargetLocation.TrimEnd('\', '/')
    $oldPath     = $GameObj.InstallLocation

    if (Test-Path $WGCPreferences) {
        if ($DryRun) {
            Write-Color ("  [DryRun] Would update Wargaming GameCenter preferences.xml path: '" + $oldPath + "' -> '" + $cleanTarget + "'") Cyan
        } else {
            try {
                Copy-Item -Path $WGCPreferences -Destination ($WGCPreferences + ".bak") -Force -ErrorAction SilentlyContinue
                [xml]$xml = Get-Content $WGCPreferences -Raw
                $nodes = $xml.SelectNodes("//games_manager/games/game/game_instance_path | //games_manager/selectedGames/game/game_instance_path")
                $matched = $false
                foreach ($n in $nodes) {
                    if ($n.InnerText.TrimEnd('\', '/') -eq $oldPath.TrimEnd('\', '/')) {
                        $n.InnerText = $cleanTarget
                        $matched = $true
                    }
                }
                if (-not $matched) {
                    $gm = $xml.SelectSingleNode("//games_manager")
                    if ($gm) {
                        $gamesNode = $gm.SelectSingleNode("games")
                        if (-not $gamesNode) { $gamesNode = $gm.AppendChild($xml.CreateElement("games")) }
                        $g = $gamesNode.AppendChild($xml.CreateElement("game"))
                        $gip = $g.AppendChild($xml.CreateElement("game_instance_path"))
                        $gip.InnerText = $cleanTarget
                    }
                }
                $xml.Save($WGCPreferences)
                Write-Color ("  [+] Updated Wargaming Game Center preferences: " + $WGCPreferences) Green
            } catch {
                Write-Color ("  [-] Error updating preferences.xml: " + $_.Exception.Message) Yellow
            }
        }
    }

    $uninstPaths = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
    )
    foreach ($uPath in $uninstPaths) {
        if (Test-Path $uPath) {
            $subkeys = Get-ChildItem -Path $uPath -ErrorAction SilentlyContinue
            foreach ($sub in $subkeys) {
                $p = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue
                if ($p.Publisher -eq 'Wargaming.net' -and $p.InstallLocation -and ($p.InstallLocation.TrimEnd('\', '/') -eq $oldPath.TrimEnd('\', '/'))) {
                    if ($DryRun) {
                        Write-Color ("  [DryRun] Would update uninstall registry: " + $sub.PSPath) Cyan
                    } else {
                        try {
                            Set-ItemProperty -Path $sub.PSPath -Name "InstallLocation" -Value $cleanTarget -ErrorAction Stop
                            if ($p.UninstallString) {
                                $newUninst = $p.UninstallString -replace [regex]::Escape($oldPath), $cleanTarget
                                Set-ItemProperty -Path $sub.PSPath -Name "UninstallString" -Value $newUninst -ErrorAction Stop
                            }
                            if ($p.DisplayIcon) {
                                $newIcon = $p.DisplayIcon -replace [regex]::Escape($oldPath), $cleanTarget
                                Set-ItemProperty -Path $sub.PSPath -Name "DisplayIcon" -Value $newIcon -ErrorAction Stop
                            }
                            Write-Color ("  [+] Updated Wargaming uninstall registry: " + $sub.PSChildName) Green
                        } catch {}
                    }
                }
            }
        }
    }
}

function Relocate-GOGGame([PSCustomObject]$GameObj, [string]$TargetLocation) {
    $cleanTarget = $TargetLocation.TrimEnd('\', '/')
    $regPath = $GameObj.ManifestFile

    if ($DryRun) {
        Write-Color ("  [DryRun] Would set '" + $regPath + "\PATH' -> '" + $cleanTarget + "'") Cyan
    } else {
        try {
            Set-ItemProperty -Path $regPath -Name "PATH" -Value $cleanTarget -ErrorAction Stop
            Write-Color ("  [+] Updated GOG key '" + $GameObj.Id + "\PATH' -> " + $cleanTarget) Green
        } catch {
            Write-Color ("  [-] Failed to update registry (requires admin): " + $_.Exception.Message) Yellow
        }
    }
}

function Update-RockstarRegistry([string]$OldPath, [string]$NewPath) {
    if (-not (Test-Path $RockstarBase)) { return }

    $subkeys = Get-ChildItem -Path $RockstarBase -ErrorAction SilentlyContinue
    foreach ($sub in $subkeys) {
        $props = Get-ItemProperty -Path $sub.PSPath -ErrorAction SilentlyContinue

        foreach ($propName in @('InstallFolderEpic', 'InstallFolder')) {
            if ($props.$propName) {
                $currVal = $props.$propName
                if ($currVal.TrimEnd('\', '/') -eq $OldPath.TrimEnd('\', '/') -or ($OldDrive -and $currVal -like "$OldDrive*")) {
                    $targetVal = $currVal -replace [regex]::Escape($OldPath), $NewPath
                    if ($OldDrive -and $NewDrive) {
                        $targetVal = $currVal -replace "^$([regex]::Escape($OldDrive))", $NewDrive
                    }
                    if ($DryRun) {
                        Write-Color ("  [DryRun] Would update Rockstar Registry '" + $sub.PSChildName + "\" + $propName + "': '" + $currVal + "' -> '" + $targetVal + "'") Cyan
                    } else {
                        try {
                            Set-ItemProperty -Path $sub.PSPath -Name $propName -Value $targetVal -ErrorAction Stop
                            Write-Color ("  [+] Updated Rockstar Registry '" + $sub.PSChildName + "\" + $propName + "' -> '" + $targetVal + "'") Green
                        } catch {
                            Write-Color ("  [-] Failed to update Rockstar registry (requires admin): " + $_.Exception.Message) Yellow
                        }
                    }
                }
            }
        }
    }
}


function Unregister-Game([PSCustomObject]$GameObj) {
    Write-Color ("`n[*] Unregistering / Removing ghost manifest for [" + $GameObj.Platform + "] '" + $GameObj.DisplayName + "'...") Yellow
    Write-Color ("    Registered Path : " + $GameObj.InstallLocation) Gray

    if ($DryRun) {
        Write-Color ("  [DryRun] Would unregister/remove manifest: " + $GameObj.ManifestFile) Cyan
        return
    }

    switch ($GameObj.Platform) {
        'Steam' { Unregister-SteamGame -GameObj $GameObj }
        'Epic Games' {
            # 1. Close launcher processes if running so it doesn't recreate the manifest from memory
            $epicProcs = Get-Process -Name 'EpicGamesLauncher' -ErrorAction SilentlyContinue
            if ($epicProcs) {
                $epicProcs | Stop-Process -Force -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 500
                Write-Color "  [+] Closed Epic Games Launcher process" Green
            }

            # 2. Remove manifest and pending files
            if (Test-Path $GameObj.ManifestFile) {
                Copy-Item -Path $GameObj.ManifestFile -Destination ($GameObj.ManifestFile + ".bak") -Force -ErrorAction SilentlyContinue
                Remove-Item -Path $GameObj.ManifestFile -Force -ErrorAction SilentlyContinue
                Write-Color ("  [+] Removed Epic manifest: " + $GameObj.ManifestFile) Green
            }
            $pendingCopy = Join-Path $EpicPendingDir ($GameObj.Id + ".item")
            if (Test-Path $pendingCopy) {
                Remove-Item -Path $pendingCopy -Force -ErrorAction SilentlyContinue
                Write-Color ("  [+] Removed pending manifest: " + $pendingCopy) Green
            }

            # Remove EOS Shared .egi tracking file
            $egiFile = Join-Path $EpicEOSItems ($GameObj.Id + ".egi")
            if (Test-Path $egiFile) {
                Remove-Item -Path $egiFile -Force -ErrorAction SilentlyContinue
                Write-Color ("  [+] Removed Epic Online Services .egi record: " + $egiFile) Green
            }

            # Remove offline cache .dat files
            Get-ChildItem -Path "$env:LOCALAPPDATA\EpicGamesLauncher\Saved\Data" -Filter "OC_*.dat" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

            # 3. Clean AppId from GameUserSettings.ini
            $iniPath = "$env:LOCALAPPDATA\EpicGamesLauncher\Saved\Config\WindowsEditor\GameUserSettings.ini"
            if (Test-Path $iniPath -and $GameObj.AppName) {
                try {
                    $lines = Get-Content $iniPath
                    $filtered = $lines | Where-Object { $_ -notmatch [regex]::Escape($GameObj.AppName) }
                    Write-Utf8NoBom -Path $iniPath -Content ($filtered -join "`r`n")
                    Write-Color "  [+] Cleaned launcher settings cache" Green
                } catch {}
            }

            # 4. Clear webcache to flush UI cache
            Get-ChildItem -Path "$env:LOCALAPPDATA\EpicGamesLauncher\Saved" -Filter "*webcache*" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            Write-Color "  [+] Cleared Epic Games UI web cache" Green
        }
        'Ubisoft Connect' {
            $appId = $GameObj.Id
            $installKey = "$UbisoftInstalls\$appId"
            if (Test-Path $installKey) {
                try {
                    Remove-Item -Path $installKey -Recurse -Force -ErrorAction Stop
                    Write-Color ("  [+] Removed Ubisoft App " + $appId + " registry key") Green
                } catch {
                    Write-Color ("  [-] Registry removal failed (requires admin): " + $_.Exception.Message) Yellow
                }
            }
            $userInstallKey = "$UbisoftUserInstalls\$appId"
            if (Test-Path $userInstallKey) {
                Remove-Item -Path $userInstallKey -Recurse -Force -ErrorAction SilentlyContinue
                Write-Color ("  [+] Removed HKCU Ubisoft InstallState (" + $appId + ")") Green
            }
        }
        'EA App' {
            $regPath = $GameObj.ManifestFile
            if (Test-Path $regPath) {
                try {
                    Remove-Item -Path $regPath -Recurse -Force -ErrorAction Stop
                    Write-Color ("  [+] Removed EA Game registry key: " + $regPath) Green
                } catch {
                    Write-Color ("  [-] Registry removal failed (requires admin): " + $_.Exception.Message) Yellow
                }
            }
        }
        'Wargaming' {
            if (Test-Path $WGCPreferences) {
                try {
                    Copy-Item -Path $WGCPreferences -Destination ($WGCPreferences + ".bak") -Force -ErrorAction SilentlyContinue
                    [xml]$xml = Get-Content $WGCPreferences -Raw
                    $nodes = $xml.SelectNodes("//games_manager/games/game[game_instance_path='" + $GameObj.InstallLocation + "'] | //games_manager/selectedGames/game[game_instance_path='" + $GameObj.InstallLocation + "']")
                    foreach ($n in $nodes) {
                        [void]$n.ParentNode.RemoveChild($n)
                    }
                    $xml.Save($WGCPreferences)
                    Write-Color ("  [+] Removed game entry from Wargaming Game Center preferences") Green
                } catch {}
            }
        }
        'GOG Galaxy' {
            $regPath = $GameObj.ManifestFile
            if (Test-Path $regPath) {
                try {
                    Remove-Item -Path $regPath -Recurse -Force -ErrorAction Stop
                    Write-Color ("  [+] Removed GOG registry key: " + $regPath) Green
                } catch {}
            }
        }
        'Rockstar Games' {
            $regPath = $GameObj.ManifestFile
            if (Test-Path $regPath) {
                try {
                    Remove-ItemProperty -Path $regPath -Name "InstallFolder" -ErrorAction SilentlyContinue
                    Remove-ItemProperty -Path $regPath -Name "InstallFolderEpic" -ErrorAction SilentlyContinue
                    Write-Color ("  [+] Cleared Rockstar game install path registry") Green
                } catch {}
            }
        }
    }

    Write-Color ("  [OK] Game unregistered. The launcher will now treat '" + $GameObj.DisplayName + "' as uninstalled and allow fresh installation.") Green
}

function Relocate-Game([PSCustomObject]$GameObj, [string]$TargetLocation) {
    $cleanTarget = $TargetLocation.TrimEnd('\', '/')
    $oldLocation = $GameObj.InstallLocation

    Write-Color ("`n[*] Relocating [" + $GameObj.Platform + "] '" + $GameObj.DisplayName + "'...") Cyan
    Write-Color ("    From : " + $oldLocation) Gray
    Write-Color ("    To   : " + $cleanTarget) Cyan

    if (-not (Test-Path $cleanTarget) -and -not $DryRun) {
        Write-Color ("[!] Notice: Target directory '" + $cleanTarget + "' does not exist on disk yet.") Yellow
        if (-not $Force) {
            $confirm = Read-Host '    Continue anyway? (Y/N)'
            if ($confirm -notmatch '^[Yy]') {
                Write-Color '    Skipped.' Yellow
                return
            }
        }
    }

    switch ($GameObj.Platform) {
        'Steam'          { Relocate-SteamGame -GameObj $GameObj -TargetLocation $cleanTarget }
        'Epic Games'      { Relocate-EpicGame -GameObj $GameObj -TargetLocation $cleanTarget }
        'Ubisoft Connect' { Relocate-UbisoftGame -GameObj $GameObj -TargetLocation $cleanTarget }
        'EA App'          { Relocate-EAGame -GameObj $GameObj -TargetLocation $cleanTarget }
        'Wargaming'       { Relocate-WargamingGame -GameObj $GameObj -TargetLocation $cleanTarget }
        'Rockstar Games'  { Update-RockstarRegistry -OldPath $oldLocation -NewPath $cleanTarget }
        'GOG Galaxy'      { Relocate-GOGGame -GameObj $GameObj -TargetLocation $cleanTarget }
    }

    Write-Color ("  [OK] Relocation complete for '" + $GameObj.DisplayName + "'.") Green
}

function Find-MatchingGames([array]$Games, [string]$Query) {
    $normQuery = Normalize-GameName $Query
    return @($Games | Where-Object {
        $_.DisplayName -like "*$Query*" -or
        $_.Id -eq $Query -or
        $_.AppName -eq $Query -or
        ($normQuery -and (Normalize-GameName $_.DisplayName) -eq $normQuery)
    })
}

# ----------------- Execution Handlers -----------------

Write-Header
Check-LaunchersRunning

if ($PSCmdlet.ParameterSetName -eq 'Register') {
    $steamMetadata = Test-Path -LiteralPath (Join-Path $Path 'steam_appid.txt') -PathType Leaf
    $ubiMetadata = (Test-Path -LiteralPath (Join-Path $Path 'uplay_install.state')) -or (Test-Path -LiteralPath (Join-Path $Path 'uplay_install.manifest'))
    if ($Platform -eq 'Steam' -or ($Platform -eq 'All' -and $steamMetadata -and -not $ubiMetadata)) {
        Register-SteamGame -FolderPath $Path -ExplicitAppId $AppId -DisplayName $Name -SteamBranch $Branch
        return
    }
    if ($Platform -notin @('All', 'Ubisoft')) {
        throw "-Register supports Steam and Ubisoft Connect folders (requested Platform: $Platform)."
    }
    if ($Name -or $Branch) { throw '-Name and -Branch apply only to Steam registrations. Specify -Platform Steam.' }
    Register-UbisoftGame -FolderPath $Path -ExplicitAppId $AppId
    return
}

$allGames = Get-AllGames

if ($List) {
    Write-Color 'Detected Game Installations:' White
    Write-Host ('-' * 90)
    $index = 1
    foreach ($g in $allGames) {
        $statusStr = if ($g.PathExists) { '[FOUND]' } else { '[MISSING ON DISK]' }
        $statusColor = if ($g.PathExists) { 'Green' } else { 'Red' }
        $pendingStr = if ($g.IsPending) { ' (Pending)' } else { '' }

        Write-Host ('{0,2}. ' -f $index) -NoNewline
        Write-Host ('[{0,-15}] ' -f $g.Platform) -ForegroundColor Cyan -NoNewline
        Write-Host ('{0,-35}' -f $g.DisplayName) -ForegroundColor White -NoNewline
        Write-Host (' {0,-18}' -f "$statusStr$pendingStr") -ForegroundColor $statusColor -NoNewline
        Write-Host (' -> {0}' -f $g.InstallLocation) -ForegroundColor Gray
        $index++
    }
    Write-Host ('-' * 90)
    return
}

if ($PSCmdlet.ParameterSetName -eq 'Unregister') {
    $searchTarget = if ($TargetGame) { $TargetGame } else { $Game }
    $match = Find-MatchingGames -Games $allGames -Query $searchTarget

    if ($match.Count -eq 0) {
        Write-Color ("[-] Error: Could not find any game matching '" + $searchTarget + "'.") Red
        return
    }

    if ($match.Count -gt 1) {
        Write-Color ("[!] Multiple games matched '" + $searchTarget + "'. Please specify exact name, ID, or Platform:") Yellow
        foreach ($m in $match) {
            Write-Color ("    - [" + $m.Platform + "] " + $m.DisplayName + " (" + $m.Id + ")") Gray
        }
        return
    }

    if (-not $Force -and -not $DryRun) {
        $ans = Read-Host ("`nAre you sure you want to unregister '" + $match[0].DisplayName + "' from " + $match[0].Platform + "? (Y/N)")
        if ($ans -notmatch '^[Yy]') {
            Write-Color 'Aborted by user.' Yellow
            return
        }
    }

    Unregister-Game -GameObj $match[0]
    return
}

if ($CleanGhosts) {
    $ghosts = $allGames | Where-Object { -not $_.PathExists }

    if ($ghosts.Count -eq 0) {
        Write-Color "[+] No ghost or missing game installations detected! All registered games exist on disk." Green
        return
    }

    Write-Color ("Found " + $ghosts.Count + " ghost/missing game(s):") Yellow
    foreach ($g in $ghosts) {
        Write-Color ("  - [" + $g.Platform + "] " + $g.DisplayName + " (" + $g.InstallLocation + ")") Gray
    }

    if (-not $Force -and -not $DryRun) {
        $ans = Read-Host "`nDo you want to unregister and remove all these ghost manifests? (Y/N)"
        if ($ans -notmatch '^[Yy]') {
            Write-Color 'Aborted by user.' Yellow
            return
        }
    }

    foreach ($g in $ghosts) {
        Unregister-Game -GameObj $g
    }
    return
}

if ($PSCmdlet.ParameterSetName -eq 'Single') {
    $match = Find-MatchingGames -Games $allGames -Query $Game

    if ($match.Count -eq 0) {
        $cleanNew = $NewPath.TrimEnd('\', '/')
        $hasSteamId = Test-Path -LiteralPath (Join-Path $cleanNew 'steam_appid.txt') -PathType Leaf
        if ($Platform -eq 'Steam' -or ($Platform -eq 'All' -and $hasSteamId)) {
            $candidateId = if ($AppId) { $AppId } elseif ($Game -match '^[1-9]\d*$') { $Game } else { '' }
            Register-SteamGame -FolderPath $cleanNew -ExplicitAppId $candidateId -DisplayName $Game
            return
        }
        $hasUbiFiles = (Test-Path (Join-Path $cleanNew 'uplay_install.manifest')) -or (Test-Path (Join-Path $cleanNew 'uplay_install.state'))
        if (($Platform -in @('All', 'Ubisoft')) -and (Test-Path $cleanNew) -and ($Platform -eq 'Ubisoft' -or $hasUbiFiles)) {
            Write-Color ("[*] No existing registration found for '" + $Game + "'. Registering existing Ubisoft folder...") Cyan
            $candidateId = if ($AppId) { $AppId } elseif ($Game -match '^\d+$') { $Game } else { '' }
            Register-UbisoftGame -FolderPath $cleanNew -ExplicitAppId $candidateId -ExplicitName $Game
            return
        }
        Write-Color ("[-] Error: Could not find any game matching '" + $Game + "'.") Red
        return
    }

    if ($match.Count -gt 1) {
        Write-Color ("[!] Multiple games matched '" + $Game + "'. Please specify exact name, ID, or Platform:") Yellow
        foreach ($m in $match) {
            Write-Color ("    - [" + $m.Platform + "] " + $m.DisplayName + " (" + $m.Id + ")") Gray
        }
        return
    }

    Relocate-Game -GameObj $match[0] -TargetLocation $NewPath
    return
}

if ($PSCmdlet.ParameterSetName -eq 'BulkDrive') {
    $oldNormalized = $OldDrive.TrimEnd('\', '/').ToUpper()
    if (-not $oldNormalized.EndsWith(':')) { $oldNormalized += ':' }

    $newNormalized = $NewDrive.TrimEnd('\', '/').ToUpper()
    if (-not $newNormalized.EndsWith(':')) { $newNormalized += ':' }

    Write-Color ("[*] Bulk replacing drive " + $oldNormalized + " with " + $newNormalized + " across all platforms...") Cyan
    $matches = $allGames | Where-Object { $_.InstallLocation -and $_.InstallLocation.ToUpper().StartsWith($oldNormalized) }

    if ($matches.Count -eq 0) {
        Write-Color ("[-] No games found installed on drive " + $oldNormalized + ".") Yellow
        return
    }

    Write-Color ("Found " + $matches.Count + " game(s) on " + $oldNormalized + ":") White
    foreach ($m in $matches) {
        Write-Color ("  - [" + $m.Platform + "] " + $m.DisplayName + " (" + $m.InstallLocation + ")") Gray
    }

    if (-not $Force -and -not $DryRun) {
        $ans = Read-Host "`nProceed with updating all these games? (Y/N)"
        if ($ans -notmatch '^[Yy]') {
            Write-Color 'Aborted by user.' Yellow
            return
        }
    }

    foreach ($m in $matches) {
        $newLoc = $m.InstallLocation -replace "^$([regex]::Escape($oldNormalized))", $newNormalized
        Relocate-Game -GameObj $m -TargetLocation $newLoc
    }
    return
}

# Interactive Menu
if ($PSCmdlet.ParameterSetName -eq 'Interactive') {
    Write-Color 'Select an option:' White
    Write-Color '  [1] Relocate a single game' Cyan
    Write-Color '  [2] Bulk replace a drive letter across all games (e.g. D: -> E:)' Cyan
    Write-Color '  [3] Clean / Unregister a ghost or stuck game (Fixes install/reinstall blocked)' Yellow
    Write-Color '  [4] Auto-clean all missing/ghost games from launchers' Yellow
    Write-Color '  [5] List all installed games and health check' Cyan
    Write-Color '  [6] Register / Link an existing Ubisoft Connect game folder on disk' Cyan
    Write-Color '  [7] Register an existing Steam game folder on disk' Cyan
    Write-Color '  [Q] Quit' Gray

    $choice = Read-Host "`nChoice"
    switch ($choice) {
        '1' {
            if ($allGames.Count -eq 0) {
                Write-Color '[-] No registered game installations found on this system.' Yellow
                return
            }
            Write-Host "`nSelect a game to relocate:"
            for ($i = 0; $i -lt $allGames.Count; $i++) {
                $g = $allGames[$i]
                $statusColor = if ($g.PathExists) { 'Green' } else { 'Red' }
                $statusStr = if ($g.PathExists) { 'Ready' } else { 'Missing' }
                Write-Host ('  [{0,2}] ' -f ($i + 1)) -NoNewline
                Write-Host ('[{0,-15}] ' -f $g.Platform) -ForegroundColor Cyan -NoNewline
                Write-Host ('{0,-30} ' -f $g.DisplayName) -NoNewline
                Write-Host ('[{0}] ' -f $statusStr) -ForegroundColor $statusColor -NoNewline
                Write-Host ('(' + $g.InstallLocation + ')') -ForegroundColor Gray
            }

            $sel = Read-Host "`nEnter game number"
            $selIndex = [int]$sel - 1
            if ($selIndex -ge 0 -and $selIndex -lt $allGames.Count) {
                $targetGame = $allGames[$selIndex]
                Write-Color ("`nSelected: [" + $targetGame.Platform + "] " + $targetGame.DisplayName) White
                $targetPath = Read-Host 'Enter new directory path for this game'
                if ([string]::IsNullOrWhiteSpace($targetPath)) {
                    Write-Color '[-] Path cannot be empty.' Red
                    return
                }
                Relocate-Game -GameObj $targetGame -TargetLocation $targetPath
            } else {
                Write-Color '[-] Invalid selection.' Red
            }
        }
        '2' {
            $from = Read-Host "`nEnter old drive letter (e.g. D:)"
            $to   = Read-Host 'Enter new drive letter (e.g. E:)'
            if (-not $from -or -not $to) {
                Write-Color '[-] Both drive letters are required.' Red
                return
            }
            & $PSCommandPath -OldDrive $from -NewDrive $to
        }
        '3' {
            if ($allGames.Count -eq 0) {
                Write-Color '[-] No registered game installations found on this system.' Yellow
                return
            }
            Write-Host "`nSelect a game to unregister/clean:"
            for ($i = 0; $i -lt $allGames.Count; $i++) {
                $g = $allGames[$i]
                $statusColor = if ($g.PathExists) { 'Green' } else { 'Red' }
                $statusStr = if ($g.PathExists) { 'Ready' } else { 'Ghost/Missing' }
                Write-Host ('  [{0,2}] ' -f ($i + 1)) -NoNewline
                Write-Host ('[{0,-15}] ' -f $g.Platform) -ForegroundColor Cyan -NoNewline
                Write-Host ('{0,-30} ' -f $g.DisplayName) -NoNewline
                Write-Host ('[{0}] ' -f $statusStr) -ForegroundColor $statusColor -NoNewline
                Write-Host ('(' + $g.InstallLocation + ')') -ForegroundColor Gray
            }

            $sel = Read-Host "`nEnter game number"
            $selIndex = [int]$sel - 1
            if ($selIndex -ge 0 -and $selIndex -lt $allGames.Count) {
                $targetGame = $allGames[$selIndex]
                $confirm = Read-Host ("`nAre you sure you want to remove manifest for '" + $targetGame.DisplayName + "'? (Y/N)")
                if ($confirm -match '^[Yy]') {
                    Unregister-Game -GameObj $targetGame
                } else {
                    Write-Color 'Cancelled.' Yellow
                }
            } else {
                Write-Color '[-] Invalid selection.' Red
            }
        }
        '4' {
            & $PSCommandPath -CleanGhosts
        }
        '5' {
            & $PSCommandPath -List
        }
        '6' {
            $folderPath = Read-Host "`nEnter existing Ubisoft game folder path (e.g. D:\Games\Assassins Creed Syndicate)"
            if ([string]::IsNullOrWhiteSpace($folderPath)) {
                Write-Color '[-] Path cannot be empty.' Red
                return
            }
            $explicitId = Read-Host 'Enter Ubisoft AppId (leave blank to auto-detect)'
            Register-UbisoftGame -FolderPath $folderPath -ExplicitAppId $explicitId
        }
        '7' {
            $folderPath = Read-Host "`nEnter existing folder inside a Steam library's steamapps\common"
            if ([string]::IsNullOrWhiteSpace($folderPath)) { throw 'Path cannot be empty.' }
            $explicitId = Read-Host 'Enter Steam AppId (leave blank to read steam_appid.txt)'
            $displayName = Read-Host 'Enter display name (leave blank to use folder name)'
            $steamBranch = Read-Host 'Enter Steam branch (leave blank for public; e.g. dx11_non-rt)'
            Register-SteamGame -FolderPath $folderPath -ExplicitAppId $explicitId -DisplayName $displayName -SteamBranch $steamBranch
        }
        Default {
            Write-Color 'Goodbye!' Gray
        }
    }
}
