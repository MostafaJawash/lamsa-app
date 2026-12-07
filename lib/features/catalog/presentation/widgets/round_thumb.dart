import 'package:flutter/material.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';

/// The round thumbnail of the product gallery: a 40 px circle with a thin
/// surface-colored border, or a 2 px accent one when [selected]. Shared so
/// other pickers (the try-on swatches) look the same.
class RoundThumb extends StatelessWidget {
  const RoundThumb({
    required this.child,
    this.selected = false,
    this.size = RoundThumb.diameter,
    super.key,
  });

  static const diameter = 40.0;

  final Widget child;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? c.accent : c.surface,
          width: selected ? 2 : 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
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
