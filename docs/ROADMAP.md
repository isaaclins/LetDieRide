# Let Die Ride Steam Rework Roadmap

*Status: Phase 5/6 release-candidate polish in progress*
*Last updated: 2026-07-07*

## Vision

Let Die Ride is a dice roguelike about building a scoring engine from dice, stickers, boosts, equipped relics, and an evolving hand playbook while preparing for visible boss threats.

The rework goal is not “more items.” The goal is a sharper run loop where every major system keeps asking the player to make decisions:

- **Dice** are the body of the run.
- **Stickers** are permanent mutations attached to dice.
- **Boosts** are limited tactical one-shot plays.
- **Relics** are equipped table rules with limited active slots.
- **Hands** are a configurable playbook, not just an upgrade list.
- **Shops** are route choices, not one mixed shelf.
- **Bosses** are visible threats the player can prepare for.

## Stack

| Layer | Choice | Why |
| --- | --- | --- |
| Runtime | LÖVE 2D + Lua | Existing project stack, lightweight and shippable |
| State | `main.lua` state machine + `states/*` | Existing simple architecture; extend carefully |
| Content | Lua content tables in `content/*` | Easy iteration, deterministic seeded runs |
| Persistence | Custom Lua serializer in `functions/saveload.lua` | Existing deterministic save/load path |
| UI | Immediate-mode drawing via `functions/ui.lua` | Existing game UI pattern; no framework migration |
| Testing | `luac -p`, Lua smoke tests, LÖVE visual passes | Current repo has lightweight tests; expand with content/system tests |
| Release | `make love`, LÖVE package | Existing package target builds `build/letdieride.love` |

## Data Model

The repo is not database-backed; the “data model” is in Player state, content templates, and save payloads.

### Player

Current:
- `dice_pool`
- `hands`
- `items`
- `currency`
- `round`
- `base_rerolls`, `max_rerolls`, `rerolls_remaining`
- `max_dice`

New:
- `boosts`: carried boost instances, max `boost_slots`
- `boost_slots`: default 2
- `relics`: owned relic instances
- `active_relics`: equipped relic slot list, max `relic_slots`
- `relic_slots`: default 3
- `dice_bench`: inactive dice not currently rolled
- `active_dice_slots`: current dice pool cap for round play
- `known_hands`: unlocked hand names
- `active_hands`: equipped hand names for scoring
- `hand_slots`: default active playbook size
- `next_boss_name`: previewed boss threat
- `shop_route`: selected between-round route
- `round_flags`: per-round facts such as rerolls spent, boosts used, no-reroll score eligibility

### Boost

New object/content type.

- `name`
- `description`
- `icon`
- `cost`
- `rarity`
- `timing`: `pre_score`, `pre_reroll`, `instant`, `shop`
- `phase`
- `consumed`
- `effect(self, context)`
- optional `condition(player, context)`

### Relic

Reclassify from current personal `Item` behavior.

- `name`
- `description`
- `icon`
- `cost`
- `trigger_type`
- `slot_rule`: normal, boss-only, shop-only, cursed, etc.
- `equipped`
- `charges` or `cooldown` where useful
- `effect(self, context)`

### Hand Playbook

Existing `Hand` remains the scoring primitive.

New fields:
- `unlocked`
- `active`
- `branch_options`
- `branch_id`
- `tags`: pair, straight, parity, large-pool, risky, etc.

### Shop Route

Not persisted as a long-lived entity unless saving mid-shop.

Routes:
- Dice Foundry
- Sticker Lab
- Boost Counter
- Relic Shelf
- Training Table
- Black Market / Economy events in later phase

## Phase Summary

| Phase | Goal | Main files | Sessions |
| --- | --- | --- | --- |
| 0 | Durable plan and repo memory | `docs/ROADMAP.md`, `CLAUDE.md`, `SESSION.md` | 1 |
| 1 | Core decision systems | `objects/player.lua`, `objects/item.lua`, `content/items.lua`, `states/round.lua`, `functions/saveload.lua` | 2-3 |
| 2 | Between-round routing | `states/shop_state.lua`, `objects/shop.lua`, `main.lua`, `functions/ui.lua` | 2-3 |
| 3 | Dice bench + hand playbook | `objects/player.lua`, `content/hands.lua`, `states/shop_state.lua`, `states/round.lua` | 2-3 |
| 4 | Boss prep + content depth | `content/bosses.lua`, `content/dice_types.lua`, `content/items.lua`, `content/stickers.lua` | 2 |
| 5 | Economy texture + release polish | docs, tests, settings, screenshots, package | 2 |
| 6 | Final Steam readiness audit | full repo | 1-2 |

## Phase 0 — Roadmap and Memory

*Goal: Any future agent can resume the rebuild without losing intent.*
*Depends on: Current repo*

### Task Checklist

- [x] Create `docs/ROADMAP.md` with vision, phases, data model, and definitions of done.
- [x] Create `CLAUDE.md` with repo-specific instructions and roadmap pointer.
- [x] Create `SESSION.md` with current phase and resume notes.
- [x] Fold in sidecar agent findings after they return.

### Definition of Done

- `docs/ROADMAP.md`, `CLAUDE.md`, and `SESSION.md` exist.
- Current phase is clear.
- Next unchecked task is obvious.

## Folded-In Audit Findings

These findings came from sidecar agents plus a Fable design/code pass and should steer later phases:

- **Hand playbook must produce felt decisions.** Current scoring auto-solves the best combination, so disabling or upgrading hands can be invisible unless the playbook changes solver rules, adds exclusive hand buffs, or eventually lets the player choose a hand line.
- **Route shops need an RNG contract.** Seeded runs can either mean "same choices, same run" or each route can be pre-generated from route sub-seeds. Pick before Phase 2 save/load work.
- **Boost balance needs both archetypes.** Remaining-reroll scoring can make "never reroll" dominant, so spend-reroll tools like Last Chance and Emergency Toss need equal support.
- **Relic shelf needs enough content immediately.** Three active slots over only a few passives is not a real loadout, so Phase 1 pulls extra relic content forward.
- **Die mods need an explicit fate.** The code still supports `die.items` even though stickers are the main die-mutation system. Decide whether to migrate old die mods into stickers or keep the legacy path.
- **Boss preview and bench rules must be explicit.** Each boss needs a ruling for active dice vs benched dice before dice bench ships.
- **Preview and final scoring should share one pipeline.** They are currently near-duplicates; any new score-changing system risks preview/final drift until this is extracted.
- **Steam builds need updater and save hardening.** Initial fixes landed: updater checks are opt-in, saved chunks run with an empty environment where supported, and stable round-result state is persisted to avoid duplicate payouts after mid-result saves.

## Phase 1 — Boosts, Relic Shelf, and Score Sources

*Goal: Rerolls and relics become explicit, visible decision systems.*
*Depends on: Phase 0*

### What's New

- Boost tray with limited carried one-shot items.
- First four boosts:
  - Momentum Boost: final score gains +35% per remaining reroll.
  - Free Spin: next reroll is free.
  - Cash Out: consume remaining rerolls for flat score.
  - Emergency Toss: reroll unlocked dice even at 0 rerolls.
- Relic shelf with limited active slots and owned/inactive relics.
- Added first loadout-pressure relics:
  - Calm Core rewards no-reroll rounds.
  - Last Chance rewards fully spending rerolls.
  - Clampdown rewards lock-heavy rounds.
  - Sticker Album rewards sticker-heavy dice.
  - Boost Rig enables boost-chaining rounds.
  - Greedy Ledger supports economy builds.
- Current personal items migrate conceptually into relics.
- Score multiplier source tracking so UI can say “Momentum x2.0” instead of labeling all true multipliers as glass.
- Additive score source tracking so UI can say “Cash Out +60” instead of showing anonymous bonus numbers.

### Data Layer

- [x] Add `objects/boost.lua`.
- [x] Add `content/boosts.lua`.
- [ ] Decide whether `content/items.lua` remains relic content or is split into `content/relics.lua`.
- [x] Extend `Player:new()` with boosts, boost slots, relic shelf, relic loadout, relic slots, round flags.
- Add helper methods:
  - [x] `Player:addBoost(boost)`
  - [x] `Player:useBoost(index, context)`
  - [x] `Player:addItem(relic)` as the current relic add path
  - [x] `Player:cycleRelicSlot(slot)`
  - [x] active relics through `player.items = player.relic_loadout`
  - [x] `Player:resetRoundFlags()`

### Scoring

- [x] Add context helper for true score multipliers:
  - `context.score_mult`
  - `context.score_mult_sources`
  - helper function to append `{ label, factor }`
- [x] Add context helper for additive score sources.
- [x] Extract preview/final scoring into shared `functions/round_scoring.lua`.
- [x] Update Glass Die to register a source.
- [x] Update preview and scoring result panels to render source lists.
- [x] Track `rerolls_spent_this_round` and `boosts_used_this_round`.

### UI

- [x] Round screen: add boost tray near Reroll/Score.
- [x] Round score panel: show boost/relic score sources in preview.
- [x] Result modal: show score source list cleanly.
- [x] Shop: temporarily show boosts/relics in existing shop until Phase 2 routing is built.
- [ ] Tutorial/dev menu: expose boost/relic smoke paths.

### Persistence

- [x] Save/load:
  - `boosts`
  - `boost_slots`
  - `relic_shelf`
  - `relic_loadout`
  - `relic_slots`
  - per-item/relic trigger state
- [x] Bump save version.
- [x] Support old version 1-3 saves by treating previous `item_names` as owned/equipped relics.
- [x] Preserve in-round boost and boss context on resume.

### Testing & Polish

- [x] Add Lua smoke tests for boost consumption, score source labels, old save migration, save round-trip, active-only relic effects, and Echo scoring.
- [x] Extract or centralize preview/final score calculation before adding more score-changing systems.
- [x] Run `rg --files -g '*.lua' | xargs luac -p`.
- [x] Run `make love`.
- [x] Visual test at 960x540 and 1280x720.

### Definition of Done

- Player can acquire, carry, and use boosts.
- Player can own more relics than active slots and swap active relics.
- Boosts visibly change score preview and final score.
- Save/load preserves boosts and relic shelf.
- Old saves still load.

## Phase 2 — Shop Routing

*Goal: Between rounds becomes a strategic route choice instead of a mixed shopping list.*
*Depends on: Phase 1*

### What's New

- Route select appears after winning a round:
  - Dice Foundry
  - Sticker Lab
  - Boost Counter
  - Relic Shelf
  - Training Table
- Each route shows focused offers and the player’s relevant inventory.
- Continue button remains predictable and visible.

### Current Implementation Slice

- [x] Added header route tabs for Dice, Stickers, Boosts, Relics, and Training.
- [x] Filtered the middle shop panel for Stickers, Boosts, and Relics.
- [x] Added route-specific bottom context: boost tray on Boosts, active relic slots on Relics.
- [x] Preserved the existing dice and training columns while route-select UX is iterated.
- [x] Added an internal route-board entrance before the focused shop.
- [x] Route board keeps active dice and bench visible above the route decision.
- [x] Added launch-only visual flags for route board, sticker apply overlay, and die replacement overlay.
- [x] Visually inspected route board at 960x540 and 1280x720.
- [x] Visually inspected sticker and replacement overlays at 960x540.
- [x] Persist selected shop route, route-board substate, and generated shop offers for mid-shop save/load.

### State Flow

Current:
`round -> shop -> round`

Target:
`round -> route_select -> focused_shop -> round`

Implementation can keep `state = "shop"` and use a `shop_substate` internally first, then split later only if needed.

### UI

- Route cards show:
  - route name
  - what it sells
  - current pressure/need
  - key inventory summary
- Focused shop screens:
  - Dice Foundry: offered dice, active pool, bench preview.
  - Sticker Lab: sticker offers, apply/reapply affordances, die mod inspection.
  - Boost Counter: boost tray, slot limits, purchase/use rules.
  - Relic Shelf: owned bench, active shelf, equip/swap.
  - Training Table: active hand playbook and upgrade/branch offers.

### Testing

- [x] Keyboard navigation through route select.
- [ ] Keyboard navigation through each shop route.
- [x] Object-level purchase path for one offer per route.
- [ ] Mouse purchase path for one offer per route.
- [x] 960x540 and 1280x720 screenshots for round/shop; Boost route and route board verified at minimum size.

### Definition of Done

- Player chooses a route each shop visit.
- Each route has a focused UI and at least one meaningful action.
- No old mixed “everything shop” remains as the primary interface.

## Phase 3 — Dice Bench and Hand Playbook

*Goal: Dice and hands become loadouts, not just linear accumulation.*
*Depends on: Phase 2*

### What's New

- Active dice pool and dice bench.
- Stickers stay attached to their dice when benched.
- Hand playbook with limited active scoring hands.
- Discover/replace/upgrade/branch hands through Training Table.

### Rules

- Active dice slots start at current baseline.
- Extra dice can move to bench instead of forcing replacement.
- Only active dice roll and score.
- Active hand slots start generous enough to preserve current feel, then tighten with upgrades.
- Scoring only considers active hands.

### UI

- Round hand rail shows active hands only, with a hint for bench/playbook.
- [x] Dice Foundry/shop header shows active pool and bench.
- [x] Sticker and replacement overlays can target active or bench dice.
- [x] Game-over recap separates active dice and bench dice.
- [x] Dev menu has basic bench/unbench setup controls.
- [x] Training Table shows active hands and can cycle the active playbook.
- [x] Training Table shows Core/Steady/Greedy branch choices for active hands.

### Persistence

- [x] Save active/bench dice separately.
- [x] Save active/known hand names and active hand slots.
- [x] Migrate current saves by making all current dice active.
- [x] Migrate current hands into known/active playbook state once hand playbook lands.

### Current Implementation Slice

- [x] Added `dice_bench`, `active_dice_slots`, and `dice_bench_slots` to Player.
- [x] Added bench/unbench/swap helpers while preserving stickered die objects.
- [x] Replacements bench the old active die when possible; bench dice can be replaced directly.
- [x] Extra dice purchases use owned collection capacity and overflow into bench when active is full.
- [x] Save version 5 persists bench dice and slot counts.
- [x] Added smoke coverage for bench flow, bench scoring exclusion, replacement preservation, and bench save/load.
- [x] Fixed `Sticker:clone()` on newer Lua by using `table.unpack`.
- [x] Fixed Sticker Album counting keyed sticker tables as zero.
- [x] Added launch-only visual test flags for shop, round, and game-over bench states.
- [x] Visually inspected bench shop at 1280x720 and 960x540 plus bench game-over recap at 1280x720.
- [x] Added known/active hand playbook state with six active starter slots for new runs.
- [x] Save version 9 persists known hands, active hands, hand slot count, hand branches, shop route substate, generated shop offers, and stable round-result state.
- [x] Round preview/final scoring use only active hands.
- [x] Training route shows active playbook slots and can cycle slot assignments.
- [x] Visually inspected Training route active playbook at 960x540 via clean in-game capture.
- [x] Boss content has explicit active-vs-bench rules and pre-roll preview language.
- [x] Added `--visual-round-boss` for boss pre-roll captures.
- [x] Visually inspected boss pre-roll at 960x540 and 1280x720 via clean in-game capture.
- [x] First hand branch choices are implemented: Core, Steady, and Greedy.
- [x] Visually inspected Training route branch pills at 960x540.
- [x] Boss rules have explicit active-vs-bench treatment.

### Definition of Done

- Player can bench and unbench dice between rounds.
- Player can configure active hands.
- Stickers and die mods remain attached to the physical die object.
- Score preview and result use only active hands/dice.

## Phase 4 — Boss Prep and Content Depth

*Goal: Bosses are threats players prepare for with route, boost, relic, dice, and hand choices.*
*Depends on: Phase 3*

### What's New

- Next boss preview appears 1-2 rounds early.
- Boss prep panel in shop/route select.
- Bosses target different build axes:
  - reroll pressure
  - sticker pressure
  - bench pressure
  - hand playbook pressure
  - relic shelf pressure
- New content families for save-reroll and spend-reroll builds.

### Content Targets

- 8-12 boosts.
- 10-12 relics.
- 3-4 new dice types.
- 4-6 new hand branches or unlockable hands.
- 3-5 new bosses or boss variants.
- Sticker interactions with boosts/relics/rerolls where clean.

### Definition of Done

- Player can see upcoming boss pressure before it hits.
- At least three shop routes offer meaningful counterplay to at least one boss.
- Content has both conserve-reroll and spend-reroll archetypes.

## Phase 5 — Economy Texture and Release Polish

*Goal: The game feels complete enough for broad playtesting.*
*Depends on: Phase 4*

### Economy

- Interest cap and hoarding decisions become visible.
- Add skip-shop reward, debt boost, coupon boost, and sell/buyback where they add decisions.
- Balance early costs so every route can be useful by round 2-3.

### Polish

- Update tutorials for new systems.
- [x] Update dev menu with boost/relic controls.
- [ ] Update dev menu with route/bench/playbook controls.
- Add empty states and tooltips for every new panel.
- Update screenshots in docs.
- Refresh README and docs.

### Tests

- Content smoke: all content factories create valid objects.
- Save/load roundtrip with old and new fields.
- Scoring smoke for multiplier sources.
- Route smoke for each shop route.

### Definition of Done

- A fresh player can understand the new systems from UI/tutorial alone.
- No obvious dead panels, stale text, or hidden old UI.
- Build package succeeds.

## Phase 6 — Steam Readiness Audit

*Goal: Produce a release-candidate local build and a clear remaining Steam checklist.*
*Depends on: Phase 5*

### Checks

- Syntax: `rg --files -g '*.lua' | xargs luac -p`
- Tests: all Lua tests in `tests/`
- Build: `make love`
- Visual: LÖVE screenshots at 960x540, 1280x720, and one tall/narrow-ish size if supported.
- Manual e2e:
  - new game
  - tutorial
  - route select
  - each shop route
  - boost usage
  - relic equip/swap
  - dice bench
  - hand playbook
  - boss preview and boss round
  - save/load
  - game over

### Steam Checklist

- [x] App icon and window title configured.
- [x] Default window modes sane.
- [x] No debug/dev affordance visible by default.
- [x] Credits/license present in README and repo license.
- [x] Save path stable.
- [x] GitHub updater is opt-in and disabled for Steam builds by default.
- [x] Save chunks run with a restricted environment where supported.
- [x] Package artifact produced with `make love`.
- [x] macOS, Windows, and Linux distributable zips produced with `make build-all`.
- [x] Packaged macOS app manually tested through route board, Boosts, Training, Relics, boss prep, boss scoring, and Continue restore.
- [x] Boss intro/target consistency bugs found by packaged visual testing and fixed.
- [x] Known issues documented in `docs/STEAM_RELEASE_CHECKLIST.md`.

## Deliberately Not Building Yet

- Online leaderboards.
- Steamworks API integration.
- Achievements.
- Controller support beyond existing keyboard/mouse expectations.
- Full localization.
- Procedural art overhaul.
- Multiplayer or asynchronous sharing.

These can come after the core loop is great.

## Resume Protocol

When resuming:

1. Read this file.
2. Read `SESSION.md`.
3. Run `git status --short`.
4. Find the first unchecked task in the current phase.
5. Continue without asking unless blocked by missing credentials or an impossible design ambiguity.
