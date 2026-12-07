import 'package:lamsa_app/core/money/money_format.dart';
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
