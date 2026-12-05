import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/cart/data/guest_codec.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/home_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/product_list_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';
import 'package:lamsa_app/features/catalog/data/list_filters.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/sections.dart';
import 'package:lamsa_app/features/favorites/presentation/favorites_screen.dart';

import '../auth/auth_fakes.dart';
import '../cart/cart_fakes.dart';
import 'catalog_fakes.dart';

late CommerceTestKit kit;

FakeShop shop() => FakeShop([
      FakeProduct(id: 1, name: 'منتج 1', stock: 5),
      FakeProduct(id: 2, name: 'منتج 2', stock: 5),
    ]);

void testKit(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    kit = CommerceTestKit(shop: shop());
    addTearDown(() async {
      await kit.cart.close();
      await kit.favorites.close();
      await kit.session.close();
    });
    await body(tester);
  });
}

/// The longest content a card can carry: brand, long two-line name, a sale
/// price (struck-through + current) and a row of swatches.
ProductCard worstCase({ProductType type = ProductType.simple}) => ProductCard(
      id: 1,
      slug: 'p1',
      name: 'عطر الورد الدمشقي الفاخر بتركيز عالٍ ورائحة تدوم طويلاً جداً',
      type: type,
      currency: 'SYP',
      price: '1250000.00',
      compareAtPrice: '1450000.00',
      discountPercent: 14,
      isNew: true,
      brand: const BrandRef(id: 1, name: 'ماركة طويلة الاسم جداً', slug: 'b'),
      swatches: const [
        Swatch(name: 'وردي', hex: '#FF99AA'),
        Swatch(name: 'أحمر', hex: '#CC0000'),
        Swatch(name: 'بني', hex: '#663300'),
        Swatch(name: 'أسود', hex: '#000000'),
      ],
    );

Future<void> pumpCard(
  WidgetTester tester,
  ProductCard product, {
  double width = 156,
  ThemeData? theme,
  VoidCallback? onTap,
  bool compact = false,
}) async {
  await pumpCatalog(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: RepaintBoundary(
          key: const ValueKey('golden'),
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(8),
            child: SizedBox(
              width: width,
              height: ProductCardView.extentFor(width, compact: compact),
              child: ProductCardView(product: product, onTap: onTap ?? () {}, compact: compact),
            ),
          ),
        ),
      ),
    ),
    CatalogRepository(FakeCatalogApi()),
    kit: kit,
  );
  await tester.pumpAndSettle();
}

void main() {
  group('product card size', () {
    testKit('is shorter than the old square-image card', (tester) async {
      expect(ProductCardView.extentFor(156), lessThan(156 + 136));
      expect(ProductRail.height, lessThan(292));
      expect(ProductRail.height, ProductCardView.extentFor(ProductRail.cardWidth).ceilToDouble());
    });

    testKit('compact card: smaller than the standard one, same worst case fits',
        (tester) async {
      expect(ProductCardView.compactTextBlock, lessThan(ProductCardView.textBlock));
      expect(
        ProductCardView.extentFor(ProductRail.compactCardWidth, compact: true),
        lessThan(ProductCardView.extentFor(ProductRail.cardWidth)),
      );
      // The default (non-compact) size is untouched.
      expect(ProductCardView.extentFor(156), 156 / ProductCardView.imageAspect + 128);
      await pumpCard(tester, worstCase(), width: ProductRail.compactCardWidth, compact: true);
      expect(tester.getSize(find.byType(ProductCardView)).height, closeTo(ProductRail.compactHeight, 1));
      expect(tester.takeException(), isNull);
    });

    for (final w in [156.0, 188.0, 200.0]) {
      testKit('worst-case content fits at width $w without overflow', (tester) async {
        await pumpCard(tester, worstCase(), width: w);
        expect(tester.takeException(), isNull);
        final card = tester.getSize(find.byType(ProductCardView));
        expect(card.height, ProductCardView.extentFor(w));
        // Everything inside the card, nothing clipped below it.
        final card0 = tester.getRect(find.byType(ProductCardView));
        for (final t in tester.widgetList<Text>(find.descendant(
            of: find.byType(ProductCardView), matching: find.byType(Text)))) {
          final r = tester.getRect(find.byWidget(t));
          expect(r.bottom, lessThanOrEqualTo(card0.bottom + .5), reason: '${t.data}');
        }
      });
    }

    testKit('the add button sits in the image corner, opposite the heart', (tester) async {
      await pumpCard(tester, worstCase());
      final card = tester.getRect(find.byType(ProductCardView));
      final btn = tester.getRect(find.byKey(const ValueKey('add-to-cart')));
      final heart = tester.getRect(find.byIcon(Icons.favorite_border));
      expect(btn.size, const Size(36, 36));
      // RTL: end = left. Heart top-end, button bottom-end of the image.
      expect(btn.center.dx, lessThan(card.center.dx));
      expect(heart.center.dx, lessThan(card.center.dx));
      expect(btn.center.dy, greaterThan(heart.center.dy));
      final imageBottom = card.top + card.width / ProductCardView.imageAspect;
      expect(btn.bottom, lessThanOrEqualTo(imageBottom));
    });
  });

  group('add to cart from the card', () {
    testKit('adds the item for a guest, with the same toast as the product page',
        (tester) async {
      await kit.session.restore();
      await pumpCard(tester, card(1));
      expect(kit.cart.state.count, 0);
      await tester.tap(find.byKey(const ValueKey('add-to-cart')));
      await tester.pumpAndSettle();
      expect(kit.cart.state.count, 1);
      expect(find.text(Strings.toastCartAdded), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('add-to-cart')));
      await tester.pumpAndSettle();
      expect(kit.cart.state.count, 2);
    });

    testKit('adds on the server for a signed-in user', (tester) async {
      await kit.session.signIn(testPair());
      await pumpCard(tester, card(2));
      await tester.tap(find.byKey(const ValueKey('add-to-cart')));
      await tester.pumpAndSettle();
      expect(kit.api.storedLines, [(productId: 2, variantId: null, quantity: 1)]);
      expect(kit.cart.state.count, 1);
    });

    testKit('shows the error toast and adds nothing when the cart refuses',
        (tester) async {
      await kit.session.signIn(testPair());
      kit.api.failing.add('addItem');
      await pumpCard(tester, card(1));
      await tester.tap(find.byKey(const ValueKey('add-to-cart')));
      await tester.pumpAndSettle();
      expect(kit.cart.state.count, 0);
      expect(find.text(Strings.toastCartAdded), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testKit('a sold-out product has no add button', (tester) async {
      await pumpCard(tester, card(1, inStock: false));
      expect(find.byKey(const ValueKey('add-to-cart')), findsNothing);
    });
  });

  group('the button is on every screen that reuses the card', () {
    testKit('home rails', (tester) async {
      tester.view.physicalSize = const Size(420, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = FakeCatalogApi()
        ..productsHandler = (q) => page([card(1), card(2)]);
      await pumpCatalog(tester, const HomeScreen(), CatalogRepository(api), kit: kit);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-to-cart')), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testKit('list screens (category, search, all products...)', (tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = FakeCatalogApi()
        ..productsHandler = (q) => page([worstCase(), card(2)]);
      await pumpCatalog(
        tester,
        const ProductListScreen(scope: AllProductsScope()),
        CatalogRepository(api),
        kit: kit,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-to-cart')), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('add-to-cart')).last);
      await tester.pumpAndSettle();
      expect(kit.cart.state.count, 1);
    });

    testKit('favorites grid', (tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await kit.store.writeFavorites(const [
        GuestFavorite(productId: 1, slug: 'p1'),
      ]);
      await kit.session.restore();
      await pumpCatalog(tester, const FavoritesScreen(),
          CatalogRepository(FakeCatalogApi()), kit: kit);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-to-cart')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('product card goldens', () {
    for (final (name, w) in [('rail', 156.0), ('grid', 188.0)]) {
      testKit('golden: $name width, worst case', (tester) async {
        tester.view.physicalSize = const Size(260, 420);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpCard(tester, worstCase(), width: w);
        await expectLater(find.byKey(const ValueKey('golden')),
            matchesGoldenFile('goldens/product_card_$name.png'));
      });
    }
  });
}
