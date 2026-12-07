import 'package:flutter/material.dart';

/// The share icon: a rounded box open at the top right, with a curved arrow
/// leaving it to the right. Drawn here because the Material set has no icon
/// of this shape. Takes its size and color from the surrounding [IconTheme],
/// like an [Icon] does (so it works inside an [IconButton]).
class ShareIcon extends StatelessWidget {
  const ShareIcon({this.size, this.color, super.key});

  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    return Semantics(
      image: true,
      child: SizedBox.square(
        dimension: s,
        child: CustomPaint(
          painter: SharePainter(color ?? theme.color ?? Colors.black),
        ),
      ),
    );
  }
}

/// Paints the icon on a 24 x 24 grid scaled to the box.
class SharePainter extends CustomPainter {
  const SharePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;

    // The box: top edge (cut short), left side, bottom, and a short right
    // stub, with rounded corners.
    final box = Path()
      ..moveTo(10, 5.5)
      ..lineTo(7, 5.5)
      ..quadraticBezierTo(3.5, 5.5, 3.5, 9)
      ..lineTo(3.5, 18)
      ..quadraticBezierTo(3.5, 21.5, 7, 21.5)
      ..lineTo(17, 21.5)
      ..quadraticBezierTo(20.5, 21.5, 20.5, 18)
      ..lineTo(20.5, 15.5);
    canvas.drawPath(
      box,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // The arrow: a head pointing right and a curved tail rising from the
    // lower left.
    final arrow = Path()
      ..moveTo(14.5, 2.5)
      ..lineTo(23, 8.75)
      ..lineTo(14.5, 15)
      ..lineTo(14.5, 11.8)
      ..cubicTo(11, 11.8, 8.8, 13.6, 8.2, 17.2)
      ..lineTo(5.2, 16.4)
      ..cubicTo(5.6, 10.6, 9.4, 6, 14.5, 5.8)
      ..close();
    canvas.drawPath(arrow, paint..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(SharePainter old) => old.color != color;
}
