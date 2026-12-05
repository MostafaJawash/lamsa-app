import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/money/money_format.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/widgets/app_messenger.dart';
import 'package:lamsa_app/features/cart/cubit/cart_cubit.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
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
  const ProductCardView({required this.product, required this.onTap, super.key});

  /// The image is wider than tall, which is what makes the card shorter.
  static const imageAspect = 1.12;

  /// Space the text block needs under the image (worst case: brand, two-line
  /// name, price, swatches), with a little slack.
  static const textBlock = 128.0;

  /// Height of a card that is [width] wide.
  static double extentFor(double width) => width / imageAspect + textBlock;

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
                    if (!soldOut)
                      PositionedDirectional(
                        bottom: Spacing.sm,
                        end: Spacing.sm,
                        child: AddToCartButton(product: product, onOpen: onTap),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Spacing.sm),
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
                      style: theme.bodyMedium!
                          .copyWith(fontWeight: FontWeight.w600, height: 1.35),
                    ),
                    const SizedBox(height: 4),
                    // One line always: a long sale price scales down rather
                    // than wrapping and pushing the card past its height.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: PriceText(
                        price: product.price,
                        compareAt: product.compareAtPrice,
                        currency: product.currency,
                      ),
                    ),
                    if (product.swatches.isNotEmpty) ...[
                      const SizedBox(height: 6),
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

/// The round cart button on a card. A simple product is added right here
/// (same call and toast as the product page's buy bar); a variable one needs
/// a variant choice, so its button opens the product page instead.
class AddToCartButton extends StatefulWidget {
  const AddToCartButton({required this.product, required this.onOpen, super.key});

  final ProductCard product;
  final VoidCallback onOpen;

  @override
  State<AddToCartButton> createState() => _AddToCartButtonState();
}

class _AddToCartButtonState extends State<AddToCartButton> {
  bool _adding = false;

  bool get _needsChoice => widget.product.type == ProductType.variable;

  Future<void> _add() async {
    if (_needsChoice) {
      widget.onOpen();
      return;
    }
    if (_adding) return;
    setState(() => _adding = true);
    final router = GoRouter.maybeOf(context);
    final error = await context.read<CartCubit>().add(
      productId: widget.product.id,
      quantity: 1,
      slug: widget.product.slug,
    );
    if (mounted) setState(() => _adding = false);
    if (error != null) {
      showToast(error.text);
      return;
    }
    showToast(
      Strings.toastCartAdded,
      actionLabel: Strings.toastCartAction,
      onAction: router == null ? null : () => router.go(Routes.cart),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return Semantics(
      button: true,
      label: _needsChoice ? Strings.cardChooseOptions : Strings.cardAddToCart,
      child: Material(
        color: c.accent,
        shape: const CircleBorder(),
        elevation: 2,
        child: InkWell(
          key: const ValueKey('add-to-cart'),
          customBorder: const CircleBorder(),
          onTap: _adding ? null : _add,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: _adding
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.accentInk,
                      ),
                    )
                  : Icon(
                      _needsChoice
                          ? Icons.chevron_left
                          : Icons.add_shopping_cart,
                      size: 20,
                      color: c.accentInk,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
