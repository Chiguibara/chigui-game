import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../game/achievements.dart';
import '../game/pet_controller.dart';
import '../game/rules.dart'
    show coinsForEscape, escapeHearts, escapeLegendHearts;
import '../l10n/app_localizations.dart';
import '../sound/sound_effects.dart';
import '../ui/conga_art.dart';
import '../ui/escape_art.dart';
import '../ui/escape_field.dart';
import '../ui/game_frame.dart';
import '../ui/palette.dart';
import '../ui/pet_name.dart';
import '../ui/sprites.dart';
import 'escape_game.dart';
import 'game_parts.dart';

enum _Phase { intro, playing, done }

/// How long the ending (the game-over face, or the home-at-last picture)
/// shows before the results.
const _overShown = 2.2;
const _homeShown = 4.0;

/// Birds spit often; their squawk plays at most this often.
const _squawkEvery = 0.7;

extension EscapeTexts on AppLocalizations {
  String escapeStageName(int stage) => switch (Stage.values[stage]) {
    Stage.zoo => escapeStageZoo,
    Stage.forest => escapeStageForest,
    Stage.pond => escapeStagePond,
    Stage.pondMiddle => escapeStagePondMiddle,
  };

  String escapeBossName(Beast beast) => switch (beast) {
    Beast.lion => escapeBossLion,
    Beast.hyena => escapeBossHyena,
    Beast.croc => escapeBossCroc,
    _ => escapeBossGull,
  };
}

/// "The Great Capyscape": a top-down shoot-'em-up in which Chigüi throws
/// fruit at the predators between the zoo and the pond. Nobody gets hurt: a
/// full animal leaves happy.
class EscapeScreen extends StatefulWidget {
  const EscapeScreen({super.key, required this.controller, this.game});

  final PetController controller;

  /// For tests: a game to play instead of a new one.
  final EscapeGame? game;

  @override
  State<EscapeScreen> createState() => _EscapeScreenState();
}

class _EscapeScreenState extends State<EscapeScreen>
    with SingleTickerProviderStateMixin {
  // Created up front, like the other games' tickers.
  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  final _clock = EscapeClock();
  EscapeGame? _game;

  /// The test's game, until the first run takes it.
  late EscapeGame? _spare = widget.game;
  _Phase _phase = _Phase.intro;
  Duration _last = Duration.zero;

  /// Seconds the screen has been animating, for blinks and flapping.
  double _time = 0;
  double? _endedAt;
  double _squawkAt = -10;
  bool _paused = false;
  bool _paid = false;
  bool _newBest = false;
  bool _legend = false;
  RoundPay _pay = noPay;

  /// The direction pad and the fire button being touched.
  int _padX = 0;
  int _padY = 0;
  int? _padPointer;
  int? _firePointer;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _lifecycle = AppLifecycleListener(
      onInactive: _pause,
      onHide: _pause,
      onPause: _pause,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  /// Starts a run at [stage]; a later stage is paid for first.
  void _begin(int stage) {
    if (!widget.controller.payEscapeStart(stage)) return;
    sfx.play(Sfx.start);
    _padX = _padY = 0;
    setState(() {
      _game =
          _spare ??
          EscapeGame(
            startStage: stage,
            legend: _legend,
            lap: widget.controller.state.escapeLaps,
          );
      _spare = null;
      _phase = _Phase.playing;
      _paused = false;
      _paid = false;
      _endedAt = null;
    });
    _last = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
  }

  /// Back to choosing where to start (a run that ends starts over).
  void _again() {
    setState(() {
      _game = null;
      _phase = _Phase.intro;
    });
  }

  void _pause() {
    final game = _game;
    if (_phase == _Phase.playing &&
        game != null &&
        !game.finished &&
        !_paused &&
        mounted) {
      _padX = _padY = 0;
      _padPointer = _firePointer = null;
      _ticker.stop();
      setState(() => _paused = true);
    }
  }

  void _resume() {
    _last = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
    setState(() => _paused = false);
  }

  void _tick(Duration elapsed) {
    final game = _game;
    if (game == null) return;
    final dt = math.min(0.05, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    // The screen's clock stands still while paused, like the game's.
    if (_paused) return;
    _time += dt;
    if (ModalRoute.of(context)?.isCurrent == false) _pause();

    if (!game.finished) {
      final (keyX, keyY, keyFire) = _keys();
      game.setMove(_padX != 0 ? _padX : keyX, _padY != 0 ? _padY : keyY);
      game.firing = _firePointer != null || keyFire;
    }
    for (final event in game.update(dt)) {
      _sound(event, game);
    }
    if (game.finished) _finish(game);
    final ended = _endedAt;
    if (ended != null &&
        _time - ended >= (game.won ? _homeShown : _overShown)) {
      _ticker.stop();
      setState(() => _phase = _Phase.done);
      return;
    }
    _clock.tick(_time);
  }

  void _sound(EscapeEvent event, EscapeGame game) {
    switch (event) {
      case EscapeEvent.thrown:
        sfx.play(Sfx.toss);
      case EscapeEvent.ouch:
        sfx.play(Sfx.ouch);
      case EscapeEvent.full:
        sfx.play(Sfx.burp);
      case EscapeEvent.bossCall:
        switch (game.boss?.beast) {
          case Beast.lion:
            sfx.play(Sfx.roar);
          case Beast.hyena:
            sfx.play(Sfx.cackle);
          case Beast.croc:
            sfx.play(Sfx.snap);
          default:
            sfx.play(Sfx.squawk);
        }
      case EscapeEvent.spit:
        if (_time - _squawkAt >= _squawkEvery) {
          _squawkAt = _time;
          sfx.play(Sfx.squawk);
        }
      case EscapeEvent.bossFull:
        sfx.play(Sfx.reward);
      case EscapeEvent.stageClear:
        sfx.play(Sfx.sparkle);
        // Kept at once, in case the run is cut short.
        widget.controller.reachedEscapeStage(game.furthest);
      case EscapeEvent.home:
        sfx.play(Sfx.splash);
      case EscapeEvent.gameOver:
        sfx.play(Sfx.uhOh);
    }
  }

  /// The arrow keys and space (on computers; never needed).
  (int, int, bool) _keys() {
    final keyboard = HardwareKeyboard.instance;
    int axis(LogicalKeyboardKey minus, LogicalKeyboardKey plus) =>
        (keyboard.isLogicalKeyPressed(plus) ? 1 : 0) -
        (keyboard.isLogicalKeyPressed(minus) ? 1 : 0);
    return (
      axis(LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight),
      axis(LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown),
      keyboard.isLogicalKeyPressed(LogicalKeyboardKey.space),
    );
  }

  /// Pays the run (once): coins by score, the best score, the furthest
  /// stage, and the medals.
  void _finish(EscapeGame game) {
    if (_paid) return;
    _paid = true;
    final pet = widget.controller;
    _endedAt ??= _time;
    _newBest = game.score > pet.state.escapeBest;
    final earned = [
      for (final a in [
        if (game.won) Achievement.backHome,
        if (game.goldenAim) Achievement.goldenAim,
      ])
        if (!pet.state.achievements.contains(a)) a,
    ];
    _pay = payRound(
      pet,
      coinsForEscape(game.score),
      achievement: earned.firstOrNull,
      alsoEarned: earned.skip(1).toSet(),
      escapeScore: game.score,
      escapeStage: game.furthest,
      escapedHome: game.won,
    );
  }

  /// Any way out of a run (the pause's Leave, the system back button) still
  /// pays what was earned, once; leaving a run that had not ended makes the
  /// next later start free.
  void _payOnExit() {
    final game = _game;
    if (game != null && _phase == _Phase.playing && !game.finished) {
      widget.controller.leftEscapeRun();
    }
    // Only a run that really started counts as a game played.
    if (game != null &&
        _phase == _Phase.playing &&
        game.time > escapeStageIntro) {
      _finish(game);
    }
  }

  void _leave() {
    _payOnExit();
    Navigator.of(context).pop();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final keys = {
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.space,
    };
    return keys.contains(event.logicalKey)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = l10n.petName(widget.controller.state);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _payOnExit();
      },
      child: MinigameScaffold(
        child: switch (_phase) {
          _Phase.intro => _intro(l10n, name),
          _Phase.playing => _playArea(l10n),
          _Phase.done => _results(l10n, name),
        },
      ),
    );
  }

  // Intro: difficulty and where to start.

  Widget _intro(AppLocalizations l10n, String name) {
    final textTheme = Theme.of(context).textTheme;
    final state = widget.controller.state;
    return GameIntro(
      title: l10n.escapeTitle,
      hint: onComputerWeb
          ? '${l10n.escapeHint(name)}\n${l10n.arrowKeysHint}'
          : l10n.escapeHint(name),
      start: [
        if (state.escapeBest > 0)
          Text(l10n.escapeBest(state.escapeBest), style: textTheme.titleMedium),
        if (state.escapeLaps > 0)
          Text(
            l10n.escapeLap(state.escapeLaps + 1),
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        const SizedBox(height: 12),
        _difficulty(
          key: const ValueKey('escape-difficulty-normal'),
          title: l10n.escapeDifficultyNormal,
          hint: l10n.escapeDifficultyNormalHint,
          selected: !_legend,
          onTap: () => setState(() => _legend = false),
        ),
        const SizedBox(height: 8),
        _difficulty(
          key: const ValueKey('escape-difficulty-legend'),
          title: l10n.escapeDifficultyLegend,
          hint: l10n.escapeDifficultyLegendHint,
          selected: _legend,
          onTap: () => setState(() => _legend = true),
        ),
        const SizedBox(height: 24),
        if (state.escapeFurthest > 0) ...[
          Text(
            l10n.escapeChooseStart,
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
        ],
        for (var stage = 0; stage <= state.escapeFurthest; stage++)
          ..._startButton(l10n, stage),
      ],
    );
  }

  Widget _difficulty({
    required Key key,
    required String title,
    required String hint,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final color = selected ? Palette.mint : Palette.ink;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        key: key,
        color: selected ? Palette.ink : Palette.cloud.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: 56,
              minWidth: 280,
              maxWidth: 300,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _startButton(AppLocalizations l10n, int stage) {
    final pet = widget.controller;
    final cost = pet.escapeStartCost(stage) ?? 0;
    // Allowed with the piggy bank full too: the run just earns no coins.
    final short = pet.state.coins < cost;
    final textTheme = Theme.of(context).textTheme;
    return [
      if (stage > 0) const SizedBox(height: 8),
      GameButton(
        key: ValueKey('escape-start-$stage'),
        icon: Icons.play_arrow,
        label: stage == 0
            ? (pet.state.escapeFurthest > 0
                  ? l10n.escapeStageZoo
                  : l10n.startButton)
            : l10n.escapeStartAt(l10n.escapeStageName(stage), cost),
        onPressed: short ? null : () => _begin(stage),
      ),
      if (short)
        Text(
          l10n.escapeNotEnoughCoins,
          textAlign: TextAlign.center,
          style: textTheme.bodySmall,
        ),
    ];
  }

  // Results.

  Widget _results(AppLocalizations l10n, String name) {
    final game = _game!;
    final textTheme = Theme.of(context).textTheme;
    return RoundResult(
      controller: widget.controller,
      name: name,
      above: [
        if (_newBest) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: Palette.sparkle,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Palette.coinRim, width: 3),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                l10n.escapeNewBest(game.score),
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  color: Palette.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          game.won ? l10n.escapeHome : l10n.escapeGameOver,
          textAlign: TextAlign.center,
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
      ],
      // The generated arguments are in the ARB's placeholder order.
      summary: l10n.escapeSummary(
        game.score,
        l10n.escapeStageName(game.furthest),
      ),
      pay: _pay,
      againLabel: l10n.congaAgain,
      leaveLabel: l10n.congaLeave,
      onPlayAgain: _again,
    );
  }

  // Playing.

  Widget _playArea(AppLocalizations l10n) {
    final game = _game!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = isWide(constraints);
        // Short screens get smaller controls, and so a taller field.
        final short = constraints.maxHeight < 700;
        const hudHeight = 80.0;
        final fireSize = wide ? 120.0 : (short ? 92.0 : 104.0);
        final padSize = wide
            ? math.min(170.0, constraints.maxHeight - hudHeight - 60)
            : math.min(
                short ? 120.0 : 140.0,
                // Both controls must fit side by side.
                constraints.maxWidth - fireSize - 60,
              );
        // The field is a portrait column; it takes what is left once the
        // controls have their room: below it on phones, beside it on wide
        // screens, where the HUD goes above the d-pad in the left column.
        final maxHeight = wide
            ? constraints.maxHeight - 16
            : constraints.maxHeight - hudHeight - padSize - 28 - 16;
        final fieldHeight = math.min(
          maxHeight,
          (constraints.maxWidth - 8) * escapeHeight / escapeWidth,
        );
        final fieldWidth = fieldHeight * escapeWidth / escapeHeight;
        final field = RepaintBoundary(
          child: SizedBox(
            width: fieldWidth,
            height: fieldHeight,
            child: _field(l10n, game),
          ),
        );
        final pad = RepaintBoundary(child: _pad(padSize));
        final fire = RepaintBoundary(child: _fire(fireSize));
        return Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: wide
              ? Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            SizedBox(
                              height: hudHeight,
                              width: math.min(
                                300,
                                (constraints.maxWidth - fieldWidth) / 2 - 24,
                              ),
                              child: _hud(l10n, game),
                            ),
                            pad,
                          ],
                        ),
                      ),
                    ),
                    field,
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 24, 24),
                          child: fire,
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    SizedBox(height: hudHeight, child: _hud(l10n, game)),
                    Expanded(child: Center(child: field)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [pad, fire],
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _hud(AppLocalizations l10n, EscapeGame game) {
    final textTheme = Theme.of(context).textTheme;
    final style = textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    final hearts = game.legend ? escapeLegendHearts : escapeHearts;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: _clock,
        builder: (context, _) {
          // What the run would pay, within what the day still allows.
          final coins = math.min(
            coinsForEscape(game.score),
            math.max(0, widget.controller.minigameCoinsLeft),
          );
          return Column(
            children: [
              Row(
                children: [
                  Semantics(
                    container: true,
                    button: true,
                    label: l10n.pauseButton,
                    child: GestureDetector(
                      key: const ValueKey('escape-pause'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _pause,
                      child: const SizedBox.square(
                        dimension: 48,
                        child: Center(
                          child: ExcludeSemantics(child: PauseButton()),
                        ),
                      ),
                    ),
                  ),
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        for (var i = 0; i < hearts; i++)
                          Heart(size: 22, full: i < game.hearts),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            Text('${game.score}', style: style),
                            const SizedBox(width: 14),
                            const Coin(size: 22),
                            const SizedBox(width: 4),
                            Text('$coins', style: style),
                            const SizedBox(width: 4),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          size: const Size.fromHeight(26),
                          painter: TripPainter(game.stage),
                        ),
                      ),
                    ),
                    if (game.lap >= 1) ...[
                      const SizedBox(width: 8),
                      Text(l10n.escapeLap(game.lap + 1), style: style),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _field(AppLocalizations l10n, EscapeGame game) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final textTheme = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          children: [
            ExcludeSemantics(
              child: Stack(
                children: [
                  // One painter for the whole run: it repaints with the
                  // clock, and is not rebuilt.
                  Positioned.fill(
                    child: CustomPaint(
                      painter: EscapeFieldPainter(
                        game: game,
                        clock: _clock,
                        reduced: reduced,
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: _clock,
                    builder: (context, _) => Stack(
                      children: _overlays(l10n, game, box.biggest, textTheme),
                    ),
                  ),
                ],
              ),
            ),
            if (_paused) _pauseCover(l10n, textTheme),
          ],
        ),
      ),
    );
  }

  List<Widget> _overlays(
    AppLocalizations l10n,
    EscapeGame game,
    Size size,
    TextTheme textTheme,
  ) {
    final u = size.width / escapeWidth;
    final boss = game.boss;
    return [
      if (boss != null && boss.enter > 0.4 && !boss.defeated)
        Positioned(
          left: 16,
          right: 16,
          top: 6,
          child: BossBar(
            name: l10n.escapeBossName(boss.beast),
            fraction: boss.hp / boss.maxHp,
          ),
        ),
      if (game.phase == EscapePhase.intro)
        _bubble(
          l10n.escapeStageName(game.stage),
          textTheme,
          top: 0.3 * size.height,
        ),
      if (game.hurt > 0.2 && !game.finished)
        Positioned(
          left: (game.px * u - u * 1.4).clamp(0.0, size.width - u * 2.8),
          top: (game.py * u - u * 3.2).clamp(0.0, size.height),
          child: OuchBurst(text: l10n.escapeOuch, size: u * 2),
        ),
      if (game.won)
        _bubble(l10n.escapeHome, textTheme, top: 0.45 * size.height),
      if (game.over)
        _bubble(l10n.escapeGameOver, textTheme, top: 0.3 * size.height),
    ];
  }

  Widget _bubble(String text, TextTheme textTheme, {required double top}) =>
      Positioned(
        left: 12,
        right: 12,
        top: top,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Palette.cloud,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Palette.furOutline, width: 3),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  color: Palette.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _pauseCover(AppLocalizations l10n, TextTheme textTheme) =>
      Positioned.fill(
        child: ColoredBox(
          color: Palette.ink.withValues(alpha: 0.7),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                l10n.pauseTitle,
                style: textTheme.headlineMedium?.copyWith(
                  color: Palette.mint,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('escape-resume'),
                onPressed: _resume,
                icon: const Icon(Icons.play_arrow),
                label: Text(l10n.pauseResume),
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.mint,
                  foregroundColor: Palette.ink,
                  minimumSize: const Size(160, 52),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const ValueKey('escape-leave'),
                onPressed: _leave,
                style: TextButton.styleFrom(
                  foregroundColor: Palette.mint,
                  minimumSize: const Size(120, 48),
                ),
                child: Text(l10n.congaLeave),
              ),
            ],
          ),
        ),
      );

  // Controls.

  /// A d-pad with eight directions: touching between two arms goes
  /// diagonally, and holding keeps going (sliding the finger changes it).
  Widget _pad(double size) {
    const margin = 14.0;
    void aim(Offset at) {
      final c = size / 2 + margin;
      final x = (at.dx - c) / (size / 2);
      final y = (at.dy - c) / (size / 2);
      const dead = 0.3;
      final dx = x > dead ? 1 : (x < -dead ? -1 : 0);
      final dy = y > dead ? 1 : (y < -dead ? -1 : 0);
      if (dx != _padX || dy != _padY) {
        setState(() {
          _padX = dx;
          _padY = dy;
        });
      }
    }

    void release(PointerEvent e) {
      if (e.pointer != _padPointer) return;
      _padPointer = null;
      setState(() => _padX = _padY = 0);
    }

    return Listener(
      key: const ValueKey('escape-pad'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _padPointer = e.pointer;
        aim(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer == _padPointer) aim(e.localPosition);
      },
      onPointerUp: release,
      onPointerCancel: release,
      child: Padding(
        padding: const EdgeInsets.all(margin),
        child: ExcludeSemantics(
          child: DPad(size: size, dx: _padX, dy: _padY),
        ),
      ),
    );
  }

  /// The big red button: Chigüi throws while it is held.
  Widget _fire(double size) {
    void release(PointerEvent e) {
      if (e.pointer != _firePointer) return;
      setState(() => _firePointer = null);
    }

    return Listener(
      key: const ValueKey('escape-fire'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => setState(() => _firePointer = e.pointer),
      onPointerUp: release,
      onPointerCancel: release,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: ExcludeSemantics(
          child: FireButton(size: size, pressed: _firePointer != null),
        ),
      ),
    );
  }
}
