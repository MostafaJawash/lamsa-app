import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/widgets/connection_error_view.dart';
import 'package:lamsa_app/features/catalog/cubit/home_cubit.dart';
import 'package:lamsa_app/features/catalog/cubit/load_status.dart';
import 'package:lamsa_app/features/catalog/data/catalog_repository.dart';
import 'package:lamsa_app/features/catalog/data/models/catalog_models.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/banners_carousel.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/catalog_art.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/catalog_bits.dart';
import 'package:lamsa_app/features/catalog/presentation/widgets/sections.dart';
import 'package:lamsa_app/features/notifications/cubit/unread_cubit.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (context) =>
              HomeCubit(context.read<CatalogRepository>())..load(),
        ),
        BlocProvider(
          create: (context) =>
              GiftsLabelCubit(context.read<CatalogRepository>())..load(),
        ),
      ],
      child: const HomeView(),
    );
  }
}

/// Home: the search bar with the notifications bell, then banners, two
/// always-visible quick links (gift boxes, all products) and the rails.
class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: Spacing.pageGutter,
        title: const SearchPill(),
        actions: const [_NotificationsBell()],
      ),
      body: const _MainTab(),
    );
  }
}

/// The bell: opens the inbox, with the unread count in the same `Badge` the
/// bottom nav uses (hidden at 0, "99+" above 99).
class _NotificationsBell extends StatelessWidget {
  const _NotificationsBell();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<UnreadCubit, int>(
      builder: (context, count) => IconButton(
        tooltip: Strings.notifications,
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text(count > 99 ? Strings.badgeOverflow : '$count'),
          child: const Icon(Icons.notifications_none),
        ),
        onPressed: () => context.push(Routes.notifications),
      ),
    );
  }
}

/// Gradient end of the gift-boxes card (its start is the palette's accentSoft).
const _giftEndLight = Color(0xFFE5628D);
const _giftEndDark = Color(0xFF8A2F55);

/// Two static entry points under the hero: gift boxes and all products.
class _QuickLinks extends StatelessWidget {
  const _QuickLinks();

  @override
  Widget build(BuildContext context) {
    final c = context.lamsa;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.pageGutter,
        Spacing.md,
        Spacing.pageGutter,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: BlocBuilder<GiftsLabelCubit, String?>(
              builder: (context, name) => QuickLinkCard(
                key: const ValueKey('quick-gifts'),
                icon: Icons.card_giftcard,
                label: name ?? Strings.homeTabGifts,
                subtitle: Strings.quickGiftsSubtitle,
                gradient: [c.accentSoft, dark ? _giftEndDark : _giftEndLight],
                iconColor: LamsaColors.light.accent,
                onTap: () => context.push(Routes.giftBoxes),
              ),
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: QuickLinkCard(
              key: const ValueKey('quick-all'),
              icon: Icons.shopping_bag_outlined,
              label: Strings.allProducts,
              subtitle: Strings.quickAllSubtitle,
              gradient: [c.lavenderSoft, c.lavender],
              iconColor: const Color(0xFF6B4A9E),
              onTap: () => context.push(Routes.allProducts),
            ),
          ),
        ],
      ),
    );
  }
}

/// A gradient card: icon in a white circle (top), label and subtitle
/// (bottom), and a small white arrow circle in the bottom corner.
class QuickLinkCard extends StatelessWidget {
  const QuickLinkCard({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.gradient,
    required this.iconColor,
    required this.onTap,
    super.key,
  });

  static const height = 124.0;

  final IconData icon;
  final String label;
  final String subtitle;
  final List<Color> gradient;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final ink = context.lamsa.ink;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.xl),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.xl),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: gradient,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(Spacing.md),
              child: Stack(
                children: [
                  PositionedDirectional(
                    top: 0,
                    start: 0,
                    child: _WhiteCircle(
                      size: 40,
                      child: Icon(icon, size: 24, color: iconColor),
                    ),
                  ),
                  PositionedDirectional(
                    bottom: 0,
                    end: 0,
                    child: _WhiteCircle(
                      size: 30,
                      child: Icon(Icons.chevron_left, size: 20, color: iconColor),
                    ),
                  ),
                  PositionedDirectional(
                    bottom: 0,
                    start: 0,
                    end: 38,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.labelLarge!.copyWith(
                            color: ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.bodySmall!.copyWith(
                            color: ink.withValues(alpha: .75),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WhiteCircle extends StatelessWidget {
  const _WhiteCircle({required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: child,
  );
}

/// Today's home: banners, new rail, category tiles, sale rail, brands. Same
/// sections and order as lamsa-web. Each section degrades on its own.
class _MainTab extends StatelessWidget {
  const _MainTab();

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => context.read<HomeCubit>().load(refresh: true),
      child: BlocBuilder<HomeCubit, HomeState>(
        builder: (context, state) {
          if (state.allConnectionFailed) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: 420,
                  child: ConnectionErrorView(
                    onRetry: () => context.read<HomeCubit>().load(),
                  ),
                ),
              ],
            );
          }
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(
              top: Spacing.md,
              bottom: Spacing.xxl,
            ),
            children: [
              _Banners(state.banners),
              const _QuickLinks(),
              _NewRail(state.newArrivals),
              _Categories(state.categories),
              _SaleRail(state.onSale),
              _BrandsRow(state.brands),
            ],
          );
        },
      ),
    );
  }
}

class _Banners extends StatelessWidget {
  const _Banners(this.section);

  final Section<List<HomeBanner>> section;

  @override
  Widget build(BuildContext context) {
    if (section.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: Spacing.pageGutter),
        child: SkeletonBox(height: BannersCarousel.height, radius: Radii.xl),
      );
    }
    // Failed or empty: the two built-in banners, like lamsa-web.
    return BannersCarousel(banners: section.data);
  }
}

class _Rail extends StatelessWidget {
  const _Rail({
    required this.section,
    required this.title,
    required this.emptyMessage,
    required this.seeAllRoute,
  });

  final Section<List<ProductCard>> section;
  final String title;
  final String emptyMessage;
  final String seeAllRoute;

  @override
  Widget build(BuildContext context) {
    final items = section.data ?? const <ProductCard>[];
    final hasItems = section.status == LoadStatus.loaded && items.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          moreLabel: Strings.seeAll,
          onMore: hasItems ? () => context.push(seeAllRoute) : null,
        ),
        if (section.isLoading)
          const RailSkeleton()
        else if (hasItems)
          ProductRail(products: items)
        else
          SectionMessage(emptyMessage),
      ],
    );
  }
}

class _NewRail extends StatelessWidget {
  const _NewRail(this.section);

  final Section<List<ProductCard>> section;

  @override
  Widget build(BuildContext context) => _Rail(
    section: section,
    title: Strings.homeNewArrivals,
    emptyMessage: Strings.homeEmptyNew,
    seeAllRoute: Routes.newArrivals,
  );
}

class _SaleRail extends StatelessWidget {
  const _SaleRail(this.section);

  final Section<List<ProductCard>> section;

  @override
  Widget build(BuildContext context) => _Rail(
    section: section,
    title: Strings.homeOnSale,
    emptyMessage: Strings.homeEmptySale,
    seeAllRoute: Routes.sale,
  );
}

class _Categories extends StatelessWidget {
  const _Categories(this.section);

  final Section<List<CategoryTile>> section;

  @override
  Widget build(BuildContext context) {
    final tiles = section.data ?? const <CategoryTile>[];
    // Hidden when empty or failed, like lamsa-web.
    if (!section.isLoading && tiles.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: Strings.homeByCategory),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.pageGutter),
          child: section.isLoading
              ? const SkeletonBox(height: 160)
              : GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: Spacing.md,
                  crossAxisSpacing: Spacing.md,
                  childAspectRatio: .95,
                  children: [for (final t in tiles) CategoryTileView(tile: t)],
                ),
        ),
      ],
    );
  }
}

class _BrandsRow extends StatelessWidget {
  const _BrandsRow(this.section);

  final Section<List<Brand>> section;

  @override
  Widget build(BuildContext context) {
    final brands = section.data ?? const <Brand>[];
    if (!section.isLoading && brands.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: Strings.homeBrands,
          moreLabel: Strings.allBrands,
          onMore: () => context.push(Routes.brands),
        ),
        SizedBox(
          height: 96,
          child: section.isLoading
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: Spacing.pageGutter),
                  child: SkeletonBox(),
                )
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.pageGutter,
                  ),
                  itemCount: brands.length,
                  separatorBuilder: (_, _) => const SizedBox(width: Spacing.lg),
                  itemBuilder: (context, i) {
                    final b = brands[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(Radii.lg),
                      onTap: () => context.push(Routes.brandPath(b.slug)),
                      child: SizedBox(
                        width: 72,
                        child: Column(
                          children: [
                            BrandLogo(id: b.id, name: b.name, logo: b.logo),
                            const SizedBox(height: Spacing.xs),
                            Text(
                              b.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
