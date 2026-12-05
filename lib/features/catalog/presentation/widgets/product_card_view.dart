import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamsa_app/core/money/money_format.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/add_to_cart_button.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/catalog_art.dart';
import 'package:lamsa_app/features/favorites/presentation/favorite_button.dart';

/// Price with the struck-through regular price when on sale. Currencies are
/// shown as the backend sent them: nothing is converted or summed.
class PriceText extends StatelessWidget {
  const PriceText({
    required this.price,
    required this.currency,
    this.compareAt,
    this.large = false,
    super.key,
  });

  final String price;
  final String? compareAt;
  final String currency;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final theme = Theme.of(context).textTheme;
    final nowStyle = (large ? theme.titleLarge : theme.titleSmall)!.copyWith(
      color: compareAt != null ? c.accent : c.ink,
      fontWeight: FontWeight.w700,
    );
    return Wrap(
      spacing: Spacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (compareAt != null)
          Text(
            formatAmount(compareAt!, currency),
            style: theme.bodySmall!.copyWith(
              color: c.muted,
              decoration: TextDecoration.lineThrough,
            ),
          ),
        Text(formatAmount(price, currency), style: nowStyle),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.background, this.foreground);

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Text(
        text,
        style: Theme.of(context)
            .textTheme
            .labelSmall!
            .copyWith(color: foreground, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// "−25٪" badge, isolated so the sign stays in front of the number.
class DiscountBadge extends StatelessWidget {
  const DiscountBadge(this.percent, {super.key});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: _Badge(Strings.discountBadge(percent), c.danger, c.accentInk),
    );
  }
}

/// Catalog card used by grids and rails. Sold-out products are dimmed with a
/// "نفدت الكمية" badge. The heart is visible but not built yet (snackbar).
class ProductCardView extends StatelessWidget {
  const ProductCardView({
    required this.product,
    required this.onTap,
    this.compact = false,
    super.key,
  });

  /// The image is wider than tall, which is what makes the card shorter.
  static const imageAspect = 1.12;

  /// Space the text block needs under the image (worst case: brand, two-line
  /// name, price, swatches), with a little slack.
  static const textBlock = 128.0;

  /// Text block of the [compact] card at 1x text (smaller type, same worst
  /// case: brand, two-line name, price + swatches beside the cart button).
  /// Measured: the worst case needs 92 px, plus 2 px of slack.
  static const compactTextBlock = 94.0;

  /// Part of the compact block that does not scale with text (padding, the
  /// cart button row, gaps); the rest, [compactTextBlock] minus this, is text.
  static const _compactFixed = 42.0;

  /// Height of a card that is [width] wide.
  ///
  /// The [compact] card's text block grows with the user's [textScaler] (never
  /// below 1x), so a larger system font cannot overflow it. The standard card
  /// keeps its fixed block.
  static double extentFor(
    double width, {
    bool compact = false,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final block = compact
        ? _compactFixed +
              (compactTextBlock - _compactFixed) *
                  math.max(1.0, textScaler.scale(1))
        : textBlock;
    return width / imageAspect + block;
  }

  /// How far the price of a swatch-less card is raised above the bottom of
  /// the cart button's row.
  static double priceLift(bool compact) => compact ? 5 : 6;

  /// A smaller card for dense rails (the home gifts rail). The shared card
  /// everywhere else keeps its default size.
  final bool compact;

  final ProductCard product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final theme = Theme.of(context).textTheme;
    final soldOut = !product.inStock;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Opacity(
          opacity: soldOut ? .6 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: imageAspect,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CatalogImage(urls: product.image),
                    PositionedDirectional(
                      top: Spacing.sm,
                      start: Spacing.sm,
                      child: Wrap(
                        direction: Axis.vertical,
                        spacing: 4,
                        children: [
                          if (product.isNew)
                            _Badge(Strings.cardNew, c.ink, c.surface),
                          if (product.discountPercent != null &&
                              product.discountPercent! > 0)
                            DiscountBadge(product.discountPercent!),
                          if (soldOut)
                            _Badge(Strings.cardSoldOut, c.muted, c.surface),
                        ],
                      ),
                    ),
                    PositionedDirectional(
                      top: 0,
                      end: 0,
                      child: FavoriteButton(
                        productId: product.id,
                        slug: product.slug,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(compact ? 6 : Spacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (product.brand != null)
                        Text(
                          product.brand!.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.labelSmall!.copyWith(color: c.muted),
                        ),
                      Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: (compact ? theme.bodySmall! : theme.bodyMedium!)
                            .copyWith(fontWeight: FontWeight.w600, height: 1.35),
                      ),
                      // Any slack sits here, between the name and the price,
                      // never under the price.
                      const Spacer(),
                      // Price (and swatches) at the start, the cart button at
                      // the end, both pinned to the card's bottom edge.
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // One line always: a long sale price scales
                                // down rather than wrapping and pushing the
                                // card past its height.
                                Padding(
                                  // Lifted a little so the price is not level
                                  // with the cart button. With swatches the
                                  // price already sits above them, so only
                                  // swatch-less cards are lifted (this also
                                  // keeps the worst-case height unchanged).
                                  padding: EdgeInsets.only(
                                    bottom: product.swatches.isEmpty
                                        ? priceLift(compact)
                                        : 0,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: PriceText(
                                      price: product.price,
                                      compareAt: product.compareAtPrice,
                                      currency: product.currency,
                                    ),
                                  ),
                                ),
                                if (product.swatches.isNotEmpty) ...[
                                  SizedBox(height: compact ? 4 : 6),
                                  Semantics(
                                    label: Strings.cardColors,
                                    child: Wrap(
                                      spacing: 4,
                                      children: [
                                        for (final s in product.swatches)
                                          Tooltip(
                                            message: s.name,
                                            child: _Dot(hexColor(s.hex), size: 12),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!soldOut) ...[
                            const SizedBox(width: Spacing.xs),
                            AddToCartButton(
                              product: product,
                              size: compact
                                  ? AddToCartButton.compactSize
                                  : AddToCartButton.standardSize,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color, {required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: context.lamsa.line),
        ),
      );
}

/// `#RRGGBB` / `#RGB` to a color; neutral grey when malformed.
Color hexColor(String? hex) {
  var h = (hex ?? '').replaceFirst('#', '').trim();
  if (h.length == 3) h = h.split('').map((ch) => '$ch$ch').join();
  final value = h.length == 6 ? int.tryParse(h, radix: 16) : null;
  return value == null ? const Color(0xFFCCCCCC) : Color(0xFF000000 | value);
}
