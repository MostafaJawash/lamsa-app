import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Size;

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

/// Where the shade "sticker" sits on the photo: [center] in 0..1 of the photo
/// box, [scale] relative to its default size, [rotation] in radians.
final class StickerPose {
  const StickerPose({
    this.center = const Offset(0.5, 0.5),
    this.scale = 1,
    this.rotation = 0,
  });

  /// The default place of the [n]th stripe: the first in the middle, the next
  /// ones above and below it, so stripes line up side by side without
  /// covering each other. Beyond seven they start a new column.
  factory StickerPose.slot(int n) {
    final row = _rowOffsets[n % _rowOffsets.length];
    final column = n ~/ _rowOffsets.length;
    return StickerPose(
      center: Offset(0.5 + 0.1 * column, 0.5 + _rowGap * row),
    );
  }

  static const _rowOffsets = [0, -1, 1, -2, 2, -3, 3];
  static const _rowGap = 0.13;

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

/// One colored stripe on the photo. [slot] is its default place
/// ([StickerPose.slot]), which "reset" goes back to.
final class Stripe {
  const Stripe({required this.shade, required this.slot, required this.pose});

  Stripe.inSlot(TryOnShade shade, int slot)
      : this(shade: shade, slot: slot, pose: StickerPose.slot(slot));

  final TryOnShade shade;
  final int slot;
  final StickerPose pose;

  Stripe withPose(StickerPose pose) =>
      Stripe(shade: shade, slot: slot, pose: pose);

  Stripe reset() => withPose(StickerPose.slot(slot));

  @override
  bool operator ==(Object other) =>
      other is Stripe &&
      other.shade == shade &&
      other.slot == slot &&
      other.pose == pose;

  @override
  int get hashCode => Object.hash(shade, slot, pose);
}

/// The stripe's size at scale 1, as shares of the photo's width: 36% long and
/// 7% thick (about 5:1), like a swatch stroke.
const stripeHalfLength = 0.18;
const stripeHalfThickness = 0.035;

/// The lowest default slot no stripe uses yet.
int freeSlot(Iterable<Stripe> stripes) {
  final used = {for (final s in stripes) s.slot};
  var n = 0;
  while (used.contains(n)) {
    n++;
  }
  return n;
}

/// Whether [point] (in pixels of a photo box of [size]) is on [pose]'s stripe,
/// with [slop] extra pixels all around since a stripe is thin for a finger.
bool stripeContains(
  StickerPose pose,
  Offset point,
  Size size, {
  double slop = 0,
}) {
  final d = point -
      Offset(pose.center.dx * size.width, pose.center.dy * size.height);
  final cosA = math.cos(-pose.rotation);
  final sinA = math.sin(-pose.rotation);
  final lx = d.dx * cosA - d.dy * sinA;
  final ly = d.dx * sinA + d.dy * cosA;
  return lx.abs() <= stripeHalfLength * size.width * pose.scale + slop &&
      ly.abs() <= stripeHalfThickness * size.width * pose.scale + slop;
}

/// The topmost (last drawn) stripe under [point], or null.
int? stripeAt(
  List<Stripe> stripes,
  Offset point,
  Size size, {
  double slop = 0,
}) {
  for (var i = stripes.length - 1; i >= 0; i--) {
    if (stripeContains(stripes[i].pose, point, size, slop: slop)) return i;
  }
  return null;
}
