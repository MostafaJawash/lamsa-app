import 'dart:math' as math;
import 'dart:ui' show Color, Offset;

import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';

/// A shade the shopper can try on: its label and `#RRGGBB` hex.
final class TryOnShade {
  const TryOnShade({required this.name, required this.hex});

  final String name;
  final String hex;

  Color get color => parseHex(hex)!;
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

/// Where the shade "sticker" sits on the photo: [center] in 0..1 of the photo
/// box, [scale] relative to its default size, [rotation] in radians.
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

  /// Keeps the sticker's center on the photo, so it can never be lost.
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
