import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/images/image_urls.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/share_text.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';

const pink = TryOnShade(name: 'وردي', hex: '#FF99AA');
const red = TryOnShade(name: 'أحمر', hex: '#CC0000');
const brown = TryOnShade(name: 'بني', hex: '#663300');

Variant variant(
  int id,
  String color,
  StockStatus stock, {
  List<int> imageIds = const [],
}) =>
    Variant(
      id: id,
      options: {'color': color},
      currency: 'SYP',
      price: '45000.00',
      currentPrice: '45000.00',
      stockStatus: stock,
      imageIds: imageIds,
    );

ProductDetail product({
  String? description,
  List<OptionValue> values = const [
    OptionValue(value: 'وردي', hex: '#FF99AA'),
    OptionValue(value: 'أحمر', hex: '#CC0000'),
    OptionValue(value: 'بني', hex: '#663300'),
  ],
  List<Variant>? variants,
  List<Swatch> swatches = const [],
  bool inStock = true,
  bool withOption = true,
  List<ProductImage> images = const [],
  ImageUrls? image,
}) =>
    ProductDetail(
      id: 1,
      slug: 'lipstick',
      name: 'أحمر شفاه',
      type: withOption ? ProductType.variable : ProductType.simple,
      currency: 'SYP',
      price: '20000.00',
      description: description,
      swatches: swatches,
      inStock: inStock,
      images: images,
      image: image,
      variantOptions: withOption
          ? [
              VariantOption(
                key: 'color',
                label: 'اللون',
                type: OptionType.color,
                values: values,
              ),
            ]
          : const [],
      variants: variants ??
          [
            variant(1, 'وردي', StockStatus.inStock),
            variant(2, 'أحمر', StockStatus.low),
            variant(3, 'بني', StockStatus.out),
          ],
    );

/// A straight swipe from (50,100) to (250,100) on a 400 x 300 photo.
List<Offset> swipe() => [
      for (var x = 50.0; x <= 250; x += 10) Offset(x, 100),
    ];

const photo = Size(400, 300);

void main() {
  group('tryOnShades', () {
    test('every color with a valid hex, in order, without repeats', () {
      final p = product(
        values: const [
          OptionValue(value: 'وردي', hex: '#FF99AA'),
          OptionValue(value: 'وردي', hex: '#FF99AA'),
          OptionValue(value: 'تالف', hex: 'zz'),
          OptionValue(value: 'أحمر', hex: '#CC0000'),
        ],
      );
      expect(tryOnShades(p), [pink, red]);
    });

    test('stock does not matter for trying', () {
      expect(tryOnShades(product()), [pink, red, brown]);
    });

    test('without variants, the swatches', () {
      final p = product(
        withOption: false,
        swatches: const [
          Swatch(name: 'وردي', hex: '#FF99AA'),
          Swatch(name: 'تالف', hex: 'x'),
        ],
      );
      expect(tryOnShades(p), [pink]);
    });

    test('a non-color option has none', () {
      const p = ProductDetail(
        id: 1,
        slug: 's',
        name: 'n',
        type: ProductType.variable,
        currency: 'SYP',
        price: '1.00',
        variantOptions: [
          VariantOption(
            key: 'size',
            label: 'الحجم',
            type: OptionType.select,
            values: [OptionValue(value: '50', hex: '#112233')],
          ),
        ],
      );
      expect(tryOnShades(p), isEmpty);
    });
  });

  group('TryOnShade', () {
    test('value equality', () {
      expect(
        const TryOnShade(name: 'a', hex: '#FFFFFF'),
        const TryOnShade(name: 'a', hex: '#FFFFFF'),
      );
      expect(
        const TryOnShade(name: 'a', hex: '#FFFFFF'),
        isNot(const TryOnShade(name: 'b', hex: '#FFFFFF')),
      );
    });
  });

  group('smoothStroke / pathLength', () {
    test('pathLength adds up the segments', () {
      expect(pathLength(const [Offset(0, 0), Offset(3, 4), Offset(3, 10)]), 11);
      expect(pathLength(const [Offset(1, 1)]), 0);
      expect(pathLength(const []), 0);
    });

    test('samples closer than the gap are dropped', () {
      final out = smoothStroke(
        const [Offset(0, 0), Offset(1, 0), Offset(2, 0), Offset(40, 0)],
      );
      // Nothing between the ends is closer than 3 px to its neighbour.
      for (var i = 1; i < out.length; i++) {
        expect((out[i] - out[i - 1]).distance, greaterThan(0));
      }
      expect(out.first, const Offset(0, 0));
      expect(out.last, const Offset(40, 0));
    });

    test('both ends stay where the finger started and stopped', () {
      final raw = [for (var i = 0; i <= 30; i++) Offset(i * 8.0, (i % 2) * 6.0)];
      final out = smoothStroke(raw);
      expect(out.first, raw.first);
      expect(out.last, raw.last);
    });

    test('hand tremor is rounded off', () {
      // A zig-zag of 12 px peak to peak around y = 100.
      final raw = [
        for (var i = 0; i <= 40; i++) Offset(i * 6.0, 100 + (i.isEven ? 6 : -6)),
      ];
      final out = smoothStroke(raw);
      final inner = out.sublist(8, out.length - 8);
      final spread = inner.map((p) => p.dy).reduce(math.max) -
          inner.map((p) => p.dy).reduce(math.min);
      expect(spread, lessThanOrEqualTo(6.5)); // at most half of the raw 12 px
    });

    test('a straight swipe stays straight', () {
      final out = smoothStroke(swipe());
      for (final p in out) {
        expect(p.dy, closeTo(100, 1e-9));
      }
    });

    test('one or two samples are returned as they are', () {
      expect(smoothStroke(const []), isEmpty);
      expect(smoothStroke(const [Offset(5, 5)]), const [Offset(5, 5)]);
      expect(
        smoothStroke(const [Offset(0, 0), Offset(40, 0)]),
        const [Offset(0, 0), Offset(40, 0)],
      );
    });
  });

  group('strokeOutline', () {
    final line = [for (var x = 0.0; x <= 0.4; x += 0.02) Offset(x, 0)];
    final path = strokeOutline(line, strokeHalfWidth);

    test('is a ribbon 7% thick in the middle', () {
      final b = path.getBounds();
      expect(b.height, closeTo(2 * strokeHalfWidth, 0.003));
      expect(b.width, greaterThan(line.last.dx));
    });

    test('narrows toward both tips', () {
      expect(path.contains(const Offset(0.2, 0.033)), isTrue);
      expect(path.contains(const Offset(0.2, 0.04)), isFalse);
      // Near either tip it is thinner than in the middle.
      expect(path.contains(const Offset(0.01, 0.033)), isFalse);
      expect(path.contains(Offset(line.last.dx - 0.01, 0.033)), isFalse);
      expect(path.contains(const Offset(0.01, 0.01)), isTrue);
    });

    test('has round caps just past the first and last points', () {
      expect(path.contains(const Offset(-0.01, 0)), isTrue);
      expect(path.contains(Offset(line.last.dx + 0.01, 0)), isTrue);
      expect(path.contains(Offset(line.last.dx + 0.03, 0)), isFalse);
      expect(path.contains(const Offset(-0.03, 0)), isFalse);
    });

    test('follows a curve (a quarter turn)', () {
      final arc = [
        for (var a = 0.0; a <= math.pi / 2; a += 0.1)
          Offset(0.3 * math.cos(a), 0.3 * math.sin(a)),
      ];
      final o = strokeOutline(arc, strokeHalfWidth);
      expect(o.contains(const Offset(0.3 * 0.7071, 0.3 * 0.7071)), isTrue);
      expect(o.contains(const Offset(0, 0)), isFalse);
    });

    test('fewer than two points: nothing', () {
      expect(strokeOutline(const [Offset(1, 1)], 0.03).getBounds(), Rect.zero);
      expect(strokeOutline(const [], 0.03).getBounds(), Rect.zero);
    });
  });

  group('distanceToPolyline', () {
    const line = [Offset(0, 0), Offset(10, 0), Offset(10, 10)];

    test('to a segment, to a corner, to the end', () {
      expect(distanceToPolyline(const Offset(5, 3), line), 3);
      expect(distanceToPolyline(const Offset(13, 4), line), 3);
      expect(distanceToPolyline(const Offset(-4, 3), line), 5);
      expect(distanceToPolyline(const Offset(10, 14), line), 4);
    });

    test('degenerate inputs', () {
      expect(distanceToPolyline(const Offset(3, 4), const [Offset.zero]), 5);
      expect(distanceToPolyline(Offset.zero, const []), double.infinity);
      expect(
        distanceToPolyline(const Offset(3, 4), const [Offset.zero, Offset.zero]),
        5,
      );
    });
  });

  group('Stroke.fromPixels', () {
    test('keeps the painted place: home is where the stroke is', () {
      final s = Stroke.fromPixels(red, swipe(), photo)!;
      expect(s.shade, red);
      expect(s.home.dx, closeTo(150 / 400, 1e-9));
      expect(s.home.dy, closeTo(100 / 300, 1e-9));
      expect(s.pose, StickerPose(center: s.home));
    });

    test('its shape is centered and in units of the photo width', () {
      final s = Stroke.fromPixels(red, swipe(), photo)!;
      final pts = s.shape.points;
      expect(pts.first.dx, closeTo(-0.25, 1e-9)); // 100 px of 400
      expect(pts.last.dx, closeTo(0.25, 1e-9));
      expect(pts.first.dy, closeTo(0, 1e-9));
    });

    test('lands on the photo exactly where the finger went', () {
      final s = Stroke.fromPixels(red, swipe(), photo)!;
      expect(s.toPixels(s.shape.points.first, photo).dx, closeTo(50, 1e-6));
      expect(s.endPixels(photo).dx, closeTo(250, 1e-6));
      expect(s.endPixels(photo).dy, closeTo(100, 1e-6));
    });

    test('a tap or a tiny drag is not a stroke', () {
      expect(Stroke.fromPixels(red, const [Offset(10, 10)], photo), isNull);
      expect(
        Stroke.fromPixels(red, const [Offset(10, 10), Offset(14, 10)], photo),
        isNull,
      );
      expect(Stroke.fromPixels(red, const [], photo), isNull);
      // 20 px of a 400 px photo is the shortest stroke (5%).
      expect(
        Stroke.fromPixels(red, const [Offset(10, 10), Offset(25, 10)], photo),
        isNull,
      );
      expect(
        Stroke.fromPixels(red, const [Offset(10, 10), Offset(40, 10)], photo),
        isNotNull,
      );
    });

    test('a curved stroke keeps its curve', () {
      final arc = [
        for (var a = 0.0; a <= math.pi; a += 0.1)
          Offset(200 + 80 * math.cos(a), 150 + 80 * math.sin(a)),
      ];
      final s = Stroke.fromPixels(brown, arc, photo)!;
      final ys = s.shape.points.map((p) => p.dy);
      expect(ys.reduce(math.max) - ys.reduce(math.min), greaterThan(0.15));
    });

    test('the pose moves, scales and turns it; reset puts it back', () {
      final s = Stroke.fromPixels(red, swipe(), photo)!;
      final bigger = s.withPose(StickerPose(center: s.home, scale: 2));
      expect(bigger.endPixels(photo).dx, closeTo(150 + 200, 1e-6));
      final turned = s.withPose(StickerPose(center: s.home, rotation: math.pi / 2));
      expect(turned.endPixels(photo).dx, closeTo(150, 1e-6));
      expect(turned.endPixels(photo).dy, closeTo(100 + 100, 1e-6));
      final moved = s.withPose(const StickerPose(center: Offset(0.9, 0.9)));
      expect(moved.reset(), s);
      expect(bigger.reset().pose.scale, 1);
      expect(turned.reset().pose.rotation, 0);
    });

    test('value equality', () {
      final a = Stroke.fromPixels(red, swipe(), photo)!;
      final b = Stroke.fromPixels(red, swipe(), photo)!;
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(Stroke.fromPixels(pink, swipe(), photo)));
      expect(a, isNot(a.withPose(const StickerPose(scale: 2))));
      expect(a.shape, b.shape);
    });
  });

  group('strokeContains / strokeAt', () {
    final stroke = Stroke.fromPixels(red, swipe(), photo)!;

    test('on the line yes, well off it no (7% thick = 14 px each side)', () {
      expect(strokeContains(stroke, const Offset(150, 100), photo), isTrue);
      expect(strokeContains(stroke, const Offset(60, 100), photo), isTrue);
      expect(strokeContains(stroke, const Offset(150, 110), photo), isTrue);
      expect(strokeContains(stroke, const Offset(150, 130), photo), isFalse);
      expect(strokeContains(stroke, const Offset(300, 100), photo), isFalse);
    });

    test('slop makes a thin stroke easy to hit with a finger', () {
      const beside = Offset(150, 130);
      expect(strokeContains(stroke, beside, photo), isFalse);
      expect(strokeContains(stroke, beside, photo, slop: 20), isTrue);
    });

    test('follows the pose', () {
      final moved = stroke.withPose(
        StickerPose(center: Offset(stroke.home.dx, 0.8)),
      );
      expect(strokeContains(moved, const Offset(150, 100), photo), isFalse);
      expect(strokeContains(moved, const Offset(150, 240), photo), isTrue);
      final turned = stroke.withPose(
        StickerPose(center: stroke.home, rotation: math.pi / 2),
      );
      expect(strokeContains(turned, const Offset(150, 180), photo), isTrue);
      expect(strokeContains(turned, const Offset(220, 100), photo), isFalse);
      final big = stroke.withPose(StickerPose(center: stroke.home, scale: 2));
      expect(strokeContains(big, const Offset(330, 100), photo), isTrue);
    });

    test('a curved stroke is hit along the curve, not in its hollow', () {
      final arc = [
        for (var a = 0.0; a <= math.pi; a += 0.1)
          Offset(200 + 80 * math.cos(a), 150 + 80 * math.sin(a)),
      ];
      final s = Stroke.fromPixels(red, arc, photo)!;
      expect(strokeContains(s, const Offset(200, 230), photo), isTrue);
      expect(strokeContains(s, const Offset(200, 150), photo), isFalse);
    });

    test('strokeAt gives the topmost stroke under the point', () {
      final lower = Stroke.fromPixels(pink, swipe(), photo)!;
      final upper = Stroke.fromPixels(red, swipe(), photo)!;
      final other = Stroke.fromPixels(
        brown,
        [for (var x = 50.0; x <= 250; x += 10) Offset(x, 250)],
        photo,
      )!;
      final all = [lower, upper, other];
      expect(strokeAt(all, const Offset(150, 100), photo), 1);
      expect(strokeAt(all, const Offset(150, 250), photo), 2);
      expect(strokeAt(all, const Offset(10, 10), photo), isNull);
      expect(strokeAt(const [], const Offset(150, 100), photo), isNull);
    });
  });

  group('availableColorNames', () {
    test('only colors that can be bought, without repeats', () {
      expect(availableColorNames(product()), ['وردي', 'أحمر']);
    });

    test('a color is available when any of its variants is in stock', () {
      final p = product(
        variants: [
          variant(1, 'وردي', StockStatus.out),
          variant(2, 'وردي', StockStatus.inStock),
          variant(3, 'أحمر', StockStatus.out),
        ],
      );
      expect(availableColorNames(p), ['وردي']);
    });

    test('nothing in stock: no colors', () {
      final p = product(variants: [variant(1, 'وردي', StockStatus.out)]);
      expect(availableColorNames(p), isEmpty);
    });

    test('without variants, the swatches when in stock', () {
      const swatches = [Swatch(name: 'وردي', hex: '#FF99AA')];
      expect(
        availableColorNames(product(withOption: false, swatches: swatches)),
        ['وردي'],
      );
      expect(
        availableColorNames(
          product(withOption: false, swatches: swatches, inStock: false),
        ),
        isEmpty,
      );
    });
  });

  group('shareDescription', () {
    test('collapses whitespace and newlines', () {
      expect(shareDescription('  أ   ب\n\nج\t'), 'أ ب ج');
    });

    test('empty or missing is empty', () {
      expect(shareDescription(null), '');
      expect(shareDescription('  \n '), '');
    });

    test('long text is cut at a word boundary with an ellipsis', () {
      final long = List.filled(80, 'كلمة').join(' ');
      final out = shareDescription(long, max: 100);
      expect(out.endsWith('…'), isTrue);
      expect(out.length, lessThanOrEqualTo(101));
      expect(out.endsWith(' …'), isFalse);
      expect(
        out.substring(0, out.length - 1).split(' ').every((w) => w == 'كلمة'),
        isTrue,
      );
    });

    test('text at the limit is kept whole', () {
      final text = 'a' * 300;
      expect(shareDescription(text), text);
    });

    test('one long word with no spaces is cut hard', () {
      final out = shareDescription('x' * 500, max: 50);
      expect(out, '${'x' * 50}…');
    });
  });

  group('shareFooter', () {
    const tagline = Strings.shareTaglineStore;
    const site = 'https://lamsa.example';
    const app = 'https://lamsa.example/app';
    const fb = 'https://facebook.com/lamsa';
    const ig = 'https://instagram.com/lamsa';

    test('the tagline is always there', () {
      expect(Strings.shareTaglineStore, 'متجر لمسة معك لإضافة لمسة جمال');
      expect(shareFooter(siteUrl: ''), tagline);
    });

    test('labels', () {
      expect(Strings.shareWeb(site), 'زورونا على الموقع: $site');
      expect(Strings.shareApp(app), 'أو على التطبيق: $app');
      expect(Strings.shareFacebook(fb), 'تابعونا على فيسبوك: $fb');
      expect(Strings.shareInstagram(ig), 'وعلى إنستغرام: $ig');
    });

    test('everything given: web, app, Facebook, Instagram, one per line', () {
      expect(
        shareFooter(siteUrl: site, appUrl: app, facebookUrl: fb, instagramUrl: ig),
        [
          tagline,
          Strings.shareWeb(site),
          Strings.shareApp(app),
          Strings.shareFacebook(fb),
          Strings.shareInstagram(ig),
        ].join('\n'),
      );
    });

    test('each part is left out on its own when empty', () {
      expect(shareFooter(siteUrl: site), '$tagline\n${Strings.shareWeb(site)}');
      expect(
        shareFooter(siteUrl: '', appUrl: app),
        '$tagline\n${Strings.shareApp(app)}',
      );
      expect(
        shareFooter(siteUrl: '', facebookUrl: fb),
        '$tagline\n${Strings.shareFacebook(fb)}',
      );
      expect(
        shareFooter(siteUrl: '', instagramUrl: ig),
        '$tagline\n${Strings.shareInstagram(ig)}',
      );
    });

    test('blank (whitespace) values count as empty; links are trimmed', () {
      expect(
        shareFooter(
          siteUrl: '  ',
          appUrl: ' ',
          instagramUrl: '\t',
          facebookUrl: ' ',
        ),
        tagline,
      );
      expect(
        shareFooter(siteUrl: ' https://lamsa.example// '),
        '$tagline\n${Strings.shareWeb(site)}',
      );
    });
  });

  group('productShareText', () {
    test('name — price, colors, description, link, blank line, footer', () {
      final p = product(description: 'كريمي  يدوم');
      final text = productShareText(
        p,
        p.variants[1],
        siteUrl: 'https://lamsa.example',
        instagramUrl: 'https://instagram.com/lamsa',
        facebookUrl: 'https://facebook.com/lamsa',
      );
      final parts = text.split('\n\n');
      expect(parts, hasLength(2));
      final body = parts.first.split('\n');
      expect(body, hasLength(4));
      expect(body[0], startsWith('أحمر شفاه — '));
      expect(body[0], contains('45,000'));
      expect(body[1], 'الألوان: وردي، أحمر');
      expect(body[2], 'كريمي يدوم');
      expect(body[3], 'https://lamsa.example/p/lipstick');
      expect(parts.last.split('\n').first, Strings.shareTaglineStore);
      expect(parts.last, endsWith(Strings.shareInstagram('https://instagram.com/lamsa')));
    });

    test('nothing configured: body, blank line, then only the tagline', () {
      final p = product(description: 'وصف');
      final text = productShareText(p, null, siteUrl: '');
      expect(text.contains('http'), isFalse);
      final parts = text.split('\n\n');
      expect(parts.first.split('\n'), hasLength(3)); // name, colors, description
      expect(parts.last.split('\n'), hasLength(1)); // just the tagline
    });

    test('lines with nothing to say are left out', () {
      final p = product(variants: [variant(1, 'وردي', StockStatus.out)]);
      final text = productShareText(p, null, siteUrl: '');
      expect(text.split('\n\n').first.split('\n'), hasLength(1));
    });

    test('lists only buyable colors, never the sold-out one', () {
      expect(productShareText(product(), null, siteUrl: '').contains('بني'), isFalse);
    });

    test('a long description is shortened', () {
      final p = product(description: List.filled(200, 'كلمة').join(' '));
      final description =
          productShareText(p, null, siteUrl: '').split('\n\n').first.split('\n')[2];
      expect(description.length, lessThanOrEqualTo(301));
      expect(description.endsWith('…'), isTrue);
    });
  });

  group('shareImageUrl', () {
    const big = ImageUrls(thumb: 't', medium: 'm', large: 'l');

    test('the first image of the selected variant, the largest rendition', () {
      final p = product(
        images: const [
          ProductImage(id: 1, urls: ImageUrls(medium: 'one-m', large: 'one-l')),
          ProductImage(id: 2, urls: ImageUrls(thumb: 'two-t', medium: 'two-m')),
        ],
        variants: [
          variant(1, 'وردي', StockStatus.inStock, imageIds: const [2, 1]),
          variant(2, 'أحمر', StockStatus.inStock, imageIds: const [1]),
        ],
      );
      expect(shareImageUrl(p, p.variants[0]), 'two-m');
      expect(shareImageUrl(p, p.variants[1]), 'one-l');
    });

    test('without a variant: the first general image', () {
      final p = product(
        images: const [ProductImage(id: 1, urls: big)],
        withOption: false,
        variants: const [],
      );
      expect(shareImageUrl(p, null), 'l');
    });

    test('no gallery images: the card image', () {
      final p = product(image: big, withOption: false, variants: const []);
      expect(shareImageUrl(p, null), 'l');
    });

    test('images without usable URLs are skipped', () {
      final p = product(
        images: const [
          ProductImage(id: 1),
          ProductImage(id: 2, urls: ImageUrls(thumb: 'ok')),
        ],
        withOption: false,
        variants: const [],
      );
      expect(shareImageUrl(p, null), 'ok');
    });

    test('no picture at all: null', () {
      expect(
        shareImageUrl(product(withOption: false, variants: const []), null),
        isNull,
      );
    });
  });
}
