import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamsa_app/features/catalog/data/banner_link.dart';

/// Which hand-drawn illustration a banner shows when it has no photo.
enum BannerArt {
  /// A gift box with a hanging "٪" tag.
  sale,

  /// A lipstick with sparkles.
  newArrivals,

  /// A plain gift box with sparkles (banners that are neither).
  gift;

  /// The illustration that fits a banner's link.
  static BannerArt forCta(BannerCta cta) => switch (cta) {
    BannerCta.sale => sale,
    BannerCta.newArrivals => newArrivals,
    BannerCta.discover => gift,
  };
}

/// A banner illustration: white line-art with soft fills on the banner's
/// gradient. Vector only, so it is crisp at any size.
class BannerIllustration extends StatelessWidget {
  const BannerIllustration({required this.art, super.key});

  final BannerArt art;

  static const _size = 100.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      child: SizedBox(
        width: _size,
        height: _size,
        child: CustomPaint(painter: _ArtPainter(art)),
      ),
    ),
  );
}

const _rose = Color(0xFFC2185B);
const _blush = Color(0xFFFFD1E0);

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.art);

  final BannerArt art;

  Paint get _line => Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint _fill(Color c, [double a = 1]) =>
      Paint()..color = c.withValues(alpha: a);

  @override
  void paint(Canvas canvas, Size size) {
    switch (art) {
      case BannerArt.sale:
        _giftBox(canvas);
        _tag(canvas);
        _sparkle(canvas, const Offset(15, 22), 6);
        _sparkle(canvas, const Offset(88, 18), 4.5);
      case BannerArt.gift:
        _giftBox(canvas);
        _sparkle(canvas, const Offset(15, 24), 6);
        _sparkle(canvas, const Offset(86, 22), 5);
        _petal(canvas, const Offset(88, 78), .5);
      case BannerArt.newArrivals:
        _lipstick(canvas);
        _sparkle(canvas, const Offset(80, 28), 10);
        _sparkle(canvas, const Offset(20, 42), 6.5);
        _sparkle(canvas, const Offset(84, 68), 4.5);
        _petal(canvas, const Offset(22, 80), -.6);
    }
  }

  void _giftBox(Canvas canvas) {
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTRB(22, 50, 78, 90),
      const Radius.circular(4),
    );
    final lid = RRect.fromRectAndRadius(
      const Rect.fromLTRB(17, 38, 83, 52),
      const Radius.circular(4),
    );
    canvas
      ..drawRRect(body, _fill(Colors.white, .20))
      ..drawRRect(body, _line)
      ..drawRRect(lid, _fill(Colors.white, .32))
      ..drawRRect(lid, _line)
      // Ribbon down the middle.
      ..drawRect(const Rect.fromLTRB(46, 38, 54, 90), _fill(_blush, .9))
      ..drawRect(const Rect.fromLTRB(46, 38, 54, 90), _line..strokeWidth = 1.5);
    // Bow: two loops and a knot.
    final left = Path()
      ..moveTo(50, 38)
      ..cubicTo(32, 12, 16, 28, 50, 38);
    final right = Path()
      ..moveTo(50, 38)
      ..cubicTo(68, 12, 84, 28, 50, 38);
    canvas
      ..drawPath(left, _fill(Colors.white, .26))
      ..drawPath(right, _fill(Colors.white, .26))
      ..drawPath(left, _line)
      ..drawPath(right, _line)
      ..drawCircle(const Offset(50, 37), 3.4, _fill(_blush))
      ..drawCircle(const Offset(50, 37), 3.4, _line..strokeWidth = 1.5);
  }

  /// The hanging "٪" price tag, in front of the box's lower right.
  void _tag(Canvas canvas) {
    canvas
      ..save()
      ..translate(72, 66)
      ..rotate(.22);
    final tag = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-17, -12, 17, 12),
      const Radius.circular(6),
    );
    final mark = Paint()
      ..color = _rose
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawRRect(tag, _fill(Colors.white, .96))
      // String hole and the string up to the box.
      ..drawCircle(const Offset(-11, -6), 1.8, mark..strokeWidth = 1.4)
      ..drawLine(const Offset(-11, -6), const Offset(-16, -22), _line..strokeWidth = 1.5)
      // The percent mark.
      ..drawLine(const Offset(-3, 7), const Offset(8, -7), mark..strokeWidth = 2.2)
      ..drawCircle(const Offset(-4, -3.5), 2.6, mark)
      ..drawCircle(const Offset(9, 3.5), 2.6, mark)
      ..restore();
  }

  void _lipstick(Canvas canvas) {
    final casing = RRect.fromRectAndRadius(
      const Rect.fromLTRB(34, 62, 66, 92),
      const Radius.circular(5),
    );
    final sleeve = RRect.fromRectAndRadius(
      const Rect.fromLTRB(37, 44, 63, 63),
      const Radius.circular(3),
    );
    final bullet = Path()
      ..moveTo(41, 45)
      ..lineTo(41, 30)
      ..lineTo(57, 18)
      ..quadraticBezierTo(60.5, 22, 59, 28)
      ..lineTo(59, 45)
      ..close();
    canvas
      ..drawRRect(casing, _fill(Colors.white, .22))
      ..drawRRect(casing, _line)
      ..drawRRect(sleeve, _fill(Colors.white, .38))
      ..drawRRect(sleeve, _line)
      ..drawPath(bullet, _fill(_blush, .95))
      ..drawPath(bullet, _line..strokeWidth = 1.8)
      // A highlight on the casing and a band line on the sleeve.
      ..drawLine(const Offset(41, 70), const Offset(41, 84), _line..strokeWidth = 1.4)
      ..drawLine(const Offset(37, 54), const Offset(63, 54), _line..strokeWidth = 1.2);
  }

  /// A four-point star.
  void _sparkle(Canvas canvas, Offset c, double r) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, _fill(Colors.white, .92));
  }

  void _petal(Canvas canvas, Offset c, double turn) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(turn * math.pi);
    final p = Path()
      ..moveTo(0, 7)
      ..cubicTo(7, 2, 5, -6, 0, -7)
      ..cubicTo(-5, -6, -7, 2, 0, 7)
      ..close();
    canvas
      ..drawPath(p, _fill(_blush, .75))
      ..restore();
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.art != art;
}
