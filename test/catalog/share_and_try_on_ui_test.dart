import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/images/image_urls.dart';
import 'package:lamsa_app/core/platform/photo_capture.dart';
import 'package:lamsa_app/core/platform/share_service.dart';
import 'package:lamsa_app/core/network/app_env.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/widgets/share_icon.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/data/share_text.dart';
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

const _productImage = 'https://img.example/lipstick-large.webp';
const _variantImage = 'https://img.example/red-large.webp';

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

/// A product with a description, a sold-out third color and pictures: the
/// pink variant shows the product picture, the red one its own.
ProductDetail _rich() => const ProductDetail(
      id: 5,
      slug: 'lipstick',
      name: 'أحمر شفاه',
      type: ProductType.variable,
      currency: 'SYP',
      price: '20000.00',
      description: 'أحمر شفاه   كريمي\nيدوم طويلًا',
      images: [
        ProductImage(
          id: 1,
          urls: ImageUrls(medium: 'https://img.example/lipstick-m.webp', large: _productImage),
        ),
        ProductImage(id: 2, urls: ImageUrls(large: _variantImage)),
      ],
      variantOptions: [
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
        Variant(
          id: 1,
          options: {'color': 'وردي'},
          currency: 'SYP',
          price: '20000.00',
          currentPrice: '20000.00',
          stockStatus: StockStatus.inStock,
          imageIds: [1],
        ),
        Variant(
          id: 2,
          options: {'color': 'أحمر'},
          currency: 'SYP',
          price: '45000.00',
          currentPrice: '45000.00',
          stockStatus: StockStatus.inStock,
          imageIds: [2],
        ),
        Variant(
          id: 3,
          options: {'color': 'بني'},
          currency: 'SYP',
          price: '45000.00',
          currentPrice: '45000.00',
          stockStatus: StockStatus.out,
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

/// A small solid PNG made the way the camera (or the shop's pictures) would
/// hand one over.
Future<Uint8List> _png({
  int w = 40,
  int h = 30,
  ui.Color color = const ui.Color(0xFFE8B98F),
}) async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = color,
  );
  final image = await rec.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// The color the shop's product picture is in these tests (never the skin
/// color of the shopper's hand photo).
const _productBlue = ui.Color(0xFF3366CC);

const _pink = TryOnShade(name: 'وردي', hex: '#FF99AA');
const _red = TryOnShade(name: 'أحمر', hex: '#CC0000');
const _brown = TryOnShade(name: 'بني', hex: '#663300');

List<Stroke> _strokes(WidgetTester tester) => _painter(tester).strokes;

TryOnPainter _painter(WidgetTester tester) => tester
    .widget<CustomPaint>(find.byKey(const ValueKey('try-painter')))
    .painter! as TryOnPainter;

/// Real engine/file/network-ish work happens off the test clock: give it
/// real time in several rounds (download, decode, write, share, delete).
Future<void> settleReal(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump();
  }
  // The cached network images schedule a 10 s clean-up timer: let it fire.
  await tester.pump(const Duration(seconds: 11));
}

Future<ui.Image> decodePng(WidgetTester tester, Uint8List bytes) async {
  return (await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  }))!;
}

/// The RGB (0xRRGGBB) of the middle pixel of a decoded image.
Future<int> middlePixel(WidgetTester tester, ui.Image image) async {
  final data = (await tester.runAsync(() => image.toByteData()))!;
  final o = ((image.height ~/ 2) * image.width + image.width ~/ 2) * 4;
  return (data.getUint8(o) << 16) | (data.getUint8(o + 1) << 8) | data.getUint8(o + 2);
}

void main() {
  late FakeCatalogApi api;
  late CatalogRepository repo;
  late List<String> shared;
  late List<ui.Rect?> origins;
  late List<({String text, String path, Uint8List bytes})> files;
  late List<String> fetched;
  late Uint8List photo;
  late Directory tmp;

  setUp(() async {
    api = FakeCatalogApi();
    repo = CatalogRepository(api);
    shared = [];
    origins = [];
    files = [];
    fetched = [];
    ShareService.sharer = (text, {origin}) async {
      shared.add(text);
      origins.add(origin);
    };
    ShareService.fileSharer = (text, path, {origin}) async {
      files.add((text: text, path: path, bytes: File(path).readAsBytesSync()));
    };
    ShareService.imageFetcher = (url) async {
      fetched.add(url);
      return _png(w: 16, h: 16, color: _productBlue);
    };
    tmp = Directory.systemTemp.createTempSync('lamsa_ui_share_test');
    ShareService.tempDir = () async => tmp;
    // The gallery's cached network images ask the platform for a folder.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
    PhotoCapture.taker = () async => const PhotoCaptureResult.cancelled();
    photo = await _png();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    // Harmless stand-ins for any other test in this isolate.
    ShareService.sharer = (text, {origin}) async {};
    ShareService.fileSharer = (text, path, {origin}) async {};
    PhotoCapture.taker = () async => const PhotoCaptureResult.cancelled();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<void> open(WidgetTester tester, ProductDetail p) async {
    await tallSurface(tester);
    api.detail = p;
    await pumpCatalog(tester, ProductScreen(slug: p.slug), repo);
    await tester.pumpAndSettle();
  }

  group('plain share button (product page)', () {
    testWidgets('is in the app bar, with the share icon',
        (tester) async {
      await open(tester, _lipstick());
      final button = find.descendant(
        of: find.byType(AppBar),
        matching: find.byKey(_shareKey),
      );
      expect(button, findsOneWidget);
      expect(
        find.descendant(of: button, matching: find.byType(ShareIcon)),
        findsOneWidget,
      );
    });

    testWidgets('shares name, price, colors in stock, and the store footer',
        (tester) async {
      await open(tester, _lipstick());
      await tester.tap(find.byKey(_shareKey));
      await settleReal(tester);

      expect(shared, hasLength(1)); // no picture on this product: text only
      final parts = shared.single.split('\n\n');
      final body = parts.first.split('\n');
      expect(body, hasLength(3)); // name — price, colors, product link
      expect(body[0], startsWith('أحمر شفاه — '));
      expect(body[0], contains('20,000'));
      expect(body[1], Strings.shareColors(['وردي', 'أحمر']));
      // No real links configured yet: the placeholders are used.
      expect(body, hasLength(3)); // + the product link
      expect(body[2], '${AppEnv.siteUrl}/p/lipstick');
      expect(parts.last, [
        Strings.shareTaglineStore,
        Strings.shareWeb(AppEnv.siteUrl),
        Strings.shareApp(AppEnv.appUrl),
        Strings.shareFacebook(AppEnv.facebookUrl),
        Strings.shareInstagram(AppEnv.instagramUrl),
      ].join('\n'));
      expect(origins.single, isNotNull); // iPad popover anchor
      expect(files, isEmpty);
      expect(fetched, isEmpty);
    });

    testWidgets('also shares the description', (tester) async {
      api.detail = _rich();
      await open(tester, _rich());
      await tester.tap(find.byKey(_shareKey));
      await settleReal(tester);
      final body = files.single.text.split('\n\n').first.split('\n');
      expect(body, hasLength(4)); // name, colors, description, link
      expect(body[2], 'أحمر شفاه كريمي يدوم طويلًا'); // whitespace collapsed
    });

    testWidgets('attaches the product\'s own picture, never anything else',
        (tester) async {
      await open(tester, _rich());
      await tester.tap(find.byKey(_shareKey));
      await settleReal(tester);

      expect(fetched, [_productImage]); // pink variant's first image, large
      expect(shared, isEmpty); // one share, with the file
      expect(files, hasLength(1));
      final bytes = files.single.bytes;
      expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      final image = await decodePng(tester, bytes);
      expect(await middlePixel(tester, image), 0x3366CC); // the product blue
      expect(File(files.single.path).existsSync(), isFalse); // cleaned up
    });

    testWidgets('the picture follows the selected color', (tester) async {
      await open(tester, _rich());
      await tester.tap(find.byTooltip('أحمر'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_shareKey));
      await settleReal(tester);
      expect(fetched, [_variantImage]);
      expect(files.single.text, contains('45,000'));
    });

    testWidgets('a picture that cannot be downloaded still shares the text',
        (tester) async {
      ShareService.imageFetcher = (url) async => throw StateError('offline');
      await open(tester, _rich());
      await tester.tap(find.byKey(_shareKey));
      await settleReal(tester);
      expect(files, isEmpty);
      expect(shared, hasLength(1));
      expect(shared.single, contains('أحمر شفاه — '));
      expect(find.text(Strings.productShareFailed), findsNothing);
    });

    testWidgets('works for a product without variants', (tester) async {
      await open(tester, _plain());
      await tester.tap(find.byKey(_shareKey));
      await settleReal(tester);
      expect(shared.single, contains('شامبو'));
      expect(shared.single, contains('9,000'));
      expect(shared.single, contains(Strings.shareTaglineStore));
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
      await settleReal(tester);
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

    testWidgets('a photo opens the try-on screen with the brush loaded',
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
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(taken, 1);
      final screen = tester.widget<TryColorScreen>(find.byType(TryColorScreen));
      expect(screen.initial.name, 'أحمر');
      expect(screen.initial.hex, '#CC0000');
      expect(screen.shades.map((s) => s.name), ['وردي', 'أحمر']);
      expect(find.text(Strings.tryTitle('أحمر')), findsOneWidget);
      // Nothing is on the photo yet: the red brush is loaded.
      expect(_strokes(tester), isEmpty);
      expect(find.text(Strings.tryHintPaint('أحمر')), findsOneWidget);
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
      String? shareImageUrl,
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
          shareImageUrl: shareImageUrl,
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

    /// A point of the photo box given as shares (0..1) of its width/height.
    Offset on(WidgetTester tester, double fx, double fy) {
      final box = canvas(tester);
      return box.topLeft + Offset(box.width * fx, box.height * fy);
    }

    /// Drags a finger over [waypoints] (shares of the photo box), in small
    /// steps like a real finger, then lifts it. Returns where it started.
    Future<TestGesture> drag(
      WidgetTester tester,
      List<Offset> waypoints, {
      bool lift = true,
    }) async {
      final pts = [for (final w in waypoints) on(tester, w.dx, w.dy)];
      final g = await tester.startGesture(pts.first);
      for (var i = 1; i < pts.length; i++) {
        final steps = math.max(1, ((pts[i] - pts[i - 1]).distance / 8).ceil());
        for (var s = 1; s <= steps; s++) {
          await g.moveTo(Offset.lerp(pts[i - 1], pts[i], s / steps)!);
        }
      }
      if (lift) {
        await g.up();
        await tester.pump();
      }
      return g;
    }

    /// Loads [shade]'s brush and paints a horizontal stroke at [y].
    Future<void> brush(
      WidgetTester tester,
      TryOnShade shade, {
      double y = 0.5,
      double from = 0.2,
      double to = 0.8,
    }) async {
      final loaded =
          find.text(Strings.tryHintPaint(shade.name)).evaluate().isNotEmpty;
      if (!loaded) {
        await tester.tap(find.byKey(ValueKey('shade-${shade.name}')));
        await tester.pump();
      }
      await drag(tester, [Offset(from, y), Offset(to, y)]);
      // A freshly painted stroke is not outlined; tap it to select it.
      await tester.tapAt(on(tester, (from + to) / 2, y));
      await tester.pump();
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pump();
    }

    BoxDecoration decorationOf(WidgetTester tester, TryOnShade shade) =>
        tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: find.descendant(
                      of: find.byKey(ValueKey('shade-${shade.name}')),
                      matching: find.byType(RoundThumb),
                    ),
                    matching: find.byType(DecoratedBox),
                  )
                  .first,
            )
            .decoration as BoxDecoration;

    Border borderOf(WidgetTester tester, TryOnShade shade) =>
        decorationOf(tester, shade).border! as Border;

    testWidgets('starts with the brush of the shade the shopper came with',
        (tester) async {
      await pumpTry(tester, photo, initial: _red);
      expect(_strokes(tester), isEmpty);
      expect(_painter(tester).selected, isNull);
      expect(find.text(Strings.tryHintPaint('أحمر')), findsOneWidget);
      expect(find.byKey(const ValueKey('try-paint-surface')), findsOneWidget);
      expect(find.text(Strings.tryDisclaimer), findsOneWidget);
      // No ✕ yet, and nothing to resize.
      expect(find.byKey(const ValueKey('stripe-remove')), findsNothing);
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('try-bigger')))
            .onPressed,
        isNull,
      );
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
          expect(decorationOf(tester, shade).shape, BoxShape.circle);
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

      testWidgets('exact 40 x 40 circles, like the gallery thumbnails',
          (tester) async {
        await pumpTry(tester, photo);
        final thumbs = find.descendant(
          of: find.byKey(const ValueKey('shade-tray')),
          matching: find.byType(RoundThumb),
        );
        expect(thumbs, findsNWidgets(3));
        for (var i = 0; i < 3; i++) {
          final circle = tester.getSize(
            find
                .descendant(
                  of: thumbs.at(i),
                  matching: find.byKey(RoundThumb.circleKey),
                )
                .first,
          );
          expect(circle.width, circle.height);
          expect(circle.width, ProductGallery.thumbSize);
        }
        final c = tester.element(thumbs.first).lamsa;
        // The loaded brush: accent border, 2 px, like the gallery's current thumb.
        expect(borderOf(tester, _pink).top.color, c.accent);
        expect(borderOf(tester, _pink).top.width, 2);
        // The others: surface-colored 1.5 px border.
        expect(borderOf(tester, _red).top.color, c.surface);
        expect(borderOf(tester, _red).top.width, 1.5);
        // In the same translucent pill.
        expect(find.byType(ThumbPill), findsOneWidget);
      });

      testWidgets('a check marks the colors that are on the photo',
          (tester) async {
        await pumpTry(tester, photo);
        expect(find.byIcon(Icons.check), findsNothing);
        await brush(tester, _pink);
        expect(find.byIcon(Icons.check), findsOneWidget);
        await brush(tester, _red, y: 0.3);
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

    group('painting', () {
      testWidgets('a drag paints a stroke exactly along the finger\'s path',
          (tester) async {
        await pumpTry(tester, photo);
        final box = canvas(tester);
        await drag(tester, [
          const Offset(0.2, 0.5),
          const Offset(0.5, 0.3),
          const Offset(0.8, 0.5),
        ]);
        final strokes = _strokes(tester);
        expect(strokes, hasLength(1));
        final s = strokes.single;
        expect(s.shade, _pink);
        // It starts where the finger touched down (no touch-slop gap)...
        final start = s.toPixels(s.shape.points.first, box.size);
        expect(start.dx, closeTo(box.width * 0.2, 1.5));
        expect(start.dy, closeTo(box.height * 0.5, 1.5));
        // ...ends where it lifted...
        final end = s.endPixels(box.size);
        expect(end.dx, closeTo(box.width * 0.8, 1.5));
        expect(end.dy, closeTo(box.height * 0.5, 1.5));
        // ...and bends with the path (peak at the middle).
        final ys = [
          for (final p in s.shape.points) s.toPixels(p, box.size).dy,
        ];
        expect(ys.reduce(math.min), closeTo(box.height * 0.3, 3));
      });

      testWidgets('the stroke shows up live under the finger', (tester) async {
        await pumpTry(tester, photo);
        final finger = await drag(
          tester,
          [const Offset(0.2, 0.5), const Offset(0.6, 0.5)],
          lift: false,
        );
        await tester.pump();
        final live = _painter(tester).live;
        expect(live, isNotNull);
        expect(live!.shade, _pink);
        expect(live.points.length, greaterThan(3));
        expect(_strokes(tester), isEmpty); // not finished yet
        // Lift: the live stroke becomes a real one.
        await finger.up();
        await tester.pump();
        expect(_painter(tester).live, isNull);
        expect(_strokes(tester), hasLength(1));
      });

      testWidgets('lifting the finger finishes it: no outline, brush put down',
          (tester) async {
        await pumpTry(tester, photo);
        await drag(tester, [const Offset(0.2, 0.5), const Offset(0.8, 0.5)]);
        expect(_strokes(tester), hasLength(1));
        expect(_painter(tester).live, isNull);
        // Painted, but not outlined and no ✕ until it is tapped.
        expect(_painter(tester).selected, isNull);
        expect(find.byKey(const ValueKey('stripe-remove')), findsNothing);
        expect(find.byKey(const ValueKey('try-paint-surface')), findsNothing);
        expect(find.byKey(const ValueKey('try-canvas')), findsOneWidget);
        expect(find.text(Strings.tryHint), findsOneWidget);
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('try-bigger')))
              .onPressed,
          isNull,
        );
        // Tapping the stroke outlines it and shows the ✕ and the tools.
        await tester.tapAt(on(tester, 0.5, 0.5));
        await tester.pump();
        expect(_painter(tester).selected, 0);
        expect(find.byKey(const ValueKey('stripe-remove')), findsOneWidget);
        expect(borderOf(tester, _pink).top.width, 2);
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('try-bigger')))
              .onPressed,
          isNotNull,
        );
      });

      testWidgets('tapping outside the stroke takes the outline away again',
          (tester) async {
        await pumpTry(tester, photo);
        await drag(tester, [const Offset(0.2, 0.5), const Offset(0.8, 0.5)]);
        await tester.tapAt(on(tester, 0.5, 0.5));
        await tester.pump();
        expect(_painter(tester).selected, 0);
        await tester.tapAt(on(tester, 0.5, 0.9));
        await tester.pump();
        expect(_painter(tester).selected, isNull);
        expect(find.byKey(const ValueKey('stripe-remove')), findsNothing);
        expect(_strokes(tester), hasLength(1)); // the stroke itself stays
      });

      testWidgets('a tap or a tiny drag paints nothing; the brush stays loaded',
          (tester) async {
        await pumpTry(tester, photo);
        await tester.tapAt(on(tester, 0.5, 0.5));
        await tester.pump();
        await drag(tester, [const Offset(0.5, 0.5), const Offset(0.52, 0.5)]);
        expect(_strokes(tester), isEmpty);
        expect(find.byKey(const ValueKey('try-paint-surface')), findsOneWidget);
        expect(find.text(Strings.tryHintPaint('وردي')), findsOneWidget);
        // A real drag still works afterwards.
        await drag(tester, [const Offset(0.2, 0.5), const Offset(0.8, 0.5)]);
        expect(_strokes(tester), hasLength(1));
      });

      testWidgets('a cancelled touch discards the stroke', (tester) async {
        await pumpTry(tester, photo);
        final g = await tester.startGesture(on(tester, 0.2, 0.5));
        await g.moveTo(on(tester, 0.5, 0.5));
        await g.moveTo(on(tester, 0.8, 0.5));
        await g.cancel();
        await tester.pump();
        expect(_strokes(tester), isEmpty);
        expect(_painter(tester).live, isNull);
        expect(find.byKey(const ValueKey('try-paint-surface')), findsOneWidget);
      });

      testWidgets('only the first finger paints', (tester) async {
        await pumpTry(tester, photo);
        final first = await tester.startGesture(on(tester, 0.2, 0.3), pointer: 1);
        final second = await tester.startGesture(on(tester, 0.2, 0.8), pointer: 2);
        for (var i = 1; i <= 10; i++) {
          await first.moveTo(on(tester, 0.2 + 0.06 * i, 0.3));
          await second.moveTo(on(tester, 0.2 + 0.06 * i, 0.8));
        }
        await second.up();
        await first.up();
        await tester.pump();
        final box = canvas(tester);
        final strokes = _strokes(tester);
        expect(strokes, hasLength(1));
        // The stroke is the upper finger's line, not the lower one's.
        expect(
          strokes.single.endPixels(box.size).dy,
          closeTo(box.height * 0.3, 2),
        );
      });

      testWidgets('a finger that leaves the photo is held at its edge',
          (tester) async {
        await pumpTry(tester, photo);
        final box = canvas(tester);
        final g = await tester.startGesture(on(tester, 0.5, 0.5));
        for (var i = 1; i <= 12; i++) {
          await g.moveTo(on(tester, 0.5 + 0.1 * i, 0.5)); // way past the edge
        }
        await g.up();
        await tester.pump();
        final end = _strokes(tester).single.endPixels(box.size);
        expect(end.dx, closeTo(box.width, 1.5));
      });

      testWidgets('a wobbly drag is smoothed', (tester) async {
        await pumpTry(tester, photo);
        final box = canvas(tester);
        final start = on(tester, 0.15, 0.5);
        final g = await tester.startGesture(start);
        for (var i = 1; i <= 36; i++) {
          await g.moveTo(
            start + Offset(i * 7.0, i.isEven ? 4 : -4),
          );
        }
        await g.up();
        await tester.pump();
        final s = _strokes(tester).single;
        final ys = [for (final p in s.shape.points) s.toPixels(p, box.size).dy];
        final spread = ys.reduce(math.max) - ys.reduce(math.min);
        expect(spread, lessThan(8)); // raw wobble was 8 px peak to peak
      });

      testWidgets('while the brush is loaded a drag never moves a stroke',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink);
        final before = _strokes(tester).single;
        await tap(tester, 'shade-أحمر'); // load red; pink stays on the photo
        await drag(tester, [const Offset(0.2, 0.5), const Offset(0.8, 0.5)]);
        final strokes = _strokes(tester);
        expect(strokes, hasLength(2));
        expect(strokes[0], before); // the pink one did not move
        expect(strokes[1].shade, _red);
      });
    });

    group('loading a brush', () {
      testWidgets('tapping a swatch loads its brush (ring + hint)',
          (tester) async {
        await pumpTry(tester, photo);
        await tap(tester, 'shade-أحمر');
        expect(find.text(Strings.tryHintPaint('أحمر')), findsOneWidget);
        expect(borderOf(tester, _red).top.width, 2);
        expect(borderOf(tester, _pink).top.width, 1.5);
        expect(_strokes(tester), isEmpty); // nothing appears by itself
      });

      testWidgets('tapping the loaded swatch again puts the brush down',
          (tester) async {
        await pumpTry(tester, photo);
        await tap(tester, 'shade-وردي');
        expect(find.byKey(const ValueKey('try-paint-surface')), findsNothing);
        expect(find.text(Strings.tryHintPick), findsOneWidget);
        expect(borderOf(tester, _pink).top.width, 1.5);
      });

      testWidgets('a color already on the photo is selected, not repainted',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.3);
        await brush(tester, _red, y: 0.7);
        expect(_painter(tester).selected, 1);
        await tap(tester, 'shade-وردي');
        expect(_strokes(tester), hasLength(2)); // no second pink stroke
        expect(_painter(tester).selected, 0);
        expect(find.byKey(const ValueKey('try-paint-surface')), findsNothing);
      });

      testWidgets('selecting a stroke puts a loaded brush down', (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.3);
        await tap(tester, 'shade-أحمر'); // red loaded
        expect(find.byKey(const ValueKey('try-paint-surface')), findsOneWidget);
        await tap(tester, 'shade-وردي'); // select pink: brush down
        expect(find.byKey(const ValueKey('try-paint-surface')), findsNothing);
        expect(_painter(tester).selected, 0);
      });
    });

    group('several colors side by side', () {
      testWidgets('every color can be painted on the same photo',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.25);
        await brush(tester, _red);
        await brush(tester, _brown, y: 0.75);
        final s = _strokes(tester);
        expect(s.map((x) => x.shade), [_pink, _red, _brown]);
        expect(s.map((x) => x.home.dy).toSet(), hasLength(3));
        expect(find.byIcon(Icons.check), findsNWidgets(3));
      });

      testWidgets('a new stroke does not disturb the others', (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.25);
        final pink = _strokes(tester).single;
        await tap(tester, 'try-bigger');
        final bigger = _strokes(tester).single;
        await brush(tester, _red, y: 0.6);
        expect(_strokes(tester).first, bigger);
        expect(_strokes(tester).first, isNot(pink));
      });
    });

    group('moving and resizing a painted stroke', () {
      testWidgets('buttons change only the selected stroke', (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.3);
        await brush(tester, _red, y: 0.7);
        await tap(tester, 'try-bigger');
        await tap(tester, 'try-rotate-right');
        var s = _strokes(tester);
        expect(s[1].pose.scale, greaterThan(1));
        expect(s[1].pose.rotation, greaterThan(0));
        expect(s[0].pose, StickerPose(center: s[0].home)); // pink untouched

        await tap(tester, 'shade-وردي');
        await tap(tester, 'try-smaller');
        await tap(tester, 'try-rotate-left');
        s = _strokes(tester);
        expect(s[0].pose.scale, lessThan(1));
        expect(s[0].pose.rotation, lessThan(0));
        expect(s[1].pose.scale, greaterThan(1)); // red kept its own size
      });

      testWidgets('dragging moves the selected stroke only', (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.25);
        await brush(tester, _red);
        final pinkBefore = _strokes(tester)[0];
        // Start on empty ground: the selected (red) stroke follows.
        await drag(tester, [const Offset(0.3, 0.9), const Offset(0.3, 0.75)]);
        await tester.pumpAndSettle();
        final s = _strokes(tester);
        expect(s[1].pose.center.dy, lessThan(s[1].home.dy)); // moved up
        expect(s[0], pinkBefore);
      });

      testWidgets('dragging a different stroke grabs that one instead',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.25);
        await brush(tester, _red, y: 0.6); // red selected
        final redBefore = _strokes(tester)[1];
        await drag(tester, [const Offset(0.5, 0.25), const Offset(0.5, 0.4)]);
        await tester.pumpAndSettle();
        expect(_painter(tester).selected, 0);
        expect(_strokes(tester)[0].pose.center.dy, greaterThan(0.3));
        expect(_strokes(tester)[1], redBefore);
      });

      testWidgets('tapping a stroke selects it, tapping empty space clears it',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.25);
        await brush(tester, _red, y: 0.6);
        expect(_painter(tester).selected, 1);
        await tester.tapAt(on(tester, 0.5, 0.25));
        await tester.pump();
        expect(_painter(tester).selected, 0);
        await tester.tapAt(on(tester, 0.05, 0.95));
        await tester.pump();
        expect(_painter(tester).selected, isNull); // cleared
      });

      testWidgets('a tap a little beside the thin stroke still selects it',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.25);
        await brush(tester, _red, y: 0.7);
        // 12 px below the line: outside the stroke, inside the touch slop.
        await tester.tapAt(on(tester, 0.5, 0.25) + const Offset(0, 12));
        await tester.pump();
        expect(_painter(tester).selected, 0);
      });

      testWidgets('two fingers resize and turn the selected stroke only',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.25);
        await brush(tester, _red, y: 0.7);
        final pinkBefore = _strokes(tester)[0];
        final p = on(tester, 0.5, 0.7);
        final a = await tester.startGesture(p - const Offset(20, 0), pointer: 1);
        final b = await tester.startGesture(p + const Offset(20, 0), pointer: 2);
        for (var i = 1; i <= 10; i++) {
          final t = i / 10;
          await a.moveTo(
            p + Offset.lerp(const Offset(-20, 0), const Offset(0, -40), t)!,
          );
          await b.moveTo(
            p + Offset.lerp(const Offset(20, 0), const Offset(0, 40), t)!,
          );
        }
        await tester.pump();
        await a.up();
        await b.up();
        await tester.pumpAndSettle();
        final s = _strokes(tester);
        // (The first touch slop of the gesture is not counted.)
        expect(s[1].pose.scale, greaterThan(1.3));
        expect(s[1].pose.rotation.abs(), greaterThan(0.5));
        expect(s[0], pinkBefore);
      });

      testWidgets('reset puts the selected stroke back where it was painted',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.3);
        await brush(tester, _red, y: 0.7);
        final redPainted = _strokes(tester)[1];
        await tap(tester, 'try-bigger');
        await tap(tester, 'try-rotate-right');
        await drag(tester, [const Offset(0.5, 0.7), const Offset(0.6, 0.5)]);
        expect(_strokes(tester)[1], isNot(redPainted));
        await tap(tester, 'try-reset');
        expect(_strokes(tester)[1], redPainted);
      });

      testWidgets('size never goes past its limits', (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink);
        for (var i = 0; i < 30; i++) {
          await tester.tap(find.byKey(const ValueKey('try-bigger')));
        }
        await tester.pump();
        expect(_strokes(tester).single.pose.scale, StickerPose.maxScale);
        for (var i = 0; i < 60; i++) {
          await tester.tap(find.byKey(const ValueKey('try-smaller')));
        }
        await tester.pump();
        expect(_strokes(tester).single.pose.scale, StickerPose.minScale);
      });
    });

    group('removing strokes', () {
      testWidgets('the ✕ on the selected stroke removes only that one',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.2);
        await brush(tester, _red);
        await brush(tester, _brown, y: 0.8);
        final pink = _strokes(tester)[0];
        final brownS = _strokes(tester)[2];
        await tester.tapAt(on(tester, 0.5, 0.5)); // select red
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        final s = _strokes(tester);
        expect(s.map((x) => x.shade), [_pink, _brown]);
        expect(s[0], pink);
        expect(s[1], brownS); // brown did not move
        expect(find.byIcon(Icons.check), findsNWidgets(2));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('shade-أحمر')),
            matching: find.byIcon(Icons.check),
          ),
          findsNothing,
        );
      });

      testWidgets('the ✕ sits at the end of the selected stroke, with a tooltip',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink);
        final box = canvas(tester);
        final end = box.topLeft + _strokes(tester).single.endPixels(box.size);
        final badge =
            tester.getCenter(find.byKey(const ValueKey('stripe-remove')));
        expect((badge - end).distance, lessThan(16));
        expect(find.byTooltip(Strings.tryRemoveStripe), findsOneWidget);
      });

      testWidgets('after removing, nothing is outlined; removing all disables the tools',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.3);
        await brush(tester, _red, y: 0.7);
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        expect(_strokes(tester).map((s) => s.shade), [_pink]);
        expect(_painter(tester).selected, isNull);
        expect(find.byKey(const ValueKey('stripe-remove')), findsNothing);
        await tester.tapAt(on(tester, 0.5, 0.3)); // select the last one
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        expect(_strokes(tester), isEmpty);
        expect(_painter(tester).selected, isNull);
        expect(find.byKey(const ValueKey('stripe-remove')), findsNothing);
        expect(find.text(Strings.tryHintPick), findsOneWidget);
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('try-bigger')))
              .onPressed,
          isNull,
        );
        // Gestures with nothing selected do nothing, and do not crash.
        await tester.dragFrom(canvas(tester).center, const Offset(40, 0));
        await tester.pump();
        expect(_strokes(tester), isEmpty);
      });

      testWidgets('a removed color can be painted again', (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.3);
        await tester.tap(find.byKey(const ValueKey('stripe-remove')));
        await tester.pump();
        expect(find.byIcon(Icons.check), findsNothing);
        await brush(tester, _pink, y: 0.6); // arms it again, then paints
        expect(_strokes(tester).single.shade, _pink);
        expect(_strokes(tester).single.home.dy, closeTo(0.6, 0.02));
      });
    });

    group('retake', () {
      testWidgets('keeps every stroke, back where it was painted',
          (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink, y: 0.3);
        await brush(tester, _red, y: 0.7);
        final painted = [..._strokes(tester)];
        await tap(tester, 'try-bigger');
        await drag(tester, [const Offset(0.5, 0.7), const Offset(0.6, 0.55)]);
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
        expect(p.strokes, painted);
      });

      testWidgets('cancelling keeps the photo and placement', (tester) async {
        await pumpTry(tester, photo);
        await brush(tester, _pink);
        await tap(tester, 'try-bigger');
        final before = _painter(tester);
        await tester.tap(find.byKey(const ValueKey('try-retake')));
        await tester.pumpAndSettle();
        expect(_painter(tester).image, before.image);
        expect(_strokes(tester), before.strokes);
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
    });

    group('share from the try-on screen', () {
      testWidgets('uses the standard share icon', (tester) async {
        await pumpTry(tester, photo);
        final share = find.byKey(const ValueKey('try-share'));
        expect(
          find.descendant(of: share, matching: find.byType(ShareIcon)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: find.byType(AppBar), matching: share),
          findsOneWidget,
        );
      });

      testWidgets('shares the PRODUCT picture and the message, not the hand photo',
          (tester) async {
        await pumpTry(
          tester,
          photo,
          shareText: 'نص المشاركة',
          shareImageUrl: _productImage,
        );
        // Even with stripes painted on the shopper's photo.
        await brush(tester, _pink, y: 0.3);
        await brush(tester, _red, y: 0.7);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);

        expect(fetched, [_productImage]);
        expect(shared, isEmpty);
        expect(files, hasLength(1));
        expect(files.single.text, 'نص المشاركة');
        expect(files.single.path, endsWith('.png'));
        final image = await decodePng(tester, files.single.bytes);
        // The product's own blue picture (16 x 16), not the 40 x 30 skin photo.
        expect((image.width, image.height), (16, 16));
        expect(await middlePixel(tester, image), 0x3366CC);
        expect(File(files.single.path).existsSync(), isFalse);
      });

      testWidgets('without a product picture only the text goes out',
          (tester) async {
        await pumpTry(tester, photo, shareText: 'نص');
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);
        expect(files, isEmpty);
        expect(fetched, isEmpty);
        expect(shared, ['نص']);
      });

      testWidgets('is available right away and anchors the iPad popover',
          (tester) async {
        await pumpTry(tester, photo, shareText: 'نص');
        final button = tester
            .widget<IconButton>(find.byKey(const ValueKey('try-share')));
        expect(button.onPressed, isNotNull);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);
        expect(origins.single, isNotNull);
      });

      testWidgets('a share sheet that fails says so; the button works again',
          (tester) async {
        ShareService.fileSharer =
            (text, path, {origin}) async => throw StateError('no');
        await pumpTry(tester, photo, shareImageUrl: _productImage);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);
        expect(find.text(Strings.productShareFailed), findsOneWidget);
        expect(tmp.listSync(), isEmpty);
        expect(
          tester
              .widget<IconButton>(find.byKey(const ValueKey('try-share')))
              .onPressed,
          isNotNull,
        );
      });

      testWidgets(
          'from the product page: the same message and picture as the plain share',
          (tester) async {
        PhotoCapture.taker = () async => PhotoCaptureResult.photo(photo);
        await open(tester, _rich());

        // The plain share first.
        await tester.tap(find.byKey(_shareKey));
        await settleReal(tester);
        expect(files, hasLength(1));
        final plain = files.single;
        expect(fetched, [_productImage]);

        // Then the try-on screen's share.
        await tester.ensureVisible(find.byKey(_tryKey));
        await tester.tap(find.byKey(_tryKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        await brush(tester, _pink);
        await tester.tap(find.byKey(const ValueKey('try-share')));
        await settleReal(tester);

        expect(files, hasLength(2));
        expect(files[1].text, plain.text);
        expect(fetched, [_productImage, _productImage]);
        // All three colors can be tried (brown is sold out)...
        expect(find.byKey(const ValueKey('shade-بني')), findsOneWidget);
        // ...but the message lists only the buyable ones.
        final lines = plain.text.split('\n\n').first.split('\n');
        expect(lines[1], Strings.shareColors(['وردي', 'أحمر']));
        expect(plain.text.contains('بني'), isFalse);
        expect(lines[2], 'أحمر شفاه كريمي يدوم طويلًا');
        // Exactly what productShareText builds for this product.
        expect(
          plain.text,
          productShareText(
            _rich(),
            _rich().variants.first,
            siteUrl: AppEnv.siteUrl,
            appUrl: AppEnv.appUrl,
            instagramUrl: AppEnv.instagramUrl,
            facebookUrl: AppEnv.facebookUrl,
          ),
        );
      });
    });
  });

  group('TryOnPainter', () {
    const side = 100;
    const box = Size(100, 100);

    Future<ui.Image> skin() async {
      final codec = await ui.instantiateImageCodec(await _png());
      return (await codec.getNextFrame()).image;
    }

    Future<ByteData> render(
      ui.Image image,
      List<Stroke> strokes, {
      int? selected,
      ({TryOnShade shade, List<ui.Offset> points})? live,
    }) async {
      final rec = ui.PictureRecorder();
      TryOnPainter(
        image: image,
        strokes: strokes,
        selected: selected,
        live: live,
      ).paint(Canvas(rec), box);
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

    /// A horizontal stroke from (20,y) to (80,y) on the 100 x 100 photo.
    Stroke line(TryOnShade shade, double y) => Stroke.fromPixels(
          shade,
          [for (var x = 20.0; x <= 80; x += 4) Offset(x, y)],
          box,
        )!;

    test('a stroke is tinted along its path and clean beside it', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final tinted = await render(image, [line(_red, 50)]);
      for (final x in [25, 40, 50, 60, 75]) {
        expect(pixel(tinted, x, 50), isNot(pixel(bare, x, 50)), reason: 'x=$x');
      }
      // A 7%-thick stroke (3.5 px each side) leaves these alone:
      for (final y in [41, 43, 57, 59]) {
        expect(pixel(tinted, 50, y), pixel(bare, 50, y), reason: 'y=$y');
      }
      // Nothing past the tips.
      expect(pixel(tinted, 90, 50), pixel(bare, 90, 50));
      expect(pixel(tinted, 10, 50), pixel(bare, 10, 50));
    });

    test('it narrows toward its tips', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final tinted = await render(image, [line(_red, 50)]);
      // 3 px off the line: covered in the middle; 5 px off near the start
      // is clean, while the same 5 px off the middle of a fat blob would not be.
      expect(pixel(tinted, 50, 53), isNot(pixel(bare, 50, 53)));
      expect(pixel(tinted, 22, 55), pixel(bare, 22, 55));
      expect(pixel(tinted, 22, 50), isNot(pixel(bare, 22, 50))); // but it starts here
    });

    test('multiply only darkens the skin under it', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final tinted = await render(image, [line(_red, 50)]);
      final b = pixel(bare, 50, 50);
      final t = pixel(tinted, 50, 50);
      for (final shift in [24, 16, 8]) {
        expect((t >> shift) & 0xFF, lessThanOrEqualTo((b >> shift) & 0xFF));
      }
    });

    test('a stroke does not darken where it crosses itself', () async {
      final image = await skin();
      final cross = Stroke.fromPixels(
        _red,
        [
          for (var t = 0.0; t <= 1; t += 0.05) Offset.lerp(const Offset(20, 20), const Offset(80, 80), t)!,
          for (var t = 0.05; t <= 1; t += 0.05) Offset.lerp(const Offset(80, 80), const Offset(80, 20), t)!,
          for (var t = 0.05; t <= 1; t += 0.05) Offset.lerp(const Offset(80, 20), const Offset(20, 80), t)!,
        ],
        box,
      )!;
      final out = await render(image, [cross]);
      // The middle of the X is where the first and last legs cross; a spot
      // on one leg alone is tinted exactly the same.
      expect(pixel(out, 50, 50), pixel(out, 35, 35));
    });

    test('rotation and scale turn and stretch the painted stroke', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final s = line(_red, 50);
      final upright = await render(
        image,
        [s.withPose(StickerPose(center: s.home, rotation: math.pi / 2))],
      );
      expect(pixel(upright, 50, 25), isNot(pixel(bare, 50, 25)));
      expect(pixel(upright, 50, 75), isNot(pixel(bare, 50, 75)));
      expect(pixel(upright, 78, 50), pixel(bare, 78, 50));
      final big = await render(
        image,
        [s.withPose(StickerPose(center: s.home, scale: 1.5))],
      );
      expect(pixel(big, 92, 50), isNot(pixel(bare, 92, 50))); // past the old tip
    });

    test('each stroke is drawn in its own color and place', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final two = await render(image, [line(_red, 25), line(_brown, 75)]);
      expect(pixel(two, 50, 25), isNot(pixel(bare, 50, 25)));
      expect(pixel(two, 50, 75), isNot(pixel(bare, 50, 75)));
      expect(pixel(two, 50, 25), isNot(pixel(two, 50, 75))); // two colors
      expect(pixel(two, 50, 50), pixel(bare, 50, 50)); // nothing between them
    });

    test('only the selected stroke gets an outline', () async {
      final image = await skin();
      final strokes = [line(_red, 25), line(_brown, 75)];
      final none = await render(image, strokes);
      final first = await render(image, strokes, selected: 0);
      expect(pixel(first, 50, 22), isNot(pixel(none, 50, 22))); // outline
      expect(pixel(first, 50, 78), pixel(none, 50, 78)); // the other: none
    });

    test('the stroke being painted shows under the finger', () async {
      final image = await skin();
      final bare = await render(image, const []);
      final live = await render(
        image,
        const [],
        live: (
          shade: _red,
          points: [for (var x = 20.0; x <= 80; x += 4) Offset(x, 40)],
        ),
      );
      expect(pixel(live, 50, 40), isNot(pixel(bare, 50, 40)));
      expect(pixel(live, 50, 60), pixel(bare, 50, 60));
      // One touch point is not a stroke yet.
      final dot = await render(
        image,
        const [],
        live: (shade: _red, points: const [Offset(50, 50)]),
      );
      expect(pixel(dot, 50, 50), pixel(bare, 50, 50));
    });

    test('repaints only when something changed', () async {
      final image = await skin();
      final stroke = line(_red, 50);
      final base = TryOnPainter(image: image, strokes: [stroke]);
      bool changed(TryOnPainter o) => o.shouldRepaint(base);
      expect(changed(TryOnPainter(image: image, strokes: [line(_red, 50)])), isFalse);
      expect(changed(TryOnPainter(image: image, strokes: [line(_brown, 50)])), isTrue);
      expect(
        changed(
          TryOnPainter(
            image: image,
            strokes: [stroke.withPose(StickerPose(center: stroke.home, scale: 2))],
          ),
        ),
        isTrue,
      );
      expect(changed(TryOnPainter(image: image, strokes: [stroke], selected: 0)), isTrue);
      expect(
        changed(
          TryOnPainter(
            image: image,
            strokes: [stroke],
            live: (shade: _red, points: const [Offset(1, 1), Offset(9, 9)]),
          ),
        ),
        isTrue,
      );
      expect(changed(TryOnPainter(image: image, strokes: const [])), isTrue);
    });
  });
}
