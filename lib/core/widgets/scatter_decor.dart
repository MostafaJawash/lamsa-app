import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Decorative, non-interactive pattern of petals, leaves, thin heart outlines
/// and beauty doodles (lips, eyes, a one-line face profile). Shapes sit on a
/// staggered brick grid with a little seeded jitter, so the result looks
/// scattered but even and tidy, and is identical on every build. It never
/// takes taps and has no semantics.
class ScatterDecor extends StatelessWidget {
  const ScatterDecor({
    required this.color,
    required this.opacity,
    this.seed = 7,
    this.cell = 44,
    super.key,
  }) : assert(opacity <= maxOpacity, 'keep the layer subtle');

  /// Upper bound so the layer can never compete with content.
  static const maxOpacity = .12;

  final Color color;
  final double opacity;
  final int seed;

  /// Spacing between shapes (grid pitch), in logical pixels.
  final double cell;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: ScatterPainter(color.withValues(alpha: opacity), seed, cell),
          size: Size.infinite,
        ),
      ),
    ),
  );
}

enum DecorShape { petal, leaf, heart, lips, eye, face }

/// Paints the pattern. Public so tests can inspect the layout.
class ScatterPainter extends CustomPainter {
  ScatterPainter(this.color, this.seed, this.cell);

  final Color color;
  final int seed;
  final double cell;

  /// Where each shape goes in a [size] area: centre, shape and rotation.
  /// Deterministic for a given seed, cell and size.
  static List<({Offset at, DecorShape shape, double angle, double scale})>
  layout(Size size, int seed, double cell) {
    final out = <({Offset at, DecorShape shape, double angle, double scale})>[];
    if (size.isEmpty || !size.isFinite || cell <= 0) return out;
    final rnd = math.Random(seed);
    final rows = (size.height / cell).ceil() + 1;
    final cols = (size.width / cell).ceil() + 2;
    for (var r = 0; r < rows; r++) {
      for (var c = -1; c < cols; c++) {
        // Draw the same numbers for every cell so a resize keeps the look.
        final jx = (rnd.nextDouble() - .5) * .3;
        final jy = (rnd.nextDouble() - .5) * .3;
        final tilt = rnd.nextDouble() * 2 - 1;
        final grow = rnd.nextDouble();
        // Cycle shapes so no two neighbours match (+2 sideways, +3 down).
        final shape = DecorShape
            .values[(r * 3 + (c + 1) * 2 + seed) % DecorShape.values.length];
        final stagger = r.isOdd ? .5 : 0.0;
        final at = Offset((c + .5 + stagger + jx) * cell, (r + .5 + jy) * cell);
        if (at.dx < -cell || at.dx > size.width + cell) continue;
        final upright =
            shape == DecorShape.lips ||
            shape == DecorShape.eye ||
            shape == DecorShape.face;
        out.add((
          at: at,
          shape: shape,
          // Doodles stay near upright; petals and leaves fall at any angle.
          angle: upright ? tilt * .38 : tilt * math.pi,
          scale: (cell / 44) * (.92 + grow * .18),
        ));
      }
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final s in layout(size, seed, cell)) {
      canvas
        ..save()
        ..translate(s.at.dx, s.at.dy)
        ..rotate(s.angle)
        ..scale(s.scale);
      switch (s.shape) {
        case DecorShape.petal:
          canvas.drawPath(_petal(), fill);
        case DecorShape.leaf:
          canvas
            ..drawPath(_leaf(), line)
            ..drawLine(const Offset(0, -8), const Offset(0, 8), line);
        case DecorShape.heart:
          canvas.drawPath(_heart(), line);
        case DecorShape.lips:
          canvas
            ..drawPath(_lips(), line)
            ..drawPath(_lipsLine(), line);
        case DecorShape.eye:
          canvas
            ..drawPath(_eye(), line)
            ..drawCircle(Offset.zero, 2.6, line)
            ..drawPath(_lashes(), line);
        case DecorShape.face:
          canvas
            ..drawPath(_face(), line)
            ..drawPath(_hair(), line);
      }
      canvas.restore();
    }
  }

  // ~14 px teardrop.
  static Path _petal() => Path()
    ..moveTo(0, 8)
    ..cubicTo(8, 2, 6, -7, 0, -8)
    ..cubicTo(-6, -7, -8, 2, 0, 8)
    ..close();

  // ~16 px lens.
  static Path _leaf() => Path()
    ..moveTo(0, 8)
    ..quadraticBezierTo(8, 0, 0, -8)
    ..quadraticBezierTo(-8, 0, 0, 8)
    ..close();

  // ~14 px heart outline.
  static Path _heart() => Path()
    ..moveTo(0, 6)
    ..cubicTo(-9, -1, -5, -8, 0, -3)
    ..cubicTo(5, -8, 9, -1, 0, 6)
    ..close();

  // Lips: cupid's bow on top, full lower lip.
  static Path _lips() => Path()
    ..moveTo(-9, 0)
    ..cubicTo(-6, -5, -2.5, -6, 0, -3)
    ..cubicTo(2.5, -6, 6, -5, 9, 0)
    ..cubicTo(5, 6.5, -5, 6.5, -9, 0)
    ..close();

  static Path _lipsLine() => Path()
    ..moveTo(-9, 0)
    ..quadraticBezierTo(0, 2, 9, 0);

  // Eye: almond outline (iris and lashes are drawn separately).
  static Path _eye() => Path()
    ..moveTo(-10, 1)
    ..quadraticBezierTo(0, -8, 10, 1)
    ..quadraticBezierTo(0, 8, -10, 1)
    ..close();

  static Path _lashes() => Path()
    ..moveTo(-5, -3.2)
    ..lineTo(-6.8, -6)
    ..moveTo(0, -4.4)
    ..lineTo(0, -7.6)
    ..moveTo(5, -3.2)
    ..lineTo(6.8, -6);

  // Face: a single-line profile (forehead, nose, lips, chin, neck).
  static Path _face() => Path()
    ..moveTo(1, -10)
    ..cubicTo(-4, -9, -5, -5, -4.5, -3)
    ..lineTo(-7.5, 1.5)
    ..lineTo(-4.5, 2.5)
    ..lineTo(-5.5, 4)
    ..lineTo(-4.5, 5)
    ..cubicTo(-5.5, 7, -3, 9, 0, 8.5)
    ..cubicTo(3, 8, 4, 6, 4, 3)
    ..moveTo(1, 8.5)
    ..lineTo(1, 11);

  // A hair swoop framing the profile.
  static Path _hair() => Path()
    ..moveTo(1, -10)
    ..cubicTo(8, -10, 11, -2, 7, 6);

  @override
  bool shouldRepaint(ScatterPainter old) =>
      old.color != color || old.seed != seed || old.cell != cell;
}
