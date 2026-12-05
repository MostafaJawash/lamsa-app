import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lamsa_app/core/router/routes.dart';
import 'package:lamsa_app/core/strings.dart';
import 'package:lamsa_app/core/theme/lamsa_colors.dart';
import 'package:lamsa_app/core/theme/spacing.dart';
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
        // Home keeps the plain bar (no tint); every other screen takes the
        // theme's nav-bar colour.
        backgroundColor: context.lamsa.surface,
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

/// Today's home: banners, gifts, new arrivals, best sellers, the
/// limited-time offer rail, brands. Each section degrades on
/// its own.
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
              _GiftsRail(state.gifts),
              _NewRail(state.newArrivals),
              _BestSellersRail(state.bestSellers),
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
    this.seeAllRoute,
    this.compact = false,
  });

  final Section<List<ProductCard>> section;
  final String title;
  final String emptyMessage;
  /// Null: no "عرض الكل" (nothing more to show beyond the rail).
  final String? seeAllRoute;

  /// Smaller cards (the gifts rail only).
  final bool compact;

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
          onMore: hasItems && seeAllRoute != null
              ? () => context.push(seeAllRoute!)
              : null,
        ),
        if (section.isLoading)
          RailSkeleton(compact: compact)
        else if (hasItems)
          ProductRail(products: items, compact: compact)
        else
          SectionMessage(emptyMessage),
      ],
    );
  }
}

/// Gift boxes: a rail of compact cards, titled with the gifts
/// category's own name. Hidden entirely when empty or failed.
class _GiftsRail extends StatelessWidget {
  const _GiftsRail(this.section);

  final Section<List<ProductCard>> section;

  @override
  Widget build(BuildContext context) {
    final hasItems =
        section.status == LoadStatus.loaded && (section.data ?? const []).isNotEmpty;
    if (!section.isLoading && !hasItems) return const SizedBox.shrink();
    return BlocBuilder<GiftsLabelCubit, String?>(
      builder: (context, name) => _Rail(
        section: section,
        title: name ?? Strings.homeTabGifts,
        emptyMessage: Strings.giftsUnavailable,
        seeAllRoute: Routes.giftBoxes,
        compact: true,
      ),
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

/// Best sellers: the standard rail, hidden when empty or failed. No "see all":
/// the endpoint is a fixed-size list, so there is nothing beyond the rail.
class _BestSellersRail extends StatelessWidget {
  const _BestSellersRail(this.section);

  final Section<List<ProductCard>> section;

  @override
  Widget build(BuildContext context) {
    final hasItems =
        section.status == LoadStatus.loaded && (section.data ?? const []).isNotEmpty;
    if (!section.isLoading && !hasItems) return const SizedBox.shrink();
    return _Rail(
      section: section,
      title: Strings.homeBestSellers,
      emptyMessage: '',
    );
  }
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
