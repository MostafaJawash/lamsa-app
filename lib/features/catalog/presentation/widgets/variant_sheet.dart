import 'package:flutter/material.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/features/cart/data/cart_errors.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/variants.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/variant_pickers.dart';

/// Lets the shopper pick a variant of [product] from a card, then adds it
/// with [onAdd]. Completes when the sheet closes; dismissing it adds nothing.
Future<void> showVariantSheet(
  BuildContext context, {
  required ProductDetail product,
  required Future<CartError?> Function(int variantId) onAdd,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => VariantSheet(product: product, onAdd: onAdd),
);

/// The picker: the same option rows, price and stock line as the product
/// page (shared widgets and the same selection rules), plus an add button.
class VariantSheet extends StatefulWidget {
  const VariantSheet({required this.product, required this.onAdd, super.key});

  final ProductDetail product;
  final Future<CartError?> Function(int variantId) onAdd;

  @override
  State<VariantSheet> createState() => _VariantSheetState();
}

class _VariantSheetState extends State<VariantSheet> {
  late int? _variantId = defaultVariantId(widget.product);
  bool _adding = false;
  String? _error;

  Variant? get _variant => findVariant(widget.product, _variantId);

  void _pick(String key, String value) {
    final next = pickVariant(widget.product, _variant, key, value);
    setState(() {
      _variantId = next?.id ?? _variantId;
      _error = null;
    });
  }

  Future<void> _add() async {
    final id = _variantId;
    if (id == null || _adding) return;
    setState(() {
      _adding = true;
      _error = null;
    });
    final error = await widget.onAdd(id);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _adding = false;
        _error = error.text;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final product = widget.product;
    final variant = _variant;
    final price = priceView(product, variant);
    final stock = stockView(product, variant);
    final out = stock.status == StockStatus.out;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Spacing.pageGutter,
          0,
          Spacing.pageGutter,
          Spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(product.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: Spacing.sm),
            PriceText(
              price: price.current,
              compareAt: price.regular,
              currency: price.currency,
            ),
            for (final option in product.variantOptions)
              VariantOptionGroup(
                product: product,
                option: option,
                variant: variant,
                onPick: _pick,
              ),
            const SizedBox(height: Spacing.md),
            StockLine(stock: stock),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: Spacing.sm),
                child: Text(
                  _error!,
                  key: const ValueKey('variant-error'),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall!
                      .copyWith(color: c.danger),
                ),
              ),
            const SizedBox(height: Spacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('variant-add'),
                onPressed: out || _adding || variant == null ? null : _add,
                child: _adding
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : Text(out ? Strings.productOut : Strings.productAddToCart),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
