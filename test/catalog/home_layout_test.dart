import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/app_theme.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/widgets/connection_error_view.dart';
import 'package:lamsa_app/features/auth/cubit/session_cubit.dart';
import 'package:lamsa_app/features/catalog/cubit/home_cubit.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/list_filters.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/home_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/product_list_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/catalog_bits.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/product_card_view.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/banners_carousel.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/sections.dart';
import 'package:lamsa_app/features/notifications/cubit/unread_cubit.dart';

import '../notifications/notification_fakes.dart';
import '../cart/cart_fakes.dart';
import '../orders/flow_harness.dart';
import 'catalog_fakes.dart';

const _gifts = CategoryDetail(
  id: 5,
  name: 'علبة هدايا',
  slug: giftsCategorySlug,
  productCount: 1,
);

const _serverError =
    ApiError(code: 'INTERNAL_ERROR', backendMessage: null, status: 500);

bool _isGifts(List<(String, String)> q) =>
    queryValue(q, 'category') == giftsCategorySlug;

void main() {
  late FakeCatalogApi api;
  late CatalogRepository repo;

  setUp(() {
    api = FakeCatalogApi();
    repo = CatalogRepository(api);
  });

  Future<void> pumpHome(WidgetTester tester, {UnreadCubit? unread}) async {
    tester.view.physicalSize = const Size(420, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpCatalog(tester, const HomeScreen(), repo, unread: unread);
    await tester.pumpAndSettle();
  }

  group('home layout', () {
    testWidgets('no tab row and no theme toggle; search and bell remain',
        (tester) async {
      await pumpHome(tester);
      expect(find.byType(TabBar), findsNothing);
      expect(find.byType(TabBarView), findsNothing);
      expect(find.text('كل المنتجات'), findsNothing);
      expect(find.byIcon(Icons.dark_mode_outlined), findsNothing);
      expect(find.byIcon(Icons.light_mode_outlined), findsNothing);
      expect(find.byType(SearchPill), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none), findsOneWidget);
    });

    testWidgets('hero is shorter and the gifts rail sits directly under it',
        (tester) async {
      api
        ..categoryData = _gifts
        ..productsHandler = (q) => _isGifts(q)
            ? page([card(7, name: 'علبة الورد')])
            : page([card(1, name: 'منتج عادي')]);
      await pumpHome(tester);
      expect(BannersCarousel.height, lessThan(168));
      final hero = tester.getRect(find.byType(PageView));
      expect(hero.height, BannersCarousel.height);
      final title = tester.getRect(find.text('علبة هدايا').first);
      expect(title.top, greaterThanOrEqualTo(hero.bottom));
      expect(title.top - hero.bottom, lessThan(80)); // dots + header padding
      // The quick-link cards are gone.
      expect(find.byKey(const ValueKey('quick-gifts')), findsNothing);
      expect(find.byKey(const ValueKey('quick-all')), findsNothing);
      expect(find.byIcon(Icons.card_giftcard), findsNothing);
    });

    testWidgets('gifts rail: category products, same rail widget as new arrivals',
        (tester) async {
      api
        ..categoryData = _gifts
        ..productsHandler = (q) => _isGifts(q)
            ? page([card(7, name: 'علبة الورد')])
            : page([card(1, name: 'منتج عادي')]);
      await pumpHome(tester);
      expect(find.text('علبة الورد'), findsOneWidget);
      expect(api.productQueries.any(_isGifts), isTrue);
      // new, sale and gifts rails all use ProductRail.
      expect(find.byType(ProductRail), findsNWidgets(3));
      // Header: "عرض الكل" with the chevron, for new, sale and gifts.
      expect(find.text(Strings.seeAll), findsNWidgets(3));
    });

    testWidgets('gifts rail title falls back to the default label',
        (tester) async {
      api.errorFor = (name, q) => name == 'category' ? _serverError : null;
      api.productsHandler = (q) => _isGifts(q)
          ? page([card(7, name: 'علبة الورد')])
          : page([card(1, name: 'منتج عادي')]);
      await pumpHome(tester);
      expect(find.text(Strings.homeTabGifts), findsOneWidget);
      expect(find.text('علبة الورد'), findsOneWidget);
    });

    testWidgets('gifts rail is hidden when empty', (tester) async {
      api
        ..categoryData = _gifts
        ..productsHandler =
            (q) => _isGifts(q) ? page([]) : page([card(1, name: 'منتج عادي')]);
      await pumpHome(tester);
      expect(find.text('علبة هدايا'), findsNothing);
      expect(find.text(Strings.giftsUnavailable), findsNothing);
      expect(find.byType(ProductRail), findsNWidgets(2));
    });

    testWidgets('gifts rail is hidden when it fails; the rest of home loads',
        (tester) async {
      api.categoryData = _gifts;
      api.productsHandler = (q) => page([card(1, name: 'منتج عادي')]);
      api.errorFor =
          (name, q) => name == 'products' && _isGifts(q) ? _serverError : null;
      await pumpHome(tester);
      expect(find.text('علبة هدايا'), findsNothing);
      expect(find.text(Strings.giftsUnavailable), findsNothing);
      expect(find.text(Strings.homeNewArrivals), findsWidgets);
    });

    testWidgets('gifts "see all" opens /gifts', (tester) async {
      tester.view.physicalSize = const Size(420, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      api
        ..categoryData = _gifts
        ..productsHandler = (q) => _isGifts(q)
            ? page([card(7, name: 'علبة الورد')])
            : page([card(1, name: 'منتج عادي')]);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(
          path: Routes.giftBoxes,
          builder: (_, _) => const Scaffold(body: Text('GIFTS-PAGE')),
        ),
      ]);
      addTearDown(router.dispose);
      await pumpCatalogRouter(tester, router, repo);
      // The gifts rail is the first one under the hero.
      final seeAll = find.text(Strings.seeAll).first;
      await tester.tap(seeAll);
      await tester.pumpAndSettle();
      expect(find.text('GIFTS-PAGE'), findsOneWidget);
    });

    testWidgets('connection state when everything is offline', (tester) async {
      final saved = connectivityProbe;
      connectivityProbe = () async => false;
      addTearDown(() => connectivityProbe = saved);
      api.errorFor = (name, _) => name == 'banners'
          ? null
          : const ApiError(code: ApiError.networkCode, backendMessage: null);
      await pumpHome(tester);
      expect(find.text(Strings.noInternetTitle), findsOneWidget);
    });

    testWidgets('see-all links carry a forward chevron after the text',
        (tester) async {
      api
        ..brandsData = const [
          Brand(id: 7, name: 'بيلا', slug: 'bella', productCount: 3),
        ]
        ..productsHandler =
            (q) => _isGifts(q) ? page([]) : page([card(1, name: 'سيروم')]);
      await pumpHome(tester);
      expect(find.text(Strings.seeAll), findsNWidgets(2));
      expect(find.text(Strings.allBrands), findsOneWidget);
      for (final label in [Strings.seeAll, Strings.allBrands]) {
        for (final e in find.text(label).evaluate()) {
          final button = find.ancestor(
              of: find.byWidget(e.widget), matching: find.byType(TextButton));
          final chevron = find.descendant(
              of: button, matching: find.byIcon(Icons.chevron_right));
          expect(chevron, findsOneWidget);
          // RTL: the chevron sits after (left of) the text.
          expect(tester.getCenter(chevron).dx,
              lessThan(tester.getCenter(find.byWidget(e.widget)).dx));
        }
      }
      expect(find.byType(SectionHeader), findsWidgets);
    });
  });

  group('notifications bell', () {
    testWidgets('badge hidden at 0, count when unread, 99+ when large',
        (tester) async {
      final unread = UnreadCubit(
          FakeNotificationsApi(), (await _session()));
      addTearDown(unread.close);
      await pumpHome(tester, unread: unread);
      expect(find.byType(Badge), findsOneWidget);
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);

      unread.set(3);
      await tester.pumpAndSettle();
      final b = tester.widget<Badge>(find.byType(Badge));
      expect(b.isLabelVisible, isTrue);
      expect((b.label! as Text).data, '3');

      unread.set(150);
      await tester.pumpAndSettle();
      expect((tester.widget<Badge>(find.byType(Badge)).label! as Text).data,
          Strings.badgeOverflow);
    });

    testWidgets('tapping it pushes the notifications route', (tester) async {
      tester.view.physicalSize = const Size(420, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(
          path: Routes.notifications,
          builder: (_, _) => const Scaffold(body: Text('INBOX')),
        ),
      ]);
      addTearDown(router.dispose);
      await pumpCatalogRouter(tester, router, repo);
      await tester.tap(find.byIcon(Icons.notifications_none));
      await tester.pumpAndSettle();
      expect(find.text('INBOX'), findsOneWidget);
    });
  });

  group('home in the full app', () {
    testWidgets('bell opens the real inbox when signed in', (tester) async {
      final f = await AppFlow.launch(tester);
      await tester.tap(find.byIcon(Icons.notifications_none).first);
      await tester.pumpAndSettle();
      expect(_location(f), Routes.notifications);
    });

    testWidgets('/gifts is scoped to the gifts category', (tester) async {
      final f = await AppFlow.launch(tester);
      unawaited(f.deps.router.push<Object?>(Routes.giftBoxes));
      await tester.pumpAndSettle();
      expect(_location(f), Routes.giftBoxes);
      expect(tester.widget<ProductListScreen>(find.byType(ProductListScreen)).scope,
          const CategoryScope(giftsCategorySlug));
    });
  });

  group('account theme toggle', () {
    testWidgets('lives on the account screen and flips the theme',
        (tester) async {
      final f = await AppFlow.launch(tester);
      await f.open(tester, Routes.account);
      final tile = find.widgetWithText(SwitchListTile, Strings.darkMode);
      expect(tile, findsOneWidget);
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);

      await tapText(tester, tile);
      expect(f.deps.theme.state, ThemeMode.dark);
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);
      final ctx = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(ctx).brightness, Brightness.dark);

      await tapText(tester, tile);
      expect(f.deps.theme.state, ThemeMode.light);
    });

    testWidgets('home no longer offers it', (tester) async {
      await AppFlow.launch(tester);
      expect(find.byIcon(Icons.dark_mode_outlined), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
    });
  });

  group('system fonts only', () {
    // The platform default family (what ThemeData picks with no font set).
    void expectNoFamily(ThemeData t) {
      final base = ThemeData(useMaterial3: true, brightness: t.brightness)
          .textTheme;
      final tt = t.textTheme;
      final pairs = [
        (tt.displaySmall, base.displaySmall),
        (tt.headlineMedium, base.headlineMedium),
        (tt.headlineSmall, base.headlineSmall),
        (tt.titleLarge, base.titleLarge),
        (tt.titleMedium, base.titleMedium),
        (tt.titleSmall, base.titleSmall),
        (tt.bodyLarge, base.bodyLarge),
        (tt.bodyMedium, base.bodyMedium),
        (tt.bodySmall, base.bodySmall),
        (tt.labelLarge, base.labelLarge),
        (tt.labelMedium, base.labelMedium),
        (tt.labelSmall, base.labelSmall),
      ];
      for (final (ours, system) in pairs) {
        expect(ours!.fontFamily, anyOf(isNull, system!.fontFamily));
        expect(ours.fontFamily, isNot(contains('IBMPlex')));
        expect(ours.fontFamily, isNot(contains('Reem')));
        expect(ours.fontVariations, isNull);
      }
    }

    test('light and dark themes reference no custom family', () {
      expectNoFamily(AppTheme.light);
      expectNoFamily(AppTheme.dark);
    });

    test('pubspec declares no fonts and sources name none', () {
      expect(File('pubspec.yaml').readAsStringSync(),
          isNot(contains(RegExp(r'^\s*fonts:', multiLine: true))));
      expect(Directory('assets/fonts').existsSync(), isFalse);
      for (final f in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        final src = f.readAsStringSync();
        expect(src, isNot(contains('fontFamily')), reason: f.path);
        expect(src, isNot(contains('IBMPlexSansArabic')), reason: f.path);
        expect(src, isNot(contains('ReemKufi')), reason: f.path);
      }
    });
  });
  group('home sections: order, gifts card size, offer rail', () {
    void seed() {
      api
        ..categoryData = _gifts
        ..categoriesData = const [
          CategoryNode(id: 1, name: 'مكياج', slug: 'makeup', productCount: 4),
        ]
        ..brandsData = const [
          Brand(id: 7, name: 'بيلا', slug: 'bella', productCount: 3),
        ]
        ..productsHandler = (q) => _isGifts(q)
            ? page([card(7, name: 'علبة الورد')])
            : queryValue(q, 'on_sale') == 'true'
            ? page([
                card(2, name: 'كريم مخفّض', price: '8.50', compareAt: '10.00', discount: 15, currency: 'USD'),
              ])
            : page([card(1, name: 'منتج جديد', isNew: true)]);
      api.bestSellersData = [
          card(31, name: 'الأول مبيعًا'),
          card(32, name: 'الثاني مبيعًا'),
          card(33, name: 'الثالث مبيعًا'),
        ];
    }

    testWidgets('order: banners, gifts, new, best sellers, offer, brands',
        (tester) async {
      seed();
      await pumpHome(tester);
      double top(Finder f) => tester.getTopLeft(f.first).dy;
      final y = {
        'banners': top(find.byType(BannersCarousel)),
        'gifts': top(find.text('علبة هدايا')),
        'new': top(find.widgetWithText(SectionHeader, Strings.homeNewArrivals)),
        'best': top(find.widgetWithText(SectionHeader, Strings.homeBestSellers)),
        'offer': top(find.widgetWithText(SectionHeader, Strings.homeOnSale)),
        'brands': top(find.widgetWithText(SectionHeader, Strings.homeBrands)),
      };
      final order = y.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
      expect(order.map((e) => e.key), ['banners', 'gifts', 'new', 'best', 'offer', 'brands']);
    });

    testWidgets('the category section is gone and categories are not fetched',
        (tester) async {
      seed();
      await pumpHome(tester);
      expect(find.text('تسوّق حسب القسم'), findsNothing);
      expect(find.text('مكياج'), findsNothing);
      expect(api.count('categories'), 0);
    });

    testWidgets('gifts cards are smaller than the standard rail cards',
        (tester) async {
      seed();
      await pumpHome(tester);
      final rails =
          tester.widgetList<ProductRail>(find.byType(ProductRail)).toList();
      expect(rails.where((r) => r.compact), hasLength(1)); // gifts only
      expect(rails.where((r) => !r.compact), hasLength(3)); // new + best + offer

      Size cardOf(String name) => tester.getSize(find
          .ancestor(of: find.text(name), matching: find.byType(ProductCardView))
          .first);
      final gift = cardOf('علبة الورد');
      final standard = cardOf('منتج جديد');
      expect(gift.width, ProductRail.compactCardWidth);
      expect(standard.width, ProductRail.cardWidth);
      expect(gift.height, lessThan(standard.height));
      expect(ProductRail.compactHeight, lessThan(ProductRail.height));
      // Sized to the content: the card fills the rail exactly.
      expect(gift.height, closeTo(ProductRail.compactHeight, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('offer rail: discounted products, no countdown', (tester) async {
      seed();
      await pumpHome(tester);
      expect(
        api.productQueries.any((q) => queryValue(q, 'on_sale') == 'true'),
        isTrue,
      );
      expect(find.text('كريم مخفّض'), findsOneWidget);
      expect(find.text('−15٪'), findsOneWidget);
      expect(find.byIcon(Icons.timer_outlined), findsNothing);
      expect(find.textContaining('ينتهي'), findsNothing);
    });

    testWidgets('offer rail shows its empty message when nothing is on sale',
        (tester) async {
      seed();
      api.productsHandler = (q) => queryValue(q, 'on_sale') == 'true'
          ? page([])
          : page([card(1, name: 'منتج جديد')]);
      await pumpHome(tester);
      expect(find.text(Strings.homeOnSale), findsOneWidget);
      expect(find.text(Strings.homeEmptySale), findsOneWidget);
    });
  });
  group('home best sellers rail', () {
    void seed() {
      api.productsHandler = (q) => page([card(1, name: 'منتج جديد')]);
      api.bestSellersData = [
        card(31, name: 'الأول مبيعًا'),
        card(32, name: 'الثاني مبيعًا'),
        card(33, name: 'الثالث مبيعًا'),
      ];
    }

    testWidgets('renders the fetched products in order, with limit=8',
        (tester) async {
      seed();
      await pumpHome(tester);
      expect(api.bestSellersLimits, [8]);
      expect(find.widgetWithText(SectionHeader, Strings.homeBestSellers), findsOneWidget);
      final xs = [
        for (final n in ['الأول مبيعًا', 'الثاني مبيعًا', 'الثالث مبيعًا'])
          tester.getCenter(find.text(n)).dx,
      ];
      // RTL: the first item sits rightmost.
      expect(xs[0], greaterThan(xs[1]));
      expect(xs[1], greaterThan(xs[2]));
    });

    testWidgets('uses the standard card size, not the compact one',
        (tester) async {
      seed();
      await pumpHome(tester);
      final size = tester.getSize(find
          .ancestor(
            of: find.text('الأول مبيعًا'),
            matching: find.byType(ProductCardView),
          )
          .first);
      expect(size.width, ProductRail.cardWidth);
    });

    testWidgets('has no "عرض الكل" link of its own', (tester) async {
      seed();
      await pumpHome(tester);
      // The gifts, new-arrivals and offer rails link onward; this one does not.
      expect(find.text(Strings.seeAll), findsNWidgets(3));
      final header = find.ancestor(
        of: find.text(Strings.homeBestSellers),
        matching: find.byType(SectionHeader),
      );
      expect(
        find.descendant(of: header, matching: find.text(Strings.seeAll)),
        findsNothing,
      );
    });

    testWidgets('is hidden when the list is empty', (tester) async {
      seed();
      api.bestSellersData = const [];
      await pumpHome(tester);
      expect(find.text(Strings.homeBestSellers), findsNothing);
      expect(find.text(Strings.homeNewArrivals), findsWidgets);
    });

    testWidgets('is hidden when it fails; the rest of home loads',
        (tester) async {
      seed();
      api.failing.add('best-sellers');
      await pumpHome(tester);
      expect(find.text(Strings.homeBestSellers), findsNothing);
      expect(find.text('منتج جديد'), findsWidgets);
      expect(find.text(Strings.homeEmptyNew), findsNothing);
    });

    testWidgets('pull to refresh refetches it', (tester) async {
      seed();
      await pumpHome(tester);
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
            .show(),
      );
      await tester.pumpAndSettle();
      expect(api.count('best-sellers'), 2);
    });
  });

  group('app bar colour', () {
    Color barColor(WidgetTester tester) => tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(AppBar),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;

    for (final (name, theme, c) in [
      ('light', AppTheme.light, LamsaColors.light),
      ('dark', AppTheme.dark, LamsaColors.dark),
    ]) {
      testWidgets('$name: home keeps the plain bar, other screens match the nav',
          (tester) async {
        tester.view.physicalSize = const Size(420, 3200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpCatalog(
          tester,
          Theme(data: theme, child: const HomeScreen()),
          repo,
        );
        await tester.pumpAndSettle();
        // Home: excluded, same as before the tint.
        expect(barColor(tester), c.surface);
        expect(barColor(tester), isNot(c.surface2));

        await pumpCatalog(
          tester,
          Theme(
            data: theme,
            child: const ProductListScreen(scope: NewScope()),
          ),
          repo,
        );
        await tester.pumpAndSettle();
        // Any other screen: exactly the bottom nav's colour.
        expect(barColor(tester), c.surface2);
        expect(barColor(tester), theme.navigationBarTheme.backgroundColor);
      });
    }
  });

}

String _location(AppFlow f) =>
    f.deps.router.routerDelegate.currentConfiguration.last.matchedLocation;

Future<SessionCubit> _session() async => CommerceTestKit(shop: FakeShop([])).session;
