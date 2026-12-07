import 'package:lamsa_app/core/images/image_urls.dart';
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

/// The store's closing lines for a shared message: the tagline, then the
/// website and each social link, every one left out while it is not
/// configured (like lamsa-web's footer).
String shareFooter({
  required String siteUrl,
  String appUrl = '',
  String instagramUrl = '',
  String facebookUrl = '',
}) {
  String clean(String v) => v.trim();
  final site = clean(siteUrl).replaceAll(RegExp(r'/+$'), '');
  return [
    Strings.shareTaglineStore,
    if (site.isNotEmpty) Strings.shareWeb(site),
    if (clean(appUrl).isNotEmpty) Strings.shareApp(clean(appUrl)),
    if (clean(facebookUrl).isNotEmpty)
      Strings.shareFacebook(clean(facebookUrl)),
    if (clean(instagramUrl).isNotEmpty)
      Strings.shareInstagram(clean(instagramUrl)),
  ].join('\n');
}

/// For a gift box: a title line, then one tidy line per product inside it
/// ("• name × 2 (variant)"). Empty for a product that is not a bundle.
String giftBoxContents(ProductDetail product) {
  if (product.items.isEmpty) return '';
  final lines = [
    for (final i in product.items)
      [
        '•',
        i.product.name,
        if (i.quantity > 1) Strings.bundleQuantity(i.quantity),
        if ((i.variantLabel ?? '').trim().isNotEmpty) '(${i.variantLabel!.trim()})',
      ].join(' '),
  ];
  return '${Strings.shareGiftContents}\n${lines.join('\n')}';
}

/// The text of every product share (product page and try-on screen): name
/// and price of the selected variant, the colors that can be bought, the
/// description and the product link (each only when there is something to
/// say), then a blank line and the store [shareFooter].
String productShareText(
  ProductDetail product,
  Variant? variant, {
  required String siteUrl,
  String appUrl = '',
  String instagramUrl = '',
  String facebookUrl = '',
}) {
  final colors = availableColorNames(product);
  final description = shareDescription(product.description);
  final url = productShareUrl(product.slug, siteUrl: siteUrl);
  final price = priceView(product, variant);
  final contents = giftBoxContents(product);
  final body = [
    '${product.name} — ${formatAmount(price.current, price.currency)}',
    if (colors.isNotEmpty) Strings.shareColors(colors),
    if (description.isNotEmpty) description,
    if (contents.isNotEmpty) contents,
    ?url,
  ].join('\n');
  final footer = shareFooter(
    siteUrl: siteUrl,
    appUrl: appUrl,
    instagramUrl: instagramUrl,
    facebookUrl: facebookUrl,
  );
  return '$body\n\n$footer';
}

/// The product's own picture to attach to a share: the first image of the
/// selected variant's gallery (what the shopper is looking at), else the
/// card image; the largest rendition available. Null when it has none.
String? shareImageUrl(ProductDetail product, Variant? variant) {
  String? best(ImageUrls? urls) => urls?.large ?? urls?.medium ?? urls?.thumb;
  for (final image in imagesFor(product, variant)) {
    final url = best(image.urls);
    if (url != null) return url;
  }
  return best(product.image);
}
