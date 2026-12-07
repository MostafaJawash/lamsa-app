import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/widgets/scatter_decor.dart';

/// Screens heavy on text and inputs get a calmer pattern (lower opacity,
/// wider spacing). Matched against the route's `settings.name`, which
/// go_router sets to the route's path.
const quietRouteNames = {
  Routes.login,
  Routes.register,
  Routes.completeProfile,
  Routes.linkGoogle,
  Routes.changePassword,
  Routes.password,
  Routes.profile,
  Routes.phone,
  Routes.addresses,
  Routes.addressForm,
  Routes.checkout,
  Routes.checkoutDone,
  Routes.notificationSettings,
  '${Routes.orders}/:id',
};

bool isQuietRoute(String? name) =>
    name != null && quietRouteNames.contains(name);

/// The solid page colour with the scattered pattern on top of it, under the
/// screens. Opaque.
class PageBackdrop extends StatelessWidget {
  const PageBackdrop({required this.child, this.quiet = false, super.key});

  final Widget child;
  final bool quiet;

  /// Grid pitch of the pattern on normal and on quiet screens.
  static const cell = 44.0;
  static const quietCell = 56.0;

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    return ColoredBox(
      color: c.page,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: ScatterDecor(
              key: ValueKey(quiet ? 'page-decor-quiet' : 'page-decor'),
              color: c.decor,
              opacity: quiet ? c.decorQuietOpacity : c.decorOpacity,
              cell: quiet ? quietCell : cell,
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// The app-wide background: mounted once, at the root, behind the whole
/// navigator. Scaffolds are transparent, so every screen shows it, and a
/// route change only switches between the normal and the quiet pattern.
///
/// Why it is safe to sit under transparent scaffolds: this app's pages are
/// `NoTransitionPage`s, so one page replaces the other at once and the old
/// page never shows through the new one. (A test guards this: if page
/// transitions are ever added, the backdrop must move into each page.)
class AppBackdrop extends StatefulWidget {
  const AppBackdrop({required this.router, required this.child, super.key});

  final GoRouter router;
  final Widget child;

  /// The path pattern of the screen currently on top, e.g. `/orders/:id`.
  static String? currentPattern(GoRouter router) {
    final matches = router.routerDelegate.currentConfiguration.matches;
    if (matches.isEmpty) return null;
    final route = matches.last.route;
    return route is GoRoute ? route.path : null;
  }

  @override
  State<AppBackdrop> createState() => _AppBackdropState();
}

class _AppBackdropState extends State<AppBackdrop> {
  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_onRoute);
  }

  @override
  void didUpdateWidget(AppBackdrop old) {
    super.didUpdateWidget(old);
    if (old.router != widget.router) {
      old.router.routerDelegate.removeListener(_onRoute);
      widget.router.routerDelegate.addListener(_onRoute);
    }
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_onRoute);
    super.dispose();
  }

  // The router can notify while the navigator below is being built.
  void _onRoute() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => PageBackdrop(
    quiet: isQuietRoute(AppBackdrop.currentPattern(widget.router)),
    child: widget.child,
  );
}
