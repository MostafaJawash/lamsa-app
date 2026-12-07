import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/share_text.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';

const pink = TryOnShade(name: 'وردي', hex: '#FF99AA');
const red = TryOnShade(name: 'أحمر', hex: '#CC0000');
const brown = TryOnShade(name: 'بني', hex: '#663300');

Variant variant(int id, String color, StockStatus stock) => Variant(
      id: id,
      options: {'color': color},
      currency: 'SYP',
      price: '45000.00',
      currentPrice: '45000.00',
      stockStatus: stock,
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
      expect(const TryOnShade(name: 'a', hex: '#FFFFFF'),
          const TryOnShade(name: 'a', hex: '#FFFFFF'));
      expect(const TryOnShade(name: 'a', hex: '#FFFFFF'),
          isNot(const TryOnShade(name: 'b', hex: '#FFFFFF')));
    });
  });

  group('StickerPose.slot', () {
    test('the first slot is the middle (the old default)', () {
      expect(StickerPose.slot(0), const StickerPose());
    });

    test('next slots go above and below, one gap apart, never overlapping',
        () {
      final ys = [for (var i = 0; i < 7; i++) StickerPose.slot(i).center.dy];
      expect(ys.toSet(), hasLength(7));
      expect(StickerPose.slot(1).center.dy, closeTo(0.5 - 0.13, 1e-9));
      expect(StickerPose.slot(2).center.dy, closeTo(0.5 + 0.13, 1e-9));
      for (final y in ys) {
        expect(y, inInclusiveRange(0, 1));
      }
      // Stripes are 7% of the width thick; a 13%-of-height gap on a 4:3 photo
      // is far more than that.
      for (var i = 1; i < ys.length; i++) {
        for (var j = 0; j < i; j++) {
          expect((ys[i] - ys[j]).abs(), greaterThanOrEqualTo(0.12));
        }
      }
    });

    test('an 8th stripe starts a new column, on the photo', () {
      final p = StickerPose.slot(7);
      expect(p.center.dx, closeTo(0.6, 1e-9));
      expect(p.center.dy, closeTo(0.5, 1e-9));
    });
  });

  group('Stripe', () {
    test('starts in its slot and resets back to it', () {
      final s = Stripe.inSlot(red, 2);
      expect(s.pose, StickerPose.slot(2));
      final moved = s.withPose(const StickerPose(scale: 2, rotation: 1));
      expect(moved.shade, red);
      expect(moved.slot, 2);
      expect(moved.pose.scale, 2);
      expect(moved.reset(), s);
    });

    test('value equality', () {
      expect(Stripe.inSlot(red, 1), Stripe.inSlot(red, 1));
      expect(Stripe.inSlot(red, 1), isNot(Stripe.inSlot(pink, 1)));
      expect(Stripe.inSlot(red, 1), isNot(Stripe.inSlot(red, 2)));
    });
  });

  group('freeSlot', () {
    test('is the lowest slot no stripe uses', () {
      expect(freeSlot(const []), 0);
      expect(freeSlot([Stripe.inSlot(pink, 0)]), 1);
      expect(freeSlot([Stripe.inSlot(pink, 0), Stripe.inSlot(red, 2)]), 1);
      expect(freeSlot([Stripe.inSlot(red, 1)]), 0);
    });
  });

  group('stripeContains / stripeAt', () {
    const size = Size(400, 300);
    const middle = StickerPose();

    test('inside the long axis, not beside it (it is thin)', () {
      // Center is (200,150); half length 72 px, half thickness 14 px.
      expect(stripeContains(middle, const Offset(200, 150), size), isTrue);
      expect(stripeContains(middle, const Offset(270, 150), size), isTrue);
      expect(stripeContains(middle, const Offset(130, 150), size), isTrue);
      expect(stripeContains(middle, const Offset(200, 163), size), isTrue);
      expect(stripeContains(middle, const Offset(200, 170), size), isFalse);
      expect(stripeContains(middle, const Offset(280, 150), size), isFalse);
    });

    test('slop makes it easier to hit with a finger', () {
      const beside = Offset(200, 170);
      expect(stripeContains(middle, beside, size), isFalse);
      expect(stripeContains(middle, beside, size, slop: 20), isTrue);
    });

    test('follows rotation and scale', () {
      const turned = StickerPose(rotation: math.pi / 2);
      expect(stripeContains(turned, const Offset(200, 220), size), isTrue);
      expect(stripeContains(turned, const Offset(270, 150), size), isFalse);
      const big = StickerPose(scale: 2);
      expect(stripeContains(big, const Offset(330, 150), size), isTrue);
      expect(stripeContains(middle, const Offset(330, 150), size), isFalse);
    });

    test('stripeAt gives the topmost stripe under the point', () {
      final stripes = [
        const Stripe(shade: pink, slot: 0, pose: middle),
        const Stripe(shade: red, slot: 1, pose: middle), // same place, on top
        Stripe.inSlot(brown, 2),
      ];
      expect(stripeAt(stripes, const Offset(200, 150), size), 1);
      expect(stripeAt(stripes, const Offset(10, 10), size), isNull);
      expect(stripeAt(const [], const Offset(200, 150), size), isNull);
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
      // No word is cut in half.
      expect(out.substring(0, out.length - 1).split(' ').every((w) => w == 'كلمة'),
          isTrue);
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

  group('tryOnShareText', () {
    test('name — price, colors, description, link (in that order)', () {
      final p = product(description: 'كريمي  يدوم');
      final text =
          tryOnShareText(p, p.variants[1], siteUrl: 'https://lamsa.example');
      final lines = text.split('\n');
      expect(lines, hasLength(4));
      expect(lines[0], startsWith('أحمر شفاه — '));
      expect(lines[0], contains('45,000'));
      expect(lines[1], 'الألوان: وردي، أحمر');
      expect(lines[2], 'كريمي يدوم');
      expect(lines[3], 'https://lamsa.example/p/lipstick');
    });

    test('no site URL yet: no link line', () {
      final p = product(description: 'وصف');
      final text = tryOnShareText(p, null, siteUrl: '');
      expect(text.contains('http'), isFalse);
      expect(text.split('\n'), hasLength(3));
    });

    test('lines with nothing to say are left out', () {
      final p = product(
        variants: [variant(1, 'وردي', StockStatus.out)],
      );
      final text = tryOnShareText(p, null, siteUrl: '');
      expect(text.split('\n'), hasLength(1));
      expect(text, startsWith('أحمر شفاه — '));
    });

    test('lists only buyable colors, never the sold-out one', () {
      final text = tryOnShareText(product(), null, siteUrl: '');
      expect(text.contains('بني'), isFalse);
    });

    test('a long description is shortened', () {
      final p = product(description: List.filled(200, 'كلمة').join(' '));
      final text = tryOnShareText(p, null, siteUrl: '');
      final description = text.split('\n')[2];
      expect(description.length, lessThanOrEqualTo(301));
      expect(description.endsWith('…'), isTrue);
    });
  });
}
