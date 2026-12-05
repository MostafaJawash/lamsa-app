import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/app.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/theme/app_theme.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/page_backdrop.dart';
import 'package:lamsa_app/core/widgets/scatter_decor.dart';

import '../auth/auth_fakes.dart';

Widget _app(ThemeData theme, Widget Function(BuildContext) home) => MaterialApp(
  theme: theme,
  home: Builder(builder: home),
);

ScatterDecor _decor(WidgetTester tester) =>
    tester.widget<ScatterDecor>(find.byType(ScatterDecor).first);

void main() {
  group('layout of the pattern', () {
    const size = Size(420, 900);
    final shapes = ScatterPainter.layout(size, 7, PageBackdrop.cell);

    test('is dense but even: every shape appears, spacing is regular', () {
      expect(shapes.length, greaterThan(180));
      expect({for (final s in shapes) s.shape}, DecorShape.values.toSet());
      // No two shapes crowd each other: the brick grid keeps them apart.
      for (var i = 0; i < shapes.length; i++) {
        for (var j = i + 1; j < shapes.length; j++) {
          expect(
            (shapes[i].at - shapes[j].at).distance,
            greaterThan(PageBackdrop.cell * .55),
            reason: '$i vs $j',
          );
        }
      }
    });

    test('no shape sits next to the same shape', () {
      for (final a in shapes) {
        for (final b in shapes) {
          if (identical(a, b)) continue;
          if ((a.at - b.at).distance < PageBackdrop.cell * 1.2) {
            expect(a.shape, isNot(b.shape));
          }
        }
      }
    });

    test('the same seed gives the same layout, a resize keeps the top rows', () {
      final again = ScatterPainter.layout(size, 7, PageBackdrop.cell);
      expect([for (final s in again) s.at], [for (final s in shapes) s.at]);
      final taller = ScatterPainter.layout(const Size(420, 1200), 7, PageBackdrop.cell);
      expect(taller.take(40).map((s) => s.shape), shapes.take(40).map((s) => s.shape));
    });

    test('doodles stay near upright; the quiet grid is sparser', () {
      for (final s in shapes) {
        if ({DecorShape.lips, DecorShape.eye, DecorShape.face}.contains(s.shape)) {
          expect(s.angle.abs(), lessThan(.4));
        }
      }
      final quiet = ScatterPainter.layout(size, 7, PageBackdrop.quietCell);
      expect(quiet.length, lessThan(shapes.length));
    });
  });

  group('theme tuning', () {
    test('opacities are subtle, and quieter on quiet screens', () {
      for (final c in [LamsaColors.light, LamsaColors.dark]) {
        expect(c.decorOpacity, lessThanOrEqualTo(ScatterDecor.maxOpacity));
        expect(c.decorQuietOpacity, lessThan(c.decorOpacity));
        expect(c.decorOpacity, lessThanOrEqualTo(.08));
        expect(c.page.a, 1); // opaque: pages never show through each other
      }
      expect(LamsaColors.light.decor, isNot(LamsaColors.dark.decor));
    });

    testWidgets('light and dark use their own colour and opacity', (tester) async {
      for (final (theme, c) in [
        (AppTheme.light, LamsaColors.light),
        (AppTheme.dark, LamsaColors.dark),
      ]) {
        await tester.pumpWidget(
          _app(theme, (_) => const PageBackdrop(child: Text('x'))),
        );
        await tester.pumpAndSettle();
        final d = _decor(tester);
        expect(d.color, c.decor);
        expect(d.opacity, c.decorOpacity);
        final bg = tester.widget<ColoredBox>(
          find.descendant(of: find.byType(PageBackdrop), matching: find.byType(ColoredBox)).first,
        );
        expect(bg.color, c.page);
      }
    });

    testWidgets('a text-heavy screen gets the quiet pattern', (tester) async {
      for (final (theme, c) in [
        (AppTheme.light, LamsaColors.light),
        (AppTheme.dark, LamsaColors.dark),
      ]) {
        await tester.pumpWidget(
          _app(theme, (_) => const PageBackdrop(quiet: true, child: Text('x'))),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('page-decor-quiet')), findsOneWidget);
        expect(_decor(tester).opacity, c.decorQuietOpacity);
        expect(_decor(tester).cell, PageBackdrop.quietCell);
      }
    });

    test('quiet screens are the form and money flows', () {
      for (final r in [
        Routes.checkout,
        Routes.login,
        Routes.register,
        Routes.password,
        Routes.addressForm,
        Routes.profile,
        '${Routes.orders}/:id',
      ]) {
        expect(isQuietRoute(r), isTrue, reason: r);
      }
      for (final r in [Routes.home, Routes.brands, Routes.newArrivals, Routes.cart, null]) {
        expect(isQuietRoute(r), isFalse, reason: '$r');
      }
    });
  });

  group('mounted once, at the app root', () {
    late AppDependencies deps;
    setUp(() {
      final api = FakeAuthApi();
      deps = makeDeps(session: makeSession(api: api), api: api);
    });

    Future<void> launch(WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(LamsaApp(deps: deps));
      await deps.session.restore();
      await tester.pumpAndSettle();
    }

    testWidgets('one backdrop for the whole app, on every tab and pushed page',
        (tester) async {
      await launch(tester);
      expect(find.byType(PageBackdrop, skipOffstage: false), findsOneWidget);
      for (final tab in [Routes.favorites, Routes.cart, Routes.allProducts, Routes.home]) {
        deps.router.go(tab);
        await tester.pumpAndSettle();
        expect(find.byType(PageBackdrop, skipOffstage: false), findsOneWidget, reason: tab);
      }
      unawaited(deps.router.push(Routes.brands));
      await tester.pumpAndSettle();
      expect(find.byType(PageBackdrop, skipOffstage: false), findsOneWidget);
      expect(find.byKey(const ValueKey('page-decor'), skipOffstage: false), findsOneWidget);
    });

    testWidgets('text-heavy routes switch to the quiet pattern, then back',
        (tester) async {
      await launch(tester);
      expect(find.byKey(const ValueKey('page-decor')), findsOneWidget);

      unawaited(deps.router.push(Routes.login));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('page-decor-quiet')), findsOneWidget);
      expect(find.byKey(const ValueKey('page-decor')), findsNothing);

      deps.router.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('page-decor')), findsOneWidget);
    });

    testWidgets('scaffolds are transparent and pages swap without a transition',
        (tester) async {
      await launch(tester);
      final ctx = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(ctx).scaffoldBackgroundColor, Colors.transparent);
      // The backdrop sits under transparent scaffolds, which is only safe while
      // a page replaces the old one at once. If page transitions are ever
      // added (e.g. a go_router upgrade picks MaterialPage), this fails: move
      // the backdrop into each page instead.
      for (final nav in tester.widgetList<Navigator>(find.byType(Navigator, skipOffstage: false))) {
        expect(nav.pages, isNotEmpty);
        for (final p in nav.pages) {
          expect(p, isA<NoTransitionPage<void>>());
        }
      }
    });

    testWidgets('the pattern ignores pointers: taps and hit tests pass through',
        (tester) async {
      await launch(tester);
      // Every decor layer sits under an IgnorePointer.
      for (final d in tester.widgetList<ScatterDecor>(find.byType(ScatterDecor))) {
        expect(d, isA<ScatterDecor>());
      }
      expect(
        find.descendant(
          of: find.byType(ScatterDecor),
          matching: find.byType(IgnorePointer),
        ),
        findsWidgets,
      );
      // A hit test anywhere never reaches the decor's paint object.
      final decorBox = tester.renderObject(
        find.descendant(of: find.byType(ScatterDecor).first, matching: find.byType(CustomPaint)).first,
      );
      for (final p in [const Offset(5, 5), const Offset(200, 400), const Offset(400, 700)]) {
        final result = tester.hitTestOnBinding(p);
        expect(result.path.any((e) => identical(e.target, decorBox)), isFalse, reason: '$p');
      }
      // And a real tap still lands on the nav bar.
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.shopping_cart_outlined),
      ));
      await tester.pumpAndSettle();
      expect(
        deps.router.routerDelegate.currentConfiguration.last.matchedLocation,
        Routes.cart,
      );
    });

    testWidgets('the decor has no semantics', (tester) async {
      await launch(tester);
      final handle = tester.ensureSemantics();
      expect(
        find.descendant(of: find.byType(ScatterDecor), matching: find.byType(Semantics)),
        findsNothing,
      );
      expect(
        find.ancestor(of: find.byType(CustomPaint).first, matching: find.byType(ExcludeSemantics)),
        findsWidgets,
      );
      handle.dispose();
    });
  });

  group('looks', () {
    for (final (name, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
      testWidgets('golden: $name page with content', (tester) async {
        tester.view.physicalSize = const Size(420, 560);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: RepaintBoundary(
              key: const ValueKey('page'),
              child: PageBackdrop(
                child: Scaffold(
                  appBar: AppBar(title: const Text('Title')),
                  body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Plain text straight on the page'),
                        const SizedBox(height: 12),
                        Card(
                          child: SizedBox(
                            width: double.infinity,
                            height: 90,
                            child: const Center(child: Text('A card')),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const TextField(decoration: InputDecoration(labelText: 'Field')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await expectLater(
          find.byKey(const ValueKey('page')),
          matchesGoldenFile('goldens/page_backdrop_$name.png'),
        );
      });
    }
  });
}
