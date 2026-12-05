import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../game/achievements.dart';
import '../game/pet_controller.dart';
import '../game/rules.dart' show coinsForConga, congaHearts, endlessCongaLength;
import '../l10n/app_localizations.dart';
import '../sound/sound_effects.dart';
import '../ui/conga_art.dart';
import '../ui/game_frame.dart';
import '../ui/palette.dart';
import '../ui/pet_name.dart';
import '../ui/sprites.dart';
import 'conga_game.dart';
import 'game_parts.dart';

enum _Phase { intro, playing, done }

/// Fur tones for the followers, in turn.
const _followerCoats = [Coat.light, Coat.golden, Coat.dark];

/// How long the ending (the cross face, or the confetti) shows before the
/// results.
const _endingShown = 2.4;
const _bumpShown = 1.0;

/// "Conga": a snake-like round in which Chigüi leads a line of capybaras.
class CongaScreen extends StatefulWidget {
  const CongaScreen({super.key, required this.controller, this.game});

  final PetController controller;

  /// For tests: a game to play instead of a random one.
  final CongaGame? game;

  @override
  State<CongaScreen> createState() => _CongaScreenState();
}

class _CongaScreenState extends State<CongaScreen>
    with SingleTickerProviderStateMixin {
  // Created up front, like the other games' tickers.
  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  CongaGame? _game;

  /// The test's game, until the first round takes it.
  late CongaGame? _spare = widget.game;
  _Phase _phase = _Phase.intro;
  Duration _last = Duration.zero;

  /// Seconds the screen has been animating, for blinks and bumps.
  double _time = 0;
  double _eatUntil = 0;
  double _bumpAt = -10;
  double? _endedAt;
  bool _paused = false;
  bool _paid = false;
  bool _newRecord = false;
  RoundPay _pay = noPay;

  /// -1 or 1 while a turn button is held down.
  int _pressed = 0;
  TopFace _face = TopFace.normal;
  Cell? _head;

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
    super.dispose();
  }

  void _begin() {
    sfx.play(Sfx.start);
    setState(() {
      _phase = _Phase.playing;
      _paused = false;
    });
    _startTicker();
  }

  void _startTicker() {
    _last = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
  }

  void _again() {
    sfx.play(Sfx.start);
    setState(() {
      _game = null;
      _phase = _Phase.playing;
      _paused = false;
      _paid = false;
      _endedAt = null;
      _bumpAt = -10;
    });
    _startTicker();
  }

  /// Makes the game for this layout; a board not started yet follows the
  /// screen turning.
  CongaGame _gameFor(int cols, int rows) {
    var game = _game;
    if (game == null || (!game.started && game.cols != cols)) {
      game = _game = _spare ?? CongaGame(cols: cols, rows: rows);
      _spare = null;
    }
    return game;
  }

  void _pause() {
    final game = _game;
    if (_phase == _Phase.playing &&
        game != null &&
        game.started &&
        !game.over &&
        !_paused &&
        mounted) {
      _ticker.stop();
      setState(() => _paused = true);
    }
  }

  /// Any tap or turn starts the round, or goes on after a pause.
  void _wake() {
    final game = _game;
    if (game == null || game.over) return;
    if (_paused) {
      _startTicker();
      setState(() => _paused = false);
    }
    if (!game.started) setState(game.start);
  }

  void _turn(int side) {
    final game = _game;
    if (game == null || _phase != _Phase.playing) return;
    _wake();
    game.turn(side);
  }

  void _tick(Duration elapsed) {
    final game = _game;
    if (game == null) return;
    final dt = math.min(0.1, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    // The screen's clock stands still while paused, like the game's.
    if (_paused) return;
    _time += dt;
    if (ModalRoute.of(context)?.isCurrent == false) _pause();

    var events = const <CongaEvent>[];
    events = game.update(dt);
    for (final event in events) {
      switch (event) {
        case CongaEvent.ate:
          sfx.play(Sfx.chomp);
          _eatUntil = _time + 0.25;
        case CongaEvent.bump:
          sfx.play(Sfx.boing);
          _bumpAt = _time;
        case CongaEvent.fedUp || CongaEvent.full:
          _finish(game);
      }
    }

    final ended = _endedAt;
    if (ended != null && _time - ended >= _endingShown) {
      _ticker.stop();
      setState(() => _phase = _Phase.done);
      return;
    }
    final face = _headFace(game);
    final head = game.line.first;
    final bumping = _time - _bumpAt < _bumpShown;
    if (events.isNotEmpty || bumping || face != _face || head != _head) {
      setState(() {
        _face = face;
        _head = head;
      });
    }
  }

  TopFace _headFace(CongaGame game) {
    if (game.over && !game.full) return TopFace.cross;
    if (_time - _bumpAt < _bumpShown) return TopFace.dizzy;
    if (_time < _eatUntil) return TopFace.eating;
    return _time % 3.2 < 0.18 ? TopFace.blink : TopFace.normal;
  }

  /// Pays the round (once): the round counts fruit eaten, never the bumps.
  void _finish(CongaGame game, {bool quiet = false}) {
    if (_paid) return;
    _paid = true;
    _endedAt ??= _time;
    _newRecord =
        game.longest > 1 && game.longest > widget.controller.state.congaRecord;
    _pay = payRound(
      widget.controller,
      coinsForConga(game.fruitEaten),
      achievement: game.longest >= endlessCongaLength
          ? Achievement.endlessConga
          : null,
      congaLength: game.longest,
    );
    if (!quiet) sfx.play(game.fruitEaten > 0 ? Sfx.reward : Sfx.pop);
  }

  /// Any way out of a started round (the pause's Leave, the system back
  /// button) still pays what was earned, once.
  void _payOnExit() {
    final game = _game;
    if (game != null && game.started) _finish(game, quiet: true);
  }

  void _leave() {
    _payOnExit();
    Navigator.of(context).pop();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _turn(-1);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _turn(1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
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
          _Phase.intro => GameIntro(
            title: l10n.congaTitle(name),
            hint: onComputerWeb
                ? '${l10n.congaHint(name)}\n${l10n.arrowKeysHint}'
                : l10n.congaHint(name),
            start: [
              GameButton(
                icon: Icons.play_arrow,
                label: l10n.startButton,
                onPressed: _begin,
              ),
            ],
          ),
          _Phase.playing => _playArea(l10n),
          _Phase.done => _results(l10n, name),
        },
      ),
    );
  }

  String? _phrase(AppLocalizations l10n, CongaGame game) {
    if (game.full) return l10n.congaPhraseFull;
    return switch (game.longest) {
      >= 150 => l10n.congaPhrase150,
      >= 100 => l10n.congaPhrase100,
      >= 75 => l10n.congaPhrase75,
      >= 60 => l10n.congaPhrase60,
      >= 50 => l10n.congaPhrase50,
      >= 40 => l10n.congaPhrase40,
      >= 30 => l10n.congaPhrase30,
      >= 20 => l10n.congaPhrase20,
      >= 15 => l10n.congaPhrase15,
      >= 10 => l10n.congaPhrase10,
      >= 5 => l10n.congaPhrase5,
      _ => null,
    };
  }

  Widget _results(AppLocalizations l10n, String name) {
    final game = _game!;
    final textTheme = Theme.of(context).textTheme;
    final phrase = _phrase(l10n, game);
    return RoundResult(
      controller: widget.controller,
      name: name,
      above: [
        if (_newRecord) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              color: Palette.sparkle,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Palette.coinRim, width: 3),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                l10n.congaNewRecord(game.longest),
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
        if (phrase != null) ...[
          Text(
            phrase,
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
        ],
      ],
      // The generated arguments are in the ARB's placeholder order.
      summary: l10n.congaSummary(game.fruitEaten, game.longest),
      pay: _pay,
      againLabel: l10n.congaAgain,
      leaveLabel: l10n.congaLeave,
      onPlayAgain: _again,
    );
  }

  Widget _playArea(AppLocalizations l10n) {
    final textTheme = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = isWide(constraints);
        final game = _gameFor(
          wide ? congaLongSide : congaShortSide,
          wide ? congaShortSide : congaLongSide,
        );
        const hudHeight = 56.0;
        final padWidth = wide ? 184.0 : 190.0;
        final padHeight = padWidth * 0.45;
        // The board takes what is left once the pad has its room: below it
        // on phones, beside it on wide screens.
        final cell = wide
            ? math.min(
                // The pad only takes room on the left.
                (constraints.maxWidth - (padWidth + 40) - 20) / game.cols,
                (constraints.maxHeight - hudHeight - 16) / game.rows,
              )
            : math.min(
                (constraints.maxWidth - 16) / game.cols,
                (constraints.maxHeight - hudHeight - padHeight - 40) /
                    game.rows,
              );
        final boardWidth = cell * game.cols;
        final board = SizedBox(
          width: boardWidth,
          height: cell * game.rows,
          child: _board(game, cell, l10n, textTheme),
        );
        final hud = SizedBox(
          width: boardWidth,
          height: hudHeight,
          child: _hud(game, l10n, textTheme),
        );
        final pad = _pad(padWidth);
        return Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: wide
              ? Stack(
                  children: [
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: math.max(
                        (constraints.maxWidth - boardWidth) / 2,
                        padWidth + 40,
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [hud, board],
                        ),
                      ),
                    ),
                    Positioned(left: 20, bottom: 24, child: pad),
                  ],
                )
              : Column(
                  children: [
                    hud,
                    Expanded(child: Center(child: board)),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 0, 24),
                        child: pad,
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _hud(CongaGame game, AppLocalizations l10n, TextTheme textTheme) {
    final style = textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    final record = math.max(widget.controller.state.congaRecord, game.longest);
    // What the round would pay, within what the day still allows.
    final coins = math.min(
      coinsForConga(game.fruitEaten),
      math.max(0, widget.controller.minigameCoinsLeft),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Semantics(
          container: true,
          button: true,
          label: l10n.pauseButton,
          child: GestureDetector(
            key: const ValueKey('conga-pause'),
            behavior: HitTestBehavior.opaque,
            onTap: _pause,
            child: const SizedBox.square(
              dimension: 48,
              child: Center(child: ExcludeSemantics(child: PauseButton())),
            ),
          ),
        ),
        Row(
          children: [
            const ExcludeSemantics(
              child: TopCapybara(size: 34, angle: -math.pi / 2),
            ),
            const SizedBox(width: 2),
            Text('${game.length}', style: style),
          ],
        ),
        Row(
          children: [
            const Icon(Icons.emoji_events, color: Palette.coinRim, size: 22),
            const SizedBox(width: 2),
            Text('$record', style: style),
          ],
        ),
        Row(
          children: [
            for (var i = 0; i < congaHearts; i++)
              Heart(size: 22, full: i < game.hearts),
          ],
        ),
        Row(
          children: [
            const Coin(size: 22),
            const SizedBox(width: 4),
            Text('$coins', style: style),
          ],
        ),
      ],
    );
  }

  /// Half a d-pad: touching the left or right half turns Chigüi.
  Widget _pad(double width) {
    final height = width * 0.45;
    Widget half(int side) => Listener(
      key: ValueKey('turn-${side < 0 ? 'left' : 'right'}'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        setState(() => _pressed = side);
        _turn(side);
      },
      onPointerUp: (_) => setState(() => _pressed = 0),
      onPointerCancel: (_) => setState(() => _pressed = 0),
      child: SizedBox(width: width / 2, height: height),
    );
    return Stack(
      children: [
        ExcludeSemantics(
          child: TurnPad(width: width, pressed: _pressed),
        ),
        Row(children: [half(-1), half(1)]),
      ],
    );
  }

  Widget _board(
    CongaGame game,
    double cell,
    AppLocalizations l10n,
    TextTheme textTheme,
  ) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final bump = ((_time - _bumpAt) / _bumpShown).clamp(0.0, 1.0);
    final bumping = bump < 1;
    final far =
        (math.max(game.cols, game.rows) + 2) * Curves.easeIn.transform(bump);
    final headCap = cell * 1.3;
    final followerCap = cell * 1.08;

    double angleOf(int i) {
      if (i == 0) return game.heading.angle;
      var dx = game.line[i - 1].$1 - game.line[i].$1;
      var dy = game.line[i - 1].$2 - game.line[i].$2;
      if (dx.abs() > 1) dx = -dx.sign;
      if (dy.abs() > 1) dy = -dy.sign;
      return math.atan2(dy.toDouble(), dx.toDouble());
    }

    Widget at(double x, double y, double cap, double angle, Widget child) =>
        Positioned(
          left: x * cell + (cell - cap) / 2,
          top: y * cell + (cell - cap) / 2,
          child: Transform.rotate(angle: angle, child: child),
        );

    final ending = _endedAt != null;
    final message = game.full
        ? _phrase(l10n, game)
        : (game.over ? l10n.congaFedUp : null);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _wake,
      child: ExcludeSemantics(
        child: ClipRect(
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: LawnPainter(game.cols, game.rows)),
              ),
              Positioned(
                left: game.fruit.$1 * cell + cell * 0.05,
                top: game.fruit.$2 * cell + cell * 0.05,
                child: FruitSprite(kind: game.fruitKind, size: cell * 0.9),
              ),
              for (final (x, y) in game.stones)
                Positioned(
                  left: x * cell,
                  top: y * cell,
                  child: Stone(size: cell),
                ),
              if (bumping && game.rolling != null)
                at(
                  game.rolling!.$1 +
                      game.rollingTowards!.dx * (reduced ? 0 : far),
                  game.rolling!.$2 +
                      game.rollingTowards!.dy * (reduced ? 0 : far),
                  cell,
                  game.rollingTowards!.angle,
                  Stone(size: cell, rolling: true),
                ),
              if (bumping)
                for (final runaway in game.runaways)
                  at(
                    runaway.cell.$1 + runaway.dx * (reduced ? 0 : far),
                    runaway.cell.$2 + runaway.dy * (reduced ? 0 : far),
                    followerCap,
                    math.atan2(runaway.dy.toDouble(), runaway.dx.toDouble()),
                    TopCapybara(
                      size: followerCap,
                      coat: _followerCoats[(runaway.index - 1) % 3],
                      leader: false,
                      step: (_time * 8).floor() % 2,
                      face: TopFace.scared,
                    ),
                  ),
              // Back to front, so Chigüi is on top.
              for (var i = game.length - 1; i >= 0; i--)
                at(
                  game.line[i].$1.toDouble(),
                  game.line[i].$2.toDouble(),
                  i == 0 ? headCap : followerCap,
                  angleOf(i),
                  TopCapybara(
                    size: i == 0 ? headCap : followerCap,
                    coat: i == 0 ? Coat.chigui : _followerCoats[(i - 1) % 3],
                    leader: i == 0,
                    step: (i + game.steps) % 2,
                    face: i == 0 ? _face : TopFace.normal,
                  ),
                ),
              if (game.full && ending)
                Positioned.fill(
                  child: CustomPaint(painter: ConfettiPainter()),
                ),
              if (message != null && ending) _bubble(message, textTheme),
              if (!game.started) _banner(l10n, textTheme),
              if (_paused) _pauseCover(l10n, textTheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bubble(String text, TextTheme textTheme) => Positioned(
    left: 12,
    right: 12,
    top: 12,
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
            style: textTheme.titleMedium?.copyWith(
              color: Palette.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );

  /// Before the first tap: how to start, and the record to beat.
  Widget _banner(AppLocalizations l10n, TextTheme textTheme) => Positioned(
    left: 12,
    right: 12,
    bottom: 16,
    child: Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Palette.ink.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.congaTapToStart,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  color: Palette.mint,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                l10n.congaRecord(widget.controller.state.congaRecord),
                textAlign: TextAlign.center,
                style: textTheme.titleSmall?.copyWith(color: Palette.mint),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _pauseCover(AppLocalizations l10n, TextTheme textTheme) =>
      Positioned.fill(
        child: ColoredBox(
          color: Palette.ink.withValues(alpha: 0.6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.play_arrow, color: Palette.mint, size: 72),
              Text(
                l10n.pauseTitle,
                style: textTheme.headlineMedium?.copyWith(
                  color: Palette.mint,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                l10n.pauseResume,
                style: textTheme.titleLarge?.copyWith(
                  color: Palette.mint,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                key: const ValueKey('conga-leave'),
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
}
