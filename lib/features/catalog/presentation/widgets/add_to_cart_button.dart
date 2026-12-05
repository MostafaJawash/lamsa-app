import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/widgets/app_messenger.dart';
import 'package:lamsa_app/features/cart/cubit/cart_cubit.dart';
import 'package:lamsa_app/features/cart/data/cart_errors.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/variant_sheet.dart';

/// The round cart button on a card. Always acts from the card itself:
/// - a simple product is added at once;
/// - a variable product loads its detail (cached), then adds its only
///   purchasable variant at once, or opens a sheet to pick one when there
///   are several. Closing the sheet without adding does nothing.
/// Success and failure use the same toasts as the product page's buy bar.
class AddToCartButton extends StatefulWidget {
  const AddToCartButton({required this.product, this.size = standardSize, super.key});

  final ProductCard product;

  /// Diameter. [compactSize] is used by the compact gifts-rail card.
  final double size;

  static const standardSize = 36.0;
  static const compactSize = 30.0;

  @override
  State<AddToCartButton> createState() => _AddToCartButtonState();
}

class _AddToCartButtonState extends State<AddToCartButton> {
  bool _busy = false;

  /// Adds one of [productId] (and [variantId]); toasts the outcome and
  /// returns the error, or null.
  Future<CartError?> _add(int productId, int? variantId) async {
    final router = GoRouter.maybeOf(context);
    final error = await context.read<CartCubit>().add(
      productId: productId,
      variantId: variantId,
      quantity: 1,
      slug: widget.product.slug,
    );
    if (error != null) {
      showToast(error.text);
    } else {
      showToast(
        Strings.toastCartAdded,
        actionLabel: Strings.toastCartAction,
        onAction: router == null ? null : () => router.go(Routes.cart),
      );
    }
    return error;
  }

  Future<void> _onTap() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.product.type != ProductType.variable) {
        await _add(widget.product.id, null);
        return;
      }
      final ProductDetail detail;
      try {
        detail = await context.read<CatalogRepository>().product(
          widget.product.slug,
        );
      } on Object catch (e) {
        showToast(messageOf(e));
        return;
      }
      if (!mounted) return;
      final open = detail.variants
          .where((v) => v.stockStatus != StockStatus.out)
          .toList();
      if (detail.variants.isEmpty) {
        await _add(detail.id, null);
      } else if (open.isEmpty) {
        showToast(Strings.productOut);
      } else if (open.length == 1) {
        await _add(detail.id, open.single.id);
      } else {
        setState(() => _busy = false);
        await showVariantSheet(
          context,
          product: detail,
          onAdd: (variantId) => _add(detail.id, variantId),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return Semantics(
      button: true,
      label: widget.product.type == ProductType.variable
          ? Strings.cardPickVariant
          : Strings.cardAddToCart,
      child: Material(
        color: c.accent,
        shape: const CircleBorder(),
        elevation: 2,
        child: InkWell(
          key: const ValueKey('add-to-cart'),
          customBorder: const CircleBorder(),
          onTap: _busy ? null : _onTap,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Center(
              child: _busy
                  ? SizedBox(
                      width: widget.size * .44,
                      height: widget.size * .44,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.accentInk,
                      ),
                    )
                  : Icon(
                      Icons.add_shopping_cart,
                      size: widget.size * .55,
                      color: c.accentInk,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
