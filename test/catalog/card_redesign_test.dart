import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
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
ProductCard worstCase({
  ProductType type = ProductType.simple,
  bool inStock = true,
}) => ProductCard(
      id: 1,
      slug: 'p1',
      name: 'عطر الورد الدمشقي الفاخر بتركيز عالٍ ورائحة تدوم طويلاً جداً',
      type: type,
      currency: 'SYP',
      price: '1250000.00',
      compareAtPrice: '1450000.00',
      discountPercent: 14,
      isNew: true,
      inStock: inStock,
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
  double? height,
  double textScale = 1,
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
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                ),
                child: SizedBox(
                  width: width,
                  height: height ??
                      ProductCardView.extentFor(
                        width,
                        compact: compact,
                        textScaler: TextScaler.linear(textScale),
                      ),
                  child: ProductCardView(product: product, onTap: onTap ?? () {}, compact: compact),
                ),
              ),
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

    testKit('the add button sits at the bottom of the card, not on the image',
        (tester) async {
      await pumpCard(tester, worstCase());
      final card = tester.getRect(find.byType(ProductCardView));
      final btn = tester.getRect(find.byKey(const ValueKey('add-to-cart')));
      final heart = tester.getRect(find.byIcon(Icons.favorite_border));
      expect(btn.size, const Size(36, 36));
      final imageBottom = card.top + card.width / ProductCardView.imageAspect;
      // Entirely below the image, inside the card, near its bottom edge.
      expect(btn.top, greaterThanOrEqualTo(imageBottom));
      expect(btn.bottom, lessThanOrEqualTo(card.bottom));
      expect(card.bottom - btn.bottom, lessThanOrEqualTo(10));
      // RTL: the end side is the left; the heart stays on the image.
      expect(btn.center.dx, lessThan(card.center.dx));
      expect(heart.bottom, lessThan(imageBottom));
      // The price shares the bottom row with the button, on the other side.
      final price = tester.getRect(find.descendant(
          of: find.byType(ProductCardView), matching: find.byType(FittedBox)).first);
      expect(price.left, greaterThanOrEqualTo(btn.right - .5)); // RTL: price right of button
    });

    testKit('the price is lifted above the button row, not level with it',
        (tester) async {
      for (final compact in [false, true]) {
        await pumpCard(
          tester,
          card(1, name: 'عطر', price: '15000.00'), // no swatches
          width: compact ? ProductRail.compactCardWidth : 156,
          compact: compact,
        );
        final btn = tester.getRect(find.byKey(const ValueKey('add-to-cart')));
        final price = tester.getRect(find.descendant(
            of: find.byType(ProductCardView), matching: find.byType(FittedBox)).first);
        // The price's bottom clears the button's bottom by the lift.
        expect(btn.bottom - price.bottom, greaterThanOrEqualTo(ProductCardView.priceLift(compact) - .5),
            reason: 'compact=$compact');
        // ...and is still on the same row as the button (not floating away).
        expect(price.bottom, greaterThan(btn.top));
      }
    });

    testKit('the lift does not grow the worst case: swatch cards are untouched',
        (tester) async {
      await pumpCard(tester, worstCase());
      final btn = tester.getRect(find.byKey(const ValueKey('add-to-cart')));
      final dots = tester.getRect(find.byType(Wrap).last);
      expect(dots.bottom, closeTo(btn.bottom, 1.5)); // swatches stay at the bottom
      expect(tester.takeException(), isNull);
    });

    testKit('sale and regular prices keep their colours (no accent change)',
        (tester) async {
      await pumpCard(tester, card(1, price: '8.00', compareAt: '10.00', discount: 20));
      final sale = tester.widget<Text>(find.descendant(
          of: find.byType(PriceText), matching: find.byType(Text)).last);
      final ctx = tester.element(find.byType(PriceText));
      expect(sale.style!.color, ctx.lamsa.accent);
      await pumpCard(tester, card(1, price: '8.00'));
      final regular = tester.widget<Text>(find.descendant(
          of: find.byType(PriceText), matching: find.byType(Text)).last);
      expect(regular.style!.color, ctx.lamsa.ink);
    });

    testKit('compact card: smaller button, also below the image', (tester) async {
      await pumpCard(tester, worstCase(), width: ProductRail.compactCardWidth, compact: true);
      final card = tester.getRect(find.byType(ProductCardView));
      final btn = tester.getRect(find.byKey(const ValueKey('add-to-cart')));
      expect(btn.size, const Size(30, 30));
      expect(btn.top, greaterThanOrEqualTo(card.top + card.width / ProductCardView.imageAspect));
      expect(btn.bottom, lessThanOrEqualTo(card.bottom));
    });

    testKit('no empty space under the price: it sits at the card bottom',
        (tester) async {
      for (final compact in [false, true]) {
        await pumpCard(
          tester,
          card(1, name: 'اسم قصير'), // short content: slack goes above the price
          width: compact ? ProductRail.compactCardWidth : 156,
          compact: compact,
        );
        final c = tester.getRect(find.byType(ProductCardView));
        final price = tester.getRect(find.descendant(
            of: find.byType(ProductCardView), matching: find.byType(FittedBox)).first);
        final btn = tester.getRect(find.byKey(const ValueKey('add-to-cart')));
        // The row (button is its tallest item) ends within padding of the bottom.
        expect(c.bottom - btn.bottom, lessThanOrEqualTo(8));
        expect(c.bottom - price.bottom, lessThanOrEqualTo(8 + btn.height));
      }
    });
  });

  group('card height is tight and never overflows', () {
    final products = <String, ProductCard>{
      'worst case': worstCase(),
      'variable': worstCase(type: ProductType.variable),
      'sold out': worstCase(inStock: false),
      'no brand, no swatches': card(1, name: 'عطر الورد الدمشقي الفاخر بتركيز عالٍ ورائحة تدوم طويلاً جداً'),
    };

    for (final MapEntry(key: label, value: product) in products.entries) {
      for (final scale in [1.0, 1.15, 1.3, 2.0]) {
        testKit('compact, $label, text x$scale: no overflow', (tester) async {
          await pumpCard(tester, product,
              width: ProductRail.compactCardWidth, compact: true, textScale: scale);
          expect(tester.takeException(), isNull);
          final c = tester.getRect(find.byType(ProductCardView));
          for (final r in tester.widgetList<Text>(find.descendant(
              of: find.byType(ProductCardView), matching: find.byType(Text)))) {
            expect(tester.getRect(find.byWidget(r)).bottom, lessThanOrEqualTo(c.bottom + .5));
          }
        });
      }
      for (final w in [156.0, 188.0, 200.0]) {
        testKit('standard, $label, width $w: no overflow', (tester) async {
          await pumpCard(tester, product, width: w);
          expect(tester.takeException(), isNull);
        });
      }
    }

    /// The smallest block (px under the image) with no overflow, found by
    /// shrinking the card until the framework reports one.
    Future<double> minBlock(WidgetTester tester, double w, bool compact,
        double from) async {
      final image = w / ProductCardView.imageAspect;
      for (var block = from; block > 40; block -= 1) {
        await pumpCard(tester, worstCase(),
            width: w, compact: compact, height: image + block - 1);
        if (tester.takeException() != null) return block;
      }
      return -1;
    }

    testKit('compact block is tight: at most 3 px above the real minimum',
        (tester) async {
      final min = await minBlock(
          tester, ProductRail.compactCardWidth, true, ProductCardView.compactTextBlock + 8);
      expect(min, greaterThan(0));
      expect(ProductCardView.compactTextBlock, greaterThanOrEqualTo(min));
      expect(ProductCardView.compactTextBlock - min, lessThanOrEqualTo(3));
    });

    testKit('the gifts rail height is the card height, at every text scale',
        (tester) async {
      for (final s in [1.0, 1.3, 2.0]) {
        final scaler = TextScaler.linear(s);
        expect(
          ProductRail.compactHeightFor(scaler),
          ProductCardView.extentFor(ProductRail.compactCardWidth, compact: true, textScaler: scaler).ceilToDouble(),
        );
      }
      expect(ProductRail.compactHeightFor(const TextScaler.linear(.8)), ProductRail.compactHeight);
      expect(ProductRail.compactHeight, lessThan(219)); // was 219 before this change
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
