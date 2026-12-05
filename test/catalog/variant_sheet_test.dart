import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/variant_sheet.dart';

import '../auth/auth_fakes.dart';
import '../cart/cart_fakes.dart';
import 'catalog_fakes.dart';

late CommerceTestKit kit;
late FakeCatalogApi catalog;

Variant variant(int id, String color, StockStatus stock, {int price = 45000}) =>
    Variant(
      id: id,
      options: {'color': color},
      currency: 'SYP',
      price: '$price.00',
      currentPrice: '$price.00',
      stockStatus: stock,
    );

ProductDetail detail(List<Variant> variants) => ProductDetail(
      id: 5,
      slug: 'lipstick',
      name: 'أحمر شفاه',
      type: ProductType.variable,
      currency: 'SYP',
      price: '20000.00',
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
      variants: variants,
    );

final threeVariants = [
  variant(1, 'وردي', StockStatus.inStock, price: 20000),
  variant(2, 'أحمر', StockStatus.inStock),
  variant(3, 'بني', StockStatus.out),
];

const variableCard = ProductCard(
  id: 5,
  slug: 'lipstick',
  name: 'أحمر شفاه',
  type: ProductType.variable,
  currency: 'SYP',
  price: '20000.00',
);

FakeShop shop() => FakeShop([
      FakeProduct(
        id: 5,
        name: 'أحمر شفاه',
        variants: [
          FakeVariant(1, 'وردي', 20000, 10),
          FakeVariant(2, 'أحمر', 45000, 50),
          FakeVariant(3, 'بني', 45000, 0),
        ],
      ),
      FakeProduct(id: 1, name: 'كريم', stock: 5),
    ]);

void testSheet(
  String name,
  Future<void> Function(WidgetTester tester) body, {
  List<Variant>? variants,
}) {
  testWidgets(name, (tester) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    kit = CommerceTestKit(shop: shop());
    catalog = FakeCatalogApi()..detail = detail(variants ?? threeVariants);
    addTearDown(() async {
      await kit.cart.close();
      await kit.favorites.close();
      await kit.session.close();
    });
    await kit.session.signIn(testPair());
    await pumpCatalog(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: 170,
            height: ProductCardView.extentFor(170),
            child: ProductCardView(product: variableCard, onTap: () {}),
          ),
        ),
      ),
      CatalogRepository(catalog),
      kit: kit,
    );
    await tester.pumpAndSettle();
    await body(tester);
  });
}

Future<void> tapCart(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('add-to-cart')));
  await tester.pumpAndSettle();
}

Object? addedVariant() =>
    (kit.api.bodies['addItem']! as Map<String, Object?>)['variant_id'];

void main() {
  group('variable product, several variants', () {
    testSheet('opens a sheet instead of adding or navigating', (tester) async {
      await tapCart(tester);
      expect(find.byType(VariantSheet), findsOneWidget);
      expect(kit.cart.state.count, 0);
      expect(find.text('أحمر شفاه'), findsWidgets);
      // The shared option row, price and stock line are in the sheet.
      expect(find.text('${Strings.productInStock}'), findsOneWidget);
      expect(find.byTooltip('أحمر'), findsOneWidget);
    });

    testSheet('adds the default (first in-stock) variant', (tester) async {
      await tapCart(tester);
      await tester.tap(find.byKey(const ValueKey('variant-add')));
      await tester.pumpAndSettle();
      expect(addedVariant(), 1);
      expect(kit.cart.state.count, 1);
      expect(find.byType(VariantSheet), findsNothing);
      expect(find.text(Strings.toastCartAdded), findsOneWidget);
    });

    testSheet('adds the variant the shopper picked', (tester) async {
      await tapCart(tester);
      await tester.tap(find.byTooltip('أحمر'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('variant-add')));
      await tester.pumpAndSettle();
      expect(addedVariant(), 2);
      expect(kit.api.storedLines,
          [(productId: 5, variantId: 2, quantity: 1)]);
      expect(find.byType(VariantSheet), findsNothing);
    });

    testSheet('a sold-out variant cannot be added', (tester) async {
      await tapCart(tester);
      await tester.tap(find.byTooltip('بني'));
      await tester.pumpAndSettle();
      final add = tester.widget<FilledButton>(find.byKey(const ValueKey('variant-add')));
      expect(add.onPressed, isNull);
      expect(find.text(Strings.productOut), findsWidgets);
    });

    testSheet('closing the sheet without picking adds nothing', (tester) async {
      await tapCart(tester);
      expect(find.byType(VariantSheet), findsOneWidget);
      await tester.tapAt(const Offset(10, 10)); // the barrier
      await tester.pumpAndSettle();
      expect(find.byType(VariantSheet), findsNothing);
      expect(kit.cart.state.count, 0);
      expect(kit.api.calls, isNot(contains('addItem')));
      // The button is usable again.
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testSheet('an add error stays in the sheet so another option can be picked',
        (tester) async {
      kit.api.failing.add('addItem');
      await tapCart(tester);
      await tester.tap(find.byKey(const ValueKey('variant-add')));
      await tester.pumpAndSettle();
      expect(find.byType(VariantSheet), findsOneWidget);
      expect(find.byKey(const ValueKey('variant-error')), findsOneWidget);
      expect(kit.cart.state.count, 0);
      expect(find.byType(SnackBar), findsOneWidget);

      kit.api.failing.clear();
      await tester.tap(find.byTooltip('أحمر'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('variant-error')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('variant-add')));
      await tester.pumpAndSettle();
      expect(addedVariant(), 2);
      expect(find.byType(VariantSheet), findsNothing);
    });
  });

  group('variable product, nothing to choose', () {
    testSheet('a single purchasable variant is added directly',
        (tester) async {
      await tapCart(tester);
      expect(find.byType(VariantSheet), findsNothing);
      expect(addedVariant(), 2);
      expect(kit.cart.state.count, 1);
      expect(find.text(Strings.toastCartAdded), findsOneWidget);
    }, variants: [
      variant(1, 'وردي', StockStatus.out),
      variant(2, 'أحمر', StockStatus.inStock),
    ]);

    testSheet('every variant sold out says so and adds nothing', (tester) async {
      await tapCart(tester);
      expect(find.byType(VariantSheet), findsNothing);
      expect(find.text(Strings.productOut), findsOneWidget);
      expect(kit.cart.state.count, 0);
    }, variants: [
      variant(1, 'وردي', StockStatus.out),
      variant(2, 'أحمر', StockStatus.out),
    ]);

    testSheet('a failed product fetch shows the error and adds nothing',
        (tester) async {
      catalog.errorFor = (name, q) => name == 'product'
          ? const ApiError(code: 'INTERNAL_ERROR', backendMessage: null, status: 500)
          : null;
      await tapCart(tester);
      expect(find.byType(VariantSheet), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(kit.cart.state.count, 0);
      // Spinner is gone: tapping again retries.
      catalog.errorFor = null;
      await tapCart(tester);
      expect(find.byType(VariantSheet), findsOneWidget);
    });
  });

  testWidgets('simple product still adds directly', (tester) async {
    kit = CommerceTestKit(shop: shop());
    catalog = FakeCatalogApi();
    addTearDown(() async {
      await kit.cart.close();
      await kit.favorites.close();
      await kit.session.close();
    });
    await kit.session.signIn(testPair());
    await pumpCatalog(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(
            width: 170,
            height: ProductCardView.extentFor(170),
            child: ProductCardView(product: card(1), onTap: () {}),
          ),
        ),
      ),
      CatalogRepository(catalog),
      kit: kit,
    );
    await tester.pumpAndSettle();
    await tapCart(tester);
    expect(find.byType(VariantSheet), findsNothing);
    expect(kit.api.storedLines, [(productId: 1, variantId: null, quantity: 1)]);
    expect(catalog.productQueries, isEmpty); // no detail fetch needed
  });
}
