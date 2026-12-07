import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/platform/photo_capture.dart';
import 'package:lamsa_app/core/platform/share_service.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';
import 'package:lamsa_app/features/catalog/presentation/product_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/try_color_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/round_thumb.dart';

import 'catalog_fakes.dart';

Future<void> tallSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _shareKey = ValueKey('product-share');
const _tryKey = ValueKey('try-color');

ProductDetail _lipstick() => const ProductDetail(
      id: 5,
      slug: 'lipstick',
      name: 'أحمر شفاه',
      type: ProductType.variable,
      currency: 'SYP',
      price: '20000.00',
      variantOptions: [
        VariantOption(
          key: 'color',
          label: 'اللون',
          type: OptionType.color,
          values: [
            OptionValue(value: 'وردي', hex: '#FF99AA'),
            OptionValue(value: 'أحمر', hex: '#CC0000'),
          ],
        ),
      ],
      variants: [
        Variant(
          id: 1,
          options: {'color': 'وردي'},
          currency: 'SYP',
          price: '20000.00',
          currentPrice: '20000.00',
          stockStatus: StockStatus.inStock,
        ),
        Variant(
          id: 2,
          options: {'color': 'أحمر'},
          currency: 'SYP',
          price: '45000.00',
          currentPrice: '45000.00',
          stockStatus: StockStatus.inStock,
        ),
      ],
    );

ProductDetail _rich() {
  final base = _lipstick();
  return ProductDetail(
    id: base.id,
    slug: base.slug,
    name: base.name,
    type: base.type,
    currency: base.currency,
    price: base.price,
    description: 'أحمر شفاه   كريمي\nيدوم طويلًا',
    variantOptions: const [
      VariantOption(
        key: 'color',
        label: 'اللون',
        type: OptionType.color,
        values: [
          OptionValue(value: 'وردي', hex: '#FF99AA'),
          OptionValue(value: 'أحمر', hex: '#CC0000'),
          OptionValue(value: 'بني', hex: '#663300'),
        ],
      ),
    ],
    variants: [
      ...base.variants,
      const Variant(
        id: 3,
        options: {'color': 'بني'},
        currency: 'SYP',
        price: '45000.00',
        currentPrice: '45000.00',
        stockStatus: StockStatus.out,
      ),
    ],
  );
}

ProductDetail _plain() => const ProductDetail(
      id: 6,
      slug: 'shampoo',
      name: 'شامبو',
      type: ProductType.simple,
      currency: 'SYP',
      price: '9000.00',
    );

/// A small solid PNG (skin-like) made the way the camera would hand one over.
Future<Uint8List> _png({int w = 40, int h = 30}) async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFE8B98F),
  );
  final image = await rec.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

const _pink = TryOnShade(name: 'وردي', hex: '#FF99AA');
const _red = TryOnShade(name: 'أحمر', hex: '#CC0000');
const _brown = TryOnShade(name: 'بني', hex: '#663300');

List<Stripe> _stripes(WidgetTester tester) => _painter(tester).stripes;

TryOnPainter _painter(WidgetTester tester) => tester
    .widget<CustomPaint>(find.byKey(const ValueKey('try-painter')))
    .painter! as TryOnPainter;

void main() {
  late FakeCatalogApi api;
  late CatalogRepository repo;
  late List<String> shared;
  late List<ui.Rect?> origins;
  late List<({String text, String path, Uint8List bytes})> files;
  late Uint8List photo;

  setUp(() async {
    api = FakeCatalogApi();
    repo = CatalogRepository(api);
    shared = [];
    origins = [];
    ShareService.sharer = (text, {origin}) async {
      shared.add(text);
      origins.add(origin);
    };
    files = [];
    ShareService.fileSharer = (text, path, {origin}) async {
      files.add((
        text: text,
        path: path,
        bytes: File(path).readAsBytesSync(),
      ));
    };
    PhotoCapture.taker = () async => const PhotoCaptureResult.cancelled();
    photo = (await _png());
  });

  tearDown(() {
    // The real implementations again, for any other test in this isolate.
    ShareService.sharer = (text, {origin}) async {};
    ShareService.fileSharer = (text, path, {origin}) async {};
    PhotoCapture.taker = () async => const PhotoCaptureResult.cancelled();
  });

  Future<void> open(WidgetTester tester, ProductDetail p) async {
    await tallSurface(tester);
    api.detail = p;
    await pumpCatalog(tester, ProductScreen(slug: p.slug), repo);
    await tester.pumpAndSettle();
  }

  group('share button', () {
    testWidgets('is in the app bar and shares name and price, no link yet',
        (tester) async {
      await open(tester, _lipstick());
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.byKey(_shareKey)),
        findsOneWidget,
      );
      await tester.tap(find.byKey(_shareKey));
      await tester.pumpAndSettle();

      expect(shared, hasLength(1));
      final lines = shared.single.split('\n');
      expect(lines, hasLength(1)); // SITE_URL is empty: no link line
      expect(lines.single, startsWith('أحمر شفاه — '));
      expect(lines.single, contains('20,000'));
      expect(shared.single.contains('http'), isFalse);
      expect(origins.single, isNotNull); // iPad popover anchor
      expect(files, isEmpty); // the plain share never attaches a photo
    });

    testWidgets('shares the price of the selected color', (tester) async {
      await open(tester, _lipstick());
      await tester.tap(find.byTooltip('أحمر'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_shareKey));
      await tester.pumpAndSettle();
      expect(shared.single, contains('45,000'));
    });

    testWidgets('works for a product without variants', (tester) async {
      await open(tester, _plain());
      await tester.tap(find.byKey(_shareKey));
      await tester.pumpAndSettle();
      expect(shared.single, contains('شامبو'));
      expect(shared.single, contains('9,000'));
    });

    testWidgets('is disabled when the product could not load', (tester) async {
      await tallSurface(tester);
      api.failing.add('product');
      await pumpCatalog(tester, const ProductScreen(slug: 'x'), repo);
      await tester.pumpAndSettle();
      final button = tester.widget<IconButton>(find.byKey(_shareKey));
      expect(button.onPressed, isNull);
      expect(shared, isEmpty);
    });

    testWidgets('a share sheet that cannot open says so', (tester) async {
      await open(tester, _lipstick());
      ShareService.sharer = (text, {origin}) async => throw StateError('no');
      await tester.tap(find.byKey(_shareKey));
      await tester.pumpAndSettle();
      expect(find.text(Strings.productShareFailed), findsOneWidget);
    });
  });

  group('try the color button', () {
    testWidgets('shows for a color product, hidden otherwise', (tester) async {
      await open(tester, _lipstick());
      expect(find.byKey(_tryKey), findsOneWidget);
      expect(find.text(Strings.tryColor), findsOneWidget);
    });

    testWidgets('hidden for a product with no colors', (tester) async {
      await open(tester, _plain());
      expect(find.byKey(_tryKey), findsNothing);
    });

    testWidgets('a photo opens the try-on screen with the selected shade',
        (tester) async {
      var taken = 0;
      PhotoCapture.taker = () async {
        taken++;
        return PhotoCaptureResult.photo(photo);
      };
      await open(tester, _lipstick());
      await tester.tap(find.byTooltip('أحمر'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(_tryKey));
      await tester.tap(find.byKey(_tryKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400)); // route in
      // The photo is decoded off the test clock.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      expect(taken, 1);
      final screen = tester.widget<TryColorScreen>(find.byType(TryColorScreen));
      expect(screen.initial.name, 'أحمر');
      expect(screen.initial.hex, '#CC0000');
      expect(screen.shades.map((s) => s.name), ['وردي', 'أحمر']);
      expect(find.text(Strings.tryTitle('أحمر')), findsOneWidget);
      expect(_stripes(tester).map((s) => s.shade.name), ['أحمر']);
    });

    testWidgets('cancelling the camera stays on the product', (tester) async {
      await open(tester, _lipstick());
      await tester.ensureVisible(find.byKey(_tryKey));
      await tester.tap(find.byKey(_tryKey));
      await tester.pumpAndSettle();
      expect(find.byType(TryColorScreen), findsNothing);
      expect(find.byType(ProductScreen), findsOneWidget);
    });

    testWidgets('a refused camera permission explains what to do',
        (tester) async {
      PhotoCapture.taker =
          () async => const PhotoCaptureResult.failed(PhotoCaptureError.denied);
      await open(tester, _lipstick());
      await tester.ensureVisible(find.byKey(_tryKey));
      await tester.tap(find.byKey(_tryKey));
      await tester.pumpAndSettle();
      expect(find.byType(TryColorScreen), findsNothing);
      expect(find.text(Strings.tryCameraDenied), findsOneWidget);
    });

    testWidgets('no camera says it is unavailable', (tester) async {
      PhotoCapture.taker = () async =>
          const PhotoCaptureResult.failed(PhotoCaptureError.unavailable);
      await open(tester, _lipstick());
      await tester.ensureVisible(find.byKey(_tryKey));
      await tester.tap(find.byKey(_tryKey));
      await tester.pumpAndSettle();
      expect(find.text(Strings.tryCameraUnavailable), findsOneWidget);
    });
  });

  group('try-on screen', () {
    const shades = [_pink, _red, _brown];

    Future<void> pumpTry(
      WidgetTester tester,
      Uint8List bytes, {
      TryOnShade initial = _pink,
      String shareText = '',
    }) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpCatalog(
        tester,
        TryColorScreen(
          photo: bytes,
          shades: shades,
          initial: initial,
          shareText: shareText,
        ),
        repo,
      );
      // Decoding the photo is real async work.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    Rect canvas(WidgetTester tester) =>
        tester.getRect(find.byKey(const ValueKey('try-painter')));

    Offset at(WidgetTester tester, StickerPose pose) {
      final box = canvas(tester);
      return box.topLeft +
          Offset(pose.center.dx * box.width, pose.center.dy * box.height);
    }

    Future<void> add(WidgetTester tester, TryOnShade shade) async {
      await tester.tap(find.byKey(ValueKey('shade-${shade.name}')));
      await tester.pump();
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pump();
    }

    Border borderOf(WidgetTester tester, TryOnShade shade) =>
        (tester
                .widget<Container>(
                  find
                      .descendant(
                        of: find.byKey(ValueKey('shade-${shade.name}')),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration)
            .border!
        as Border;

    testWidgets('starts with a stripe of the shade the shopper came with',
        (tester) async {
      await pumpTry(tester, photo, initial: _red);
      final stripes = _stripes(tester);
      expect(stripes, hasLength(1));
      expect(stripes.single.shade, _red);
      expect(stripes.single.pose, const StickerPose());
      expect(_painter(tester).selected, 0);
      expect(find.text(Strings.tryHint), findsOneWidget);
      expect(find.text(Strings.tryDisclaimer), findsOneWidget);
    });

    group('swatch row', () {
      testWidgets('one circle per color, filled with that color',
          (tester) async {
        await pumpTry(tester, photo);
        for (final shade in shades) {
          final thumb = find.descendant(
            of: find.byKey(ValueKey('shade-${shade.name}')),
            matching: find.byType(RoundThumb),
          );
          expect(thumb, findsOneWidget, reason: shade.name);
          final dec = tester
              .widget<Container>(
                find.descendant(of: thumb, matching: find.byType(Container)).first,
              )
              .decoration! as BoxDecoration;
          expect(dec.shape, BoxShape.circle);
          expect(
            tester
                .widget<ColoredBox>(
                  find.descendant(of: thumb, matching: find.byType(ColoredBox)),
                )
                .color,
            shade.color,
          );
        }
      });

      testWidgets('same size, shape and border style as the gallery thumbnails',
          (tester) async {
        await pumpTry(tester, photo);
        final thumbs = find.descendant(
          of: find.byKey(const ValueKey('shade-tray')),
          matching: find.byType(RoundThumb),
        );
        expect(thumbs, findsNWidgets(3));
        for (final e in thumbs.evaluate()) {
          final size = tester.getSize(find.byWidget(e.widget));
          expect(size.width, ProductGallery.thumbSize);
          expect(size.height, ProductGallery.thumbSize);
        }
        final c = tester.element(thumbs.first).lamsa;
        // The selected one: accent border, 2 px, like the gallery's current thumb.
        final selected = borderOf(tester, _pink);
        expect(selected.top.color, c.accent);
        expect(selected.top.width, 2);
        // The others: surface-colored 1.5 px border.
        final other = borderOf(tester, _red);
        expect(other.top.color, c.surface);
        expect(other.top.width, 1.5);
        // Sits in the same translucent pill.
        expect(find.byType(ThumbPill), findsOneWidget);
      });

      testWidgets('a check marks the colors that are on the photo',
          (tester) async {
        await pumpTry(tester, photo);
        expect(find.byIcon(Icons.check), findsOneWidget);
        await add(tester, _red);
        expect(find.byIcon(Icons.check), findsNWidgets(2));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('shade-بني')),
            matching: find.byIcon(Icons.check),
          ),
          findsNothing,
        );
      });

      testWidgets('each swatch has its name as a tooltip', (tester) async {
        await pumpTry(tester, photo);
        expect(find.byTooltip(Strings.tryAddColor('أحمر')), findsOneWidget);
      });
    });

    group('adding stripes', () {
      testWidgets('tapping a swatch adds its stripe, selected, in the next place',
          (tester) async {
        await pumpTry(tester, photo);
        final first = _stripes(tester).single;
        await add(tester, _red);
        final stripes = _stripes(tester);
        expect(stripes.map((s) => s.shade), [_pink, _red]);
        expect(stripes[0], first); // untouched
        expect(stripes[1].pose, StickerPose.slot(1));
        expect(stripes[1].pose.center.dy, lessThan(stripes[0].pose.center.dy));
        expect(_painter(tester).selected, 1);
      });

      testWidgets('every color can be on the photo at once, none overlapping',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await add(tester, _brown);
        final ys = _stripes(tester).map((s) => s.pose.center.dy).toList();
        expect(ys.toSet(), hasLength(3));
        expect(_stripes(tester).map((s) => s.shade), [_pink, _red, _brown]);
      });

      testWidgets('a color already on the photo is selected, not duplicated',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        expect(_painter(tester).selected, 1);
        await add(tester, _pink);
        expect(_stripes(tester), hasLength(2));
        expect(_painter(tester).selected, 0);
        await add(tester, _red);
        expect(_stripes(tester), hasLength(2));
        expect(_painter(tester).selected, 1);
      });

      testWidgets('the selected swatch gets the accent ring', (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        expect(borderOf(tester, _red).top.width, 2);
        expect(borderOf(tester, _pink).top.width, 1.5);
      });
    });

    group('independent stripes', () {
      testWidgets('buttons change only the selected stripe', (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await tap(tester, 'try-bigger');
        await tap(tester, 'try-rotate-right');
        var s = _stripes(tester);
        expect(s[1].pose.scale, greaterThan(1));
        expect(s[1].pose.rotation, greaterThan(0));
        expect(s[0].pose, const StickerPose()); // pink untouched

        await add(tester, _pink);
        await tap(tester, 'try-smaller');
        await tap(tester, 'try-rotate-left');
        s = _stripes(tester);
        expect(s[0].pose.scale, lessThan(1));
        expect(s[0].pose.rotation, lessThan(0));
        expect(s[1].pose.scale, greaterThan(1)); // red kept its own size
        expect(s[1].pose.rotation, greaterThan(0));
      });

      testWidgets('dragging moves the selected stripe only', (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        final box = canvas(tester);
        // Start away from both stripes: the red (selected) one follows.
        await tester.dragFrom(
          box.topLeft + Offset(box.width * .3, box.height * .9),
          Offset(box.width * .2, 0),
        );
        await tester.pumpAndSettle();
        final s = _stripes(tester);
        expect(s[1].pose.center.dx, closeTo(0.7, 0.05));
        expect(s[1].pose.center.dy, closeTo(StickerPose.slot(1).center.dy, 0.05));
        expect(s[0].pose, const StickerPose());
      });

      testWidgets('dragging on another stripe grabs that one instead',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red); // red selected, pink at the middle
        final box = canvas(tester);
        await tester.dragFrom(
          at(tester, StickerPose.slot(0)),
          Offset(0, box.height * .2),
        );
        await tester.pumpAndSettle();
        final s = _stripes(tester);
        expect(_painter(tester).selected, 0);
        // Moved down by the drag (less the first touch slop), not red.
        expect(s[0].pose.center.dy, greaterThan(0.6));
        expect(s[1].pose, StickerPose.slot(1)); // red stayed
      });

      testWidgets('tapping a stripe selects it, tapping empty space does not',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await add(tester, _brown);
        expect(_painter(tester).selected, 2);
        await tester.tapAt(at(tester, StickerPose.slot(0)));
        await tester.pump();
        expect(_painter(tester).selected, 0);
        final box = canvas(tester);
        await tester.tapAt(box.topLeft + Offset(box.width * .05, box.height * .02));
        await tester.pump();
        expect(_painter(tester).selected, 0); // unchanged
      });

      testWidgets('a tap a little beside the thin stripe still selects it',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        final p = at(tester, StickerPose.slot(0));
        // 12 px below the centerline: outside the stripe, inside the slop.
        await tester.tapAt(p + const Offset(0, 12));
        await tester.pump();
        expect(_painter(tester).selected, 0);
      });

      testWidgets('two fingers resize and rotate the selected stripe only',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        final p = at(tester, StickerPose.slot(1));
        final a = await tester.startGesture(p - const Offset(20, 0), pointer: 1);
        final b = await tester.startGesture(p + const Offset(20, 0), pointer: 2);
        // Spread apart and turn a quarter, in small steps like fingers do.
        for (var i = 1; i <= 10; i++) {
          final t = i / 10;
          await a.moveTo(p + Offset.lerp(const Offset(-20, 0), const Offset(0, -40), t)!);
          await b.moveTo(p + Offset.lerp(const Offset(20, 0), const Offset(0, 40), t)!);
        }
        await tester.pump();
        await a.up();
        await b.up();
        await tester.pumpAndSettle();
        final s = _stripes(tester);
        // (The first touch slop of the gesture is not counted.)
        expect(s[1].pose.scale, greaterThan(1.3));
        expect(s[1].pose.rotation.abs(), greaterThan(0.5));
        expect(s[0].pose, const StickerPose());
      });

      testWidgets('reset sends the selected stripe back to its own place',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await add(tester, _brown);
        await tap(tester, 'try-bigger');
        await tap(tester, 'try-rotate-right');
        await add(tester, _red);
        await tap(tester, 'try-bigger');
        await add(tester, _brown);
        await tap(tester, 'try-reset');
        final s = _stripes(tester);
        expect(s[2].pose, StickerPose.slot(2)); // brown reset
        expect(s[1].pose.scale, greaterThan(1)); // red keeps its size
      });

      testWidgets('size never goes past its limits', (tester) async {
        await pumpTry(tester, photo);
        for (var i = 0; i < 30; i++) {
          await tester.tap(find.byKey(const ValueKey('try-bigger')));
        }
        await tester.pump();
        expect(_stripes(tester).single.pose.scale, StickerPose.maxScale);
        for (var i = 0; i < 60; i++) {
          await tester.tap(find.byKey(const ValueKey('try-smaller')));
        }
        await tester.pump();
        expect(_stripes(tester).single.pose.scale, StickerPose.minScale);
      });
    });

    group('removing stripes', () {
      testWidgets('the ✕ on the selected stripe removes only that one',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await add(tester, _brown);
        await tester.tapAt(at(tester, StickerPose.slot(1))); // select red
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        final s = _stripes(tester);
        expect(s.map((x) => x.shade), [_pink, _brown]);
        expect(s[0].pose, StickerPose.slot(0));
        expect(s[1].pose, StickerPose.slot(2)); // brown did not move
        expect(find.byIcon(Icons.check), findsNWidgets(2));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('shade-أحمر')),
            matching: find.byIcon(Icons.check),
          ),
          findsNothing,
        );
      });

      testWidgets('the ✕ sits at the end of the selected stripe, with a tooltip',
          (tester) async {
        await pumpTry(tester, photo);
        final pose = _stripes(tester).single.pose;
        final badge =
            tester.getCenter(find.byKey(const ValueKey('stripe-remove')));
        final box = canvas(tester);
        final center = at(tester, pose);
        expect(badge.dy, closeTo(center.dy, 1));
        expect(badge.dx - center.dx, closeTo(stripeHalfLength * box.width, 16));
        expect(find.byTooltip(Strings.tryRemoveStripe), findsOneWidget);
      });

      testWidgets('removing selects a neighbour; removing all disables the tools',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        expect(_stripes(tester).map((s) => s.shade), [_pink]);
        expect(_painter(tester).selected, 0);
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        expect(_stripes(tester), isEmpty);
        expect(_painter(tester).selected, isNull);
        expect(find.byKey(const ValueKey('stripe-remove')), findsNothing);
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('try-bigger')))
              .onPressed,
          isNull,
        );
        // Gestures with nothing selected do nothing, and do not crash.
        await tester.dragFrom(canvas(tester).center, const Offset(40, 0));
        await tester.pump();
        // A removed color can come back, in its old place.
        await add(tester, _pink);
        expect(_stripes(tester).single.pose, StickerPose.slot(0));
      });

      testWidgets('a re-added color takes the lowest free place',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await add(tester, _brown);
        await tester.tapAt(at(tester, StickerPose.slot(1)));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        await add(tester, _red);
        expect(_stripes(tester).last.shade, _red);
        expect(_stripes(tester).last.slot, 1);
      });
    });

    group('retake', () {
      testWidgets('keeps every stripe, back in its default place on the new photo',
          (tester) async {
        await pumpTry(tester, photo);
        await add(tester, _red);
        await tap(tester, 'try-bigger');
        final before = _painter(tester).image;

        final second = await tester.runAsync(() => _png(w: 60, h: 20));
        PhotoCapture.taker = () async => PhotoCaptureResult.photo(second!);
        await tester.tap(find.byKey(const ValueKey('try-retake')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        final p = _painter(tester);
        expect(p.image, isNot(before));
        expect(p.image.width, 60);
        expect(p.stripes.map((s) => s.shade), [_pink, _red]);
        expect(p.stripes[0].pose, StickerPose.slot(0));
        expect(p.stripes[1].pose, StickerPose.slot(1));
      });

      testWidgets('cancelling keeps the photo and placement', (tester) async {
        await pumpTry(tester, photo);
        await tap(tester, 'try-bigger');
        final before = _painter(tester);
        await tester.tap(find.byKey(const ValueKey('try-retake')));
        await tester.pumpAndSettle();
        expect(_painter(tester).image, before.image);
        expect(_stripes(tester), before.stripes);
      });

      testWidgets('a refused camera explains and keeps the photo',
          (tester) async {
        await pumpTry(tester, photo);
        PhotoCapture.taker = () async =>
            const PhotoCaptureResult.failed(PhotoCaptureError.denied);
        await tester.tap(find.byKey(const ValueKey('try-retake')));
        await tester.pumpAndSettle();
        expect(find.text(Strings.tryCameraDenied), findsOneWidget);
        expect(find.byKey(const ValueKey('try-painter')), findsOneWidget);
      });
    });

    testWidgets('bytes that are not an image show a message, not a crash',
        (tester) async {
      await pumpTry(tester, Uint8List.fromList([1, 2, 3, 4]));
      expect(find.text(Strings.tryPhotoBroken), findsOneWidget);
      expect(find.byKey(const ValueKey('try-painter')), findsNothing);
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('try-share')))
            .onPressed,
        isNull,
      );
    });

    group('richer share (photo + text)', () {
      /// Real engine/file work happens off the test clock: give it real time
      /// in several rounds (render, write, share, delete).
      Future<void> settleReal(WidgetTester tester) async {
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await tester.pump();
        }
      }

      late Directory tmp;

      setUp(() {
        tmp = Directory.systemTemp.createTempSync('lamsa_share_test');
        ShareService.tempDir = () async => tmp;
      });

      tearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });

      Future<ui.Image> decode(WidgetTester tester, Uint8List bytes) async {
        return (await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(bytes);
          return (await codec.getNextFrame()).image;
        }))!;
      }

      Future<ByteData> rgba(WidgetTester tester, ui.Image image) async =>
          (await tester.runAsync(() => image.toByteData()))!;

      testWidgets('shares the composited photo as a PNG file with the text',
          (tester) async {
        await pumpTry(tester, photo, shareText: 'نص المشاركة');
        await add(tester, _red);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);

        expect(files, hasLength(1));
        final shared = files.single;
        expect(shared.text, 'نص المشاركة');
        expect(shared.path, endsWith('.png'));
        expect(shared.path, startsWith(tmp.path));
        // PNG signature.
        expect(shared.bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);

        // It is the photo with both stripes on it, same size as the photo...
        final out = await decode(tester, shared.bytes);
        final src = await decode(tester, photo);
        expect((out.width, out.height), (src.width, src.height));
        final outPx = await rgba(tester, out);
        final srcPx = await rgba(tester, src);
        int px(ByteData d, ui.Image i, double fx, double fy) {
          final x = (fx * i.width).round().clamp(0, i.width - 1);
          final y = (fy * i.height).round().clamp(0, i.height - 1);
          final o = (y * i.width + x) * 4;
          return (d.getUint8(o) << 16) |
              (d.getUint8(o + 1) << 8) |
              d.getUint8(o + 2);
        }

        final p0 = StickerPose.slot(0).center;
        final p1 = StickerPose.slot(1).center;
        expect(px(outPx, out, p0.dx, p0.dy), isNot(px(srcPx, src, p0.dx, p0.dy)));
        expect(px(outPx, out, p1.dx, p1.dy), isNot(px(srcPx, src, p1.dx, p1.dy)));
        // ...in two different colors.
        expect(
          px(outPx, out, p1.dx, p1.dy),
          isNot(px(outPx, out, p0.dx, p0.dy)),
        );
        // Untouched corner.
        expect(px(outPx, out, .02, .98), px(srcPx, src, .02, .98));
      });

      testWidgets('the selection outline and ✕ are not in the shared image',
          (tester) async {
        await pumpTry(tester, photo);
        final src = await decode(tester, photo);
        final stripes = _stripes(tester);
        final size = Size(src.width.toDouble(), src.height.toDouble());
        final png = await tester.runAsync(() => renderTryOnPng(src, stripes));
        final shared = await rgba(tester, await decode(tester, png!));

        Future<ByteData> paint(int? selected) async {
          final rec = ui.PictureRecorder();
          TryOnPainter(image: src, stripes: stripes, selected: selected)
              .paint(Canvas(rec), size);
          final img = await tester.runAsync(
            () => rec.endRecording().toImage(src.width, src.height),
          );
          return rgba(tester, img!);
        }

        final noOutline = await paint(null);
        final withOutline = await paint(0);
        expect(
          shared.buffer.asUint8List(),
          noOutline.buffer.asUint8List(),
        );
        expect(
          shared.buffer.asUint8List(),
          isNot(withOutline.buffer.asUint8List()),
        );
      });

      testWidgets('the temporary file is removed afterwards', (tester) async {
        await pumpTry(tester, photo);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);
        expect(files, hasLength(1));
        expect(File(files.single.path).existsSync(), isFalse);
        expect(tmp.listSync(), isEmpty);
      });

      testWidgets('is waiting until the photo has been read', (tester) async {
        await tester.binding.setSurfaceSize(const Size(420, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await pumpCatalog(
          tester,
          TryColorScreen(photo: photo, shades: const [_pink], initial: _pink),
          repo,
        );
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('try-share')))
              .onPressed,
          isNull,
        );
      });

      testWidgets('a share sheet that fails says so and still cleans up',
          (tester) async {
        ShareService.fileSharer =
            (text, path, {origin}) async => throw StateError('no');
        await pumpTry(tester, photo);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);
        expect(find.text(Strings.tryShareFailed), findsOneWidget);
        expect(tmp.listSync(), isEmpty);
        // The button works again.
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('try-share')))
              .onPressed,
          isNotNull,
        );
      });

      testWidgets('a missing temp folder says so', (tester) async {
        ShareService.tempDir = () async => throw StateError('no tmp');
        await pumpTry(tester, photo);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);
        expect(files, isEmpty);
        expect(find.text(Strings.tryShareFailed), findsOneWidget);
      });

      testWidgets(
          'from the product page: photo + name, price, colors in stock, description',
          (tester) async {
        PhotoCapture.taker = () async => PhotoCaptureResult.photo(photo);
        await open(tester, _rich());
        await tester.ensureVisible(find.byKey(_tryKey));
        await tester.tap(find.byKey(_tryKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        // All three colors can be tried (the brown one is sold out)...
        expect(find.byKey(const ValueKey('shade-بني')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);

        expect(files, hasLength(1));
        final lines = files.single.text.split('\n');
        expect(lines.first, startsWith('أحمر شفاه — '));
        expect(lines.first, contains('20,000'));
        // ...but only colors that can be bought are listed.
        expect(lines[1], Strings.shareColors(['وردي', 'أحمر']));
        expect(files.single.text.contains('بني'), isFalse);
        expect(lines[2], 'أحمر شفاه كريمي يدوم طويلًا');
        expect(lines, hasLength(3)); // no SITE_URL yet: no link line
        expect(files.single.bytes, isNotEmpty);
        // It went out as one file share, not as the plain text share.
        expect(shared, isEmpty);
      });
    });
  });

  group('TryOnPainter', () {
    const side = 100;

    Future<ui.Image> skin() async {
      final codec = await ui.instantiateImageCodec(await _png());
      return (await codec.getNextFrame()).image;
    }

    Future<ByteData> render(
      ui.Image image,
      List<Stripe> stripes, {
      int? selected,
    }) async {
      final rec = ui.PictureRecorder();
      TryOnPainter(image: image, stripes: stripes, selected: selected)
          .paint(Canvas(rec), const Size(100, 100));
      final out = await rec.endRecording().toImage(side, side);
      return (await out.toByteData())!;
    }

    int pixel(ByteData d, int x, int y) {
      final o = (y * side + x) * 4;
      return (d.getUint8(o) << 24) |
          (d.getUint8(o + 1) << 16) |
          (d.getUint8(o + 2) << 8) |
          d.getUint8(o + 3);
    }

    Stripe at(TryOnShade shade, StickerPose pose) =>
        Stripe(shade: shade, slot: 0, pose: pose);

    test('the stripe is a long thin shape, about 5:1', () {
      final b = TryOnPainter.stripe(
        stripeHalfLength * 100,
        stripeHalfThickness * 100,
      ).getBounds();
      expect(b.width, closeTo(36, 0.01)); // 36% of the photo's width
      expect(b.height, closeTo(7, 0.01)); // 7%
      expect(b.width / b.height, closeTo(5.14, 0.05));
      expect(b.center, Offset.zero);
    });

    test('is a stroke, not a blob: tinted along its length, clean beside it',
        () async {
      final image = await skin();
      final bare = await render(image, const []);
      final tinted = await render(image, [at(_red, const StickerPose())]);
      // Along the length (18 px from the middle each way)...
      for (final x in [34, 50, 66]) {
        expect(pixel(tinted, x, 50), isNot(pixel(bare, x, 50)), reason: 'x=$x');
      }
      // ...but a round blob of that length would also cover these:
      for (final y in [41, 44, 56, 59]) {
        expect(pixel(tinted, 50, y), pixel(bare, 50, y), reason: 'y=$y');
      }
      // Past the tips, nothing.
      expect(pixel(tinted, 80, 50), pixel(bare, 80, 50));
      expect(pixel(tinted, 20, 50), pixel(bare, 20, 50));
    });

    test('multiply only darkens the skin under it', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final tinted = await render(image, [at(_red, const StickerPose())]);
      final b = pixel(bare, 50, 50);
      final t = pixel(tinted, 50, 50);
      for (final shift in [24, 16, 8]) {
        expect((t >> shift) & 0xFF, lessThanOrEqualTo((b >> shift) & 0xFF));
      }
    });

    test('rotation turns the stripe', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final upright = await render(
        image,
        [at(_red, const StickerPose(rotation: math.pi / 2))],
      );
      expect(pixel(upright, 50, 36), isNot(pixel(bare, 50, 36)));
      expect(pixel(upright, 50, 64), isNot(pixel(bare, 50, 64)));
      expect(pixel(upright, 66, 50), pixel(bare, 66, 50));
    });

    test('scale lengthens it', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final big = await render(
        image,
        [at(_red, const StickerPose(scale: 2))],
      );
      expect(pixel(big, 80, 50), isNot(pixel(bare, 80, 50))); // past the old tip
    });

    test('each stripe is drawn in its own color and place', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final two = await render(image, [
        at(_red, const StickerPose(center: Offset(0.5, 0.25))),
        at(_brown, const StickerPose(center: Offset(0.5, 0.75))),
      ]);
      expect(pixel(two, 50, 25), isNot(pixel(bare, 50, 25)));
      expect(pixel(two, 50, 75), isNot(pixel(bare, 50, 75)));
      expect(pixel(two, 50, 25), isNot(pixel(two, 50, 75))); // two colors
      expect(pixel(two, 50, 50), pixel(bare, 50, 50)); // nothing between them
    });

    test('only the selected stripe gets an outline', () async {
      final image = await skin();
      final stripes = [
        at(_red, const StickerPose(center: Offset(0.5, 0.25))),
        at(_brown, const StickerPose(center: Offset(0.5, 0.75))),
      ];
      final none = await render(image, stripes);
      final first = await render(image, stripes, selected: 0);
      // The outline runs along the stripe's edge (y ≈ 25 ± 3.5).
      expect(pixel(first, 50, 22), isNot(pixel(none, 50, 22)));
      expect(pixel(first, 50, 78), pixel(none, 50, 78)); // 2nd has none
    });

    test('repaints only when something changed', () async {
      final image = await skin();
      final base =
          TryOnPainter(image: image, stripes: [at(_red, const StickerPose())]);
      bool changed(TryOnPainter o) => o.shouldRepaint(base);
      expect(
        changed(
          TryOnPainter(image: image, stripes: [at(_red, const StickerPose())]),
        ),
        isFalse,
      );
      expect(
        changed(
          TryOnPainter(image: image, stripes: [at(_brown, const StickerPose())]),
        ),
        isTrue,
      );
      expect(
        changed(
          TryOnPainter(
            image: image,
            stripes: [at(_red, const StickerPose(scale: 2))],
          ),
        ),
        isTrue,
      );
      expect(
        changed(
          TryOnPainter(
            image: image,
            stripes: [at(_red, const StickerPose())],
            selected: 0,
          ),
        ),
        isTrue,
      );
      expect(changed(TryOnPainter(image: image, stripes: const [])), isTrue);
    });

    test('renderTryOnPng keeps the photo size and encodes a PNG', () async {
      final image = await skin();
      final png = await renderTryOnPng(image, [at(_red, const StickerPose())]);
      expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      final decoded =
          (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
      expect((decoded.width, decoded.height), (image.width, image.height));
    });
  });
}
