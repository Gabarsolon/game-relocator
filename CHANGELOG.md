# Changelog

## 1.3.0

- Add Steam discovery across registered libraries, including legacy library listings.
- Repair Steam install paths within a library or across libraries after game files have been moved. Preserve existing build IDs, depot manifests, branches and update preferences.
- Register existing Steam folders with an explicit AppId or `steam_appid.txt`. Missing app manifests produce an update-required discovery record, not an assumed verified installation. Support optional display names and branch selection for new registrations.
- Add interactive Steam registration, dry runs and duplicate/path validation.
- Back up Steam app manifests before replacement; archive old registrations without touching game files or saves. Roll back the old record if a cross-library manifest write fails.
- Require Steam to be closed before writes. `-Force` requests a graceful shutdown without force-killing the client. Running games must be closed first.
- Include the pending Ubisoft folder registration improvements: read folder metadata, resolve AppIds, and update installation state and paths.
- Add 46 isolated Steam checks, verified with Windows PowerShell 5.1 and PowerShell 7.

Validation also confirmed Steam recognizes a previously unregistered RE3 folder on the `dx11_non-rt` branch. Game launch and Steam's file verification/download workflow were not exercised.

## 1.1.0

- Write Epic manifests without a UTF-8 BOM.
