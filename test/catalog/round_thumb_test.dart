import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/theme/app_theme.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/product_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/round_thumb.dart';

import 'catalog_fakes.dart';

/// Every diameter the widget is used at (the gallery and the try-on swatches
/// use the default 40), plus some others.
const sizes = [16.0, 24.0, 32.0, RoundThumb.diameter, 48.0, 64.0, 100.0];

Widget host(Widget child) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: child)),
    );

/// The width and height of the circle's own box.
Size circle(WidgetTester tester, [Finder? within]) {
  final finder = within == null
      ? find.byKey(RoundThumb.circleKey)
      : find.descendant(of: within, matching: find.byKey(RoundThumb.circleKey));
  return tester.getSize(finder.first);
}

void main() {
  group('always a true circle', () {
    for (final size in sizes) {
      testWidgets('size $size: width equals height exactly', (tester) async {
        await tester.pumpWidget(
          host(RoundThumb(size: size, child: const ColoredBox(color: Colors.red))),
        );
        final box = circle(tester);
        expect(box.width, size);
        expect(box.height, size);
        expect(box.width, box.height);
      });
    }

    testWidgets('the default is the gallery thumbnail size, 40', (tester) async {
      await tester.pumpWidget(
        host(const RoundThumb(child: ColoredBox(color: Colors.red))),
      );
      expect(RoundThumb.diameter, 40);
      expect(ProductGallery.thumbSize, 40);
      expect(circle(tester), const Size(40, 40));
    });

    testWidgets('it is a circle shape with a clip to an oval, not a pill',
        (tester) async {
      await tester.pumpWidget(
        host(const RoundThumb(child: ColoredBox(color: Colors.red))),
      );
      final dec = tester
          .widget<DecoratedBox>(
            find.descendant(
              of: find.byType(RoundThumb),
              matching: find.byType(DecoratedBox),
            ),
          )
          .decoration as BoxDecoration;
      expect(dec.shape, BoxShape.circle);
      expect(dec.borderRadius, isNull);
      expect(find.byType(ClipOval), findsOneWidget);
    });

    // Whatever a parent tries (tight, stretched, in a list), the circle stays
    // square: this is the regression the thumbnails once looked like.
    group('survives hostile parents', () {
      testWidgets('tight, wide box (a stretched list item)', (tester) async {
        await tester.pumpWidget(
          host(
            const SizedBox(
              width: 120,
              height: 40,
              child: RoundThumb(child: ColoredBox(color: Colors.red)),
            ),
          ),
        );
        expect(circle(tester), const Size(40, 40));
      });

      testWidgets('tight, tall box', (tester) async {
        await tester.pumpWidget(
          host(
            const SizedBox(
              width: 40,
              height: 120,
              child: RoundThumb(child: ColoredBox(color: Colors.red)),
            ),
          ),
        );
        expect(circle(tester), const Size(40, 40));
      });

      testWidgets('expanded to the full width in a column', (tester) async {
        await tester.pumpWidget(
          host(
            const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [RoundThumb(child: ColoredBox(color: Colors.red))],
            ),
          ),
        );
        expect(circle(tester), const Size(40, 40));
      });

      testWidgets('an expanded child of a row', (tester) async {
        await tester.pumpWidget(
          host(
            const SizedBox(
              width: 300,
              child: Row(
                children: [
                  Expanded(
                    child: RoundThumb(child: ColoredBox(color: Colors.red)),
                  ),
                ],
              ),
            ),
          ),
        );
        expect(circle(tester), const Size(40, 40));
      });

      testWidgets('in a horizontal list whose height is tight', (tester) async {
        await tester.pumpWidget(
          host(
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                shrinkWrap: true,
                children: const [
                  RoundThumb(child: ColoredBox(color: Colors.red)),
                  RoundThumb(child: ColoredBox(color: Colors.green)),
                ],
              ),
            ),
          ),
        );
        for (final e in find.byKey(RoundThumb.circleKey).evaluate()) {
          final size = tester.getSize(find.byWidget(e.widget));
          expect(size, const Size(40, 40));
        }
      });

      testWidgets('in a vertical list whose width is tight', (tester) async {
        await tester.pumpWidget(
          host(
            SizedBox(
              width: 200,
              height: 200,
              child: ListView(
                children: const [
                  RoundThumb(child: ColoredBox(color: Colors.red)),
                ],
              ),
            ),
          ),
        );
        expect(circle(tester), const Size(40, 40));
      });

      testWidgets('under large text and a wide screen', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.binding.setSurfaceSize(const Size(1000, 400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          host(const RoundThumb(child: ColoredBox(color: Colors.red))),
        );
        expect(circle(tester), const Size(40, 40));
      });
    });

    testWidgets('what is painted is a circle: corners clear, edges filled',
        (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: RoundThumb(
                    child: ColoredBox(color: Color(0xFFFF0000)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final pixels = await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final data = (await image.toByteData())!;
        int at(int x, int y) {
          final o = (y * image.width + x) * 4;
          return (data.getUint8(o) << 16) |
              (data.getUint8(o + 1) << 8) |
              data.getUint8(o + 2);
        }

        return (w: image.width, h: image.height, at: at);
      });
      final p = pixels!;
      expect((p.w, p.h), (60, 60)); // 40 + 2 x 10 of padding: square
      const red = 0xFF0000;
      // The four corners of the 40 px box are the page, not the swatch...
      for (final (x, y) in [(11, 11), (48, 11), (11, 48), (48, 48)]) {
        expect(p.at(x, y), isNot(red), reason: '($x,$y)');
      }
      expect(p.at(10, 10), isNot(red));
      // ...the middle of each side and the center are filled (circle, not
      // a pill whose sides would be flat all along)...
      expect(p.at(30, 30), red);
      for (final (x, y) in [(30, 13), (30, 46), (13, 30), (46, 30)]) {
        expect(p.at(x, y), red, reason: '($x,$y)');
      }
      // ...and 45° points sit on the circle: inside at 0.6 of the radius,
      // outside the corner.
      expect(p.at(30 + 12, 30 + 12), red);
      expect(p.at(30 + 18, 30 + 18), isNot(red));
    });

    testWidgets('selected: 2 px accent border; otherwise 1.5 px surface',
        (tester) async {
      await tester.pumpWidget(
        host(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RoundThumb(selected: true, child: ColoredBox(color: Colors.red)),
              RoundThumb(child: ColoredBox(color: Colors.red)),
            ],
          ),
        ),
      );
      final c = tester.element(find.byType(RoundThumb).first).lamsa;
      Border border(int i) {
        final dec = tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: find.byType(RoundThumb).at(i),
                    matching: find.byType(DecoratedBox),
                  )
                  .first,
            )
            .decoration as BoxDecoration;
        return dec.border! as Border;
      }

      expect(border(0).top.color, c.accent);
      expect(border(0).top.width, 2);
      expect(border(1).top.color, c.surface);
      expect(border(1).top.width, 1.5);
    });
  });

  group('the gallery thumbnails are the same circles', () {
    late CatalogRepository repo;
    setUp(() => repo = CatalogRepository(FakeCatalogApi()));

    testWidgets('every thumbnail is a 40 x 40 circle inside its pill',
        (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpCatalog(
        tester,
        Scaffold(
          body: ListView(
            children: [
              ProductGallery(
                images: [for (var i = 1; i <= 4; i++) ProductImage(id: i)],
                fallback: null,
              ),
            ],
          ),
        ),
        repo,
      );
      await tester.pumpAndSettle();
      final thumbs = find.descendant(
        of: find.byKey(const ValueKey('gallery-thumbs')),
        matching: find.byType(RoundThumb),
      );
      expect(thumbs, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        final size = circle(tester, thumbs.at(i));
        expect(size.width, size.height);
        expect(size, const Size(40, 40));
      }
    });
  });

  group('the pill behind the thumbnails', () {
    testWidgets('is a capsule by design (and the circles inside are not)',
        (tester) async {
      await tester.pumpWidget(
        host(const ThumbPill(child: SizedBox(width: 120, height: 40))),
      );
      final dec = tester.widget<DecoratedBox>(find.byType(DecoratedBox)).decoration
          as BoxDecoration;
      expect(dec.borderRadius, BorderRadius.circular(999));
      expect(dec.shape, BoxShape.rectangle);
    });
  });
}
