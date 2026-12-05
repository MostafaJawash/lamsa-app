import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/presentation/home_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';

import '../auth/auth_fakes.dart';
import '../cart/cart_fakes.dart';
import 'catalog_fakes.dart';

/// Catalog calls are anonymous by design (see `CatalogApi`); every heart is
/// drawn from `FavoritesCubit`. So a signed-in user's favorites show on the
/// best-sellers rail like on every other rail, whatever `is_favorite` says.
void main() {
  late CommerceTestKit kit;

  Future<void> pumpHome(WidgetTester tester, {required bool signedIn}) async {
    tester.view.physicalSize = const Size(420, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeCatalogApi()
      ..bestSellersData = [
        card(31, name: 'الأول مبيعًا'),
        card(32, name: 'الثاني مبيعًا'),
      ];
    if (signedIn) {
      await kit.session.signIn(testPair());
    } else {
      await kit.session.restore();
    }
    await pumpCatalog(
      tester,
      const HomeScreen(),
      CatalogRepository(api),
      kit: kit,
    );
    await tester.pumpAndSettle();
  }

  Finder heartIn(String name, IconData icon) => find.descendant(
    of: find.ancestor(
      of: find.text(name),
      matching: find.byType(ProductCardView),
    ),
    matching: find.byIcon(icon),
  );

  void testKit(String name, Future<void> Function(WidgetTester) body) {
    testWidgets(name, (tester) async {
      kit = CommerceTestKit(
        shop: FakeShop([
          FakeProduct(id: 31, name: 'الأول مبيعًا', stock: 5),
          FakeProduct(id: 32, name: 'الثاني مبيعًا', stock: 5),
        ]),
      );
      addTearDown(() async {
        await kit.cart.close();
        await kit.favorites.close();
        await kit.session.close();
      });
      await body(tester);
    });
  }

  testKit('signed in: favorited products show a filled heart on the rail',
      (tester) async {
    kit.api.seedFavorite(31);
    await pumpHome(tester, signedIn: true);

    expect(find.text(Strings.homeBestSellers), findsOneWidget);
    expect(heartIn('الأول مبيعًا', Icons.favorite), findsOneWidget);
    expect(heartIn('الثاني مبيعًا', Icons.favorite_border), findsOneWidget);
    expect(heartIn('الثاني مبيعًا', Icons.favorite), findsNothing);
  });

  testKit('guest: no hearts are filled on the rail', (tester) async {
    await pumpHome(tester, signedIn: false);
    expect(heartIn('الأول مبيعًا', Icons.favorite_border), findsOneWidget);
    expect(heartIn('الأول مبيعًا', Icons.favorite), findsNothing);
  });
}
