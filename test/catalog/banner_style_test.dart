import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/images/image_urls.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/widgets/scatter_decor.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/banner_link.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/banner_art.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/banner_decor.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/banners_carousel.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/catalog_art.dart';

import 'catalog_fakes.dart';

double _contrast(Color c) => 1.05 / (c.computeLuminance() + .05);

void main() {
  group('bannerGradientStops', () {
    const bases = [
      Color(0xFFC2185B), // sale rose
      Color(0xFF4A2545), // new plum
      Color(0xFFFFC0CB), // a pale pink: must be darkened for white text
      Color(0xFF2E7D32),
      Color(0xFFFFFFFF), // degenerate: still readable
    ];

    for (final base in bases) {
      test('3 stops from $base, base in the middle, white text stays legible', () {
        final stops = bannerGradientStops(base);
        expect(stops, hasLength(3));
        if (_contrast(base) >= bannerMinContrast) expect(stops[1], base);
        for (final s in stops) {
          expect(_contrast(s), greaterThanOrEqualTo(bannerMinContrast));
        }
      });
    }

    test('a real multi-tone ramp, not a flat colour', () {
      final s = bannerGradientStops(const Color(0xFFC2185B));
      expect(s.toSet(), hasLength(3));
      final hues = [for (final c in s) HSLColor.fromColor(c).hue];
      expect((hues[0] - hues[2]).abs(), greaterThan(15)); // hue moves
      final l = [for (final c in s) HSLColor.fromColor(c).lightness];
      expect(l[0], greaterThan(l[2])); // light start, deep end
    });

    test('is deterministic', () {
      expect(bannerGradientStops(const Color(0xFFC2185B)),
          bannerGradientStops(const Color(0xFFC2185B)));
    });
  });

  group('banners on screen', () {
    late CatalogRepository repo;
    setUp(() => repo = CatalogRepository(FakeCatalogApi()));

    Future<void> pumpHero(WidgetTester tester, {GoRouter? router}) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget hero() => const Scaffold(
        body: Padding(
          padding: EdgeInsets.only(top: 40),
          child: BannersCarousel(banners: null),
        ),
      );
      if (router != null) {
        await pumpCatalogRouter(tester, router, repo);
      } else {
        await pumpCatalog(tester, hero(), repo);
      }
      await tester.pumpAndSettle();
    }

    testWidgets('each tile paints a 3-stop LinearGradient, not a flat colour',
        (tester) async {
      await pumpHero(tester);
      final boxes = tester.widgetList<DecoratedBox>(
        find.byKey(const ValueKey('banner-gradient')),
      );
      expect(boxes, isNotEmpty);
      for (final b in boxes) {
        final g = (b.decoration as BoxDecoration).gradient;
        expect(g, isA<LinearGradient>());
        expect((g! as LinearGradient).colors, hasLength(3));
      }
      // Title and CTA are still there.
      expect(find.text(Strings.bannerSaleTitle), findsOneWidget);
      expect(find.text(Strings.bannerCtaSale), findsOneWidget);
    });

    testWidgets('the tile decor adds no height and ignores pointers',
        (tester) async {
      await pumpHero(tester);
      final carousel = tester.getRect(find.byType(BannersCarousel));
      expect(carousel.height, BannersCarousel.height + 8 + 6);
      expect(find.byKey(const ValueKey('banner-tile-decor')), findsWidgets);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('banner-tile-decor')),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
      // The old around-the-banner layer is gone: the page backdrop does it.
      expect(find.byKey(const ValueKey('hero-decor')), findsNothing);
    });

    testWidgets('tapping the banner button and the tile still navigates',
        (tester) async {
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Padding(
              padding: EdgeInsets.only(top: 40),
              child: BannersCarousel(banners: null),
            ),
          ),
        ),
        GoRoute(
          path: Routes.sale,
          builder: (_, _) => const Scaffold(body: Text('SALE-PAGE')),
        ),
      ]);
      addTearDown(router.dispose);
      await pumpHero(tester, router: router);

      // The button text, which sits over scattered shapes.
      await tester.tap(find.text(Strings.bannerCtaSale));
      await tester.pumpAndSettle();
      expect(find.text('SALE-PAGE'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      // A bare spot on the tile (its top-start corner, over the decor).
      final tile = tester.getRect(find.byKey(const ValueKey('banner-gradient')).first);
      await tester.tapAt(tile.topRight + const Offset(-6, 6));
      await tester.pumpAndSettle();
      expect(find.text('SALE-PAGE'), findsOneWidget);
    });
  });

  group('banner illustrations', () {
    late CatalogRepository repo;
    setUp(() => repo = CatalogRepository(FakeCatalogApi()));

    Future<void> pump(WidgetTester tester, List<HomeBanner>? banners) async {
      tester.view.physicalSize = const Size(420, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpCatalog(
        tester,
        Scaffold(body: BannersCarousel(banners: banners)),
        repo,
      );
      await tester.pumpAndSettle();
    }

    HomeBanner banner(String type, {ImageUrls? image}) => HomeBanner(
      id: 1,
      title: 'عرض',
      link: BannerLink(type: type),
      image: image,
    );

    const generic = [
      Icons.local_offer_outlined,
      Icons.auto_awesome_outlined,
      Icons.spa_outlined,
    ];

    testWidgets('built-in banners draw their own art, not the old icons',
        (tester) async {
      await pump(tester, null);
      expect(find.byKey(const ValueKey('banner-art-sale')), findsOneWidget);
      for (final i in generic) {
        expect(find.byIcon(i), findsNothing);
      }
      // RTL: the next banner is on the left, so drag rightwards.
      await tester.drag(find.byType(PageView), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 1);
      expect(find.byKey(const ValueKey('banner-art-newArrivals')), findsOneWidget);
      for (final i in generic) {
        expect(find.byIcon(i), findsNothing);
      }
    });

    testWidgets('image-less admin banners get the art for their link type',
        (tester) async {
      for (final (type, art) in [
        ('sale', 'sale'),
        ('new', 'newArrivals'),
        ('category', 'gift'),
        ('none', 'gift'),
      ]) {
        await pump(tester, [banner(type)]);
        expect(
          find.byKey(ValueKey('banner-art-$art')),
          findsOneWidget,
          reason: type,
        );
        expect(find.byIcon(Icons.spa_outlined), findsNothing);
      }
    });

    testWidgets('a real banner image still wins: no illustration is drawn',
        (tester) async {
      await pump(tester, [
        banner('sale', image: const ImageUrls(medium: 'https://x.test/a.jpg')),
      ]);
      expect(find.byType(CatalogImage), findsOneWidget);
      // While the photo is the content, none of the artwork is built beside it.
      expect(find.byType(BannerIllustration), findsNothing);
    });

    test('the art follows the link type', () {
      expect(BannerArt.forCta(BannerCta.sale), BannerArt.sale);
      expect(BannerArt.forCta(BannerCta.newArrivals), BannerArt.newArrivals);
      expect(BannerArt.forCta(BannerCta.discover), BannerArt.gift);
    });

    testWidgets('golden: the three illustrations on their gradients',
        (tester) async {
      tester.view.physicalSize = const Size(420, 150);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget tile(BannerArt art, Color base) => Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: bannerGradient(base)),
          child: Center(
            child: SizedBox(width: 110, height: 110, child: BannerIllustration(art: art)),
          ),
        ),
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: RepaintBoundary(
            key: const ValueKey('art'),
            child: Row(
              children: [
                tile(BannerArt.sale, const Color(0xFFC2185B)),
                tile(BannerArt.newArrivals, const Color(0xFF4A2545)),
                tile(BannerArt.gift, const Color(0xFFC2185B)),
              ],
            ),
          ),
        ),
      );
      await expectLater(
        find.byKey(const ValueKey('art')),
        matchesGoldenFile('goldens/banner_art.png'),
      );
    });
  });

  group('ScatterDecor', () {
    test('refuses an opacity that could hurt legibility', () {
      expect(
        () => ScatterDecor(color: Colors.white, opacity: ScatterDecor.maxOpacity + .05),
        throwsAssertionError,
      );
      expect(ScatterDecor.maxOpacity, lessThanOrEqualTo(.12));
    });

    testWidgets('paints identically on every build (seeded)', (tester) async {
      Widget w() => const Directionality(
        textDirection: TextDirection.rtl,
        child: RepaintBoundary(
          key: ValueKey('decor-golden'),
          child: SizedBox(
            width: 300,
            height: 160,
            child: ColoredBox(
              color: Colors.white,
              child: ScatterDecor(color: Color(0xFFC2185B), opacity: .12),
            ),
          ),
        ),
      );
      await tester.pumpWidget(w());
      await expectLater(
        find.byKey(const ValueKey('decor-golden')),
        matchesGoldenFile('goldens/scatter_decor.png'),
      );
    });
  });

  group('hero banners golden', () {
    testWidgets('gradient tiles over the hero decor', (tester) async {
      tester.view.physicalSize = const Size(420, 260);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpCatalog(
        tester,
        const Scaffold(
          body: RepaintBoundary(
            key: ValueKey('hero-golden'),
            child: ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.only(top: 30, bottom: 20),
                child: BannersCarousel(banners: null),
              ),
            ),
          ),
        ),
        CatalogRepository(FakeCatalogApi()),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(const ValueKey('hero-golden')),
        matchesGoldenFile('goldens/hero_banners.png'),
      );
    });
  });
}
