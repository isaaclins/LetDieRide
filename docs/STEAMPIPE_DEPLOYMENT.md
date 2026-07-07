# SteamPipe Deployment Notes

This repo does not contain real Steam app or depot IDs. Fill those in from Steamworks before uploading.

## Required Steamworks Values

- App ID: `TODO_STEAM_APP_ID`
- macOS depot ID: `TODO_MAC_DEPOT_ID`
- Windows depot ID: `TODO_WINDOWS_DEPOT_ID`
- Linux depot ID: `TODO_LINUX_DEPOT_ID`
- Branch: `default` for release, `beta` or `internal` for test builds

## Local Build Inputs

Run from a clean checkout after the final commit:

```sh
make build-all
```

Expected artifacts:

- `build/letdieride-macos.zip`
- `build/letdieride-windows.zip`
- `build/letdieride-linux.zip`

Unzip each artifact into a SteamPipe content folder before upload:

```text
steam-content/
  macos/
    letdieride.app/
      Contents/Resources/LICENSE
      Contents/Resources/THIRD_PARTY_NOTICES.md
  windows/
    letdieride/
      letdieride.exe
      *.dll
      LICENSE
      THIRD_PARTY_NOTICES.md
  linux/
    letdieride/
      letdieride.sh
      letdieride.love
      love.AppImage
```

## Manual Upload Flow

1. Install Steamworks SDK on the release machine.
2. Sign in with a Steamworks account that can upload builds for the app.
3. Create one depot VDF per platform pointing at the matching content folder.
4. Create one app build VDF that references all platform depots.
5. Run SteamCMD with the app build VDF.
6. In Steamworks, set the uploaded build live on an internal branch first.
7. Install from Steam on macOS, Windows, and Linux.
8. Launch each build and verify updater-disabled behavior. Updater checks are opt-in only via `--check-updates` or `LET_DIE_RIDE_ENABLE_UPDATER=1`.
9. Promote the same build to the release branch only after platform smoke passes.

## Example VDF Skeletons

Replace every `TODO_*` value before use.

```text
"DepotBuildConfig"
{
  "DepotID" "TODO_MAC_DEPOT_ID"
  "ContentRoot" "steam-content/macos"
  "FileMapping"
  {
    "LocalPath" "*"
    "DepotPath" "."
    "recursive" "1"
  }
}
```

```text
"AppBuild"
{
  "AppID" "TODO_STEAM_APP_ID"
  "Desc" "Let Die Ride release candidate"
  "BuildOutput" "steam-build-output"
  "ContentRoot" "."
  "SetLive" "internal"
  "Depots"
  {
    "TODO_MAC_DEPOT_ID" "depot_macos.vdf"
    "TODO_WINDOWS_DEPOT_ID" "depot_windows.vdf"
    "TODO_LINUX_DEPOT_ID" "depot_linux.vdf"
  }
}
```

## Platform Smoke After Steam Install

- Launch title screen.
- Confirm no dev menu affordance.
- Confirm visual/capture test flags are ignored unless the build is launched in dev mode.
- Start a seeded run.
- Score one winning round and enter route board.
- Use one shop route.
- Quit and Continue the saved run.
- For macOS, confirm the app can quit without leaving a stale save after game over.

## Known Release Caveats

- Audible output still needs human verification on target hardware.
- Windows and Linux packages were built locally but not launched on their native platforms in this session.
- Steam app/depot IDs and store assets are not present in this repo.
- Third-party asset clearance still needs final source/license mapping before public release.
