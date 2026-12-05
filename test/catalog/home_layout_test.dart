import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/errors/api_error.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/app_theme.dart';
import 'package:lamsa_app/core/widgets/connection_error_view.dart';
import 'package:lamsa_app/features/auth/cubit/session_cubit.dart';
import 'package:lamsa_app/features/catalog/cubit/home_cubit.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/list_filters.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/home_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/product_list_screen.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/catalog_bits.dart';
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

    testWidgets('hero is shorter and the two cards sit directly below it',
        (tester) async {
      await pumpHome(tester);
      expect(BannersCarousel.height, lessThan(168));
      final hero = tester.getRect(find.byType(PageView));
      final gifts = tester.getRect(find.byKey(const ValueKey('quick-gifts')));
      final all = tester.getRect(find.byKey(const ValueKey('quick-all')));
      expect(hero.height, BannersCarousel.height);
      expect(gifts.top, greaterThanOrEqualTo(hero.bottom));
      expect(gifts.top - hero.bottom, lessThan(60)); // only the dots + gap
      expect(gifts.top, all.top);
      expect(gifts.height, all.height);
      // Side by side, filling the width (RTL: gifts on the right).
      expect(gifts.left, greaterThan(all.left));
      expect(all.left, closeTo(16, 1));
      expect(gifts.right, closeTo(420 - 16, 1));
      expect(find.text(Strings.allProducts), findsOneWidget);
      expect(find.byIcon(Icons.card_giftcard), findsOneWidget);
      expect(find.byIcon(Icons.shopping_bag_outlined), findsOneWidget);
    });

    testWidgets('gift card label is the category own name', (tester) async {
      api.categoryData = _gifts;
      await pumpHome(tester);
      expect(
        find.descendant(
            of: find.byKey(const ValueKey('quick-gifts')),
            matching: find.text('علبة هدايا')),
        findsOneWidget,
      );
    });

    testWidgets('gift card falls back to its default label', (tester) async {
      api.errorFor = (name, q) => name == 'category' ? _serverError : null;
      await pumpHome(tester);
      expect(find.text(Strings.homeTabGifts), findsOneWidget);
    });

    testWidgets('cards stay visible when banners fail', (tester) async {
      api.errorFor = (name, q) => name == 'banners' ? _serverError : null;
      await pumpHome(tester);
      expect(find.byKey(const ValueKey('quick-gifts')), findsOneWidget);
      expect(find.byKey(const ValueKey('quick-all')), findsOneWidget);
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
        ..productsHandler = (q) => page([card(1, name: 'سيروم')]);
      await pumpHome(tester);
      expect(find.text(Strings.seeAll), findsNWidgets(2));
      expect(find.text(Strings.allBrands), findsOneWidget);
      for (final label in [Strings.seeAll, Strings.allBrands]) {
        for (final e in find.text(label).evaluate()) {
          final button = find.ancestor(
              of: find.byWidget(e.widget), matching: find.byType(TextButton));
          final chevron = find.descendant(
              of: button, matching: find.byIcon(Icons.chevron_left));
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

  group('quick-link cards (full app)', () {
    testWidgets('gift card opens /gifts scoped to the gifts category',
        (tester) async {
      final f = await AppFlow.launch(tester);
      await tester.tap(find.byKey(const ValueKey('quick-gifts')));
      await tester.pumpAndSettle();
      expect(_location(f), Routes.giftBoxes);
      expect(tester.widget<ProductListScreen>(find.byType(ProductListScreen)).scope,
          const CategoryScope(giftsCategorySlug));
    });

    testWidgets('all-products card opens /products with its own title',
        (tester) async {
      final f = await AppFlow.launch(tester);
      await tester.tap(find.byKey(const ValueKey('quick-all')));
      await tester.pumpAndSettle();
      expect(_location(f), Routes.allProducts);
      expect(tester.widget<ProductListScreen>(find.byType(ProductListScreen)).scope,
          const AllProductsScope());
      expect(
        find.descendant(
            of: find.byType(AppBar), matching: find.text(Strings.allProducts)),
        findsOneWidget,
      );
    });

    testWidgets('bell opens the real inbox when signed in', (tester) async {
      final f = await AppFlow.launch(tester);
      await tester.tap(find.byIcon(Icons.notifications_none).first);
      await tester.pumpAndSettle();
      expect(_location(f), Routes.notifications);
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
}

String _location(AppFlow f) =>
    f.deps.router.routerDelegate.currentConfiguration.last.matchedLocation;

Future<SessionCubit> _session() async => CommerceTestKit(shop: FakeShop([])).session;
