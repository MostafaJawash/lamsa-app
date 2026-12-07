import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Path, Size;

import 'package:flutter/foundation.dart' show listEquals;

import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';

/// A shade the shopper can try on: its label and `#RRGGBB` hex.
final class TryOnShade {
  const TryOnShade({required this.name, required this.hex});

  final String name;
  final String hex;

  Color get color => parseHex(hex)!;

  @override
  bool operator ==(Object other) =>
      other is TryOnShade && other.name == name && other.hex == hex;

  @override
  int get hashCode => Object.hash(name, hex);
}

/// `#RRGGBB` / `#RGB` to an opaque color; null when malformed.
Color? parseHex(String? hex) {
  var h = (hex ?? '').trim().replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((ch) => '$ch$ch').join();
  final value = h.length == 6 ? int.tryParse(h, radix: 16) : null;
  return value == null ? null : Color(0xFF000000 | value);
}

/// The shade to try for the current selection, or null when the product has
/// no color to try (the button is then hidden). The selected variant's color
/// option wins; products without variants use their first swatch.
TryOnShade? tryOnShade(ProductDetail product, Variant? variant) {
  for (final option in product.variantOptions) {
    if (option.type != OptionType.color) continue;
    final chosen = variant?.options[option.key];
    if (chosen == null) continue;
    for (final v in option.values) {
      if (v.value == chosen && parseHex(v.hex) != null) {
        return TryOnShade(name: v.value, hex: v.hex!);
      }
    }
  }
  if (product.variantOptions.any((o) => o.type == OptionType.color)) {
    return null;
  }
  for (final s in product.swatches) {
    if (parseHex(s.hex) != null) return TryOnShade(name: s.name, hex: s.hex);
  }
  return null;
}

/// Every color of the product the shopper can try, in display order and
/// without repeats: the color option's values with a valid hex, or the
/// swatches when there are no variants. Stock does not matter for trying.
List<TryOnShade> tryOnShades(ProductDetail product) {
  final hasColorOption = product.variantOptions.any(
    (o) => o.type == OptionType.color,
  );
  final shades = <TryOnShade>[];
  void add(String name, String? hex) {
    if (parseHex(hex) == null) return;
    final shade = TryOnShade(name: name, hex: hex!);
    if (!shades.contains(shade)) shades.add(shade);
  }

  if (hasColorOption) {
    for (final o in product.variantOptions) {
      if (o.type != OptionType.color) continue;
      for (final v in o.values) {
        add(v.value, v.hex);
      }
    }
  } else {
    for (final s in product.swatches) {
      add(s.name, s.hex);
    }
  }
  return shades;
}

/// How a stroke sits on the photo: [center] in 0..1 of the photo box,
/// [scale] relative to how it was painted, [rotation] in radians. The
/// shopper changes it with drag, pinch and twist.
final class StickerPose {
  const StickerPose({
    this.center = const Offset(0.5, 0.5),
    this.scale = 1,
    this.rotation = 0,
  });

  static const minScale = 0.3;
  static const maxScale = 4.0;

  final Offset center;
  final double scale;
  final double rotation;

  StickerPose copyWith({Offset? center, double? scale, double? rotation}) =>
      StickerPose(
        center: _clampCenter(center ?? this.center),
        scale: (scale ?? this.scale).clamp(minScale, maxScale),
        rotation: _wrap(rotation ?? this.rotation),
      );

  /// One drag/pinch/twist step against the pose at the gesture start
  /// ([focalDelta] is in 0..1 of the photo box).
  StickerPose gesture({
    required Offset focalDelta,
    required double scaleFactor,
    required double rotationDelta,
  }) =>
      copyWith(
        center: center + focalDelta,
        scale: scale * scaleFactor,
        rotation: rotation + rotationDelta,
      );

  /// Keeps the stroke's center on the photo, so it can never be lost.
  static Offset _clampCenter(Offset o) =>
      Offset(o.dx.clamp(0.0, 1.0), o.dy.clamp(0.0, 1.0));

  static double _wrap(double r) {
    const full = 2 * math.pi;
    final m = r % full;
    return m > math.pi ? m - full : m;
  }

  @override
  bool operator ==(Object other) =>
      other is StickerPose &&
      other.center == center &&
      other.scale == scale &&
      other.rotation == rotation;

  @override
  int get hashCode => Object.hash(center, scale, rotation);
}

// ---------------------------------------------------------------------------
// Freehand strokes
// ---------------------------------------------------------------------------

/// Half the stroke's thickness, as a share of the photo's width (7% thick).
const strokeHalfWidth = 0.035;

/// A drag shorter than this (a share of the photo's width) is a tap, not a
/// stroke.
const minStrokeLength = 0.05;

/// Touch samples closer than this many pixels to the previous one are
/// dropped, which keeps a stroke light and its smoothing steady.
const strokeMinGap = 3.0;

double pathLength(List<Offset> points) {
  var sum = 0.0;
  for (var i = 1; i < points.length; i++) {
    sum += (points[i] - points[i - 1]).distance;
  }
  return sum;
}

/// Turns raw finger samples into a smooth path: close samples dropped, then
/// two rounds of corner cutting (Chaikin) that round off hand tremor while
/// keeping both ends where the finger started and stopped.
List<Offset> smoothStroke(List<Offset> raw, {double minGap = strokeMinGap}) {
  final kept = <Offset>[];
  for (final p in raw) {
    if (kept.isEmpty || (p - kept.last).distance >= minGap) kept.add(p);
  }
  if (raw.length > 1 && kept.length == 1) kept.add(raw.last);
  if (kept.length < 3) return kept;
  if (kept.last != raw.last && (raw.last - kept.last).distance > 0) {
    kept.add(raw.last);
  }
  var pts = kept;
  for (var round = 0; round < 2; round++) {
    final next = <Offset>[pts.first];
    for (var i = 0; i < pts.length - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      next
        ..add(Offset.lerp(a, b, .25)!)
        ..add(Offset.lerp(a, b, .75)!);
    }
    next.add(pts.last);
    pts = next;
  }
  return pts;
}

/// The painted shape of a stroke: a ribbon [halfWidth] each side of [points]
/// that narrows toward both tips (to 45%) and ends in round caps, like a
/// swatch stroke. Drawn once as one filled shape, so it never darkens where
/// it crosses itself.
Path strokeOutline(List<Offset> points, double halfWidth) {
  final n = points.length;
  if (n < 2) return Path();
  final cum = <double>[0];
  for (var i = 1; i < n; i++) {
    cum.add(cum.last + (points[i] - points[i - 1]).distance);
  }
  final total = cum.last;
  double width(int i) {
    final t = total == 0 ? 0.5 : cum[i] / total;
    final edge = (math.min(t, 1 - t) / 0.18).clamp(0.0, 1.0);
    return halfWidth * (0.45 + 0.55 * edge);
  }

  Offset tangent(int i) {
    final d = points[math.min(n - 1, i + 1)] - points[math.max(0, i - 1)];
    return d.distance == 0 ? const Offset(1, 0) : d / d.distance;
  }

  final left = <Offset>[];
  final right = <Offset>[];
  for (var i = 0; i < n; i++) {
    final t = tangent(i);
    final normal = Offset(-t.dy, t.dx);
    left.add(points[i] + normal * width(i));
    right.add(points[i] - normal * width(i));
  }
  // One closed outline: down the left side, around the far tip, back up the
  // right side, around the near tip. The caps are half circles.
  const capSteps = 8;
  List<Offset> cap(Offset c, double r, Offset t, Offset n) => [
        for (var k = 1; k < capSteps; k++)
          c +
              (n * math.cos(math.pi * k / capSteps) +
                      t * math.sin(math.pi * k / capSteps)) *
                  r,
      ];
  final tEnd = tangent(n - 1);
  final tStart = tangent(0);
  final outline = <Offset>[
    ...left,
    ...cap(points[n - 1], width(n - 1), tEnd, Offset(-tEnd.dy, tEnd.dx)),
    ...right.reversed,
    ...cap(points[0], width(0), -tStart, Offset(tStart.dy, -tStart.dx)),
  ];
  final path = Path()..moveTo(outline.first.dx, outline.first.dy);
  for (final p in outline.skip(1)) {
    path.lineTo(p.dx, p.dy);
  }
  return path..close();
}

/// Shortest distance from [p] to the polyline [points].
double distanceToPolyline(Offset p, List<Offset> points) {
  if (points.isEmpty) return double.infinity;
  if (points.length == 1) return (p - points.first).distance;
  var best = double.infinity;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    final t = len2 == 0
        ? 0.0
        : (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2)
            .clamp(0.0, 1.0);
    final d = (p - (a + ab * t)).distance;
    if (d < best) best = d;
  }
  return best;
}

/// The geometry of one stroke, around its own middle and in units of the
/// photo's width, so it does not depend on the photo's size or aspect ratio.
final class StrokeShape {
  StrokeShape(this.points);

  final List<Offset> points;

  /// Built once (drags only change the pose, not the shape).
  late final Path outline = strokeOutline(points, strokeHalfWidth);

  @override
  bool operator ==(Object other) =>
      other is StrokeShape && listEquals(other.points, points);

  @override
  int get hashCode => Object.hashAll(points);
}

/// One colored stroke the shopper painted: its [shade], its [shape], where it
/// is now ([pose]) and where it was painted ([home], for "reset").
final class Stroke {
  const Stroke({
    required this.shade,
    required this.shape,
    required this.pose,
    required this.home,
  });

  /// A stroke from finger samples in pixels of a photo box of [size], or null
  /// when the drag was too short to be a stroke.
  static Stroke? fromPixels(
    TryOnShade shade,
    List<Offset> samples,
    Size size,
  ) {
    final pts = smoothStroke(samples);
    if (pts.length < 2 || pathLength(pts) < minStrokeLength * size.width) {
      return null;
    }
    var minX = pts.first.dx, maxX = minX;
    var minY = pts.first.dy, maxY = minY;
    for (final p in pts) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    final middle = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    final home = Offset(middle.dx / size.width, middle.dy / size.height);
    return Stroke(
      shade: shade,
      shape: StrokeShape([for (final p in pts) (p - middle) / size.width]),
      pose: StickerPose(center: home),
      home: home,
    );
  }

  final TryOnShade shade;
  final StrokeShape shape;
  final StickerPose pose;
  final Offset home;

  Stroke withPose(StickerPose pose) =>
      Stroke(shade: shade, shape: shape, pose: pose, home: home);

  /// Back to where it was painted, at its painted size and angle.
  Stroke reset() => withPose(StickerPose(center: home));

  /// A point of the stroke's shape (units of the photo's width, around its
  /// middle) on the photo box of [size], after the pose.
  Offset toPixels(Offset local, Size size) {
    final k = pose.scale * size.width;
    final c = math.cos(pose.rotation);
    final s = math.sin(pose.rotation);
    final x = local.dx * k;
    final y = local.dy * k;
    return Offset(
      pose.center.dx * size.width + x * c - y * s,
      pose.center.dy * size.height + x * s + y * c,
    );
  }

  /// Where the stroke ends (where the finger lifted).
  Offset endPixels(Size size) => toPixels(shape.points.last, size);

  @override
  bool operator ==(Object other) =>
      other is Stroke &&
      other.shade == shade &&
      other.shape == shape &&
      other.pose == pose &&
      other.home == home;

  @override
  int get hashCode => Object.hash(shade, shape, pose, home);
}

/// Whether [point] (pixels of a photo box of [size]) is on [stroke], with
/// [slop] extra pixels all around since a stroke is thin for a finger.
bool strokeContains(
  Stroke stroke,
  Offset point,
  Size size, {
  double slop = 0,
}) {
  final pose = stroke.pose;
  final d = point -
      Offset(pose.center.dx * size.width, pose.center.dy * size.height);
  final c = math.cos(-pose.rotation);
  final s = math.sin(-pose.rotation);
  final k = pose.scale * size.width;
  final local = Offset((d.dx * c - d.dy * s) / k, (d.dx * s + d.dy * c) / k);
  return distanceToPolyline(local, stroke.shape.points) <=
      strokeHalfWidth + slop / k;
}

/// The topmost (last painted) stroke under [point], or null.
int? strokeAt(
  List<Stroke> strokes,
  Offset point,
  Size size, {
  double slop = 0,
}) {
  for (var i = strokes.length - 1; i >= 0; i--) {
    if (strokeContains(strokes[i], point, size, slop: slop)) return i;
  }
  return null;
}
