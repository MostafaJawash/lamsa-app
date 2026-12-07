import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/platform/photo_capture.dart';
import 'package:lamsa_app/core/platform/share_service.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/try_on.dart';
import 'package:lamsa_app/features/catalog/presentation/product_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/try_color_screen.dart';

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

TryOnPainter _painter(WidgetTester tester) => tester
    .widget<CustomPaint>(find.byKey(const ValueKey('try-painter')))
    .painter! as TryOnPainter;

void main() {
  late FakeCatalogApi api;
  late CatalogRepository repo;
  late List<String> shared;
  late List<ui.Rect?> origins;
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
    PhotoCapture.taker = () async => const PhotoCaptureResult.cancelled();
    photo = (await _png());
  });

  tearDown(() {
    // The real implementations again, for any other test in this isolate.
    ShareService.sharer = (text, {origin}) async {};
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
      expect(screen.shade.name, 'أحمر');
      expect(screen.shade.hex, '#CC0000');
      expect(find.text(Strings.tryTitle('أحمر')), findsOneWidget);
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
    const shade = TryOnShade(name: 'وردي', hex: '#FF99AA');

    Future<void> pumpTry(WidgetTester tester, Uint8List bytes) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpCatalog(
        tester,
        TryColorScreen(photo: bytes, shade: shade),
        repo,
      );
      // Decoding the photo is real async work.
      await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 100),
          ));
      await tester.pumpAndSettle();
    }

    testWidgets('paints the shade color on the photo, centered by default',
        (tester) async {
      await pumpTry(tester, photo);
      final p = _painter(tester);
      expect(p.color, const Color(0xFFFF99AA));
      expect(p.pose, const StickerPose());
      expect(find.text(Strings.tryHint), findsOneWidget);
      expect(find.text(Strings.tryDisclaimer), findsOneWidget);
    });

    testWidgets('dragging moves the sticker', (tester) async {
      await pumpTry(tester, photo);
      final box = tester.getRect(find.byKey(const ValueKey('try-painter')));
      await tester.drag(
        find.byKey(const ValueKey('try-canvas')),
        Offset(box.width * 0.2, box.height * 0.1),
      );
      await tester.pumpAndSettle();
      final c = _painter(tester).pose.center;
      expect(c.dx, closeTo(0.7, 0.05));
      expect(c.dy, closeTo(0.6, 0.05));
    });

    testWidgets('a two-finger pinch and twist resizes and rotates it',
        (tester) async {
      await pumpTry(tester, photo);
      final at = tester.getCenter(find.byKey(const ValueKey('try-canvas')));
      final a = await tester.startGesture(at - const Offset(20, 0), pointer: 1);
      final b = await tester.startGesture(at + const Offset(20, 0), pointer: 2);
      // Spread apart (bigger) and turn a quarter around the center.
      await a.moveTo(at - const Offset(0, 40));
      await b.moveTo(at + const Offset(0, 40));
      await tester.pump();
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      final pose = _painter(tester).pose;
      expect(pose.scale, greaterThan(1.5));
      expect(pose.rotation.abs(), greaterThan(1));
    });

    testWidgets('the buttons resize, rotate and reset', (tester) async {
      await pumpTry(tester, photo);
      await tester.tap(find.byKey(const ValueKey('try-bigger')));
      await tester.tap(find.byKey(const ValueKey('try-rotate-right')));
      await tester.pump();
      var pose = _painter(tester).pose;
      expect(pose.scale, greaterThan(1));
      expect(pose.rotation, greaterThan(0));

      await tester.tap(find.byKey(const ValueKey('try-smaller')));
      await tester.tap(find.byKey(const ValueKey('try-smaller')));
      await tester.tap(find.byKey(const ValueKey('try-rotate-left')));
      await tester.tap(find.byKey(const ValueKey('try-rotate-left')));
      await tester.pump();
      pose = _painter(tester).pose;
      expect(pose.scale, lessThan(1));
      expect(pose.rotation, lessThan(0));

      await tester.tap(find.byKey(const ValueKey('try-reset')));
      await tester.pump();
      expect(_painter(tester).pose, const StickerPose());
    });

    testWidgets('size never goes past its limits', (tester) async {
      await pumpTry(tester, photo);
      for (var i = 0; i < 30; i++) {
        await tester.tap(find.byKey(const ValueKey('try-bigger')));
      }
      await tester.pump();
      expect(_painter(tester).pose.scale, StickerPose.maxScale);
      for (var i = 0; i < 60; i++) {
        await tester.tap(find.byKey(const ValueKey('try-smaller')));
      }
      await tester.pump();
      expect(_painter(tester).pose.scale, StickerPose.minScale);
    });

    testWidgets('retake swaps the photo and resets the sticker',
        (tester) async {
      await pumpTry(tester, photo);
      await tester.tap(find.byKey(const ValueKey('try-bigger')));
      await tester.pump();
      final before = _painter(tester).image;

      final second = await tester.runAsync(() => _png(w: 60, h: 20));
      PhotoCapture.taker = () async => PhotoCaptureResult.photo(second!);
      await tester.tap(find.byKey(const ValueKey('try-retake')));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();

      final p = _painter(tester);
      expect(p.image, isNot(before));
      expect(p.image.width, 60);
      expect(p.pose, const StickerPose());
    });

    testWidgets('cancelling a retake keeps the photo and placement',
        (tester) async {
      await pumpTry(tester, photo);
      await tester.tap(find.byKey(const ValueKey('try-bigger')));
      await tester.pump();
      final before = _painter(tester);
      await tester.tap(find.byKey(const ValueKey('try-retake')));
      await tester.pumpAndSettle();
      expect(_painter(tester).image, before.image);
      expect(_painter(tester).pose, before.pose);
    });

    testWidgets('a refused camera on retake explains and keeps the photo',
        (tester) async {
      await pumpTry(tester, photo);
      PhotoCapture.taker =
          () async => const PhotoCaptureResult.failed(PhotoCaptureError.denied);
      await tester.tap(find.byKey(const ValueKey('try-retake')));
      await tester.pumpAndSettle();
      expect(find.text(Strings.tryCameraDenied), findsOneWidget);
      expect(find.byKey(const ValueKey('try-painter')), findsOneWidget);
    });

    testWidgets('bytes that are not an image show a message, not a crash',
        (tester) async {
      await pumpTry(tester, Uint8List.fromList([1, 2, 3, 4]));
      expect(find.text(Strings.tryPhotoBroken), findsOneWidget);
      expect(find.byKey(const ValueKey('try-painter')), findsNothing);
    });
  });

  group('TryOnPainter', () {
    Future<ByteData> render(ui.Image image, StickerPose pose, Color color) async {
      final rec = ui.PictureRecorder();
      const size = Size(100, 100);
      TryOnPainter(image: image, color: color, pose: pose)
          .paint(Canvas(rec), size);
      final out = await rec.endRecording().toImage(100, 100);
      return (await out.toByteData())!;
    }

    int pixel(ByteData d, int x, int y) {
      final o = (y * 100 + x) * 4;
      return (d.getUint8(o) << 24) |
          (d.getUint8(o + 1) << 16) |
          (d.getUint8(o + 2) << 8) |
          d.getUint8(o + 3);
    }

    Future<ui.Image> skin() async {
      final codec = await ui.instantiateImageCodec(await _png());
      return (await codec.getNextFrame()).image;
    }

    test('tints the photo under the sticker and leaves the rest alone',
        () async {
      final image = await skin();
      final plain = await render(
        image,
        const StickerPose(center: Offset(-9, -9)), // clamped to a corner
        const Color(0xFF000000),
      );
      final tinted = await render(
        image,
        const StickerPose(),
        const Color(0xFFFF3366),
      );
      // Middle of the sticker differs from the bare photo...
      expect(pixel(tinted, 50, 50), isNot(pixel(plain, 50, 50)));
      // ...and multiply only darkens: no channel gets brighter than the skin.
      final skinPx = pixel(plain, 50, 50);
      final t = pixel(tinted, 50, 50);
      for (final shift in [24, 16, 8]) {
        expect((t >> shift) & 0xFF, lessThanOrEqualTo((skinPx >> shift) & 0xFF));
      }
      // Far corner is untouched.
      expect(pixel(tinted, 98, 98), pixel(plain, 98, 98));
    }, skip: false);

    test('moving the sticker moves the tint', () async {
      final image = await skin();
      final moved = await render(
        image,
        const StickerPose(center: Offset(0.2, 0.2)),
        const Color(0xFFFF3366),
      );
      final bare = await render(
        image,
        const StickerPose(center: Offset(-9, -9)),
        const Color(0xFF000000),
      );
      expect(pixel(moved, 20, 20), isNot(pixel(bare, 20, 20)));
      expect(pixel(moved, 80, 80), pixel(bare, 80, 80));
    });

    test('repaints only when something changed', () async {
      final image = await skin();
      final p = TryOnPainter(
        image: image,
        color: const Color(0xFF112233),
        pose: const StickerPose(),
      );
      bool changed(TryOnPainter o) => o.shouldRepaint(p);
      expect(
        changed(TryOnPainter(
          image: image,
          color: const Color(0xFF112233),
          pose: const StickerPose(),
        )),
        isFalse,
      );
      expect(
        changed(TryOnPainter(
          image: image,
          color: const Color(0xFF445566),
          pose: const StickerPose(),
        )),
        isTrue,
      );
      expect(
        changed(TryOnPainter(
          image: image,
          color: const Color(0xFF112233),
          pose: const StickerPose(scale: 2),
        )),
        isTrue,
      );
    });
  });
}
