# Let Die Ride!

**A Yahtzee Roguelike** — Roll. Lock. Score. Survive.

Built with [LÖVE2D](https://love2d.org/) (v11.5)

<!-- Add your own screenshots here: place images in docs/screenshots/ -->
<!-- Recommended: title.png, gameplay.png, shop.png, gameover.png -->

![Title Screen](docs/screenshots/title.png)
![Gameplay](docs/screenshots/gameplay.png)
![Route Board](docs/screenshots/route-board.png)
![Training Branches](docs/screenshots/training-branches.png)
![Boss Preview](docs/screenshots/boss-preview.png)

---

## What Is This?

Let Die Ride! is a dice roguelike about building a scoring engine from physical dice, stickers, limited-use boosts, equipped relics, and an evolving hand playbook. Each round you roll active dice, lock keepers, spend or save rerolls, and try to clear a rising target. Between rounds you choose a route, tune your dice bench, branch your active hands, and prepare for visible boss threats.

---

## Features

- **13 scorable hands** from High Roll to the elusive Pyramid
- **Active dice plus bench** - bench dice keep stickers but do not roll or score
- **Route-board shop** - choose Dice, Stickers, Boosts, Relics, or Training before buying
- **Sticker system** - attach stackable die mutations to active or benched dice
- **Limited boosts** - carry a small tray of one-shot tactical items
- **Relic loadout** - own more relics than you can equip and swap active table rules
- **Hand playbook branches** - tune hands as Core, Steady, or Greedy
- **5 boss encounters** every 4th round with explicit active-vs-bench rules
- **Seeded runs** — share a seed, get the same game
- **Autosave** — quit anytime, pick up where you left off
- **Tutorial** — 20-step guided walkthrough for new players
- **Cross-platform** — macOS, Windows, Linux
- **Steam-safe updater** — GitHub update checks are opt-in with `--check-updates` or `LET_DIE_RIDE_ENABLE_UPDATER=1`

---

## How to Play

### The Basics

Each round, you need to hit a **target score** by forming hands from your dice pool. The target starts at 40 and scales by 1.35x each round — it gets steep fast.

### Round Flow

```
Roll all dice → Lock the keepers → Reroll the rest → Score your hand
```

1. **Roll** — All your dice are rolled automatically at the start of each round.
2. **Lock** — Click dice (or press 1-5 / Space) to lock ones you want to keep.
3. **Reroll** — Press R to reroll all unlocked dice. You start with 3 rerolls per round.
4. **Score** — Press Enter to submit. The game finds the best possible hand from your dice.

### Scoring

Your score is calculated as:

```
Score = (Hand Base + Sum of Matched Dice) × Hand Multiplier
```

Then dice abilities, stickers, boosts, and active relics layer on top. For example, an **X of a Kind** of 5s:

```
(30 base + 15 from dice) × 2.0 multiplier = 90 points
```

### Between Rounds

Beat a round and you choose a shop route before buying:

- **Dice** - replace active or benched dice, or buy extra dice into available slots
- **Stickers** - attach stackable die mutations to active or benched dice
- **Boosts** - buy one-shot items for the next round
- **Relics** - buy permanent relics, then equip only a limited active loadout
- **Training** - upgrade hands, arrange active hand slots, and cycle hand branches

Your first die or hand purchase each shop visit is **free** - choose wisely.

### Dice Bench

Only active dice roll and score. Benched dice keep their stickers and can be brought back later. Replacing an active die moves the old die to the bench when there is room, so a rare stickered die is no longer automatically lost.

### Hand Branches

Hands can stay **Core** or be tuned between two tradeoffs:

| Branch | Effect |
|--------|--------|
| Core | Original scoring shape |
| Steady | More base score, lower multiplier |
| Greedy | Lower base score, higher multiplier |

### Currency

After each round you earn currency from:

| Source | Amount |
|--------|--------|
| Base reward | max(5, target / 8) |
| Overkill bonus | score / 10 (if score >= 2× target) |
| Unused rerolls | 1 per reroll saved |
| Interest | 1 per $5 held (max 5) |

**Tip:** Hoarding currency for interest is a legitimate strategy — $25 in the bank nets you $5 interest every round.

### Boss Rounds

Every 4th round is a **boss round**. Bosses apply rule-bending modifiers:

| Boss | Effect |
|------|--------|
| The Lockdown | Locks 30% of active dice to random values; bench is safe |
| The Inverter | Inverts active dice values (1/6, 2/5, 3/4); bench is safe |
| The Collector | Replaces one active die with a Normal Die after the round; bench is safe |
| The Miser | Reduces your rerolls by 2 |
| The Silencer | Suppresses active dice abilities |

---

## Hand Reference

Hands are detected automatically from the active playbook - inactive hands do not score.

| Hand | Requirement | Base | Mult |
|------|-------------|------|------|
| Pyramid | 1×2, 3×4, 5×6 (9+ dice) | 200 | ×10 |
| Full Run | All 1-6 present (6+ dice) | 110 | ×5.2 |
| Two Triplets | 2 different triples (6+ dice) | 88 | ×4.4 |
| Three Pairs | 3 different pairs (6+ dice) | 70 | ×3.6 |
| Large Straight | 5 consecutive values | 58 | ×3.4 |
| Full House | Triple + Pair | 60 | ×3.0 |
| All Even | All dice even (5+ dice) | 52 | ×2.8 |
| All Odd | All dice odd (5+ dice) | 52 | ×2.8 |
| Small Straight | 4 consecutive values | 34 | ×2.6 |
| X of a Kind | 3+ same value, scales with count | 22+ | ×1.8+ |
| Two Pair | 2 different pairs | 24 | ×1.8 |
| Pair | 2 same value | 12 | ×1.6 |
| High Roll | Any single die | 5 | ×1 |

Hands can be upgraded in Training, equipped into active playbook slots, and branched into Core/Steady/Greedy scoring shapes.

---

## Dice Types

| Die | Ability | Description |
|-----|---------|-------------|
| Normal | — | Standard die, equal odds |
| Light | Featherweight | Only rolls 1, 2, or 3 |
| Heavy | Heavyweight | Only rolls 3, 4, 5, or 6 |
| Glass | Glass Cannon | x1.5 score mult when scored with, 10% shatter on reroll |
| Odd | Odd Synergy | +5 bonus when landing on an odd value |
| Even | Even Synergy | +5 bonus when landing on an even value |
| Wild | Wild Card | You choose its value each round |
| Mirror | Reflection | Flips value after rolling (1↔6, 2↔5, 3↔4) |
| Echo | Echo | Copies another random die's value |

---

## Controls

| Action | Key | Mouse |
|--------|-----|-------|
| Lock/Unlock die | 1-5 (or 0) / Space | Click die |
| Reroll | R | Click button |
| Score | Enter | Click button |
| Sort dice | Q | — |
| Show tooltip | E | — |
| Use boost slot | F1/F2 | Click boost tray |
| Choose shop route | 1-5 / Enter | Click route card |
| Navigate | Arrow keys | — |
| Pause | Escape | — |

---

## Running the Game

### Prerequisites

- [LÖVE2D 11.5](https://love2d.org/)

### From Source

```bash
git clone https://github.com/isaaclins/letdieride.git
cd letdieride
love .
```

### Dev Mode (auto-restart on file change)

```bash
make dev
```

Requires `fswatch` (`brew install fswatch` on macOS). Falls back to 1-second polling if not installed.

### Sticker SVG Pipeline

Sticker artwork uses SVG as source and PNG as runtime texture for LÖVE.

```bash
make stickers
```

This converts `content/stickers/*.svg` into matching `*.png` files (same name) using the first available renderer:
- `rsvg-convert` (librsvg)
- `inkscape`
- `magick` (ImageMagick)

Optional output size:

```bash
STICKER_SIZE=768 make stickers
```

---

## Building

```bash
make build          # Build for current OS
make build-all      # Build for macOS, Windows, and Linux
make build-macos    # macOS .app bundle
make build-windows  # Windows .exe
make build-linux    # Linux AppImage wrapper
make love           # .love archive only
make clean          # Remove build outputs
```

Build artifacts go to `build/`. LÖVE binaries are cached in `build/.love-cache/` after first download.

---

## Project Structure

```
letdieride/
├── main.lua                 # Entry point, state machine, input routing
├── conf.lua                 # LÖVE configuration
├── version.lua              # Semantic version string
├── objects/                 # Game entities
│   ├── player.lua           # Player stats, dice pool/bench, progression
│   ├── die.lua              # Die object with rolling and abilities
│   ├── hand.lua             # Hand scoring, upgrades, and branches
│   ├── item.lua             # Item triggers and effects
│   ├── boost.lua            # One-shot boost behavior
│   ├── boss.lua             # Boss modifier application
│   └── shop.lua             # Shop generation and pricing
├── content/                 # Game data definitions
│   ├── hands.lua            # Hand types with base scores
│   ├── dice_types.lua       # Dice types with abilities
│   ├── stickers.lua         # Sticker definitions
│   ├── boosts.lua           # Boost definitions
│   ├── items.lua            # Relic definitions
│   └── bosses.lua           # 5 boss encounters
├── states/                  # Game screens
│   ├── splash.lua           # Title screen
│   ├── seed_input.lua       # Seed entry
│   ├── round.lua            # Core gameplay
│   ├── shop_state.lua       # Shop between rounds
│   ├── game_over.lua        # Game over screen
│   ├── pause.lua            # Pause overlay
│   ├── settings.lua         # Settings screen
│   ├── tutorial.lua         # Interactive tutorial
│   └── devmenu.lua          # Debug menu
├── functions/               # Shared systems
│   ├── scoring.lua          # Hand detection & score calculation
│   ├── round_scoring.lua    # Shared preview/final scoring pipeline
│   ├── score_context.lua    # Score source and multiplier context
│   ├── ui.lua               # UI toolkit (buttons, panels, dice rendering)
│   ├── rng.lua              # Seeded random number generator
│   ├── saveload.lua         # Save/load serialization
│   ├── updater.lua          # Auto-update checker
│   ├── settings.lua         # Settings persistence
│   ├── tween.lua            # Animation tweening engine
│   ├── particles.lua        # Particle effects
│   ├── transition.lua       # Screen transitions
│   ├── toast.lua            # Toast notifications
│   ├── fonts.lua            # Font cache
│   └── coin_anim.lua        # Coin sprite animation
├── content/sfx/             # Audio
├── content/icon/            # Icons and coin sprites
├── content/die/             # Die SVG assets
├── docs/                    # Documentation
│   ├── scoring.md           # Scoring algorithms
│   ├── dice.md              # Dice mechanics
│   ├── items-and-bosses.md  # Items and boss systems
│   ├── economy.md           # Shop, pricing, progression
│   └── technical.md         # RNG, save/load, architecture
└── .github/workflows/       # CI/CD release pipeline
```

---

## Documentation

Detailed documentation on game algorithms and systems lives in [`docs/`](docs/):

- [Scoring System](docs/scoring.md) — Hand detection algorithm, score formula, upgrade math
- [Dice Mechanics](docs/dice.md) — Dice types, weighted rolling, abilities
- [Items & Bosses](docs/items-and-bosses.md) — Item effects, boss modifiers
- [Economy & Progression](docs/economy.md) — Shop pricing, currency flow, target scaling
- [Technical Systems](docs/technical.md) — RNG, save/load, state machine, animation
- [Steam Release Checklist](docs/STEAM_RELEASE_CHECKLIST.md) — Release candidate checks and remaining store work

---

## Adding Screenshots

Place screenshots in `docs/screenshots/` and they'll appear in this README:

```
docs/screenshots/title.png      # Title screen
docs/screenshots/gameplay.png   # Mid-round gameplay
docs/screenshots/shop.png       # Shop screen
docs/screenshots/gameover.png   # Game over screen (optional)
```

To capture screenshots in LÖVE2D, add this to any state's draw function:

```lua
if love.keyboard.isDown("f12") then
    love.graphics.captureScreenshot("screenshot.png")
end
```

---

## License

[Business Source License 1.1](LICENSE) — Free for non-commercial use. Converts to MIT on 2030-02-22.

Made by [Isaac Lins](https://github.com/isaaclins).
