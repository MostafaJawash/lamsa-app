import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/product_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/sections.dart';
import 'package:lamsa_app/features/favorites/presentation/favorite_button.dart';

import 'catalog_fakes.dart';

List<ProductImage> _images(int n) => [
  for (var i = 1; i <= n; i++) ProductImage(id: i),
];

const _prev = ValueKey('gallery-prev');
const _next = ValueKey('gallery-next');

void main() {
  late CatalogRepository repo;
  setUp(() => repo = CatalogRepository(FakeCatalogApi()));

  Future<void> pumpGallery(WidgetTester tester, int n) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpCatalog(
      tester,
      Scaffold(
        body: ListView(
          children: [
            ProductGallery(images: _images(n), fallback: null),
          ],
        ),
      ),
      repo,
    );
    await tester.pumpAndSettle();
  }

  int page(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.page!.round();

  group('arrows', () {
    testWidgets('start on the first image: only "next" shows', (tester) async {
      await pumpGallery(tester, 3);
      expect(find.byKey(_next), findsOneWidget);
      expect(find.byKey(_prev), findsNothing);
    });

    testWidgets('RTL: next sits on the left and points left, previous the mirror',
        (tester) async {
      await pumpGallery(tester, 3);
      final image = tester.getRect(find.byType(PageView));
      final next = tester.getRect(find.byKey(_next));
      expect(next.center.dx, lessThan(image.center.dx)); // end side = left
      expect(
        find.descendant(of: find.byKey(_next), matching: find.byIcon(Icons.chevron_left)),
        findsOneWidget,
      );
      await tester.tap(find.byKey(_next));
      await tester.pumpAndSettle();
      final prev = tester.getRect(find.byKey(_prev));
      expect(prev.center.dx, greaterThan(image.center.dx)); // start side = right
      expect(
        find.descendant(of: find.byKey(_prev), matching: find.byIcon(Icons.chevron_right)),
        findsOneWidget,
      );
      // Both are vertically centred on the image.
      expect(prev.center.dy, closeTo(image.center.dy, 1));
    });

    testWidgets('next and previous move one image at a time', (tester) async {
      await pumpGallery(tester, 3);
      expect(page(tester), 0);
      await tester.tap(find.byKey(_next));
      await tester.pumpAndSettle();
      expect(page(tester), 1);
      expect(find.byKey(_prev), findsOneWidget);
      expect(find.byKey(_next), findsOneWidget);
      await tester.tap(find.byKey(_prev));
      await tester.pumpAndSettle();
      expect(page(tester), 0);
    });

    testWidgets('hidden at the edges: no next on the last, no previous on the first',
        (tester) async {
      await pumpGallery(tester, 3);
      await tester.tap(find.byKey(_next));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_next));
      await tester.pumpAndSettle();
      expect(page(tester), 2);
      expect(find.byKey(_next), findsNothing);
      expect(find.byKey(_prev), findsOneWidget);
      await tester.tap(find.byKey(_prev));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_prev));
      await tester.pumpAndSettle();
      expect(page(tester), 0);
      expect(find.byKey(_prev), findsNothing);
    });

    testWidgets('swiping still works and keeps the arrows in step',
        (tester) async {
      await pumpGallery(tester, 3);
      // RTL: the next image is on the left, so the page is dragged rightwards.
      await tester.drag(find.byType(PageView), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(page(tester), 1);
      expect(find.byKey(_prev), findsOneWidget);
    });

    testWidgets('they have tooltips for screen readers', (tester) async {
      await pumpGallery(tester, 2);
      expect(find.byTooltip(Strings.productImageNext), findsOneWidget);
      await tester.tap(find.byKey(_next));
      await tester.pumpAndSettle();
      expect(find.byTooltip(Strings.productImagePrev), findsOneWidget);
    });

    testWidgets('one image: no arrows and no thumbnails', (tester) async {
      await pumpGallery(tester, 1);
      expect(find.byKey(_next), findsNothing);
      expect(find.byKey(_prev), findsNothing);
      expect(find.byKey(const ValueKey('gallery-thumbs')), findsNothing);
    });
  });

  group('thumbnails', () {
    testWidgets('are circles floating over the bottom of the image',
        (tester) async {
      await pumpGallery(tester, 4);
      final image = tester.getRect(find.byType(PageView));
      for (var i = 0; i < 4; i++) {
        final finder = find.byKey(ValueKey('thumb-$i'));
        final box = tester.widget<DecoratedBox>(
          find.descendant(of: finder, matching: find.byType(DecoratedBox)).first,
        );
        expect((box.decoration as BoxDecoration).shape, BoxShape.circle);
        final r = tester.getRect(finder);
        expect(r.width, ProductGallery.thumbSize);
        expect(r.height, ProductGallery.thumbSize); // round, not oval
        // Entirely ON the image, a little above its bottom edge.
        expect(image.contains(r.topLeft), isTrue);
        expect(image.contains(r.bottomRight), isTrue);
        expect(image.bottom - r.bottom, greaterThanOrEqualTo(ProductGallery.thumbInset - .5));
      }
      // Centred, and nothing hangs below the image any more.
      final strip = tester.getRect(find.byKey(const ValueKey('gallery-thumbs')));
      expect(strip.center.dx, closeTo(image.center.dx, 1));
      expect(strip.bottom, lessThanOrEqualTo(image.bottom));
      expect(tester.getSize(find.byType(ProductGallery)).height, image.height);
    });

    testWidgets('the current one has the accent ring and tapping goes to it',
        (tester) async {
      await pumpGallery(tester, 4);
      Color ring(int i) {
        final c = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(ValueKey('thumb-$i')),
            matching: find.byType(DecoratedBox),
          ).first,
        );
        return ((c.decoration as BoxDecoration).border! as Border).top.color;
      }
      final accent = Theme.of(tester.element(find.byType(ProductGallery))).colorScheme.primary;
      expect(ring(0), accent);
      expect(ring(2), isNot(accent));
      await tester.tap(find.byKey(const ValueKey('thumb-2')));
      await tester.pumpAndSettle();
      expect(page(tester), 2);
      expect(ring(2), accent);
      expect(ring(0), isNot(accent));
    });

    testWidgets('many images scroll inside the image, never wider than it',
        (tester) async {
      await pumpGallery(tester, 14);
      final image = tester.getRect(find.byType(PageView));
      final strip = tester.getRect(find.byKey(const ValueKey('gallery-thumbs')));
      expect(strip.left, greaterThanOrEqualTo(image.left));
      expect(strip.right, lessThanOrEqualTo(image.right));
      expect(tester.takeException(), isNull);
    });

    testWidgets('nothing else is layered on the image (the heart is in the buy bar)',
        (tester) async {
      await pumpGallery(tester, 3);
      expect(
        find.descendant(of: find.byType(ProductGallery), matching: find.byType(FavoriteButton)),
        findsNothing,
      );
    });
  });

  group('page bottom spacing', () {
    testWidgets('56 px of room under the suggested products', (tester) async {
      expect(pageBottomSpace, 56);
      tester.view.physicalSize = const Size(420, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = FakeCatalogApi()
        ..detail = const ProductDetail(
          id: 5,
          slug: 'lipstick',
          name: 'أحمر شفاه',
          type: ProductType.simple,
          currency: 'SYP',
          price: '20000.00',
          images: [ProductImage(id: 1), ProductImage(id: 2)],
        )
        ..relatedData = [card(8, name: 'منتج مشابه'), card(9, name: 'آخر')];
      await pumpCatalog(
        tester,
        const ProductScreen(slug: 'lipstick'),
        CatalogRepository(api),
      );
      await tester.pumpAndSettle();

      final list = tester.widget<ListView>(find.byType(ListView).first);
      expect(list.padding!.resolve(TextDirection.rtl).bottom, pageBottomSpace);

      // Scrolled all the way down, the rail ends 56 px above the list's edge.
      await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      final viewport = tester.getRect(find.byType(ListView).first);
      final rail = tester.getRect(find.byType(ProductRail));
      expect(viewport.bottom - rail.bottom, greaterThanOrEqualTo(pageBottomSpace - .5));
    });
  });
}
