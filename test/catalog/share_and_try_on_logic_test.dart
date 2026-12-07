import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/money/money_format.dart';
import 'package:lamsa_app/core/network/app_env.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/share_text.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';

ProductDetail product({
  String slug = 'lipstick',
  List<VariantOption> options = const [],
  List<Variant> variants = const [],
  List<Swatch> swatches = const [],
}) =>
    ProductDetail(
      id: 1,
      slug: slug,
      name: 'أحمر شفاه',
      type: options.isEmpty ? ProductType.simple : ProductType.variable,
      currency: 'SYP',
      price: '20000.00',
      swatches: swatches,
      variantOptions: options,
      variants: variants,
    );

Variant variant(int id, String color, {String price = '45000.00'}) => Variant(
      id: id,
      options: {'color': color},
      currency: 'SYP',
      price: price,
      currentPrice: price,
      stockStatus: StockStatus.inStock,
    );

const colorOption = VariantOption(
  key: 'color',
  label: 'اللون',
  type: OptionType.color,
  values: [
    OptionValue(value: 'وردي', hex: '#FF99AA'),
    OptionValue(value: 'أحمر', hex: '#CC0000'),
    OptionValue(value: 'بدون', hex: 'oops'),
    OptionValue(value: 'ثلاثي', hex: '#0F0'),
  ],
);

void main() {
  group('productShareUrl', () {
    test('is <site>/p/<slug>', () {
      expect(
        productShareUrl('lipstick', siteUrl: 'https://lamsa.example'),
        'https://lamsa.example/p/lipstick',
      );
    });

    test('trailing slashes and spaces on the site do not double up', () {
      expect(
        productShareUrl('a', siteUrl: ' https://lamsa.example// '),
        'https://lamsa.example/p/a',
      );
    });

    test('the slug is encoded', () {
      expect(
        productShareUrl('عطر ورد', siteUrl: 'https://x.y'),
        'https://x.y/p/${Uri.encodeComponent('عطر ورد')}',
      );
    });

    test('no site URL (not set yet) or no slug: no link', () {
      expect(productShareUrl('a', siteUrl: ''), isNull);
      expect(productShareUrl('a', siteUrl: '  '), isNull);
      expect(productShareUrl('', siteUrl: 'https://x.y'), isNull);
    });

    test('until real links are configured the app uses placeholders', () {
      expect(AppEnv.siteUrl, AppEnv.placeholderSiteUrl);
      expect(AppEnv.appUrl, AppEnv.placeholderAppUrl);
      expect(AppEnv.instagramUrl, AppEnv.placeholderInstagramUrl);
      expect(AppEnv.facebookUrl, AppEnv.placeholderFacebookUrl);
    });
  });

  group('productShareText (name, price, link, footer)', () {
    const tagline = Strings.shareTaglineStore;

    test('nothing configured: name and price, then just the tagline', () {
      final text = productShareText(product(), null, siteUrl: '');
      expect(
        text,
        'أحمر شفاه — ${formatAmount('20000.00', 'SYP')}\n\n$tagline',
      );
      expect(text.contains('http'), isFalse);
    });

    test('with a site URL: the product link in the body, the site in the footer',
        () {
      final text = productShareText(
        product(),
        null,
        siteUrl: 'https://lamsa.example',
      );
      final parts = text.split('\n\n');
      expect(parts, hasLength(2));
      final body = parts.first.split('\n');
      expect(body.first, startsWith('أحمر شفاه — '));
      expect(body.first, contains('20,000'));
      expect(body.last, 'https://lamsa.example/p/lipstick');
      expect(parts.last, '$tagline\n${Strings.shareWeb('https://lamsa.example')}');
    });

    test("uses the selected variant's price", () {
      final p = product(
        options: const [colorOption],
        variants: [variant(1, 'وردي'), variant(2, 'أحمر', price: '99000.00')],
      );
      expect(productShareText(p, p.variants[1], siteUrl: ''), contains('99,000'));
      expect(productShareText(p, p.variants[0], siteUrl: ''), contains('45,000'));
    });
  });

  group('parseHex', () {
    test('6 and 3 digit forms, with or without #', () {
      expect(parseHex('#FF99AA'), const Color(0xFFFF99AA));
      expect(parseHex('ff99aa'), const Color(0xFFFF99AA));
      expect(parseHex('#0F0'), const Color(0xFF00FF00));
    });

    test('malformed or missing is null', () {
      expect(parseHex(null), isNull);
      expect(parseHex(''), isNull);
      expect(parseHex('#12'), isNull);
      expect(parseHex('#GGGGGG'), isNull);
    });
  });

  group('tryOnShade', () {
    final p = product(
      options: const [colorOption],
      variants: [variant(1, 'وردي'), variant(2, 'أحمر'), variant(3, 'بدون')],
    );

    test('follows the selected variant\'s color', () {
      expect(tryOnShade(p, p.variants[0])!.hex, '#FF99AA');
      expect(tryOnShade(p, p.variants[0])!.name, 'وردي');
      expect(tryOnShade(p, p.variants[1])!.color, const Color(0xFFCC0000));
    });

    test('a color with a malformed hex has nothing to try', () {
      expect(tryOnShade(p, p.variants[2]), isNull);
    });

    test('no selected variant on a color product: nothing to try', () {
      expect(tryOnShade(p, null), isNull);
    });

    test('a non-color option (size) never offers try-on', () {
      final size = product(
        options: const [
          VariantOption(
            key: 'size',
            label: 'الحجم',
            type: OptionType.select,
            values: [OptionValue(value: '50', hex: '#112233')],
          ),
        ],
        variants: const [
          Variant(
            id: 1,
            options: {'size': '50'},
            currency: 'SYP',
            price: '1.00',
            currentPrice: '1.00',
            stockStatus: StockStatus.inStock,
          ),
        ],
      );
      expect(tryOnShade(size, size.variants.first), isNull);
    });

    test('a product without variants uses its first valid swatch', () {
      final simple = product(
        swatches: const [
          Swatch(name: 'تالف', hex: 'x'),
          Swatch(name: 'برتقالي', hex: '#FFA500'),
        ],
      );
      expect(tryOnShade(simple, null)!.name, 'برتقالي');
    });

    test('no color data at all: nothing to try', () {
      expect(tryOnShade(product(), null), isNull);
    });
  });

  group('StickerPose', () {
    test('starts centered, unscaled, unrotated', () {
      const p = StickerPose();
      expect(p.center, const Offset(0.5, 0.5));
      expect(p.scale, 1);
      expect(p.rotation, 0);
    });

    test('a drag moves it by the focal delta', () {
      final p = const StickerPose().gesture(
        focalDelta: const Offset(0.1, -0.2),
        scaleFactor: 1,
        rotationDelta: 0,
      );
      expect(p.center.dx, closeTo(0.6, 1e-9));
      expect(p.center.dy, closeTo(0.3, 1e-9));
    });

    test('it can never leave the photo', () {
      final p = const StickerPose().gesture(
        focalDelta: const Offset(5, -5),
        scaleFactor: 1,
        rotationDelta: 0,
      );
      expect(p.center, const Offset(1, 0));
    });

    test('pinch scales relative to the start and is clamped', () {
      const p = StickerPose(scale: 2);
      expect(
        p.gesture(focalDelta: Offset.zero, scaleFactor: 1.5, rotationDelta: 0).scale,
        3,
      );
      expect(
        p.gesture(focalDelta: Offset.zero, scaleFactor: 100, rotationDelta: 0).scale,
        StickerPose.maxScale,
      );
      expect(
        p.gesture(focalDelta: Offset.zero, scaleFactor: 0.0001, rotationDelta: 0).scale,
        StickerPose.minScale,
      );
    });

    test('twist adds to the rotation and wraps into (-π, π]', () {
      const p = StickerPose(rotation: 3);
      final r = p
          .gesture(focalDelta: Offset.zero, scaleFactor: 1, rotationDelta: 1)
          .rotation;
      expect(r, closeTo(4 - 2 * math.pi, 1e-9));
      expect(r, inInclusiveRange(-math.pi, math.pi));
    });

    test('value equality', () {
      expect(const StickerPose(scale: 2), const StickerPose(scale: 2));
      expect(const StickerPose(scale: 2), isNot(const StickerPose()));
    });
  });
}
