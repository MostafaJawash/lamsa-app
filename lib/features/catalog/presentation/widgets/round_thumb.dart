import 'package:flutter/material.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';

/// The round thumbnail of the product gallery: a [size] px circle with a thin
/// surface-colored border, or a 2 px accent one when [selected]. Shared so
/// other pickers (the try-on swatches) look the same.
///
/// Always a true circle: the box is a fixed square (nothing a parent does can
/// stretch it into a pill), the content is clipped to an oval, and the border
/// is drawn over it.
class RoundThumb extends StatelessWidget {
  const RoundThumb({
    required this.child,
    this.selected = false,
    this.size = RoundThumb.diameter,
    super.key,
  });

  static const diameter = 40.0;

  /// The circle's own box (a test handle: its width always equals its height).
  static const circleKey = ValueKey('round-thumb-circle');

  final Widget child;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return UnconstrainedBox(
      child: SizedBox.square(
        key: circleKey,
        dimension: size,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? c.accent : c.surface,
              width: selected ? 2 : 1.5,
            ),
          ),
          child: ClipOval(child: SizedBox.expand(child: child)),
        ),
      ),
    );
  }
}

/// The translucent pill the gallery's thumbnails sit in.
class ThumbPill extends StatelessWidget {
  const ThumbPill({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.lamsa.surface.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(padding: const EdgeInsets.all(6), child: child),
    );
  }
}
