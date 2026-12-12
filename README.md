# 🎮 Universal Game Relocator

A lightweight, zero-dependency PowerShell tool to relocate and fix installation paths or drive letters for PC games without re-downloading them.

Supports **Steam**, **Epic Games Launcher**, **Ubisoft Connect (Uplay)**, **EA App (EA Play / Origin)**, **Wargaming.net Game Center**, **Rockstar Games Launcher**, and **GOG Galaxy**.

[Download the latest portable package](https://github.com/Gabarsolon/game-relocator/releases/latest) or [the standalone PowerShell script](https://github.com/Gabarsolon/game-relocator/releases/latest/download/GameRelocator.ps1).

---

## ✨ Features

- 🕹️ **Multi-Platform Support**:
  - **Steam**: Discovers all registered libraries, repairs `appmanifest_<appid>.acf` paths within or between libraries, and registers existing folders for Steam file discovery. Existing branches, installed depot IDs, build IDs and other manifest settings are preserved.
  - **Epic Games Launcher**: Automatically edits `.item` manifest JSON files (`InstallLocation`, `ManifestLocation`, etc.) and restores pending installs.
  - **Ubisoft Connect (Uplay)**: Automatically updates `HKLM\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs\<AppId>` and game configuration keys.
  - **EA App / EA Play**: Updates `HKLM\SOFTWARE\WOW6432Node\EA Games\<Game>` and `Electronic Arts` registry paths (`Install Dir`).
  - **Wargaming.net Game Center**: Automatically links and updates game installations inside `C:\ProgramData\Wargaming.net\GameCenter\preferences.xml` and uninstall registry entries (*World of Tanks*, *World of Warships*, *World of Warplanes*).
  - **Rockstar Games Launcher**: Updates `HKLM\SOFTWARE\WOW6432Node\Rockstar Games\...` registry entries (`InstallFolderEpic` / `InstallFolder`) for titles like *Grand Theft Auto V* and *Red Dead Redemption 2*.
  - **GOG Galaxy**: Updates `HKLM\SOFTWARE\WOW6432Node\GOG.com\Games\<GameId>` registry paths (`PATH`).
- 🧹 **Clean Ghost & Stuck Manifests**: Deleted a game folder or removed an external drive and now the launcher refuses to let you reinstall? Clean and unregister ghost manifests instantly (`-Unregister` or `-CleanGhosts`).
- ⚡ **Bulk Drive Migration**: Swapped drives or changed drive letters (e.g., `D:` to `E:`)? Update all games across all launchers with a single command.
- 🎮 **Interactive Menu**: User-friendly colored CLI menu to browse games, check status, and enter new paths.
- 🛡️ **Safe & Non-Destructive**: Backs up manifests before editing (`.bak`), detects running launcher processes, and supports `-DryRun` simulation mode.
- 🔍 **Health Check / Listing**: `-List` displays all detected games, their platform, and verifies whether the game directory exists on disk.

This tool updates launcher records. **Move or copy the game files to their destination first**; it does not transfer game folders. For Steam, the destination must be a real folder directly inside a registered library's `steamapps\common` directory. Add a new library in Steam's Storage settings first if necessary.

---

## 📦 Quick Start

### Option A: Double-Click Runner
Double-click `relocate.bat` in File Explorer to launch the interactive menu.

### Option B: PowerShell CLI

Open PowerShell (as Administrator) and run:

```powershell
# 1. List all detected games across all platforms & check disk status
.\GameRelocator.ps1 -List

# 2. Relocate a specific game
.\GameRelocator.ps1 -Game "Need for Speed" -NewPath "E:\Games\Need for Speed"
.\GameRelocator.ps1 -Game "Watch_Dogs" -NewPath "E:\Games\Watch_Dogs"
.\GameRelocator.ps1 -Game "Grand Theft Auto V Enhanced" -NewPath "E:\Games\GTAVEnhanced"

# 3. Bulk change drive letters across ALL launchers (e.g. D: -> E:)
.\GameRelocator.ps1 -OldDrive "D:" -NewDrive "E:"

# 4. Register an existing Ubisoft Connect game folder on disk
.\GameRelocator.ps1 -Register -Path "D:\Games\Assassins Creed Syndicate"

# 5. Repair a Steam game's path after moving the files
.\GameRelocator.ps1 -Platform Steam -Game 952060 -NewPath "D:\SteamLibrary\steamapps\common\RE3-nonrt" -DryRun
.\GameRelocator.ps1 -Platform Steam -Game 952060 -NewPath "D:\SteamLibrary\steamapps\common\RE3-nonrt" -Force

# 6. Register an existing Steam folder whose app manifest is missing
.\GameRelocator.ps1 -Register -Platform Steam -AppId 952060 -Name "Resident Evil 3" -Branch dx11_non-rt -Path "C:\Program Files (x86)\Steam\steamapps\common\RE3-nonrt" -DryRun
# Remove -DryRun to apply. Close Steam first, or add -Force for graceful shutdown.

# 7. Dry run (simulate changes without modifying files or registry)
.\GameRelocator.ps1 -Game "Control" -NewPath "E:\Games\Control" -DryRun

# 8. Interactive menu (option 7 registers a Steam folder)
.\GameRelocator.ps1
```

---

## 🛠️ CLI Parameters

| Parameter | Type | Description |
| :--- | :--- | :--- |
| `-List` | Switch | Lists all detected games across platforms, their paths, and disk status. |
| `-Platform <Steam|Epic|Ubisoft|EA|Wargaming|Rockstar|GOG|All>` | String | Filter games by platform (defaults to `All`). |
| `-Game <Name/ID>` | String | Game display name, app name, or installation GUID. |
| `-NewPath <Path>` | String | The target folder path on disk. |
| `-Register` | Switch | Register an existing Steam or Ubisoft Connect folder. Use `-Platform Steam` for Steam. |
| `-Path <Path>` | String | Existing game folder path on disk for `-Register`. |
| `-AppId <Id>` | String | Explicit Steam or Ubisoft AppId. Steam can also read `steam_appid.txt`; a conflicting ID is rejected. |
| `-Name <Name>` | String | Display name for a new Steam registration; defaults to the folder name. |
| `-Branch <Name>` | String | Branch for a new Steam registration; defaults to `public`. Existing branches cannot be changed through path repair. |
| `-OldDrive <Drive>` | String | Old drive letter (e.g. `D:` or `D`) for bulk updates. |
| `-NewDrive <Drive>` | String | New drive letter (e.g. `E:` or `E`) for bulk updates. |
| `-DryRun` | Switch | Preview changes without modifying any files or registry keys. |
| `-Force` | Switch | Bypass interactive prompts. For Steam, request graceful shutdown and wait up to 30 seconds; never force-kill Steam. Other launchers retain their existing process-closing behavior. |
| `-Unregister -TargetGame <Name/ID>` | Switch + String | Archive a Steam manifest or unregister a game from another launcher. Steam game files and saves are preserved. |
| `-CleanGhosts` | Switch | Unregister missing installations on the selected platform. Preview with `-DryRun` first. |

---

## 📋 How It Works

### Ghost Manifests & Reinstall Fix
When a game folder is deleted or moved to an unplugged drive, launchers like Epic Games and Ubisoft still store the game as "installed" in local manifests (`.item`) or registry keys (`Installs\<AppId>`). The launcher UI gets stuck in "Verify", "Resume", or broken state and disables the "Install" button. **Game Relocator** cleans these ghost records so the launcher immediately enables fresh download & installation.

### Steam

Steam's installation root is read from the Windows registry. Libraries are discovered from `steamapps\libraryfolders.vdf` (both current and legacy formats), and games from each library's `appmanifest_<appid>.acf`. Missing or disconnected folders appear in `-List -Platform Steam` so their records can be repaired or archived.

After you move the files, `-Game <AppId> -NewPath <Folder> -Platform Steam` updates `installdir` and moves the manifest to the destination library if needed. Other fields, including branch settings, `InstalledDepots`, build IDs and update preferences, are retained. The source manifest is backed up as `.acf.bak-<timestamp>-<unique-id>`. Writes use UTF-8 without a BOM and replace complete documents; a failed write across libraries restores the original record. Duplicate AppId registrations and conflicting destination records are rejected.

`-Register -Platform Steam -Path <Folder> -AppId <Id>` links an existing folder. If a manifest already exists in another registered library, the tool uses the path-repair workflow and preserves that manifest. With no existing manifest, the tool creates an **update-required discovery record**, with build ID `0` and no invented depot IDs. This is not a verified installation: Steam may need to discover, verify or download files before Play becomes available. New registrations update only on launch. For an older branch such as RE3's `dx11_non-rt`, specify `-Branch dx11_non-rt` and check the branch in Steam before allowing verification or updates; those operations can replace modded files. The tool does not launch a game, start a download, or access save files.

Close the game and Steam before applying changes. `-Force` can ask Steam to exit gracefully, but a game detected as running must be closed first. Restart Steam yourself after applying changes. `-DryRun` keeps Steam running and changes no manifests or backups. `-Unregister -Platform Steam -TargetGame <AppId>` archives only the manifest; game files and saves remain in place. To undo, close Steam and restore the archived manifest to its original `.acf` name, removing any conflicting active record first.

Steam path repair currently requires an immediate child of a registered `steamapps\common` directory and rejects junctions or symbolic links in that target path. It does not create libraries or reconstruct missing build/depot metadata.

Steam's manifest format is [KeyValues, as documented by Valve](https://partner.steamgames.com/doc/sdk/uploading#Debugging_Installation_Issues).

### Epic Games Launcher
Epic Games stores installation data inside JSON manifests located at `C:\ProgramData\Epic\EpicGamesLauncher\Data\Manifests\<GUID>.item`. When a drive letter changes or folders move, Epic marks them as incomplete or pending. **Game Relocator** updates all internal manifest paths (`InstallLocation`, `ManifestLocation`, `CompleteManifestPath`, `PendingManifestPath`, `StagingLocation`) and sets `bIsIncompleteInstall: false`.

### Ubisoft Connect (Uplay)
Ubisoft Connect stores game installation directories in the Windows Registry under `HKLM\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs\<AppId>\InstallDir` and per-user state under `HKCU\Software\Ubisoft\Launcher\Installs\<AppId>`. **Game Relocator** updates existing AppID registry values and game configuration keys, and can also register an existing Ubisoft game folder on disk (reading metadata from `uplay_install.state` / `uplay_install.manifest`) via `-Register -Path "<Folder>"`.

### EA App (EA Play / Origin)
EA games store installation folders under `HKLM\SOFTWARE\WOW6432Node\EA Games\<Game>` and `Electronic Arts` (`Install Dir`). **Game Relocator** updates these paths to point to your new directory or drive.

### Wargaming.net Game Center
Wargaming Game Center stores installed game instance directories in `C:\ProgramData\Wargaming.net\GameCenter\preferences.xml` under `<games_manager><games>`. When WGC is reinstalled or when game folders are moved, **Game Relocator** registers the folder paths and updates the Windows uninstall registry.

### Rockstar Games Launcher
Titles like *GTA V* and *Red Dead Redemption 2* store their installation directories under `HKLM\SOFTWARE\WOW6432Node\Rockstar Games\...` in values such as `InstallFolderEpic` and `InstallFolder`. **Game Relocator** keeps these synchronized with your launcher installations.

### GOG Galaxy
GOG games store installation paths under `HKLM\SOFTWARE\WOW6432Node\GOG.com\Games\<GameId>\PATH`. **Game Relocator** updates this directory seamlessly.

---

## Validation

Run the isolated Steam checks without modifying your launcher records or installed games:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Steam.Tests.ps1
pwsh.exe -NoProfile -File .\tests\Steam.Tests.ps1
```

The checks cover KeyValues parsing, library discovery, branch/build/depot preservation, same-library and cross-library path repair, backups, rollback after a failed destination write, duplicate registrations, invalid paths, dry runs, registration and unregistering. They require no external test framework.

## 📄 License

MIT License. Free to use, modify, and distribute.
