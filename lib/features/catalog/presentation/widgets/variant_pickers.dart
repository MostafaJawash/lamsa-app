import 'package:flutter/material.dart';
import 'package:lamsa_app/core/money/money_format.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/variants.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';

/// One option row (colors as dots, others as chips) of a variable product.
/// The selection itself belongs to the caller: the product page keeps it in
/// its cubit, the card's sheet in its own state.
class VariantOptionGroup extends StatelessWidget {
  const VariantOptionGroup({
    required this.product,
    required this.option,
    required this.variant,
    required this.onPick,
    super.key,
  });

  final ProductDetail product;
  final VariantOption option;
  final Variant? variant;
  final void Function(String key, String value) onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final theme = Theme.of(context).textTheme;
    final selected = variant?.options[option.key];
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: '${option.label}: ',
              children: [
                TextSpan(
                  text: selected ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            style: theme.bodyMedium,
          ),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.md,
            runSpacing: Spacing.sm,
            children: [
              for (final v in option.values)
                () {
                  final target =
                      variantForValue(product, variant, option.key, v.value);
                  final na = target == null || target.stockStatus == StockStatus.out;
                  final on = selected == v.value;
                  void pick() => onPick(option.key, v.value);
                  if (option.type == OptionType.color) {
                    return Semantics(
                      button: true,
                      selected: on,
                      label: na ? '${v.value} ${Strings.productOutShort}' : v.value,
                      child: Tooltip(
                        message: v.value,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: pick,
                          child: Opacity(
                            opacity: na ? .4 : 1,
                            child: Container(
                              width: 40,
                              height: 40,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: on ? c.accent : c.line,
                                  width: on ? 2 : 1,
                                ),
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: hexColor(v.hex),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  return Opacity(
                    opacity: na ? .5 : 1,
                    child: ChoiceChip(
                      selected: on,
                      onSelected: (_) => pick(),
                      label: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(v.value, textDirection: TextDirection.ltr),
                          if (target != null)
                            Text(
                              na
                                  ? Strings.productOutShort
                                  : formatAmount(
                                      target.currentPrice,
                                      target.currency,
                                    ),
                              style: theme.labelSmall!.copyWith(color: c.muted),
                            ),
                        ],
                      ),
                    ),
                  );
                }(),
            ],
          ),
        ],
      ),
    );
  }
}

/// Availability text. The exact stock is never shown, except the backend's
/// own "low stock" count.
class StockLine extends StatelessWidget {
  const StockLine({required this.stock, super.key});

  final StockView stock;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final (text, color) = switch (stock.status) {
      StockStatus.out => (Strings.productOut, c.danger),
      StockStatus.low when stock.left != null =>
        (Strings.productLow(stock.left!), c.warn),
      StockStatus.low => (Strings.productInStock, c.warn),
      StockStatus.inStock => (Strings.productInStock, c.ok),
    };
    return Row(
      children: [
        Icon(Icons.circle, size: 10, color: color),
        const SizedBox(width: Spacing.sm),
        Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleSmall!
              .copyWith(color: color),
        ),
      ],
    );
  }
}
