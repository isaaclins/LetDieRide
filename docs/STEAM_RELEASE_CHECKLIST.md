# Steam Release Checklist

This repo is moving toward a Steam-ready build, but a passing local `.love` package is not the same thing as a publishable Steam release. Use this checklist for the final release candidate pass.

## Verified In Current Rework

- [x] `lua tests/system_smoke.lua` passes.
- [x] `rg --files -g '*.lua' | xargs luac -p` passes.
- [x] `make love` produces `build/letdieride.love`.
- [x] Current workspace builds `build/letdieride-macos.zip`, `build/letdieride-windows.zip`, and `build/letdieride-linux.zip`.
- [x] Built macOS app launches with `--steam` and no dev menu affordance.
- [x] Rebuilt macOS bundle launches through `open` with bundle id `com.isaaclins.letdieride`, executable `letdieride`, display name `Let Die Ride!`, and custom ICNS.
- [x] `git diff --check` passes.
- [x] GitHub updater is opt-in with `--check-updates` or `LET_DIE_RIDE_ENABLE_UPDATER=1`; `--steam`, `--no-updater`, and `LET_DIE_RIDE_DISABLE_UPDATER=1` keep it disabled.
- [x] Dev menu is hidden unless launched with `--dev` or `LET_DIE_RIDE_DEVTOOLS=1`; `--steam` overrides the env var and keeps it disabled.
- [x] Release-only visual scenario/capture flags are ignored outside dev mode.
- [x] Save loading evaluates saved chunks with an empty environment where supported.
- [x] Save version 9 persists stable round sub-state/result data, including paid scoring results.
- [x] Preview/final scoring no longer reruns Echo Die or consumes Echo RNG.
- [x] Visual captures exist for route board, Training branches, boss preview, sticker overlay, replacement overlay, bench shop, and game over recap.
- [x] Object-level purchase smoke covers Dice, Stickers, Boosts, Relics, and Training routes.
- [x] Mid-shop save state preserves selected route and generated offers.
- [x] Packaged macOS app manual pass covered splash, random seed start, scoring, route board, Boosts route, Cash Out use, Training branch update, Relic equips, mid-shop Continue, boss prep, boss scoring, and post-boss route return.
- [x] Boss round intro waits for explicit roll input and cannot accidentally score from the intro card.
- [x] Boss target is locked across intro, top bar, preview, result, payout, and saved boss context.
- [x] Packaged boss-card and live-round layouts inspected at 960x540 and 1280x720.
- [x] Normal packaged run from title to first game over passes with seed `FAIL0002`.
- [x] Game over clears the saved run; returning to title removes Continue.
- [x] Fullscreen settings toggle works and fullscreen settings layout remains readable.
- [x] Music volume slider and keybinding reset/remap UI respond in packaged app.
- [x] Route-board keyboard navigation and Enter selection work in packaged app.
- [x] Keyboard Training offer purchase works in packaged app.
- [x] Manual packaged Dice purchase opens replacement modal and benches the replaced die.
- [x] Manual packaged Sticker purchase opens active/bench target modal and applies the sticker.
- [x] Manual packaged direct bench/unbench keeps stickered die identity visible.
- [x] Manual packaged relic shelf/loadout swap works when active slots are full.
- [x] App icon source, window title, save identity, license, and credits metadata are present; `credits.json` validates.
- [x] `THIRD_PARTY_NOTICES.md` is present for package-level notices and remaining asset-clearance tracking.
- [x] Opening Tutorial preserves an existing Continue save in the packaged app.
- [x] Quitting on a scoring result and continuing resumes the result without duplicate payout in the packaged app.
- [x] Steam-mode visual scenario/capture flags are ignored in the packaged app.
- [x] Steam store copy and asset checklist drafted in `docs/STEAM_STORE_DRAFT.md`.
- [x] Manual SteamPipe deployment process documented in `docs/STEAMPIPE_DEPLOYMENT.md`.

## Release Candidate Must Pass

- [x] Fresh run from title to first game over without dev menu.
- [x] Continue saved run from title screen.
- [x] Route-board selection with mouse and keyboard.
- [x] Buy path for Dice, Stickers, Boosts, Relics, and Training.
- [x] Boost use during a round.
- [x] Relic equip/swap during shop.
- [x] Bench/unbench dice and verify stickers stay attached.
- [x] Hand branch cycling and scoring preview update.
- [x] Boss preview and boss round behavior.
- [x] Game over recap with active and benched dice.
- [x] 960x540, 1280x720, and full-screen visual pass.
- [x] Tutorial launch preserves an existing Continue save in the packaged app.
- [x] Quitting or unfocusing on a scoring result resumes the result without duplicate payout in the packaged app.
- [ ] Audio volume, fullscreen, vsync, and pause-on-unfocus settings pass. Settings UI responds; audible output validation remains.

## Steam Packaging

- [ ] Build macOS, Windows, and Linux packages from a clean checkout.
- [ ] Launch each package with updater disabled.
- [x] Confirm macOS bundle identity, app icon, window title, save identity, package notices, and license/credits after final rebuild.
- [x] Confirm no debug/dev affordance is visible in normal play.
- [x] Decide Steam Deck/controller scope for v1.0: keyboard/mouse first; Steam Deck/controller-first UI is explicitly post-v1.0 unless the launch scope changes.
- [ ] Prepare store capsule art, screenshots, trailer/GIFs, short description, and long description. Store copy is drafted; final art/trailer assets remain.
- [ ] Complete third-party asset clearance: map every non-original asset in `content/` to author, source URL, license, and commercial redistribution permission.
- [x] Prepare depot upload scripts or document the manual SteamPipe upload process.

## Not Required For First Steam Build

- Steamworks achievements.
- Online leaderboards.
- Cloud saves.
- Localization.
- Controller-first UI.
- Multiplayer or asynchronous seed sharing.
