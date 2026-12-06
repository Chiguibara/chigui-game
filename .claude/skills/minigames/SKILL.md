---
name: minigames
description: Map of the seven minigames (files, tuning, tests, non-obvious rules) and the recipe for changing one or adding a new one. Read before touching anything under lib/minigame/.
---

# Minigames

A map, so you go straight to the right files; still read them before
changing code. Rules and limits are in `CLAUDE.md`; tuning values live at the
top of each `*_game.dart` and in `lib/game/rules.dart`.

## Where each game lives
Logic is pure Dart in `*_game.dart` (unit-tested); the screen drives it; art is
code-drawn. Copy keys in `lib/l10n/app_en.arb` share the prefix shown.

| Game | Logic / screen | Art | Test | l10n prefix | Medal |
|---|---|---|---|---|---|
| Fruit catch | `catch_game.dart` / `minigame_screen.dart` | `ui/sprites.dart` | `catch_game_test`, `minigame_screen_test` | `minigame…` | `fruitMuncher` |
| Memory | `memory_game.dart` / `memory_screen.dart` | in the screen | `memory_game_test` | `memory…` | `capybaraMemory` |
| Hide-and-seek | `hide_game.dart` / `hide_screen.dart` | in the screen | `hide_game_test` | `hide…` | `capybaraEye` |
| Bath time | `bath_game.dart` / `bath_screen.dart` | `ui/bath_art.dart` (`GrimePainter`, tub, tool icons) | `bath_game_test` | `bath…` | `cleanestInPond` |
| Maths class | `math_game.dart` / `math_screen.dart` | in the screen | `math_game_test` | `math…` | `mathWhiz` |
| Conga | `conga_game.dart` / `conga_screen.dart` | `ui/conga_art.dart` | `conga_game_test` | `conga…` | `endlessConga` |
| Capiescapada | `escape_game.dart` / `escape_screen.dart` | `ui/escape_field.dart` (one painter), `ui/escape_art.dart` | `escape_game_test`, `escape_screen_test` | `escape…` | `backHome`, `goldenAim` |

Shared: `game_parts.dart` (`MinigameScaffold`, `GameIntro`, `GameButton`,
`RoundResult`, `payRound`), `games_screen.dart` (menu, locked tiles,
`showGamesUnlocked`), `test/more_games_test.dart` (unlocking), sounds in
`lib/sound/sound_effects.dart` (`Sfx`, see the `sound-effects` skill).

## Rules that are easy to miss
- Every round ends through `payRound(controller, coins, achievement: …)`: it
  applies the shared daily limit (`maxMinigameCoinsPerDay` in `rules.dart`),
  raises fun even with no coins left, and announces a medal once. Coin
  formulas (`coinsForFruits`, `coinsForSpots`, `coinsForConga`…) live in
  `rules.dart` and are tested in `rules_test.dart`.
- Mistakes never cost coins (stones, wrong tools, bumps only use hearts or
  earn nothing). A flawless round gives the game's medal.
- The first medal of the first five games (`minigameAchievements`, not
  `collector`) unlocks the conga and the Capiescapada
  (`PetState.extraGamesUnlocked`). Debug builds: `make web`, then
  `?unlock=conga`.
- Bath: spots are fractions of Chigüi's square canvas. Each spot goes
  gravel → tar → lathered → foam → clean (brush, soap, brush, ladle).
  Touching spots in the same state are one mess and step together
  (`BathGame._mess`), because `GrimePainter` draws all tar as one blob. The
  dusty coat is only a grey tint plus smudges, with no specks.
- Conga: a grid of about 216 nearly square cells filling the screen. The
  line slides smoothly between cells every frame, and edges wrap.
- Capiescapada: starting at a reached stage costs `escapeContinueCost` (5), or nothing if the last run was left on purpose (`PetState.escapeLeftRun`, set in `_payOnExit`, used up by any start). It is allowed with the piggy bank full.
- Capiescapada: field in game units (`escapeWidth` × `escapeHeight`). Bosses
  are semi-procedural; predators leave full and happy, never defeated.
- Screens honour reduced motion (`MediaQuery.disableAnimationsOf`): loops
  stop and moves take zero time. Touch targets are ≥48 dp, with no hover or
  keys.

## Adding a game
Agree on the design and draw the art first (see `CLAUDE.md`). Then:
1. Write `x_game.dart` (pure logic and tuning constants) and
   `x_game_test.dart`.
2. Write `x_screen.dart` on `MinigameScaffold`, `GameIntro` and
   `RoundResult`, ending with `payRound`.
3. Add a coin formula in `rules.dart` (small; paying at most 5 a round is the
   norm), plus a test.
4. Add a tile in `games_screen.dart`, with an icon in the game's art file.
5. Add copy in all five ARBs (`localization-copy` skill). If it has a medal,
   add it to `Achievement`, the album, and its copy.
6. Add sounds if needed (`sound-effects` skill).
7. Run `make format analyze test` and do a visual check (`mvp-qa` skill).
   Record the decision in `CLAUDE.md`.
