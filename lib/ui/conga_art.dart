// The conga minigame's art, drawn in code: Chigüi and the capybaras in the
// line seen from above, the lawn, stones, hearts, the turn pad, the menu
// icon, and confetti.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'palette.dart';

/// Fur tones for the capybaras in the line (Chigüi uses the first).
enum Coat { chigui, light, dark, golden }

(Color, Color) coatColors(Coat coat) => switch (coat) {
  Coat.chigui => (Palette.fur, Palette.furDark),
  Coat.light => (
    Color.lerp(Palette.fur, Palette.cloud, 0.28)!,
    Color.lerp(Palette.furDark, Palette.cloud, 0.22)!,
  ),
  Coat.dark => (
    Color.lerp(Palette.fur, Palette.furOutline, 0.3)!,
    Color.lerp(Palette.furDark, Palette.furOutline, 0.35)!,
  ),
  Coat.golden => (
    Color.lerp(Palette.fur, Palette.mango, 0.3)!,
    Color.lerp(Palette.furDark, Palette.mango, 0.25)!,
  ),
};

/// `scared`: running away after a bump (legs stretched, speed lines,
/// sweat). `cross`: Chigüi fed up after the third bump (frowning, huffing).
/// `hurt`: nipped in the Capyscape, eyes squeezed shut like > <.
enum TopFace { normal, eating, dizzy, blink, scared, cross, hurt }

/// A capybara seen from above, facing right, filling a square cell:
/// barrel body, boxy head with a broad blunt muzzle, little round ears,
/// eyes on the sides of the head, and short legs peeking out that step in
/// turn ([step] 0 or 1). Chigüi ([leader]) wears the bow tie.
class TopCapybaraPainter extends CustomPainter {
  TopCapybaraPainter({
    this.coat = Coat.chigui,
    this.leader = true,
    this.step = 0,
    this.face = TopFace.normal,
    this.shadow = true,
  });

  final Coat coat;
  final bool leader;
  final int step;
  final TopFace face;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final (furColor, darkColor) = coatColors(coat);
    final fur = Paint()..color = furColor;
    final dark = Paint()..color = darkColor;
    final outline = Paint()
      ..color = Palette.furOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    Offset p(double x, double y) => Offset(w * x, h * y);

    void blob(Rect r, Paint fill) {
      canvas.drawOval(r, fill);
      canvas.drawOval(r, outline);
    }

    if (shadow) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(w * 0.08, h * 0.24, w * 0.98, h * 0.84),
          Radius.circular(w * 0.3),
        ),
        Paint()..color = Palette.ink.withValues(alpha: 0.13),
      );
    }

    // Legs: front-near and back-far step together, then the other pair.
    final running = face == TopFace.scared;
    final a = running ? 0.1 : (step == 0 ? 0.06 : -0.04);
    final b = running ? -0.1 : (step == 0 ? -0.04 : 0.06);
    if (running) _speedLines(canvas, size);
    for (final (x, y) in [
      (0.6 + a, 0.17), // front, top side
      (0.24 + b, 0.17), // back, top side
      (0.6 + (running ? a : b), 0.83), // front, bottom side
      (0.24 + (running ? b : a), 0.83), // back, bottom side
    ]) {
      blob(
        Rect.fromCenter(center: p(x, y), width: w * 0.14, height: h * 0.12),
        dark,
      );
    }

    // Body: a round barrel.
    final body = Rect.fromLTRB(w * 0.06, h * 0.2, w * 0.74, h * 0.8);
    blob(body, fur);
    // A darker back, a few hand-drawn fur strokes.
    canvas.drawOval(
      Rect.fromLTRB(w * 0.14, h * 0.34, w * 0.6, h * 0.66),
      Paint()..color = darkColor.withValues(alpha: 0.35),
    );
    final hair = Paint()
      ..color = darkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;
    for (final (x, y) in [(0.2, 0.42), (0.3, 0.56), (0.42, 0.44)]) {
      canvas.drawArc(
        Rect.fromCenter(center: p(x, y), width: w * 0.08, height: h * 0.08),
        -0.6,
        1.2,
        false,
        hair,
      );
    }

    // Bow tie lying across the shoulders, its wings sticking out at both
    // sides of the neck (the knot hides under the chin).
    if (leader) {
      final ink = Paint()..color = Palette.ink;
      for (final side in [-1.0, 1.0]) {
        // A wing: narrow at the knot, opening into a pinched, rounded end.
        final y = 0.5 + side * 0.33;
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.555, h * (0.5 + side * 0.14))
            ..lineTo(w * 0.505, h * y)
            ..quadraticBezierTo(
              w * 0.555,
              h * (y - side * 0.035),
              w * 0.605,
              h * y,
            )
            ..close(),
          ink,
        );
      }
    }

    // Head: long and boxy, a touch narrower at the muzzle.
    final puff = switch (face) {
      TopFace.eating => 0.05,
      TopFace.cross => 0.04,
      _ => 0.0,
    };
    final head = Path()
      ..moveTo(w * 0.6, h * 0.3)
      ..cubicTo(
        w * 0.72,
        h * (0.26 - puff),
        w * 0.86,
        h * (0.3 - puff),
        w * 0.93,
        h * 0.34,
      )
      ..cubicTo(w * 0.99, h * 0.38, w * 0.99, h * 0.62, w * 0.93, h * 0.66)
      ..cubicTo(
        w * 0.86,
        h * (0.7 + puff),
        w * 0.72,
        h * (0.74 + puff),
        w * 0.6,
        h * 0.7,
      )
      ..cubicTo(w * 0.54, h * 0.62, w * 0.54, h * 0.38, w * 0.6, h * 0.3)
      ..close();
    canvas.drawPath(head, fur);
    // Muzzle patch with two nostrils.
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * 0.81,
        h * 0.37,
        w * 0.965,
        h * 0.63,
        Radius.circular(w * 0.09),
      ),
      Paint()..color = Palette.muzzle,
    );
    for (final y in [0.45, 0.55]) {
      canvas.drawOval(
        Rect.fromCenter(center: p(0.92, y), width: w * 0.035, height: h * 0.05),
        Paint()..color = Palette.ink,
      );
    }
    canvas.drawPath(head, outline);

    // Ears at the back corners of the head.
    for (final y in [0.27, 0.73]) {
      canvas.drawCircle(p(0.64, y), w * 0.06, fur);
      canvas.drawCircle(p(0.64, y), w * 0.06, outline);
      canvas.drawCircle(p(0.64, y), w * 0.028, dark);
    }

    // Blush and eyes on the sides of the head.
    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: p(0.8, 0.5 + side * (0.2 + puff)),
          width: w * 0.08,
          height: h * 0.05,
        ),
        Paint()..color = Palette.blush.withValues(alpha: 0.85),
      );
      final eye = p(0.73, 0.5 + side * 0.15);
      final stroke = Paint()
        ..color = Palette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025
        ..strokeCap = StrokeCap.round;
      switch (face) {
        case TopFace.eating:
          // Happy closed eyes: little arcs bulging outwards.
          canvas.drawArc(
            Rect.fromCircle(center: eye, radius: w * 0.035),
            side < 0 ? math.pi * 1.15 : math.pi * 0.15,
            math.pi * 0.7,
            false,
            stroke,
          );
        case TopFace.blink:
          canvas.drawLine(
            eye.translate(-w * 0.035, 0),
            eye.translate(w * 0.035, 0),
            stroke,
          );
        case TopFace.dizzy:
          final spiral = Path();
          for (var t = 0.0; t < math.pi * 3.5; t += 0.2) {
            final r = w * 0.006 * t;
            final pt = eye + Offset(math.cos(t) * r, math.sin(t) * r);
            t == 0 ? spiral.moveTo(pt.dx, pt.dy) : spiral.lineTo(pt.dx, pt.dy);
          }
          canvas.drawPath(spiral, stroke..strokeWidth = w * 0.014);
        case TopFace.scared:
          // Wide open eyes with tiny pupils.
          canvas.drawCircle(eye, w * 0.042, Paint()..color = Palette.cloud);
          canvas.drawCircle(eye, w * 0.042, stroke..strokeWidth = w * 0.014);
          canvas.drawCircle(eye, w * 0.016, Paint()..color = Palette.ink);
        case TopFace.cross:
          // A frowning brow slanting down towards the muzzle, and a dot eye.
          canvas.drawCircle(eye, w * 0.026, Paint()..color = Palette.ink);
          canvas.drawLine(
            eye + Offset(-w * 0.045, -side * h * 0.035),
            eye + Offset(w * 0.04, -side * h * 0.08),
            stroke..strokeWidth = w * 0.03,
          );
        case TopFace.hurt:
          canvas.drawPath(
            Path()
              ..moveTo(eye.dx - w * 0.035, eye.dy - side * h * 0.03)
              ..lineTo(eye.dx, eye.dy + side * h * 0.005)
              ..lineTo(eye.dx + w * 0.035, eye.dy - side * h * 0.03),
            stroke..strokeJoin = StrokeJoin.round,
          );
        case TopFace.normal:
          canvas.drawCircle(eye, w * 0.032, Paint()..color = Palette.ink);
          canvas.drawCircle(
            eye.translate(w * 0.01, -h * 0.01),
            w * 0.011,
            Paint()..color = Palette.cloud,
          );
      }
    }

    if (face == TopFace.dizzy) _stars(canvas, size);
    if (face == TopFace.scared) _sweat(canvas, size);
    if (face == TopFace.cross) _huff(canvas, size);
  }

  void _speedLines(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final line = Paint()
      ..color = Palette.ink.withValues(alpha: 0.35)
      ..strokeWidth = w * 0.025
      ..strokeCap = StrokeCap.round;
    for (final (y, len) in [(0.32, 0.16), (0.5, 0.22), (0.68, 0.16)]) {
      canvas.drawLine(
        Offset(-w * 0.04, h * y),
        Offset(w * (-0.04 - len), h * y),
        line,
      );
    }
  }

  void _sweat(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    for (final (x, y, s) in [(0.86, 0.12, 1.0), (0.98, 0.22, 0.7)]) {
      final c = Offset(w * x, h * y);
      final r = w * 0.04 * s;
      // A drop flying backwards, its tip pointing to where Chigüi was.
      canvas.drawPath(
        Path()
          ..moveTo(c.dx - r * 2, c.dy)
          ..quadraticBezierTo(c.dx - r * 0.4, c.dy - r * 1.2, c.dx + r, c.dy)
          ..quadraticBezierTo(
            c.dx - r * 0.4,
            c.dy + r * 1.2,
            c.dx - r * 2,
            c.dy,
          )
          ..close(),
        Paint()..color = Palette.sweat,
      );
    }
  }

  /// Two little puffs of steam blown out at the sides of the head.
  void _huff(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..color = Palette.cloud;
    final edge = Paint()
      ..color = Palette.ghostOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.014;
    for (final side in [-1.0, 1.0]) {
      for (final (dx, dy, r) in [
        (0.82, 0.13, 0.05),
        (0.9, 0.07, 0.04),
        (0.75, 0.06, 0.035),
      ]) {
        final c = Offset(w * dx, h * (0.5 + side * (0.5 - dy)));
        canvas.drawCircle(c, w * r, fill);
        canvas.drawCircle(c, w * r, edge);
      }
    }
  }

  void _stars(Canvas canvas, Size size) {
    final w = size.width;
    final ring = Rect.fromCircle(
      center: Offset(w * 0.76, size.height * 0.5),
      radius: w * 0.3,
    );
    canvas.drawOval(
      ring,
      Paint()
        ..color = Palette.sparkle.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.012,
    );
    for (final t in [0.4, 2.5, 4.4]) {
      final c = ring.center + Offset(math.cos(t), math.sin(t)) * w * 0.3;
      paintStar(canvas, c, w * 0.075);
    }
  }

  @override
  bool shouldRepaint(TopCapybaraPainter old) => true;
}

/// A five-pointed star with an outline.
void paintStar(Canvas canvas, Offset c, double r) {
  final star = Path();
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * 0.45;
    final t = -math.pi / 2 + i * math.pi / 5;
    final pt = c + Offset(math.cos(t), math.sin(t)) * rr;
    i == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
  }
  star.close();
  canvas.drawPath(star, Paint()..color = Palette.sparkle);
  canvas.drawPath(
    star,
    Paint()
      ..color = Palette.coinRim
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.18
      ..strokeJoin = StrokeJoin.round,
  );
}

class TopCapybara extends StatelessWidget {
  const TopCapybara({
    super.key,
    required this.size,
    this.coat = Coat.chigui,
    this.leader = true,
    this.step = 0,
    this.face = TopFace.normal,
    this.angle = 0,
  });

  final double size;
  final Coat coat;
  final bool leader;
  final int step;
  final TopFace face;

  /// Radians; 0 faces right.
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: CustomPaint(
      size: Size.square(size),
      painter: TopCapybaraPainter(
        coat: coat,
        leader: leader,
        step: step,
        face: face,
      ),
    ),
  );
}

/// The pond's lawn: a soft checkerboard of [cols] x [rows].
class LawnPainter extends CustomPainter {
  LawnPainter(this.cols, this.rows);

  final int cols;
  final int rows;

  @override
  void paint(Canvas canvas, Size size) {
    // Cells are nearly square: the board stretches to fill the screen.
    final cellWidth = size.width / cols;
    final cellHeight = size.height / rows;
    final cell = math.min(cellWidth, cellHeight);
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(cell * 0.06),
      Radius.circular(cell * 0.6),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(Offset.zero & size, Paint()..color = Palette.grass);
    final light = Paint()
      ..color = Color.lerp(Palette.grass, Palette.cloud, 0.25)!;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        if ((x + y).isEven) {
          canvas.drawRect(
            Rect.fromLTWH(
              x * cellWidth,
              y * cellHeight,
              cellWidth,
              cellHeight,
            ),
            light,
          );
        }
      }
    }
    // A few grass tufts and a flower, hand-drawn.
    final tuft = Paint()
      ..color = Palette.leaf.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * 0.07
      ..strokeCap = StrokeCap.round;
    final random = math.Random(7);
    for (var i = 0; i < cols + rows; i++) {
      final c = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      for (final dx in [-0.12, 0.0, 0.12]) {
        canvas.drawLine(
          c + Offset(dx * cell, 0),
          c + Offset(dx * cell * 1.6, -cell * (dx == 0 ? 0.28 : 0.2)),
          tuft,
        );
      }
    }
    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Palette.leaf
        ..style = PaintingStyle.stroke
        ..strokeWidth = cell * 0.12,
    );
  }

  @override
  bool shouldRepaint(LawnPainter old) => old.cols != cols || old.rows != rows;
}

/// Half a d-pad: only the left and right arms, like an old phone's or
/// console's, with [pressed] -1 (left), 0, or 1 (right).
class TurnPadPainter extends CustomPainter {
  TurnPadPainter({this.pressed = 0});

  final int pressed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final base = Palette.ink;
    final outline = Paint()
      ..color = Palette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.05
      ..strokeJoin = StrokeJoin.round;

    // Drop shadow, then the bar.
    final bar = RRect.fromLTRBR(
      0,
      h * 0.06,
      w,
      h * 0.94,
      Radius.circular(h * 0.22),
    );
    canvas.drawRRect(
      bar.shift(Offset(0, h * 0.06)),
      Paint()..color = Palette.ink.withValues(alpha: 0.25),
    );
    canvas.drawRRect(
      bar,
      Paint()..color = Color.lerp(base, Palette.cloud, 0.12)!,
    );

    for (final side in [-1, 1]) {
      final down = pressed == side;
      final arm = Rect.fromLTRB(
        side < 0 ? 0 : w * 0.5,
        h * 0.06,
        side < 0 ? w * 0.5 : w,
        h * 0.94,
      );
      if (down) {
        canvas.save();
        canvas.clipRRect(bar);
        canvas.drawRect(arm, Paint()..color = base);
        canvas.restore();
      }
      final c = arm.center.translate(side * w * 0.03, down ? h * 0.04 : 0);
      final arrowPaint = Paint()..color = down ? Palette.sparkle : Palette.mint;
      // An arrow that goes up and bends to its side: "turn".
      final s = h * 0.22;
      final stroke = Paint()
        ..color = arrowPaint.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.11
        ..strokeCap = StrokeCap.round;
      final start = c + Offset(-side * s * 0.7, s * 1.2);
      final corner = c + Offset(-side * s * 0.7, -s * 0.1);
      final end = c + Offset(side * s * 0.55, -s * 0.1);
      canvas.drawPath(
        Path()
          ..moveTo(start.dx, start.dy)
          ..lineTo(corner.dx, corner.dy + s * 0.5)
          ..quadraticBezierTo(
            corner.dx,
            corner.dy,
            corner.dx + side * s * 0.5,
            corner.dy,
          )
          ..lineTo(end.dx, end.dy),
        stroke,
      );
      canvas.drawPath(
        Path()
          ..moveTo(end.dx + side * s * 0.75, end.dy)
          ..lineTo(end.dx - side * s * 0.1, end.dy - s * 0.65)
          ..lineTo(end.dx - side * s * 0.1, end.dy + s * 0.65)
          ..close(),
        Paint()..color = arrowPaint.color,
      );
    }
    // Central dimple between the arms.
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.5),
      h * 0.09,
      Paint()..color = base,
    );
    canvas.drawRRect(bar, outline);
  }

  @override
  bool shouldRepaint(TurnPadPainter old) => old.pressed != pressed;
}

class TurnPad extends StatelessWidget {
  const TurnPad({super.key, this.width = 168, this.pressed = 0});

  final double width;
  final int pressed;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * 0.45),
    painter: TurnPadPainter(pressed: pressed),
  );
}

/// The menu card's picture (and the medal's): three capybaras in a curving
/// line, Chigüi in front.
class CongaIcon extends StatelessWidget {
  const CongaIcon({super.key, required this.size, this.locked = false});

  final double size;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final cap = size * 0.46;
    Widget at(double x, double y, double angle, Widget child) => Positioned(
      left: size * x - cap / 2,
      top: size * y - cap / 2,
      child: Transform.rotate(angle: angle, child: child),
    );
    final picture = SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          at(
            0.2,
            0.74,
            -0.5,
            TopCapybara(size: cap, coat: Coat.light, leader: false),
          ),
          at(
            0.42,
            0.56,
            -0.75,
            TopCapybara(size: cap, coat: Coat.golden, leader: false, step: 1),
          ),
          at(0.7, 0.36, -0.45, TopCapybara(size: cap)),
        ],
      ),
    );
    return locked ? LockedPicture(size: size, child: picture) : picture;
  }
}

/// A game's picture greyed out with a padlock over it, for a locked card.
class LockedPicture extends StatelessWidget {
  const LockedPicture({super.key, required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: 0.35,
          child: ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              0.33, 0.59, 0.11, 0, 0, //
              0.33, 0.59, 0.11, 0, 0,
              0.33, 0.59, 0.11, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: child,
          ),
        ),
        CustomPaint(size: Size.square(size * 0.5), painter: PadlockPainter()),
      ],
    ),
  );
}

class PadlockPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final outline = Paint()
      ..color = Palette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeJoin = StrokeJoin.round;
    // Shackle.
    canvas.drawArc(
      Rect.fromLTRB(w * 0.26, w * 0.08, w * 0.74, w * 0.6),
      math.pi,
      math.pi,
      false,
      outline..strokeWidth = w * 0.11,
    );
    canvas.drawLine(
      Offset(w * 0.26, w * 0.34),
      Offset(w * 0.26, w * 0.5),
      outline,
    );
    canvas.drawLine(
      Offset(w * 0.74, w * 0.34),
      Offset(w * 0.74, w * 0.5),
      outline,
    );
    outline.strokeWidth = w * 0.07;
    final body = RRect.fromLTRBR(
      w * 0.12,
      w * 0.44,
      w * 0.88,
      w * 0.96,
      Radius.circular(w * 0.14),
    );
    canvas.drawRRect(body, Paint()..color = Palette.sparkle);
    canvas.drawRRect(body, outline);
    // Keyhole.
    canvas.drawCircle(
      Offset(w * 0.5, w * 0.64),
      w * 0.07,
      Paint()..color = Palette.ink,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * 0.465,
        w * 0.64,
        w * 0.535,
        w * 0.82,
        Radius.circular(w * 0.03),
      ),
      Paint()..color = Palette.ink,
    );
  }

  @override
  bool shouldRepaint(PadlockPainter old) => false;
}

/// Confetti for the "full pond" celebration.
class ConfettiPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(3);
    const colors = [
      Palette.sparkle,
      Palette.melon,
      Palette.beanie,
      Palette.flower,
      Palette.headphones,
    ];
    for (var i = 0; i < 70; i++) {
      final c = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(random.nextDouble() * math.pi);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 14, height: 7),
          const Radius.circular(2),
        ),
        Paint()..color = colors[i % colors.length],
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ConfettiPainter old) => false;
}

/// A stone on the lawn, seen from above: a lumpy grey pebble with a shade,
/// a highlight, and a little crack.
class StonePainter extends CustomPainter {
  StonePainter({this.rolling = false});

  /// Knocked away after a bump: drawn with motion lines.
  final bool rolling;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    Offset p(double x, double y) => Offset(w * x, h * y);
    canvas.drawOval(
      Rect.fromLTRB(w * 0.16, h * 0.3, w * 0.94, h * 0.92),
      Paint()..color = Palette.ink.withValues(alpha: 0.15),
    );
    final stone = Path()
      ..moveTo(w * 0.2, h * 0.5)
      ..cubicTo(w * 0.18, h * 0.26, w * 0.42, h * 0.12, w * 0.6, h * 0.16)
      ..cubicTo(w * 0.8, h * 0.2, w * 0.9, h * 0.38, w * 0.86, h * 0.58)
      ..cubicTo(w * 0.82, h * 0.78, w * 0.6, h * 0.86, w * 0.42, h * 0.82)
      ..cubicTo(w * 0.26, h * 0.78, w * 0.21, h * 0.66, w * 0.2, h * 0.5)
      ..close();
    canvas.drawPath(stone, Paint()..color = Palette.stone);
    canvas.save();
    canvas.clipPath(stone);
    canvas.drawOval(
      Rect.fromLTRB(w * 0.3, h * 0.5, w * 1.0, h * 1.0),
      Paint()..color = Palette.stoneShade,
    );
    canvas.drawOval(
      Rect.fromLTRB(w * 0.32, h * 0.22, w * 0.56, h * 0.36),
      Paint()..color = Palette.cloud.withValues(alpha: 0.45),
    );
    canvas.restore();
    final outline = Paint()
      ..color = Palette.tar.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(stone, outline);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.62, h * 0.3)
        ..lineTo(w * 0.66, h * 0.42)
        ..lineTo(w * 0.6, h * 0.5),
      outline..strokeWidth = w * 0.022,
    );
    if (rolling) {
      final line = Paint()
        ..color = Palette.ink.withValues(alpha: 0.35)
        ..strokeWidth = w * 0.035
        ..strokeCap = StrokeCap.round;
      for (final (y, len) in [(0.35, 0.18), (0.52, 0.26), (0.69, 0.18)]) {
        canvas.drawLine(p(0.08, y), p(0.08 - len, y), line);
      }
    }
  }

  @override
  bool shouldRepaint(StonePainter old) => old.rolling != rolling;
}

class Stone extends StatelessWidget {
  const Stone({super.key, required this.size, this.rolling = false});

  final double size;
  final bool rolling;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: StonePainter(rolling: rolling),
  );
}

/// One of the three tries: a full red heart, or an empty one once used.
class HeartPainter extends CustomPainter {
  HeartPainter({required this.full});

  final bool full;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final heart = Path()
      ..moveTo(w * 0.5, h * 0.88)
      ..cubicTo(w * 0.12, h * 0.62, w * 0.02, h * 0.38, w * 0.14, h * 0.22)
      ..cubicTo(w * 0.27, h * 0.06, w * 0.46, h * 0.12, w * 0.5, h * 0.3)
      ..cubicTo(w * 0.54, h * 0.12, w * 0.73, h * 0.06, w * 0.86, h * 0.22)
      ..cubicTo(w * 0.98, h * 0.38, w * 0.88, h * 0.62, w * 0.5, h * 0.88)
      ..close();
    canvas.drawPath(
      heart,
      Paint()
        ..color = full ? Palette.santaRed : Palette.ink.withValues(alpha: 0.12),
    );
    if (full) {
      canvas.drawOval(
        Rect.fromLTRB(w * 0.2, h * 0.24, w * 0.36, h * 0.38),
        Paint()..color = Palette.cloud.withValues(alpha: 0.6),
      );
    }
    canvas.drawPath(
      heart,
      Paint()
        ..color = full
            ? Palette.furOutline
            : Palette.ink.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.08
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(HeartPainter old) => old.full != full;
}

class Heart extends StatelessWidget {
  const Heart({super.key, required this.size, this.full = true});

  final double size;
  final bool full;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: HeartPainter(full: full),
  );
}

/// A round pause button.
class PauseButton extends StatelessWidget {
  const PauseButton({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      color: Palette.ink,
      shape: BoxShape.circle,
    ),
    child: Icon(Icons.pause, color: Palette.mint, size: size * 0.6),
  );
}
