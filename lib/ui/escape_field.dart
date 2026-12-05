// The Great Capyscape's playing field: draws the game's state (ground,
// animals, boss, hazards, fruit, Chigüi) in one painter, so a frame is cheap.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../minigame/escape_game.dart';
import 'conga_art.dart';
import 'escape_art.dart';
import 'palette.dart';
import 'sprites.dart';

/// How big each animal is drawn, in game units (the hit circle is smaller).
const _drawSize = {
  Beast.lion: 1.7,
  Beast.hyena: 1.6,
  Beast.croc: 2.2,
  Beast.gull: 1.8,
  Beast.pelican: 2.0,
};

/// The width of each boss' picture, in game units: wider than the field, so
/// only its head and shoulders show.
const _bossSize = {
  Beast.lion: 13.0,
  Beast.hyena: 12.0,
  Beast.croc: 13.0,
  Beast.gull: 12.0,
};

/// The screen's animation clock: the painter repaints with every tick.
class EscapeClock extends ChangeNotifier {
  /// Seconds the screen has been animating, for blinks and flapping.
  double time = 0;

  void tick(double seconds) {
    time = seconds;
    notifyListeners();
  }
}

class EscapeFieldPainter extends CustomPainter {
  EscapeFieldPainter({
    required this.game,
    required this.clock,
    this.reduced = false,
  }) : super(repaint: clock);

  final EscapeGame game;
  final EscapeClock clock;
  final bool reduced;

  double get time => clock.time;

  late Canvas _c;
  late double _u;

  Offset _p(double x, double y) => Offset(x * _u, y * _u);

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    _u = size.width / escapeWidth;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _ground(size);
    if (game.won) {
      final t = math.min(1.0, game.phaseTime / 2);
      canvas.save();
      canvas.translate(0, (t - 1) * size.height * 0.45);
      HomeSpotPainter().paint(
        canvas,
        Size(size.width, size.height * 0.45),
      );
      canvas.restore();
    }
    for (final h in game.hazards) {
      if (h.warning && h.visible) _hazard(h);
    }
    for (final e in game.enemies) {
      _enemy(e);
    }
    final boss = game.boss;
    if (boss != null) _boss(boss);
    for (final h in game.hazards) {
      if (!h.warning && h.visible) _hazard(h);
    }
    for (final shot in game.shots) {
      _c.save();
      _c.translate(shot.x * _u, shot.y * _u);
      _c.rotate(time * 9 + shot.y);
      _c.translate(-_u * 0.45, -_u * 0.45);
      FruitPainter(shot.kind).paint(_c, Size.square(_u * 0.9));
      _c.restore();
    }
    for (final e in game.enemies) {
      if (e.mode == EnemyMode.leaving && e.full) _heart(e.x, e.y, e.age);
    }
    if (boss != null && boss.defeated) {
      _heart(boss.x, boss.bottom + 0.5, boss.leave, big: true);
    }
    _chigui();
    if (game.won) ConfettiPainter().paint(canvas, size);
    canvas.restore();
  }

  void _ground(Size size) {
    final speed = reduced ? 0.0 : 0.09;
    final scroll = time * speed;
    final t = game.scroll;
    if (t >= 1) {
      StagePainter(game.stageKind, scroll: scroll).paint(_c, size);
      return;
    }
    // The new stage scrolls in from the top over the one just finished.
    _c.save();
    _c.translate(0, t * size.height);
    StagePainter(
      Stage.values[game.previousStage],
      scroll: scroll,
    ).paint(_c, size);
    _c.translate(0, -size.height);
    StagePainter(game.stageKind, scroll: scroll).paint(_c, size);
    _c.restore();
  }

  void _sprite(
    Beast beast,
    double x,
    double y,
    double size,
    double angle, {
    Mood mood = Mood.angry,
    bool boss = false,
  }) {
    _c.save();
    _c.translate(x * _u, y * _u);
    _c.rotate(angle);
    _c.translate(-size * _u / 2, -size * _u / 2);
    BeastPainter(
      beast,
      mood: mood,
      boss: boss,
    ).paint(_c, Size.square(size * _u));
    _c.restore();
  }

  void _enemy(Enemy e) {
    final size = _drawSize[e.beast]!;
    var x = e.x;
    var y = e.y;
    var angle = math.pi / 2;
    var mood = Mood.angry;
    switch (e.mode) {
      case EnemyMode.formation:
        // A bobbing walk.
        if (!reduced) y += math.sin(time * 6 + e.ox * 2) * 0.05;
      case EnemyMode.diving:
        mood = Mood.biting;
        if (e.age < 0.6 && !reduced) x += math.sin(e.age * 60) * 0.08;
      case EnemyMode.flying:
        angle = e.dir > 0 ? 0 : math.pi;
        if (e.shotIn < 0.35 || e.bite > 0) mood = Mood.biting;
      case EnemyMode.leaving:
        // Turns round to where it goes, with happy closed eyes.
        final away = e.dir > 0 ? 0.0 : math.pi;
        final turn = math.min(1.0, e.age / 0.35);
        angle = math.pi / 2 + (_shortest(away - math.pi / 2)) * turn;
        mood = e.full ? Mood.full : Mood.angry;
    }
    if (e.bite > 0) mood = Mood.biting;
    _sprite(e.beast, x, y, size, angle, mood: mood);
  }

  /// [a] as an angle between -pi and pi.
  double _shortest(double a) {
    var r = a % (math.pi * 2);
    if (r > math.pi) r -= math.pi * 2;
    if (r < -math.pi) r += math.pi * 2;
    return r;
  }

  void _boss(Boss b) {
    final size = _bossSize[b.beast]!;
    final mood = b.defeated
        ? Mood.full
        : (b.telegraph > 0 ? Mood.biting : Mood.angry);
    var flash = 0.0;
    if (b.hit > 0) flash = 0.5;
    if (b.telegraph > 0 && !reduced) {
      flash = math.max(flash, 0.14 + 0.14 * math.sin(time * 24));
    } else if (b.telegraph > 0) {
      flash = 0.2;
    }
    final shake = b.telegraph > 0 && !reduced ? math.sin(time * 40) * 0.08 : 0;
    // The chin at the boss' bottom: the picture hangs from there, facing
    // down, its top far above the field.
    _c.save();
    _c.translate((b.x + shake) * _u, (b.bottom + 0.3 - size / 2) * _u);
    if (flash > 0) {
      _c.saveLayer(
        Rect.fromCenter(
          center: Offset.zero,
          width: size * _u * 1.2,
          height: size * _u * 1.2,
        ),
        Paint()
          ..colorFilter = ColorFilter.mode(
            (b.hit > 0 ? Palette.cloud : Palette.santaRed).withValues(
              alpha: flash,
            ),
            BlendMode.srcATop,
          ),
      );
    }
    _c.rotate(math.pi / 2);
    _c.translate(-size * _u / 2, -size * _u / 2);
    BeastPainter(
      b.beast,
      mood: mood,
      boss: true,
    ).paint(_c, Size.square(size * _u));
    if (flash > 0) _c.restore();
    _c.restore();
  }

  /// A little heart floating up from where an animal was filled.
  void _heart(double x, double y, double age, {bool big = false}) {
    final size = big ? 1.6 : 0.8;
    final rise = reduced ? 0.0 : math.min(age, 2.0) * 0.6;
    _c.save();
    _c.translate((x - size / 2) * _u, (y - 0.9 - rise - size / 2) * _u);
    HeartPainter(full: true).paint(_c, Size.square(size * _u));
    _c.restore();
  }

  void _chigui() {
    if (game.over) return;
    final moving = !reduced && time % 0.2 < 0.1;
    final TopFace face;
    if (game.won) {
      face = TopFace.eating;
    } else if (game.hurt > 0) {
      face = TopFace.hurt;
    } else {
      face = time % 3.2 < 0.18 ? TopFace.blink : TopFace.normal;
    }
    const size = 2.1;
    final center = Offset(game.px * _u, game.py * _u);
    // A soft light ring under Chigüi, so it reads on sand and on water.
    _c.drawCircle(
      center,
      size * 0.52 * _u,
      Paint()..color = Palette.cloud.withValues(alpha: 0.28),
    );
    _c.drawCircle(
      center,
      size * 0.52 * _u,
      Paint()
        ..color = Palette.cloud.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _u * 0.08,
    );
    _c.save();
    _c.translate(center.dx, center.dy);
    // Pale while blinking after a bite, never gone.
    if (game.invulnerable > 0) {
      _c.saveLayer(
        Rect.fromCircle(center: Offset.zero, radius: size * _u),
        Paint()..color = Palette.cloud.withValues(alpha: 0.38),
      );
    }
    _c.rotate(-math.pi / 2);
    _c.translate(-size * _u / 2, -size * _u / 2);
    TopCapybaraPainter(
      step: moving ? 1 : 0,
      face: face,
    ).paint(_c, Size.square(size * _u));
    if (game.invulnerable > 0) _c.restore();
    _c.restore();
  }

  // Hazards and warnings.

  void _hazard(Hazard h) {
    final rect = Rect.fromCenter(
      center: _p(h.x, h.y),
      width: h.w * _u,
      height: h.h * _u,
    );
    final angle = math.atan2(h.vy, h.vx);
    // Warnings flash faster as the hit nears.
    final left = h.life / h.lifeStart;
    final pulse = reduced
        ? 0.45
        : 0.3 + 0.25 * math.sin(time * (14 + 14 * (1 - left)));
    switch (h.kind) {
      case HazardKind.warnColumn || HazardKind.warnLane || HazardKind.warnEdge:
        _warnRect(rect, pulse);
      case HazardKind.warnWind:
        _warnRect(rect, pulse * 0.5);
        _windLines(rect, h.x < escapeWidth / 2 ? 1 : -1);
      case HazardKind.warnWave:
        final gap = Rect.fromCenter(
          center: _p(h.x, h.y),
          width: h.w * _u,
          height: h.h * _u,
        );
        _warnRect(
          Rect.fromLTRB(0, gap.top, gap.left, gap.bottom),
          pulse,
          exclaim: false,
        );
        _warnRect(
          Rect.fromLTRB(gap.right, gap.top, _u * escapeWidth, gap.bottom),
          pulse,
          exclaim: false,
        );
        _c.drawRect(
          gap,
          Paint()..color = Palette.leaf.withValues(alpha: 0.45),
        );
      case HazardKind.warnBubbles:
        _bubbles(rect, left);
      case HazardKind.warnGulls:
        for (var i = 0; i < 5; i++) {
          final x = (i * 2.4 + time * 3.2) % (escapeWidth + 3) - 1.5;
          _sprite(Beast.gull, x, h.y, 1.7, 0);
        }
      case HazardKind.paw:
        _paw(rect);
      case HazardKind.roarWave:
        _roarWave(rect);
      case HazardKind.laugh:
        _laugh(h, angle);
      case HazardKind.charge:
        _sprite(
          Beast.hyena,
          h.x,
          h.y,
          h.w * 1.15,
          h.vy > 0 ? math.pi / 2 : -math.pi / 2,
          mood: Mood.biting,
          boss: true,
        );
      case HazardKind.pack:
        _sprite(Beast.hyena, h.x, h.y, 1.5, h.vx > 0 ? 0 : math.pi);
      case HazardKind.jaws:
        _jaws(rect, 1 - left);
      case HazardKind.tail:
        _tail(rect, h.vx > 0);
      case HazardKind.fish:
        paintFishAt(h.x, h.y, 1.1, angle);
      case HazardKind.gullDive:
        _sprite(
          Beast.gull,
          h.x,
          h.y,
          h.w * 1.35,
          math.pi / 2,
          mood: Mood.biting,
        );
    }
  }

  void paintFishAt(double x, double y, double size, double angle) =>
      paintFish(_c, _p(x, y), size * _u, angle: angle);

  /// A flashing red zone, with an exclamation mark at its top.
  void _warnRect(Rect rect, double pulse, {bool exclaim = true}) {
    _c.drawRect(
      rect,
      Paint()..color = Palette.santaRed.withValues(alpha: pulse * 0.6),
    );
    _c.drawRect(
      rect,
      Paint()
        ..color = Palette.santaRed.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    if (!exclaim) return;
    final c = Offset(rect.center.dx, math.max(rect.top, 0) + _u * 0.9);
    _c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: c.translate(0, -_u * 0.12),
          width: _u * 0.3,
          height: _u * 0.65,
        ),
        Radius.circular(_u * 0.12),
      ),
      Paint()..color = Palette.santaRed,
    );
    _c.drawCircle(
      c.translate(0, _u * 0.34),
      _u * 0.16,
      Paint()..color = Palette.santaRed,
    );
  }

  void _windLines(Rect rect, int dir) {
    final line = Paint()
      ..color = Palette.cloud.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final y = rect.top + rect.height * (0.25 + i * 0.16);
      final x = rect.center.dx;
      final span = _u * 0.55 * dir;
      _c.drawLine(Offset(x - span, y), Offset(x + span, y), line);
      _c.drawLine(
        Offset(x + span, y),
        Offset(x + span * 0.4, y - _u * 0.25),
        line,
      );
      _c.drawLine(
        Offset(x + span, y),
        Offset(x + span * 0.4, y + _u * 0.25),
        line,
      );
    }
  }

  /// Bubbles rising where the croc's jaws are about to snap.
  void _bubbles(Rect rect, double left) {
    final fill = Paint()..color = Palette.cloud.withValues(alpha: 0.55);
    final edge = Paint()
      ..color = Palette.diving
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var i = 0; i < 7; i++) {
      final a = i * 2.4;
      final rise = reduced ? 0.0 : (time * 0.9 + i * 0.37) % 1;
      final c = Offset(
        rect.center.dx + math.cos(a) * rect.width * 0.32,
        rect.center.dy + math.sin(a) * rect.height * 0.32 - rise * _u * 0.5,
      );
      final r = _u * (0.16 + 0.07 * (i % 3));
      _c.drawCircle(c, r, fill);
      _c.drawCircle(c, r, edge);
    }
  }

  void _paw(Rect rect) {
    final fill = Paint()..color = Palette.lion;
    final line = Paint()
      ..color = Palette.furOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = _u * 0.07;
    final c = rect.center;
    final pad = Rect.fromCenter(
      center: c.translate(0, rect.height * 0.12),
      width: rect.width * 0.85,
      height: rect.height * 0.55,
    );
    _c.drawOval(pad, fill);
    _c.drawOval(pad, line);
    for (final dx in [-0.34, -0.12, 0.12, 0.34]) {
      final toe = Rect.fromCenter(
        center: c.translate(
          rect.width * dx,
          -rect.height * (0.2 + (dx.abs() < 0.2 ? 0.08 : 0)),
        ),
        width: rect.width * 0.24,
        height: rect.height * 0.3,
      );
      _c.drawOval(toe, fill);
      _c.drawOval(toe, line);
      _c.drawCircle(
        toe.center.translate(0, rect.height * 0.12),
        rect.width * 0.035,
        Paint()..color = Palette.furOutline,
      );
    }
  }

  /// A wave of roar: a white bar with scalloped edges, like drawn sound.
  void _roarWave(Rect rect) {
    final path = Path()..addRect(rect.deflate(_u * 0.08));
    final n = math.max(1, (rect.width / (_u * 0.7)).round());
    final r = rect.width / n / 2;
    for (var i = 0; i < n; i++) {
      path.addOval(
        Rect.fromCircle(
          center: Offset(rect.left + r * (2 * i + 1), rect.bottom - _u * 0.05),
          radius: math.min(r, _u * 0.4),
        ),
      );
    }
    _c.drawPath(path, Paint()..color = Palette.cloud.withValues(alpha: 0.9));
    _c.drawPath(
      path,
      Paint()
        ..color = Palette.sparkle
        ..style = PaintingStyle.stroke
        ..strokeWidth = _u * 0.1
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Laughter drawn as sound arcs, no text.
  void _laugh(Hazard h, double angle) {
    _c.save();
    _c.translate(h.x * _u, h.y * _u);
    _c.rotate(angle);
    final arc = Paint()
      ..color = Palette.cloud
      ..style = PaintingStyle.stroke
      ..strokeWidth = _u * 0.2
      ..strokeCap = StrokeCap.round;
    final edge = Paint()
      ..color = Palette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = _u * 0.32
      ..strokeCap = StrokeCap.round;
    for (final i in [0, 1]) {
      final r = _u * (0.25 + i * 0.3);
      final rect = Rect.fromCircle(center: Offset.zero, radius: r);
      _c.drawArc(rect, -0.8, 1.6, false, edge);
      _c.drawArc(rect, -0.8, 1.6, false, arc);
    }
    _c.restore();
  }

  /// Jaws snapping shut: teeth meeting in the middle ([shut] 0 to 1).
  void _jaws(Rect rect, double shut) {
    final gap = rect.height * 0.5 * (1 - math.min(1.0, shut * 1.6));
    final half = rect.height / 2;
    for (final side in [-1.0, 1.0]) {
      final inner = rect.center.dy + side * gap / 2;
      final outer = rect.center.dy + side * half;
      final jaw = Rect.fromPoints(
        Offset(rect.left, inner),
        Offset(rect.right, outer),
      );
      _c.drawRRect(
        RRect.fromRectAndRadius(jaw, Radius.circular(_u * 0.3)),
        Paint()..color = Palette.croc,
      );
      _c.drawRRect(
        RRect.fromRectAndRadius(jaw, Radius.circular(_u * 0.3)),
        Paint()
          ..color = Palette.furOutline
          ..style = PaintingStyle.stroke
          ..strokeWidth = _u * 0.07,
      );
      const teeth = 5;
      for (var i = 0; i < teeth; i++) {
        final x = rect.left + rect.width * (i + 0.5) / teeth;
        _c.drawPath(
          Path()
            ..moveTo(x - _u * 0.2, inner)
            ..lineTo(x + _u * 0.2, inner)
            ..lineTo(x, inner - side * _u * 0.45)
            ..close(),
          Paint()..color = Palette.cloud,
        );
      }
    }
  }

  void _tail(Rect rect, bool right) {
    final r = RRect.fromRectAndRadius(rect, Radius.circular(_u * 0.5));
    _c.drawRRect(r, Paint()..color = Palette.croc);
    _c.drawRRect(
      r,
      Paint()
        ..color = Palette.furOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = _u * 0.08,
    );
    final scute = Paint()..color = Palette.crocDark;
    for (
      var y = rect.top + _u * 0.5;
      y < rect.bottom - _u * 0.3;
      y += _u * 0.9
    ) {
      _c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(rect.center.dx, y),
            width: rect.width * 0.5,
            height: _u * 0.35,
          ),
          Radius.circular(_u * 0.12),
        ),
        scute,
      );
    }
  }

  @override
  bool shouldRepaint(EscapeFieldPainter old) => true;
}
