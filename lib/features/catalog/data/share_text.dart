import 'package:lamsa_app/core/money/money_format.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/variants.dart';

/// The public page of a product: `<site>/p/<slug>` (lamsa-web's route), or
/// null while there is no site URL yet.
String? productShareUrl(String slug, {required String siteUrl}) {
  final base = siteUrl.trim().replaceAll(RegExp(r'/+$'), '');
  if (base.isEmpty || slug.isEmpty) return null;
  return '$base/p/${Uri.encodeComponent(slug)}';
}

/// What the share sheet carries: name and the price of the selected variant,
/// plus the product link when [siteUrl] is set.
String productShareText(
  ProductDetail product,
  Variant? variant, {
  required String siteUrl,
}) {
  final price = priceView(product, variant);
  final lines = [
    '${product.name} — ${formatAmount(price.current, price.currency)}',
    ?productShareUrl(product.slug, siteUrl: siteUrl),
  ];
  return lines.join('\n');
}

/// Color names worth telling a friend about: the product's colors that can be
/// bought right now, without repeats. Without variants, its swatches when the
/// product is in stock.
List<String> availableColorNames(ProductDetail product) {
  final names = <String>[];
  void add(String n) {
    if (n.trim().isNotEmpty && !names.contains(n)) names.add(n);
  }

  final colorOptions =
      product.variantOptions.where((o) => o.type == OptionType.color);
  if (colorOptions.isEmpty) {
    if (product.inStock) {
      for (final s in product.swatches) {
        add(s.name);
      }
    }
    return names;
  }
  for (final o in colorOptions) {
    for (final v in o.values) {
      final buyable = product.variants.any(
        (x) => x.options[o.key] == v.value && x.stockStatus != StockStatus.out,
      );
      if (buyable) add(v.value);
    }
  }
  return names;
}

/// The description for a message: whitespace collapsed, and cut at a word
/// boundary with "…" when longer than [max] characters. Empty when none.
String shareDescription(String? description, {int max = 300}) {
  final text = (description ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length <= max) return text;
  final cut = text.substring(0, max);
  final space = cut.lastIndexOf(' ');
  final base = space > max ~/ 2 ? cut.substring(0, space) : cut;
  return '${base.trimRight()}…';
}

/// The richer share from the try-on screen (sent with the photo): the plain
/// product line, the colors on offer, the description and the link (each
/// only when there is something to say).
String tryOnShareText(
  ProductDetail product,
  Variant? variant, {
  required String siteUrl,
}) {
  final colors = availableColorNames(product);
  final description = shareDescription(product.description);
  final url = productShareUrl(product.slug, siteUrl: siteUrl);
  final price = priceView(product, variant);
  return [
    '${product.name} — ${formatAmount(price.current, price.currency)}',
    if (colors.isNotEmpty) Strings.shareColors(colors),
    if (description.isNotEmpty) description,
    ?url,
  ].join('\n');
}
