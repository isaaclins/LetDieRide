# Let Die Ride Agent Notes

This repo is undergoing a full game-loop rework. The north-star plan is `docs/ROADMAP.md`; read it before making broad changes.

## Project Shape

- Runtime: LÖVE 2D / Lua.
- Entry point: `main.lua`.
- State screens: `states/*`.
- Shared UI drawing: `functions/ui.lua`.
- Content factories: `content/dice_types.lua`, `content/hands.lua`, `content/items.lua`, `content/stickers.lua`, `content/bosses.lua`.
- Save/load: `functions/saveload.lua`.
- Package: `make love`.

## Current Design Direction

- Dice are the body of the run.
- Stickers are die-attached permanent mutations.
- Boosts are limited one-time tactical items.
- Relics are limited equipped table rules, not permanent passive clutter.
- Hands become an active playbook.
- Shops become route choices.
- Bosses become visible threats players prepare for.

## Verification Commands

- Syntax: `rg --files -g '*.lua' | xargs luac -p`
- Whitespace: `git diff --check`
- Package: `make love`

For visual checks, launch LÖVE with `--window-size=960x540` and `--window-size=1280x720`, then inspect with Computer Use screenshots.

## Working Rules

- Prefer small, shippable phases from `docs/ROADMAP.md`.
- Keep old saves loading when adding state fields.
- Keep new systems visible in the UI as soon as they affect scoring.
- Do not leave duplicate overwritten render functions behind.
- Do not revert user or other-agent changes without explicit instruction.

