import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';

/// Section title with an optional "عرض الكل" action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({required this.title, this.moreLabel, this.onMore, super.key});

  final String title;
  final String? moreLabel;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        Spacing.pageGutter,
        Spacing.xl,
        // With an action, it sits closer to the screen edge than the cards.
        onMore != null && moreLabel != null ? Spacing.xs + 2 : Spacing.pageGutter,
        Spacing.sm,
      ),
      child: Row(
        children: [
          Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
          if (onMore != null && moreLabel != null)
            TextButton(
              onPressed: onMore,
              // No padding on the outer side: the label and arrow sit at the
              // page gutter, as far from the title as the screen allows.
              style: TextButton.styleFrom(
                padding: const EdgeInsetsDirectional.only(start: Spacing.sm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(moreLabel!),
                  const SizedBox(width: Spacing.xs),
                  // Points right (>), away from the label.
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontal rail of product cards.
class ProductRail extends StatelessWidget {
  const ProductRail({
    required this.products,
    this.compact = false,
    super.key,
  });

  final List<ProductCard> products;

  /// The smaller card used only by the home gifts rail.
  final bool compact;

  static const cardWidth = 156.0;
  static const height = 268.0; // 156 wide: image 139 + text block 128

  static const compactCardWidth = 124.0;
  static final compactHeight = compactHeightFor(TextScaler.noScaling);

  /// The compact rail's height at the user's text scale.
  static double compactHeightFor(TextScaler scaler) => ProductCardView.extentFor(
    compactCardWidth,
    compact: true,
    textScaler: scaler,
  ).ceilToDouble();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: compact
          ? compactHeightFor(MediaQuery.textScalerOf(context))
          : height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Spacing.pageGutter),
        itemCount: products.length,
        separatorBuilder: (_, _) => const SizedBox(width: Spacing.md),
        itemBuilder: (context, i) => SizedBox(
          width: compact ? compactCardWidth : cardWidth,
          child: ProductCardView(
            compact: compact,
            product: products[i],
            onTap: () => context.push('${Routes.product}/${Uri.encodeComponent(products[i].slug)}'),
          ),
        ),
      ),
    );
  }
}

/// Placeholder boxes while a rail loads.
class RailSkeleton extends StatelessWidget {
  const RailSkeleton({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: compact
          ? ProductRail.compactHeightFor(MediaQuery.textScalerOf(context))
          : ProductRail.height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: Spacing.pageGutter),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: Spacing.md),
        itemBuilder: (_, _) => SizedBox(
          width: compact ? ProductRail.compactCardWidth : ProductRail.cardWidth,
          child: const SkeletonBox(radius: Radii.xl),
        ),
      ),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({this.height, this.width, this.radius = Radii.lg, super.key});

  final double? height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: context.lamsa.surface2,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// Muted one-line message used by an empty section.
class SectionMessage extends StatelessWidget {
  const SectionMessage(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.pageGutter,
          vertical: Spacing.lg,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Spacing.xl),
          decoration: BoxDecoration(
            color: context.lamsa.surface,
            border: Border.all(color: context.lamsa.line),
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyMedium!
                .copyWith(color: context.lamsa.muted),
          ),
        ),
      );
}
