// The Great Capyscape's art, drawn in code: the predators and bosses seen
// from above, the fish, the four stages' ground, the d-pad and fire button,
// the trip-home indicator, the boss' health bar, and the menu icon and medals.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../minigame/catch_game.dart' show FruitKind;
import '../minigame/escape_game.dart' show Beast, Stage;
import 'conga_art.dart';
import 'palette.dart';
import 'sprites.dart';

/// `angry`: coming down; `biting`: jaws open (a bite: no blood, ever);
/// `full`: hit by enough fruit, happy and full, off it goes.
enum Mood { angry, biting, full }

/// A predator seen from above, facing right in a square cell (rotate it to
/// face down). [boss] adds its boss accessory: a crown, a bandana, a hat.
class BeastPainter extends CustomPainter {
  BeastPainter(this.beast, {this.mood = Mood.angry, this.boss = false});

  final Beast beast;
  final Mood mood;
  final bool boss;

  late Canvas _c;
  late double _w;
  late double _h;

  Offset _p(double x, double y) => Offset(_w * x, _h * y);

  Paint get _line => Paint()
    ..color = Palette.furOutline
    ..style = PaintingStyle.stroke
    ..strokeWidth = _w * 0.03
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  void _oval(Rect r, Color fill) {
    _c.drawOval(r, Paint()..color = fill);
    _c.drawOval(r, _line);
  }

  void _circle(Offset c, double r, Color fill, {bool line = true}) {
    _c.drawCircle(c, _w * r, Paint()..color = fill);
    if (line) _c.drawCircle(c, _w * r, _line);
  }

  void _path(Path path, Color fill) {
    _c.drawPath(path, Paint()..color = fill);
    _c.drawPath(path, _line);
  }

  Rect _r(double l, double t, double r, double b) =>
      Rect.fromLTRB(_w * l, _h * t, _w * r, _h * b);

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    _w = size.width;
    _h = size.height;
    canvas.drawOval(
      _r(0.1, 0.2, 0.98, 0.86),
      Paint()..color = Palette.ink.withValues(alpha: 0.12),
    );
    switch (beast) {
      case Beast.lion:
        _lion();
      case Beast.hyena:
        _hyena();
      case Beast.croc:
        _croc();
      case Beast.gull:
        _bird(pelican: false);
      case Beast.pelican:
        _bird(pelican: true);
    }
  }

  /// Eyes at [eyes] (one per side), with the mood's brows and look.
  void _face(List<Offset> eyes, {double r = 0.03}) {
    final ink = Paint()..color = Palette.ink;
    final stroke = Paint()
      ..color = Palette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = _w * 0.025
      ..strokeCap = StrokeCap.round;
    for (final eye in eyes) {
      final side = eye.dy < _h * 0.5 ? -1.0 : 1.0;
      switch (mood) {
        case Mood.full:
          _c.drawArc(
            Rect.fromCircle(center: eye, radius: _w * r * 1.2),
            side < 0 ? math.pi * 1.15 : math.pi * 0.15,
            math.pi * 0.7,
            false,
            stroke,
          );
        case Mood.angry || Mood.biting:
          _c.drawCircle(eye, _w * r, ink);
          _c.drawCircle(
            eye.translate(_w * r * 0.35, -_w * r * 0.35),
            _w * r * 0.35,
            Paint()..color = Palette.cloud,
          );
          // A short grumpy brow behind the eye, its inner end lower.
          _c.drawLine(
            eye + Offset(-_w * r * 2.0, side * _w * r * 0.9),
            eye + Offset(-_w * r * 1.0, -side * _w * r * 0.9),
            stroke..strokeWidth = _w * r * 0.8,
          );
      }
    }
  }

  void _teeth(Offset front, double span, {bool open = false}) {
    final white = Paint()..color = Palette.cloud;
    final n = 4;
    for (var i = 0; i < n; i++) {
      final y = front.dy - span / 2 + span * (i + 0.5) / n;
      _c.drawPath(
        Path()
          ..moveTo(front.dx, y - span / (2 * n))
          ..lineTo(front.dx - _w * (open ? 0.05 : 0.035), y)
          ..lineTo(front.dx, y + span / (2 * n))
          ..close(),
        white,
      );
    }
  }

  void _mouth(Offset at, double width, double height) {
    if (mood != Mood.biting) return;
    final r = Rect.fromCenter(center: at, width: width, height: height);
    _c.drawOval(r, Paint()..color = Palette.mouth);
    _c.drawOval(
      Rect.fromCenter(
        center: at.translate(-width * 0.1, 0),
        width: width * 0.5,
        height: height * 0.5,
      ),
      Paint()..color = Palette.blush,
    );
    _c.drawOval(r, _line);
    _teeth(Offset(r.right - width * 0.05, at.dy), height * 0.8, open: true);
  }

  void _lion() {
    // Tail with a tuft.
    final tail = Path()
      ..moveTo(_w * 0.14, _h * 0.5)
      ..quadraticBezierTo(_w * 0.02, _h * 0.48, _w * 0.04, _h * 0.3);
    _c.drawPath(tail, _line..strokeWidth = _w * 0.05);
    _c.drawPath(
      tail,
      Paint()
        ..color = Palette.lion
        ..style = PaintingStyle.stroke
        ..strokeWidth = _w * 0.025
        ..strokeCap = StrokeCap.round,
    );
    _circle(_p(0.04, 0.27), 0.05, Palette.mane);
    for (final (x, y) in [(0.3, 0.2), (0.3, 0.8), (0.58, 0.2), (0.58, 0.8)]) {
      _oval(
        Rect.fromCenter(center: _p(x, y), width: _w * 0.14, height: _h * 0.11),
        Palette.lionDark,
      );
    }
    _oval(_r(0.12, 0.24, 0.66, 0.76), Palette.lion);
    // Mane: a scalloped ring around the head.
    final c = _p(0.7, 0.5);
    final mane = Path();
    for (var i = 0; i < 14; i++) {
      final t = i * math.pi * 2 / 14;
      mane.addOval(
        Rect.fromCircle(
          center: c + Offset(math.cos(t), math.sin(t)) * _w * 0.2,
          radius: _w * 0.08,
        ),
      );
    }
    mane.addOval(Rect.fromCircle(center: c, radius: _w * 0.21));
    _c.drawPath(mane, _line..strokeWidth = _w * 0.06);
    _c.drawPath(mane, Paint()..color = Palette.mane);
    for (final y in [0.36, 0.64]) {
      _circle(_p(0.67, y), 0.05, Palette.lion);
      _circle(_p(0.67, y), 0.022, Palette.lionDark, line: false);
    }
    _circle(_p(0.74, 0.5), 0.17, Palette.lion);
    _oval(_r(0.8, 0.39, 0.95, 0.61), Palette.lionMuzzle);
    _c.drawPath(
      Path()
        ..moveTo(_w * 0.93, _h * 0.45)
        ..lineTo(_w * 0.93, _h * 0.55)
        ..lineTo(_w * 0.97, _h * 0.5)
        ..close(),
      Paint()..color = Palette.mouth,
    );
    _mouth(_p(0.96, 0.5), _w * 0.1, _h * 0.18);
    _face([_p(0.76, 0.42), _p(0.76, 0.58)]);
    if (boss) _crown(_p(0.68, 0.5));
  }

  void _crown(Offset c) {
    // A crown seen from above: a golden ring of points.
    final crown = Path();
    for (var i = 0; i < 12; i++) {
      final t = i * math.pi * 2 / 12;
      final r = _w * (i.isEven ? 0.11 : 0.075);
      final p = c + Offset(math.cos(t), math.sin(t)) * r;
      i == 0 ? crown.moveTo(p.dx, p.dy) : crown.lineTo(p.dx, p.dy);
    }
    crown.close();
    _path(crown, Palette.sparkle);
    _circle(c, 0.035, Palette.santaRed);
  }

  void _hyena() {
    _circle(_p(0.07, 0.5), 0.05, Palette.hyenaDark);
    for (final (x, y) in [(0.3, 0.22), (0.3, 0.78), (0.6, 0.18), (0.6, 0.82)]) {
      _oval(
        Rect.fromCenter(center: _p(x, y), width: _w * 0.13, height: _h * 0.11),
        Palette.hyenaDark,
      );
    }
    // Body: bigger shoulders than hips.
    final body = Path()
      ..moveTo(_w * 0.1, _h * 0.5)
      ..cubicTo(_w * 0.1, _h * 0.32, _w * 0.4, _h * 0.24, _w * 0.62, _h * 0.24)
      ..cubicTo(
        _w * 0.74,
        _h * 0.24,
        _w * 0.74,
        _h * 0.76,
        _w * 0.62,
        _h * 0.76,
      )
      ..cubicTo(_w * 0.4, _h * 0.76, _w * 0.1, _h * 0.68, _w * 0.1, _h * 0.5)
      ..close();
    _path(body, Palette.hyena);
    final spot = Paint()..color = Palette.hyenaDark.withValues(alpha: 0.7);
    for (final (x, y, r) in [
      (0.22, 0.42, 0.03),
      (0.3, 0.6, 0.035),
      (0.42, 0.38, 0.03),
      (0.5, 0.62, 0.03),
      (0.58, 0.4, 0.025),
      (0.2, 0.58, 0.022),
    ]) {
      _c.drawCircle(_p(x, y), _w * r, spot);
    }
    // A dark mane stripe along the back.
    _c.drawRRect(
      RRect.fromRectAndRadius(
        _r(0.26, 0.465, 0.66, 0.535),
        Radius.circular(_w * 0.03),
      ),
      Paint()..color = Palette.hyenaDark,
    );
    if (boss) {
      // A red bandana knotted at the neck.
      _path(
        Path()
          ..moveTo(_w * 0.66, _h * 0.26)
          ..lineTo(_w * 0.66, _h * 0.74)
          ..lineTo(_w * 0.55, _h * 0.5)
          ..close(),
        Palette.santaRed,
      );
    }
    // Big round ears.
    for (final y in [0.3, 0.7]) {
      _circle(_p(0.7, y), 0.075, Palette.hyena);
      _circle(_p(0.7, y), 0.04, Palette.hyenaDark, line: false);
    }
    _oval(_r(0.64, 0.33, 0.9, 0.67), Palette.hyena);
    _oval(_r(0.82, 0.4, 0.98, 0.6), Palette.hyenaDark);
    _c.drawOval(
      Rect.fromCenter(
        center: _p(0.95, 0.5),
        width: _w * 0.05,
        height: _h * 0.07,
      ),
      Paint()..color = Palette.ink,
    );
    _mouth(_p(0.97, 0.5), _w * 0.09, _h * 0.16);
    _face([_p(0.76, 0.41), _p(0.76, 0.59)], r: 0.028);
  }

  void _croc() {
    final dark = Palette.crocDark;
    // Splayed legs.
    for (final (x, y, a) in [
      (0.34, 0.24, -0.5),
      (0.34, 0.76, 0.5),
      (0.56, 0.26, 0.5),
      (0.56, 0.74, -0.5),
    ]) {
      _c.save();
      _c.translate(_w * x, _h * y);
      _c.rotate(a);
      _oval(
        Rect.fromCenter(
          center: Offset.zero,
          width: _w * 0.1,
          height: _h * 0.16,
        ),
        dark,
      );
      _c.restore();
    }
    // Tail, body and long snout as one shape.
    final body = Path()
      ..moveTo(_w * 0.0, _h * 0.5)
      ..quadraticBezierTo(_w * 0.15, _h * 0.42, _w * 0.3, _h * 0.34)
      ..quadraticBezierTo(_w * 0.46, _h * 0.28, _w * 0.62, _h * 0.36)
      ..lineTo(_w * 0.7, _h * 0.39)
      ..quadraticBezierTo(_w * 0.85, _h * 0.4, _w * 0.98, _h * 0.44)
      ..quadraticBezierTo(_w * 1.01, _h * 0.5, _w * 0.98, _h * 0.56)
      ..quadraticBezierTo(_w * 0.85, _h * 0.6, _w * 0.7, _h * 0.61)
      ..lineTo(_w * 0.62, _h * 0.64)
      ..quadraticBezierTo(_w * 0.46, _h * 0.72, _w * 0.3, _h * 0.66)
      ..quadraticBezierTo(_w * 0.15, _h * 0.58, _w * 0.0, _h * 0.5)
      ..close();
    _path(body, Palette.croc);
    // Scutes down the back.
    for (var i = 0; i < 7; i++) {
      final x = 0.12 + i * 0.07;
      _c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: _p(x, 0.5),
            width: _w * 0.045,
            height: _h * 0.08 * (i < 3 ? 0.6 + i * 0.15 : 1),
          ),
          Radius.circular(_w * 0.015),
        ),
        Paint()..color = dark,
      );
    }
    // Teeth peeking out along the snout.
    if (mood != Mood.biting) {
      for (final side in [-1.0, 1.0]) {
        for (var i = 0; i < 3; i++) {
          final x = 0.78 + i * 0.06;
          final y = 0.5 + side * (0.105 - i * 0.008);
          _c.drawPath(
            Path()
              ..moveTo(_w * (x - 0.015), _h * y)
              ..lineTo(_w * (x + 0.015), _h * y)
              ..lineTo(_w * x, _h * (y + side * 0.035))
              ..close(),
            Paint()..color = Palette.cloud,
          );
        }
      }
    } else {
      // Jaws snapping: the snout opens wide like a V.
      _path(
        Path()
          ..moveTo(_w * 0.74, _h * 0.44)
          ..lineTo(_w * 1.0, _h * 0.3)
          ..lineTo(_w * 1.0, _h * 0.7)
          ..lineTo(_w * 0.74, _h * 0.56)
          ..close(),
        Palette.mouth,
      );
      _teeth(_p(1.0, 0.5), _h * 0.36, open: true);
    }
    // Nostrils and eye bumps.
    for (final y in [0.47, 0.53]) {
      _c.drawCircle(_p(0.95, y), _w * 0.01, Paint()..color = Palette.ink);
    }
    for (final y in [0.38, 0.62]) {
      _circle(_p(0.68, y), 0.055, Palette.croc);
    }
    _face([_p(0.69, 0.38), _p(0.69, 0.62)], r: 0.026);
    if (boss) {
      // A captain's hat between the eyes.
      _circle(_p(0.62, 0.5), 0.09, Palette.cloud);
      _c.drawArc(
        Rect.fromCircle(center: _p(0.62, 0.5), radius: _w * 0.09),
        math.pi / 2,
        math.pi,
        false,
        Paint()
          ..color = Palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = _w * 0.04,
      );
      paintStar(_c, _p(0.64, 0.5), _w * 0.03);
    }
  }

  void _bird({required bool pelican}) {
    final wing = pelican ? Palette.cloud : Palette.gullWing;
    final span = pelican ? 0.49 : 0.46;
    // Wings spread, swept back, black tips.
    for (final side in [-1.0, 1.0]) {
      final w = Path()
        ..moveTo(_w * 0.58, _h * 0.5)
        ..quadraticBezierTo(
          _w * 0.62,
          _h * (0.5 + side * span * 0.6),
          _w * 0.42,
          _h * (0.5 + side * span),
        )
        ..quadraticBezierTo(
          _w * 0.36,
          _h * (0.5 + side * span * 0.6),
          _w * 0.34,
          _h * (0.5 + side * 0.08),
        )
        ..close();
      _path(w, wing);
      _c.save();
      _c.clipPath(w);
      _c.drawCircle(
        _p(0.4, 0.5 + side * span),
        _w * 0.12,
        Paint()..color = Palette.ink,
      );
      _c.restore();
      _c.drawPath(w, _line);
    }
    // Tail fan.
    _path(
      Path()
        ..moveTo(_w * 0.32, _h * 0.44)
        ..lineTo(_w * 0.16, _h * 0.4)
        ..lineTo(_w * 0.16, _h * 0.6)
        ..lineTo(_w * 0.32, _h * 0.56)
        ..close(),
      Palette.gull,
    );
    _oval(_r(0.26, 0.4, 0.72, 0.6), Palette.gull);
    _circle(_p(0.74, 0.5), pelican ? 0.09 : 0.1, Palette.gull);
    if (pelican) {
      // The huge beak with its pouch.
      _path(
        Path()
          ..moveTo(_w * 0.78, _h * 0.44)
          ..quadraticBezierTo(_w * 0.95, _h * 0.4, _w * 1.04, _h * 0.48)
          ..lineTo(_w * 1.04, _h * 0.52)
          ..quadraticBezierTo(_w * 0.95, _h * 0.6, _w * 0.78, _h * 0.56)
          ..close(),
        Palette.pouch,
      );
      _c.drawLine(_p(0.8, 0.5), _p(1.03, 0.5), _line..strokeWidth = _w * 0.015);
      if (mood == Mood.biting) {
        // Spitting: a fish sticking out of the beak.
        paintFish(_c, _p(1.0, 0.5), _w * 0.12, angle: 0);
      }
    } else {
      _path(
        Path()
          ..moveTo(_w * 0.82, _h * 0.46)
          ..lineTo(_w * 0.97, _h * 0.5)
          ..lineTo(_w * 0.82, _h * 0.54)
          ..close(),
        Palette.beak,
      );
      _c.drawCircle(
        _p(0.9, 0.51),
        _w * 0.012,
        Paint()..color = Palette.santaRed,
      );
      if (mood == Mood.biting && !boss) {
        paintFish(_c, _p(1.02, 0.5), _w * 0.1, angle: 0);
      }
    }
    _face([_p(0.76, 0.44), _p(0.76, 0.56)], r: 0.022);
    if (boss && !pelican) {
      // The Mega Gull clutches a huge stolen fish, crosswise in its beak.
      paintFish(_c, _p(1.0, 0.5), _w * 0.36, angle: math.pi / 2);
    }
  }

  @override
  bool shouldRepaint(BeastPainter old) => true;
}

/// A little fish spat by gulls and pelicans, facing [angle].
void paintFish(Canvas canvas, Offset c, double size, {double angle = 0}) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(angle);
  final s = size;
  final line = Paint()
    ..color = Palette.furOutline
    ..style = PaintingStyle.stroke
    ..strokeWidth = s * 0.08
    ..strokeJoin = StrokeJoin.round;
  final tail = Path()
    ..moveTo(-s * 0.25, 0)
    ..lineTo(-s * 0.55, -s * 0.25)
    ..lineTo(-s * 0.55, s * 0.25)
    ..close();
  canvas.drawPath(tail, Paint()..color = Palette.diving);
  canvas.drawPath(tail, line);
  final body = Rect.fromCenter(
    center: Offset.zero,
    width: s * 0.8,
    height: s * 0.42,
  );
  canvas.drawOval(body, Paint()..color = Palette.surf);
  canvas.drawOval(body, line);
  canvas.drawCircle(
    Offset(s * 0.2, -s * 0.04),
    s * 0.06,
    Paint()..color = Palette.ink,
  );
  canvas.restore();
}

class Fish extends StatelessWidget {
  const Fish({super.key, required this.size, this.angle = 0});

  final double size;
  final double angle;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _FishPainter(angle),
  );
}

class _FishPainter extends CustomPainter {
  _FishPainter(this.angle);

  final double angle;

  @override
  void paint(Canvas canvas, Size size) =>
      paintFish(canvas, size.center(Offset.zero), size.width, angle: angle);

  @override
  bool shouldRepaint(_FishPainter old) => old.angle != angle;
}

class BeastSprite extends StatelessWidget {
  const BeastSprite(
    this.beast, {
    super.key,
    required this.size,
    this.mood = Mood.angry,
    this.boss = false,
    this.angle = math.pi / 2,
  });

  final Beast beast;
  final double size;
  final Mood mood;
  final bool boss;

  /// Radians; the default faces down, towards Chigüi.
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: CustomPaint(
      size: Size.square(size),
      painter: BeastPainter(beast, mood: mood, boss: boss),
    ),
  );
}

/// The scrolling ground of each stage, seen from above.
class StagePainter extends CustomPainter {
  StagePainter(this.stage, {this.scroll = 0});

  final Stage stage;

  /// How far the ground has scrolled, in screens (it repeats every one).
  final double scroll;

  Color get _ground => switch (stage) {
    Stage.zoo => Palette.path,
    Stage.forest => Palette.forestFloor,
    Stage.pond => Palette.bathWater,
    Stage.pondMiddle => Palette.waterDeep,
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = _ground);
    // The same screen of ground twice, one above the other, so it scrolls
    // without a seam.
    final shift = (scroll % 1) * size.height;
    final decor = _decorPicture(size);
    for (final above in [0.0, -size.height]) {
      canvas.save();
      canvas.translate(0, shift + above);
      canvas.drawPicture(decor);
      canvas.restore();
    }
    canvas.restore();
  }

  /// Each stage's decoration never changes, so it is drawn once per size and
  /// replayed.
  static final _pictures = <(Stage, Size), ui.Picture>{};

  ui.Picture _decorPicture(Size size) =>
      _pictures.putIfAbsent((stage, size), () {
        if (_pictures.length >= 8) {
          for (final old in _pictures.values) {
            old.dispose();
          }
          _pictures.clear();
        }
        final recorder = ui.PictureRecorder();
        _decor(Canvas(recorder), size);
        return recorder.endRecording();
      });

  void _decor(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final random = math.Random(stage.index + 11);
    switch (stage) {
      case Stage.zoo:
        // Paving stones on the path.
        final tile = Paint()
          ..color = Palette.hinokiDark.withValues(alpha: 0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2;
        final rows = (h / 40).round();
        for (var y = 0; y < rows; y++) {
          for (var x = 0; x < w / 60 + 1; x++) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(
                  x * 60.0 + (y.isEven ? 0 : 30),
                  y * h / rows,
                  56,
                  h / rows - 4,
                ),
                const Radius.circular(8),
              ),
              tile,
            );
          }
        }
        // Lawns and fences at both sides.
        for (final left in [true, false]) {
          final x0 = left ? 0.0 : w - w * 0.13;
          canvas.drawRect(
            Rect.fromLTWH(x0, 0, w * 0.13, h),
            Paint()..color = Palette.grass,
          );
          final fx = left ? w * 0.13 : w - w * 0.13;
          final post = Paint()..color = Palette.hinokiBand;
          canvas.drawRect(
            Rect.fromLTWH(fx - 3, 0, 6, h),
            Paint()..color = Palette.hinokiDark,
          );
          for (var y = 0.0; y < h; y += 34) {
            canvas.drawCircle(Offset(fx, y + 10), 6, post);
          }
          for (var i = 0; i < 4; i++) {
            final c = Offset(x0 + w * 0.065, h * (0.12 + i * 0.25));
            canvas.drawCircle(c, w * 0.05, Paint()..color = Palette.leaf);
            canvas.drawCircle(
              c.translate(-w * 0.015, -w * 0.015),
              w * 0.02,
              Paint()..color = Palette.grass,
            );
          }
        }
        // A zoo sign with a paw.
        final sign = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.6, h * 0.08, w * 0.18, w * 0.11),
          const Radius.circular(6),
        );
        canvas.drawRRect(sign, Paint()..color = Palette.hinoki);
        canvas.drawRRect(
          sign,
          Paint()
            ..color = Palette.hinokiBand
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
        final paw = sign.center;
        final ink = Paint()..color = Palette.hinokiBand;
        canvas.drawCircle(paw.translate(0, w * 0.012), w * 0.022, ink);
        for (final dx in [-0.03, -0.01, 0.01, 0.03]) {
          canvas.drawCircle(
            paw.translate(
              w * dx,
              -w * 0.025 + (dx.abs() > 0.02 ? w * 0.008 : 0),
            ),
            w * 0.009,
            ink,
          );
        }
      case Stage.forest:
        // A dirt path down the middle.
        canvas.drawRect(
          Rect.fromLTWH(w * 0.25, 0, w * 0.5, h),
          Paint()..color = Palette.cardboardDark.withValues(alpha: 0.5),
        );
        // Leaves on the path.
        for (var i = 0; i < 30; i++) {
          final c = Offset(
            w * (0.27 + random.nextDouble() * 0.46),
            random.nextDouble() * h,
          );
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(random.nextDouble() * math.pi);
          canvas.drawOval(
            const Rect.fromLTWH(-6, -3, 12, 6),
            Paint()
              ..color = (i.isEven ? Palette.orangePeel : Palette.mango)
                  .withValues(alpha: 0.7),
          );
          canvas.restore();
        }
        // Tree crowns at both sides, overlapping the edges.
        for (var i = 0; i < 10; i++) {
          final left = i.isEven;
          final c = Offset(
            left
                ? w * (0.05 + random.nextDouble() * 0.12)
                : w * (0.83 + random.nextDouble() * 0.12),
            h * (i / 10) + random.nextDouble() * 30,
          );
          final r = w * (0.13 + random.nextDouble() * 0.05);
          canvas.drawCircle(
            c.translate(4, 6),
            r,
            Paint()..color = Palette.ink.withValues(alpha: 0.2),
          );
          canvas.drawCircle(c, r, Paint()..color = Palette.tree);
          canvas.drawCircle(
            c.translate(-r * 0.25, -r * 0.25),
            r * 0.55,
            Paint()..color = Palette.leaf,
          );
          canvas.drawCircle(
            c.translate(-r * 0.35, -r * 0.35),
            r * 0.2,
            Paint()..color = Palette.grass,
          );
        }
        // A couple of mushrooms.
        for (final c in [
          Offset(w * 0.3, h * 0.3),
          Offset(w * 0.68, h * 0.66),
        ]) {
          canvas.drawCircle(c, 9, Paint()..color = Palette.santaRed);
          for (final d in [
            const Offset(-3, -2),
            const Offset(3, 2),
            const Offset(2, -4),
          ]) {
            canvas.drawCircle(c + d, 1.8, Paint()..color = Palette.cloud);
          }
        }
      case Stage.pond:
        // Ripples.
        final ripple = Paint()
          ..color = Palette.cloud.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 22; i++) {
          final c = Offset(random.nextDouble() * w, random.nextDouble() * h);
          canvas.drawArc(
            Rect.fromCenter(center: c, width: 34, height: 12),
            math.pi * 1.1,
            math.pi * 0.8,
            false,
            ripple,
          );
        }
        // Reeds at both edges.
        for (final left in [true, false]) {
          canvas.drawRect(
            Rect.fromLTWH(left ? 0 : w * 0.9, 0, w * 0.1, h),
            Paint()..color = Palette.grass,
          );
          for (var y = 0.0; y < h; y += 26) {
            final x = left ? w * 0.08 : w * 0.92;
            canvas.drawLine(
              Offset(x, y),
              Offset(x + (left ? 6 : -6), y - 18),
              Paint()
                ..color = Palette.leaf
                ..strokeWidth = 4
                ..strokeCap = StrokeCap.round,
            );
          }
        }
        // Lily pads with flowers.
        for (var i = 0; i < 7; i++) {
          final c = Offset(
            w * (0.15 + random.nextDouble() * 0.7),
            h * (0.08 + i * 0.13),
          );
          final r = w * (0.045 + random.nextDouble() * 0.03);
          canvas.drawArc(
            Rect.fromCircle(center: c, radius: r),
            0.4,
            math.pi * 2 - 0.8,
            true,
            Paint()..color = Palette.leaf,
          );
          if (i.isOdd) {
            canvas.drawCircle(
              c.translate(-r * 0.2, r * 0.1),
              r * 0.35,
              Paint()..color = Palette.frosting,
            );
            canvas.drawCircle(
              c.translate(-r * 0.2, r * 0.1),
              r * 0.12,
              Paint()..color = Palette.sparkle,
            );
          }
        }
      case Stage.pondMiddle:
        // Open, deeper water: long ripples, a few streaks of foam, and only
        // a couple of lily pads far from each other.
        final ripple = Paint()
          ..color = Palette.cloud.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 16; i++) {
          final c = Offset(random.nextDouble() * w, random.nextDouble() * h);
          canvas.drawArc(
            Rect.fromCenter(center: c, width: 54, height: 16),
            math.pi * 1.1,
            math.pi * 0.8,
            false,
            ripple,
          );
        }
        final foam = Paint()
          ..color = Palette.foam.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 5; i++) {
          final c = Offset(
            w * (0.1 + random.nextDouble() * 0.8),
            h * (i + 0.5) / 5,
          );
          canvas.drawLine(
            c,
            c.translate(26 + random.nextDouble() * 20, 4),
            foam,
          );
        }
        for (final (x, y, r) in [(0.22, 0.3, 0.05), (0.74, 0.7, 0.06)]) {
          final c = Offset(w * x, h * y);
          canvas.drawArc(
            Rect.fromCircle(center: c, radius: w * r),
            0.4,
            math.pi * 2 - 0.8,
            true,
            Paint()..color = Palette.leaf,
          );
          canvas.drawCircle(
            c.translate(-w * r * 0.2, w * r * 0.1),
            w * r * 0.3,
            Paint()..color = Palette.frosting,
          );
        }
    }
  }

  @override
  bool shouldRepaint(StagePainter old) =>
      old.stage != stage || old.scroll != scroll;
}

/// A traditional d-pad (the full cross), with the direction held down: [dx]
/// and [dy] are each -1, 0, or 1 (both set is a diagonal, two arms down).
class DPadPainter extends CustomPainter {
  DPadPainter({this.dx = 0, this.dy = 0});

  final int dx;
  final int dy;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final arm = s / 3;
    final cross = Path()
      ..addRRect(
        RRect.fromLTRBR(arm, 0, arm * 2, s, Radius.circular(arm * 0.3)),
      )
      ..addRRect(
        RRect.fromLTRBR(0, arm, s, arm * 2, Radius.circular(arm * 0.3)),
      );
    final shadow = Path.combine(PathOperation.union, cross, Path());
    canvas.drawPath(
      shadow.shift(Offset(0, s * 0.03)),
      Paint()..color = Palette.ink.withValues(alpha: 0.25),
    );
    canvas.drawPath(
      shadow,
      Paint()..color = Color.lerp(Palette.ink, Palette.cloud, 0.12)!,
    );
    final c = Offset(s / 2, s / 2);
    for (var i = 1; i <= 4; i++) {
      final t = -math.pi / 2 + (i - 1) * math.pi / 2;
      final dir = Offset(math.cos(t), math.sin(t));
      final down = switch (i) {
        1 => dy < 0,
        2 => dx > 0,
        3 => dy > 0,
        _ => dx < 0,
      };
      final center = c + dir * arm;
      if (down) {
        canvas.save();
        canvas.clipPath(shadow);
        canvas.drawRect(
          Rect.fromCircle(center: center, radius: arm * 0.5),
          Paint()..color = Palette.ink,
        );
        canvas.restore();
      }
      final tip = center + dir * arm * 0.28;
      final back = center - dir * arm * 0.18;
      final side = Offset(-dir.dy, dir.dx) * arm * 0.26;
      canvas.drawPath(
        Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(back.dx + side.dx, back.dy + side.dy)
          ..lineTo(back.dx - side.dx, back.dy - side.dy)
          ..close(),
        Paint()..color = down ? Palette.sparkle : Palette.mint,
      );
    }
    canvas.drawCircle(c, arm * 0.2, Paint()..color = Palette.ink);
    canvas.drawPath(
      shadow,
      Paint()
        ..color = Palette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.025,
    );
  }

  @override
  bool shouldRepaint(DPadPainter old) => old.dx != dx || old.dy != dy;
}

class DPad extends StatelessWidget {
  const DPad({super.key, this.size = 150, this.dx = 0, this.dy = 0});

  final double size;
  final int dx;
  final int dy;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: DPadPainter(dx: dx, dy: dy),
  );
}

/// The arcade fire button: big, red, domed; shows an "A" or a fruit.
class FireButton extends StatelessWidget {
  const FireButton({
    super.key,
    this.size = 96,
    this.pressed = false,
    this.child,
  });

  final double size;
  final bool pressed;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _FirePainter(pressed),
      child: Center(
        child: Padding(
          padding: EdgeInsets.only(top: pressed ? size * 0.06 : 0),
          child:
              child ??
              Text(
                'A',
                style: TextStyle(
                  fontSize: size * 0.42,
                  fontWeight: FontWeight.w800,
                  color: Palette.cloud,
                ),
              ),
        ),
      ),
    ),
  );
}

class _FirePainter extends CustomPainter {
  _FirePainter(this.pressed);

  final bool pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    // Housing ring, then the dome (lower when pressed).
    canvas.drawCircle(
      c.translate(0, s * 0.04),
      s * 0.48,
      Paint()..color = Palette.ink.withValues(alpha: 0.25),
    );
    canvas.drawCircle(c, s * 0.48, Paint()..color = Palette.ink);
    final dome = c.translate(0, pressed ? s * 0.03 : -s * 0.02);
    if (!pressed) {
      canvas.drawCircle(
        c.translate(0, s * 0.03),
        s * 0.38,
        Paint()..color = Palette.santaShade,
      );
    }
    canvas.drawCircle(
      dome,
      s * 0.38,
      Paint()..color = pressed ? Palette.santaShade : Palette.santaRed,
    );
    canvas.drawArc(
      Rect.fromCircle(center: dome, radius: s * 0.3),
      math.pi * 1.1,
      math.pi * 0.35,
      false,
      Paint()
        ..color = Palette.cloud.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.05
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_FirePainter old) => old.pressed != pressed;
}

/// The trip back home on the HUD: zoo gate, tree, pond drop, and the island
/// in the middle of the pond; the stages reached so far are filled.
class TripPainter extends CustomPainter {
  TripPainter(this.stage);

  /// The stage Chigüi is in (0 to 3).
  final int stage;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final y = h / 2;
    final dots = Paint()
      ..color = Palette.ink.withValues(alpha: 0.35)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var x = w * 0.1; x < w * 0.9; x += 9) {
      canvas.drawCircle(Offset(x, y), 1.5, dots);
    }
    final icons = [
      Palette.hinokiBand,
      Palette.tree,
      Palette.diving,
      Palette.coinRim,
    ];
    for (var i = 0; i < 4; i++) {
      final c = Offset(w * (0.1 + i * 0.267), y);
      final reached = i <= stage;
      canvas.drawCircle(
        c,
        h * 0.42,
        Paint()..color = reached ? icons[i] : Palette.cloud,
      );
      canvas.drawCircle(
        c,
        h * 0.42,
        Paint()
          ..color = icons[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      final mark = Paint()..color = reached ? Palette.cloud : icons[i];
      switch (i) {
        case 0: // Zoo gate.
          for (final dx in [-h * 0.13, h * 0.13]) {
            canvas.drawRect(
              Rect.fromCenter(
                center: c.translate(dx, h * 0.04),
                width: h * 0.08,
                height: h * 0.34,
              ),
              mark,
            );
          }
          canvas.drawRect(
            Rect.fromCenter(
              center: c.translate(0, -h * 0.13),
              width: h * 0.42,
              height: h * 0.08,
            ),
            mark,
          );
        case 1: // Tree.
          canvas.drawCircle(c.translate(0, -h * 0.06), h * 0.17, mark);
          canvas.drawRect(
            Rect.fromCenter(
              center: c.translate(0, h * 0.16),
              width: h * 0.07,
              height: h * 0.16,
            ),
            mark,
          );
        case 2: // Water drop.
          canvas.drawPath(
            Path()
              ..moveTo(c.dx, c.dy - h * 0.24)
              ..quadraticBezierTo(
                c.dx + h * 0.22,
                c.dy + h * 0.04,
                c.dx,
                c.dy + h * 0.2,
              )
              ..quadraticBezierTo(
                c.dx - h * 0.22,
                c.dy + h * 0.04,
                c.dx,
                c.dy - h * 0.24,
              ),
            mark,
          );
        case 3: // An island with a little palm: home.
          canvas.drawArc(
            Rect.fromCenter(
              center: c.translate(0, h * 0.14),
              width: h * 0.5,
              height: h * 0.3,
            ),
            math.pi,
            math.pi,
            true,
            mark,
          );
          canvas.drawRect(
            Rect.fromCenter(
              center: c.translate(0, -h * 0.04),
              width: h * 0.05,
              height: h * 0.22,
            ),
            mark,
          );
          canvas.drawCircle(c.translate(-h * 0.07, -h * 0.17), h * 0.08, mark);
          canvas.drawCircle(c.translate(h * 0.07, -h * 0.17), h * 0.08, mark);
      }
    }
  }

  @override
  bool shouldRepaint(TripPainter old) => old.stage != stage;
}

/// An "Ouch!" speech burst for a bite (no blood, just a complaint).
class OuchBurst extends StatelessWidget {
  const OuchBurst({super.key, required this.text, this.size = 70});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size * 1.4,
    height: size,
    child: CustomPaint(
      painter: _BurstPainter(),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: size * 0.26,
            fontWeight: FontWeight.w800,
            color: Palette.ink,
          ),
        ),
      ),
    ),
  );
}

class _BurstPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final burst = Path();
    for (var i = 0; i < 16; i++) {
      final t = i * math.pi * 2 / 16;
      final r = i.isEven ? 1.0 : 0.78;
      final p =
          c +
          Offset(
            math.cos(t) * size.width / 2 * r,
            math.sin(t) * size.height / 2 * r,
          );
      i == 0 ? burst.moveTo(p.dx, p.dy) : burst.lineTo(p.dx, p.dy);
    }
    burst.close();
    canvas.drawPath(burst, Paint()..color = Palette.cloud);
    canvas.drawPath(
      burst,
      Paint()
        ..color = Palette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BurstPainter old) => false;
}

/// A boss' health bar (the fruit it still needs) with its name over it.
class BossBar extends StatelessWidget {
  const BossBar({super.key, required this.name, required this.fraction});

  final String name;

  /// 0 to 1: how much of the fruit it needs is still to come.
  final double fraction;

  @override
  Widget build(BuildContext context) => Container(
    height: 24,
    decoration: BoxDecoration(
      color: Palette.ink.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Palette.ink, width: 2.5),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: fraction.clamp(0.0, 1.0),
              heightFactor: 1,
              child: const ColoredBox(color: Palette.santaRed),
            ),
          ),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Palette.cloud,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The menu card's picture (and the dialog's): Chigüi, seen from above,
/// throws an orange at a lion's head.
class EscapeIcon extends StatelessWidget {
  const EscapeIcon({super.key, required this.size, this.locked = false});

  final double size;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final picture = SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: size * 0.12,
            top: size * -0.04,
            child: BeastSprite(Beast.lion, size: size * 0.76),
          ),
          Positioned(
            left: size * 0.4,
            top: size * 0.46,
            child: FruitSprite(kind: FruitKind.orange, size: size * 0.22),
          ),
          Positioned(
            left: size * 0.3,
            top: size * 0.6,
            child: TopCapybara(size: size * 0.42, angle: -math.pi / 2),
          ),
        ],
      ),
    );
    return locked ? LockedPicture(size: size, child: picture) : picture;
  }
}

/// "Back home" medal: Chigüi on a lily pad, with a heart.
class HomeMedalIcon extends StatelessWidget {
  const HomeMedalIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(size: Size.square(size), painter: _PondPainter()),
        TopCapybara(size: size * 0.5, angle: -math.pi / 2),
      ],
    ),
  );
}

class _PondPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, w * 0.48, Paint()..color = Palette.bathWater);
    canvas.drawCircle(
      c,
      w * 0.48,
      Paint()
        ..color = Palette.diving
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.05,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c.translate(0, w * 0.04), radius: w * 0.3),
      0.5,
      math.pi * 2 - 1.0,
      true,
      Paint()..color = Palette.leaf,
    );
    // A little heart above.
    final r = w * 0.08;
    final top = c.translate(w * 0.27, -w * 0.3);
    canvas.drawPath(
      Path()
        ..moveTo(top.dx, top.dy + r)
        ..cubicTo(
          top.dx - r * 1.6,
          top.dy,
          top.dx - r,
          top.dy - r * 1.2,
          top.dx,
          top.dy - r * 0.4,
        )
        ..cubicTo(
          top.dx + r,
          top.dy - r * 1.2,
          top.dx + r * 1.6,
          top.dy,
          top.dx,
          top.dy + r,
        ),
      Paint()..color = Palette.headphones,
    );
  }

  @override
  bool shouldRepaint(_PondPainter old) => false;
}

/// "Golden aim" medal: a target with an orange in the bullseye.
class GoldenAimIcon extends StatelessWidget {
  const GoldenAimIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(size: Size.square(size), painter: _TargetPainter()),
        FruitSprite(kind: FruitKind.orange, size: size * 0.36),
      ],
    ),
  );
}

class _TargetPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final colors = [
      Palette.santaRed,
      Palette.cloud,
      Palette.santaRed,
      Palette.cloud,
    ];
    for (var i = 0; i < colors.length; i++) {
      canvas.drawCircle(
        c,
        size.width * 0.48 * (1 - i * 0.22),
        Paint()..color = colors[i],
      );
    }
    canvas.drawCircle(
      c,
      size.width * 0.48,
      Paint()
        ..color = Palette.furOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.04,
    );
  }

  @override
  bool shouldRepaint(_TargetPainter old) => false;
}

/// The home spot at the end of the trip: a bank with reeds and flowers and a
/// cosy mat with a heart, drawn in the top [Size.height] of the field.
class HomeSpotPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bank = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.7)
      ..quadraticBezierTo(w * 0.5, h * 1.1, 0, h * 0.7)
      ..close();
    canvas.drawPath(bank, Paint()..color = Palette.grass);
    canvas.drawPath(
      bank,
      Paint()
        ..color = Palette.leaf
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.02,
    );
    // The mat.
    final mat = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.5),
        width: w * 0.5,
        height: h * 0.42,
      ),
      Radius.circular(w * 0.06),
    );
    canvas.drawRRect(mat, Paint()..color = Palette.hinoki);
    canvas.drawRRect(
      mat,
      Paint()
        ..color = Palette.hinokiBand
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.012,
    );
    final r = w * 0.07;
    final c = mat.center;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy + r)
        ..cubicTo(
          c.dx - r * 1.6,
          c.dy,
          c.dx - r,
          c.dy - r * 1.2,
          c.dx,
          c.dy - r * 0.4,
        )
        ..cubicTo(
          c.dx + r,
          c.dy - r * 1.2,
          c.dx + r * 1.6,
          c.dy,
          c.dx,
          c.dy + r,
        ),
      Paint()..color = Palette.headphones,
    );
    // Flowers and reeds at the sides.
    for (final (x, y, color) in [
      (0.08, 0.3, Palette.flower),
      (0.16, 0.55, Palette.frosting),
      (0.9, 0.35, Palette.sparkle),
      (0.83, 0.58, Palette.flower),
    ]) {
      canvas.drawCircle(
        Offset(w * x, h * y),
        w * 0.022,
        Paint()..color = color,
      );
    }
    for (final x in [0.05, 0.12, 0.88, 0.95]) {
      canvas.drawLine(
        Offset(w * x, h * 0.78),
        Offset(w * (x + (x < 0.5 ? 0.02 : -0.02)), h * 0.6),
        Paint()
          ..color = Palette.leaf
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(HomeSpotPainter old) => false;
}
