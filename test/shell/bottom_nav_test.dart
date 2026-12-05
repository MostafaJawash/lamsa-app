import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamsa_app/app.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/product_list_screen.dart';

import '../auth/auth_fakes.dart';
import '../catalog/catalog_fakes.dart';

void main() {
  late AppDependencies deps;
  late FakeCatalogApi catalog;

  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );

  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    catalog = FakeCatalogApi()
      ..categoriesData = const [
        CategoryNode(id: 1, name: 'مكياج', slug: 'makeup', productCount: 4),
        CategoryNode(id: 2, name: 'عطور', slug: 'perfume', productCount: 2),
      ]
      ..categoryData = const CategoryDetail(
        id: 1,
        name: 'مكياج',
        slug: 'makeup',
        productCount: 4,
      )
      ..productsHandler = (_) => page([card(1, name: 'منتج للعرض')]);
    final api = FakeAuthApi();
    deps = makeDeps(
      session: makeSession(api: api),
      api: api,
      catalogApi: catalog,
    );
    await tester.pumpWidget(LamsaApp(deps: deps));
    await deps.session.restore();
    await tester.pumpAndSettle();
  }

  testWidgets('five tabs: كل المنتجات replaces الأقسام, in order', (tester) async {
    await launch(tester);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.byType(NavigationDestination)), findsNWidgets(5));
    expect(tab('كل المنتجات'), findsOneWidget);
    expect(tab(Strings.allProducts), findsOneWidget);
    expect(tab('الأقسام'), findsNothing);
    // RTL: first tab is rightmost.
    final labels = [Strings.home, Strings.allProducts, Strings.favorites, Strings.cart, Strings.account];
    final xs = <double>[for (final l in labels) tester.getCenter(tab(l)).dx];
    final sorted = [...xs]..sort((a, b) => b.compareTo(a));
    expect(xs, orderedEquals(sorted));
  });

  testWidgets('the tab opens all products with a category chip strip',
      (tester) async {
    await launch(tester);
    await tester.tap(tab('كل المنتجات'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductListScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('منتج للعرض'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'مكياج'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'عطور'), findsOneWidget);
  });

  testWidgets('a category chip opens that category (one tap away)',
      (tester) async {
    await launch(tester);
    await tester.tap(tab('كل المنتجات'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'مكياج'));
    await tester.pumpAndSettle();
    expect(
      deps.router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/category/makeup',
    );
  });

  testWidgets('chip strip stays hidden when categories fail to load',
      (tester) async {
    await launch(tester);
    catalog.failing.add('categories');
    await tester.tap(tab('كل المنتجات'));
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsNothing);
    expect(find.text('منتج للعرض'), findsOneWidget);
  });
}
